#!/usr/bin/env bash
# Patchstep(패치스텝) P5 전체 재생성(terraform destroy → apply) 뒤 빈 CKS 클러스터 부트스트랩 스크립트.
# 애드온·매니페스트·관측 스택·Argo CD GitOps·RBAC를 멱등하게 복구하고 단계별 UTC·소요 초를 기록한다.
#
# 사용법:
#   bash scripts/bootstrap-cluster.sh [--step 이름|all] [--dry-run]
#   bash scripts/bootstrap-cluster.sh --step labels --core-ops-node <노드명> --workload-node <노드명>
#
# 단계 순서 (all):
#   1. preflight      도구 버전(helm v3.22.0 고정)·kubeconfig·kubectl 연결·노드 3대 Ready 확인
#   2. labels         워커 2대 role=core-ops · role=workload 부여(기존 라벨 유지, 없으면 이름순 첫째=core-ops)
#   3. gateway        Envoy Gateway v1.8.6(OCI) + k8s/gateway 4종 적용 및 Programmed/롤아웃 대기
#   4. secrets-check  patchstep/patchstep-secret · monitoring/grafana-admin 존재만 확인(미존재 시 rc=3 중단)
#   5. observability  kps 94.6.0 · metrics-server 3.13.1 · slo-rules.yaml · Grafana SLO 대시보드 ConfigMap
#   6. argocd         Argo CD 10.2.2 + k8s/argocd/patchstep-app.yaml(AppProject·Application) 적용
#   7. rbac           k8s/rbac/rbac-readonly.yaml → rbac-remediate.yaml 적용
#   8. verify         Argo CD patchstep-app Synced/Healthy 대기 · patchstep 파드 Ready · kubectl get netpol -n patchstep
#
# 종료 코드:
#   0  모든 실행 단계 성공 (또는 --dry-run 정상 완료)
#   1  사전 확인 실패, Helm/kubectl 실행 오류, 검증 타임아웃 또는 불일치
#   2  사용법·옵션·인자 형식 오류
#   3  secrets-check에서 필수 Secret 미존재 — 사용자 별도 터미널에서 생성 스크립트 실행 필요
#
# 환경 변수:
#   KUBECONFIG           관리자 kubeconfig 경로 (기본: $HOME/.kube/patchstep.config, 읽기만·내용 출력 금지)
#   CORE_OPS_NODE        role=core-ops를 지정할 워커 노드 이름 (--core-ops-node가 우선)
#   WORKLOAD_NODE        role=workload를 지정할 워커 노드 이름 (--workload-node가 우선)
#   ARGOCD_WAIT_TIMEOUT  verify 단계 Argo CD Synced/Healthy 대기 상한 초 (기본: 300)
#   READY_WAIT_TIMEOUT   Gateway/Deployment/Pod Ready 대기 상한 초 (기본: 180)
#
# 주의:
#   - patchstep 앱은 helm으로 설치·업그레이드하지 않는다(docs/PROGRESS.md: Argo CD 전환 뒤 helm upgrade 금지).
#     공개 GitHub 저장소(k8s/patchstep)를 Argo CD Application/patchstep-app이 풀 방식으로 배포한다.
#   - scripts/sync-endpoints.sh --mode=workers --with-db-egress는 이 스크립트가 호출하지 않는다(끝에 안내).
#   - Secret 값·kubeconfig 내용·토큰은 출력·인자·로그에 남기지 않으며, IPv4는 출력에서 ****로 가린다.
#
# 의존 명령: kubectl, helm(v3.22.0 고정), date, sed, grep, tr, mktemp
set -euo pipefail
set +x

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
readonly SCRIPT_DIR REPO_ROOT

# ---------------------------------------------------------------------------
# 고정 버전·저장소 상수 (근거: evidence/P0-preflight.txt, P2-service-verify.txt,
# P3-observability-slo.txt, P3-cicd-argocd.txt, P4-security-access.txt, THIRD_PARTY.md)
# ---------------------------------------------------------------------------
readonly EXPECTED_HELM_VERSION="v3.22.0"
readonly EXPECTED_K8S_VERSION="v1.32.5"
readonly EXPECTED_NODE_COUNT=3
readonly EXPECTED_WORKER_COUNT=2

# Envoy Gateway v1.8.6: K8s v1.32 지원 마지막 계열(EOL 2026-11-08 경과 잔존 위험 — THIRD_PARTY.md·리포트 기재)
readonly ENVOY_GATEWAY_CHART="oci://docker.io/envoyproxy/gateway-helm"
readonly ENVOY_GATEWAY_VERSION="v1.8.6"

# 증거에는 차트 별칭만 있어 URL은 로컬 `helm repo list`와 대조해 확인했다(2026-12-12, Claude — 3개 모두 일치).
readonly KPS_REPO_NAME="prometheus-community"
readonly KPS_REPO_URL="https://prometheus-community.github.io/helm-charts"
readonly KPS_CHART_VERSION="94.6.0"

readonly METRICS_SERVER_REPO_NAME="metrics-server"
readonly METRICS_SERVER_REPO_URL="https://kubernetes-sigs.github.io/metrics-server/"
readonly METRICS_SERVER_CHART_VERSION="3.13.1"

readonly ARGOCD_REPO_NAME="argo"
readonly ARGOCD_REPO_URL="https://argoproj.github.io/argo-helm"
readonly ARGOCD_CHART_VERSION="10.2.2"

# 저장소 상대 경로(REPO_ROOT 기준 — Windows Git Bash에서 한글 상위 경로·사용자 경로 노출 방지)
readonly -a REQUIRED_FILES=(
  "k8s/gateway/envoyproxy.yaml"
  "k8s/gateway/gatewayclass.yaml"
  "k8s/gateway/gateway.yaml"
  "k8s/gateway/httproute.yaml"
  "k8s/observability/kps-values.yaml"
  "k8s/observability/metrics-server-values.yaml"
  "k8s/observability/slo-rules.yaml"
  "k8s/observability/grafana-dashboard.json"
  "k8s/argocd/values.yaml"
  "k8s/argocd/patchstep-app.yaml"
  "k8s/rbac/rbac-readonly.yaml"
  "k8s/rbac/rbac-remediate.yaml"
)

readonly -a ALL_STEPS=(
  "preflight"
  "labels"
  "gateway"
  "secrets-check"
  "observability"
  "argocd"
  "rbac"
  "verify"
)

# 실행 옵션 및 기본값
export KUBECONFIG="${KUBECONFIG:-${HOME}/.kube/patchstep.config}"
STEP_TARGET="all"
DRY_RUN="false"
CORE_OPS_NODE="${CORE_OPS_NODE:-}"
WORKLOAD_NODE="${WORKLOAD_NODE:-}"
ARGOCD_WAIT_TIMEOUT="${ARGOCD_WAIT_TIMEOUT:-300}"
READY_WAIT_TIMEOUT="${READY_WAIT_TIMEOUT:-180}"

TMP_DIR=""
STEP_SUMMARIES=()
TOTAL_START_UTC=""
TOTAL_START_EPOCH=0

# trap EXIT로 호출된다(SC2329 오탐 방지).
# shellcheck disable=SC2329
cleanup() {
  if [[ -n "${TMP_DIR:-}" && -d "$TMP_DIR" ]]; then
    rm -rf -- "$TMP_DIR"
  fi
}
trap cleanup EXIT

