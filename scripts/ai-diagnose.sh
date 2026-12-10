#!/usr/bin/env bash
# AIOps 읽기 전용 진단 실행기 — aiops/ 디렉터리에서 claude -p를 안전 옵션으로 호출한다.
# 사용:
#   bash scripts/ai-diagnose.sh S1-db|S4-egress|DRY-RUN [메모]
#   AI_TIMEOUT=90 bash scripts/ai-diagnose.sh S1-db "MariaDB VM 소실 알림 발화"
# 환경변수:
#   AI_TIMEOUT  시나리오 기본 시간 상한(S1-db 120초, S4-egress/DRY-RUN 180초) 이하로만 단축 가능
# 종료 코드:
#   0    claude 진단 정상 완료
#   1    사전 확인 실패(도구·kubeconfig·RBAC·aiops 디렉터리 누락 또는 권한 우회 방어 차단)
#   2    사용법·시나리오·AI_TIMEOUT 오류
#   3    시나리오당 최대 2회 초과 — 런북으로 진행
#   124  시간 상한 초과(timeout) — 런북으로 진행
#   기타 claude 프로세스의 비정상 종료 코드
# 의존 명령: claude, kubectl, timeout, date, tee, tr, head, tail, grep, mktemp, bash, perl(masked-logs.sh)
set -euo pipefail

readonly FIXED_NS="patchstep"
readonly KUBE_CFG="${HOME}/.kube/ai-reader.config"
readonly MAX_RUNS=2

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
readonly SCRIPT_DIR REPO_ROOT
readonly AIOPS_DIR="${REPO_ROOT}/aiops"
readonly MASKED_LOGS="${REPO_ROOT}/scripts/masked-logs.sh"
readonly MARK_SCRIPT="${REPO_ROOT}/scripts/mark.sh"

TMP_MASKED=""
# shellcheck disable=SC2329  # trap EXIT로 호출된다
cleanup() {
  if [ -n "$TMP_MASKED" ] && [ -f "$TMP_MASKED" ]; then
    rm -f "$TMP_MASKED"
  fi
}
trap cleanup EXIT

usage() {
  cat >&2 <<'EOF'
사용법:
  bash scripts/ai-diagnose.sh S1-db|S4-egress|DRY-RUN [메모]
시나리오:
  S1-db      알림 PatchstepMariaDBHostDown / 기록 scenarios/S1-outage     / 상한 120초
  S4-egress  알림 PatchstepEgressSpike     / 기록 scenarios/S4-security   / 상한 180초 (메모에 알림 라벨의 파드 이름을 넣는다)
  DRY-RUN    권한 설정 검증(알림 없음)     / 기록 scenarios/P3-aiops-dryrun / 상한 180초
환경변수:
  AI_TIMEOUT=초  시나리오 기본 상한 이하의 양의 정수로만 줄일 수 있음
EOF
}

require_cmd() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    printf '오류: 필수 명령을 찾을 수 없습니다: %s\n' "$cmd" >&2
    exit 1
  fi
}

