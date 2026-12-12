# P4-하 S5 교차 검토 (Gemini)

- 검토 일시: 2026-12-12
- 검토 대상(작업 트리 미커밋 변경 4종 + 런북):
  - A. `scripts/s5-scan.sh` (신규, 1~129줄)
  - B. `app/Dockerfile` (`python:3.11-slim-trixie` 다이제스트 고정, 1~26줄)
  - C. `.github/workflows/iac-sec-ci.yml` (`image` job CRITICAL 차단·SBOM 검증·아티팩트 업로드, 170~270줄)
  - D. `terraform/variables.tf` (`security_patch_enabled` `default = true`, 173~177줄)
  - E. 사고 시간 안 15분 런북(T0~⑦, 승인·롤백·병렬 실행 순서)
- 맥락 대조: `docs/EXECUTION_PROMPT.md`(P4-하 8단계·D-13), `docs/PROGRESS.md`(열린 문제·환경 메모·S4 실적), `docs/reviews/P4-S4-gemini-review.md`(S-01), `terraform/main.tf`, `terraform/outputs.tf`, `terraform/modules/edge-nginx/{main.tf,variables.tf,templates/cloud-init.tftpl,templates/nginx-http.conf.tftpl,templates/nginx-site.conf.tftpl}`, `terraform/modules/db-mariadb/main.tf`, `terraform/modules/cks/main.tf`, `app/{requirements.txt,main.py,.dockerignore}`, `k8s/patchstep/{values.yaml,templates/deployment-api.yaml,templates/pdb-api.yaml,templates/hpa-api.yaml}`, `k8s/argocd/{patchstep-app.yaml,values.yaml}`, `.trivyignore.yaml`, `.gitignore`, `scripts/{backup.sh,s4-preserve.sh,masked-logs.sh,mark.sh}`
- 검토자는 명령을 실행하지 않았다 — 모든 지적은 파일 내용과 공식 문서 근거이며, 실측하지 않은 수치·소요는 `[추정]`으로 표시했다.

## 요약 표

| ID | 심각도 | 한 줄 요약 |
| --- | --- | --- |
| S5-01 | 상 | `s5-scan.sh`의 Trivy 캐시 볼륨 이름(`trivy-cache`)이 로컬 기존 볼륨(`patchstep-trivy-cache`)과 달라 첫 `trivy sbom` 실행 시 콜드 DB 다운로드가 ≤ 30초 역추적 창에 포함됨 |
| S5-02 | 상 | `cloud-init.tftpl` f절의 `apt-get`·`unattended-upgrade -v`에 락 타임아웃·conffile 옵션이 없고 1 vCPU VM에서 ≤ 1분 초과 및 중단 시 최소 sudoers로 `dpkg` 복구 불가 위험 |
| S5-03 | 상 | `s5-scan.sh` `scan_edge`의 process substitution(`2> >(mask >&2)`), 112줄 `ssh` stderr 미마스킹(IPv4 노출), `set -e`+`grep` 0건 종료로 실행 중단·유출 위험 |
| S5-04 | 상 | 로컬·CI 간 Trivy DB 시점 차이와 `trixie` 고정 다이제스트·미고정 전이 pip 의존성으로 로컬 0건·CI 실패(배포 교착) 및 로컬 푸시-CI 스캔 이미지 불일치 위험 |
| S5-05 | 상 | `trixie` 베이스에서 실제 `app/` 빌드(`pip` 휠·앱 의존성 CVE·`trivy config`·`amd64` 다이제스트)를 T0 전 미확인 시 15분 사고 창 안에서 빌드·게이트 실패 위험 |
| S5-06 | 중 | CI CRITICAL 게이트 실패 시 시크릿 스캔·SBOM 생성이 건너뛰어지고, `docker build` 실패 시 `upload-artifact`(`if-no-files-found: error`)가 2차 오류를 유발 |
| S5-07 | 중 | `s5-scan.sh` 74줄 미푸시 로컬 이미지의 `RepoDigests` 폴백이 템플릿 런타임 오류+`pipefail`에 의존하고 로컬 Image ID 미기록, 오류 시 임시 `.tar` 미정리 |
| S5-08 | 중 | 역추적 시간(≤ 30초) 정의가 SBOM 생성(`t1→t2`)+재스캔(`t2→t3`)을 합산하면서 `summarize` 추출 시간은 누락해 운영 기준·보수적 기준의 분리 표기가 필요 |
| S5-09 | 중 | `scenarios/S5-cve/sbom-*.cdx.json`을 저장소에 직접 생성해 커밋 A 혼입 위험이 있으며, 커밋 전 `gitleaks`·IP/사용자 경로 검사 절차 누락 |
| S5-10 | 중 | 결정 6 개별 승인(12~14회) 시 15분 초과 위험, 런북 `mark.sh 완화` 누락, 커밋 A CI `cancel-in-progress`·`docker push` 선행·`selfHeal` 롤백(`git revert`) 보강 필요 |
| S5-11 | 하 | Git Bash `cygpath -m` 한글 경로 마운트, `trixie` 신규 레이어 풀 시간·워커 디스크 여유, `server_tokens off`의 정확한 출력 범위(`Server: nginx`) 확인 필요 |

