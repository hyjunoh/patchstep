#!/usr/bin/env bash
# Patchstep(패치스텝) P4-하 S4(보안 사고) 모의 외부 송신 주입·종료 스크립트.
#
# 목적:
#   - pod  : patchstep ns에 s4-mock-sender 파드를 띄워 1초마다 새 TCP 연결로 mock-sink:19999에 약 2 MiB를
#            송신한다(PatchstepEgressSpike 1 MiB/s 초과 유도). 시작 시 더미 시크릿 노출 한 줄을 stdout에 남긴다.
#   - edge : edge-nginx VM에 SSH(sudo 미사용)로 백그라운드 루프를 띄워 1초마다 워커 노드 IP:31999로
#            1 KiB 더미 페이로드를 송신한다(패키지 설치 없이 bash /dev/tcp + timeout 사용).
#   - stop : 송신 파드 삭제 및 edge-nginx 백그라운드 루프 종료 후 양쪽 ok/fail 건수를 요약 출력한다.
#
# 승인 전제:
#   - 이 스크립트는 내부에서 `kubectl apply`/`kubectl delete`와 원격 SSH 실행을 수행한다.
#   - 반드시 사람이 `git diff`를 확인하고 실행을 승인한 뒤에만 호출한다(M-15·M-16).
#   - 송신 이미지는 Claude가 sink와 같은 python:3.13-alpine 인덱스 digest로 고정했다(원래 자리표시자).
#
# 사용법:
#   bash tests/s4-mock-sender.sh pod|edge|stop [초=300]
#
# 옵션:
#   -h, --help      이 도움말 출력
#
# 환경 변수:
#   KUBECONFIG      kubeconfig 경로 (기본: $HOME/.kube/patchstep.config)
#   TF_DIR          Terraform 루트 디렉터리 (기본: terraform)
#   SSH_KEY         VM SSH 개인키 경로 (기본: 비움 = ssh 기본 키·agent)
#   SSH_USER        VM SSH 계정 (기본: ubuntu)
#
# 종료 코드:
#   0  정상 완료
#   1  실행 오류(사전 조건 누락, 중복 실행, kubectl/terraform/ssh 실패)
#   2  사용법 또는 인자 오류
#
# 의존 명령: kubectl, terraform(edge/stop), ssh(edge/stop), sed, tr, grep, mktemp
set -euo pipefail

readonly POD_NS="patchstep"
readonly POD_NAME="s4-mock-sender"
# 실행 전 Claude가 공식 이미지 태그+digest로 치환한다(latest 금지).
readonly SENDER_IMAGE="python:3.13-alpine@sha256:b47659d21a60135f52f162f9a9234784dcef99bdbaf6cd57c8486bfd0eddb29d"   # Claude 고정(sink와 같은 이미지 — 노드 캐시 재사용, 교차 검토 S-03②)
readonly SINK_SVC_HOST="mock-sink.mock-sink.svc"
readonly SINK_SVC_PORT="19999"
readonly SINK_NODE_PORT="31999"
readonly DEFAULT_DURATION=300
readonly REMOTE_DIR="/tmp"
readonly REMOTE_PID="${REMOTE_DIR}/s4-mock-edge.pid"
readonly REMOTE_LOG="${REMOTE_DIR}/s4-mock-edge.log"
readonly REMOTE_SCRIPT="${REMOTE_DIR}/s4-mock-edge.sh"
readonly REMOTE_TARGET="${REMOTE_DIR}/s4-mock-edge.target"

KUBECONFIG="${KUBECONFIG:-${HOME}/.kube/patchstep.config}"
TF_DIR="${TF_DIR:-terraform}"
SSH_KEY="${SSH_KEY:-}"   # 비우면 ssh 기본 키·ssh-agent 사용(backup.sh와 같음, Claude 수정 — 키 파일 경로를 검사하지 않는다)
SSH_USER="${SSH_USER:-ubuntu}"

TMP_DIR=""
SSH_OPTS=()

# trap EXIT에서 호출된다(shellcheck 0.12 SC2329 오탐 방지).
# shellcheck disable=SC2329
cleanup() {
  if [[ -n "${TMP_DIR:-}" && -d "$TMP_DIR" ]]; then
    rm -rf -- "$TMP_DIR"
  fi
}
trap 'cleanup' EXIT

