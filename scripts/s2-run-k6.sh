#!/usr/bin/env bash
# Patchstep(패치스텝) P4-상 S2 성장 시나리오 k6 Job 실행·대기·결과 수집 스크립트
# 사용: bash scripts/s2-run-k6.sh before|after [실행 이름]  (저장소 루트 기준으로 동작)
# 종료 코드:
#   0  Job 완료 및 결과 수집 성공 (k6 thresholds 미달로 Job이 Failed여도 결과 수집 성공 시 0)
#   1  사전 확인 실패, 실행 오류, 타임아웃 또는 결과 수집 실패
#   2  사용법 또는 인자 형식 오류
# 의존 명령: kubectl, terraform, perl, date
set -euo pipefail

readonly NAMESPACE="loadtest"
readonly SCRIPT_FILE="tests/k6-s2.js"
readonly JOB_MANIFEST="tests/k6-job.yaml"
readonly MARK_SCRIPT="scripts/mark.sh"
readonly MASK_SCRIPT="scripts/masked-logs.sh"
readonly OUT_DIR="scenarios/S2-growth"
readonly TIMELINE_FILE="${OUT_DIR}/timeline.csv"
readonly POLL_INTERVAL_S=10
readonly POLL_MAX_S=900
readonly MEM_LIMIT_PCT=85
readonly RF_SAMPLE_MAX=10

usage() {
  cat >&2 <<'EOF'
사용법:
  bash scripts/s2-run-k6.sh before|after [실행 이름]

설명:
  저장소 루트에서 실행합니다.
  - 첫 번째 인자: before 또는 after
  - 두 번째 인자(선택): 실행 이름(소문자·숫자·하이픈, 미지정 시 UTC 시각 YYYYMMDD-HHMMSS)
  - 대상 주소(EDGE_IP)는 환경변수 또는 terraform output(edge_nginx_ip)으로 조회하며 출력하지 않습니다.
EOF
}

require_cmd() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    printf '오류: 필수 명령을 찾을 수 없습니다: %s\n' "$cmd" >&2
    exit 1
  fi
}

require_file() {
  local path="$1"
  if [ ! -f "$path" ] || [ ! -r "$path" ]; then
    printf '오류: 필수 파일이 없습니다(%s). 저장소 루트에서 실행하세요.\n' "$path" >&2
    exit 1
  fi
}