---

## 항목별 상세

### S5-01 · 심각도: 상 · Trivy 캐시 볼륨 이름 불일치 및 콜드 DB 다운로드
- **근거**: `scripts/s5-scan.sh:36-38,75-83,93-94`, `docs/PROGRESS.md:181`
- **실패 시나리오**:
  - `docs/PROGRESS.md:181`에 로컬 PC의 기존 Trivy DB 캐시 볼륨은 `patchstep-trivy-cache`로 기록되어 있으나, `scripts/s5-scan.sh:37`은 CI 러너용 이름인 `trivy-cache`를 하드코딩했다.
  - `scan_image` 77줄(`trivy image --format cyclonedx`)은 취약점 DB를 쓰지 않고, 81줄(`trivy sbom --severity CRITICAL,HIGH`)에서 처음으로 취약점 DB를 조회한다.
  - 따라서 `trivy-cache` 볼륨이 비어 있으면 정확히 **역추적 타이머(`t2→t3`) 구간 안에서 약 60~80MB Trivy DB 전체 다운로드(네트워크·VPN 상태에 따라 약 15~40초 `[추정]`)**가 발생해 D-13 목표(SBOM 역추적 ≤ 30초)를 초과할 수 있다.
- **제안**:
  1. `scripts/s5-scan.sh`에서 볼륨 이름을 `TRIVY_CACHE_VOL="${TRIVY_CACHE_VOL:-patchstep-trivy-cache}"`로 통일한다.
  2. T0 시작 직전에 `trivy image --download-db-only`로 로컬 캐시 볼륨 DB를 최신화해 ①단계 콜드 다운로드와 S5-04의 CI DB 시점 차이를 동시에 제거한다.

### S5-02 · 심각도: 상 · `edge-nginx` 보안 패치 블록 f의 락 경합·시간 초과·복구 불가 위험
- **근거**: `terraform/modules/edge-nginx/templates/cloud-init.tftpl:15-21,55,302-311`, `terraform/modules/edge-nginx/main.tf:63-65,100`, `docs/EXECUTION_PROMPT.md:679,687`
- **실패 시나리오**:
  1. **APT 락 경합 + `set -euo pipefail` 전체 실패**: Ubuntu 24.04는 `apt-daily.timer`·`apt-daily-upgrade.timer`가 백그라운드에서 `unattended-upgrade`를 실행한다. `cloud-init.tftpl:304-307`에 `-o DPkg::Lock::Timeout=60`과 `-o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold"`가 없어 락이 겹치면 `apt-get`이 즉시 rc=100으로 종료하고 `terraform_data.edge_config_apply` 전체가 실패한다. (d·e절이 이미 실행된 뒤라 Nginx `server_tokens off`와 `ufw`는 반영된 상태로 남지만, 스테이징 파일 정리 314~318줄과 검증 321~323줄이 건너뛰어지고 리소스가 taint/미완료 상태가 된다.)
  2. **≤ 1분 목표 초과 또는 SSH 5분 타임아웃 위험**: `cloud-init.tftpl:21`은 `package_update: true`만 두고 `package_upgrade`가 없다. 만약 P1(12/10) 이후 자동 보안 업그레이드가 아직 돌지 않아 `linux-image`/`initramfs`·`libc6`·`libssl3t64` 등 다수 보안 패키지가 밀려 있다면 Small VM(1 vCPU / 2 GiB)에서 `unattended-upgrade -v`가 **2~5분 `[추정]`** 이상 걸려 D-13 목표(≤ 1분)를 넘기거나 `main.tf:100`의 `timeout = "5m"`에 걸릴 수 있다. 반대로 P1 이후 `apt-daily-upgrade`가 이미 자동 실행됐다면 `edge before` 시점에 이미 CRITICAL 0건이고 업그레이드 대상 패키지가 0건일 수도 있다(이 경우 `server_tokens off`만 변경되므로 `before`/`after` 실측을 그대로 기록해야 한다).
  3. **최소 sudoers로 인한 `dpkg` 중단 복구 불가**: `cloud-init.tftpl:15-19`는 `ubuntu` 계정에 `patchstep-edge-apply`·`patchstep-edge-collect`·`nginx -T`·`ufw status verbose` 4개만 허용하고 `sudo`/`admin` 그룹과 `root` 로그인을 막았다. `apt`/`dpkg`가 SSH 타임아웃이나 사용자 Ctrl+C로 중간에 끊겨 `dpkg --configure -a`가 필요한 상태가 되면 VM 안에서 수동 복구할 방법이 없어 VM 교체가 필요해진다.
  4. **`libssl3t64` 누락 및 `reload`의 메모리 잔존**: 305줄은 `nginx nginx-common openssl`만 지정해 Ubuntu 24.04 공유 라이브러리 `libssl3t64`는 307줄 `unattended-upgrade -v`에 의존한다. 또한 310줄 `systemctl reload nginx`(SIGHUP)는 `nginx`·`libssl3t64` 업그레이드 시 프로세스 메모리의 구 바이너리/라이브러리를 교체하지 못할 수 있다(Ubuntu `nginx` postinst/`needrestart`가 재시작하지 않는 경우).
  5. **기존 VM 미반영(`ignore_changes = [user_data]`)**: 현재 `edge-nginx`는 P1 때 구워진 `/usr/local/sbin/patchstep-edge-apply`를 그대로 실행하므로 `cloud-init.tftpl`을 지금 수정해도 S5 기존 VM에는 적용되지 않는다(P5 전체 재생성부터 반영).
