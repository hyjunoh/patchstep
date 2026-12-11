#!/usr/bin/env bash
# Patchstep(패치스텝) P4-하 S4(보안 사고) 1차 차단 "전" 증거 보존 스크립트.
#
# 목적:
#   - 격리·1차 차단 전에 edge-nginx 로그·설정·ufw 상태와 K8s(patchstep·mock-sink) 로그·객체를
#     저장소 바깥 원본 폴더(<raw 루트>/<UTC 스탬프>/)에 보존하고 SHA256SUMS.txt를 생성한다.
#   - 텍스트 파일만 scripts/masked-logs.sh --stdin으로 마스킹해 evidence/s4-preserved/<상대경로>에 저장하고,
#     원본 무결성 기록으로 raw의 SHA256SUMS.txt를 evidence/s4-preserved/SHA256SUMS.txt로 그대로 복사한다.
#   - 마스킹 완료 뒤 evidence/s4-preserved/에 IPv4 또는 더미 시크릿 접두어(DUMMY_)가 남으면 실패 처리한다.
#
# 승인 전제:
#   - 이 스크립트는 클러스터 읽기(kubectl get/logs)와 원격 증거 수집(ssh sudo patchstep-edge-collect)을 수행하고
#     evidence/s4-preserved/를 갱신한다. 사람이 `git diff`를 확인하고 승인한 뒤 실행한다(M-14·M-16).
#   - 원본 폴더는 반드시 저장소 바깥 경로만 허용한다(저장소 내부 지정 시 거부).
#
# 사용법:
#   bash scripts/s4-preserve.sh [raw 루트, 기본 $HOME/s4-preserved-raw]
#
# 옵션:
#   -h, --help      이 도움말 출력
#
# 환경 변수:
#   KUBECONFIG      kubeconfig 경로 (기본: $HOME/.kube/patchstep.config)
#   TF_DIR          Terraform 루트 디렉터리 (기본: <저장소>/terraform)
#   SSH_KEY         VM SSH 개인키 경로 (기본: 비움 = ssh 기본 키·agent)
#   SSH_USER        VM SSH 계정 (기본: ubuntu)
#
# 종료 코드:
#   0  원본 보존·해시·마스킹 사본·잔존 유출 검사 모두 성공
#   1  실행 오류 또는 마스킹 후 IPv4/더미 시크릿 잔존 검출
#   2  사용법 오류 또는 저장소 내부 원본 경로 지정 거부
#
# 의존 명령: ssh, tar, kubectl, terraform, sha256sum, perl, find, sed, tr, mktemp
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
readonly SCRIPT_DIR REPO_ROOT

readonly MASKED_LOGS_SCRIPT="${REPO_ROOT}/scripts/masked-logs.sh"
readonly MASKED_OUT_DIR="${REPO_ROOT}/evidence/s4-preserved"
readonly TARGET_SECONDS=60

KUBECONFIG="${KUBECONFIG:-${HOME}/.kube/patchstep.config}"
TF_DIR="${TF_DIR:-${REPO_ROOT}/terraform}"
SSH_KEY="${SSH_KEY:-}"   # 비우면 ssh 기본 키·ssh-agent 사용(backup.sh와 같음, Claude 수정 — 키 파일 경로를 검사하지 않는다)
SSH_USER="${SSH_USER:-ubuntu}"

RAW_ROOT="${HOME}/s4-preserved-raw"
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
사용법: bash scripts/s4-preserve.sh [raw 루트]

설명:
  S4 1차 차단 전에 edge-nginx 및 K8s(patchstep·mock-sink) 원본 증거를 저장소 밖
  <raw 루트>/<UTC 스탬프>/에 저장하고, 텍스트 파일만 마스킹해 evidence/s4-preserved/에
  사본과 원본 SHA256SUMS.txt를 생성한다(목표 <= 60초).

인자:
  raw 루트        원본 보존 상위 폴더 (기본: $HOME/s4-preserved-raw, 저장소 밖만 허용)

옵션:
  -h, --help      이 도움말 출력

