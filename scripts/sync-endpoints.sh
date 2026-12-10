#!/usr/bin/env bash
# CKS 노드 IP·edge-nginx IP·db-mariadb IP 의존 설정을 일괄 동기화한다 (M-01 예외 대체 스크립트).
# 사용법: scripts/sync-endpoints.sh [--mode=workers | --mode=s1-pin <PIN_NODE_IP>] [--with-db-egress] [--dry-run]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

KUBECONFIG="${KUBECONFIG:-${HOME}/.kube/patchstep.config}"
SSH_KEY="${SSH_KEY:-${HOME}/.ssh/id_ed25519}"
SSH_USER="${SSH_USER:-ubuntu}"
TF_DIR="${TF_DIR:-${SCRIPT_DIR}/../terraform}"
EDGE_IP="${EDGE_IP:-}"
DB_IP="${DB_IP:-}"

MODE="workers"
PIN_NODE_IP=""
WITH_DB_EGRESS="false"
DRY_RUN="false"

TMP_DIR=""

cleanup() {
  if [[ -n "${TMP_DIR:-}" && -d "$TMP_DIR" ]]; then
    rm -rf "$TMP_DIR"
  fi
}
trap cleanup EXIT

usage() {
  cat <<'EOF'
사용법: scripts/sync-endpoints.sh [--mode=workers | --mode=s1-pin <PIN_NODE_IP>] [--with-db-egress] [--dry-run]

옵션:
  --mode=workers            상시 모드: 모든 워커 IP를 edge-nginx upstream에 반영 (기본값)
  --mode=s1-pin <IP>        S1 측정 모드: 지정 노드 IP 1개만 edge-nginx upstream에 고정
  --with-db-egress          patchstep 네임스페이스에 NetworkPolicy/patchstep-egress-db 적용
  --dry-run                 원격 실행 및 kubectl apply 없이 생성 파일·YAML을 마스킹 출력
  -h, --help                이 도움말 출력

환경 변수:
  KUBECONFIG                kubeconfig 경로 (기본: $HOME/.kube/patchstep.config)
  SSH_KEY                   SSH 개인키 경로 (기본: $HOME/.ssh/id_ed25519)
  SSH_USER                  VM SSH 계정 (기본: ubuntu)
  TF_DIR                    Terraform 루트 디렉터리 (기본: ../terraform)
  EDGE_IP / DB_IP           생략 시 terraform output -raw에서 조회
EOF
}

# IPv4 주소의 앞 두 옥텟만 남기고 뒤 두 옥텟을 마스킹한다.
mask_ip() {
  local ip="$1"
  if [[ "$ip" =~ ^([0-9]{1,3}\.[0-9]{1,3})\.[0-9]{1,3}\.[0-9]{1,3}(/[0-9]{1,2})?$ ]]; then
    printf '%s.***.***%s' "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}"
  else
    printf '***'
  fi
}

# 스트림 내 모든 IPv4 주소를 마스킹한다.
mask_stream() {
  sed -E 's/([0-9]{1,3}\.[0-9]{1,3})\.[0-9]{1,3}\.[0-9]{1,3}/\1.***.***/g'
}

mask_ip_list() {
  local out=""
  local ip masked
  for ip in "$@"; do
    masked="$(mask_ip "$ip")"
    if [[ -z "$out" ]]; then
      out="$masked"
    else
      out="${out}, ${masked}"
    fi
  done
  printf '%s' "${out:-없음}"
}