# IPv4 형식 및 옥텟 범위(0~255)를 검증한다(값은 출력하지 않음).
is_valid_ipv4() {
  local ip="$1"
  if [[ ! "$ip" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
    return 1
  fi
  local o1 o2 o3 o4
  IFS='.' read -r o1 o2 o3 o4 <<< "$ip"
  if (( 10#$o1 > 255 || 10#$o2 > 255 || 10#$o3 > 255 || 10#$o4 > 255 )); then
    return 1
  fi
  return 0
}

# kubectl top node 출력에서 5번째 컬럼(MEMORY%) 숫자만 추출한다.
extract_mem_pct() {
  local perl_prog
  IFS= read -r -d '' perl_prog <<'PERL_EOF' || true
if (/^\S+\s+\S+\s+\S+\s+\S+\s+([0-9]+)%/) {
  print $1;
  exit 0;
}
PERL_EOF
  perl -ne "$perl_prog"
}

# k6-job.yaml에서 첫 번째 YAML 문서(Namespace)만 추출한다.
extract_namespace_yaml() {
  local perl_prog
  IFS= read -r -d '' perl_prog <<'PERL_EOF' || true
last if /^---\s*$/;
print;
PERL_EOF
  perl -ne "$perl_prog" "$JOB_MANIFEST"
}

# k6-job.yaml의 자리표시자를 환경변수 값으로 메모리 치환해 표준 출력으로 보낸다(파일 미생성).
render_job_manifest() {
  local job_name="$1"
  local target_url="$2"
  local perl_prog
  IFS= read -r -d '' perl_prog <<'PERL_EOF' || true
s/__JOB_NAME__/$ENV{K6_JOB_NAME_SUB}/g;
s/__TARGET_URL__/$ENV{K6_TARGET_URL_SUB}/g;
PERL_EOF
  K6_JOB_NAME_SUB="$job_name" K6_TARGET_URL_SUB="$target_url" \
    perl -pe "$perl_prog" "$JOB_MANIFEST"
}

# 마스킹된 k6 로그의 'Request Failed' 경고 줄을 개수·오류 종류별 개수·앞 RF_SAMPLE_MAX줄 표본으로 요약한다.
# 사용자 결정 8-②(PROGRESS): 개선 전 실행에서 실패·타임아웃마다 경고가 한 줄씩 쌓여 로그가 수만 줄이 되는 것을 막는다(Claude 추가).
# 나머지 줄(k6 요약·K6_SUMMARY_JSON 포함)은 마스킹 뒤 순서 그대로 둔다.
# 주의: kubelet 컨테이너 로그 회전(기본 10Mi) 때문에 경고가 아주 많으면 앞부분이 잘려 request_failed_lines가 적게 셀 수 있다.
#       실패 건수의 기준값은 항상 K6_SUMMARY_JSON(status·failed_rate)이다.
summarize_k6_log() {
  local perl_prog
  IFS= read -r -d '' perl_prog <<'PERL_EOF' || true
if (/msg="Request Failed"/) {
  $total++;
  my $k = 'other';
  if (/timeout|deadline exceeded/i) { $k = 'timeout'; }
  elsif (/connection refused/i) { $k = 'refused'; }
  elsif (/connection reset/i) { $k = 'reset'; }
  elsif (/\bEOF\b/) { $k = 'eof'; }
  elsif (/no route to host|network is unreachable/i) { $k = 'unreachable'; }
  $kind{$k}++;
  push @samples, $_ if @samples < $ENV{K6_RF_SAMPLE_MAX};
  next;
}
push @rest, $_;
END {
  $total += 0;
  my @ks = sort keys %kind;
  print "# [요약] k6 'Request Failed' 경고 줄은 저장 전에 요약했다(개수·종류·앞부분 표본).\n";
  print "request_failed_lines=$total\n";
  print "request_failed_by_kind=" . (@ks ? join(',', map { "$_:$kind{$_}" } @ks) : 'none') . "\n";
  print "request_failed_samples=" . scalar(@samples) . "\n";
  print @samples;
  print "# [본문] 위 경고를 뺀 나머지 줄(마스킹 뒤 순서 유지)\n";
  print @rest;
}
PERL_EOF
  K6_RF_SAMPLE_MAX="$RF_SAMPLE_MAX" perl -ne "$perl_prog"
}

# 마스킹된 로그에서 마지막 K6_SUMMARY_JSON 한 줄의 JSON 본문만 추출한다.
extract_summary_json() {
  local log_file="$1"
  local perl_prog
  IFS= read -r -d '' perl_prog <<'PERL_EOF' || true
if (/^K6_SUMMARY_JSON\s+(\{.*\})\s*$/) {
  $json = $1;
}
END {
  if (defined $json) {
    print $json;
    exit 0;
  }
  exit 1;
}
PERL_EOF
  perl -ne "$perl_prog" "$log_file"
}

main() {
  if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
    usage
    exit 2
  fi

  local stage="$1"
  case "$stage" in
    before|after) ;;
    *)
      printf '오류: 첫 번째 인자는 before 또는 after만 허용합니다.\n' >&2
      usage
      exit 2
      ;;
  esac

  local run_name
  if [ "$#" -eq 2 ] && [ -n "$2" ]; then
    run_name="$2"
  else
    run_name="$(date -u +%Y%m%d-%H%M%S)"
  fi

  if [[ ! "$run_name" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]]; then
    printf '오류: 실행 이름은 소문자·숫자·하이픈(-)만 허용하며 시작/끝은 영숫자여야 합니다: %s\n' "$run_name" >&2
    exit 2
  fi

  local job_name="k6-s2-${stage}-${run_name}"
  if (( ${#job_name} > 63 )); then
    printf '오류: 생성될 Job 이름이 63자를 초과합니다(%d자): %s\n' "${#job_name}" "$job_name" >&2
    exit 2
  fi

  # 1. 사전 확인(실패 시 Job을 만들지 않고 즉시 종료)
  require_file "$SCRIPT_FILE"
  require_file "$JOB_MANIFEST"
  require_file "$MARK_SCRIPT"
  require_file "$MASK_SCRIPT"

  require_cmd kubectl
  require_cmd terraform
  require_cmd perl

  local edge_ip="${EDGE_IP:-}"
  if [ -z "$edge_ip" ]; then
    edge_ip="$(terraform -chdir="${TF_DIR:-terraform}" output -raw edge_nginx_ip 2>/dev/null || true)"
  fi
  edge_ip="${edge_ip//$'\r'/}"

  if ! is_valid_ipv4 "$edge_ip"; then
    printf '오류: EDGE_IP를 조회할 수 없거나 올바른 IPv4 형식이 아닙니다.\n' >&2
    exit 1
  fi

  local core_ops_nodes
  core_ops_nodes="$(kubectl get nodes -l role=core-ops --no-headers -o custom-columns=':metadata.name' 2>/dev/null || true)"
  core_ops_nodes="${core_ops_nodes//$'\r'/}"
  if [ -z "$core_ops_nodes" ]; then
    printf '오류: role=core-ops 라벨을 가진 노드를 찾을 수 없습니다.\n' >&2
    exit 1
  fi

  local core_ops_node
  IFS=$'\n' read -r core_ops_node <<< "$core_ops_nodes"

  local top_line
  top_line="$(kubectl top node "$core_ops_node" --no-headers 2>/dev/null || true)"
  top_line="${top_line//$'\r'/}"
  if [ -z "$top_line" ]; then
    printf '오류: role=core-ops 노드의 메모리 사용률(kubectl top node)을 조회할 수 없습니다.\n' >&2
    exit 1
  fi

  local mem_pct
  mem_pct="$(printf '%s\n' "$top_line" | extract_mem_pct || true)"
  if [[ ! "$mem_pct" =~ ^[0-9]+$ ]]; then
    printf '오류: role=core-ops 노드의 메모리 사용률을 파싱할 수 없습니다.\n' >&2
    exit 1
  fi

  # 메모리 사용률 숫자만 출력한다.
  printf '사전 확인: core-ops 노드 메모리 사용률 %s%% (중단 기준 %s%% 이상)\n' "$mem_pct" "$MEM_LIMIT_PCT"
  if (( 10#$mem_pct >= MEM_LIMIT_PCT )); then
    printf '오류: core-ops 노드 메모리 사용률이 %s%%로 %s%% 이상입니다. 부하 시험을 중단합니다.\n' "$mem_pct" "$MEM_LIMIT_PCT" >&2
    exit 1
  fi

  if kubectl get job "$job_name" -n "$NAMESPACE" >/dev/null 2>&1; then
    printf '오류: 네임스페이스 %s에 같은 이름의 Job(%s)이 이미 존재합니다.\n' "$NAMESPACE" "$job_name" >&2
    exit 1
  fi

  # 2. Namespace 및 ConfigMap 적용
  extract_namespace_yaml | kubectl apply -f -

  kubectl create configmap k6-s2-script \
    --from-file=k6-s2.js="$SCRIPT_FILE" \
    -n "$NAMESPACE" \
    --dry-run=client -o yaml \
    | kubectl apply -f -

  # 3. Job 적용(치환 결과를 파일로 남기지 않음) 및 시작 시각 기록
  local target_url="http://${edge_ip}"
  render_job_manifest "$job_name" "$target_url" | kubectl apply -f -

  local start_epoch
  local start_iso
  start_epoch="$(date -u +%s)"
  start_iso="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

  mkdir -p "$OUT_DIR"
  TIMELINE="$TIMELINE_FILE" bash "$MARK_SCRIPT" 부하시작 "${stage} ${run_name}"

  # 4. Job 완료 또는 실패까지 폴링(10초 간격, 최대 900초, 상태만 출력)
  local elapsed=0
  local job_state="Pending"
  local status_line complete_cond failed_cond active_cnt succeeded_cnt failed_cnt

  while (( elapsed <= POLL_MAX_S )); do
    status_line="$(kubectl get job "$job_name" -n "$NAMESPACE" \
      -o jsonpath='{.status.conditions[?(@.type=="Complete")].status}|{.status.conditions[?(@.type=="Failed")].status}|{.status.active}|{.status.succeeded}|{.status.failed}' \
      2>/dev/null || true)"
    status_line="${status_line//$'\r'/}"

    complete_cond=""
    failed_cond=""
    active_cnt=""
    succeeded_cnt=""
    failed_cnt=""
    IFS='|' read -r complete_cond failed_cond active_cnt succeeded_cnt failed_cnt <<< "$status_line" || true

    if [ "$complete_cond" = "True" ] || { [[ "$succeeded_cnt" =~ ^[0-9]+$ ]] && (( 10#$succeeded_cnt >= 1 )); }; then
      job_state="Complete"
      printf '[%3ds] Job 상태: %s\n' "$elapsed" "$job_state"
      break
    fi

    if [ "$failed_cond" = "True" ] || { [[ "$failed_cnt" =~ ^[0-9]+$ ]] && (( 10#$failed_cnt >= 1 )); }; then
      job_state="Failed"
      printf '[%3ds] Job 상태: %s\n' "$elapsed" "$job_state"
      break
    fi

    if [[ "$active_cnt" =~ ^[0-9]+$ ]] && (( 10#$active_cnt >= 1 )); then
      job_state="Running"
    else
      job_state="Pending"
    fi
    printf '[%3ds] Job 상태: %s\n' "$elapsed" "$job_state"

    if (( elapsed >= POLL_MAX_S )); then
      job_state="Timeout"
      break
    fi

    sleep "$POLL_INTERVAL_S"
    elapsed=$((elapsed + POLL_INTERVAL_S))
  done

  local end_epoch
  local end_iso
  end_epoch="$(date -u +%s)"
  end_iso="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

  TIMELINE="$TIMELINE_FILE" bash "$MARK_SCRIPT" 부하종료 "${stage} ${run_name} (${job_state})"

  # 5. 결과 수집(반드시 masked-logs.sh --stdin 경유 → 경고 요약 뒤 저장, 원문은 디스크에 남기지 않음; Job은 ttl로 자동 정리)
  local base_path="${OUT_DIR}/k6-${stage}-${run_name}"
  local log_file="${base_path}.log"
  local tmp_log="${base_path}.log.tmp"
  local summary_file="${base_path}-summary.json"
  local window_file="${base_path}-window.txt"

  # k6 컨테이너의 실제 시작·종료 시각(이미지 pull·Pending 제외). PromQL 피크 창 기준으로 쓴다(교차 검토 H-04, Claude 추가).
  # 피크 창은 시나리오 정의(램프 240초 → 480 RPS 유지 180초)에서 계산한 근사값이며 k6 초기화 지연 수 초를 포함한다.
  local pod_times k6_started="" k6_finished="" k6_started_epoch="unknown" k6_finished_epoch="unknown"
  pod_times="$(kubectl get pods -n "$NAMESPACE" -l "job-name=${job_name}" \
    -o jsonpath='{.items[0].status.containerStatuses[0].state.terminated.startedAt}|{.items[0].status.containerStatuses[0].state.terminated.finishedAt}' \
    2>/dev/null || true)"
  pod_times="${pod_times//$'\r'/}"
  IFS='|' read -r k6_started k6_finished <<< "$pod_times" || true
  if [ -n "$k6_started" ]; then
    k6_started_epoch="$(date -u -d "$k6_started" +%s 2>/dev/null || echo unknown)"
  fi
  if [ -n "$k6_finished" ]; then
    k6_finished_epoch="$(date -u -d "$k6_finished" +%s 2>/dev/null || echo unknown)"
  fi

  {
    printf 'job_name=%s\n' "$job_name"
    printf 'stage=%s\n' "$stage"
    printf 'run_name=%s\n' "$run_name"
    printf 'job_state=%s\n' "$job_state"
    printf 'start_utc=%s\n' "$start_iso"
    printf 'start_epoch=%s\n' "$start_epoch"
    printf 'end_utc=%s\n' "$end_iso"
    printf 'end_epoch=%s\n' "$end_epoch"
    printf 'duration_s=%s\n' "$((end_epoch - start_epoch))"
    printf 'k6_started_utc=%s\n' "${k6_started:-unknown}"
    printf 'k6_started_epoch=%s\n' "$k6_started_epoch"
    printf 'k6_finished_utc=%s\n' "${k6_finished:-unknown}"
    printf 'k6_finished_epoch=%s\n' "$k6_finished_epoch"
    if [[ "$k6_started_epoch" =~ ^[0-9]+$ ]]; then
      printf 'peak_start_epoch=%s\n' "$((k6_started_epoch + 240))"
      printf 'peak_end_epoch=%s\n' "$((k6_started_epoch + 420))"
    else
      printf 'peak_start_epoch=unknown\npeak_end_epoch=unknown\n'
    fi
  } > "$window_file"

  if [ "$job_state" = "Timeout" ]; then
    printf '오류: Job(%s)이 최대 대기 시간(%d초) 내에 끝나지 않았습니다.\n' "$job_name" "$POLL_MAX_S" >&2
    exit 1
  fi

  # 임시 파일에 쓰고 파이프라인 전체가 성공했을 때만 옮긴다 — 실패 시 깨진 로그를 남기지 않는다(교차 검토 H-08).
  if ! kubectl logs "job/${job_name}" -n "$NAMESPACE" 2>&1 \
    | bash "$MASK_SCRIPT" --stdin | summarize_k6_log > "$tmp_log"; then
    rm -f "$tmp_log"
    printf '오류: Job(%s) 로그 수집 또는 마스킹에 실패했습니다(원인 확인: kubectl logs job/%s -n %s — 출력에 대상 주소가 있으니 저장하지 않는다).\n' \
      "$job_name" "$job_name" "$NAMESPACE" >&2
    exit 1
  fi
  mv -f "$tmp_log" "$log_file"

  local summary_json
  summary_json="$(extract_summary_json "$log_file" || true)"
  if [ -z "$summary_json" ]; then
    printf '오류: 로그에서 K6_SUMMARY_JSON 요약을 찾지 못했습니다(%s).\n' "$log_file" >&2
    exit 1
  fi
  printf '%s\n' "$summary_json" > "$summary_file"

  if [ "$job_state" = "Failed" ]; then
    printf '알림: Job(%s)이 Failed 상태로 종료되었으나(예: k6 thresholds 미달 — 개선 전 예상 동작) 결과 수집을 완료했습니다.\n' "$job_name"
  else
    printf '완료: Job(%s)이 정상 종료되었고 결과 수집을 완료했습니다.\n' "$job_name"
  fi
  printf '저장 파일:\n  - 로그(마스킹·경고 요약): %s\n  - 요약 JSON: %s\n  - 조회 구간: %s\n' "$log_file" "$summary_file" "$window_file"
}

main "$@"