- **제안**:
  1. S5 실행 중 `terraform apply`가 block f에서 오래 걸려도 **절대 Ctrl+C 중단하지 않고 완료까지 대기**한다(최대 5분). 락 충돌로 rc=100 실패하면 `unattended-upgrade` 종료를 기다린 뒤 `terraform apply`를 재실행한다.
  2. `edge before`가 이미 CRITICAL 0건이거나 `unattended-upgrade -v`가 1분을 넘기더라도 실측 그대로 `evidence/S5-sbom-patch.txt`와 포스트모템에 기록한다(S5 ④단계가 `docker build`·CI와 병렬이므로 2~3분 소요되어도 전체 15분 목표 달성은 가능 `[추정]`).
  3. **P5 전체 재생성 보호용**으로 `cloud-init.tftpl:304-308`에 `-o DPkg::Lock::Timeout=60`, `--force-confdef --force-confold`, `libssl3t64`를 보강해 두는 것을 검토한다(P5 부팅 직후 `apt-daily-upgrade`와의 경합 방지).

### S5-03 · 심각도: 상 · `scripts/s5-scan.sh` `scan_edge`의 마스킹 누락·비동기 process substitution·`grep` 0건 실패
- **근거**: `scripts/s5-scan.sh:13,109-112,120`, `scripts/backup.sh:172-177`, `scripts/s4-preserve.sh:338-344`
- **실패 시나리오**:
  1. **109~110줄 `2> >(mask >&2)` 비동기 경합**: Bash는 process substitution 종료를 기다리지 않으므로 `ssh` 실패 시 `set -e`로 즉시 종료되면서 마스킹된 오류 메시지가 잘리거나 다른 줄과 섞인다. 특히 Windows Git Bash(MSYS2)에서 `>(...)`와 `ssh` 조합은 파이프 핸들 상속으로 행/경합 위험이 있어 기존 `backup.sh`·`s4-preserve.sh`는 모두 임시 파일(`2>"$TMP_DIR/..."`) 후 동기 마스킹을 사용한다.
  2. **112줄 `ssh` stderr 미마스킹(실제 `{{EDGE_IP}}` 유출)**: `ssh ... | mask`는 stdout만 `mask`로 보내므로 `ssh`의 stderr(`Warning: Permanently added '{{EDGE_IP}}' ...`, `Connection timed out` 등)가 마스킹 없이 그대로 출력된다. 또한 `dpkg-query` 대상 3개(`nginx`, `openssl`, `libssl3t64`) 중 1개라도 미설치 상태면 `dpkg-query`가 rc=1을 반환해 `set -euo pipefail`로 `scan_edge`가 중단된다.
  3. **120줄(및 111줄) `set -e`+`grep` 0건 실패**: `curl -sS -m 5 ... 2>&1 | tr -d '\r' | grep -iE '^(server:|HTTP/)'`에서 `curl`이 연결 거부/타임아웃 오류를 내면 출력에 `server:`·`HTTP/` 줄이 없어 `grep`이 rc=1로 종료한다. 그 결과 오류 원인은 `grep`에 삼켜져 출력되지 않고 `scan_edge`가 121줄 소요 출력 없이 즉시 중단된다.
- **제안**:
  1. `backup.sh`·`s4-preserve.sh` 관례에 맞춰 `TMP_DIR="$(mktemp -d)"` + `trap`을 두고, 109~110줄은 `2>"$TMP_DIR/ssh.err"`로 받은 뒤 실패 시 `mask < "$TMP_DIR/ssh.err" >&2`를 동기 출력한다.
  2. 112줄은 `2>&1 | mask`로 `ssh` stderr까지 마스킹하고, 원격 명령 끝에 `|| true`(또는 `dpkg-query` 실패 허용)를 붙여 패키지 1개 부재로 스크립트가 멈추지 않게 한다.
  3. 111줄 `grep`에 `|| true`를 붙이고, 120줄은 `curl` 응답 헤더를 임시 파일(`"$TMP_DIR/hdr.txt"`)에 받아 `curl` 실패 시 마스킹 오류를 출력하고, 성공 시에만 `grep -iE '^(server:|HTTP/)' ... || true`로 추출한다.

