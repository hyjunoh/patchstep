# 포스트모템: S5 긴급 취약점 패치 (SBOM 역추적 · 베이스 교체 · CI 게이트 · edge 패치)

작성자: {{NAME}} / 작성일: 2026-12-12 / 시나리오: S5
원칙: 사람이 아니라 시스템과 절차를 본다(비난 없는 포스트모템). 수치는 실측값만 쓴다.

## 1. 상황과 목표
- 상황: 운영 중인 컨테이너 이미지(`{{DH_USER}}/patchstep-api:4f45b04`, `python:3.11.4-slim-bullseye`)에 다수 CRITICAL CVE가 공지된 상황을 가정해, Trivy `0.76.1`(동일 로컬 DB `UpdatedAt 2026-12-11 19:05:46Z`) 기반 CycloneDX SBOM 역추적 → 베이스 교체(`python:3.11-slim-trixie` 다이제스트 고정)·CI CRITICAL 차단 게이트 개편·CI 수동 푸시 → Argo CD 롤아웃과, 병렬로 Terraform 단일 경로 `edge-nginx` 보안 패치(`security_patch_enabled=true`)를 수행했다.
- 영향: 컨테이너 CRITICAL 13건(수정판 없음 5건 포함)·HIGH 206건이 **CRITICAL 0건**·HIGH 58건으로 해소됐고, `edge-nginx` `Server` 헤더가 `nginx/1.24.0 (Ubuntu)`에서 **`nginx`**(버전·OS 비노출)로 전환됐다. 반면 `edge-nginx` 커널(`linux-*`) CRITICAL 957건은 새 커널(`6.8.0-155`)이 설치됐으나 가동 커널이 `6.8.0-71`이고 최소 sudoers로 재부팅이 불가해 **사용자 결정 9**로 P5 재생성 뒤 재확인하는 잔여 위험으로 남겼다. 롤아웃 중 별도 `curl` 연속 측정은 하지 않았으며 `maxUnavailable: 0`·`PDB minAvailable: 1` 롤링 후 `/healthz`·`/api/v1/manifest?nocache=1` 200을 확인했다.
- 목표(SLO 또는 RTO/RPO): SBOM 역추적 ≤ 30초, 컨테이너 CRITICAL 0건(`--ignore-unfixed` 미사용), `edge` `Server` 버전 헤더 비노출 및 사용자 영역 CRITICAL 0건(결정 9), 총 패치 완료 ≤ 15분.

## 2. 분 단위 타임라인 (UTC)
`scenarios/S5-cve/timeline.csv`와 `evidence/S5-sbom-patch.txt`의 UTC 시각을 `T0 = 2026-12-12T03:57:25Z` 기준으로 정리한다.