usage() {
  cat <<'EOF'
사용법: bash tests/s4-mock-sender.sh pod|edge|stop [초=300]

모드:
  pod [초]        patchstep ns에 s4-mock-sender 파드 생성(1초마다 2 MiB 송신, 기본 300초)
  edge [초]       edge-nginx VM에 백그라운드 송신 루프 기동(1초마다 1 KiB -> 워커:31999, 기본 300초)
  stop            송신 파드 삭제, edge 백그라운드 루프 종료, 양쪽 ok/fail 건수 요약 출력

옵션:
  -h, --help      이 도움말 출력

환경 변수:
  KUBECONFIG      kubeconfig 경로 (기본: $HOME/.kube/patchstep.config)
  TF_DIR          Terraform 루트 디렉터리 (기본: terraform)
  SSH_KEY         VM SSH 개인키 경로 (기본: 비움 = ssh 기본 키·agent)
  SSH_USER        VM SSH 계정 (기본: ubuntu)

종료 코드:
  0  정상 완료
  1  실행 오류
  2  사용법 또는 인자 오류
EOF
}

log() {
  printf '[s4-mock-sender] %s\n' "$*"
}

warn() {
  printf '[s4-mock-sender][경고] %s\n' "$*" >&2
}

err() {
  printf '[s4-mock-sender][오류] %s\n' "$*" >&2
}

# 출력이나 오류 메시지에 IPv4 주소가 남지 않도록 마스킹한다.
mask_stream() {
  sed -E 's/([0-9]{1,3}\.){3}[0-9]{1,3}/****/g'
}

require_cmd() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    err "필수 명령을 찾을 수 없습니다: ${cmd}"
    exit 1
  fi
}