### S5-04 · 심각도: 상 · 로컬·CI 간 Trivy DB 시점 차이 및 이미지 빌드 이원화 위험
- **근거**: `.github/workflows/iac-sec-ci.yml:183-215`, `app/Dockerfile:3,9`, `app/requirements.txt:1-5`, `docs/PROGRESS.md:132`
- **실패 시나리오**:
  1. **로컬 통과·CI 실패 교착**: CI `image` job은 매번 신규 `ubuntu-24.04` 러너에서 최신 Trivy DB를 받는다. 로컬 PC 캐시 DB가 하루 전 상태라면, 그사이 Debian `trixie`에 신규 CRITICAL CVE(특히 수정판 없는 `affected`/`will_not_fix`)가 등록됐을 때 로컬 `s5-scan.sh image <A> after`는 0건인데 CI `iac-sec-ci.yml:214`(`--severity CRITICAL --exit-code 1`, `--ignore-unfixed` 미사용)는 실패해 ⑥단계(커밋 A CI green 확인)에서 배포가 멈춘다.
  2. **불변 다이제스트 고정의 경직성**: `app/Dockerfile:3`이 `python:3.11-slim-trixie@sha256:...`로 고정되어 있어, Debian 보안 저장소에 패치가 나와도 베이스 이미지 다이제스트를 바꾸거나 `Dockerfile`에 `apt-get upgrade`를 넣기 전에는 CI가 계속 실패한다.
  3. **로컬 푸시 이미지 ≠ CI 스캔 이미지**: 런북은 로컬에서 빌드·스캔·푸시하고 CI는 별도로 빌드·스캔만 한다. `app/requirements.txt`는 상위 5개 패키지만 고정하고 전이 의존성(`starlette`, `pydantic-core`, `anyio`, `h11` 등)은 미고정이라, 이론상 로컬 푸시 이미지와 CI 스캔 이미지의 다이제스트와 전이 패키지 버전이 달라질 수 있다.
- **제안**:
  1. T0 직전 로컬 Trivy DB를 강제 갱신(`--download-db-only`)하고 DB `UpdatedAt`을 확인해 로컬과 CI가 같은 DB 시점으로 평가하도록 맞춘다.
  2. 실행 중 `trixie`에 신규 CRITICAL이 뜨면 ① 최신 `python:3.11-slim-trixie` 다이제스트 재조회, ② Debian 보안 저장소에만 수정이 있으면 `Dockerfile` runtime에 `apt-get update && apt-get upgrade -y && rm -rf /var/lib/apt/lists/*` 추가 순으로 대응하는 비상 분기를 런북에 둔다.
  3. 15분 SLA를 위한 로컬 푸시·CI 교차 검증 구조는 유지하되, 리포트(보안·CI/CD 한계)에 "상용에서는 `requirements.lock` 전체 고정 및 CI 단일 빌드(`workflow_dispatch` 또는 서명 다이제스트 배포)로 스캔-배포 이미지를 1:1 일치시켜야 함"을 명시한다.

### S5-05 · 심각도: 상 · `trixie` 베이스에서 `app/` 실제 빌드·의존성·정적 검사 T0 전 미실측 위험
- **근거**: `app/Dockerfile:3-26`, `app/requirements.txt:1-5`, `.github/workflows/iac-sec-ci.yml:155-158`, 런북 ④단계
- **실패 시나리오**:
  - 사전 실측은 베이스 이미지(`python:3.11-slim-trixie`) 스캔뿐이며, `requirements.txt` 설치와 `app/Dockerfile` 빌드는 ④단계(사고 시간 안)에 처음 수행된다.
  - `python:3.11.4-slim-bullseye`(glibc 2.31) → `python:3.11-slim-trixie`(Python 3.11.x 최신 패치·glibc 2.41 `[추정]`) 전환 시, 만약 ① `pydantic-core` 등 바이너리 휠 미매칭으로 소스 빌드(`gcc`/`rustc` 없음)가 시도되거나, ② 설치된 Python 앱 의존성(또는 전이 의존성)에 CRITICAL CVE가 있거나, ③ `app/Dockerfile:3` 다이제스트가 `linux/amd64`와 불일치하거나, ④ CI `iac` job의 `trivy config app`(155~158줄)에서 경고가 나면 사고 시간 안에 원인 분석·수정 커밋·CI 재대기(+3~5분 `[추정]`)가 추가돼 15분 목표를 넘긴다.
- **제안**:
  - T0 시작 **전**에(라이브 클러스터·VM '전' 상태를 전혀 건드리지 않는 범위에서) 아래 4가지를 1회 사전 확인한다:
    1. `trivy config app`·`shellcheck scripts/s5-scan.sh`·`terraform fmt -check`·`terraform validate` 정적 검사 통과
    2. `docker manifest inspect python:3.11-slim-trixie@sha256:703284...`로 `linux/amd64` 지원 확인
    3. 임시 태그(`patchstep-api:precheck`, 미푸시·검사 후 삭제)로 `docker build app` 성공, `python --version` 및 `USER 10001`로 `import main` 기동 확인, 앱 의존성 CRITICAL 0건 확인
    - *(사전 빌드를 실행하지 않기로 하더라도 최소 1·2번과 `trixie` 베이스 이미지 사전 `docker pull`은 T0 전에 끝내 ④단계 대기 시간을 줄이는 것이 안전하다.)*