| 시각(UTC) | 경과(분) | 사건 | 행위자 | 근거(로그 또는 캡처 경로) |
|---|---|---|---|---|
| 2026-12-12T03:57:25Z | 0.0 | 주입 (긴급 취약점 공지 가정 — 배포 이미지 `4f45b04`·`edge-nginx` 점검 착수) | 사람 승인 / Claude | `scenarios/S5-cve/timeline.csv`, `evidence/S5-sbom-patch.txt` |
| 2026-12-12T03:57:48Z | 0.4 | 감지 (SBOM 역추적 완료: 운영 0.8초·보수 4.1초, 이미지 CRITICAL 13·HIGH 206 / `edge` 사용자 영역 0·커널 957·`Server: nginx/1.24.0 (Ubuntu)`) | Claude(`s5-scan.sh`) | `scenarios/S5-cve/timeline.csv`, `scenarios/S5-cve/sbom-before.cdx.json`, `evidence/S5-sbom-patch.txt` |
| 2026-12-12T03:57:57Z | 0.5 | 커밋 A(`5658d0b`) push 및 `03:57:59Z` CI 수동 실행(`push_image=true`, run `48928051849`) | 사람 승인 / Claude / GitHub Actions | `evidence/S5-sbom-patch.txt` |
| 2026-12-12T03:58:23Z | 1.0 | `edge-nginx` `terraform apply` 시작 (`03:58:04Z` plan·Conftest 9/9 → `03:58:49.7Z` 완료 26.4초, `egress_lockdown` 유지 중 `apt` 패치 3건) | 사람 승인 / Claude | `evidence/S5-sbom-patch.txt` |
| 2026-12-12T03:58:59Z | 1.6 | 완화 (`edge-nginx` `server_tokens off;` → `Server: nginx` 확인) | Claude | `scenarios/S5-cve/timeline.csv`, `evidence/S5-sbom-patch.txt` |
| 2026-12-12T03:59:16Z | 1.9 | CI 게이트 통과(`secrets`·`iac`·`image` CRITICAL 0·시크릿 0·SBOM) 및 Docker Hub 푸시 완료(`5658d0b`) | GitHub Actions | `evidence/S5-sbom-patch.txt` |
| 2026-12-12T03:59:51Z | 2.4 | 패치 이미지 `after` 스캔 완료 (CRITICAL 0·HIGH 58, `sbom-after.cdx.json`, 역추적 운영 0.7초·보수 13.6초) | Claude(`s5-scan.sh`) | `scenarios/S5-cve/sbom-after.cdx.json`, `evidence/S5-sbom-patch.txt` |
| 2026-12-12T04:00:05Z | 2.7 | 커밋 B(`1608972`, `values.yaml` tag `4f45b04 → 5658d0b`) push 및 Argo CD `refresh=normal` | 사람 승인 / Claude | `evidence/S5-sbom-patch.txt` |
| 2026-12-12T04:00:48Z | 3.4 | 패치 롤아웃 완료 (Argo CD `Synced/Healthy`, push 뒤 43초, 새 파드 2개 Ready·재시작 0) | Argo CD | `evidence/S5-sbom-patch.txt` |
| 2026-12-12T04:04:08Z | 6.7 | 복구 (최종 검증 완료; 감시 루프 파드 라벨 선택자 불일치로 약 3분 지연 포함) | Claude | `scenarios/S5-cve/timeline.csv`, `evidence/S5-sbom-patch.txt` |

감지 지연 = 감지(`03:57:48Z`) - 주입(`03:57:25Z`) = 0.4분(23초; SBOM 역추적 운영 0.8초·보수 4.1초, 목표 ≤ 30초 충족), 완화 시간 = 완화(`03:58:59Z`) - 감지(`03:57:48Z`) = 1.2분(71초; `edge` apply 26.4초), 총 중단 시간 = 해당 없음(롤아웃 중 연속 `curl` 미측정, `maxUnavailable: 0`·PDB 무중단 롤링 후 200 확인; 총 패치 적용 시간 주입→Argo CD 롤아웃 완료 = 3.4분 = 3분 23초, 주입→복구 기록 = 6.7분 = 6분 43초, 모두 목표 ≤ 15분 충족)

## 3. 증거
| 구분 | 내용 | 경로 |
|---|---|---|
| 로그 | 사전 시험(거짓 0건 적발·수정)·SBOM 역추적·CI run `48928051849`·Terraform apply·검증 종합 기록 | `evidence/S5-sbom-patch.txt` |
| 지표 캡처 | Grafana 화면 캡처 없음 (Trivy 스캔 요약·CI 실행·`curl -sI` 결과로 갈음) | 없음 (수치는 `evidence/S5-sbom-patch.txt` 1~6절) |
| 알림 | 해당 없음 (취약점 패치 시나리오 — Alertmanager Firing 대신 Trivy SBOM/rootfs 스캔 및 CI 게이트 사용) | 없음 |
| SBOM · 타임라인 · 검토 | 전/후 CycloneDX SBOM 2종, UTC 타임라인, 사전 교차 검토 11건 | `scenarios/S5-cve/sbom-before.cdx.json`, `scenarios/S5-cve/sbom-after.cdx.json`, `scenarios/S5-cve/timeline.csv`, `docs/reviews/P4-S5-gemini-review.md` |

