#!/usr/bin/env bash
# Patchstep(패치스텝) P4-하 S4(보안 사고) 2차 조치 — MariaDB 앱 계정 비밀번호 및 Secret/patchstep-secret 동시 로테이션.
#
# 실행 주체 및 보안 원칙(M-16):
#   - 사용자가 별도 Git Bash 터미널에서 직접 실행한다(AI 에이전트는 실행하지 않는다).
#   - 현재·새 비밀번호와 생성 토큰은 화면·명령줄 인자·로그·ps에 절대 남기지 않는다(`set +x`, `read -rs`, stdin 파이프, 0600 임시 파일 shred).
#   - `kubectl` Secret 갱신은 내부에서 `scripts/create-app-secret.sh`(입력 모드, `--restart` 미사용)를 호출해 수행하며,
#     사람이 `git diff`를 확인하고 직접 터미널에서 실행하는 전제로 동작한다.
#   - `patchstep-api` 롤링 재배포는 `--restart` 대신 `k8s/patchstep/values.yaml`의 `podAnnotations` 커밋·push로 Argo CD가 수행한다.
#
# 동작 순서:
#   1) 사전 확인(도구·KUBECONFIG·SSH 키·patchstep ns·create-app-secret.sh 존재)
#   2) 현재 비밀번호를 `read -rs`로 비출력 입력받고, 새 비밀번호를 `openssl rand`로 생성해 variables.tf 검증식 확인
#   3) DB VM(db_mariadb_ip)에 SSH 접속해 stdin으로 받은 두 값으로 0600 임시 .cnf 작성 ->
#      `mysql --defaults-extra-file=...`로 DB VM 자신의 사설 IP(`hostname -I` 첫 값, '10.0.%' 일치)에 접속 ->
#      MariaDB `SET PASSWORD = PASSWORD(...)`를 stdin으로 실행 -> 새 값 `SELECT 1`·옛 값 `Access denied` 검증 -> shred 정리
#   4) `scripts/create-app-secret.sh`(입력 모드, `--restart` 미사용)에 새 비밀번호를 stdin으로 전달해
#      `Secret/patchstep-secret`(DB_PASSWORD + 새 난수 SIGNING_KEY·DEPLOY_TOKEN) 갱신
#   5) P5 `destroy` 직전 `terraform.tfvars` `db_app_password` 동기화 안내와 시작·종료 UTC 출력
#
# 사용법:
#   bash scripts/s4-rotate-db-password.sh
#
# 옵션:
#   -h, --help      이 도움말 출력
#
# 환경 변수:
#   KUBECONFIG      kubeconfig 경로 (기본: $HOME/.kube/patchstep.config)
#   TF_DIR          Terraform 루트 디렉터리 (기본: <저장소>/terraform)
#   SSH_KEY         VM SSH 개인키 경로 (기본: 비움 = ssh 기본 키·agent)
#   SSH_USER        VM SSH 계정 (기본: ubuntu)
#
# 종료 코드:
#   0  DB 비밀번호 변경·신/구 검증 및 Secret/patchstep-secret 갱신 모두 성공
#   1  실행 오류(검증 실패, SSH/MariaDB 오류, Secret 갱신 실패)
#   2  사용법 또는 인자 오류
#
# 의존 명령: openssl, ssh, terraform, kubectl, tr, sed, mktemp, bash
set -euo pipefail
set +x
umask 077

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
readonly SCRIPT_DIR REPO_ROOT

readonly CREATE_SECRET_SCRIPT="${SCRIPT_DIR}/create-app-secret.sh"
readonly PW_REGEX='^[A-Za-z0-9_.@%+=-]{16,64}$'

KUBECONFIG="${KUBECONFIG:-${HOME}/.kube/patchstep.config}"
TF_DIR="${TF_DIR:-${REPO_ROOT}/terraform}"
SSH_KEY="${SSH_KEY:-}"   # 비우면 ssh 기본 키·ssh-agent 사용(backup.sh와 같음, Claude 수정 — 키 파일 경로를 검사하지 않는다)
SSH_USER="${SSH_USER:-ubuntu}"

TMP_DIR=""
CURRENT_PW=""
NEW_PW=""
START_EPOCH=0