is_positive_int() {
  [[ "$1" =~ ^[1-9][0-9]*$ ]]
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

check_kubeconfig() {
  require_cmd kubectl
  if [[ ! -r "$KUBECONFIG" ]]; then
    err "KUBECONFIG 파일을 읽을 수 없습니다(경로만 확인, 내용 미열람)."
    exit 1
  fi
}

get_edge_ip() {
  local raw=""
  require_cmd terraform
  if ! raw="$(terraform -chdir="$TF_DIR" output -raw edge_nginx_ip 2>"$TMP_DIR/tf.err")"; then
    err "terraform output(edge_nginx_ip) 조회에 실패했습니다."
    mask_stream < "$TMP_DIR/tf.err" >&2
    return 1
  fi
  raw="${raw//$'\r'/}"
  raw="${raw//$'\n'/}"
  if ! is_ipv4 "$raw"; then
    err "terraform output(edge_nginx_ip) 값이 유효한 IPv4 형식이 아닙니다."
    return 1
  fi
  printf '%s' "$raw"
}

# CKS Ready 워커 노드 중 첫 번째 InternalIP를 조회한다(화면 출력 금지).
get_worker_ip() {
  local node_name="" raw_ip="" labels="" ready_status="" node_ip="" lower_name=""
  local fallback_ip=""
  if ! kubectl --kubeconfig "$KUBECONFIG" get nodes \
    -o jsonpath='{range .items[*]}{.metadata.name}{"|"}{.status.addresses[?(@.type=="InternalIP")].address}{"|"}{.metadata.labels}{"|"}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' \
    >"$TMP_DIR/nodes.raw" 2>"$TMP_DIR/nodes.err"; then
    err "CKS 노드 IP 조회에 실패했습니다."
    mask_stream < "$TMP_DIR/nodes.err" >&2
    return 1
  fi

  tr -d '\r' < "$TMP_DIR/nodes.raw" > "$TMP_DIR/nodes.clean"

  while IFS='|' read -r node_name raw_ip labels ready_status; do
    [[ -z "$node_name" ]] && continue
    node_ip="${raw_ip%% *}"
    if ! is_ipv4 "$node_ip"; then
      continue
    fi
    lower_name="$(printf '%s' "$node_name" | tr '[:upper:]' '[:lower:]')"
    if [[ "$labels" == *"node-role.kubernetes.io/control-plane"* \
       || "$labels" == *"node-role.kubernetes.io/master"* \
       || "$lower_name" == *control* ]]; then
      continue
    fi
    if [[ "$ready_status" == "True" ]]; then
      printf '%s' "$node_ip"
      return 0
    fi
    if [[ -z "$fallback_ip" ]]; then
      fallback_ip="$node_ip"
    fi
  done < "$TMP_DIR/nodes.clean"

  if [[ -n "$fallback_ip" ]]; then
    printf '%s' "$fallback_ip"
    return 0
  fi

  err "유효한 CKS 워커 노드 InternalIP를 찾을 수 없습니다."
  return 1
}

build_ssh_opts() {
  require_cmd ssh
  SSH_OPTS=(
    -o BatchMode=yes
    -o ConnectTimeout=10
    -o StrictHostKeyChecking=accept-new
  )
  if [[ -n "$SSH_KEY" ]]; then SSH_OPTS=(-i "$SSH_KEY" "${SSH_OPTS[@]}"); fi
}

start_pod() {
  local duration="$1"
  check_kubeconfig

  if [[ "$SENDER_IMAGE" == "<SENDER_IMAGE>" ]]; then
    err "SENDER_IMAGE가 자리표시자 상태입니다. 실행 전 공식 이미지 태그+digest로 고정하세요."
    exit 1
  fi

  if ! kubectl --kubeconfig "$KUBECONFIG" get namespace "$POD_NS" >/dev/null 2>"$TMP_DIR/ns.err"; then
    err "${POD_NS} 네임스페이스를 찾을 수 없습니다."
    mask_stream < "$TMP_DIR/ns.err" >&2
    exit 1
  fi

  if kubectl --kubeconfig "$KUBECONFIG" -n "$POD_NS" get pod "$POD_NAME" >/dev/null 2>&1; then
    err "${POD_NS}/${POD_NAME} 파드가 이미 존재합니다. 먼저 'stop'으로 정리하세요."
    exit 1
  fi

  log "${POD_NS}/${POD_NAME} 파드 생성 중 (대상=${SINK_SVC_HOST}:${SINK_SVC_PORT}, 지속=${duration}초, 회당 2 MiB)..."

  # 차트 라벨(patchstep-api/valkey)을 붙이지 않아 Service/PDB/HPA에 간섭하지 않는다.
  # Argo CD tracking-id 주석이 없어 Argo CD prune 대상에서도 제외된다.
  if ! kubectl --kubeconfig "$KUBECONFIG" apply -f - >"$TMP_DIR/apply.out" 2>&1 <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: ${POD_NAME}
  namespace: ${POD_NS}
  labels:
    app.kubernetes.io/name: ${POD_NAME}
    app.kubernetes.io/part-of: patchstep-s4-test
spec:
  restartPolicy: Never
  automountServiceAccountToken: false
  securityContext:
    runAsNonRoot: true
    runAsUser: 10001
    runAsGroup: 10001
    fsGroup: 10001
    seccompProfile:
      type: RuntimeDefault
  containers:
    - name: sender
      image: ${SENDER_IMAGE}
      imagePullPolicy: IfNotPresent
      env:
        - name: PYTHONDONTWRITEBYTECODE
          value: "1"
        - name: PYTHONUNBUFFERED
          value: "1"
        - name: S4_TARGET_HOST
          value: "${SINK_SVC_HOST}"
        - name: S4_TARGET_PORT
          value: "${SINK_SVC_PORT}"
        - name: S4_DURATION
          value: "${duration}"
      command:
        - python3
        - -u
        - -c
        - |
          import datetime
          import os
          import signal
          import socket
          import time

          HOST = os.environ["S4_TARGET_HOST"]
          PORT = int(os.environ["S4_TARGET_PORT"])
          DURATION = int(os.environ["S4_DURATION"])
          TOTAL_BYTES = 2 * 1024 * 1024
          CHUNK = b"A" * 65536
          STOP = False

          def utc_now():
              return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

          def _stop(_sig, _frame):
              global STOP
              STOP = True

          signal.signal(signal.SIGTERM, _stop)
          signal.signal(signal.SIGINT, _stop)

          # S4 더미 시크릿 노출 주입(docs/PLAN.md 489줄 키 이름 그대로, 값 부분 미기록)
          dummy_key = "DUMMY" + "_PATCH_KEY_ROTATE_01"
          print(f"{utc_now()} leak {dummy_key}", flush=True)

          deadline = time.monotonic() + DURATION
          seq = 0
          while not STOP and time.monotonic() < deadline:
              t0 = time.monotonic()
              seq += 1
              ok = False
              try:
                  with socket.create_connection((HOST, PORT), timeout=2.0) as sock:
                      sock.settimeout(2.0)
                      header = f"S4-POD-EGRESS seq={seq} ".encode("ascii")
                      sock.sendall(header)
                      rem = TOTAL_BYTES - len(header)
                      while rem > 0 and not STOP:
                          n = 65536 if rem >= 65536 else rem
                          sock.sendall(CHUNK[:n])
                          rem -= n
                      ok = rem == 0
              except OSError:
                  ok = False
              status = "ok" if ok else "fail"
              print(f"{utc_now()} sent {status}", flush=True)
              elapsed = time.monotonic() - t0
              if not STOP and elapsed < 1.0:
                  time.sleep(1.0 - elapsed)
      resources:
        requests:
          cpu: 50m
          memory: 32Mi
        limits:
          cpu: 200m
          memory: 64Mi
      securityContext:
        allowPrivilegeEscalation: false
        readOnlyRootFilesystem: true
        runAsNonRoot: true
        runAsUser: 10001
        runAsGroup: 10001
        capabilities:
          drop:
            - ALL
        seccompProfile:
          type: RuntimeDefault
EOF
  then
    err "송신 파드 생성에 실패했습니다."
    mask_stream < "$TMP_DIR/apply.out" >&2
    exit 1
  fi
  mask_stream < "$TMP_DIR/apply.out"

  if kubectl --kubeconfig "$KUBECONFIG" -n "$POD_NS" wait \
    --for=condition=Ready "pod/${POD_NAME}" --timeout=60s >"$TMP_DIR/wait.out" 2>&1; then
    log "${POD_NS}/${POD_NAME} 파드 기동 완료(Running)."
  else
    warn "60초 내 Ready 확인을 마치지 못했습니다. 상태를 확인하세요."
    mask_stream < "$TMP_DIR/wait.out" >&2
  fi
}

start_edge() {
  local duration="$1"
  local edge_ip="" worker_ip=""

  check_kubeconfig
  build_ssh_opts

  if ! edge_ip="$(get_edge_ip)"; then
    exit 1
  fi
  if ! worker_ip="$(get_worker_ip)"; then
    exit 1
  fi

  log "edge-nginx VM 모의 송신 루프 기동 중 (포트=${SINK_NODE_PORT}, 지속=${duration}초, 회당 1 KiB, sudo 미사용)..."

  # 원격 실행 스크립트를 stdin('bash -s')으로 전달해 대상 워커 IP가 명령줄·ps에 노출되지 않게 한다.
  if ! {
    printf 'DURATION=%q\n' "$duration"
    printf 'TARGET_PORT=%q\n' "$SINK_NODE_PORT"
    printf 'PID_FILE=%q\n' "$REMOTE_PID"
    printf 'LOG_FILE=%q\n' "$REMOTE_LOG"
    printf 'SCRIPT_FILE=%q\n' "$REMOTE_SCRIPT"
    printf 'TARGET_FILE=%q\n' "$REMOTE_TARGET"
    printf 'TARGET_IP=%q\n' "$worker_ip"
    cat <<'REMOTE_EOF'
set -euo pipefail

if [[ -f "$PID_FILE" ]]; then
  old_pid="$(head -n 1 "$PID_FILE" 2>/dev/null | tr -d '[:space:]' || true)"
  if [[ "$old_pid" =~ ^[0-9]+$ ]] && kill -0 "$old_pid" 2>/dev/null; then
    echo "이미 실행 중인 edge 송신 루프가 있습니다(pid=${old_pid}). 먼저 stop으로 종료하세요." >&2
    exit 1
  fi
  rm -f -- "$PID_FILE"
fi

umask 077
printf '%s\n' "$TARGET_IP" > "$TARGET_FILE"
chmod 0600 "$TARGET_FILE"
: > "$LOG_FILE"
chmod 0600 "$LOG_FILE"

cat > "$SCRIPT_FILE" <<'LOOP_EOF'
#!/usr/bin/env bash
set -euo pipefail

DURATION="$1"
TARGET_PORT="$2"
PID_FILE="$3"
LOG_FILE="$4"
TARGET_FILE="$5"

cleanup() {
  rm -f -- "$PID_FILE" "$TARGET_FILE"
}
trap cleanup EXIT TERM INT

# 1 KiB(1024바이트) 더미 페이로드 패딩 생성(외부 패키지 없이 bash 내장 기능만 사용)
printf -v PAD '%*s' 1024 ''
PAD="${PAD// /E}"

END_TS=$(( $(date -u +%s) + DURATION ))
SEQ=0

while (( $(date -u +%s) < END_TS )); do
  t0="$(date -u +%s)"
  SEQ=$((SEQ + 1))
  prefix="S4-EDGE-EGRESS seq=${SEQ} "
  need=$(( 1024 - ${#prefix} ))
  if (( need > 0 )); then
    payload="${prefix}${PAD:0:need}"
  else
    payload="${prefix:0:1024}"
  fi

  # ufw default deny outgoing 시 SYN DROP 대기가 길어지지 않도록 timeout 2초를 건다.
  # 대상 IP는 0600 파일에서 읽어 명령줄 인자(ps)에 노출하지 않는다.
  if timeout -k 1 2 bash -c 'set -e; ip="$(tr -d "\r\n" < "$1")"; exec 3<>"/dev/tcp/${ip}/$2"; printf "%s" "$3" >&3; exec 3>&-' \
    _ "$TARGET_FILE" "$TARGET_PORT" "$payload" >/dev/null 2>&1; then
    printf '%s sent ok\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$LOG_FILE"
  else
    printf '%s sent fail\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$LOG_FILE"
  fi

  t1="$(date -u +%s)"
  if (( t1 <= t0 )); then
    sleep 1
  fi
done
LOOP_EOF
chmod 0700 "$SCRIPT_FILE"

# SSH 세션이 백그라운드 프로세스의 표준 입출력을 기다리며 걸리지 않도록 모두 /dev/null로 분리한다.
nohup bash "$SCRIPT_FILE" "$DURATION" "$TARGET_PORT" "$PID_FILE" "$LOG_FILE" "$TARGET_FILE" \
  </dev/null >/dev/null 2>&1 &
bg_pid=$!
printf '%s\n' "$bg_pid" > "$PID_FILE"
printf 'STARTED pid=%s\n' "$bg_pid"
REMOTE_EOF
  } | ssh "${SSH_OPTS[@]}" "${SSH_USER}@${edge_ip}" 'bash -s' >"$TMP_DIR/edge-start.out" 2>"$TMP_DIR/edge-start.err"; then
    err "edge-nginx 모의 송신 루프 기동에 실패했습니다."
    mask_stream < "$TMP_DIR/edge-start.err" >&2
    exit 1
  fi

  local started_line=""
  started_line="$(head -n 1 "$TMP_DIR/edge-start.out" | tr -d '\r' | mask_stream || true)"
  log "edge-nginx 모의 송신 기동 완료 (${started_line:-STARTED}, PID=${REMOTE_PID}, 로그=${REMOTE_LOG})."
}

stop_all() {
  local pod_state="미확인" pod_ok=0 pod_fail=0
  local edge_state="미확인" edge_ok=0 edge_fail=0
  local edge_ip="" line="" rc=0

  # 1) patchstep/s4-mock-sender 파드 로그 집계 및 삭제
  if command -v kubectl >/dev/null 2>&1 && [[ -r "$KUBECONFIG" ]]; then
    if kubectl --kubeconfig "$KUBECONFIG" -n "$POD_NS" get pod "$POD_NAME" >/dev/null 2>&1; then
      kubectl --kubeconfig "$KUBECONFIG" -n "$POD_NS" logs "$POD_NAME" \
        >"$TMP_DIR/pod.log" 2>"$TMP_DIR/pod-log.err" || true
      pod_ok="$(tr -d '\r' < "$TMP_DIR/pod.log" | grep -c ' sent ok$' || true)"
      pod_fail="$(tr -d '\r' < "$TMP_DIR/pod.log" | grep -c ' sent fail$' || true)"
      if kubectl --kubeconfig "$KUBECONFIG" -n "$POD_NS" delete pod "$POD_NAME" \
        --ignore-not-found --grace-period=5 >"$TMP_DIR/pod-del.out" 2>&1; then
        pod_state="삭제 완료"
      else
        pod_state="삭제 실패"
        err "${POD_NS}/${POD_NAME} 파드 삭제에 실패했습니다."
        mask_stream < "$TMP_DIR/pod-del.out" >&2
        rc=1
      fi
    else
      pod_state="실행 중인 파드 없음"
    fi
  else
    pod_state="건너뜀(kubectl 또는 KUBECONFIG 불가)"
    warn "kubectl 또는 KUBECONFIG를 사용할 수 없어 파드 정리를 건너뜁니다."
    rc=1
  fi

  # 2) edge-nginx 백그라운드 루프 종료, 로그 집계 및 임시 파일 정리(sudo 미사용)
  if command -v terraform >/dev/null 2>&1 && command -v ssh >/dev/null 2>&1 ; then
    build_ssh_opts
    if edge_ip="$(get_edge_ip)"; then
      if {
        printf 'PID_FILE=%q\n' "$REMOTE_PID"
        printf 'LOG_FILE=%q\n' "$REMOTE_LOG"
        printf 'SCRIPT_FILE=%q\n' "$REMOTE_SCRIPT"
        printf 'TARGET_FILE=%q\n' "$REMOTE_TARGET"
        cat <<'REMOTE_STOP_EOF'
set -euo pipefail

stopped="no"
if [[ -f "$PID_FILE" ]]; then
  pid="$(head -n 1 "$PID_FILE" 2>/dev/null | tr -d '[:space:]' || true)"
  if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
    kill "$pid" 2>/dev/null || true
    for _ in 1 2 3; do
      kill -0 "$pid" 2>/dev/null || break
      sleep 1
    done
    if kill -0 "$pid" 2>/dev/null; then
      kill -9 "$pid" 2>/dev/null || true
    fi
    stopped="yes"
  fi
fi

ok_cnt=0
fail_cnt=0
log_found="no"
if [[ -f "$LOG_FILE" ]]; then
  log_found="yes"
  ok_cnt="$(grep -c ' sent ok$' "$LOG_FILE" || true)"
  fail_cnt="$(grep -c ' sent fail$' "$LOG_FILE" || true)"
fi

rm -f -- "$PID_FILE" "$TARGET_FILE" "$SCRIPT_FILE" "$LOG_FILE"

printf 'STOPPED=%s\nLOG_FOUND=%s\nOK=%s\nFAIL=%s\n' "$stopped" "$log_found" "$ok_cnt" "$fail_cnt"
REMOTE_STOP_EOF
      } | ssh "${SSH_OPTS[@]}" "${SSH_USER}@${edge_ip}" 'bash -s' >"$TMP_DIR/edge-stop.out" 2>"$TMP_DIR/edge-stop.err"; then
        local e_stopped="no" e_log_found="no"
        while IFS= read -r line || [[ -n "$line" ]]; do
          line="${line%$'\r'}"
          case "$line" in
            STOPPED=*) e_stopped="${line#STOPPED=}" ;;
            LOG_FOUND=*) e_log_found="${line#LOG_FOUND=}" ;;
            OK=*) edge_ok="${line#OK=}" ;;
            FAIL=*) edge_fail="${line#FAIL=}" ;;
          esac
        done < "$TMP_DIR/edge-stop.out"
        if [[ "$e_stopped" == "yes" ]]; then
          edge_state="루프 종료·정리 완료"
        elif [[ "$e_log_found" == "yes" ]]; then
          edge_state="이미 종료됨(로그 집계·정리 완료)"
        else
          edge_state="실행 이력 없음"
        fi
      else
        edge_state="SSH 정리 실패"
        err "edge-nginx 루프 종료에 실패했습니다."
        mask_stream < "$TMP_DIR/edge-stop.err" >&2
        rc=1
      fi
    else
      edge_state="건너뜀(edge_nginx_ip 조회 실패)"
      rc=1
    fi
  else
    edge_state="건너뜀(terraform·ssh 불가)"
    warn "terraform·ssh를 사용할 수 없어 edge 정리를 건너뜁니다."
    rc=1
  fi

  log "================ S4 모의 송신 종료 요약 ================"
  log "pod  (${POD_NS}/${POD_NAME}) : 상태=${pod_state}, ok=${pod_ok}건, fail=${pod_fail}건"
  log "edge (edge-nginx /tmp 루프)     : 상태=${edge_state}, ok=${edge_ok}건, fail=${edge_fail}건"
  log "======================================================="

  return "$rc"
}

main() {
  if (( $# < 1 || $# > 2 )); then
    usage >&2
    exit 2
  fi

  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
  esac

  local mode="$1"
  local duration="${2:-$DEFAULT_DURATION}"

  case "$mode" in
    pod|edge)
      if ! is_positive_int "$duration"; then
        err "지속 시간(초)은 1 이상의 정수여야 합니다: ${duration}"
        usage >&2
        exit 2
      fi
      ;;
    stop)
      if (( $# > 1 )); then
        err "stop 모드는 추가 인자를 받지 않습니다."
        usage >&2
        exit 2
      fi
      ;;
    *)
      err "알 수 없는 모드입니다: ${mode}"
      usage >&2
      exit 2
      ;;
  esac

  TMP_DIR="$(mktemp -d)"

  case "$mode" in
    pod)
      start_pod "$duration"
      ;;
    edge)
      start_edge "$duration"
      ;;
    stop)
      stop_all
      ;;
  esac
}

main "$@"