### S5-06 · 심각도: 중 · CI CRITICAL 차단 시 SBOM·시크릿 스캔 생략 및 빌드 실패 시 아티팩트 단계 2차 오류
- **근거**: `.github/workflows/iac-sec-ci.yml:183-260`
- **실패 시나리오**:
  1. **차단 이미지의 SBOM·시크릿 스캔 누락**: 191~215줄 CRITICAL `--exit-code 1`이 실패하면 217줄 시크릿 스캔과 228줄 CycloneDX SBOM 생성이 실행되지 않는다. 따라서 CI 게이트에 걸린 취약 이미지의 SBOM 아티팩트(`out/sbom.cdx.json`)를 내려받아 역추적할 수 없고, 취약 이미지에 시크릿이 함께 들어 있어도 조기 탐지되지 않는다.
  2. **빌드 실패 시 2차 오류**: 253줄 `if: ${{ !cancelled() }}`와 259줄 `if-no-files-found: error` 때문에 183줄 `docker build`가 실패해 `out/`이 생성되지 않았을 때 아티팩트 업로드 단계까지 연쇄 실패한다.
  3. **마운트 최소 권한**: 242줄 `trivy sbom` 실행 시 `-v "$PWD/out:/out"`이 읽기-쓰기 마운트다(`s5-scan.sh:81`은 `:ro`).
- **제안**:
  1. `image` job 순서를 **① JSON 보고서 + CycloneDX SBOM 생성(`--exit-code 0`) + `jq` 검증 → ② `trivy` 시크릿 스캔(`--exit-code 1`) → ③ `trivy image` CRITICAL(`--exit-code 1`) & `trivy sbom` CRITICAL(`--exit-code 1`) → ④ 아티팩트 업로드 → ⑤ 수동 푸시**로 재배치하면, 차단된 빌드도 `trivy-image.json`과 `sbom.cdx.json`을 모두 아티팩트로 남기면서 푸시 차단은 동일하게 유지된다.
  2. `183`줄 단계에 `id: build`를 부여하고 253줄을 `if: ${{ !cancelled() && steps.build.outcome == 'success' }}`로 좁히며, `trivy sbom` 마운트를 `-v "$PWD/out:/out:ro"`로 바꾼다.

### S5-07 · 심각도: 중 · `s5-scan.sh` 미푸시 이미지 `RepoDigests` 처리 및 실패 시 임시 `.tar` 잔존
- **근거**: `scripts/s5-scan.sh:73-74,95`
- **실패 시나리오**:
  1. 74줄 `docker inspect --format '{{index .RepoDigests 0}}' "$ref" 2>/dev/null | sed -E 's/.*@//' || echo '(로컬 빌드, 미푸시)'`는 미푸시 로컬 빌드 이미지(`.RepoDigests`가 빈 배열 `[]`)에서 Go 템플릿 인덱스 범위 오류(rc=1)가 나고 `set -o pipefail` 덕에 폴백 문자열이 출력되는 간접 구조다. 또한 푸시 전 스캔 로그에 로컬 Image ID(`.Id`)가 남지 않아, 푸시 직전 스캔한 이미지가 실제로 푸시된 이미지와 동일함을 해시로 대조하기 어렵다.
  2. 95줄 `rm -f -- "$tar"`가 함수 말미에만 있어 77~92줄 중 하나라도 실패하면 ~150~250MB `[추정]` 크기의 `image-<label>.tar`가 `~/.cache/patchstep-s5/`에 삭제되지 않고 쌓인다.
  3. `--input /scan/image-${label}.tar`로 생성된 CycloneDX SBOM은 `metadata.component.name`이 이미지 태그가 아닌 `/scan/image-<label>.tar`로 기록된다(`RepoTags` 속성은 별도 `properties`에 포함).
- **제안**:
  1. 74줄을 조건식 템플릿으로 교체해 오류 의존을 없애고 로컬 Image ID를 함께 출력한다:
     `docker inspect --format '{{if .RepoDigests}}{{index .RepoDigests 0}}{{else}}{{.Id}} (로컬 빌드, 미푸시){{end}}' "$ref"`
  2. `scan_image`에 정리용 `trap`을 추가해 중간 실패 시에도 `$tar`를 삭제한다.

### S5-08 · 심각도: 중 · SBOM 역추적 시간(≤ 30초) 측정 정의의 경계 불명확
- **근거**: `scripts/s5-scan.sh:75-94`, `docs/EXECUTION_PROMPT.md:676,687`
- **실패 시나리오**:
  - 94줄은 `SBOM 생성(t1→t2) + SBOM 재스캔(t2→t3)`을 합쳐 `역추적`으로 표기한다.
  - 기존 `4f45b04` 이미지에는 사전 생성된 SBOM이 없어 `EXECUTION_PROMPT.md:676` 기준상 생성+재스캔을 함께 재는 것은 보수적이고 타당하다. 그러나 ① 실제 운영(CI가 빌드 시 SBOM을 보관)의 CVE 역추적은 `trivy sbom` 재스캔 단독(`t2→t3`, 약 2~5초 `[추정]`)인데, 이를 `t1→t3` 한 숫자로만 뭉뚱그리면 Docker Desktop I/O나 DB 갱신으로 30초를 넘길 때 오해가 생기고, ② 반대로 83줄 `t3`가 `summarize`(84~85줄, JSON에서 CRITICAL 패키지·버전 추출) **이전**에 찍혀 엄밀한 "영향 패키지 식별 완료" 시점보다 앞선다.