## 4. 조치와 설계 변경
- 임시 조치(완화): `edge-nginx`에 `security_patch_enabled=true`를 병렬 적용(26.4초)해 `Server` 버전 헤더 노출(`nginx/1.24.0 (Ubuntu)` → `nginx`)을 즉시 차단하고 보안 origin 패키지 3종(`gcc-14-base`·`libgcc-s1`·`libstdc++6`)을 업그레이드했다.
- 영구 조치:
  1. `app/Dockerfile` 베이스를 `python:3.11.4-slim-bullseye`(Debian 11, 수정 없는 CRITICAL 5건 포함)에서 **`python:3.11-slim-trixie@sha256:70328419…`**(Debian 13.8, Python 3.11.18; `bookworm` 후보는 CRITICAL 2건 잔존으로 제외)로 교체했다(커밋 A `5658d0b`).
  2. `.github/workflows/iac-sec-ci.yml` `image` 잡을 **① 보고서·CycloneDX SBOM 생성 + `jq` 형식 강제 → ② 시크릿 차단 → ③ CRITICAL 차단(image·SBOM 모두 `--exit-code 1`) → ④ 아티팩트 업로드(실패 시도 포함) → ⑤ 수동 푸시** 순으로 개편하고, 로컬 빌드·푸시 대신 CI 단일 빌드·게이트 통과분만 푸시하도록 바꿨다(교차 검토 S5-04·S5-06).
  3. `k8s/patchstep/values.yaml` 이미지 태그를 `4f45b04 → 5658d0b`로 커밋(커밋 B `1608972`)해 Argo CD로 롤아웃했고, `terraform/variables.tf`의 `security_patch_enabled` 기본값을 `true`로 영구화했으며 `scripts/s5-scan.sh`에 `/etc/lsb-release` 복사 및 OS 미인식 실패 처리를 추가했다.

```diff
# app/Dockerfile (커밋 A 5658d0b)
-ARG BASE_IMAGE=python:3.11.4-slim-bullseye
+ARG BASE_IMAGE=python:3.11-slim-trixie@sha256:7032841967d07aa3353905945dc186901c89b6b319c61425f4439f677a4a8a34
```

```diff
# terraform/variables.tf (커밋 A 5658d0b)
 variable "security_patch_enabled" {
-  default     = false
+  default     = true
 }
```

```diff
# k8s/patchstep/values.yaml (커밋 B 1608972)
 image:
   repository: {{DH_USER}}/patchstep-api
-  tag: "4f45b04"
+  tag: "5658d0b"
```

