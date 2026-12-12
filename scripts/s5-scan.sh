#!/usr/bin/env bash
# S5 긴급 취약점 — SBOM 역추적·Trivy 0.76.1 컨테이너/VM 스캔 (Claude 작성, Gemini 018 교차 검토 S5-01·03·07·08·09 반영)
#
# 사용:
#   bash scripts/s5-scan.sh db                    # T0 직전 Trivy DB 갱신·UpdatedAt 출력(S5-01·04)
#   bash scripts/s5-scan.sh image <태그> <라벨>   # 예: image 4f45b04 before / image <새SHA> after
#   bash scripts/s5-scan.sh edge <라벨>           # edge-nginx dpkg/status rootfs 스캔 + Server 헤더
#
# - 이미지: 로컬에 없으면 docker pull → docker save tar(저장소 밖) → CycloneDX SBOM → SBOM만으로 trivy sbom 재스캔
#           → Critical 패키지·버전 역추적. 역추적 시간은 두 기준으로 출력한다(S5-08):
#           운영 기준 = SBOM 재스캔+패키지 식별(SBOM이 이미 있을 때), 보수 기준 = SBOM 생성+재스캔+식별.
#           SBOM은 저장소 밖에서 만들고 CycloneDX 검증 뒤에만 scenarios/S5-cve/sbom-<라벨>.cdx.json으로 옮긴다(S5-09).
# - edge: SSH로 /etc/os-release·/etc/lsb-release·/var/lib/dpkg/status만 PC 임시 폴더에 복사해 trivy rootfs(VM에 Trivy 설치·ufw 추가 개방 없음),
#         nginx -v·패키지 버전·curl /healthz Server 헤더를 기록한다.
# - 엣지 IP는 terraform output으로만 읽고 출력하지 않는다(출력·오류의 IPv4는 ****). 원본 JSON은 저장소 밖 ~/.cache/patchstep-s5/.
# 종료 코드: 0 성공 · 1 실행 실패 · 2 사용법 오류
set -euo pipefail

readonly TRIVY_IMAGE="aquasec/trivy:0.76.1@sha256:790fd66d1697395d8693d1acaa1ea702406a20f109b6fc7bac8db623eca6c06c"
readonly IMAGE_REPO="hyjunoh/patchstep-api"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly REPO_ROOT
TF_DIR="${TF_DIR:-${REPO_ROOT}/terraform}"
SSH_KEY="${SSH_KEY:-}"   # 비우면 ssh 기본 키·ssh-agent(backup.sh와 같음)
SSH_USER="${SSH_USER:-ubuntu}"
TRIVY_CACHE_VOL="${TRIVY_CACHE_VOL:-patchstep-trivy-cache}"   # 로컬 PC 공식 캐시 볼륨(PROGRESS 환경 메모, S5-01)
WORK_DIR="${HOME}/.cache/patchstep-s5"
OUT_DIR="${REPO_ROOT}/scenarios/S5-cve"
TMP_DIR=""

log() { printf '[s5-scan] %s\n' "$*"; }
err() { printf '[s5-scan][오류] %s\n' "$*" >&2; }
mask() { sed -E 's/([0-9]{1,3}\.){3}[0-9]{1,3}/****/g'; }
now_ms() { date +%s%3N; }
secs() { awk -v a="$1" -v b="$2" 'BEGIN{printf "%.1f", (b-a)/1000}'; }

# trap EXIT에서 호출된다(SC2329 오탐 방지).
# shellcheck disable=SC2329
cleanup() {
  if [[ -n "${TMP_DIR:-}" && -d "$TMP_DIR" ]]; then rm -rf -- "$TMP_DIR"; fi
}
trap 'cleanup' EXIT

# Docker Desktop 볼륨 경로(Git Bash /c/... → C:/...)
host_path() {
  if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s' "$1"; fi
}

trivy_run() {
  MSYS_NO_PATHCONV=1 docker run --rm -v "${TRIVY_CACHE_VOL}:/root/.cache" "$@"
}

db_info() {
  trivy_run "$TRIVY_IMAGE" version 2>/dev/null | grep -A4 'Vulnerability DB' | grep -E 'UpdatedAt' | sed 's/^ */  DB /' || true
}