usage() {
  cat <<'EOF'
사용법:
  bash scripts/bootstrap-cluster.sh [--step 이름|all] [--dry-run]
                                    [--core-ops-node <노드명>] [--workload-node <노드명>]

옵션:
  --step 이름|all           실행할 단계 지정 (기본: all)
                            단계: preflight, labels, gateway, secrets-check,
                                  observability, argocd, rbac, verify
  --dry-run                 클러스터를 변경하지 않고 실행 예정 명령만 출력
  --core-ops-node <노드명>  labels 단계에서 role=core-ops를 부여할 워커 노드 지정
  --workload-node <노드명>  labels 단계에서 role=workload를 부여할 워커 노드 지정
  -h, --help                이 도움말 출력

환경 변수:
  KUBECONFIG                kubeconfig 경로 (기본: $HOME/.kube/patchstep.config)
  CORE_OPS_NODE             --core-ops-node 기본값
  WORKLOAD_NODE             --workload-node 기본값
  ARGOCD_WAIT_TIMEOUT       Argo CD Synced/Healthy 대기 초 (기본: 300)
  READY_WAIT_TIMEOUT        Gateway/Deployment/Pod 대기 초 (기본: 180)

종료 코드:
  0  성공 (또는 --dry-run 완료)
  1  사전 확인·실행·검증 실패
  2  사용법·인자 오류
  3  secrets-check에서 필수 Secret 미존재 (사용자 별도 터미널에서 생성 필요)
EOF
}

# 스트림 내 IPv4(선택적 /CIDR 포함)를 ****로 가리고, 사용자 이름이 든 홈 경로를 마스킹한다.
# 3자리 버전 문자열(예: v1.32.5, 94.6.0, 10.2.2)은 점이 2개라 영향받지 않는다.
mask_stream() {
  sed -E \
    -e 's/([0-9]{1,3}\.){3}[0-9]{1,3}(\/[0-9]{1,2})?/****/g' \
    -e 's#([A-Za-z]:[/\\]|/[a-zA-Z]/)Users[/\\][^/\\[:space:]"]+#\1Users/****#g' \
    -e 's#/home/[^/[:space:]"]+#/home/****#g'
}

# 단일 문자열에서 사용자 홈 경로와 IPv4를 가린다.
mask_text() {
  local text="$1"
  local tilde='~'
  if [[ -n "${HOME:-}" ]]; then
    text="${text//"$HOME"/$tilde}"
  fi
  if [[ "$text" =~ [0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3} ]] \
     || [[ "$text" == *"/Users/"* || "$text" == *"\\Users\\"* || "$text" == *"/home/"* ]]; then
    printf '%s\n' "$text" | mask_stream
  else
    printf '%s\n' "$text"
  fi
}

log() {
  printf '[bootstrap] %s\n' "$(mask_text "$*")"
}

warn() {
  printf '[bootstrap][경고] %s\n' "$(mask_text "$*")" >&2
}

err() {
  printf '[bootstrap][오류] %s\n' "$(mask_text "$*")" >&2
}

utc_now() {
  date -u +"%Y-%m-%dT%H:%M:%SZ"
}

epoch_now() {
  date -u +%s
}

# 로그 출력용 명령 문자열을 조합한다(경로·IPv4 마스킹 포함).
format_cmd() {
  local out="" arg shown
  for arg in "$@"; do
    shown="$arg"
    if [[ -n "${REPO_ROOT:-}" && "$shown" == "${REPO_ROOT}/"* ]]; then
      shown="${shown#"${REPO_ROOT}/"}"
    fi
    if [[ -n "${HOME:-}" && "$shown" == "${HOME}/"* ]]; then
      # 표시용 문자열이라 ~를 전개하지 않는다(의도)
      # shellcheck disable=SC2088
      shown="~/${shown#"${HOME}/"}"
    fi
    if [[ -z "$out" ]]; then
      out="$shown"
    else
      out="${out} ${shown}"
    fi
  done
  mask_text "$out"
}

# 명령 실행 래퍼: --dry-run이면 명령만 출력하고, 실제 실행 시 출력의 IPv4·사용자 경로를 가린다.
run_cmd() {
  local desc="$1"
  shift
  local cmd_str
  cmd_str="$(format_cmd "$@")"

  if [[ "$DRY_RUN" == "true" ]]; then
    log "[dry-run] (${desc}) ${cmd_str}"
    return 0
  fi

  local out_file="${TMP_DIR}/cmd.out"
  log "실행(${desc}): ${cmd_str}"
  if ! "$@" >"$out_file" 2>&1; then
    err "실패(${desc}):"
    mask_stream < "$out_file" >&2
    return 1
  fi
  if [[ -s "$out_file" ]]; then
    mask_stream < "$out_file"
  fi
  return 0
}

# 네임스페이스를 멱등하게 생성한다(stdin 리다이렉션으로 Windows 경로 변환 문제를 피한다).
ensure_namespace() {
  local ns="$1"
  if [[ "$DRY_RUN" == "true" ]]; then
    log "[dry-run] (네임스페이스 준비: ${ns}) kubectl create namespace ${ns} --dry-run=client -o yaml | kubectl apply -f -"
    return 0
  fi

  local ns_yaml="${TMP_DIR}/ns-${ns}.yaml"
  local ns_err="${TMP_DIR}/ns-${ns}.err"
  local out_file="${TMP_DIR}/ns-${ns}.out"

  if ! kubectl create namespace "$ns" --dry-run=client -o yaml >"$ns_yaml" 2>"$ns_err"; then
    err "네임스페이스 매니페스트 생성 실패(${ns}):"
    mask_stream < "$ns_err" >&2
    return 1
  fi
  if ! kubectl apply -f - < "$ns_yaml" >"$out_file" 2>&1; then
    err "네임스페이스 적용 실패(${ns}):"
    mask_stream < "$out_file" >&2
    return 1
  fi
  if [[ -s "$out_file" ]]; then
    mask_stream < "$out_file"
  fi
  return 0
}

require_cmd() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    err "필수 명령을 찾을 수 없다: ${cmd}"
    return 1
  fi
  return 0
}

# Helm v3.22.0 고정 확인 (docs/EXECUTION_PROMPT.md: Helm 4 호환 위험 회피)
check_helm_version() {
  local helm_ver
  helm_ver="$(helm version --short 2>&1 | tr -d '\r\n')" || {
    err "helm version --short 실행 실패"
    return 1
  }
  if [[ ! "$helm_ver" =~ ^v3\.22\.0([+-].*)?$ ]]; then
    err "Helm 버전이 고정값(${EXPECTED_HELM_VERSION})과 다르다: ${helm_ver}"
    err "Helm 4 호환 위험으로 반드시 ${EXPECTED_HELM_VERSION}을 사용해야 한다(docs/EXECUTION_PROMPT.md)."
    return 1
  fi
  log "Helm 버전 확인 완료: ${helm_ver}"
  return 0
}

# 워커 노드 role 라벨 멱등 적용(기존 값과 같으면 유지, 인자 지정 시에만 --overwrite 허용)
apply_worker_label() {
  local node="$1"
  local desired="$2"
  local current="$3"
  local explicit="$4"

  if [[ "$current" == "$desired" ]]; then
    log "기존 라벨 유지: ${node} (role=${desired})"
    return 0
  fi
  if [[ -z "$current" ]]; then
    run_cmd "워커 라벨 부여(${node} role=${desired})" kubectl label node "$node" "role=${desired}"
  elif [[ "$explicit" == "true" ]]; then
    run_cmd "워커 라벨 변경(${node} role=${desired})" kubectl label node "$node" "role=${desired}" --overwrite
  else
    err "워커 ${node}의 기존 라벨(role=${current})을 인자 없이 덮어쓸 수 없다."
    return 1
  fi
}

