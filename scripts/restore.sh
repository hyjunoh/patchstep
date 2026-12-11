#!/usr/bin/env bash
# Patchstep MariaDB 논리 백업 복구 PC 래퍼(재생성 DB VM 복원 및 무결성·데이터 대조).
#
# 출처(강의 자산): ../lab1/week14-incident/backup/restore.sh (DB: shop -> patchstep, 표: orders -> manifests)
# VM 도우미: /usr/local/sbin/patchstep-db-restore (terraform/modules/db-mariadb/templates/cloud-init.tftpl)
#
# 사용법:
#   bash scripts/restore.sh <PC의 백업 .sql.gz 경로>
#
# 옵션:
#   -h, --help      도움말 출력
#
# 환경 변수:
#   TF_DIR          Terraform 루트 디렉터리 (기본: terraform)
#
# 종료 코드:
#   0  복구 성공(.meta가 있으면 rows·data_sha256 일치 확인 포함)
#   1  실행 실패, 무결성 검증 실패, 또는 .meta 대조 불일치
#   2  사용법 또는 백업 파일 이름 규칙 오류
#
# 의존 명령: ssh, scp, ssh-keygen, sha256sum, terraform
set -euo pipefail

readonly SSH_USER="ubuntu"
readonly REMOTE_STAGING_DIR="/home/ubuntu/patchstep-staging"
readonly BACKUP_NAME_RE='^patchstep-[0-9]{8}T[0-9]{6}Z\.sql\.gz$'
readonly SSH_WAIT_MAX=36
readonly SSH_WAIT_INTERVAL=5
readonly CLOUD_INIT_RETRIES=3
readonly SSH_OPTS=(
  -o BatchMode=yes
  -o ConnectTimeout=10
  -o StrictHostKeyChecking=accept-new
)

TF_DIR="${TF_DIR:-terraform}"
TMP_DIR=""
START_EPOCH=0

META_ROWS=""
META_DATA_SHA256=""
META_LAST_ROW_TIME=""
META_BACKUP_UTC=""

# 아래 trap으로 호출된다(shellcheck 0.12 SC2329 오탐, Claude 검토).
# shellcheck disable=SC2329
cleanup() {
  if [[ -n "${TMP_DIR:-}" && -d "$TMP_DIR" ]]; then
    rm -rf -- "$TMP_DIR"
  fi
}
trap 'cleanup' EXIT

usage() {
  cat <<'EOF'
사용법: bash scripts/restore.sh <PC의 백업 .sql.gz 경로>

설명:
  PC에 보관한 MariaDB 논리 백업(.sql.gz)과 .sha256을 새로 생성한 DB VM으로 올려
  복구하고, 같은 위치에 .meta 파일이 있으면 rows·data_sha256 일치 여부를 검증한다.

옵션:
  -h, --help      이 도움말 출력

환경 변수:
  TF_DIR          Terraform 루트 디렉터리 (기본: terraform)

종료 코드:
  0  복구 성공 및 데이터 일치
  1  실패 또는 데이터 불일치
  2  사용법 또는 파일 이름 규칙 오류
EOF
}

log() {
  printf '[restore] %s\n' "$*"
}

err() {
  printf '[restore][오류] %s\n' "$*" >&2
}

# stderr 출력에 IPv4 주소가 섞여 나오지 않도록 모두 마스킹한다.
mask_stream() {
  sed -E 's/([0-9]{1,3}\.){3}[0-9]{1,3}/****/g'
}

print_end_timing() {
  local end_utc elapsed
  end_utc="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  elapsed=$(( $(date +%s) - START_EPOCH ))
  log "종료 UTC: ${end_utc} (소요: ${elapsed}초)"
}

require_cmd() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    err "필수 명령을 찾을 수 없습니다: ${cmd}"
    exit 1
  fi
}

is_ipv4() {
  local ip="$1"
  local o1 o2 o3 o4
  if [[ "$ip" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]]; then
    o1="${BASH_REMATCH[1]}"
    o2="${BASH_REMATCH[2]}"
    o3="${BASH_REMATCH[3]}"
    o4="${BASH_REMATCH[4]}"
    if (( 10#$o1 <= 255 && 10#$o2 <= 255 && 10#$o3 <= 255 && 10#$o4 <= 255 )); then
      return 0
    fi
  fi
  return 1
}

get_db_ip() {
  local raw
  if ! raw="$(terraform -chdir="$TF_DIR" output -raw db_mariadb_ip 2>"$TMP_DIR/tf.err")"; then
    err "terraform output(db_mariadb_ip) 조회에 실패했습니다."
    mask_stream < "$TMP_DIR/tf.err" >&2
    return 1
  fi
  raw="${raw//$'\r'/}"
  raw="${raw//$'\n'/}"
  if ! is_ipv4 "$raw"; then
    err "terraform output(db_mariadb_ip) 값이 유효한 IPv4 형식이 아닙니다."
    return 1
  fi
  printf '%s' "$raw"
}

# .meta 파일을 eval/source 없이 줄 단위로 파싱한다.
parse_meta() {
  local meta_file="$1"
  local line key val
  META_ROWS=""
  META_DATA_SHA256=""
  META_LAST_ROW_TIME=""
  META_BACKUP_UTC=""

  if [[ ! -f "$meta_file" ]]; then
    return 1
  fi

  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ -z "$line" ]] && continue
    [[ "$line" == *=* ]] || continue
    key="${line%%=*}"
    val="${line#*=}"
    case "$key" in
      rows) META_ROWS="$val" ;;
      data_sha256) META_DATA_SHA256="$val" ;;
      last_row_time) META_LAST_ROW_TIME="$val" ;;
      backup_utc) META_BACKUP_UTC="$val" ;;
    esac
  done < "$meta_file"
  return 0
}