- **제안**:
  1. `t3` 시각 측정을 `summarize` 실행 직후(85줄 뒤)로 옮겨 패키지·버전 식별까지 역추적 시간에 포함한다.
  2. 94줄 출력과 `evidence/S5-sbom-patch.txt`에 **SBOM 재스캔 단독(운영 기준, `t2→t3`)**과 **SBOM 생성+재스캔 합산(보수적 기준, `t1→t3`)** 두 수치를 나란히 기록한다.

### S5-09 · 심각도: 중 · `scenarios/S5-cve/sbom-*.cdx.json` 저장소 커밋 안전성 및 커밋 A 혼입 위험
- **근거**: `scripts/s5-scan.sh:8,23,77-78`, `docs/EXECUTION_PROMPT.md:676,746`, 런북 ①·③단계
- **실패 시나리오**:
  1. **커밋 A 혼입**: ①단계에서 `scenarios/S5-cve/sbom-before.cdx.json`과 `timeline.csv`가 작업 트리에 먼저 생성된 뒤 ③단계 커밋 A를 수행한다. `git add -A` 등을 쓰면 증거 파일이 패치 코드 커밋 A에 섞여 들어가고, SBOM에 대한 사전 시크릿/개인정보 점검 없이 공개 push된다.
  2. **비밀·IP·경로 포함 여부**: `patchstep-api` 이미지는 런타임 시크릿(`DB_PASSWORD`·`SIGNING_KEY`·`DEPLOY_TOKEN`)을 K8s Secret으로 주입받고 컨테이너 경로(`/scan/...`)로 스캔하므로, 정상적인 CycloneDX SBOM에 실제 시크릿·사설 IP·OS 사용자 경로가 들어갈 가능성은 매우 낮다. 다만 업스트림 Debian/PyPI 패키지 메타데이터에 **메인테이너 이메일**과 **4자리 버전 문자열**이 포함될 수 있고, 2개 파일 합계 약 0.5~2MB `[추정]`가 저장소와 LMS zip에 추가된다.
  3. **부분 생성 잔존**: 77줄이 `scenarios/S5-cve/sbom-<label>.cdx.json`에 직접 쓰므로 실행 실패 시 깨진 JSON 파일이 저장소에 남을 수 있다.
- **제안**:
  1. `sbom-*.cdx.json` 커밋 자체는 M-17·D-13(`sbom-before.cdx.json`) 증빙으로 타당하다. 다만 `WORK_DIR`에 먼저 생성해 `jq` 검증 통과 후 `OUT_DIR`로 이동(`mv`)하고, 커밋 전 `gitleaks detect --no-git` + 사용자명/사설 IP 0건 확인을 거친다.
  2. ③단계 커밋 A는 반드시 4개 파일(`app/Dockerfile`, `.github/workflows/iac-sec-ci.yml`, `terraform/variables.tf`, `scripts/s5-scan.sh`)만 명시적으로 `git add`하고, `scenarios/S5-cve/sbom-*.cdx.json`과 `timeline.csv`는 S5 완료 후 기록 커밋에 분리한다.

### S5-10 · 심각도: 중 · 15분 시간 예산·승인 묶음·Argo CD 비대기·롤백 절차 보강
- **근거**: 런북 T0~⑦, `docs/EXECUTION_PROMPT.md:676-680`, `docs/PROGRESS.md:24,41,132`, `.github/workflows/iac-sec-ci.yml:23-25`, `k8s/argocd/patchstep-app.yaml:72-76`, `k8s/patchstep/templates/deployment-api.yaml:17-21`
- **실패 시나리오**:
  1. **승인 왕복으로 인한 15분 초과 위험**: 결정 6(글 승인)을 명령마다 개별 수행하면 T0~⑦에 `ask` 대상이 **12~14회** 발생한다(`mark.sh`×3~4, `s5-scan.sh`×3, `commit/push`×2, `docker build`, `terraform plan`, `terraform apply`, `docker push`, `kubectl annotate`).
     - 구간별 소요 `[추정]`: T0~② `before` 스캔 1~1.5분 + ③ 커밋 A 0.5~1분 + ④ 병렬(`docker build` 0.5~1분 ∥ `plan`·`apply` 1~4분) + ⑤ `after` 스캔·`docker push` 1~1.5분 + ⑥ CI 대기(커밋 A push 후 총 2.5~4.5분, 병렬 중첩 시 추가 대기 0~1.5분)·커밋 B·refresh·새 이미지 풀 롤아웃 1.5~2.5분 + ⑦ `edge after`·검증 0.5분 = **승인 묶음 시 약 6~10분 `[추정]`(여유)** vs **개별 승인 12~14회(+4~7분) + 느린 `unattended-upgrade` 시 약 13~18분 `[추정]`(15분 초과 위험)**.
  2. **`mark.sh 완화` 누락**: 런북에 `주입`·`감지`·`복구`만 있고 `EXECUTION_PROMPT.md:679`의 `mark.sh 완화`가 빠졌다.
  3. **Argo CD 비대기·CI 취소·푸시 경합**:
     - `iac-sec-ci.yml:23-25`의 `cancel-in-progress: true` 때문에 커밋 A CI `image` job이 끝나기 전에 `main`에 다른 커밋을 푸시하면 커밋 A CI가 취소된다.
     - 커밋 B(`values.yaml` tag=`<A>`)를 `docker push` 완료 확인 전에 푸시하면 Argo CD가 즉시 동기화해 새 파드가 `ImagePullBackOff`에 빠진다(`maxUnavailable: 0` 덕분에 기존 `4f45b04` 파드 2개는 유지돼 서비스 무중단이지만 롤아웃이 정지).
  4. **롤백 경로 오용 위험**: Argo CD `selfHeal: true`(`patchstep-app.yaml:75`) 상태에서 장애 시 `kubectl rollout undo`를 실행하면 Argo CD가 즉시 문제 태그(`<A>`)로 되돌린다.