is_valid_step() {
  local target="$1"
  if [[ "$target" == "all" ]]; then
    return 0
  fi
  local s
  for s in "${ALL_STEPS[@]}"; do
    if [[ "$s" == "$target" ]]; then
      return 0
    fi
  done
  return 1
}

is_valid_node_name() {
  local name="$1"
  [[ "$name" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]]
}

# Windows PATH에서 sort.exe가 GNU sort를 가리는 문제(docs/PROGRESS.md 환경 메모)를 피하기 위해 배시 내부 정렬을 쓴다.
sort_strings() {
  local -a arr=("$@")
  local n="${#arr[@]}"
  if (( n == 0 )); then
    return 0
  fi
  local i j tmp
  for (( i = 0; i < n; i++ )); do
    for (( j = i + 1; j < n; j++ )); do
      if [[ "${arr[i]}" > "${arr[j]}" ]]; then
        tmp="${arr[i]}"
        arr[i]="${arr[j]}"
        arr[j]="$tmp"
      fi
    done
  done
  printf '%s\n' "${arr[@]}"
}

# Secret 존재 여부만 확인한다(값·키 목록·YAML 절대 조회·출력 금지).
# 반환: 0=존재, 3=미존재(NotFound), 1=그 외 클러스터/권한 오류
check_secret_exists() {
  local ns="$1"
  local name="$2"
  local err_file="${TMP_DIR}/secret-check.err"

  if kubectl -n "$ns" get secret "$name" -o name >/dev/null 2>"$err_file"; then
    return 0
  fi
  if grep -qiE 'notfound|not found' "$err_file"; then
    return 3
  fi
  err "Secret 존재 확인 중 클러스터 오류(${ns}/${name}):"
  mask_stream < "$err_file" >&2
  return 1
}

# 미존재 Secret에 대해 사용자 별도 터미널 생성 안내를 출력한다(M-16).
print_missing_secret_guide() {
  local missing_app="$1"
  local missing_grafana="$2"

  err "================ 필수 Secret 누락 (중단, rc=3) ================"
  err "보안 규칙(M-16)상 이 스크립트는 Secret 값을 생성·입력·출력하지 않는다."
  err "사용자가 별도 터미널(Git Bash)에서 아래 스크립트를 직접 실행한 뒤 다시 실행한다:"
  if [[ "$missing_app" == "true" ]]; then
    err "  [누락] patchstep/patchstep-secret"
    err "    bash scripts/create-app-secret.sh --from-tfvars"
    err "    (확인: P5 destroy 전 terraform/terraform.tfvars의 db_app_password를 S4 최종 로테이션 값과 동기화했는지 확인)"
  fi
  if [[ "$missing_grafana" == "true" ]]; then
    err "  [누락] monitoring/grafana-admin"
    err "    bash scripts/create-grafana-secret.sh"
  fi
  err "생성 완료 후 재개(멱등): bash scripts/bootstrap-cluster.sh"
  err "  또는 남은 단계만 순차 실행: --step observability → argocd → rbac → verify"
  err "==============================================================="
}

# ---------------------------------------------------------------------------
# 단계 1: preflight — 도구 버전(helm v3.22.0 고정)·kubeconfig·연결·노드 3대 Ready
# ---------------------------------------------------------------------------
step_preflight() {
  local f
  for f in "${REQUIRED_FILES[@]}"; do
    if [[ ! -f "$f" || ! -r "$f" ]]; then
      err "필수 매니페스트/값 파일이 없다: ${f}"
      return 1
    fi
  done
  log "필수 매니페스트/값 파일 ${#REQUIRED_FILES[@]}종 존재 확인 완료"

  if [[ "$DRY_RUN" == "true" ]]; then
    log "[dry-run] (필수 도구 확인) command -v kubectl helm date sed grep tr mktemp"
    log "[dry-run] (Helm 버전 고정 확인: ${EXPECTED_HELM_VERSION}) helm version --short"
    log "[dry-run] (kubectl 클라이언트 버전 확인) kubectl version --client"
    log "[dry-run] (kubeconfig 읽기 가능 여부 확인 — 내용 미출력) test -r $(mask_text "$KUBECONFIG")"
    log "[dry-run] (클러스터 연결 확인) kubectl cluster-info"
    log "[dry-run] (노드 ${EXPECTED_NODE_COUNT}대 Ready 확인 — control 1 + worker ${EXPECTED_WORKER_COUNT}, K8s ${EXPECTED_K8S_VERSION}) kubectl get nodes"
    return 0
  fi

  local c
  for c in kubectl helm date sed grep tr mktemp; do
    require_cmd "$c" || return 1
  done

  # Helm v3.22.0 고정 확인 (docs/EXECUTION_PROMPT.md: Helm 4 호환 위험 회피)
  check_helm_version || return 1

  local kubectl_ver
  kubectl_ver="$(kubectl version --client 2>&1 | tr -d '\r' | tr '\n' ' ')" || true
  log "kubectl 클라이언트: ${kubectl_ver}"

  # kubeconfig 존재·읽기 가능 확인 (내용은 절대 읽거나 출력하지 않는다)
  if [[ ! -f "$KUBECONFIG" || ! -r "$KUBECONFIG" ]]; then
    err "KUBECONFIG 파일을 읽을 수 없다: $(mask_text "$KUBECONFIG")"
    err "컨트롤 노드에서 ~/.kube/patchstep.config로 복사했는지 확인한다."
    return 1
  fi
  log "KUBECONFIG 파일 확인 완료(내용 미출력): $(mask_text "$KUBECONFIG")"

  # 클러스터 연결 확인
  run_cmd "클러스터 연결 확인" kubectl cluster-info || return 1

  # 노드 3대(control 1 + worker 2) Ready 확인
  local nodes_raw="${TMP_DIR}/preflight-nodes.raw"
  local nodes_err="${TMP_DIR}/preflight-nodes.err"
  if ! kubectl get nodes \
    -o jsonpath='{range .items[*]}{.metadata.name}{"|"}{.status.nodeInfo.kubeletVersion}{"|"}{.status.conditions[?(@.type=="Ready")].status}{"|"}{.metadata.labels}{"\n"}{end}' \
    >"$nodes_raw" 2>"$nodes_err"; then
    err "노드 목록 조회 실패:"
    mask_stream < "$nodes_err" >&2
    return 1
  fi

  local total=0 ready=0 ctrl=0 worker=0
  local line node_name kver ready_status labels lower_name node_kind
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line//$'\r'/}"
    [[ -z "$line" ]] && continue
    IFS='|' read -r node_name kver ready_status labels <<< "$line"
    total=$((total + 1))

    lower_name="$(printf '%s' "$node_name" | tr '[:upper:]' '[:lower:]')"
    if [[ "$labels" == *"node-role.kubernetes.io/control-plane"* \
       || "$labels" == *"node-role.kubernetes.io/master"* \
       || "$lower_name" == *control* ]]; then
      node_kind="control-plane"
      ctrl=$((ctrl + 1))
    else
      node_kind="worker"
      worker=$((worker + 1))
    fi

    if [[ "$ready_status" == "True" ]]; then
      ready=$((ready + 1))
    fi
    if [[ "$kver" != "$EXPECTED_K8S_VERSION" ]]; then
      warn "노드 ${node_name} kubelet 버전(${kver})이 기준(${EXPECTED_K8S_VERSION})과 다르다."
    fi
    log "노드 확인: ${node_name} | 유형=${node_kind} | Ready=${ready_status:-Unknown} | 버전=${kver}"
  done < "$nodes_raw"

  if (( total != EXPECTED_NODE_COUNT || ready != EXPECTED_NODE_COUNT )); then
    err "노드 상태 미충족: 전체 ${total}대, Ready ${ready}대 (기대: ${EXPECTED_NODE_COUNT}대 모두 Ready)"
    return 1
  fi
  if (( ctrl != 1 || worker != EXPECTED_WORKER_COUNT )); then
    err "노드 구성 불일치: control-plane ${ctrl}대, worker ${worker}대 (기대: control 1 + worker ${EXPECTED_WORKER_COUNT})"
    return 1
  fi
  log "preflight 통과: 전체 ${total}대 / Ready ${ready}대 (control ${ctrl}, worker ${worker})"
  return 0
}