wait_for_vm_ready() {
  local db_ip="$1"
  local attempt=1
  local notified=0

  while (( attempt <= SSH_WAIT_MAX )); do
    if ssh "${SSH_OPTS[@]}" "${SSH_USER}@${db_ip}" true >/dev/null 2>"$TMP_DIR/ssh-wait.err"; then
      break
    fi
    if (( attempt == SSH_WAIT_MAX )); then
      err "DB VM SSH 접속 대기 시간을 초과했습니다."
      mask_stream < "$TMP_DIR/ssh-wait.err" >&2
      return 1
    fi
    if (( notified == 0 )); then
      log "새 DB VM SSH 접속 대기 중..."
      notified=1
    fi
    sleep "$SSH_WAIT_INTERVAL"
    attempt=$((attempt + 1))
  done

  attempt=1
  while (( attempt <= CLOUD_INIT_RETRIES )); do
    if ssh "${SSH_OPTS[@]}" "${SSH_USER}@${db_ip}" \
      'cloud-init status --wait >/dev/null 2>&1 || true; test -d /home/ubuntu/patchstep-staging && test -x /usr/local/sbin/patchstep-db-restore' \
      >/dev/null 2>"$TMP_DIR/cloud-init.err"; then
      return 0
    fi
    if (( attempt == CLOUD_INIT_RETRIES )); then
      err "DB VM 초기화(cloud-init) 또는 스테이징·복구 도우미 준비 확인에 실패했습니다."
      mask_stream < "$TMP_DIR/cloud-init.err" >&2
      return 1
    fi
    sleep "$SSH_WAIT_INTERVAL"
    attempt=$((attempt + 1))
  done

  return 1
}

# 인자 파싱
BACKUP_PATH=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      if [[ $# -ne 1 ]]; then
        err "백업 .sql.gz 경로 1개가 필요합니다."
        usage >&2
        exit 2
      fi
      if [[ -n "$BACKUP_PATH" ]]; then
        err "백업 경로는 하나만 지정할 수 있습니다."
        usage >&2
        exit 2
      fi
      BACKUP_PATH="$1"
      break
      ;;
    -*)
      err "알 수 없는 옵션입니다: $1"
      usage >&2
      exit 2
      ;;
    *)
      if [[ -n "$BACKUP_PATH" ]]; then
        err "백업 경로는 하나만 지정할 수 있습니다."
        usage >&2
        exit 2
      fi
      BACKUP_PATH="$1"
      shift
      ;;
  esac
done

if [[ -z "$BACKUP_PATH" ]]; then
  err "복구할 백업 .sql.gz 경로가 필요합니다."
  usage >&2
  exit 2
fi

# 1) 백업 파일 이름 규칙 검사
NAME="$(basename -- "$BACKUP_PATH")"
if [[ ! "$NAME" =~ $BACKUP_NAME_RE ]]; then
  err "허용되지 않은 백업 파일 이름 형식입니다(예: patchstep-YYYYmmddTHHMMSSZ.sql.gz)."
  exit 2
fi

require_cmd terraform
require_cmd ssh
require_cmd scp
require_cmd ssh-keygen
require_cmd sha256sum

START_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
START_EPOCH="$(date +%s)"
log "시작 UTC: ${START_UTC}"
log "대상 파일: ${NAME}"

if [[ ! -f "$BACKUP_PATH" ]]; then
  err "백업 파일을 찾을 수 없습니다(파일=${NAME})."
  print_end_timing
  exit 1
fi

BACKUP_DIR="$(cd -- "$(dirname -- "$BACKUP_PATH")" && pwd)"
if [[ ! -f "${BACKUP_DIR}/${NAME}.sha256" ]]; then
  err "로컬 무결성 검증용 .sha256 파일을 찾을 수 없습니다(파일=${NAME}.sha256)."
  print_end_timing
  exit 1
fi

# 2) 로컬 sha256 검증
if ( cd -- "$BACKUP_DIR" && sha256sum -c -- "${NAME}.sha256" >/dev/null 2>&1 ); then
  log "로컬 sha256 검증: OK"
