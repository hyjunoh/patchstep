#!/usr/bin/env bash
# Patchstep MariaDB 논리 백업 PC 래퍼(오프사이트 사본 생성 및 sha256 무결성 검증).
#
# 출처(강의 자산): ../lab1/week14-incident/backup/backup.sh (DB: shop -> patchstep, 표: orders -> manifests)
# VM 도우미: /usr/local/sbin/patchstep-db-backup (terraform/modules/db-mariadb/templates/cloud-init.tftpl)
#
# 사용법:
#   bash scripts/backup.sh [--interval 초 --runs N] [저장 디렉터리, 기본 ~/dr-backup]
#
# 옵션:
#   --interval 초   회차 사이 대기 시간(초, 1 이상의 정수; --runs와 함께 사용)
#   --runs N        실행 회차 수(1 이상의 정수; 2 이상이면 --interval 필수)
#   -h, --help      도움말 출력
#
# 환경 변수:
#   TF_DIR          Terraform 루트 디렉터리 (기본: terraform)
#
# 종료 코드:
#   0  모든 회차 백업 및 sha256 검증 성공
#   1  실행 오류 또는 sha256 무결성 검증 실패
#   2  사용법 또는 인자 오류
#
# 의존 명령: ssh, scp, sha256sum, terraform
set -euo pipefail

readonly SSH_USER="ubuntu"
readonly REMOTE_BACKUP_DIR="/var/backups/patchstep"
readonly BACKUP_NAME_RE='^patchstep-[0-9]{8}T[0-9]{6}Z\.sql\.gz$'
readonly SSH_OPTS=(
  -o BatchMode=yes
  -o ConnectTimeout=10
  -o StrictHostKeyChecking=accept-new
)

TF_DIR="${TF_DIR:-terraform}"
DEST_DIR="${HOME}/dr-backup"
INTERVAL=0
RUNS=1
HAS_INTERVAL=0
HAS_RUNS=0
HAS_DEST=0

TMP_DIR=""
META_ROWS=""
META_DATA_SHA256=""
META_LAST_ROW_TIME=""
META_BACKUP_UTC=""

cleanup() {
  if [[ -n "${TMP_DIR:-}" && -d "$TMP_DIR" ]]; then
    rm -rf -- "$TMP_DIR"
  fi
}
trap 'cleanup' EXIT

usage() {
  cat <<'EOF'
사용법: bash scripts/backup.sh [--interval 초 --runs N] [저장 디렉터리, 기본 ~/dr-backup]

옵션:
  --interval 초   회차 사이 대기 시간(초, 1 이상의 정수; --runs와 함께 사용)
  --runs N        실행 회차 수(1 이상의 정수; 2 이상이면 --interval 필수)
  -h, --help      이 도움말 출력

환경 변수:
  TF_DIR          Terraform 루트 디렉터리 (기본: terraform)

종료 코드:
  0  성공
  1  실패(sha256 검증 실패 포함)
  2  사용법 오류
EOF
}

err() {
  printf '[backup][오류] %s\n' "$*" >&2
}

# stderr 출력에 IPv4 주소가 섞여 나오지 않도록 모두 마스킹한다.
mask_stream() {
  sed -E 's/([0-9]{1,3}\.){3}[0-9]{1,3}/****/g'
}

require_cmd() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    err "필수 명령을 찾을 수 없습니다: ${cmd}"
    exit 1
  fi
}