# ---------------------------------------------------------------------------
# 단계 2: labels — 워커 2대에 role=core-ops · role=workload 부여
# 근거: evidence/S1-node-failover.txt §4, k8s/observability/kps-values.yaml,
#       k8s/observability/metrics-server-values.yaml, k8s/argocd/values.yaml
# ---------------------------------------------------------------------------
step_labels() {
  if [[ "$DRY_RUN" == "true" ]]; then
    local d_core="${CORE_OPS_NODE:-<이름순-워커-1>}"
    local d_work="${WORKLOAD_NODE:-<이름순-워커-2>}"
    log "[dry-run] (워커 노드·기존 role 라벨 조회) kubectl get nodes -o jsonpath=..."
    log "[dry-run] 규칙: 기존 role 라벨이 있으면 유지, 없으면 이름순 첫째=core-ops · 둘째=workload (인자로 변경 가능)"
    log "[dry-run] (라벨 부여 예정) kubectl label node ${d_core} role=core-ops"
    log "[dry-run] (라벨 부여 예정) kubectl label node ${d_work} role=workload"
    log "[dry-run] (라벨 결과 확인) kubectl get nodes -L role"
    return 0
  fi

  local nodes_raw="${TMP_DIR}/labels-nodes.raw"
  local nodes_err="${TMP_DIR}/labels-nodes.err"
  if ! kubectl get nodes \
    -o jsonpath='{range .items[*]}{.metadata.name}{"|"}{.metadata.labels.role}{"|"}{.metadata.labels}{"\n"}{end}' \
    >"$nodes_raw" 2>"$nodes_err"; then
    err "워커 노드 라벨 조회 실패:"
    mask_stream < "$nodes_err" >&2
    return 1
  fi

  local -a worker_names=()
  local -A worker_roles=()
  local line node_name cur_role labels lower_name
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line//$'\r'/}"
    [[ -z "$line" ]] && continue
    IFS='|' read -r node_name cur_role labels <<< "$line"
    lower_name="$(printf '%s' "$node_name" | tr '[:upper:]' '[:lower:]')"
    if [[ "$labels" == *"node-role.kubernetes.io/control-plane"* \
       || "$labels" == *"node-role.kubernetes.io/master"* \
       || "$lower_name" == *control* ]]; then
      continue
    fi
    worker_names+=("$node_name")
    worker_roles["$node_name"]="$cur_role"
  done < "$nodes_raw"

  if (( ${#worker_names[@]} != EXPECTED_WORKER_COUNT )); then
    err "워커 노드 수가 ${EXPECTED_WORKER_COUNT}대가 아니다(현재: ${#worker_names[@]}대)."
    return 1
  fi

  # 이름순(오름차순) 정렬
  local -a sorted_workers=()
  local sorted_out
  sorted_out="$(sort_strings "${worker_names[@]}")"
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    sorted_workers+=("$line")
  done <<< "$sorted_out"

  local w1="${sorted_workers[0]}"
  local w2="${sorted_workers[1]}"
  local r1="${worker_roles[$w1]}"
  local r2="${worker_roles[$w2]}"
  log "워커 목록(이름순): 1=${w1} (현재 role=${r1:-없음}), 2=${w2} (현재 role=${r2:-없음})"

  local target_core="" target_work="" explicit="false"
  if [[ -n "$CORE_OPS_NODE" || -n "$WORKLOAD_NODE" ]]; then
    explicit="true"
    if [[ -n "$CORE_OPS_NODE" && "$CORE_OPS_NODE" != "$w1" && "$CORE_OPS_NODE" != "$w2" ]]; then
      err "--core-ops-node(${CORE_OPS_NODE})가 현재 워커 목록(${w1}, ${w2})에 없다."
      return 1
    fi
    if [[ -n "$WORKLOAD_NODE" && "$WORKLOAD_NODE" != "$w1" && "$WORKLOAD_NODE" != "$w2" ]]; then
      err "--workload-node(${WORKLOAD_NODE})가 현재 워커 목록(${w1}, ${w2})에 없다."
      return 1
    fi
    if [[ -n "$CORE_OPS_NODE" && -n "$WORKLOAD_NODE" && "$CORE_OPS_NODE" == "$WORKLOAD_NODE" ]]; then
      err "--core-ops-node와 --workload-node에 같은 노드를 지정할 수 없다: ${CORE_OPS_NODE}"
      return 1
    fi

    if [[ -n "$CORE_OPS_NODE" && -n "$WORKLOAD_NODE" ]]; then
      target_core="$CORE_OPS_NODE"
      target_work="$WORKLOAD_NODE"
    elif [[ -n "$CORE_OPS_NODE" ]]; then
      target_core="$CORE_OPS_NODE"
      if [[ "$CORE_OPS_NODE" == "$w1" ]]; then target_work="$w2"; else target_work="$w1"; fi
    else
      target_work="$WORKLOAD_NODE"
      if [[ "$WORKLOAD_NODE" == "$w1" ]]; then target_core="$w2"; else target_core="$w1"; fi
    fi
  else
    # 인자 미지정: 기존 유효 라벨 유지, 없으면 이름순 첫째=core-ops · 둘째=workload
    if [[ -n "$r1" && "$r1" != "core-ops" && "$r1" != "workload" ]]; then
      err "워커 ${w1}에 예상치 못한 role 라벨이 있다(role=${r1}). --core-ops-node/--workload-node로 명시한다."
      return 1
    fi
    if [[ -n "$r2" && "$r2" != "core-ops" && "$r2" != "workload" ]]; then
      err "워커 ${w2}에 예상치 못한 role 라벨이 있다(role=${r2}). --core-ops-node/--workload-node로 명시한다."
      return 1
    fi

    if [[ "$r1" == "core-ops" && "$r2" == "workload" ]]; then
      target_core="$w1"; target_work="$w2"
    elif [[ "$r1" == "workload" && "$r2" == "core-ops" ]]; then
      target_core="$w2"; target_work="$w1"
    elif [[ "$r1" == "core-ops" && -z "$r2" ]]; then
      target_core="$w1"; target_work="$w2"
    elif [[ "$r2" == "core-ops" && -z "$r1" ]]; then
      target_core="$w2"; target_work="$w1"
    elif [[ "$r1" == "workload" && -z "$r2" ]]; then
      target_core="$w2"; target_work="$w1"
    elif [[ "$r2" == "workload" && -z "$r1" ]]; then
      target_core="$w1"; target_work="$w2"
    elif [[ -z "$r1" && -z "$r2" ]]; then
      target_core="$w1"; target_work="$w2"
    else
      err "두 워커의 기존 role 라벨이 충돌한다(${w1}=${r1}, ${w2}=${r2}). --core-ops-node/--workload-node로 명시한다."
      return 1
    fi
  fi

  apply_worker_label "$target_core" "core-ops" "${worker_roles[$target_core]}" "$explicit" || return 1
  apply_worker_label "$target_work" "workload" "${worker_roles[$target_work]}" "$explicit" || return 1

  run_cmd "노드 role 라벨 확인" kubectl get nodes -L role || return 1
  return 0
}

# ---------------------------------------------------------------------------
# 단계 3: gateway — Envoy Gateway v1.8.6(OCI) + k8s/gateway 4종
# 근거: evidence/P2-service-verify.txt §5
# 차이 메모: P2 최초 설치는 helm install patchstep 뒤 gateway 4종을 적용했으나,
#   P5 재생성은 gateway가 argocd(patchstep-app)보다 먼저 실행된다.
#   1) gateway.yaml·httproute.yaml이 patchstep ns에 속하므로 patchstep ns를 여기서 먼저 생성한다.
#   2) Service/patchstep-api는 argocd 단계에서 생성되므로, HTTPRoute ResolvedRefs=True는 verify에서 확인한다.
# ---------------------------------------------------------------------------
step_gateway() {
  run_cmd "Envoy Gateway 설치/업그레이드(${ENVOY_GATEWAY_VERSION})" \
    helm upgrade --install eg "$ENVOY_GATEWAY_CHART" \
    --version "$ENVOY_GATEWAY_VERSION" \
    -n envoy-gateway-system --create-namespace \
    --wait --timeout 5m || return 1

  ensure_namespace "patchstep" || return 1

  # evidence/P2-service-verify.txt §5와 같은 일반 kubectl apply 순서(EnvoyProxy → GatewayClass → Gateway → HTTPRoute)
  run_cmd "Gateway 매니페스트 4종 적용" \
    kubectl apply \
    -f k8s/gateway/envoyproxy.yaml \
    -f k8s/gateway/gatewayclass.yaml \
    -f k8s/gateway/gateway.yaml \
    -f k8s/gateway/httproute.yaml || return 1

  run_cmd "Gateway/patchstep-gw Programmed 대기" \
    kubectl wait --for=condition=Programmed gateway/patchstep-gw -n patchstep \
    --timeout="${READY_WAIT_TIMEOUT}s" || return 1

  run_cmd "Deployment/envoy-patchstep-gw 롤아웃 대기" \
    kubectl -n envoy-gateway-system rollout status deploy/envoy-patchstep-gw \
    --timeout="${READY_WAIT_TIMEOUT}s" || return 1

  run_cmd "Envoy NodePort 서비스 확인" \
    kubectl -n envoy-gateway-system get svc || return 1

  log "참고: HTTPRoute/patchstep-route의 백엔드 참조(ResolvedRefs=True)는 argocd 동기화 뒤 verify에서 확인한다."
  return 0
}

# ---------------------------------------------------------------------------
# 단계 4: secrets-check — 필수 Secret 2종 존재 여부만 확인 (값 생성·조회·출력 절대 금지)
# 대상: patchstep/patchstep-secret (scripts/create-app-secret.sh)
#       monitoring/grafana-admin   (scripts/create-grafana-secret.sh)
# ---------------------------------------------------------------------------
step_secrets_check() {
  if [[ "$DRY_RUN" == "true" ]]; then
    log "[dry-run] (Secret 존재만 확인 — 값 미출력) kubectl -n patchstep get secret patchstep-secret -o name >/dev/null"
    log "[dry-run] (Secret 존재만 확인 — 값 미출력) kubectl -n monitoring get secret grafana-admin -o name >/dev/null"
    log "[dry-run] 둘 중 하나라도 없으면 사용자 별도 터미널 생성 안내 출력 후 rc=3으로 중단"
    return 0
  fi

  local app_rc=0 graf_rc=0
  local missing_app="false" missing_grafana="false"

  check_secret_exists "patchstep" "patchstep-secret" || app_rc=$?
  if (( app_rc == 1 )); then
    return 1
  elif (( app_rc == 3 )); then
    missing_app="true"
  fi

  check_secret_exists "monitoring" "grafana-admin" || graf_rc=$?
  if (( graf_rc == 1 )); then
    return 1
  elif (( graf_rc == 3 )); then
    missing_grafana="true"
  fi

  if [[ "$missing_app" == "true" || "$missing_grafana" == "true" ]]; then
    print_missing_secret_guide "$missing_app" "$missing_grafana"
    return 3
  fi

  log "필수 Secret 2종 존재 확인 완료(값 미조회·미출력): patchstep/patchstep-secret, monitoring/grafana-admin"
  return 0
}

# ---------------------------------------------------------------------------
# 단계 5: observability — kps 94.6.0 · metrics-server 3.13.1 · slo-rules · Grafana 대시보드
# 근거: evidence/P2-service-verify.txt §6, evidence/P3-observability-slo.txt §3
# 참고: k8s/patchstep/values.yaml에 serviceMonitor.enabled=true가 켜져 있으므로
#       이 단계(kps ServiceMonitor CRD 설치)가 argocd 단계보다 반드시 먼저 실행되어야 한다.
# ---------------------------------------------------------------------------
step_observability() {
  # --step observability 단독 실행 시 Grafana Secret 누락으로 Helm이 오래 대기하는 것을 사전 방지
  if [[ "$DRY_RUN" == "false" ]]; then
    local graf_rc=0
    check_secret_exists "monitoring" "grafana-admin" || graf_rc=$?
    if (( graf_rc == 1 )); then
      return 1
    elif (( graf_rc == 3 )); then
      print_missing_secret_guide "false" "true"
      return 3
    fi
  fi

  run_cmd "Helm 저장소 추가(${KPS_REPO_NAME})" \
    helm repo add "$KPS_REPO_NAME" "$KPS_REPO_URL" --force-update || return 1

  run_cmd "Helm 저장소 추가(${METRICS_SERVER_REPO_NAME})" \
    helm repo add "$METRICS_SERVER_REPO_NAME" "$METRICS_SERVER_REPO_URL" --force-update || return 1

  run_cmd "Helm 저장소 인덱스 갱신(observability)" \
    helm repo update "$KPS_REPO_NAME" "$METRICS_SERVER_REPO_NAME" || return 1

  ensure_namespace "monitoring" || return 1

  # kps-values.yaml: Grafana existingSecret=grafana-admin, Alertmanager group_wait=10s, role=core-ops 배치 포함
  run_cmd "kube-prometheus-stack 설치/업그레이드(${KPS_CHART_VERSION})" \
    helm upgrade --install kps "${KPS_REPO_NAME}/kube-prometheus-stack" \
    --version "$KPS_CHART_VERSION" \
    -n monitoring --create-namespace \
    -f k8s/observability/kps-values.yaml \
    --wait --timeout 10m || return 1

  # metrics-server-values.yaml: role=workload 배치, --kubelet-insecure-tls 포함
  run_cmd "metrics-server 설치/업그레이드(${METRICS_SERVER_CHART_VERSION})" \
    helm upgrade --install metrics-server "${METRICS_SERVER_REPO_NAME}/metrics-server" \
    --version "$METRICS_SERVER_CHART_VERSION" \
    -n kube-system \
    -f k8s/observability/metrics-server-values.yaml \
    --wait --timeout 5m || return 1

  run_cmd "SLO PrometheusRule 적용" \
    kubectl apply -f k8s/observability/slo-rules.yaml || return 1

  # Grafana SLO 대시보드 ConfigMap (evidence/P3-observability-slo.txt §3과 동일한 라벨·키 구성)
  if [[ "$DRY_RUN" == "true" ]]; then
    log "[dry-run] (Grafana SLO 대시보드 ConfigMap 적용) kubectl -n monitoring create configmap patchstep-slo-dashboard --from-file=patchstep-slo.json=k8s/observability/grafana-dashboard.json --dry-run=client -o yaml | kubectl label --local -f - grafana_dashboard=1 app.kubernetes.io/part-of=patchstep -o yaml | kubectl apply -f -"
    return 0
  fi

  local raw_cm="${TMP_DIR}/dashboard-cm-raw.yaml"
  local labeled_cm="${TMP_DIR}/dashboard-cm.yaml"
  local cm_err="${TMP_DIR}/dashboard-cm.err"
  local cm_out="${TMP_DIR}/dashboard-cm.out"

  if ! kubectl -n monitoring create configmap patchstep-slo-dashboard \
    --from-file="patchstep-slo.json=k8s/observability/grafana-dashboard.json" \
    --dry-run=client -o yaml >"$raw_cm" 2>"$cm_err"; then
    err "Grafana 대시보드 ConfigMap 매니페스트 생성 실패:"
    mask_stream < "$cm_err" >&2
    return 1
  fi
  if ! kubectl label --local -f - \
    grafana_dashboard=1 app.kubernetes.io/part-of=patchstep \
    -o yaml < "$raw_cm" >"$labeled_cm" 2>"$cm_err"; then
    err "Grafana 대시보드 ConfigMap 라벨 부여 실패:"
    mask_stream < "$cm_err" >&2
    return 1
  fi
  if ! kubectl apply -f - < "$labeled_cm" >"$cm_out" 2>&1; then
    err "Grafana 대시보드 ConfigMap 적용 실패:"
    mask_stream < "$cm_out" >&2
    return 1
  fi
  if [[ -s "$cm_out" ]]; then
    mask_stream < "$cm_out"
  fi
  return 0
}

# ---------------------------------------------------------------------------
# 단계 6: argocd — Argo CD 10.2.2 + patchstep-app.yaml(AppProject · Application)
# 근거: evidence/P3-cicd-argocd.txt §3·§4·§6
# 주의: patchstep 앱은 절대 helm install/upgrade하지 않는다(Argo CD가 공개 GitHub에서 동기화).
# ---------------------------------------------------------------------------
step_argocd() {
  if [[ "$DRY_RUN" == "false" ]]; then
    # --step argocd 단독 실행 시 사전 조건 점검
    local app_rc=0
    check_secret_exists "patchstep" "patchstep-secret" || app_rc=$?
    if (( app_rc == 1 )); then
      return 1
    elif (( app_rc == 3 )); then
      print_missing_secret_guide "true" "false"
      return 3
    fi

    if ! kubectl get crd servicemonitors.monitoring.coreos.com >/dev/null 2>&1; then
      warn "ServiceMonitor CRD가 아직 없다. k8s/patchstep/values.yaml의 serviceMonitor.enabled=true 동기화가 실패할 수 있으므로 observability 단계를 먼저 실행한다."
    fi

    # U-03-5: core-ops 노드 메모리 85% 초과 시 경고
    # TODO(확인): docs/EXECUTION_PROMPT.md 저장소 레이아웃에는 k8s/argocd/values-core.yaml이 적혀 있으나
    #             P3 실측(66% < 85%)으로 전체 모드 k8s/argocd/values.yaml만 커밋되어 있다.
    local top_out mem_pct
    top_out="$(kubectl top nodes -l role=core-ops --no-headers 2>/dev/null | tr -d '\r' || true)"
    if [[ -n "$top_out" ]]; then
      mem_pct="$(printf '%s\n' "$top_out" | sed -nE 's/^[^[:space:]]+[[:space:]]+[^[:space:]]+[[:space:]]+[^[:space:]]+[[:space:]]+[^[:space:]]+[[:space:]]+([0-9]+)%.*/\1/p' | head -n 1)"
      if [[ "$mem_pct" =~ ^[0-9]+$ ]]; then
        log "Argo CD 설치 전 role=core-ops 노드 메모리 사용률: ${mem_pct}% (상한 기준 85%)"
        if (( 10#$mem_pct >= 85 )); then
          warn "role=core-ops 노드 메모리가 ${mem_pct}%로 85% 이상이다(U-03-5 core 모드 전환 검토 필요)."
        fi
      fi
    fi
  fi

  run_cmd "Helm 저장소 추가(${ARGOCD_REPO_NAME})" \
    helm repo add "$ARGOCD_REPO_NAME" "$ARGOCD_REPO_URL" --force-update || return 1

  run_cmd "Helm 저장소 인덱스 갱신(${ARGOCD_REPO_NAME})" \
    helm repo update "$ARGOCD_REPO_NAME" || return 1

  run_cmd "Argo CD 설치/업그레이드(${ARGOCD_CHART_VERSION})" \
    helm upgrade --install argocd "${ARGOCD_REPO_NAME}/argo-cd" \
    --version "$ARGOCD_CHART_VERSION" \
    -n argocd --create-namespace \
    -f k8s/argocd/values.yaml \
    --wait --timeout 10m || return 1

  # patchstep-app.yaml은 CreateNamespace=false이므로 patchstep ns 존재를 보장한다
  ensure_namespace "patchstep" || return 1

  # AppProject/patchstep + Application/patchstep-app 함께 적용(k8s/argocd/patchstep-app.yaml)
  run_cmd "Argo CD AppProject·Application(patchstep-app) 적용" \
    kubectl apply -f k8s/argocd/patchstep-app.yaml || return 1

  log "참고: 새 클러스터의 Argo CD 초기 admin 비밀번호(Secret/argocd-initial-admin-secret) 변경·삭제는 사용자 별도 터미널에서 수행한다."
  return 0
}

# ---------------------------------------------------------------------------
# 단계 7: rbac — k8s/rbac 적용 (순서: rbac-readonly.yaml → rbac-remediate.yaml)
# 근거: evidence/P4-security-access.txt §5, k8s/rbac/rbac-remediate.yaml 머리 주석
# ---------------------------------------------------------------------------
step_rbac() {
  ensure_namespace "patchstep" || return 1

  run_cmd "Patchstep RBAC 적용(readonly → remediate)" \
    kubectl apply \
    -f k8s/rbac/rbac-readonly.yaml \
    -f k8s/rbac/rbac-remediate.yaml || return 1

  run_cmd "ServiceAccount 확인(ai-reader · sre-operator)" \
    kubectl -n patchstep get sa ai-reader sre-operator || return 1
  return 0
}

# ---------------------------------------------------------------------------
# 단계 8: verify — Argo CD Synced/Healthy 대기 · patchstep 파드 Ready · netpol 확인
# 참고: k8s/patchstep/values.yaml에 networkPolicy.egress.enabled=true가 켜져 있으므로
#       Argo CD가 patchstep-egress-allow를 생성한다. 아직 sync-endpoints.sh 전이라 DB 연결은
#       열려 있지 않지만, 앱 /healthz는 DB 실패 때도 HTTP 200(db:down)을 반환하므로 파드 Ready는 통과한다.
# ---------------------------------------------------------------------------
step_verify() {
  if [[ "$DRY_RUN" == "true" ]]; then
    log "[dry-run] (Argo CD Synced/Healthy 대기, 상한 ${ARGOCD_WAIT_TIMEOUT}초) kubectl -n argocd get application patchstep-app -o jsonpath=..."
    log "[dry-run] (patchstep-api 롤아웃 확인) kubectl -n patchstep rollout status deploy/patchstep-api --timeout=${READY_WAIT_TIMEOUT}s"
    log "[dry-run] (valkey 롤아웃 확인) kubectl -n patchstep rollout status deploy/valkey --timeout=${READY_WAIT_TIMEOUT}s"
    log "[dry-run] (HPA minReplicas=2 반영 확인) deploy/patchstep-api readyReplicas >= 2 대기"
    log "[dry-run] (patchstep 파드 Ready 확인) kubectl -n patchstep wait --for=condition=Ready pods --all --timeout=${READY_WAIT_TIMEOUT}s"
    log "[dry-run] (워크로드·게이트웨이·NetworkPolicy 확인) kubectl -n patchstep get pods -o wide / deploy,hpa,pdb / gateway,httproute / kubectl get netpol -n patchstep"
    return 0
  fi

  # 1) Argo CD Application/patchstep-app Synced & Healthy 대기
  log "Argo CD Application/patchstep-app Synced·Healthy 대기 시작(상한 ${ARGOCD_WAIT_TIMEOUT}초)..."
  local elapsed=0 poll_interval=5
  local app_line sync_status health_status rev short_rev cur_state last_state=""
  while (( elapsed <= ARGOCD_WAIT_TIMEOUT )); do
    app_line="$(kubectl -n argocd get application patchstep-app \
      -o jsonpath='{.status.sync.status}|{.status.health.status}|{.status.sync.revision}' \
      2>/dev/null | tr -d '\r' || true)"
    sync_status=""
    health_status=""
    rev=""
    IFS='|' read -r sync_status health_status rev <<< "$app_line" || true
    short_rev="${rev:0:7}"

    cur_state="${sync_status:-Unknown}/${health_status:-Unknown}/${short_rev:-none}"
    if [[ "$cur_state" != "$last_state" ]] || (( elapsed % 15 == 0 )); then
      log "[+${elapsed}s] patchstep-app 상태: sync=${sync_status:-Unknown}, health=${health_status:-Unknown}, rev=${short_rev:-none}"
      last_state="$cur_state"
    fi

    if [[ "$sync_status" == "Synced" && "$health_status" == "Healthy" ]]; then
      log "Argo CD patchstep-app Synced·Healthy 도달(${elapsed}초, rev=${short_rev:-unknown})"
      break
    fi

    if (( elapsed >= ARGOCD_WAIT_TIMEOUT )); then
      err "Argo CD patchstep-app이 ${ARGOCD_WAIT_TIMEOUT}초 내에 Synced/Healthy가 되지 않았다."
      kubectl -n argocd get application patchstep-app 2>&1 | mask_stream >&2 || true
      kubectl -n argocd get application patchstep-app -o jsonpath='{.status.conditions}' 2>&1 | mask_stream >&2 || true
      printf '\n' >&2
      return 1
    fi

    sleep "$poll_interval"
    elapsed=$((elapsed + poll_interval))
  done

  # 2) Deployment 롤아웃 및 파드 Ready 확인
  run_cmd "Deployment/patchstep-api 롤아웃 확인" \
    kubectl -n patchstep rollout status deploy/patchstep-api \
    --timeout="${READY_WAIT_TIMEOUT}s" || return 1

  run_cmd "Deployment/valkey 롤아웃 확인" \
    kubectl -n patchstep rollout status deploy/valkey \
    --timeout="${READY_WAIT_TIMEOUT}s" || return 1

  # TODO(확인): hpa.enabled=true일 때 Deployment 템플릿이 spec.replicas를 생략하므로 빈 클러스터 최초 생성 직후
  # HPA가 minReplicas=2로 확장할 때까지 수십 초 걸릴 수 있다(P5 실측에서 소요 시간 확인).
  local hpa_min ready_rep hpa_wait=0 hpa_max_wait=90
  hpa_min="$(kubectl -n patchstep get hpa patchstep-api-hpa -o jsonpath='{.spec.minReplicas}' 2>/dev/null | tr -d '\r' || true)"
  if [[ "$hpa_min" =~ ^[0-9]+$ ]] && (( 10#$hpa_min >= 2 )); then
    while (( hpa_wait <= hpa_max_wait )); do
      ready_rep="$(kubectl -n patchstep get deploy patchstep-api -o jsonpath='{.status.readyReplicas}' 2>/dev/null | tr -d '\r' || true)"
      if [[ "$ready_rep" =~ ^[0-9]+$ ]] && (( 10#$ready_rep >= 10#$hpa_min )); then
        log "patchstep-api Ready 레플리카 확인: ${ready_rep}개 (HPA minReplicas=${hpa_min})"
        break
      fi
      if (( hpa_wait >= hpa_max_wait )); then
        warn "patchstep-api Ready 레플리카가 ${hpa_max_wait}초 뒤에도 ${ready_rep:-0}개(기대 >= ${hpa_min})다. HPA 상태를 확인한다."
        break
      fi
      sleep 5
      hpa_wait=$((hpa_wait + 5))
    done
  fi

  run_cmd "patchstep 파드 전체 Ready 확인" \
    kubectl -n patchstep wait --for=condition=Ready pods --all \
    --timeout="${READY_WAIT_TIMEOUT}s" || return 1

  # 3) 리소스·게이트웨이·NetworkPolicy 요약 출력 (IPv4는 모두 **** 마스킹)
  run_cmd "patchstep 파드 배치 확인" kubectl -n patchstep get pods -o wide || return 1
  run_cmd "patchstep 워크로드·HPA·PDB 확인" kubectl -n patchstep get deploy,hpa,pdb || return 1
  run_cmd "Gateway·HTTPRoute 확인" kubectl -n patchstep get gateway,httproute || return 1

  local route_conds
  route_conds="$(kubectl -n patchstep get httproute patchstep-route \
    -o jsonpath='{range .status.parents[0].conditions[*]}{.type}={.status} {end}' \
    2>/dev/null | tr -d '\r' || true)"
  if [[ -n "$route_conds" ]]; then
    log "HTTPRoute/patchstep-route 조건: ${route_conds}"
  fi

  run_cmd "patchstep NetworkPolicy 확인" kubectl get netpol -n patchstep || return 1

  if kubectl -n patchstep get netpol patchstep-egress-allow >/dev/null 2>&1; then
    log "NetworkPolicy/patchstep-egress-allow 확인 완료 (patchstep-egress-db는 다음 단계 sync-endpoints.sh --with-db-egress가 생성)"
  else
    warn "NetworkPolicy/patchstep-egress-allow가 보이지 않는다(k8s/patchstep/values.yaml의 networkPolicy.egress.enabled 확인)."
  fi
  return 0
}

# ---------------------------------------------------------------------------
# 단계 실행기: 시작·종료 UTC 및 소요 초 기록
# ---------------------------------------------------------------------------
run_step() {
  local name="$1"
  local s_utc e_utc s_epoch e_epoch elapsed rc=0

  s_utc="$(utc_now)"
  s_epoch="$(epoch_now)"
  log "=== [단계 시작] ${name} | UTC=${s_utc} ==="

  case "$name" in
    preflight)     step_preflight     || rc=$? ;;
    labels)        step_labels        || rc=$? ;;
    gateway)       step_gateway       || rc=$? ;;
    secrets-check) step_secrets_check || rc=$? ;;
    observability) step_observability || rc=$? ;;
    argocd)        step_argocd        || rc=$? ;;
    rbac)          step_rbac          || rc=$? ;;
    verify)        step_verify        || rc=$? ;;
    *)
      err "알 수 없는 단계: ${name}"
      return 2
      ;;
  esac

  e_utc="$(utc_now)"
  e_epoch="$(epoch_now)"
  elapsed=$((e_epoch - s_epoch))

  local status_label="성공"
  if (( rc == 3 )); then
    status_label="중단(rc=3,Secret누락)"
  elif (( rc != 0 )); then
    status_label="실패(rc=${rc})"
  elif [[ "$DRY_RUN" == "true" ]]; then
    status_label="dry-run"
  fi

  STEP_SUMMARIES+=("${name}|${status_label}|${s_utc}|${e_utc}|${elapsed}")
  log "=== [단계 종료] ${name} | 상태=${status_label} | UTC=${e_utc} | 소요=${elapsed}초 ==="
  return "$rc"
}