# trap EXIT에서 호출된다(shellcheck 0.12 SC2329 오탐 방지).
# shellcheck disable=SC2329
cleanup() {
  CURRENT_PW=""
  NEW_PW=""
  if [[ -n "${TMP_DIR:-}" && -d "$TMP_DIR" ]]; then
    rm -rf -- "$TMP_DIR"
  fi
}
trap 'cleanup' EXIT

usage() {
  cat <<'EOF'
사용법: bash scripts/s4-rotate-db-password.sh

설명:
  사용자가 별도 Git Bash 터미널에서 직접 실행해 MariaDB patchstep_app 계정 비밀번호와
  K8s Secret/patchstep-secret(DB_PASSWORD·SIGNING_KEY·DEPLOY_TOKEN)을 비출력으로 동시 로테이션한다.
  (--restart는 쓰지 않으며, 재배포는 values.yaml podAnnotations 커밋으로 Argo CD가 수행한다.)

옵션:
  -h, --help      이 도움말 출력

환경 변수:
  KUBECONFIG      kubeconfig 경로 (기본: $HOME/.kube/patchstep.config)
  TF_DIR          Terraform 루트 디렉터리 (기본: <저장소>/terraform)
  SSH_KEY         VM SSH 개인키 경로 (기본: 비움 = ssh 기본 키·agent)
  SSH_USER        VM SSH 계정 (기본: ubuntu)

종료 코드:
  0  성공
  1  실행 또는 검증 실패
  2  사용법 오류
EOF
}

log() {
  printf '[s4-rotate] %s\n' "$*"
}

err() {
  printf '[s4-rotate][오류] %s\n' "$*" >&2
}

mask_stream() {
  sed -E 's/([0-9]{1,3}\.){3}[0-9]{1,3}/****/g'
}