else
  err "로컬 sha256 검증: FAIL (파일=${NAME})"
  print_end_timing
  exit 1
fi

TMP_DIR="$(mktemp -d)"

# 3) DB IP 조회 (출력 금지)
if ! DB_IP="$(get_db_ip)"; then
  print_end_timing
  exit 1
fi

# 4) 재생성된 DB VM의 옛 호스트 키 제거 (출력 숨김)
ssh-keygen -R "$DB_IP" >/dev/null 2>&1 || true

# 5) 새 DB VM SSH 및 cloud-init 준비 대기
if ! wait_for_vm_ready "$DB_IP"; then
  print_end_timing
  exit 1
fi
log "DB VM SSH 접속 및 초기화 확인 완료"

# 6) 스테이징 디렉터리로 .sql.gz 및 .sha256 업로드
if ! scp "${SSH_OPTS[@]}" \
  "${BACKUP_DIR}/${NAME}" \
  "${BACKUP_DIR}/${NAME}.sha256" \
  "${SSH_USER}@${DB_IP}:${REMOTE_STAGING_DIR}/" \
  >"$TMP_DIR/scp.out" 2>"$TMP_DIR/scp.err"; then
  err "백업 파일 업로드에 실패했습니다(파일=${NAME})."
  mask_stream < "$TMP_DIR/scp.err" >&2
  print_end_timing
  exit 1
fi
log "백업·sha256 스테이징 업로드 완료"

# 7) 원격 복구 도우미 실행 — 이름은 1)에서 정규식으로 검증한 값만 PC 쪽에서 펼쳐 넘긴다(의도, Claude 검토)
# shellcheck disable=SC2029
if ! ssh "${SSH_OPTS[@]}" "${SSH_USER}@${DB_IP}" \
  sudo /usr/local/sbin/patchstep-db-restore "$NAME" \
  >"$TMP_DIR/restore.out" 2>"$TMP_DIR/restore.err"; then
  err "원격 복구 실행에 실패했습니다(파일=${NAME})."
  mask_stream < "$TMP_DIR/restore.err" >&2
  print_end_timing
  exit 1
fi

# 8) 원격 출력에서 rows·data_sha256 파싱
RESTORED_ROWS=""
RESTORED_HASH=""
while IFS= read -r line || [[ -n "$line" ]]; do
  line="${line%$'\r'}"
  case "$line" in
    rows=*) RESTORED_ROWS="${line#rows=}" ;;
    data_sha256=*) RESTORED_HASH="${line#data_sha256=}" ;;
  esac
done < "$TMP_DIR/restore.out"

if [[ -z "$RESTORED_ROWS" || -z "$RESTORED_HASH" ]]; then
  err "원격 복구 출력에서 rows 또는 data_sha256을 읽지 못했습니다."
  print_end_timing
  exit 1
fi

RESTORED_HASH_SHORT="${RESTORED_HASH:0:12}"
log "원격 복구 완료: rows=${RESTORED_ROWS} data_sha256=${RESTORED_HASH_SHORT}"

# 9) 같은 이름의 .meta가 있으면 rows·data_sha256 대조
EXIT_CODE=0
META_FILE="${BACKUP_DIR}/${NAME}.meta"
if [[ -f "$META_FILE" ]]; then
  parse_meta "$META_FILE"
  EXPECT_ROWS="${META_ROWS:--}"
  EXPECT_HASH_SHORT="-"
  if [[ -n "$META_DATA_SHA256" ]]; then
    EXPECT_HASH_SHORT="${META_DATA_SHA256:0:12}"
  fi
  META_TIME_INFO="backup_utc=${META_BACKUP_UTC:--} last_row_time=\"${META_LAST_ROW_TIME:-없음}\""

  if [[ -n "$META_ROWS" && -n "$META_DATA_SHA256" \
     && "$RESTORED_ROWS" == "$META_ROWS" \
     && "$RESTORED_HASH" == "$META_DATA_SHA256" ]]; then
    log ".meta 대조 결과: MATCH (rows=${RESTORED_ROWS}/${EXPECT_ROWS}, data_sha256=${RESTORED_HASH_SHORT}/${EXPECT_HASH_SHORT}, ${META_TIME_INFO})"
  else
    err ".meta 대조 결과: MISMATCH (실제 rows=${RESTORED_ROWS} 기대 rows=${EXPECT_ROWS}, 실제 data_sha256=${RESTORED_HASH_SHORT} 기대 data_sha256=${EXPECT_HASH_SHORT}, ${META_TIME_INFO})"
    EXIT_CODE=1
  fi
else
  log ".meta 파일이 없어 데이터 대조를 생략합니다(rows=${RESTORED_ROWS}, data_sha256=${RESTORED_HASH_SHORT})."
fi

print_end_timing
exit "$EXIT_CODE"