is_ipv4() {
  local ip="$1"
  local o1 o2 o3 o4
  if [[ "$ip" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]]; then
    o1="${BASH_REMATCH[1]}"
    o2="${BASH_REMATCH[2]}"
    o3="${BASH_REMATCH[3]}"
    o4="${BASH_REMATCH[4]}"
    if (( 10#$o1 <= 255 && 10#$o2 <= 255 && 10#$o3 <= 255 && 10#$o4 <= 255 )); then
      return 0
    fi
  fi
  return 1
}

log() {
  printf '[sync-endpoints] %s\n' "$*"
}

warn() {
  printf '[sync-endpoints][경고] %s\n' "$*" >&2
}

err() {
  printf '[sync-endpoints][오류] %s\n' "$*" >&2
}

require_cmd() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    err "필수 명령을 찾을 수 없다: ${cmd}"
    exit 1
  fi
}

get_tf_output() {
  local key="$1"
  local val
  if ! val="$(terraform -chdir="$TF_DIR" output -raw "$key" 2>"$TMP_DIR/tf.err" | tr -d '\r\n')"; then
    err "단계 0 (Terraform 출력 조회: ${key}) 실패:"
    mask_stream < "$TMP_DIR/tf.err" >&2
    exit 1
  fi
  printf '%s' "$val"
}

apply_yaml_stdin() {
  local step_label="$1"
  local yaml_file="$TMP_DIR/manifest.yaml"
  local out_file="$TMP_DIR/kubectl.out"

  cat > "$yaml_file"
  if [[ "$DRY_RUN" == "true" ]]; then
    log "[dry-run] ${step_label} 적용 예정 YAML:"
    mask_stream < "$yaml_file"
    return 0
  fi

  if ! kubectl --kubeconfig "$KUBECONFIG" apply -f - < "$yaml_file" >"$out_file" 2>&1; then
    err "${step_label} 실패:"
    mask_stream < "$out_file" >&2
    exit 1
  fi
  mask_stream < "$out_file"
}

# 인자 파싱
while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode=workers)
      MODE="workers"
      PIN_NODE_IP=""
      shift
      ;;
    --mode=s1-pin)
      if [[ $# -lt 2 ]]; then
        err "--mode=s1-pin에는 <PIN_NODE_IP> 인자가 필요하다."
        usage >&2
        exit 2
      fi
      MODE="s1-pin"
      PIN_NODE_IP="$2"
      shift 2
      ;;
    --mode)
      if [[ $# -lt 2 ]]; then
        err "--mode 값이 비어 있다."
        usage >&2
        exit 2
      fi
      if [[ "$2" == "workers" ]]; then
        MODE="workers"
        PIN_NODE_IP=""
        shift 2
      elif [[ "$2" == "s1-pin" ]]; then
        if [[ $# -lt 3 ]]; then
          err "--mode s1-pin에는 <PIN_NODE_IP> 인자가 필요하다."
          usage >&2
          exit 2
        fi
        MODE="s1-pin"
        PIN_NODE_IP="$3"
        shift 3
      else
        err "지원하지 않는 모드: $2"
        usage >&2
        exit 2
      fi
      ;;
    --with-db-egress)
      WITH_DB_EGRESS="true"
      shift
      ;;
    --dry-run)
      DRY_RUN="true"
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

SECONDS=0
TMP_DIR="$(mktemp -d)"

if [[ "$MODE" == "s1-pin" ]] && ! is_ipv4 "$PIN_NODE_IP"; then
  err "단계 0: s1-pin 대상 IPv4 형식이 올바르지 않다 ($(mask_ip "$PIN_NODE_IP"))."
  exit 2
fi

require_cmd kubectl
if [[ ! -r "$KUBECONFIG" ]]; then
  err "단계 0: KUBECONFIG 파일을 읽을 수 없다: ${KUBECONFIG}"
  exit 1
fi

if [[ "$DRY_RUN" == "false" ]]; then
  require_cmd ssh
  require_cmd scp
  if [[ ! -r "$SSH_KEY" ]]; then
    err "단계 0: SSH_KEY 파일을 읽을 수 없다: ${SSH_KEY}"
    exit 1
  fi
fi

# Terraform 출력에서 EDGE_IP / DB_IP 보완
if [[ -z "$EDGE_IP" || -z "$DB_IP" ]]; then
  require_cmd terraform
  if [[ -z "$EDGE_IP" ]]; then
    EDGE_IP="$(get_tf_output edge_nginx_ip)"
  fi
  if [[ -z "$DB_IP" ]]; then
    DB_IP="$(get_tf_output db_mariadb_ip)"
  fi
fi

if ! is_ipv4 "$EDGE_IP"; then
  err "단계 0: EDGE_IP가 유효한 IPv4 주소가 아니다 ($(mask_ip "$EDGE_IP"))."
  exit 1
fi

if ! is_ipv4 "$DB_IP"; then
  err "단계 0: DB_IP가 유효한 IPv4 주소가 아니다 ($(mask_ip "$DB_IP"))."
  exit 1
fi

# CKS 노드 목록 수집 (control-plane 라벨 + 노드 이름 control 보조 판별)
if ! kubectl --kubeconfig "$KUBECONFIG" get nodes \
  -o jsonpath='{range .items[*]}{.metadata.name}{"|"}{.status.addresses[?(@.type=="InternalIP")].address}{"|"}{.metadata.labels}{"\n"}{end}' \
  >"$TMP_DIR/nodes.raw" 2>"$TMP_DIR/nodes.err"; then
  err "단계 0 (CKS 노드 IP 수집) 실패:"
  mask_stream < "$TMP_DIR/nodes.err" >&2
  exit 1
fi

tr -d '\r' < "$TMP_DIR/nodes.raw" > "$TMP_DIR/nodes.clean"

CONTROL_IPS=()
WORKER_IPS=()
ALL_NODE_IPS=()
ALL_NODE_LINES=()

while IFS='|' read -r node_name raw_ip labels; do
  [[ -z "$node_name" ]] && continue
  node_ip="${raw_ip%% *}"
  if ! is_ipv4 "$node_ip"; then
    warn "노드 ${node_name}의 InternalIP를 해석할 수 없어 건너뛴다."
    continue
  fi

  lower_name="$(printf '%s' "$node_name" | tr '[:upper:]' '[:lower:]')"
  if [[ "$labels" == *"node-role.kubernetes.io/control-plane"* \
     || "$labels" == *"node-role.kubernetes.io/master"* \
     || "$lower_name" == *control* ]]; then
    role="control"
    CONTROL_IPS+=("$node_ip")
  else
    role="worker"
    WORKER_IPS+=("$node_ip")
  fi

  ALL_NODE_IPS+=("$node_ip")
  ALL_NODE_LINES+=("${role} ${node_ip}")
done < "$TMP_DIR/nodes.clean"

if (( ${#WORKER_IPS[@]} == 0 )); then
  err "단계 0: CKS 워커 노드가 0대이므로 동기화를 중단한다."
  exit 1
fi

if [[ "$MODE" == "s1-pin" ]]; then
  pin_found="false"
  for nip in "${ALL_NODE_IPS[@]}"; do
    if [[ "$nip" == "$PIN_NODE_IP" ]]; then
      pin_found="true"
      break
    fi
  done
  if [[ "$pin_found" != "true" ]]; then
    err "단계 0: s1-pin IP($(mask_ip "$PIN_NODE_IP"))가 현재 CKS 노드 목록에 없다."
    exit 1
  fi
fi

SSH_OPTS=(
  -i "$SSH_KEY"
  -o StrictHostKeyChecking=accept-new
  -o ConnectTimeout=10
  -o BatchMode=yes
)

MASKED_EDGE="$(mask_ip "$EDGE_IP")"
MASKED_DB="$(mask_ip "$DB_IP")"
if [[ "$MODE" == "s1-pin" ]]; then
  MODE_DESC="s1-pin ($(mask_ip "$PIN_NODE_IP"))"
else
  MODE_DESC="workers"
fi

log "동기화 시작 — 모드: ${MODE_DESC}, 워커: ${#WORKER_IPS[@]}대, dry-run: ${DRY_RUN}"

# ---------------------------------------------------------------------------
# 단계 1: edge-nginx 스테이징 전송 및 patchstep-edge-apply 실행
# ---------------------------------------------------------------------------
printf '%s\n' "${ALL_NODE_LINES[@]}" > "$TMP_DIR/cks-node-ips.list"
if [[ "$MODE" == "s1-pin" ]]; then
  printf 'pin %s\n' "$PIN_NODE_IP" > "$TMP_DIR/upstream-mode"
else
  printf 'workers\n' > "$TMP_DIR/upstream-mode"
fi

if [[ "$DRY_RUN" == "true" ]]; then
  log "[dry-run] 단계 1 (edge-nginx ${MASKED_EDGE}) cks-node-ips.list:"
  mask_stream < "$TMP_DIR/cks-node-ips.list"
  log "[dry-run] 단계 1 (edge-nginx ${MASKED_EDGE}) upstream-mode:"
  mask_stream < "$TMP_DIR/upstream-mode"
  log "[dry-run] 단계 1 원격 실행 예정: sudo /usr/local/sbin/patchstep-edge-apply"
  STEP1_STATUS="dry-run (${MASKED_EDGE})"
else
  log "단계 1: edge-nginx (${MASKED_EDGE}) upstream·ufw 동기화 중..."
  if ! scp "${SSH_OPTS[@]}" "$TMP_DIR/cks-node-ips.list" "$TMP_DIR/upstream-mode" \
    "${SSH_USER}@${EDGE_IP}:/home/ubuntu/patchstep-staging/" >"$TMP_DIR/edge-scp.out" 2>&1; then
    err "단계 1 (edge-nginx scp ${MASKED_EDGE}) 실패:"
    mask_stream < "$TMP_DIR/edge-scp.out" >&2
    exit 1
  fi
  if ! ssh "${SSH_OPTS[@]}" "${SSH_USER}@${EDGE_IP}" \
    'sudo /usr/local/sbin/patchstep-edge-apply' >"$TMP_DIR/edge-apply.out" 2>&1; then
    err "단계 1 (edge-nginx patchstep-edge-apply ${MASKED_EDGE}) 실패:"
    mask_stream < "$TMP_DIR/edge-apply.out" >&2
    exit 1
  fi
  mask_stream < "$TMP_DIR/edge-apply.out"
  STEP1_STATUS="성공 (${MASKED_EDGE})"
fi

# ---------------------------------------------------------------------------
# 단계 2: db-mariadb 워커 IP 허용 목록 전송 및 patchstep-db-sync 실행
# ---------------------------------------------------------------------------
printf '%s\n' "${WORKER_IPS[@]}" > "$TMP_DIR/db-allow.list"

if [[ "$DRY_RUN" == "true" ]]; then
  log "[dry-run] 단계 2 (db-mariadb ${MASKED_DB}) db-allow.list:"
  mask_stream < "$TMP_DIR/db-allow.list"
  log "[dry-run] 단계 2 원격 실행 예정: sudo /usr/local/sbin/patchstep-db-sync"
  STEP2_STATUS="dry-run (${MASKED_DB})"
else
  log "단계 2: db-mariadb (${MASKED_DB}) ufw 3306·9100 동기화 중..."
  if ! scp "${SSH_OPTS[@]}" "$TMP_DIR/db-allow.list" \
    "${SSH_USER}@${DB_IP}:/home/ubuntu/patchstep-staging/db-allow.list" >"$TMP_DIR/db-scp.out" 2>&1; then
    err "단계 2 (db-mariadb scp ${MASKED_DB}) 실패:"
    mask_stream < "$TMP_DIR/db-scp.out" >&2
    exit 1
  fi
  if ! ssh "${SSH_OPTS[@]}" "${SSH_USER}@${DB_IP}" \
    'sudo /usr/local/sbin/patchstep-db-sync' >"$TMP_DIR/db-sync.out" 2>&1; then
    err "단계 2 (db-mariadb patchstep-db-sync ${MASKED_DB}) 실패:"
    mask_stream < "$TMP_DIR/db-sync.out" >&2
    exit 1
  fi
  mask_stream < "$TMP_DIR/db-sync.out"
  STEP2_STATUS="성공 (${MASKED_DB})"
fi

# ---------------------------------------------------------------------------
# 단계 3~4: K8s patchstep 네임스페이스 Service/Endpoints mariadb · egress-db
# ---------------------------------------------------------------------------
if kubectl --kubeconfig "$KUBECONFIG" get namespace patchstep >/dev/null 2>&1; then
  log "단계 3: patchstep ns Service/mariadb · Endpoints/mariadb (${MASKED_DB}:3306) 갱신"
  apply_yaml_stdin "단계 3 (patchstep Service/Endpoints mariadb)" <<EOF
apiVersion: v1
kind: Service
metadata:
  name: mariadb
  namespace: patchstep
  labels:
    app.kubernetes.io/name: mariadb
    app.kubernetes.io/managed-by: sync-endpoints
spec:
  ports:
    - name: mysql
      port: 3306
      targetPort: 3306
      protocol: TCP
---
apiVersion: v1
kind: Endpoints
metadata:
  name: mariadb
  namespace: patchstep
  labels:
    app.kubernetes.io/name: mariadb
    app.kubernetes.io/managed-by: sync-endpoints
subsets:
  - addresses:
      - ip: ${DB_IP}
    ports:
      - name: mysql
        port: 3306
        protocol: TCP
EOF
  if [[ "$DRY_RUN" == "true" ]]; then
    STEP3_STATUS="dry-run (${MASKED_DB}:3306)"
  else
    STEP3_STATUS="성공 (${MASKED_DB}:3306)"
  fi

  apply_db_egress="false"
  if [[ "$WITH_DB_EGRESS" == "true" ]]; then
    apply_db_egress="true"
  elif kubectl --kubeconfig "$KUBECONFIG" -n patchstep get networkpolicy patchstep-egress-allow >/dev/null 2>&1; then
    apply_db_egress="true"
  fi

  if [[ "$apply_db_egress" == "true" ]]; then
    log "단계 4: patchstep ns NetworkPolicy/patchstep-egress-db (${MASKED_DB}/32:3306) 갱신"
    apply_yaml_stdin "단계 4 (patchstep NetworkPolicy/patchstep-egress-db)" <<EOF
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: patchstep-egress-db
  namespace: patchstep
  labels:
    app.kubernetes.io/managed-by: sync-endpoints
spec:
  podSelector: {}
  policyTypes:
    - Egress
  egress:
    - to:
        - ipBlock:
            cidr: ${DB_IP}/32
      ports:
        - protocol: TCP
          port: 3306
EOF
    if [[ "$DRY_RUN" == "true" ]]; then
      STEP4_STATUS="dry-run (${MASKED_DB}/32:3306)"
    else
      STEP4_STATUS="성공 (${MASKED_DB}/32:3306)"
    fi
  else
    log "단계 4: --with-db-egress 미지정 및 patchstep-egress-allow 없음 — 건너뜀"
    STEP4_STATUS="건너뜀(egress 미활성)"
  fi
else
  warn "patchstep 네임스페이스가 없어 단계 3~4를 건너뛴다."
  STEP3_STATUS="건너뜀(ns 없음)"
  STEP4_STATUS="건너뜀(ns 없음)"
fi

# ---------------------------------------------------------------------------
# 단계 5: K8s monitoring 네임스페이스 node-exporter Service/Endpoints 갱신
# ---------------------------------------------------------------------------
if kubectl --kubeconfig "$KUBECONFIG" get namespace monitoring >/dev/null 2>&1; then
  log "단계 5: monitoring ns edge-nginx-node (${MASKED_EDGE}:9100) · db-mariadb-node (${MASKED_DB}:9100) 갱신"
  apply_yaml_stdin "단계 5 (monitoring node-exporter Service/Endpoints)" <<EOF
apiVersion: v1
kind: Service
metadata:
  name: edge-nginx-node
  namespace: monitoring
  labels:
    patchstep.io/scrape: node-exporter
    app.kubernetes.io/managed-by: sync-endpoints
spec:
  ports:
    - name: metrics
      port: 9100
      targetPort: 9100
      protocol: TCP
---
apiVersion: v1
kind: Endpoints
metadata:
  name: edge-nginx-node
  namespace: monitoring
  labels:
    patchstep.io/scrape: node-exporter
    app.kubernetes.io/managed-by: sync-endpoints
subsets:
  - addresses:
      - ip: ${EDGE_IP}
    ports:
      - name: metrics
        port: 9100
        protocol: TCP
---
apiVersion: v1
kind: Service
metadata:
  name: db-mariadb-node
  namespace: monitoring
  labels:
    patchstep.io/scrape: node-exporter
    app.kubernetes.io/managed-by: sync-endpoints
spec:
  ports:
    - name: metrics
      port: 9100
      targetPort: 9100
      protocol: TCP
---
apiVersion: v1
kind: Endpoints
metadata:
  name: db-mariadb-node
  namespace: monitoring
  labels:
    patchstep.io/scrape: node-exporter
    app.kubernetes.io/managed-by: sync-endpoints
subsets:
  - addresses:
      - ip: ${DB_IP}
    ports:
      - name: metrics
        port: 9100
        protocol: TCP
EOF
  if [[ "$DRY_RUN" == "true" ]]; then
    STEP5_STATUS="dry-run (edge ${MASKED_EDGE}:9100, db ${MASKED_DB}:9100)"
  else
    STEP5_STATUS="성공 (edge ${MASKED_EDGE}:9100, db ${MASKED_DB}:9100)"
  fi
else
  warn "monitoring 네임스페이스가 없어 단계 5를 건너뛴다."
  STEP5_STATUS="건너뜀(ns 없음)"
fi

# ---------------------------------------------------------------------------
# 단계 6: 요약 출력 (모든 IP 마스킹)
# ---------------------------------------------------------------------------
MASKED_WORKERS="$(mask_ip_list "${WORKER_IPS[@]}")"
if (( ${#CONTROL_IPS[@]} > 0 )); then
  MASKED_CONTROLS="$(mask_ip_list "${CONTROL_IPS[@]}")"
else
  MASKED_CONTROLS="없음"
fi

log "================ 동기화 요약 ================"
log "모드       : ${MODE_DESC} (dry-run: ${DRY_RUN})"
log "컨트롤 노드: ${#CONTROL_IPS[@]}대 (${MASKED_CONTROLS})"
log "워커 노드  : ${#WORKER_IPS[@]}대 (${MASKED_WORKERS})"
log "단계 1 edge-nginx     : ${STEP1_STATUS}"
log "단계 2 db-mariadb     : ${STEP2_STATUS}"
log "단계 3 mariadb svc/ep : ${STEP3_STATUS}"
log "단계 4 egress-db np   : ${STEP4_STATUS}"
log "단계 5 monitoring ep  : ${STEP5_STATUS}"
log "소요 시간  : ${SECONDS}초"
log "============================================"