print_summary() {
  local total_end_utc total_end_epoch total_elapsed
  total_end_utc="$(utc_now)"
  total_end_epoch="$(epoch_now)"
  total_elapsed=$((total_end_epoch - TOTAL_START_EPOCH))

  log "================ 부트스트랩 소요 요약 ================"
  log "실행 범위 : ${STEP_TARGET} (dry-run: ${DRY_RUN})"
  log "전체 시작 : ${TOTAL_START_UTC}"
  log "전체 종료 : ${total_end_utc}"
  log "총 소요   : ${total_elapsed}초"
  local row s_name s_stat s_start s_end s_sec
  for row in "${STEP_SUMMARIES[@]}"; do
    IFS='|' read -r s_name s_stat s_start s_end s_sec <<< "$row"
    log "$(printf '  %-14s | %-20s | %s -> %s | %4ss' "$s_name" "$s_stat" "$s_start" "$s_end" "$s_sec")"
  done
  log "======================================================"
}

print_next_steps() {
  log "================ 다음 할 일 (부트스트랩 이후) ================"
  log "1. 동적 IP·방화벽·Endpoints·DB egress 정책 일괄 동기화 (필수):"
  log "   bash scripts/sync-endpoints.sh --mode=workers --with-db-egress"
  log "2. 본인 PC 오프사이트 백업(~/dr-backup) 복원 및 최소 권한·앱 접속 확인:"
  log "   bash scripts/restore.sh"
  log "   (비밀번호 출력·비교 없이 앱 /api/v1/manifest 200 OK · 오입력 Access denied로 Secret 일치 확인)"
  log "3. 앞단 edge-nginx 경유 서비스·캐시·헤더 확인:"
  log "   curl -i http://<EDGE_IP>/healthz"
  log "   curl -i http://<EDGE_IP>/api/v1/manifest   # X-Cache-Status 확인"
  log "4. (P5 결정 9) 새 엣지 VM 커널 CRITICAL 재확인:"
  log "   bash scripts/s5-scan.sh edge p5"
  log "5. (별도 터미널) Argo CD 초기 admin 비밀번호 변경 및 Secret/argocd-initial-admin-secret 삭제"
  log "6. (필요 시) AIOps 읽기 전용 kubeconfig 재발급:"
  log "   NS=patchstep bash scripts/make-ai-reader-config.sh ai-reader 2h"
  log "=============================================================="
}