print_end_timing() {
  local end_utc="" elapsed=0
  end_utc="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  elapsed=$(( $(date -u +%s) - START_EPOCH ))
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
  local raw=""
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

# 인자 파싱
if (( $# > 0 )); then
  case "$1" in
    -h|--help)
      if (( $# == 1 )); then
        usage
        exit 0
      fi
      ;;
  esac
  err "알 수 없는 인자입니다: $*"
  usage >&2
  exit 2
fi

for cmd in openssl ssh terraform kubectl tr sed mktemp bash; do
  require_cmd "$cmd"
done

if [[ ! -f "$CREATE_SECRET_SCRIPT" ]]; then
  err "Secret 갱신 스크립트를 찾을 수 없습니다: scripts/create-app-secret.sh"
  exit 1
fi

if [[ ! -r "$KUBECONFIG" ]]; then
  err "KUBECONFIG 파일을 읽을 수 없습니다(경로만 확인, 내용 미열람)."
  exit 1
fi


# MariaDB를 변경하기 전에 클러스터(patchstep ns) 접근 가능 여부를 먼저 확인해 반쪽 로테이션을 막는다.
TMP_DIR="$(mktemp -d)"
if ! kubectl --kubeconfig "$KUBECONFIG" get namespace patchstep >/dev/null 2>"$TMP_DIR/ns.err"; then
  err "patchstep 네임스페이스 접근 확인에 실패했습니다(DB 변경 전 중단)."
  mask_stream < "$TMP_DIR/ns.err" >&2
  exit 1
fi

START_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
START_EPOCH="$(date -u +%s)"
log "시작 UTC: ${START_UTC}"

# 1) 현재 비밀번호 비출력 입력 및 형식 검증
read -rsp "현재 DB 앱 계정(patchstep_app) 비밀번호 입력(화면에 표시되지 않음): " CURRENT_PW
printf '\n'
CURRENT_PW="${CURRENT_PW%$'\r'}"

if [[ ! "$CURRENT_PW" =~ $PW_REGEX ]]; then
  CURRENT_PW=""
  err "현재 비밀번호 형식이 variables.tf 검증식(16~64자, [A-Za-z0-9_.@%+=-])과 맞지 않습니다 — 중단"
  print_end_timing
  exit 1
fi

# 2) 새 비밀번호 생성(24바이트 base64 -> 정확히 32자, '/' -> '_', SIGPIPE 방지 및 variables.tf 검증식 준수)
NEW_PW="$(openssl rand -base64 24 | tr '/' '_' | tr -d '\r\n')"
if [[ ! "$NEW_PW" =~ $PW_REGEX ]] || [[ "$NEW_PW" == "$CURRENT_PW" ]]; then
  CURRENT_PW=""
  NEW_PW=""
  err "생성된 새 비밀번호가 검증식과 맞지 않거나 기존 값과 같습니다 — 중단"
  print_end_timing
  exit 1
fi
log "새 비밀번호 생성 완료(32자, variables.tf 검증식 충족, 값 미출력)"

# 3) DB VM IP 조회(출력 금지)
if ! DB_IP="$(get_db_ip)"; then
  print_end_timing
  exit 1
fi

SSH_OPTS=(
  -o BatchMode=yes
  -o ConnectTimeout=10
  -o StrictHostKeyChecking=accept-new
)
if [[ -n "$SSH_KEY" ]]; then SSH_OPTS=(-i "$SSH_KEY" "${SSH_OPTS[@]}"); fi

# 원격 실행 코드(비밀번호 미포함 — 현재·새 비밀번호 두 줄만 stdin 파이프로 전달한다)
IFS= read -r -d '' REMOTE_SCRIPT <<'REMOTE_EOF' || true
set -euo pipefail
set +x
umask 077

cur_pw=""
new_pw=""
work=""

cleanup() {
  if [[ -n "$work" && -d "$work" ]]; then
    for f in "$work/old.cnf" "$work/new.cnf" "$work/setpw.err" "$work/new.err" "$work/old.err"; do
      if [[ -f "$f" ]]; then
        shred -u "$f" 2>/dev/null || rm -f "$f"
      fi
    done
    rm -rf "$work"
  fi
  cur_pw=""
  new_pw=""
}
trap cleanup EXIT

IFS= read -r cur_pw || { echo "현재 비밀번호 stdin 수신 실패" >&2; exit 1; }
IFS= read -r new_pw || { echo "새 비밀번호 stdin 수신 실패" >&2; exit 1; }
cur_pw="${cur_pw%$'\r'}"
new_pw="${new_pw%$'\r'}"

pw_re='^[A-Za-z0-9_.@%+=-]{16,64}$'
if [[ ! "$cur_pw" =~ $pw_re || ! "$new_pw" =~ $pw_re ]]; then
  echo "원격 비밀번호 형식 검증 실패(값 미출력)" >&2
  exit 1
fi

if ! command -v mysql >/dev/null 2>&1; then
  echo "원격 mysql 클라이언트를 찾을 수 없다" >&2
  exit 1
fi

db_self_ip="$(hostname -I | awk '{print $1}')"
if [[ ! "$db_self_ip" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
  echo "DB VM 사설 IP(hostname -I 첫 값) 조회 실패" >&2
  exit 1
fi

work="$(mktemp -d)"
chmod 0700 "$work"

# DB VM 자신의 사설 IP로 TCP 접속해 계정 호스트('10.0.%')와 맞춘다.
{
  printf '[client]\n'
  printf 'user=patchstep_app\n'
  printf 'password="%s"\n' "$cur_pw"
  printf 'host=%s\n' "$db_self_ip"
  printf 'port=3306\n'
} > "$work/old.cnf"
chmod 0600 "$work/old.cnf"

{
  printf '[client]\n'
  printf 'user=patchstep_app\n'
  printf 'password="%s"\n' "$new_pw"
  printf 'host=%s\n' "$db_self_ip"
  printf 'port=3306\n'
} > "$work/new.cnf"
chmod 0600 "$work/new.cnf"

cur_pw=""

# MariaDB 자기 계정 비밀번호 변경(FOR 절 생략 시 별도 mysql.user 권한 없이 현재 계정 변경 가능)
if ! printf "SET PASSWORD = PASSWORD('%s');\n" "$new_pw" \
  | mysql --defaults-extra-file="$work/old.cnf" --batch --silent patchstep \
    >/dev/null 2>"$work/setpw.err"; then
  new_pw=""
  echo "SET_PASSWORD=FAIL"
  sed -E 's/([0-9]{1,3}\.){3}[0-9]{1,3}/****/g' "$work/setpw.err" >&2
  exit 1
fi
new_pw=""
echo "SET_PASSWORD=OK"

# 새 비밀번호 접속 및 SELECT 1 확인
sel_out="$(mysql --defaults-extra-file="$work/new.cnf" --batch --skip-column-names \
  -e 'SELECT 1' patchstep 2>"$work/new.err" | tr -d '[:space:]' || true)"
if [[ "$sel_out" == "1" ]]; then
  echo "NEW_PASSWORD_SELECT_1=OK"
else
  echo "NEW_PASSWORD_SELECT_1=FAIL"
  sed -E 's/([0-9]{1,3}\.){3}[0-9]{1,3}/****/g' "$work/new.err" >&2
  exit 1
fi

# 옛 비밀번호 접속 거부(Access denied) 확인
old_rc=0
mysql --defaults-extra-file="$work/old.cnf" --batch --skip-column-names \
  -e 'SELECT 1' patchstep >/dev/null 2>"$work/old.err" || old_rc=$?
if (( old_rc != 0 )) && grep -qi 'Access denied' "$work/old.err"; then
  echo "OLD_PASSWORD_CHECK=REJECTED (Access denied)"
elif (( old_rc != 0 )); then
  echo "OLD_PASSWORD_CHECK=ERROR (rc=${old_rc})"
  sed -E 's/([0-9]{1,3}\.){3}[0-9]{1,3}/****/g' "$work/old.err" >&2
  exit 1
else
  echo "OLD_PASSWORD_CHECK=UNEXPECTED_ALLOW"
  exit 1
fi
REMOTE_EOF

log "1/2: MariaDB patchstep_app 비밀번호 변경 및 신/구 비밀번호 접속 검증 중..."
# REMOTE_SCRIPT는 비밀 값이 없는 고정 원격 코드이며, 현재·새 비밀번호 두 값은 stdin 파이프로만 전달한다(의도).
# shellcheck disable=SC2029
if ! printf '%s\n%s\n' "$CURRENT_PW" "$NEW_PW" \
  | ssh "${SSH_OPTS[@]}" -- "${SSH_USER}@${DB_IP}" "$REMOTE_SCRIPT" \
    >"$TMP_DIR/remote.out" 2>"$TMP_DIR/remote.err"; then
  CURRENT_PW=""
  NEW_PW=""
  err "MariaDB 비밀번호 변경 또는 접속 검증에 실패했습니다."
  mask_stream < "$TMP_DIR/remote.out" >&2
  mask_stream < "$TMP_DIR/remote.err" >&2
  print_end_timing
  exit 1
fi
CURRENT_PW=""
mask_stream < "$TMP_DIR/remote.out"

# 4) Secret/patchstep-secret 갱신(입력 모드, --restart 미사용; SIGNING_KEY·DEPLOY_TOKEN도 새 난수로 로테이션)
log "2/2: Secret/patchstep-secret 갱신 중(DB_PASSWORD·SIGNING_KEY·DEPLOY_TOKEN, --restart 미사용)..."
if ! printf '%s\n' "$NEW_PW" \
  | KUBECONFIG="$KUBECONFIG" bash "$CREATE_SECRET_SCRIPT" \
    >"$TMP_DIR/secret.out" 2>"$TMP_DIR/secret.err"; then
  NEW_PW=""
  err "Secret/patchstep-secret 갱신에 실패했습니다(주의: MariaDB patchstep_app 비밀번호는 이미 변경되었습니다)."
  mask_stream < "$TMP_DIR/secret.err" >&2
  print_end_timing
  exit 1
fi
NEW_PW=""
mask_stream < "$TMP_DIR/secret.out"

log "================ S4 로테이션 완료 안내 ================"
log "1) MariaDB patchstep_app 변경·신/구 검증 및 Secret/patchstep-secret(3키) 갱신이 완료되었습니다."
log "2) 파드 재배포는 --restart 대신 k8s/patchstep/values.yaml의 podAnnotations를 갱신해 커밋·push하여 Argo CD로 반영하세요."
log "3) terraform.tfvars db_app_password 동기화는 P5 destroy 직전에 별도 터미널에서 수행하세요(S5 plan 안정성 유지)."
print_end_timing
log "======================================================="