환경 변수:
  KUBECONFIG      kubeconfig 경로 (기본: $HOME/.kube/patchstep.config)
  TF_DIR          Terraform 루트 디렉터리 (기본: <저장소>/terraform)
  SSH_KEY         VM SSH 개인키 경로 (기본: 비움 = ssh 기본 키·agent)
  SSH_USER        VM SSH 계정 (기본: ubuntu)

종료 코드:
  0  성공
  1  수집 실패 또는 마스킹 잔존 유출 검출
  2  사용법 오류 또는 저장소 내부 경로 거부
EOF
}

log() {
  printf '[s4-preserve] %s\n' "$*"
}

warn() {
  printf '[s4-preserve][경고] %s\n' "$*" >&2
}

err() {
  printf '[s4-preserve][오류] %s\n' "$*" >&2
}

# 오류 스트림에 IPv4 주소가 섞여 나오지 않도록 마스킹한다.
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

# 대상 경로가 저장소 루트 바깥인지 심볼릭 링크·상대 경로를 정규화해 검사한다.
# 반환 0: 저장소 밖(허용), 반환 1: 저장소 안(거부)
is_outside_repo() {
  local target_path="$1"
  local repo_path="$2"
  perl -MCwd=abs_path -MFile::Spec -e '
    use strict;
    use warnings;
    my ($raw_in, $repo_in) = @ARGV;
    sub canon {
      my ($p) = @_;
      $p = File::Spec->canonpath(File::Spec->rel2abs($p));
      my @parts;
      my $cur = $p;
      while (!-e $cur) {
        my ($vol, $dirs, $file) = File::Spec->splitpath($cur);
        if ($file eq "") {
          $cur =~ s{[/\\]+$}{};
          ($vol, $dirs, $file) = File::Spec->splitpath($cur);
        }
        last if $file eq "";
        unshift @parts, $file;
        $dirs =~ s{[/\\]+$}{};
        my $parent = File::Spec->catpath($vol, $dirs, "");
        last if $parent eq $cur;
        $cur = $parent;
      }
      my $base = (-e $cur) ? (abs_path($cur) // $cur) : $cur;
      my $full = @parts ? File::Spec->catfile($base, @parts) : $base;
      $full = File::Spec->canonpath($full);
      $full =~ s{\\}{/}g;
      $full =~ s{/+$}{};
      return $full;
    }
    my $r = canon($raw_in);
    my $g = canon($repo_in);
    if ($^O =~ /msys|cygwin|MSWin32/i) {
      $r = lc($r);
      $g = lc($g);
    }
    exit 1 if $r eq $g || index($r, $g . "/") == 0;
    exit 0;
  ' "$target_path" "$repo_path"
}

get_edge_ip() {
  local raw=""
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

# 일반 텍스트 파일 여부 판별(바이너리·압축 파일·심볼릭 링크 제외).
is_text_file() {
  local path="$1"
  case "$path" in
    *.gz|*.tgz|*.tar|*.zip|*.bz2|*.xz|*.zst|*.7z|*.png|*.jpg|*.jpeg|*.pdf|*.bin)
      return 1
      ;;
  esac
  perl -e 'exit((-f $ARGV[0] && !-l $ARGV[0] && (-z $ARGV[0] || -T $ARGV[0])) ? 0 : 1)' "$path"
}

# 마스킹된 디렉터리 전체에서 IPv4 또는 더미 시크릿 접두어(DUMMY_) 잔존 여부를 검사한다.
verify_no_leaks() {
  local scan_dir="$1"
  perl -MFile::Find -e '
    use strict;
    use warnings;
    my ($root) = @ARGV;
    my $ipv4_re  = qr/(?<![0-9.])(?:(?:25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])\.){3}(?:25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])(?![0-9.])/;
    my $dummy_re = qr/DUMMY_/;
    my $leaks = 0;
    find(sub {
      return unless -f $_ && !-l $_;
      my $full = $File::Find::name;
      (my $rel = $full) =~ s{^\Q$root\E/?}{};
      open my $fh, "<", $_ or die "열기 실패($rel): $!\n";
      my $lineno = 0;
      while (my $line = <$fh>) {
        $lineno++;
        if ($line =~ $ipv4_re) {
          print STDERR "[s4-preserve][오류] 마스킹 잔존 IPv4 검출: $rel:$lineno\n";
          $leaks++;
        }
        if ($line =~ $dummy_re) {
          print STDERR "[s4-preserve][오류] 마스킹 잔존 더미 시크릿 접두어 검출: $rel:$lineno\n";
          $leaks++;
        }
      }
      close $fh;
    }, $root);
    exit($leaks > 0 ? 1 : 0);
  ' "$scan_dir"
}