- **제안**:
  1. **M-16·M-18을 준수하는 5단계 승인 묶음**을 사전에 합의한다:
     - **승인 1(읽기·초기 측정 묶음)**: T0 `mark.sh 주입` + ① `s5-scan.sh image 4f45b04 before` + ② `s5-scan.sh edge before` + `mark.sh 감지`
     - **승인 2(커밋 A·빌드·plan 묶음)**: 사전 `git diff` 확인 완료된 ③ 커밋 A `commit`·`push` + ④ `docker build` + ④ `terraform plan`·Conftest(실인프라 무변경)
     - **승인 3a / 3b(실측 결과 확인 후 개별 승인 — 생략 불가)**:
       - 3a: `terraform plan`(`edge_config_apply` 1건 교체, VM 변경 0건) + Conftest 9/9 확인 뒤 → `terraform apply` + `nginx -T`/`dpkg -l` + `mark.sh 완화` (M-18)
       - 3b: ⑤ `s5-scan.sh image <A> after` 실행 후 **CRITICAL 0건 출력 확인 뒤** → `docker push` (M-16)
     - **승인 4(커밋 B·GitOps 롤아웃 묶음)**: 커밋 A CI `image` job **green** + `docker push` 완료 + `values.yaml` `git diff` 확인 뒤 → ⑥ 커밋 B `commit`·`push` + Argo CD `refresh=normal` 어노테이션 + `rollout status`·실행 이미지 태그(`<A>`) 확인
     - **승인 5(최종 검증 묶음)**: ⑦ `s5-scan.sh edge after` + `/healthz`·`/api/v1/manifest` 200 확인 + `mark.sh 복구`
  2. **실패 시 롤백 런북 명시**: 새 파드가 `CrashLoopBackOff`/`ImagePullBackOff` 또는 `/healthz` 실패 시 `kubectl rollout undo` 대신 `git revert <커밋 B>`(또는 `values.yaml` `tag: "4f45b04"` 복원) → `commit`·`push`(승인) → Argo CD `refresh=normal`로 원복한다. (`edge-nginx`는 `security_patch_enabled=false`로 되돌려도 APT 업그레이드는 원복되지 않고 `server_tokens`만 해제됨을 인지한다.)

### S5-11 · 심각도: 하 · Git Bash 한글 경로 마운트·`trixie` 신규 이미지 풀·`Server` 헤더 표현 범위
- **근거**: `scripts/s5-scan.sh:23,32-34,77-81,114`, `k8s/patchstep/templates/deployment-api.yaml:69`, `terraform/modules/edge-nginx/templates/nginx-http.conf.tftpl:5-8`
- **실패 시나리오**:
  1. `s5-scan.sh:33`의 `cygpath -m "$OUT_DIR"`는 상위 폴더명에 한글이 포함된 경로를 `C:/...`로 변환해 Docker Desktop 볼륨 마운트에 넘긴다. P0~P3의 `pwd -W`와 유사해 동작할 가능성이 높으나 `s5-scan.sh`에서 실제 마운트 확인 전에는 미검증 상태다.
  2. `python:3.11-slim-trixie`는 기존 `bullseye` 이미지와 베이스 레이어를 전혀 공유하지 않으므로(`pullPolicy: IfNotPresent`), ⑥단계 롤아웃 때 `worker-1`·`worker-2` 양쪽이 전체 레이어(압축 약 60~80MB `[추정]`)를 새로 받아야 한다. S4의 캐시된 롤아웃(22초)보다 약 20~60초 `[추정]` 더 걸리며, 20GB 워커 루트 디스크 여유가 부족하면 `ImagePullBackOff`가 날 수 있다.
  3. `server_tokens off;`는 `Server: nginx/1.24.0 (Ubuntu)`를 `Server: nginx`로 바꿔 **버전·OS 정보만 숨기며** `Server` 헤더 자체는 유지된다. (D-13 "Server 버전 헤더 비노출"에는 부합하나 리포트에 "Server 헤더 완전 제거"로 오기하지 않도록 주의.)
