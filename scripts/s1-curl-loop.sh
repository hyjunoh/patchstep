#!/usr/bin/env bash
# S1 측정용 1초 주기 curl 루프 (본인 PC → VPN → edge-nginx). 로그에는 IP를 남기지 않는다.
# 사용: bash scripts/s1-curl-loop.sh <로그.csv> [경로=/api/v1/manifest] [최대초=900] [최소초=0]
# 출력 CSV: time_utc,http_code,time_total_s,x_cache_status (curl --max-time 2 초과·연결 실패는 000)
#   x_cache_status: 엣지 Nginx X-Cache-Status 헤더(HIT·MISS·EXPIRED·STALE 등, 없으면 빈 값) — P4 S1 stale 비교용으로 열 추가.
#   s1-summary.py는 열 이름으로 읽으므로 예전 3열 로그와 함께 쓸 수 있다.
#   경로에 ?nocache=1을 붙이면 엣지 L1 캐시를 건너뛴다(proxy_cache_bypass $arg_nocache) — 파드 페일오버 측정용.
# 종료: 최소초가 지난 뒤, 비 200을 한 번이라도 관찰했고 연속 60회 200이면 자동 종료, 또는 최대초 경과
#       (개선 후 측정은 워커 정지 중에도 서비스가 먼저 회복되므로 최소초로 Start 이후까지 기록한다)
set -u
LOG="${1:?로그 경로 필요}"; URL_PATH="${2:-/api/v1/manifest}"; MAX_S="${3:-900}"; MIN_S="${4:-0}"
EDGE_IP="${EDGE_IP:-$(terraform -chdir="${TF_DIR:-terraform}" output -raw edge_nginx_ip)}"
[[ "$EDGE_IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "edge IP 조회 실패" >&2; exit 2; }
mkdir -p "$(dirname "$LOG")"
echo "time_utc,http_code,time_total_s,x_cache_status" > "$LOG"
start=$(date +%s); seen_fail=0; ok_run=0; n=0; fails=0
while :; do
  t0=$(date +%s%N)
  ts=$(date -u +%Y-%m-%dT%H:%M:%S.%3NZ)
  r=$(curl -s -o /dev/null -w '%{http_code}|%{time_total}|%header{x-cache-status}' --max-time 2 "http://${EDGE_IP}${URL_PATH}")
  IFS='|' read -r code tt xcs <<< "$r"
  xcs="${xcs//[^A-Z]/}"
  echo "${ts},${code},${tt},${xcs}" >> "$LOG"
  n=$((n + 1))
  if [[ "$code" == "200" ]]; then ok_run=$((ok_run + 1)); else seen_fail=1; ok_run=0; fails=$((fails + 1)); fi
  if (( seen_fail == 1 && ok_run >= 60 && $(date +%s) - start >= MIN_S )); then echo "장애 뒤 연속 200 60회 — 종료"; break; fi
  if (( $(date +%s) - start >= MAX_S )); then echo "최대 ${MAX_S}초 경과 — 종료"; break; fi
  el=$(( ($(date +%s%N) - t0) / 1000000 ))
  if (( el < 1000 )); then sleep "0.$(printf '%03d' $((1000 - el)))"; fi
done
echo "요청 ${n}건, 비 200 ${fails}건, 로그 ${LOG}"
