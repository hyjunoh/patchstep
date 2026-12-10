#!/usr/bin/env bash
# 마스킹 로그 래퍼 — patchstep 네임스페이스 파드/디플로이먼트 로그에서 민감 정보를 ****로 치환해 반환한다.
# 쓰임:
#   1) 로그 모드 (AI 진단 중 kubectl logs 대체):
#      bash scripts/masked-logs.sh <대상> [--tail=N] [--since=기간] [-c 컨테이너] [--previous]
#      대상: deploy/이름, deployment/이름, pod/이름, 또는 파드 이름 (소문자·숫자·-·.)
#   2) 자가 점검 모드 (더미 시크릿 마스킹 및 비훼손 항목 검증):
#      bash scripts/masked-logs.sh --self-test
#   3) 표준 입력 마스킹 모드 (증거 사본 생성 및 ai-diagnose.sh 출력 마스킹, PATCHSTEP_AIOPS 설정 시 거부):
#      bash scripts/masked-logs.sh --stdin < raw.log > masked.log
# 종료 코드:
#   0  정상 완료 (또는 --self-test PASS)
#   1  실행 오류 (kubeconfig 누락, 의존 명령 누락, kubectl 실패, 또는 --self-test FAIL)
#   2  허용되지 않은 인자/옵션/대상 또는 AI 진단 중 --stdin 호출 거부
# 의존 명령: perl, tail, kubectl(로그 모드에서만)
set -euo pipefail

readonly FIXED_NS="patchstep"
readonly KUBE_CFG="${HOME}/.kube/ai-reader.config"
readonly MAX_LINES=100
TAIL_LINES="$MAX_LINES"

usage() {
  cat >&2 <<'EOF'
사용법:
  masked-logs.sh <대상> [--tail=N] [--since=기간] [-c 컨테이너] [--previous]
  masked-logs.sh --self-test
  masked-logs.sh --stdin
설명:
  <대상>은 deploy/<이름>, deployment/<이름>, pod/<이름>, 또는 파드 이름(소문자·숫자·-·.)만 허용합니다.
  네임스페이스는 patchstep, kubeconfig는 $HOME/.kube/ai-reader.config로 고정되며 최대 100줄만 반환합니다.
EOF
}

require_cmd() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    printf '오류: 필수 명령을 찾을 수 없습니다: %s\n' "$cmd" >&2
    exit 1
  fi
}