## 5. 전후 수치
| 지표 | 변경 전 | 변경 후 | 측정 방법 |
|---|---|---|---|
| 총 중단 시간 (총 패치 소요) | 취약 이미지 운영 중 | 중단 미측정(`maxUnavailable: 0` 롤링) / 롤아웃 **3분 23초** (복구 표시 6분 43초, ≤ 15분) | `timeline.csv`, Argo CD 상태 |
| 감지 지연 (SBOM 역추적) | 수동 확인(자동 게이트 없음) | 감지 **23초** / SBOM 역추적 **운영 0.8초 · 보수 4.1초** (≤ 30초) | `scripts/s5-scan.sh`, `timeline.csv` |
| 에러율 최대 | 미측정 | 검증 `/healthz`·`manifest?nocache=1` 200 (롤링 중 연속 측정 없음) | `curl` 검증 |
| p95 | 미측정 | 미측정 | — |
| 컨테이너 CRITICAL / HIGH | 13 (수정판 있음 8, 없음 5) / 206 | **0** / 58 (수정판 있음 HIGH 11; OS 56·베이스 Python 2) | Trivy `0.76.1` `sbom`·`image` (동일 DB) |
| CI `image` 잡 게이트 | 보고만 (`--exit-code 0`) | CRITICAL 차단(`--exit-code 1`)·SBOM 형식 강제·게이트 통과분만 푸시 | `.github/workflows/iac-sec-ci.yml`, run `48928051849` |
| `edge` `Server` 헤더 | `nginx/1.24.0 (Ubuntu)` | **`nginx`** (버전·OS 숨김, 헤더 자체는 유지) | `curl -sI`, `nginx -T` |
| `edge` 사용자 영역 CRITICAL / HIGH | 0 / 0 (이미 자동 업그레이드) | **0 / 0** (`nginx`·`openssl` 최신 유지 + 3패키지 업그레이드) | `s5-scan.sh edge` (`trivy rootfs`) |
| `edge` 커널 CRITICAL (결정 9, 잔여) | 957 (`fixed` 465 · `affected` 492) | 957 (P5 재확인: 새 VM도 `6.8.0-71` 부팅·`reboot-required` — 잔여 위험 확정) | `s5-scan.sh edge` (`trivy rootfs`) |
| RPO / RTO (해당 시) | 해당 없음(긴급 취약점 패치) | 해당 없음 | — |

## 6. 근본 원인 (기여 요인)
1. 왜 운영 이미지에 `apt-get upgrade`로 해결되지 않는 CRITICAL CVE 13건이 존재했는가 -> 구버전 Debian 11(`python:3.11.4-slim-bullseye`) 베이스에 업스트림이 수정하지 않는(`will_not_fix`·`affected`·`fix_deferred`) 패키지 3종(`zlib1g`·`perl-base`·`libdb5.3`, 5건)이 포함돼 있었고, S5 전 CI `image` 잡이 `--exit-code 0`(보고만)이라 취약 이미지 배포를 차단하지 않았기 때문이다.
2. 왜 사전 시험 1차에서 `s5-scan.sh edge`가 CRITICAL 957건을 놓치고 **거짓 0건**을 출력했는가 -> Trivy Ubuntu 분석기가 `/etc/lsb-release`를 필요로 하는데 `/etc/os-release`와 `/var/lib/dpkg/status`만 복사해 OS Family가 `none`으로 빠졌고, 스크립트가 OS 미인식을 실패로 처리하지 않았기 때문이다.
3. 왜 `edge-nginx`에 새 커널(`6.8.0-155`)이 설치돼 있는데도 커널 CRITICAL 957건이 남았는가 -> "패치 설치 ≠ 적용"으로 재부팅 전까지 가동 커널이 옛 버전(`6.8.0-71`)으로 유지되며, 최소 sudoers 정책상 `ubuntu` 계정이 VM 안에서 재부팅·`autoremove`를 수행할 수 없기 때문이다(결정 9로 P5 재생성 검증 이관).
4. 왜 패치 롤아웃이 `04:00:48Z`(+3분 23초)에 끝났는데 `복구` 표시가 `04:04:08Z`(+6분 43초)로 약 3분 늦어졌는가 -> 롤아웃 감시 루프가 차트 실제 라벨과 다른 선택자(`app.kubernetes.io/component=api`)로 파드 이미지를 조회해 빈 값이 반환되며 종료 조건을 만나지 못했기 때문이다.

| 구분 | 내용 |
|---|---|
| 트리거(Trigger) | 구버전 `bullseye` 베이스 CRITICAL CVE 13건 공지 가정 및 `edge-nginx` `Server` 버전 헤더 노출 점검 |
| 잠재 요인(Latent factor) | 구버전 Debian 11 베이스(수정 없는 CRITICAL 잔존), S5 전 CI `--exit-code 0` 비차단 상태, `edge` 최소 sudoers로 인한 커널 재부팅·`autoremove` 불가, `app/requirements.txt` 전이 의존성 미고정(S5-04), `server_tokens` 기본값 on |
| 증폭 요인(Amplifier) | 사전 시험 1차 `/etc/lsb-release` 누락 거짓 0건(사전 적발·수정으로 본 실행 오염 방지), 롤아웃 감시 루프 라벨 선택자 불일치(복구 표시 약 3분 지연), 컨테이너 HIGH 58건 비차단 게이트 |

