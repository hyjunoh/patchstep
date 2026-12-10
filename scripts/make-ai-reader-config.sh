#!/usr/bin/env bash
# ServiceAccount 토큰으로 전용 kubeconfig를 만든다. 토큰은 화면에 출력하지 않는다.
# 출처: 강의 자산 week14-incident/aiops/make-kubeconfig.sh — 사용자가 복사(결정 5: 파일 이름 make-ai-reader-config.sh).
#   Claude 수정: 기본 네임스페이스 patchstep, 클러스터 이름 patchstep, 머리 주석. 토큰 처리 로직은 원본 그대로.
# 본인 PC(VPN 연결)에서 관리자 kubeconfig를 KUBECONFIG로 지정한 셸에서 실행한다. 결과 파일은 저장소 밖 ~/.kube/에 생긴다.
# 사용: NS=patchstep bash scripts/make-ai-reader-config.sh [SA 이름, 기본 ai-reader] [유효 시간, 기본 2h]
#   S1·S4 착수 직전마다 다시 발급한다(작업 규칙 6번). 내용은 열어 보지 않는다.
# 환경변수 API_SERVER: PC에서 닿는 API 서버 주소로 바꿀 때만 준다. 예: API_SERVER=https://<API 서버 주소>:6443
#   ai-reader -> ~/.kube/ai-reader.config
set -euo pipefail

SA="${1:-ai-reader}"
DURATION="${2:-2h}"
NS="${NS:-patchstep}"
OUT="$HOME/.kube/${SA}.config"

# 입력 검사(Claude 수정, 교차 검토 A-13): SA 이름이 경로가 되므로 형식을 제한한다
if ! [[ "$SA" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]]; then
  echo "오류: SA 이름은 소문자·숫자·- 만 허용한다: $SA" >&2; exit 2
fi
# 관리자 kubeconfig에서 도는지 확인 — ai-reader 설정으로 잘못 돌면 토큰 발급 권한이 없다
if [ "$(kubectl auth can-i create serviceaccounts --subresource=token -n "$NS" 2>/dev/null || true)" != "yes" ]; then
  echo "오류: 현재 KUBECONFIG로는 $NS 의 SA 토큰을 발급할 수 없다. 관리자 kubeconfig를 KUBECONFIG로 지정하고 다시 실행한다" >&2; exit 1
fi

# umask를 디렉터리 생성보다 먼저 건다(Claude 수정, 교차 검토 A-12)
umask 077
mkdir -p "$HOME/.kube"

# 현재 컨텍스트(관리자)에서 서버 주소와 CA를 읽는다
SERVER="${API_SERVER:-$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.server}')}"
[ -n "$SERVER" ] || { echo "오류: 현재 컨텍스트에서 API 서버 주소를 읽지 못했다" >&2; exit 1; }
CA_DATA="$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')"
CA_FILE="$(mktemp)"
trap 'rm -f "$CA_FILE"' EXIT
if [ -n "$CA_DATA" ]; then
  # macOS 구버전은 -D, 그 외는 -d
  printf '%s' "$CA_DATA" | { base64 -d 2>/dev/null || base64 -D; } > "$CA_FILE"
else
  cp "$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority}')" "$CA_FILE"
fi

# 토큰은 변수에만 두고 출력하지 않는다
TOKEN="$(kubectl -n "$NS" create token "$SA" --duration="$DURATION")"

rm -f "$OUT"
kubectl config --kubeconfig="$OUT" set-cluster patchstep --server="$SERVER" \
  --certificate-authority="$CA_FILE" --embed-certs=true >/dev/null
kubectl config --kubeconfig="$OUT" set-credentials "$SA" --token="$TOKEN" >/dev/null
kubectl config --kubeconfig="$OUT" set-context "$SA" --cluster=patchstep --user="$SA" --namespace="$NS" >/dev/null
kubectl config --kubeconfig="$OUT" use-context "$SA" >/dev/null
chmod 600 "$OUT"
unset TOKEN

# 서버 주소의 호스트 부분은 가려서 출력한다(로그·AI 입력에 사설 IP를 남기지 않는다 — Claude 수정)
case "$SERVER" in
  *://127.0.0.1*|*://localhost*) echo "경고: 서버 주소가 루프백이다. PC에서 닿는 주소로 API_SERVER=... 를 주고 다시 만든다" >&2 ;;
esac
echo "서버 주소: $(printf '%s' "$SERVER" | sed -E 's#//[^:/]+#//****#')   # PC에서 이 주소로 닿아야 한다(VPN 연결 상태)"
# 출력에는 사용자 홈 절대 경로 대신 $HOME 표기를 쓴다(Claude 수정)
OUT_SHOW="\$HOME/.kube/${SA}.config"
echo "생성: $OUT_SHOW (유효 $DURATION, 권한 600). 내용은 열어 보지 않는다."
echo "확인(5종): KUBECONFIG=$OUT_SHOW kubectl auth can-i ... -n $NS"
echo "  get pods                          # yes"
echo "  get pods --subresource=log        # yes"
echo "  delete pods                       # no"
echo "  create pods --subresource=exec    # no"
echo "  get secrets                       # no (사람이 별도 터미널에서 확인)"