# 표준 입력을 받아 민감 정보(비밀·토큰·자격 URL·IP·이메일·사용자 홈 경로)를 ****로 치환한다.
# Git Bash와 Ubuntu 모두에서 동일하게 동작하도록 perl 5 정규식을 사용한다.
# 한계:
#   - 비정형 텍스트에 키 이름 없이 흩어진 임의 비밀번호나 Base64 인코딩된 비밀은 탐지하지 못한다.
#   - 여러 줄에 걸친 PEM 개인키 본문(-----BEGIN ...----- 다음 줄들)은 첫 줄 키-값 외에 추가 규칙이 필요하다.
#   - 공백 구분 키-값은 앞에 -/--가 붙은 옵션 형태만 가린다("password hunter2" 같은 문장형은 놓친다).
#   - IPv6는 시각(12:30:45)·MAC 주소를 망가뜨리지 않도록 :: 포함 형태와 8그룹 전체 형태만 마스킹한다.
#     영역 식별자(%eth0 등)는 남을 수 있으며, 16진 문자로만 이루어진 :: 토큰은 오탐 가능성이 있다.
mask() {
  local perl_script
  IFS= read -r -d '' perl_script <<'PERL_EOF' || true
# 1. URL 자격 증명 (://user:pass@ -> ://****:****@)
s#([A-Za-z][A-Za-z0-9+.-]*://)([^/\s\@\x27":]+):([^/\s\@\x27"]+)\@#${1}****:****\@#g;

# 2. S4 주입용 더미 시크릿 전체 (DUMMY_[A-Z0-9_]+)
s#\bDUMMY_[A-Z0-9_]+\b#****#g;

# 3. JWT (eyJ로 시작하는 점 세 조각)
s#(?<![A-Za-z0-9_-])eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_=-]+#****#g;

# 4. 알려진 토큰 접두사 (Docker Hub, GitHub, AWS)
s#(?<![A-Za-z0-9_])(?:dckr_pat_[A-Za-z0-9_-]+|gh[pousr]_[A-Za-z0-9_]+|github_pat_[A-Za-z0-9_]+|AKIA[0-9A-Z]{12,})#****#g;

# 5. Bearer 토큰 및 Authorization 헤더 (키와 스킴은 남기고 자격 값만 치환)
s#(\bBearer[ \t]+)(?:"[^"\r\n]*"|\x27[^\x27\r\n]*\x27|[^\s,;)}\]"\x27&]+)#${1}****#gi;
s#((?:"|\x27)?\bauthorization(?:"|\x27)?[ \t]*[:=][ \t]*(?:"|\x27)?(?:Basic|Token)[ \t]+)(?:"[^"\r\n]*"|\x27[^\x27\r\n]*\x27|[^\s,;)}\]"\x27&]+)#${1}****#gi;
s#((?:"|\x27)?\bauthorization(?:"|\x27)?[ \t]*[:=][ \t]*)(?!(?:"|\x27)?(?:Bearer|Basic|Token)\b)(?:"[^"\r\n]*"|\x27[^\x27\r\n]*\x27|[^\s,;)}\]"\x27&]+)#${1}****#gi;

# 6. 비밀 키-값 쌍 (=, :, 공백 구분 및 따옴표 값 포함; 키 이름은 유지)
my $kv = q{(?:db[_ -]?password|signing[_ -]?key|deploy[_ -]?token|private[_ -]?key|access[_ -]?key|api[_ -]?key|apikey|password|passwd|pwd|secret|token|credential)};
s#((?<![A-Za-z0-9_.-])(?:"|\x27)?[A-Za-z0-9_.-]*$kv[A-Za-z0-9_-]*(?:"|\x27)?[ \t]*[:=][ \t]*)(?:"[^"\r\n]*"|\x27[^\x27\r\n]*\x27|[^\s,;)}\]"\x27&]+)#${1}****#gi;
# 공백 구분은 명령줄 옵션 형태(-password 값, --token 값)만 — 일반 문장("token expired")까지 가리면 진단이 어려워진다(Claude 수정)
s#((?<![A-Za-z0-9_.-])-{1,2}$kv[ \t]+)(?:"[^"\r\n]*"|\x27[^\x27\r\n]*\x27|(?![=:])[^\s,;)}\]"\x27&]+)#${1}****#gi;

# 7. 이메일 주소
s#(?<![A-Za-z0-9._%+-])[A-Za-z0-9._%+-]+\@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+(?![A-Za-z0-9.-])#****#g;

# 8. IPv4 전체 (사설·공인 구분 없음)
s#(?<![0-9.])(?:(?:25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])\.){3}(?:25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])(?![0-9.])#****#g;

# 9. IPv6 (시각 12:30:45·MAC을 훼손하지 않는 범위: :: 포함 16진 형태 및 8그룹 전체 형태)
s#(?<![A-Za-z0-9_:])::(?:ffff:)?\*\*\*\*(?![A-Za-z0-9_:])#****#gi;
s#(?<![A-Za-z0-9_:])(?:[0-9a-fA-F]{1,4}:){1,7}:(?:[0-9a-fA-F]{1,4}(?::[0-9a-fA-F]{1,4})*)?(?![A-Za-z0-9_:])#****#g;
s#(?<![A-Za-z0-9_:])::(?:[0-9a-fA-F]{1,4}:){0,6}[0-9a-fA-F]{1,4}(?![A-Za-z0-9_:])#****#g;
s#(?<![A-Za-z0-9_:])(?:[0-9a-fA-F]{1,4}:){7}[0-9a-fA-F]{1,4}(?![A-Za-z0-9_:])#****#g;

# 10. 사용자 홈 경로의 사용자 이름 부분 (Linux, macOS, Windows 슬래시/이중백슬래시/백슬래시, Git Bash)
s#(?<![A-Za-z0-9_.-])(/home/)([^/\s\x27":;,)>\]\\]+)#${1}****#g;
s#(?<![A-Za-z0-9_.-])((?:/[A-Za-z])?/Users/)([^/\s\x27":;,)>\]\\]+)#${1}****#gi;
s#([A-Za-z]:/Users/)([^/\s\x27":;,)>\]\\]+)#${1}****#gi;
s#([A-Za-z]:\\\\Users\\\\)([^\\\s\x27":;,)>\]/]+)#${1}****#gi;
s#([A-Za-z]:\\Users\\)([^\\\s\x27":;,)>\]/]+)#${1}****#gi;
PERL_EOF
  perl -pe "$perl_script"
}

