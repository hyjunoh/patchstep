#!/usr/bin/env bash
# Secret/patchstep-secret 생성·갱신 — 사용자가 별도 터미널(Git Bash)에서 직접 실행한다.
# 값(DB 비밀번호·서명키·배포 토큰)은 화면·명령줄 인자·로그·Git에 남기지 않는다(M-16).
#
# 사용법:
#   bash scripts/create-app-secret.sh --from-tfvars   # terraform/terraform.tfvars의 db_app_password 사용(권장 — DB VM 계정과 일치)
#   bash scripts/create-app-secret.sh                 # DB 비밀번호를 화면에 보이지 않게 직접 입력
# 옵션:
#   --restart   갱신 뒤 deploy/patchstep-api를 rollout restart(이미 배포된 경우)
# 환경 변수: KUBECONFIG(기본 ~/.kube/patchstep.config), TFVARS(기본 terraform/terraform.tfvars)
#
# SIGNING_KEY(더미 매니페스트 서명키)와 DEPLOY_TOKEN(POST /api/v1/manifest용)은 실행할 때마다 새 난수로 만든다.
set -euo pipefail
set +x

NS="patchstep"
SECRET="patchstep-secret"
export KUBECONFIG="${KUBECONFIG:-$HOME/.kube/patchstep.config}"
TFVARS="${TFVARS:-terraform/terraform.tfvars}"
FROM_TFVARS="false"
RESTART="false"

for arg in "$@"; do
  case "$arg" in
    --from-tfvars) FROM_TFVARS="true" ;;
    --restart) RESTART="true" ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "알 수 없는 옵션: $arg" >&2; exit 2 ;;
  esac
done

for c in kubectl openssl mktemp; do
  command -v "$c" >/dev/null 2>&1 || { echo "필요한 명령 없음: $c" >&2; exit 2; }
done
[[ -f "$KUBECONFIG" ]] || { echo "KUBECONFIG 파일이 없다(경로만 확인, 내용은 읽지 않음)" >&2; exit 2; }

DB_PASSWORD=""
if [[ "$FROM_TFVARS" == "true" ]]; then
  [[ -f "$TFVARS" ]] || { echo "tfvars 파일이 없다: $TFVARS" >&2; exit 2; }
  DB_PASSWORD="$(sed -n 's/^[[:space:]]*db_app_password[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$TFVARS" | head -n 1)"
else
  read -rsp "DB 앱 계정(patchstep_app) 비밀번호 입력(화면에 표시되지 않음): " DB_PASSWORD
  echo
fi

if [[ ! "$DB_PASSWORD" =~ ^[A-Za-z0-9_.@%+=-]{16,64}$ ]]; then
  DB_PASSWORD=""
  echo "비밀번호 형식이 variables.tf 검증식(16~64자, 허용 문자)과 맞지 않는다 — 중단" >&2
  exit 1
fi

umask 077
WORK="$(mktemp -d)"
cleanup() {
  if [[ -f "$WORK/secret.env" ]]; then
    shred -u "$WORK/secret.env" 2>/dev/null || rm -f "$WORK/secret.env"
  fi
  rm -rf "$WORK"
  DB_PASSWORD=""
}
trap cleanup EXIT

{
  printf 'DB_PASSWORD=%s\n' "$DB_PASSWORD"
  printf 'SIGNING_KEY=%s\n' "$(openssl rand -hex 32)"
  printf 'DEPLOY_TOKEN=%s\n' "$(openssl rand -hex 24)"
} > "$WORK/secret.env"
DB_PASSWORD=""

kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f - >/dev/null
# 서버 측 apply: 클라이언트 측 apply는 객체 전체(값 포함)를 last-applied-configuration 어노테이션에 복제해
# `kubectl describe secret` 출력에까지 base64 값이 드러난다. managedFields에는 필드 이름만 남는다.
kubectl -n "$NS" create secret generic "$SECRET" \
  --from-env-file="$WORK/secret.env" \
  --dry-run=client -o yaml | kubectl apply --server-side --field-manager=create-app-secret -f - >/dev/null
echo "Secret/${SECRET} 생성·갱신 완료 (ns ${NS}, 키 3개: DB_PASSWORD·SIGNING_KEY·DEPLOY_TOKEN — 값 미출력)"

if [[ "$RESTART" == "true" ]]; then
  if kubectl -n "$NS" get deploy/patchstep-api >/dev/null 2>&1; then
    kubectl -n "$NS" rollout restart deploy/patchstep-api >/dev/null
    echo "deploy/patchstep-api rollout restart 요청"
  else
    echo "deploy/patchstep-api 없음 — 재시작 건너뜀"
  fi
fi