is_positive_int() {
  [[ "$1" =~ ^[1-9][0-9]*$ ]]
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

run_single_backup() {
  local run_idx="$1"
  local total_runs="$2"
  local db_ip="$3"
  local stamp name size_bytes sha_status
  local backup_utc rows last_row_time hash_short

  stamp="$(date -u +%Y%m%dT%H%M%SZ)"
  name="patchstep-${stamp}.sql.gz"
  if [[ ! "$name" =~ $BACKUP_NAME_RE ]]; then
    err "생성된 백업 파일 이름이 허용 규칙과 맞지 않습니다: ${name}"
    return 1
  fi

  # 이름은 위 정규식으로 검증한 값만 PC 쪽에서 펼쳐 넘긴다(의도, Claude 검토).
  # shellcheck disable=SC2029
  if ! ssh "${SSH_OPTS[@]}" "${SSH_USER}@${db_ip}" \
    sudo /usr/local/sbin/patchstep-db-backup "$name" \
    >"$TMP_DIR/ssh.out" 2>"$TMP_DIR/ssh.err"; then
    err "[회차 ${run_idx}/${total_runs}] 원격 백업 실행에 실패했습니다(파일=${name})."
    mask_stream < "$TMP_DIR/ssh.err" >&2
    return 1
  fi

  if ! scp "${SSH_OPTS[@]}" \
    "${SSH_USER}@${db_ip}:${REMOTE_BACKUP_DIR}/${name}" \
    "${SSH_USER}@${db_ip}:${REMOTE_BACKUP_DIR}/${name}.sha256" \
    "${SSH_USER}@${db_ip}:${REMOTE_BACKUP_DIR}/${name}.meta" \
    "${DEST_DIR}/" \
    >"$TMP_DIR/scp.out" 2>"$TMP_DIR/scp.err"; then
    err "[회차 ${run_idx}/${total_runs}] 백업 파일 PC 복사에 실패했습니다(파일=${name})."
    mask_stream < "$TMP_DIR/scp.err" >&2
    return 1
  fi

  if [[ ! -f "${DEST_DIR}/${name}" ]]; then
    err "[회차 ${run_idx}/${total_runs}] 복사된 백업 파일을 찾을 수 없습니다(파일=${name})."
    return 1
  fi

  size_bytes="$(wc -c < "${DEST_DIR}/${name}" | tr -d '[:space:]')"

  if ( cd -- "$DEST_DIR" && sha256sum -c -- "${name}.sha256" >/dev/null 2>&1 ); then
    sha_status="OK"
  else
    sha_status="FAIL"
  fi

  if ! parse_meta "${DEST_DIR}/${name}.meta"; then
    err "[회차 ${run_idx}/${total_runs}] .meta 파일을 읽지 못했습니다(파일=${name})."
    printf '[회차 %s/%s] backup_utc=%s 파일=%s 크기=%sB sha256=%s rows=- last_row_time=- data_sha256=-\n' \
      "$run_idx" "$total_runs" "$stamp" "$name" "$size_bytes" "$sha_status"
    return 1
  fi

  backup_utc="${META_BACKUP_UTC:-$stamp}"
  rows="${META_ROWS:--}"
  last_row_time="${META_LAST_ROW_TIME:-없음}"
  if [[ -n "$META_DATA_SHA256" ]]; then
    hash_short="${META_DATA_SHA256:0:12}"
  else
    hash_short="-"
  fi

  printf '[회차 %s/%s] backup_utc=%s 파일=%s 크기=%sB sha256=%s rows=%s last_row_time="%s" data_sha256=%s\n' \
    "$run_idx" "$total_runs" "$backup_utc" "$name" "$size_bytes" "$sha_status" \
    "$rows" "$last_row_time" "$hash_short"

  if [[ "$sha_status" != "OK" ]]; then
    err "[회차 ${run_idx}/${total_runs}] PC sha256 무결성 검증에 실패했습니다(파일=${name})."
    return 1
  fi

  return 0
}

# 인자 파싱
while [[ $# -gt 0 ]]; do
  case "$1" in
    --interval)
      if [[ $# -lt 2 ]]; then
        err "--interval 값이 필요합니다."
        usage >&2
        exit 2
      fi
      INTERVAL="$2"
      HAS_INTERVAL=1
      shift 2
      ;;
    --interval=*)
      INTERVAL="${1#--interval=}"
      HAS_INTERVAL=1
      shift
      ;;
    --runs)
      if [[ $# -lt 2 ]]; then
        err "--runs 값이 필요합니다."
        usage >&2
        exit 2
      fi
      RUNS="$2"
      HAS_RUNS=1
      shift 2
      ;;
    --runs=*)
      RUNS="${1#--runs=}"
      HAS_RUNS=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      if [[ $# -gt 1 ]]; then
        err "저장 디렉터리는 하나만 지정할 수 있습니다."
        usage >&2
        exit 2
      fi
      if [[ $# -eq 1 ]]; then
        if (( HAS_DEST == 1 )); then
          err "저장 디렉터리는 하나만 지정할 수 있습니다."
          usage >&2
          exit 2
        fi
        DEST_DIR="$1"
        HAS_DEST=1
      fi
      break
      ;;
    -*)
      err "알 수 없는 옵션입니다: $1"
      usage >&2
      exit 2
      ;;
    *)
      if (( HAS_DEST == 1 )); then
        err "저장 디렉터리는 하나만 지정할 수 있습니다."
        usage >&2
        exit 2
      fi
      DEST_DIR="$1"
      HAS_DEST=1
      shift
      ;;
  esac
done

if (( HAS_INTERVAL == 1 && HAS_RUNS == 0 )); then
  err "--interval 옵션은 --runs 옵션과 함께 지정해야 합니다."
  usage >&2
  exit 2
fi

if (( HAS_RUNS == 1 )); then
  if ! is_positive_int "$RUNS"; then
    err "--runs 값은 1 이상의 정수여야 합니다."
    usage >&2
    exit 2
  fi
  if (( RUNS > 1 && HAS_INTERVAL == 0 )); then
    err "--runs가 2 이상이면 --interval을 함께 지정해야 합니다."
    usage >&2
    exit 2
  fi
fi

if (( HAS_INTERVAL == 1 )); then
  if ! is_positive_int "$INTERVAL"; then
    err "--interval 값은 1 이상의 정수(초)여야 합니다."
    usage >&2
    exit 2
  fi
fi

if [[ -z "$DEST_DIR" ]]; then
  err "저장 디렉터리 경로가 비어 있습니다."
  usage >&2
  exit 2
fi

require_cmd terraform
require_cmd ssh
require_cmd scp
require_cmd sha256sum

TMP_DIR="$(mktemp -d)"

if ! mkdir -p -- "$DEST_DIR"; then
  err "저장 디렉터리를 생성할 수 없습니다."
  exit 1
fi

if ! DB_IP="$(get_db_ip)"; then
  exit 1
fi

run=1
while (( run <= RUNS )); do
  if ! run_single_backup "$run" "$RUNS" "$DB_IP"; then
    exit 1
  fi
  if (( run < RUNS )); then
    sleep "$INTERVAL"
  fi
  run=$((run + 1))
done
