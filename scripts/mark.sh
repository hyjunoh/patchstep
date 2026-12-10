#!/usr/bin/env bash
# 장애 대응 시각을 timeline.csv에 기록한다. 출처: 강의 자산 ../lab1/week13-sre/scripts/mark.sh (본인 PC에서 실행하도록 주석만 변경)
# 변경: P3 AIOps 진단 및 S1·S2·S4 절차 기록을 위해 허용 라벨에 AI진단시작|AI진단완료|증거보존|알림미발화|부하시작|부하종료 추가 (종료 코드: 0 성공, 1 라벨 오류 / 의존: date)
# 사용: TIMELINE=scenarios/S1-outage/timeline.csv bash scripts/mark.sh 주입|감지|완화|복구|AI진단시작|AI진단완료|증거보존|알림미발화|부하시작|부하종료 [메모]
set -euo pipefail

LABEL="${1:-}"
NOTE="${2:-}"
FILE="${TIMELINE:-timeline.csv}"

case "$LABEL" in
  주입|감지|완화|복구|AI진단시작|AI진단완료|증거보존|알림미발화|부하시작|부하종료) ;;
  *) echo "사용: $0 주입|감지|완화|복구|AI진단시작|AI진단완료|증거보존|알림미발화|부하시작|부하종료 [메모]" >&2; exit 1 ;;
esac

[ -f "$FILE" ] || echo "time_utc,label,note" > "$FILE"
TS="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
echo "${TS},${LABEL},${NOTE}" >> "$FILE"
echo "${TS} ${LABEL} ${NOTE}  -> ${FILE}"