# ---------------------------------------------------------------------------
# 인자 파싱 및 진입점
# ---------------------------------------------------------------------------
parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --step)
        if [[ $# -lt 2 || -z "$2" ]]; then
          err "--step 옵션에는 단계 이름 또는 all이 필요하다."
          usage >&2
          exit 2
        fi
        STEP_TARGET="$2"
        shift 2
        ;;
      --step=*)
        STEP_TARGET="${1#--step=}"
        if [[ -z "$STEP_TARGET" ]]; then
          err "--step= 값이 비어 있다."
          usage >&2
          exit 2
        fi
        shift
        ;;
      --dry-run)
        DRY_RUN="true"
        shift
        ;;
      --core-ops-node)
        if [[ $# -lt 2 || -z "$2" ]]; then
          err "--core-ops-node 옵션에는 워커 노드 이름이 필요하다."
          usage >&2
          exit 2
        fi
        CORE_OPS_NODE="$2"
        shift 2
        ;;
      --core-ops-node=*)
        CORE_OPS_NODE="${1#--core-ops-node=}"
        if [[ -z "$CORE_OPS_NODE" ]]; then
          err "--core-ops-node= 값이 비어 있다."
          usage >&2
          exit 2
        fi
        shift
        ;;
      --workload-node)
        if [[ $# -lt 2 || -z "$2" ]]; then
          err "--workload-node 옵션에는 워커 노드 이름이 필요하다."
          usage >&2
          exit 2
        fi
        WORKLOAD_NODE="$2"
        shift 2
        ;;
      --workload-node=*)
        WORKLOAD_NODE="${1#--workload-node=}"
        if [[ -z "$WORKLOAD_NODE" ]]; then
          err "--workload-node= 값이 비어 있다."
          usage >&2
          exit 2
        fi
        shift
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        err "알 수 없는 옵션: $1"
        usage >&2
        exit 2
        ;;
    esac
  done

  if ! is_valid_step "$STEP_TARGET"; then
    err "지원하지 않는 단계 이름이다: ${STEP_TARGET}"
    usage >&2
    exit 2
  fi

  if [[ -n "$CORE_OPS_NODE" ]] && ! is_valid_node_name "$CORE_OPS_NODE"; then
    err "--core-ops-node 형식이 올바르지 않다: ${CORE_OPS_NODE}"
    exit 2
  fi
  if [[ -n "$WORKLOAD_NODE" ]] && ! is_valid_node_name "$WORKLOAD_NODE"; then
    err "--workload-node 형식이 올바르지 않다: ${WORKLOAD_NODE}"
    exit 2
  fi
  if [[ -n "$CORE_OPS_NODE" && -n "$WORKLOAD_NODE" && "$CORE_OPS_NODE" == "$WORKLOAD_NODE" ]]; then
    err "--core-ops-node와 --workload-node에 같은 노드를 지정할 수 없다: ${CORE_OPS_NODE}"
    exit 2
  fi

  if [[ ! "$ARGOCD_WAIT_TIMEOUT" =~ ^[1-9][0-9]*$ ]]; then
    err "ARGOCD_WAIT_TIMEOUT은 양의 정수(초)여야 한다: ${ARGOCD_WAIT_TIMEOUT}"
    exit 2
  fi
  if [[ ! "$READY_WAIT_TIMEOUT" =~ ^[1-9][0-9]*$ ]]; then
    err "READY_WAIT_TIMEOUT은 양의 정수(초)여야 한다: ${READY_WAIT_TIMEOUT}"
    exit 2
  fi
}