# 인자 파싱
HAS_ROOT=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      if (( $# > 1 )); then
        err "원본 루트 경로는 하나만 지정할 수 있습니다."
        usage >&2
        exit 2
      fi
      if (( $# == 1 )); then
        if (( HAS_ROOT == 1 )); then
          err "원본 루트 경로는 하나만 지정할 수 있습니다."
          usage >&2
          exit 2
        fi
        RAW_ROOT="$1"
        HAS_ROOT=1
      fi
      break
      ;;
    -*)
      err "알 수 없는 옵션입니다: $1"
      usage >&2
      exit 2
      ;;
    *)
      if (( HAS_ROOT == 1 )); then
        err "원본 루트 경로는 하나만 지정할 수 있습니다."
        usage >&2
        exit 2
      fi
      RAW_ROOT="$1"
      HAS_ROOT=1
      shift
      ;;
  esac
done

if [[ -z "$RAW_ROOT" ]]; then
  err "원본 루트 경로가 비어 있습니다."
  usage >&2
  exit 2
fi

for cmd in ssh tar kubectl terraform sha256sum perl find sed tr mktemp; do
  require_cmd "$cmd"
done

if [[ ! -f "$MASKED_LOGS_SCRIPT" ]]; then
  err "마스킹 스크립트를 찾을 수 없습니다: scripts/masked-logs.sh"
  exit 1
fi

# 저장소 내부 경로 차단(디렉터리 생성 전 1차 검사)
if ! is_outside_repo "$RAW_ROOT" "$REPO_ROOT"; then
  err "원본 보존 경로는 저장소 바깥에만 지정할 수 있습니다(저장소 내부 경로 거부)."
  exit 2
fi

if [[ ! -r "$KUBECONFIG" ]]; then
  err "KUBECONFIG 파일을 읽을 수 없습니다(경로만 확인, 내용 미열람)."
  exit 1
fi


SECONDS=0
START_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
TMP_DIR="$(mktemp -d)"

mkdir -p -- "$RAW_ROOT"
# 디렉터리 생성·심볼릭 링크 해소 뒤 2차 확인
if ! is_outside_repo "$RAW_ROOT" "$REPO_ROOT"; then
  err "정규화된 원본 보존 경로가 저장소 내부로 확인되어 중단합니다."
  exit 2
fi

RAW_RUN_DIR="${RAW_ROOT}/${STAMP}"
mkdir -p -- "$RAW_RUN_DIR/k8s/logs/patchstep"

SSH_OPTS=(
  -o BatchMode=yes
  -o ConnectTimeout=10
  -o StrictHostKeyChecking=accept-new
)
if [[ -n "$SSH_KEY" ]]; then SSH_OPTS=(-i "$SSH_KEY" "${SSH_OPTS[@]}"); fi

log "증거 보존 시작 (시작 UTC=${START_UTC}, 스탬프=${STAMP})"

# ---------------------------------------------------------------------------
# 1) edge-nginx 증거 수집(patchstep-edge-collect -> tar.gz 저장 및 해제)
# ---------------------------------------------------------------------------
if ! EDGE_IP="$(get_edge_ip)"; then
  exit 1
fi

log "1/4: edge-nginx 원본 증거 수집 중(patchstep-edge-collect)..."
if ! ssh "${SSH_OPTS[@]}" "${SSH_USER}@${EDGE_IP}" \
  'sudo /usr/local/sbin/patchstep-edge-collect' \
  >"$RAW_RUN_DIR/edge-evidence.tar.gz" 2>"$TMP_DIR/edge-collect.err"; then
  err "edge-nginx 증거 수집(patchstep-edge-collect)에 실패했습니다."
  mask_stream < "$TMP_DIR/edge-collect.err" >&2
  exit 1
fi

if [[ ! -s "$RAW_RUN_DIR/edge-evidence.tar.gz" ]]; then
  err "edge-evidence.tar.gz 파일이 비어 있습니다."
  exit 1
fi

if ! tar --no-same-owner -xzf "$RAW_RUN_DIR/edge-evidence.tar.gz" -C "$RAW_RUN_DIR" \
  2>"$TMP_DIR/tar.err"; then
  # Windows Git Bash는 절대 경로 심볼릭 링크(sites-enabled → sites-available)를 만들지 못한다(S4 실행 중 발견, Claude 수정).
  #   심볼릭 링크 오류뿐이면 경고로 넘긴다 — 원본 tar.gz와 그 해시가 raw에 그대로 남는다.
  if grep -vqE 'Cannot create symlink|Exiting with failure status' "$TMP_DIR/tar.err"; then
    err "edge-evidence.tar.gz 압축 해제에 실패했습니다."
    mask_stream < "$TMP_DIR/tar.err" >&2
    exit 1
  fi
  warn "심볼릭 링크 $(grep -c 'Cannot create symlink' "$TMP_DIR/tar.err")개는 풀지 못했습니다(원본 tar.gz에 보존)."
fi

# ---------------------------------------------------------------------------
# 2) K8s 증거 수집(patchstep 로그·pods·events·netpol, mock-sink sink.log)
# ---------------------------------------------------------------------------
log "2/4: K8s(patchstep·mock-sink) 로그 및 매니페스트 수집 중..."

if ! kubectl --kubeconfig "$KUBECONFIG" -n patchstep get pods -o yaml \
  >"$RAW_RUN_DIR/k8s/patchstep-pods.yaml" 2>"$TMP_DIR/k8s.err"; then
  err "patchstep pods YAML 수집에 실패했습니다."
  mask_stream < "$TMP_DIR/k8s.err" >&2
  exit 1
fi

if ! kubectl --kubeconfig "$KUBECONFIG" -n patchstep get events --sort-by=.lastTimestamp -o yaml \
  >"$RAW_RUN_DIR/k8s/patchstep-events.yaml" 2>"$TMP_DIR/k8s.err"; then
  err "patchstep events YAML 수집에 실패했습니다."
  mask_stream < "$TMP_DIR/k8s.err" >&2
  exit 1
fi

if ! kubectl --kubeconfig "$KUBECONFIG" -n patchstep get networkpolicy -o yaml \
  >"$RAW_RUN_DIR/k8s/patchstep-netpol.yaml" 2>"$TMP_DIR/k8s.err"; then
  err "patchstep NetworkPolicy YAML 수집에 실패했습니다."
  mask_stream < "$TMP_DIR/k8s.err" >&2
  exit 1
fi

if ! kubectl --kubeconfig "$KUBECONFIG" -n patchstep get pods \
  -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' \
  >"$TMP_DIR/patchstep-pods.list" 2>"$TMP_DIR/k8s.err"; then
  err "patchstep 파드 이름 목록 조회에 실패했습니다."
  mask_stream < "$TMP_DIR/k8s.err" >&2
  exit 1
fi

tr -d '\r' < "$TMP_DIR/patchstep-pods.list" > "$TMP_DIR/patchstep-pods.clean"
while IFS= read -r pod_name || [[ -n "$pod_name" ]]; do
  [[ -z "$pod_name" ]] && continue
  if ! kubectl --kubeconfig "$KUBECONFIG" -n patchstep logs "$pod_name" \
    --all-containers --timestamps \
    >"$RAW_RUN_DIR/k8s/logs/patchstep/${pod_name}.log" 2>"$TMP_DIR/pod-log.err"; then
    warn "patchstep/${pod_name} 로그 수집 중 경고 발생(초기화 중일 수 있음)."
    mask_stream < "$TMP_DIR/pod-log.err" >&2
  fi
done < "$TMP_DIR/patchstep-pods.clean"

# mock-sink 파드 로그(sink.log) 수집
: > "$RAW_RUN_DIR/k8s/sink.log"
if kubectl --kubeconfig "$KUBECONFIG" get namespace mock-sink >/dev/null 2>&1; then
  if kubectl --kubeconfig "$KUBECONFIG" -n mock-sink get pods \
    -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' \
    >"$TMP_DIR/sink-pods.list" 2>"$TMP_DIR/sink.err"; then
    tr -d '\r' < "$TMP_DIR/sink-pods.list" > "$TMP_DIR/sink-pods.clean"
    while IFS= read -r sink_pod || [[ -n "$sink_pod" ]]; do
      [[ -z "$sink_pod" ]] && continue
      if ! kubectl --kubeconfig "$KUBECONFIG" -n mock-sink logs "$sink_pod" --all-containers \
        >>"$RAW_RUN_DIR/k8s/sink.log" 2>"$TMP_DIR/sink-log.err"; then
        warn "mock-sink/${sink_pod} 로그 수집에 실패했습니다."
        mask_stream < "$TMP_DIR/sink-log.err" >&2
      fi
    done < "$TMP_DIR/sink-pods.clean"
  else
    warn "mock-sink 파드 목록 조회에 실패했습니다."
    mask_stream < "$TMP_DIR/sink.err" >&2
  fi
else
  warn "mock-sink 네임스페이스가 없어 빈 sink.log를 기록합니다."
fi

# ---------------------------------------------------------------------------
# 3) 원본 전체 SHA256SUMS.txt 생성 (Windows sort.exe 충돌 방지를 위해 perl 정렬)
# ---------------------------------------------------------------------------
log "3/4: 원본 전체 SHA256SUMS.txt 생성 중..."
RAW_FILE_COUNT=0
(
  cd -- "$RAW_RUN_DIR"
  find . -type f ! -name 'SHA256SUMS.txt' -print \
    | sed 's#^\./##' \
    | perl -e 'print sort <>' > "$TMP_DIR/raw-files.list"
  : > SHA256SUMS.txt
  while IFS= read -r rel_file || [[ -n "$rel_file" ]]; do
    [[ -z "$rel_file" ]] && continue
    sha256sum -- "$rel_file" >> SHA256SUMS.txt
  done < "$TMP_DIR/raw-files.list"
)
RAW_FILE_COUNT="$(wc -l < "$TMP_DIR/raw-files.list" | tr -d '[:space:]')"

# ---------------------------------------------------------------------------
# 4) 텍스트 파일만 마스킹 사본 생성(임시 스테이징 -> 유출 검사 -> evidence/s4-preserved/ 반영)
# ---------------------------------------------------------------------------
log "4/4: 마스킹 사본 생성 및 잔존 유출 검사 중..."
STAGED_MASKED="${TMP_DIR}/masked"
mkdir -p -- "$STAGED_MASKED"

MASKED_TEXT_COUNT=0
SKIPPED_BIN_COUNT=0
TRUNCATED_COUNT=0
readonly MASK_FULL_MAX_BYTES=1048576   # 1 MiB 초과 텍스트는 끝부분만 마스킹 사본으로
readonly MASK_TAIL_LINES=5000

while IFS= read -r rel_file || [[ -n "$rel_file" ]]; do
  [[ -z "$rel_file" ]] && continue
  src_file="${RAW_RUN_DIR}/${rel_file}"
  # *.env 이름은 작업 규칙상 열지 않는 패턴이라 마스킹 사본에서 뺀다(원본·해시는 raw에 남음, Claude 수정 — S4 실행 중 발견)
  case "$rel_file" in
    *.env|*.env.*) SKIPPED_BIN_COUNT=$((SKIPPED_BIN_COUNT + 1)); continue ;;
  esac
  if is_text_file "$src_file"; then
    dst_file="${STAGED_MASKED}/${rel_file}"
    mkdir -p -- "$(dirname -- "$dst_file")"
    # 큰 로그(엣지 patchstep.log는 S2 부하 뒤 약 39MB)는 마스킹 사본에 마지막 MASK_TAIL_LINES줄만 남긴다(Claude 수정, 교차 검토 S-03③).
    #   원본 전체와 해시는 raw·SHA256SUMS.txt에 그대로 있으므로 무결성 기록은 유지된다.
    src_bytes="$(wc -c < "$src_file" | tr -d '[:space:]')"
    if (( src_bytes > MASK_FULL_MAX_BYTES )); then
      {
        printf '# [s4-preserve] 원본 %sB 중 마지막 %s줄만 마스킹 사본에 남김 — 전체는 원본 폴더(SHA256SUMS.txt 대조)\n' "$src_bytes" "$MASK_TAIL_LINES"
        tail -n "$MASK_TAIL_LINES" -- "$src_file" | bash "$MASKED_LOGS_SCRIPT" --stdin
      } > "$dst_file" || { err "마스킹 처리에 실패했습니다: ${rel_file}"; exit 1; }
      TRUNCATED_COUNT=$((TRUNCATED_COUNT + 1))
    elif ! bash "$MASKED_LOGS_SCRIPT" --stdin < "$src_file" > "$dst_file"; then
      err "마스킹 처리에 실패했습니다: ${rel_file}"
      exit 1
    fi
    MASKED_TEXT_COUNT=$((MASKED_TEXT_COUNT + 1))
  else
    SKIPPED_BIN_COUNT=$((SKIPPED_BIN_COUNT + 1))
  fi
done < "$TMP_DIR/raw-files.list"

# 원본 무결성 기록으로 raw의 SHA256SUMS.txt를 그대로 복사한다.
cp -- "${RAW_RUN_DIR}/SHA256SUMS.txt" "${STAGED_MASKED}/SHA256SUMS.txt"

# 유출 검사 통과 전에는 evidence/s4-preserved/에 반영하지 않는다.
if ! verify_no_leaks "$STAGED_MASKED"; then
  err "마스킹 사본에서 IPv4 또는 더미 시크릿 접두어가 검출되어 evidence/s4-preserved/ 반영을 중단합니다."
  exit 1
fi

rm -rf -- "$MASKED_OUT_DIR"
mkdir -p -- "$MASKED_OUT_DIR"
cp -R -- "${STAGED_MASKED}/." "$MASKED_OUT_DIR/"

MASKED_TOTAL_BYTES="$(perl -MFile::Find -e '
  my $s = 0;
  find(sub { $s += -s $_ if -f $_ && !-l $_ }, $ARGV[0]);
  print $s;
' "$MASKED_OUT_DIR")"

ELAPSED="$SECONDS"
END_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

log "================ S4 증거 보존 요약 ================"
log "시작 UTC        : ${START_UTC}"
log "종료 UTC        : ${END_UTC}"
log "소요 시간       : ${ELAPSED}초 (목표 <= ${TARGET_SECONDS}초)"
log "원본 스탬프     : ${STAMP} (저장소 밖 원본 파일 ${RAW_FILE_COUNT}개 + SHA256SUMS.txt)"
log "마스킹 사본     : evidence/s4-preserved/ (텍스트 ${MASKED_TEXT_COUNT}개 + SHA256SUMS.txt, 바이너리 제외 ${SKIPPED_BIN_COUNT}개, 끝부분만 ${TRUNCATED_COUNT}개, 총 ${MASKED_TOTAL_BYTES}B)"
log "잔존 유출 검사  : PASS (IPv4 0건, DUMMY_ 0건)"
if (( ELAPSED > TARGET_SECONDS )); then
  warn "보존 소요 시간(${ELAPSED}초)이 목표(${TARGET_SECONDS}초)를 넘었습니다."
fi
if (( MASKED_TOTAL_BYTES > 10485760 )); then
  warn "마스킹 사본 합계가 10 MiB를 초과했습니다(${MASKED_TOTAL_BYTES}B) — 커밋 전 대용량 로그(access.log 등)를 확인하세요."
fi
log "==================================================="