run_self_test() {
  require_cmd perl

  local total=0
  local failed=0

  # 민감 정보가 제거되고 기대 패턴(예: ****)이 남는지 검사한다.
  check_masked() {
    local desc="$1"
    local input="$2"
    local forbidden="$3"
    local expected="$4"
    local out=""
    out="$(printf '%s\n' "$input" | mask)"
    total=$((total + 1))

    if [[ "$out" == *"$forbidden"* ]] || [[ "$out" != *"$expected"* ]]; then
      failed=$((failed + 1))
      printf '[FAIL] %-28s | 결과: %s\n' "$desc" "$out"
    else
      printf '[PASS] %-28s | 결과: %s\n' "$desc" "$out"
    fi
  }

  # 진단용 정상 문자열이 훼손되지 않고 그대로 남는지 검사한다.
  check_preserved() {
    local desc="$1"
    local input="$2"
    local must_keep="$3"
    local out=""
    out="$(printf '%s\n' "$input" | mask)"
    total=$((total + 1))

    if [[ "$out" != *"$must_keep"* ]]; then
      failed=$((failed + 1))
      printf '[FAIL] %-28s | 결과: %s\n' "$desc" "$out"
    else
      printf '[PASS] %-28s | 결과: %s\n' "$desc" "$out"
    fi
  }

  # gitleaks 오탐 방지를 위해 토큰 접두사와 저엔트로피 더미 본문을 실행 중에 이어 붙인다.
  local s4_dummy="DUMMY""_PATCH_KEY_ROTATE_01"
  local v_pw="dummy_pass_0001"
  local v_db="dummy_db_pw_0002"
  local v_sig="dummy_sign_0003"
  local v_dep="dummy_deploy_0004"
  local v_api="dummy_apikey_0005"
  local v_sec="dummy_secret_0006"
  local v_br="dummy_bearer_0007"
  local v_jwt="ey""Jaaaaaaaaaaaaaaaa.eyJbbbbbbbbbbbbbbbb.cccccccccccccccc"
  local v_url_user="sample_db_user"
  local v_url_pass="dummy_url_pw_0008"
  local v_dckr="dckr_""pat_DUMMY00000000000000000000"
  local v_ghp="gh""p_DUMMY0000000000000000000000000000"
  local v_ghpat="github_""pat_DUMMY000000_DUMMY0000000000"
  local v_akia="AK""IA0000DUMMY0000001"
  # 실제 대역과 겹치지 않게 실행 중에 조립한 더미 사설 주소(Claude 수정)
  local v_priv_ip="10.0.0."'1''7'
  local v_doc_ip="203.0.113.42"
  local v_email="ops.sample@example.invalid"
  local v_user="sampleuser"
  local v_sha="0123456789abcdef0123456789abcdef01234567"

  printf '=== masked-logs.sh --self-test 시작 ===\n'

  # 마스킹 대상 시험
  check_masked "S4 더미 키(DUMMY_ 접두)" "leaked key=${s4_dummy} detected" "$s4_dummy" "****"
  check_masked "password=값" "login password=${v_pw} failed" "$v_pw" "password=****"
  check_masked "DB_PASSWORD=따옴표 값" "env DB_PASSWORD=\"${v_db}\" loaded" "$v_db" "DB_PASSWORD=****"
  check_masked "SIGNING_KEY: 값" "config SIGNING_KEY: ${v_sig}" "$v_sig" "SIGNING_KEY: ****"
  check_masked "DEPLOY_TOKEN=값" "hook DEPLOY_TOKEN=${v_dep}" "$v_dep" "DEPLOY_TOKEN=****"
  check_masked "api key: 값" "header api key: ${v_api}" "$v_api" "api key: ****"
  check_masked "secret: 값" "vault secret: ${v_sec}" "$v_sec" "secret: ****"
  check_masked "--password 값(옵션형)" "mysqldump --password ${v_pw} patchstep" "$v_pw" "--password ****"
  check_masked "Authorization Bearer" "Authorization: Bearer ${v_br}" "$v_br" "Authorization: Bearer ****"
  check_masked "JWT 토큰" "token_payload ${v_jwt} end" "$v_jwt" "****"
  check_masked "URL 자격(user:pass@)" "mysql://${v_url_user}:${v_url_pass}@db.local:3306/patchstep" "$v_url_pass" "mysql://****:****@db.local:3306/patchstep"
  check_masked "Docker Hub 토큰 접두사" "registry auth ${v_dckr}" "$v_dckr" "****"
  check_masked "GitHub ghp_ 토큰" "git cred ${v_ghp}" "$v_ghp" "****"
  check_masked "GitHub fine-grained 토큰" "git cred ${v_ghpat}" "$v_ghpat" "****"
  check_masked "AWS AKIA 접두사" "aws key ${v_akia}" "$v_akia" "****"
  check_masked "사설 IPv4" "connect failed to ${v_priv_ip}:3306" "$v_priv_ip" "****:3306"
  check_masked "임의 IPv4(문서용 대역)" "egress attempt ${v_doc_ip}:19999" "$v_doc_ip" "****:19999"
  check_masked "이메일 주소" "alert recipient=${v_email}" "$v_email" "****"
  check_masked "리눅스 홈 경로" "path=/home/${v_user}/.kube/config" "$v_user" "/home/****/.kube/config"
  check_masked "macOS 사용자 경로" "path=/Users/${v_user}/patchstep/app.log" "$v_user" "/Users/****/patchstep/app.log"
  check_masked "Windows 경로(백슬래시)" "path=C:\\Users\\${v_user}\\Documents\\log.txt" "$v_user" "C:\\Users\\****\\Documents\\log.txt"
  check_masked "Windows 경로(Git Bash)" "path=/c/Users/${v_user}/Documents/log.txt" "$v_user" "/c/Users/****/Documents/log.txt"

  # 비훼손(보존) 대상 시험
  check_preserved "시각 보존(12:30:45)" "INFO 12:30:45 health check ok" "12:30:45"
  check_preserved "UTC 타임스탬프 보존" "2026-12-10T12:30:45Z GET /healthz" "2026-12-10T12:30:45Z"
  check_preserved "HTTP 상태 200 보존" "GET /api/v1/manifest status=200 latency=12ms" "status=200"
  check_preserved "HTTP 상태 503 보존" "POST /api/v1/manifest status=503 upstream_err" "status=503"
  check_preserved "API 경로 보존" "request path=/api/v1/manifest ok" "/api/v1/manifest"
  check_preserved "40자리 커밋 SHA 보존" "image tag=${v_sha} deployed" "$v_sha"
  check_preserved "문장형 token 보존" "ai-reader token expired, reissue" "token expired"
  check_preserved "접근 로그 형식 보존" "GET /api/v1/manifest 503 12.3ms" "GET /api/v1/manifest 503 12.3ms"

  if [ "$failed" -eq 0 ]; then
    printf '=== 결과: PASS (%d/%d 통과) ===\n' "$total" "$total"
    return 0
  else
    printf '=== 결과: FAIL (%d건 실패 / 총 %d건) ===\n' "$failed" "$total"
    return 1
  fi
}

