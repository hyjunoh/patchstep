#!/usr/bin/env bash
# SLO 규칙 정적 검사·단위 시험(promtool, 클러스터 접속 없음)
#   1) k8s/observability/slo-rules.yaml(PrometheusRule)의 spec 아래를 꺼내 promtool 규칙 파일 형식으로 만든다
#   2) promtool check rules(문법·식) → promtool test rules(tests/slo-rules.test.yaml 합성 시계열로 알림 시각 검증)
# 사용: bash tests/slo-rules-test.sh   (Docker 필요. 이미지는 클러스터 Prometheus와 같은 버전으로 고정)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROM_IMAGE="${PROM_IMAGE:-quay.io/prometheus/prometheus:v3.16.0}"
RULES="$ROOT/k8s/observability/slo-rules.yaml"
TESTS="$ROOT/tests/slo-rules.test.yaml"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
# mktemp -d는 0700이다. Prometheus 이미지는 nobody(65534)로 돌아 Linux(CI 러너)에서는 읽지 못한다(Docker Desktop은 권한 무시)
chmod 0755 "$work"

# spec: 다음 줄부터 들여쓰기 2칸을 벗겨 groups:를 최상위로 올린다(주석·빈 줄은 promtool이 무시)
awk 'f { sub(/^  /, ""); print } /^spec:[[:space:]]*$/ { f = 1 }' "$RULES" > "$work/slo-rules.rules.yaml"
if ! grep -q '^groups:' "$work/slo-rules.rules.yaml"; then
  echo "slo-rules.yaml에서 spec.groups를 꺼내지 못했다" >&2
  exit 1
fi
cp "$TESTS" "$work/slo-rules.test.yaml"
chmod 0644 "$work/slo-rules.rules.yaml" "$work/slo-rules.test.yaml"

# Git Bash(Windows)에서는 Docker에 Windows 경로를 넘긴다
host_dir="$work"
if pwd -W >/dev/null 2>&1; then
  host_dir="$(cd "$work" && pwd -W)"
fi

run_promtool() {
  MSYS_NO_PATHCONV=1 docker run --rm --entrypoint /bin/promtool \
    -v "${host_dir}:/w:ro" -w /w "$PROM_IMAGE" "$@"
}

run_promtool check rules slo-rules.rules.yaml
run_promtool test rules slo-rules.test.yaml