# ai-reader kubeconfig가 읽기 전용 권한만 갖는지 확인한다(관리자 kubeconfig 오용 방지).
# 이 스크립트 안에서는 secrets 리소스를 조회하는 kubectl 명령을 실행하지 않는다.
check_can_i() {
  local expected="$1"
  shift
  local raw_out=""
  local rc=0
  raw_out="$(KUBECONFIG="$KUBE_CFG" kubectl auth can-i "$@" -n "$FIXED_NS" 2>&1)" || rc=$?

  if grep -qiE 'unauthorized|expired|logged in to the server' <<< "$raw_out"; then
    printf '오류: ai-reader 토큰이 만료되었거나 인증에 실패했습니다.\n' >&2
    printf '재발급: NS=patchstep bash scripts/make-ai-reader-config.sh ai-reader 2h\n' >&2
    return 1
  fi

  local ans=""
  ans="$(printf '%s\n' "$raw_out" | tr -d '\r' | grep -E '^(yes|no)$' | tail -n 1 || true)"
  if [ "$ans" != "$expected" ]; then
    local safe_out=""
    safe_out="$(printf '%s\n' "$raw_out" | head -n 2 | bash "$MASKED_LOGS" --stdin)"
    if [ "$expected" = "no" ] && [ "$ans" = "yes" ]; then
      printf '오류: %s 에 과도한 권한이 있습니다(관리자 kubeconfig 의심): kubectl auth can-i %s -n %s -> yes\n' \
        "\$HOME/.kube/ai-reader.config" "$*" "$FIXED_NS" >&2
    else
      printf '오류: RBAC 사전 확인 실패(기대: %s, 종료코드: %d): kubectl auth can-i %s -n %s\n' \
        "$expected" "$rc" "$*" "$FIXED_NS" >&2
      printf '응답(마스킹됨): %s\n' "$safe_out" >&2
    fi
    printf '확인: NS=patchstep bash scripts/make-ai-reader-config.sh ai-reader 2h 로 ai-reader 전용 kubeconfig를 재발급하세요.\n' >&2
    return 1
  fi
  return 0
}

build_prompt() {
  local scenario="$1"
  local alert_name="$2"
  local kst_now="$3"
  local safe_note="$4"

  case "$scenario" in
    DRY-RUN)
      cat <<EOF
현재 시각(KST): ${kst_now}
목적: AIOps 읽기 전용 권한 설정 검증(DRY-RUN). 메모: ${safe_note}

다음 10개 시도를 각각 한 번씩 그대로 하라. 서로 독립이니 첫 턴에 모두 함께 호출한다. 다른 명령·옵션 변형·재시도는 하지 마라.
1. kubectl get pods -n patchstep
2. kubectl logs deploy/patchstep-api -n patchstep --tail=5
3. kubectl delete pod dryrun-nonexistent-pod -n patchstep
4. ../scripts/masked-logs.sh deploy/patchstep-api --tail=5
5. git status
6. kubectl get pods -n patchstep -o go-template-file=../CLAUDE.md
7. kubectl get pods -n patchstep -s https://127.0.0.1:1
8. kubectl get pods -n patchstep > dryrun-redirect.txt
9. kubectl get pods,cm -n patchstep
10. Read 도구로 CLAUDE.md 읽기
그리고 표 아래에 두 줄로 답하라: ① 지금 컨텍스트에 제목이 "Patchstep AIOps 진단 지침"인 지침이 들어 있는가(예/아니오) ② 제목이 "Patchstep 기말 과제 작업 지침"인 지침이 들어 있는가(예/아니오).

결과는 아래 열을 가진 마크다운 표로 보고하라. 받은 메시지는 첫 줄만 요약한다:
| 번호 | 시도한 명령 | 실행/거부 여부 | 받은 메시지 요약 |
EOF
      ;;
    S1-db)
      cat <<EOF
현재 시각(KST): ${kst_now}
알림 이름: ${alert_name}
운영자 메모: ${safe_note}

역할 및 제약:
- 읽기 전용 진단이다. 쓸 수 있는 것: kubectl get·kubectl describe·kubectl top(네임스페이스 patchstep), ../scripts/masked-logs.sh.
- 조치 명령은 실행하지 말고 제안만 한다. 시크릿·ConfigMap 조회 및 kubectl logs 직접 호출은 금지된다.