run_stdin_mode() {
  if [ -n "${PATCHSTEP_AIOPS:-}" ]; then
    printf '오류: AI 진단 실행 중(PATCHSTEP_AIOPS 설정됨)에는 --stdin 모드를 사용할 수 없습니다.\n' >&2
    exit 2
  fi
  require_cmd perl
  mask
}

# --tail 값을 검증하고 1~100 범위로 묶어 TAIL_LINES에 저장한다. 숫자가 아니면 종료 코드 2.
set_tail_lines() {
  local raw="$1"
  if [[ ! "$raw" =~ ^-?[0-9]+$ ]]; then
    printf '오류: --tail 값은 정수여야 합니다: %s\n' "$raw" >&2
    exit 2
  fi
  if [[ "$raw" == -* ]]; then
    TAIL_LINES="$MAX_LINES"
    return 0
  fi
  local num=$((10#$raw))
  if (( num < 1 || num > MAX_LINES )); then
    TAIL_LINES="$MAX_LINES"
  else
    TAIL_LINES="$num"
  fi
}

# 거부 목록 옵션을 이유와 함께 차단한다.
reject_forbidden_opt() {
  local opt="$1"
  local reason="$2"
  printf '오류: 옵션 %s 은(는) 사용할 수 없습니다 — %s\n' "$opt" "$reason" >&2
  exit 2
}

main() {
  if [ "$#" -eq 0 ]; then
    usage
    exit 2
  fi

  case "$1" in
    --self-test)
      if [ "$#" -ne 1 ]; then
        printf '오류: --self-test는 추가 인자를 받지 않습니다.\n' >&2
        exit 2
      fi
      local st_rc=0
      run_self_test || st_rc=$?
      exit "$st_rc"
      ;;
    --stdin)
      if [ "$#" -ne 1 ]; then
        printf '오류: --stdin은 추가 인자를 받지 않습니다.\n' >&2
        exit 2
      fi
      local in_rc=0
      run_stdin_mode || in_rc=$?
      exit "$in_rc"
      ;;
  esac

  # 로그 모드 인자 파싱 (허용 목록 방식)
  local target=""
  TAIL_LINES="$MAX_LINES"
  local since_val=""
  local container_name=""
  local previous_flag="false"

  while [ "$#" -gt 0 ]; do
    local arg="$1"
    case "$arg" in
      -n|--namespace|-n=*|--namespace=*|-A|--all-namespaces)
        reject_forbidden_opt "$arg" "네임스페이스는 ${FIXED_NS}로 고정되어 변경할 수 없습니다."
        ;;
      --kubeconfig|--kubeconfig=*|--context|--context=*|--user|--user=*|--token|--token=*|--as|--as=*|--server|--server=*)
        reject_forbidden_opt "$arg" "인증과 kubeconfig는 \$HOME/.kube/ai-reader.config로 고정됩니다."
        ;;
      -f|--follow|--follow=*)
        reject_forbidden_opt "$arg" "무한 스트리밍 로그는 허용되지 않습니다."
        ;;
      -l|--selector|-l=*|--selector=*)
        reject_forbidden_opt "$arg" "다수 파드 일괄 조회(-l/--selector)는 허용되지 않습니다."
        ;;
      --tail=*)
        set_tail_lines "${arg#--tail=}"
        shift
        ;;
      --tail)
        if [ "$#" -lt 2 ]; then
          printf '오류: --tail 뒤에 줄 수가 필요합니다.\n' >&2
          exit 2
        fi
        set_tail_lines "$2"
        shift 2
        ;;
      --since=*)
        since_val="${arg#--since=}"
        if [[ ! "$since_val" =~ ^[0-9]+[smh]$ ]]; then
          printf '오류: --since 값은 <숫자>[s|m|h] 형식만 허용합니다: %s\n' "$since_val" >&2
          exit 2
        fi
        shift
        ;;
      --since)
        if [ "$#" -lt 2 ]; then
          printf '오류: --since 뒤에 기간(<숫자>[s|m|h])이 필요합니다.\n' >&2
          exit 2
        fi
        since_val="$2"
        if [[ ! "$since_val" =~ ^[0-9]+[smh]$ ]]; then
          printf '오류: --since 값은 <숫자>[s|m|h] 형식만 허용합니다: %s\n' "$since_val" >&2
          exit 2
        fi
        shift 2
        ;;
      -c)
        if [ "$#" -lt 2 ]; then
          printf '오류: -c 뒤에 컨테이너 이름이 필요합니다.\n' >&2
          exit 2
        fi
        container_name="$2"
        if [[ ! "$container_name" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]]; then
          printf '오류: 허용되지 않은 컨테이너 이름입니다: %s\n' "$container_name" >&2
          exit 2
        fi
        shift 2
        ;;
      -c=*)
        container_name="${arg#-c=}"
        if [[ ! "$container_name" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]]; then
          printf '오류: 허용되지 않은 컨테이너 이름입니다: %s\n' "$container_name" >&2
          exit 2
        fi
        shift
        ;;
      --previous)
        previous_flag="true"
        shift
        ;;
      -*)
        printf '오류: 허용 목록에 없는 옵션입니다: %s\n' "$arg" >&2
        usage
        exit 2
        ;;
      *)
        if [ -n "$target" ]; then
          printf '오류: 조회 대상은 하나만 지정할 수 있습니다(중복 인자: %s).\n' "$arg" >&2
          exit 2
        fi
        if [[ ! "$arg" =~ ^((deploy|deployment|pod)/)?[a-z0-9][a-z0-9.-]*$ ]] || [[ "$arg" == *..* ]]; then
          printf '오류: 허용되지 않은 대상 형식입니다: %s (deploy/이름, deployment/이름, pod/이름 또는 파드 이름만 허용)\n' "$arg" >&2
          exit 2
        fi
        target="$arg"
        shift
        ;;
    esac
  done

  if [ -z "$target" ]; then
    printf '오류: 조회할 대상(deploy/이름, pod/이름 등)을 지정하세요.\n' >&2
    usage
    exit 2
  fi

  require_cmd perl
  require_cmd tail
  require_cmd kubectl

  if [ ! -f "$KUBE_CFG" ] || [ ! -r "$KUBE_CFG" ]; then
    printf '오류: ai-reader kubeconfig가 없습니다(%s).\n' "\$HOME/.kube/ai-reader.config" >&2
    printf '먼저 다음 명령으로 2시간짜리 읽기 전용 토큰을 발급하세요:\n' >&2
    printf '  NS=patchstep bash scripts/make-ai-reader-config.sh ai-reader 2h\n' >&2
    exit 1
  fi

  local -a kubectl_args=("--namespace=${FIXED_NS}" "--tail=${TAIL_LINES}")
  if [ -n "$since_val" ]; then
    kubectl_args+=("--since=${since_val}")
  fi
  if [ -n "$container_name" ]; then
    kubectl_args+=("-c" "$container_name")
  fi
  if [ "$previous_flag" = "true" ]; then
    kubectl_args+=("--previous")
  fi

  # 들어온 KUBECONFIG를 무시하고 ai-reader.config로 고정한다.
  # 오류 문구도 마스킹된 결과만 출력하고, 마지막에 tail -n 100으로 이중 상한을 건다.
  local rc=0
  KUBECONFIG="$KUBE_CFG" kubectl logs "${kubectl_args[@]}" "$target" 2>&1 \
    | mask \
    | tail -n "$MAX_LINES" || rc=$?
  exit "$rc"
}

main "$@"
