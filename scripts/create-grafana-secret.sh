#!/usr/bin/env bash
# Secret/grafana-admin(monitoring ns) 생성·갱신 — 사용자가 별도 터미널(Git Bash)에서 직접 실행한다.
# Grafana 관리자 비밀번호는 화면·명령줄 인자(--set)·로그·Git·values 파일에 남기지 않는다(M-16).
# kube-prometheus-stack은 grafana.admin.existingSecret=grafana-admin(키 admin-user·admin-password)으로 이 Secret만 참조한다.
#
# 사용법: bash scripts/create-grafana-secret.sh   (비밀번호를 두 번, 화면에 보이지 않게 입력)
# 환경 변수: KUBECONFIG(기본 ~/.kube/patchstep.config)
set -euo pipefail
set +x

NS="monitoring"
SECRET="grafana-admin"
export KUBECONFIG="${KUBECONFIG:-$HOME/.kube/patchstep.config}"

case "${1:-}" in
  "") ;;
  -h|--help) sed -n '2,7p' "$0"; exit 0 ;;
  *) echo "알 수 없는 옵션: $1" >&2; exit 2 ;;
esac

for c in kubectl mktemp; do
  command -v "$c" >/dev/null 2>&1 || { echo "필요한 명령 없음: $c" >&2; exit 2; }
done
[[ -f "$KUBECONFIG" ]] || { echo "KUBECONFIG 파일이 없다(경로만 확인, 내용은 읽지 않음)" >&2; exit 2; }

PW1=""; PW2=""
umask 077
WORK="$(mktemp -d)"
cleanup() {
  if [[ -f "$WORK/secret.env" ]]; then
    shred -u "$WORK/secret.env" 2>/dev/null || rm -f "$WORK/secret.env"
  fi
  rm -rf "$WORK"
  PW1=""; PW2=""
}
trap cleanup EXIT

read -rsp "Grafana admin 비밀번호 입력(화면에 표시되지 않음, 12~64자): " PW1; echo
read -rsp "한 번 더 입력: " PW2; echo
if [[ "$PW1" != "$PW2" ]]; then
  echo "두 입력이 다르다 — 중단" >&2
  exit 1
fi
# env 파일 한 줄에 안전하게 들어가는 문자만 허용(공백·따옴표·줄바꿈 제외)
if [[ ! "$PW1" =~ ^[A-Za-z0-9_.@%+=!#-]{12,64}$ ]]; then
  echo "비밀번호 형식 불일치(12~64자, 영숫자와 _.@%+=!#- 만 허용) — 중단" >&2
  exit 1
fi

{
  printf 'admin-user=%s\n' "admin"
  printf 'admin-password=%s\n' "$PW1"
} > "$WORK/secret.env"
PW1=""; PW2=""

kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply --server-side --field-manager=create-grafana-secret -f - >/dev/null
# 서버 측 apply: 클라이언트 측 apply의 last-applied-configuration 어노테이션에 값이 복제되는 것을 막는다(create-app-secret.sh와 같은 이유)
kubectl -n "$NS" create secret generic "$SECRET" \
  --from-env-file="$WORK/secret.env" \
  --dry-run=client -o yaml | kubectl apply --server-side --field-manager=create-grafana-secret -f - >/dev/null
echo "Secret/${SECRET} 생성·갱신 완료 (ns ${NS}, 키 2개: admin-user·admin-password — 값 미출력)"