- **제안**:
  1. T0 전 `s5-scan.sh` 경로 마운트 1회 확인(또는 `shellcheck`·`cygpath -m` 결과 확인) 및 워커 노드 디스크 사용률 확인을 권장한다.
  2. 리포트·증거에 `Server: nginx/1.24.0 (Ubuntu)` → `Server: nginx` 전후 비교와 함께, `edge` `trivy rootfs`가 `/var/lib/dpkg/status` 기반 APT 패키지(`nginx`·`openssl`·`prometheus-node-exporter`)를 포괄하되 비패키지 스크립트는 범위 밖임을 명시한다. 또한 P6에서 `THIRD_PARTY.md`의 Python/Debian 베이스 이미지 버전을 `trixie`로 갱신한다.

---

## 확인했지만 문제 없음

- **S4 교훈(S-01) 대비 작업 트리 미커밋 변경의 '전' 상태 무영향**: S4의 S-01은 `values.yaml`에 `egress.enabled: true`를 미리 커밋·push하면 Argo CD가 사고 전에 정책을 적용해 '전' 상태가 깨지는 문제였다. 반면 이번 S5 작업 트리 미커밋 4개 파일(`app/Dockerfile`, `.github/workflows/iac-sec-ci.yml`, `terraform/variables.tf`, `scripts/s5-scan.sh`)은 커밋·빌드·apply 전에는 클러스터와 VM에 일절 반영되지 않으며, `k8s/patchstep/values.yaml`도 `tag: "4f45b04"` 그대로라 커밋 A push 뒤에도 Argo CD가 동기화·롤아웃을 일으키지 않는다(단, S5-09대로 커밋 A 스테이징 대상 4개 파일만 명시할 것).
- **Terraform `security_patch_enabled: false → true` plan 범위**: `terraform/main.tf`와 3개 모듈(`cks`, `edge-nginx`, `db-mariadb`)을 대조한 결과 `security_patch_enabled`는 `module.edge_nginx`에만 전달되고, `edge-nginx`·`db-mariadb` VM 모두 `lifecycle { ignore_changes = [user_data] }`가 고정되어 있다(`db_app_password` tfvars 동기화도 P5로 보류). 따라서 기대 plan은 **`module.edge_nginx.terraform_data.edge_config_apply` 1건 교체(`-/+`) 외 변경 0건**이며, Conftest 3규칙(`deny_open_cidr`·`deny_over_quota`·`deny_missing_hygiene`) 위반 요소도 없다.
- **`ufw` lockdown(`egress_lockdown = true`) 상태에서의 `apt` 경로**: `terraform/modules/edge-nginx/main.tf:17-23`의 `ufw-base.rules`가 아웃바운드 `53/udp·tcp`, `123/udp`, `80/tcp`, `443/tcp`를 허용하고 `cloud-init.tftpl:277-297`이 `cks-node-ips.list`의 `30080/tcp` 아웃바운드와 워커 `9100/tcp` 인바운드를 재적용하므로, S4 lockdown 유지 상태에서도 Ubuntu 미러 `apt-get`/`unattended-upgrade`와 서비스/모니터링 경로가 정상 유지된다(S4 실측 HTTP 200 확인).
- **`server_tokens off;` 적용 경로 및 업스트림 헤더**: `nginx-http.conf.tftpl:5-8`은 `/etc/nginx/conf.d/patchstep-http.conf`(`http` 블록)에 반영되고 `nginx-site.conf.tftpl`에 `server_tokens` 재정의나 `proxy_pass_header Server;`가 없으므로, Nginx가 업스트림(`uvicorn`/`envoy`)의 `Server` 헤더를 가리고 자체 `Server: nginx`만 반환한다.
- **CI 게이트 기본 구조**: `iac-sec-ci.yml:191-215`가 `--exit-code 0` JSON 보고서를 먼저 쓴 뒤 `--exit-code 1` CRITICAL 차단을 수행하는 순서, `249`줄 `jq -e '.bomFormat == "CycloneDX" and (.components | length) > 0'` 검사, `261-270`줄 수동 푸시 조건(`workflow_dispatch && inputs.push_image && main`, 암묵적 `success()`로 이전 단계 실패 시 미실행), `needs: [secrets, iac]` 선행 의존성은 올바르게 구성되어 있다.
- **비루트 `USER 10001`·`HEALTHCHECK`·롤링 업데이트 안전성**: `app/Dockerfile:20-26`의 `USER 10001`, `PYTHONDONTWRITEBYTECODE=1`, stdlib `urllib.request` 기반 `HEALTHCHECK`는 `trixie`와 `deployment-api.yaml:112-126`(`readOnlyRootFilesystem: true`, `/tmp` `emptyDir`)에 구조적으로 호환되며, `RollingUpdate`(`maxUnavailable: 0, maxSurge: 1`)·`PDB`(`minAvailable: 1`)·`topologySpreadConstraints`(`matchLabelKeys: [pod-template-hash]`)로 무중단 교체가 가능하다.