main() {
  parse_args "$@"

  cd "$REPO_ROOT"
  TMP_DIR="$(mktemp -d)"
  TOTAL_START_UTC="$(utc_now)"
  TOTAL_START_EPOCH="$(epoch_now)"

  # 단일 단계 실행 때도 기본 도구·kubeconfig 가독성 점검(preflight·--dry-run 제외)
  if [[ "$DRY_RUN" == "false" && "$STEP_TARGET" != "all" && "$STEP_TARGET" != "preflight" ]]; then
    require_cmd kubectl || exit 1
    if [[ "$STEP_TARGET" == "gateway" || "$STEP_TARGET" == "observability" || "$STEP_TARGET" == "argocd" ]]; then
      require_cmd helm || exit 1
      check_helm_version || exit 1
    fi
    if [[ ! -f "$KUBECONFIG" || ! -r "$KUBECONFIG" ]]; then
      err "KUBECONFIG 파일을 읽을 수 없다: $(mask_text "$KUBECONFIG")"
      exit 1
    fi
  fi

  local -a steps_to_run=()
  if [[ "$STEP_TARGET" == "all" ]]; then
    steps_to_run=("${ALL_STEPS[@]}")
  else
    steps_to_run=("$STEP_TARGET")
  fi

  local s rc=0
  for s in "${steps_to_run[@]}"; do
    run_step "$s" || rc=$?
    if (( rc != 0 )); then
      print_summary
      exit "$rc"
    fi
  done

  print_summary
  if [[ "$STEP_TARGET" == "all" || "$STEP_TARGET" == "verify" ]]; then
    print_next_steps
  fi
  exit 0
}

main "$@"