## 7. 재발 방지
| 항목 | 담당 | 기한 | 완료 확인 방법 |
|---|---|---|---|
| 결정 9 이행: P5 전체 재생성(신규 `edge-nginx` VM 부팅) 직후 `scripts/s5-scan.sh edge` 재실행해 가동 커널 버전과 커널 CRITICAL 잔여 재확인 | Claude | P5 | P5 재생성 증거(`evidence/`)에 `uname -r` 및 `s5-scan.sh edge` 출력 기록 |
| P5 재생성 `edge-nginx`의 `cloud-init.tftpl` `apt` 락 타임아웃(`DPkg::Lock::Timeout=120`)·`confold`·`libssl3t64` 동작 확인(S5-02) | Claude | P5 | P5 `terraform apply` 로그에서 `security_patch_enabled=true` `edge_config_apply` 오류 0건 확인 |
| `THIRD_PARTY.md`의 컨테이너 베이스 이미지 버전을 `python:3.11-slim-trixie`(Debian 13.8·Python 3.11.18)로 갱신(S5-11) | Gemini / Claude | P6 | `THIRD_PARTY.md` diff 및 `grep "trixie" THIRD_PARTY.md` |
| `app/requirements.txt` 전이 의존성 lock 파일 도입 및 CI 게이트에 수정판 있는 HIGH 차단 기준 추가 검토(S5-04) | {{NAME}} | 상용 후속 | `app/requirements.lock` 커밋 및 `.github/workflows/iac-sec-ci.yml` `--severity CRITICAL,HIGH --ignore-unfixed` 추가 게이트 통과 |
| 스캐너 "0건" 결과 시 OS/대상 인식 검증(`Family != none`) 유지 및 롤아웃 감시 스크립트 라벨을 차트 `_helpers.tpl` 선택자에서 직접 참조 | Claude | P6 | `scripts/s5-scan.sh` OS 미인식 실패 분기 확인 및 `docs/REPORT-detail.md` 6장 운영 교훈 반영 |
| `edge` VM 커널 패치 적용을 위한 정기 재부팅 창 또는 Canonical Livepatch 도입 | {{NAME}} | 상용 후속 | 재부팅 창 런북 또는 Livepatch 상태(`canonical-livepatch status`) 확인 |

### 7-1. 이행 상태 (P6 점검, 2026-12-12)
- 결정 9 이행(P5 재생성 뒤 `s5-scan.sh edge p5`): **완료, 해소 안 됨** — 새 VM도 템플릿 커널 `6.8.0-71`로 부팅하고 `-155`는 설치만 됐다. `/var/run/reboot-required`가 있고 커널 CRITICAL 957건(`fixed` 465·`affected` 492)이 그대로이며, 사용자 영역은 0/0이다. 사용자 결정으로 잔여 위험을 확정했다(`evidence/P5-full-recreate.txt` 6절, `docs/PROGRESS.md` 결정 9 추가). 개선안(패치된 템플릿, 또는 cloud-init 첫 부팅 `package_upgrade` + `package_reboot_if_required: true`)은 `docs/REPORT-detail.md` 7-2절에 적었다.
- 엣지 `apt` 락 대기·`confold`·`libssl3t64`(S5-02): **확인** — P5 `edge_config_apply`가 보안 패키지 229개 설치 뒤 오류 없이 완료됐다(21분 58초, `nginx -t` ok, `evidence/P5-full-recreate.txt` 2절).