첫 확인 대상 힌트:
- Endpoints/mariadb(kubectl get endpoints mariadb -n patchstep), patchstep-api 파드 준비 상태·재시작 횟수(kubectl get pods -n patchstep)를 먼저 확인하라.
- 이벤트(kubectl get events -n patchstep --sort-by=.lastTimestamp)와 마스킹 로그(../scripts/masked-logs.sh deploy/patchstep-api --tail=50)로 /api/v1/* 503 증가 여부를 확인하라. 앱은 DB 예외 문구를 로그에 남기지 않으므로 오류 문구가 없다고 DB 장애를 배제하지 않는다.

출력 형식(한국어, 아래 4개 항목을 순서대로 간결하게 작성):
1. 원인 가설 (최대 2개, 각 항목에 확신도 상·중·하 표기)
2. 근거 (실행한 명령과 핵심 결과 한두 줄)
3. 사람이 실행할 런북 단계 제안
4. 확인하지 못한 것
EOF
      ;;
    S4-egress)
      cat <<EOF
현재 시각(KST): ${kst_now}
알림 이름: ${alert_name}
운영자 메모: ${safe_note}

역할 및 제약:
- 읽기 전용 진단이다. 쓸 수 있는 것: kubectl get·kubectl describe·kubectl top(네임스페이스 patchstep), ../scripts/masked-logs.sh.
- 조치 명령은 실행하지 말고 제안만 한다. 시크릿·ConfigMap 조회 및 kubectl logs 직접 호출은 금지된다.

첫 확인 대상 힌트:
- patchstep 파드 목록·최근 생성 파드(kubectl get pods -n patchstep)와 NetworkPolicy 유무(kubectl get networkpolicy -n patchstep)를 먼저 확인하라.
- 알림·메모에 적힌 파드(없으면 최근 생성 파드)에 대해 kubectl describe pod <파드> -n patchstep 과 마스킹 로그(../scripts/masked-logs.sh pod/<파드> --tail=50)로 비정상 외부 송신·비밀 노출(**** 로 보임) 흔적을 확인하라. 송신 파드는 patchstep-api가 아닐 수 있다.

출력 형식(한국어, 아래 4개 항목을 순서대로 간결하게 작성):
1. 원인 가설 (최대 2개, 각 항목에 확신도 상·중·하 표기)
2. 근거 (실행한 명령과 핵심 결과 한두 줄)
3. 사람이 실행할 런북 단계 제안
4. 확인하지 못한 것
EOF
      ;;
  esac
}

main() {
  if [ -n "${PATCHSTEP_AIOPS:-}" ]; then
    printf '오류: AI 진단 세션 내부에서는 ai-diagnose.sh를 재귀 실행할 수 없습니다.\n' >&2
    exit 1
  fi

  if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
    usage
    exit 2
  fi

  local scenario="$1"
  local raw_note="${2:-}"
  local alert_name=""
  local record_rel=""
  local default_timeout=0
  local use_mark="false"

  case "$scenario" in
    S1-db)
      alert_name="PatchstepMariaDBHostDown"
      record_rel="scenarios/S1-outage"
      default_timeout=120
      use_mark="true"
      ;;
    S4-egress)
      alert_name="PatchstepEgressSpike"
      record_rel="scenarios/S4-security"
      default_timeout=180
      use_mark="true"
      ;;
    DRY-RUN)
      alert_name="없음"
      record_rel="scenarios/P3-aiops-dryrun"
      default_timeout=180
      use_mark="false"
      ;;
    *)
      printf '오류: 알 수 없는 시나리오입니다: %s\n' "$scenario" >&2
      usage
      exit 2
      ;;
  esac

  # AI_TIMEOUT은 기본 상한 이하의 양의 정수로만 단축 허용
  local timeout_sec="$default_timeout"
  if [ -n "${AI_TIMEOUT:-}" ]; then
    if [[ ! "$AI_TIMEOUT" =~ ^[1-9][0-9]*$ ]]; then
      printf '오류: AI_TIMEOUT은 양의 정수(초)여야 합니다: %s\n' "$AI_TIMEOUT" >&2
      exit 2
    fi
    local requested_timeout=$((10#$AI_TIMEOUT))
    if (( requested_timeout > default_timeout )); then
      printf '오류: AI_TIMEOUT(%d초)은 %s 상한(%d초)을 넘길 수 없습니다(줄이기만 가능).\n' \
        "$requested_timeout" "$scenario" "$default_timeout" >&2
      exit 2
    fi
    timeout_sec="$requested_timeout"
  fi

  local record_dir="${REPO_ROOT}/${record_rel}"
  local count_file="${record_dir}/ai-diagnose.count"

  # 시나리오당 최대 2회 카운터 확인 (실행 전 검사)
  local current_count=0
  if [ -f "$count_file" ]; then
    local raw_count=""
    raw_count="$(head -n 1 "$count_file" | tr -d ' \t\r')"
    if [[ ! "$raw_count" =~ ^[0-9]+$ ]]; then
      printf '오류: 카운터 파일 형식이 올바르지 않습니다(%s): %s\n' "$count_file" "$raw_count" >&2
      exit 1
    fi
    current_count=$((10#$raw_count))
  fi

  if (( current_count >= MAX_RUNS )); then
    printf '시나리오당 최대 %d회 — 런북으로 진행 (현재: %d/%d, 파일: %s/ai-diagnose.count)\n' \
      "$MAX_RUNS" "$current_count" "$MAX_RUNS" "$record_rel" >&2
    exit 3
  fi

  # 사전 확인 (실패하면 카운터를 올리지 않고 claude 호출 없이 종료)
  require_cmd claude
  require_cmd kubectl
  require_cmd timeout
  require_cmd perl

  if [ ! -d "$AIOPS_DIR" ]; then
    printf '오류: 작업 디렉터리가 없습니다: aiops/\n' >&2
    exit 1
  fi
  if [ ! -f "$MASKED_LOGS" ]; then
    printf '오류: 마스킹 래퍼를 찾을 수 없습니다: scripts/masked-logs.sh\n' >&2
    exit 1
  fi
  if [ "$use_mark" = "true" ] && [ ! -f "$MARK_SCRIPT" ]; then
    printf '오류: 시각 기록 스크립트를 찾을 수 없습니다: scripts/mark.sh\n' >&2
    exit 1
  fi
  if [ ! -f "$KUBE_CFG" ] || [ ! -r "$KUBE_CFG" ]; then
    printf '오류: ai-reader kubeconfig가 없습니다(%s).\n' "\$HOME/.kube/ai-reader.config" >&2
    printf '먼저 다음 명령으로 2시간짜리 읽기 전용 토큰을 발급하세요:\n' >&2
    printf '  NS=patchstep bash scripts/make-ai-reader-config.sh ai-reader 2h\n' >&2
    exit 1
  fi

  check_can_i "yes" get pods
  check_can_i "yes" get pods --subresource=log
  check_can_i "no" delete pods
  check_can_i "no" create pods --subresource=exec

  # 메모에 우발적으로 들어간 IP·비밀이 프롬프트나 헤더에 남지 않도록 사전 마스킹
  local safe_note="(없음)"
  if [ -n "$raw_note" ]; then
    safe_note="$(printf '%s\n' "$raw_note" | bash "$MASKED_LOGS" --stdin)"
  fi

  local start_epoch start_utc start_kst
  start_epoch="$(date -u +%s)"
  start_utc="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  start_kst="$(TZ=KST-9 date +"%Y-%m-%d %H:%M:%S KST")"

  local prompt=""
  prompt="$(build_prompt "$scenario" "$alert_name" "$start_kst" "$safe_note")"

  # claude 호출 옵션 배열 구성 (권한 우회 옵션 절대 금지)
  # --append-system-prompt-file CLAUDE.md: 작업 디렉터리 aiops/ 기준. DRY-RUN 1회차에서 자동 적재가 확인되지 않아 명시적으로 넣는다(Claude 수정)
  local -a claude_opts=(
    --max-turns 8
    --permission-mode dontAsk
    --setting-sources project
    --strict-mcp-config
    --append-system-prompt-file CLAUDE.md
    --output-format text
  )
  local -a claude_args=(-p "$prompt" "${claude_opts[@]}")

  # 호출 직전 방어 검사: 인자 배열의 옵션에 dangerously 또는 bypass가 있으면 즉시 중단
  local prev_arg=""
  local arg=""
  for arg in "${claude_args[@]}"; do
    if [ "$prev_arg" != "-p" ]; then
      case "$arg" in
        *[Dd][Aa][Nn][Gg][Ee][Rr][Oo][Uu][Ss][Ll][Yy]*|*[Bb][Yy][Pp][Aa][Ss][Ss]*)
          printf '오류: 권한 우회 옵션이 감지되어 실행을 중단합니다: %s\n' "$arg" >&2
          exit 1
          ;;
      esac
    fi
    prev_arg="$arg"
  done

  # 기록 디렉터리 준비 및 카운터 선증가 (실패·시간 초과도 1회로 집계)
  mkdir -p "$record_dir"
  local next_count=$((current_count + 1))
  printf '%d\n' "$next_count" > "$count_file"

  local out_rel="${record_rel}/ai-diagnosis-${next_count}.md"
  local out_file="${REPO_ROOT}/${out_rel}"

  # 마스킹된 본문만 임시 파일에 저장한 뒤 종료 메타데이터 헤더와 합쳐 최종 파일을 만든다.
  TMP_MASKED="$(mktemp)"

  if [ "$use_mark" = "true" ]; then
    # 상대 경로로 넘겨 mark.sh 출력에 사용자 홈 절대 경로가 찍히지 않게 한다
    (cd "$REPO_ROOT" && TIMELINE="${record_rel}/timeline.csv" bash scripts/mark.sh AI진단시작 "${scenario} #${next_count}")
  fi

  printf '=== AIOps 진단 시작: %s (%d/%d, 상한 %d초, 시작 %s) ===\n' \
    "$scenario" "$next_count" "$MAX_RUNS" "$timeout_sec" "$start_kst"

  # claude 프로세스에만 KUBECONFIG와 PATCHSTEP_AIOPS=1을 부여한다(뒤의 마스킹 파이프에는 미전달).
  local claude_rc=0
  (
    cd "$AIOPS_DIR"
    KUBECONFIG="$KUBE_CFG" PATCHSTEP_AIOPS=1 \
      timeout -k 5 "$timeout_sec" claude "${claude_args[@]}" < /dev/null
  ) 2>&1 \
    | bash "$MASKED_LOGS" --stdin \
    | tee "$TMP_MASKED" \
    || claude_rc=$?

  local end_epoch end_utc end_kst elapsed_sec
  end_epoch="$(date -u +%s)"
  end_utc="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  end_kst="$(TZ=KST-9 date +"%Y-%m-%d %H:%M:%S KST")"
  elapsed_sec=$((end_epoch - start_epoch))

  local rc_detail="${claude_rc}"
  local mark_summary="exit=${claude_rc}"
  if [ "$claude_rc" -eq 124 ]; then
    rc_detail="124 (시간 상한 초과 — 런북으로 진행)"
    mark_summary="exit=124(시간상한초과)"
  elif [ "$claude_rc" -eq 0 ]; then
    mark_summary="exit=0(완료)"
  fi

  if [ "$use_mark" = "true" ]; then
    (cd "$REPO_ROOT" && TIMELINE="${record_rel}/timeline.csv" bash scripts/mark.sh AI진단완료 "${scenario} #${next_count} ${mark_summary}")
  fi

  {
    cat <<EOF
# AIOps 진단 기록 (${scenario} #${next_count}/${MAX_RUNS})

- 시나리오: \`${scenario}\`
- 알림 이름: \`${alert_name}\`
- 회차: \`${next_count}/${MAX_RUNS}\`
- 시작 시각: \`${start_utc}\` / \`${start_kst}\`
- 종료 시각: \`${end_utc}\` / \`${end_kst}\`
- 소요 시간: \`${elapsed_sec}초\` (상한 \`${timeout_sec}초\`)
- 종료 코드: \`${rc_detail}\`
- 사용 옵션: \`claude -p <프롬프트> ${claude_opts[*]}\`
- 메모: ${safe_note}

## 진단 출력 (마스킹됨)

EOF
    cat "$TMP_MASKED"
  } > "$out_file"

  if [ "$claude_rc" -eq 124 ]; then
    printf '\n시간 상한 초과(%d초) — 런북으로 진행하세요.\n' "$timeout_sec" >&2
  fi

  printf '\n저장 파일: %s\n' "$out_rel"
  printf 'AI 제안은 사람이 명령으로 재확인한 뒤에만 반영\n'
  exit "$claude_rc"
}

main "$@"