# trivy JSON(파일) → 심각도별 건수(전체·사용자 영역·커널, 수정판 유무)·Critical 패키지 목록
#   커널(linux-*)은 재부팅해야 적용되므로 따로 센다(2026-12-12 사용자 결정: 엣지 커널은 P5 재생성 뒤 재확인)
summarize() {
  python -c '
import json, sys, collections
d = json.load(open(sys.argv[1], encoding="utf-8"))
c = collections.Counter(); crit = set(); kcrit = collections.Counter()
for r in d.get("Results", []) or []:
    for v in r.get("Vulnerabilities") or []:
        sev = v["Severity"]; kern = v["PkgName"].startswith("linux-")
        fixable = bool(v.get("FixedVersion"))
        c[sev] += 1
        c[(sev, "kernel" if kern else "user")] += 1
        c[(sev, "fixable")] += fixable
        if sev == "CRITICAL":
            if kern:
                kcrit[v.get("Status", "")] += 1
            else:
                crit.add((v["PkgName"], v.get("InstalledVersion", ""), v.get("FixedVersion", "") or "-", v.get("Status", "")))
print("  건수: CRITICAL=%d HIGH=%d (수정판 있음 CRITICAL=%d HIGH=%d)" % (c["CRITICAL"], c["HIGH"], c[("CRITICAL","fixable")], c[("HIGH","fixable")]))
print("  사용자 영역: CRITICAL=%d HIGH=%d · 커널(linux-*): CRITICAL=%d HIGH=%d" % (c[("CRITICAL","user")], c[("HIGH","user")], c[("CRITICAL","kernel")], c[("HIGH","kernel")]))
if kcrit:
    print("  커널 CRITICAL 상태별: " + ", ".join("%s %d" % kv for kv in sorted(kcrit.items())))
for p in sorted(crit):
    print("  CRITICAL 패키지: %s %s (수정 %s, %s)" % p)
' "$1"
}

is_ipv4() {
  [[ "$1" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || return 1
  local o; for o in "${BASH_REMATCH[@]:1}"; do (( 10#$o <= 255 )) || return 1; done
}

update_db() {
  log "Trivy DB 갱신(볼륨 ${TRIVY_CACHE_VOL})"
  trivy_run "$TRIVY_IMAGE" image --skip-version-check -q --download-db-only
  db_info
}

scan_image() {
  local tag="$1" label="$2"
  [[ "$tag" =~ ^[0-9a-f]{7,40}$ ]] || { err "태그는 커밋 SHA여야 합니다: $tag"; exit 2; }
  [[ "$label" =~ ^[a-z0-9-]+$ ]] || { err "라벨 형식 오류: $label"; exit 2; }
  local ref="${IMAGE_REPO}:${tag}" sbom="sbom-${label}.cdx.json"
  local t0 t1 t2 t3 t4
  # tar·임시 SBOM은 TMP_DIR(WORK_DIR 아래)에 두어 중간 실패 때도 trap으로 지운다(S5-07)
  TMP_DIR="$(mktemp -d "${WORK_DIR}/run-${label}-XXXX")"
  t0="$(now_ms)"
  if ! docker image inspect "$ref" >/dev/null 2>&1; then
    log "로컬 이미지 없음 → docker pull ${ref}"
    docker pull -q "$ref" >/dev/null
  fi
  docker save -o "$TMP_DIR/image.tar" "$ref"
  log "이미지 ${ref} $(docker inspect --format '{{if .RepoDigests}}{{index .RepoDigests 0}}{{else}}(로컬 빌드, 미푸시){{end}} id={{.Id}}' "$ref" | sed -E 's#^[^ ]*@#digest #')"
  db_info
  t1="$(now_ms)"
  # ① SBOM 생성(CycloneDX) — 저장소 밖 임시 폴더
  trivy_run -v "$(host_path "$TMP_DIR"):/scan" "$TRIVY_IMAGE" \
    image --skip-version-check -q --input /scan/image.tar --format cyclonedx --output "/scan/${sbom}"
  t2="$(now_ms)"
  # ② SBOM만으로 취약점 재스캔 → ③ Critical 패키지·버전 식별(역추적 완료 시점 t3, S5-08)
  trivy_run -v "$(host_path "$TMP_DIR"):/scan:ro" "$TRIVY_IMAGE" \
    sbom --skip-version-check -q --severity CRITICAL,HIGH --format json "/scan/${sbom}" > "${WORK_DIR}/sbom-scan-${label}.json"
  log "SBOM 역추적(${sbom}, components $(python -c 'import json,sys;print(len(json.load(open(sys.argv[1],encoding="utf-8")).get("components",[])))' "$TMP_DIR/${sbom}")개):"
  summarize "${WORK_DIR}/sbom-scan-${label}.json"
  t3="$(now_ms)"
  # CycloneDX 검증 통과 뒤에만 저장소로 옮긴다(S5-09)
  python -c 'import json,sys;d=json.load(open(sys.argv[1],encoding="utf-8"));sys.exit(0 if d.get("bomFormat")=="CycloneDX" and d.get("components") else 1)' "$TMP_DIR/${sbom}" \
    || { err "SBOM 형식 검증 실패"; exit 1; }
  mv -f -- "$TMP_DIR/${sbom}" "${OUT_DIR}/${sbom}"
  # ④ 이미지 직접 스캔(교차 확인)
  trivy_run -v "$(host_path "$TMP_DIR"):/scan:ro" "$TRIVY_IMAGE" \
    image --skip-version-check -q --input /scan/image.tar --scanners vuln --severity CRITICAL,HIGH --format json \
    > "${WORK_DIR}/image-scan-${label}.json"
  t4="$(now_ms)"
  log "trivy image 직접 스캔:"
  summarize "${WORK_DIR}/image-scan-${label}.json"
  log "소요: save $(secs "$t0" "$t1")초 · SBOM 생성 $(secs "$t1" "$t2")초 · SBOM 재스캔+식별 $(secs "$t2" "$t3")초 · 이미지 스캔 $(secs "$t3" "$t4")초"
  log "역추적: 운영 기준(SBOM 보유) $(secs "$t2" "$t3")초 · 보수 기준(생성 포함) $(secs "$t1" "$t3")초 (목표 ≤ 30초)"
}

scan_edge() {
  local label="$1"
  [[ "$label" =~ ^[a-z0-9-]+$ ]] || { err "라벨 형식 오류: $label"; exit 2; }
  TMP_DIR="$(mktemp -d)"
  local ip
  ip="$(terraform -chdir="$TF_DIR" output -raw edge_nginx_ip 2>"$TMP_DIR/tf.err" | tr -d '\r\n')" || true
  is_ipv4 "$ip" || { err "terraform output edge_nginx_ip 조회 실패"; mask < "$TMP_DIR/tf.err" >&2; exit 1; }
  local ssh_opts=(-o BatchMode=yes -o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new -o LogLevel=ERROR)
  if [[ -n "$SSH_KEY" ]]; then ssh_opts=(-i "$SSH_KEY" "${ssh_opts[@]}"); fi
  local root="${WORK_DIR}/edge-rootfs-${label}" t0 t1 t2 f
  rm -rf -- "$root"; mkdir -p "$root/etc" "$root/var/lib/dpkg"
  t0="$(now_ms)"
  # ssh stderr는 임시 파일로 받아 동기 마스킹한다(S5-03, backup.sh·s4-preserve.sh 관례)
  # Trivy의 Ubuntu 판별은 /etc/lsb-release를 읽는다 — 빠지면 OS 미인식(Family none)으로 거짓 0건이 나온다(사전 시험에서 발견)
  for f in /etc/os-release /etc/lsb-release /var/lib/dpkg/status; do
    # 고정 경로 3개만 원격 인자로 전개한다(의도된 클라이언트 쪽 전개)
    # shellcheck disable=SC2029
    if ! ssh "${ssh_opts[@]}" "${SSH_USER}@${ip}" "cat $f" > "${root}${f}" 2>"$TMP_DIR/ssh.err"; then
      err "edge ${f} 복사 실패"; mask < "$TMP_DIR/ssh.err" >&2; exit 1
    fi
  done
  log "edge $(grep -E '^PRETTY_NAME=' "$root/etc/os-release" | cut -d= -f2- || true) · dpkg 패키지 $(grep -c '^Package: ' "$root/var/lib/dpkg/status" || true)개"
  log "edge $(ssh "${ssh_opts[@]}" "${SSH_USER}@${ip}" 'nginx -v 2>&1; dpkg-query -W -f="\${Package} \${Version}\n" nginx openssl libssl3t64 2>/dev/null || true' 2>&1 | mask | tr '\n' ' ')"
  t1="$(now_ms)"
  trivy_run -v "$(host_path "$root"):/rootfs:ro" "$TRIVY_IMAGE" \
    rootfs --skip-version-check -q --scanners vuln --severity CRITICAL,HIGH --format json /rootfs \
    > "${WORK_DIR}/edge-scan-${label}.json"
  t2="$(now_ms)"
  db_info
  # OS 미인식이면 패키지를 하나도 검사하지 않은 거짓 0건이다 → 실패 처리
  python -c 'import json,sys;o=json.load(open(sys.argv[1],encoding="utf-8")).get("Metadata",{}).get("OS") or {};print("  OS 인식:",o.get("Family"),o.get("Name"));sys.exit(0 if o.get("Family") not in (None,"","none") else 1)' "${WORK_DIR}/edge-scan-${label}.json" \
    || { err "trivy가 OS를 인식하지 못했습니다(거짓 0건 방지)"; exit 1; }
  log "trivy rootfs(dpkg/status):"
  summarize "${WORK_DIR}/edge-scan-${label}.json"
  if curl -sS -m 5 -o /dev/null -D "$TMP_DIR/hdr.txt" "http://${ip}/healthz" 2>"$TMP_DIR/curl.err"; then
    log "Server 헤더: $(tr -d '\r' < "$TMP_DIR/hdr.txt" | grep -iE '^(server:|HTTP/)' | tr '\n' ' ' || true)"
  else
    err "curl /healthz 실패"; mask < "$TMP_DIR/curl.err" >&2
  fi
  log "소요: 복사 $(secs "$t0" "$t1")초 · rootfs 스캔 $(secs "$t1" "$t2")초"
}

mkdir -p "$WORK_DIR" "$OUT_DIR"
case "${1:-}" in
  db)    [[ $# -eq 1 ]] || { err "사용: $0 db"; exit 2; }; update_db ;;
  image) [[ $# -eq 3 ]] || { err "사용: $0 image <태그> <라벨>"; exit 2; }; scan_image "$2" "$3" ;;
  edge)  [[ $# -eq 2 ]] || { err "사용: $0 edge <라벨>"; exit 2; }; scan_edge "$2" ;;
  *) err "사용: $0 db | image <태그> <라벨> | edge <라벨>"; exit 2 ;;
esac
