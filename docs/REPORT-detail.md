# 패치스텝(Patchstep) 최종 리포트 — 게임 런처 패치 배포 게이트웨이

| 항목 | 내용 |
|---|---|
| 과목 | 「인프라 설계 및 구축」 기말 과제 |
| 작성자 | `{{STUDENT_ID}}` `{{NAME}}` |
| 공개 저장소 | `{{GITHUB_REPO_URL}}` |
| 컨테이너 이미지 | `{{DH_USER}}/patchstep-api:<COMMIT_SHA>` |
| 작성 상태 | **최종본(P6) — 1~7장 본문·부록 A·B 완료, `docs/REPORT.pdf`와 같은 내용**(1~3장은 설계 목표치, 4~7장은 P1~P5 실측·증거 기반이며, FinOps 비용 분석은 사용자 결정으로 제외(`docs/PROGRESS.md` 결정 10)) |

---

## 목차

- [1. 서비스·우선순위·요구사항·규모](#1-서비스우선순위요구사항규모)
  - [1-1. 고객·타깃과 문제 정의](#1-1-고객타깃과-문제-정의)
  - [1-2. 기능 요구사항 (MVP / 확장)](#1-2-기능-요구사항-mvp--확장)
  - [1-3. 우선순위와 트레이드오프](#1-3-우선순위와-트레이드오프)
  - [1-4. 수치 목표 (SLI·SLO)](#1-4-수치-목표-slislo)
  - [1-5. 규모 산정 (피크 RPS·연간 데이터량·필요 용량)](#1-5-규모-산정-피크-rps연간-데이터량필요-용량)
  - [1-6. 보안·규제 요구사항](#1-6-보안규제-요구사항)
- [2. 구성도·대안 비교·SPOF](#2-구성도대안-비교spof)
  - [2-1. 전체 구성도](#2-1-전체-구성도)
  - [2-2. 1~7주차 요소 매핑](#2-2-17주차-요소-매핑)
  - [2-3. 네트워크와 접근 경로](#2-3-네트워크와-접근-경로)
  - [2-4. 자원 예산 (6/12 → 8/16)](#2-4-자원-예산-612--816)
  - [2-5. 되돌리기 비싼 결정 8개 — 대안 비교](#2-5-되돌리기-비싼-결정-8개--대안-비교)
  - [2-6. 전 구성요소 SPOF 분석](#2-6-전-구성요소-spof-분석)
- [3. 워크플로우 (요청 처리·배포·시나리오 대응)](#3-워크플로우-요청-처리배포시나리오-대응)
  - [3-1. 요청 처리 흐름](#3-1-요청-처리-흐름)
  - [3-2. 배포 흐름](#3-2-배포-흐름)
  - [3-3. 시나리오 대응 흐름](#3-3-시나리오-대응-흐름)
- [4. Terraform 구현·미지원 예외·정적 분석·Conftest](#4-terraform-구현미지원-예외정적-분석conftest)
  - [4-1. 코드 구조와 리소스](#4-1-코드-구조와-리소스)
  - [4-2. 변수·출력·비밀 처리](#4-2-변수출력비밀-처리)
  - [4-3. `edge-nginx` 단일 반영 경로와 `terraform_data` provisioner 트레이드오프](#4-3-edge-nginx-단일-반영-경로와-terraform_data-provisioner-트레이드오프)
  - [4-4. provider 미지원 예외와 대체 스크립트](#4-4-provider-미지원-예외와-대체-스크립트)
  - [4-5. 정적 분석 게이트](#4-5-정적-분석-게이트)
  - [4-6. Conftest 정책 3규칙](#4-6-conftest-정책-3규칙)
  - [4-7. P1 초기 배포 기록과 교훈](#4-7-p1-초기-배포-기록과-교훈)
  - [4-8. 전체 재생성 재현 시험 (P5)](#4-8-전체-재생성-재현-시험-p5)
  - [4-9. CI 게이트 — GitHub Actions (D-09)](#4-9-ci-게이트--github-actions-d-09)
  - [4-10. GitOps — Argo CD 풀 배포와 롤백 (D-09)](#4-10-gitops--argo-cd-풀-배포와-롤백-d-09)
  - [4-11. 접근 제어와 AIOps 진단 하네스 (D-11)](#4-11-접근-제어와-aiops-진단-하네스-d-11)
- [5. 부하·페일오버·SLO·RPO/RTO 측정](#5-부하페일오버slorporto-측정)
  - [5-1. 서비스 경로·관측 기반 동작 확인 (D-05)](#5-1-서비스-경로관측-기반-동작-확인-d-05)
  - [5-2. S1-1 워커 노드 급정지 — `worker_size` 1→2 전후 (D-06)](#5-2-s1-1-워커-노드-급정지--worker_size-12-전후-d-06)
  - [5-3. 관측·SLO·알림 기반 (D-08)](#5-3-관측slo알림-기반-d-08)
  - [5-4. S2 성장 — 480 RPS 부하와 이중 캐시 전후 (D-10)](#5-4-s2-성장--480-rps-부하와-이중-캐시-전후-d-10)
  - [5-5. S1-3·S1-4 파드 페일오버와 Nginx stale·upstream 전후 (D-07)](#5-5-s1-3s1-4-파드-페일오버와-nginx-staleupstream-전후-d-07)
  - [5-6. S1 MariaDB VM 소실 — 오프사이트 백업 RPO와 복구 RTO, AIOps 진단 (D-07)](#5-6-s1-mariadb-vm-소실--오프사이트-백업-rpo와-복구-rto-aiops-진단-d-07)
  - [5-7. S4 보안 사고 — 비정상 외부 송신 탐지·증거 보존·1차 차단·시크릿 로테이션 (D-12)](#5-7-s4-보안-사고--비정상-외부-송신-탐지증거-보존1차-차단시크릿-로테이션-d-12)
  - [5-8. S5 긴급 취약점 — SBOM 역추적·베이스 이미지 교체·CI 게이트·edge 보안 패치 (D-13)](#5-8-s5-긴급-취약점--sbom-역추적베이스-이미지-교체ci-게이트edge-보안-패치-d-13)
- [6. 시나리오 4종(S1·S2·S4·S5)·AI 활용](#6-시나리오-4종s1s2s4s5ai-활용)
  - [6-1. 시나리오 4종 종합 비교](#6-1-시나리오-4종-종합-비교)
  - [6-2. 공통 대응 절차에서 얻은 교훈](#6-2-공통-대응-절차에서-얻은-교훈)
  - [6-3. AI 활용 하네스와 역할 분담](#6-3-ai-활용-하네스와-역할-분담)
  - [6-4. AI 사용 통계와 검증 결과](#6-4-ai-사용-통계와-검증-결과)
  - [6-5. 실제 적발된 AI 오류 사례](#6-5-실제-적발된-ai-오류-사례)
- [7. 상용화·회고](#7-상용화회고)
  - [7-1. Solid Cloud 제약과 돌파 (차별성)](#7-1-solid-cloud-제약과-돌파-차별성)
  - [7-2. 상용화 전 남은 위험과 개선안](#7-2-상용화-전-남은-위험과-개선안)
  - [7-3. 회고](#7-3-회고)
  - [7-4. 학습 정리 (1~15주차 수업 요소 매핑)](#7-4-학습-정리-115주차-수업-요소-매핑)
- [부록 A. 평가 항목별 증거 색인](#부록-a-평가-항목별-증거-색인)
- [부록 B. 전체 재생성 런북 (P5 실측 반영)](#부록-b-전체-재생성-런북-p5-실측-반영)

---

## 1. 서비스·우선순위·요구사항·규모

### 1-1. 고객·타깃과 문제 정의

**패치스텝(Patchstep)**은 PC 온라인 게임 런처가 게임 실행 직전 최신 패치 버전, 에셋 무결성 검증용 SHA-256 체크섬 목록, 월드 서버 가동 상태를 조회하는 **패치 배포 게이트웨이**다. DKU Solid Cloud의 한정된 자원 한도(인스턴스 8대·8 vCPU·16 GiB, 관리형 LB 미제공) 위에서 앞단 Nginx 엣지 캐시 VM, CKS(CloudStack Kubernetes Service) 클러스터, MariaDB 원장 VM을 결합한 혼합 아키텍처(경로 H)로 설계한다.

| 구분 | 규모·범위 | 비고 |
|---|---|---|
| 등록 게임 런처 계정 | 50,000명 | 정기 점검 종료·확장팩 오픈 시 동시 접속 집중 |
| 일일 런처 실행 (DAU) | 14,000명 | 1인당 일 평균 5회 조회 가정(일 70,000요청) |
| 라이브 배포 엔지니어 | 25명 | 신규 패치 매니페스트 등록 및 긴급 롤백 수행 |
| 관리 대상 월드 서버 | 20개 | 1분 주기 상태 이력 보관 및 실시간 조회 대상 |
| 데이터 범위 | 더미 패치 메타·더미 SHA-256 체크섬·월드 상태 | 실제 게임사 정보·개인정보·대용량 바이너리 미사용 |

**해결하려는 핵심 문제**

1. **점검 종료 직후 접속 관문 마비(가용성·성능 문제)**: 정기 점검 종료나 대형 확장팩 오픈 직후 수천 대의 런처가 매니페스트와 월드 상태를 동시에 조회한다. 단일 지점 장애나 원본 DB 병목으로 게이트웨이가 멈추면 게임 서버가 정상이어도 전체 이용자가 접속하지 못한다.
2. **VPN 폐쇄 환경의 수동 배포·복구 지연(운영·보안 문제)**: 외부 클라우드 CI 러너가 직접 접근할 수 없는 VPN 내부망(`10.8.0.0/24`)에서 긴급 취약점 패치(S5), 침해 사고 차단·시크릿 로테이션(S4), 배포 롤백을 수동으로 처리하면 복구 시간이 늘어나고 변경 감사 이력이 누락된다.
3. **제한된 쿼터 내 다층 가용성 확보(아키텍처 제약)**: 관리형 로드밸런서와 오브젝트 스토리지가 없고 계정 한도(8 vCPU / 16 GiB) 여유가 0인 환경에서, 워커 노드 이중화·이중 캐시·오프사이트 백업·선언적 재생성으로 잔존 SPOF 위험을 통제해야 한다.

---

### 1-2. 기능 요구사항 (MVP / 확장)

런처 조회 트래픽(읽기 98% 이상 편중)과 배포 엔지니어의 원장 갱신(쓰기)을 명확히 분리하고, 장애·보안 시나리오 검증을 위한 관측 및 주입 인터페이스를 MVP에 포함한다.

| 구분 | 기능 / 엔드포인트 | 주요 동작 및 책임 |
|---|---|---|
| **MVP** | `GET /api/v1/manifest` | 최신 패치 버전 및 에셋 더미 SHA-256 체크섬 목록 반환(Nginx L1 → Valkey L2 → MariaDB 원장 순 조회) |
| **MVP** | `GET /api/v1/worlds` | 월드 서버 20개의 현재 가동 상태 반환 |
| **MVP** | `POST /api/v1/manifest` | 배포 엔지니어용 신규 매니페스트 등록 — `patchstep.manifests` 원장 기록 후 Valkey 캐시 즉시 무효화 |
| **MVP** | `GET /healthz` | Kubernetes `readinessProbe`·`livenessProbe` 및 Nginx 업스트림 상태 점검용 경량 헬스체크 |
| **MVP** | `GET /metrics` | Prometheus 스크랩용 커스텀 SLI 지표 및 Valkey hit/miss 카운터 노출 |
| **MVP** | `POST /fault_injection` | S1 파드 장애 시나리오 검증용 통제된 장애 주입 엔드포인트 |
| **확장** | 앞단 Nginx `stale` 폴백 | 백엔드 일시 장애·타임아웃 시 `proxy_cache_use_stale`로 직전 정상 매니페스트 응답(`X-Cache-Status: STALE`) |
| **확장** | Argo CD 풀 방식 GitOps | 배포 키·VPN 인바운드 개방 없이 공개 GitHub 저장소를 폴링 동기화하고 `git revert`로 선언적 롤백 수행 |
| **확장** | CycloneDX SBOM 역추적 | `trivy sbom`으로 컨테이너 이미지 구성요소 인벤토리를 생성해 S5 긴급 취약점 영향 범위를 30초 내 역추적 |

- **원장 DB 및 최소 권한 계정**: MariaDB에 `patchstep` 데이터베이스와 `patchstep.manifests`·`patchstep.worlds` 테이블을 두고, 애플리케이션은 `'patchstep_app'@'10.0.%'` 계정으로 DML 최소 권한(`SELECT, INSERT, UPDATE, DELETE ON patchstep.*`)만 부여한다. 백업·복원(`backup.sh`/`restore.sh`)은 앱 계정을 쓰지 않고, DB VM의 로컬 소켓으로 덤프·복원하는 root 소유 래퍼(`patchstep-db-backup`/`patchstep-db-restore`)만 `sudo`로 허용해 운영 계정의 권한도 최소화한다.

---

### 1-3. 우선순위와 트레이드오프

패치 배포 게이트웨이는 "잠시 느려도 결국 접속되는 것"보다 "게이트웨이 중단으로 전체 게임 접속이 막히는 것"과 "변조된 패치 체크섬이 배포되는 것"의 피해가 훨씬 크다. 따라서 **1순위 가용성 → 2순위 보안·규제** 순으로 의사결정 기준을 고정한다. 성능(피크 480 RPS·p95 < 250 ms)과 비용(8 vCPU / 16 GiB 한도, 외부 비용 0원)은 별도 순위가 아니라 두 우선순위를 지키는 범위 안의 제약 조건으로 다룬다.

| 우선순위 | 핵심 축 | 설계 목표 |
|---|---|---|
| **1순위** | **가용성** | 패치 오픈 폭주·야간 노드/DB 장애 시 런처 접속 관문 무중단 유지, 빠른 페일오버와 정량적 RPO/RTO 보장 |
| **2순위** | **보안·규제** | 패치 매니페스트·체크섬 무결성 보호, 침해 파드 외부 송신 차단, 긴급 취약점 GitOps 선언적 패치 및 감사 추적 |

**핵심 트레이드오프**

| 설계 결정 | 얻는 것 | 양보한 것 | 보완책 |
|---|---|---|---|
| **2계층 이중 캐시** (Nginx L1 15초 + Valkey L2 30초) | 피크 시 원본 DB 통과 부하를 92% 이상 줄이고 백엔드 장애 시 `stale` 응답으로 가용성 유지 | 신규 매니페스트 등록 후 런처 반영까지 최대 15~30초의 최종 일관성 지연 허용 | `POST /api/v1/manifest` 시 Valkey 키 즉시 무효화, L1 TTL(15초) < L2 TTL(30초)로 동시 만료 방지 |
| **8/16 한도 내 워커 2대 상시 배치** (여유 0) | S1 Terraform 변경(`worker_size 1→2`)으로 워커 노드 SPOF 제거, `topologySpreadConstraints`·PDB 실증 | `control-1`·`edge-nginx`·`db-mariadb` 3개 구성요소가 잔존 SPOF로 남으며 임시 VM 생성 불가 | `stale` 폴백, 본인 PC 5분 오프사이트 백업·복원, 스테이트리스 Terraform 재생성, `create_before_destroy` 미사용 |
| **공개 GitHub + Argo CD 풀 GitOps** | VPN 인바운드 개방과 배포 키 없이 선언적 동기화·변경 감사 추적 확보 | 공개 저장소에 시크릿·사설 IP가 커밋될 경우 즉시 노출되는 위험 | `gitleaks` pre-commit + CI 전수 스캔, 사설 IP·시크릿을 Git 밖(`sync-endpoints.sh`·`Secret`)으로 분리 |

---

### 1-4. 수치 목표 (SLI·SLO)

> **주의**: 아래 표의 모든 수치는 **측정 전 설계 목표치**다. 실측값은 P1~P6 단계 수행 후 `evidence/` 근거와 함께 본 리포트 4~6장에 기록한다.

| SLI·지표 | 목표 | 측정 도구·방법 | 핵심 산정·운용 기준 | 실측값 |
|---|---|---|---|---|
| **서비스 가용성 SLO** | **≥ 99.5%** (상용 목표 99.9%) | Prometheus `sre:sli_availability:ratio_rate5m` | 실습 SLO 99.5% = 월 허용 중단 약 3.6시간(`720h × 0.005`), 장기 99.9% = 약 43.2분(`W03-theory`, `W13-theory`) | P3에서 측정 |
| **피크 부하·지연** | **480 RPS**, **p95 < 250 ms**, **에러율 < 0.5%** | k6 단계 부하(`tests/k6-s2.js`, 10→30→60→120 VU) | S2 개선 전(캐시·stale OFF, Valkey 우회, replicas 2) vs 후(캐시+Valkey+HPA 2~4) 전후 대조 | P4에서 측정 |
| **이중 캐시 히트율** | **≥ 92%** (L1 + L2 합산) | Nginx `X-Cache-Status` + 앱 `/metrics` Valkey hit/miss | L1 TTL 15초 < L2 TTL 30초(동시 만료 방지), Valkey 500 ms 폴백, 히트율 92% 목표 시 원본 통과 ≤ 38.4 RPS | P4에서 측정 |
| **파드 페일오버** | **< 30초** | `kubectl delete pod`·`/fault_injection` + 1초 `curl` + `mark.sh` | replicas 2 + `readinessProbe`(5초 주기) + `PDB/patchstep-api-pdb` | P4에서 측정 |
| **워커 급정지 완화** | **≤ 90초** (개선 전: 전체 중단) | 콘솔 Stop Instance + `--mode=s1-pin <control-1>` 1초 `curl` + `mark.sh` | 강의 참고 기준(`W14-lab p12` 약 57초) × 1.5배 여유, 5분 파드 축출 전 VM 복구 | P2에서 측정 |
| **DB 복구 RPO / RTO** | **RPO ≤ 5분** / **RTO ≤ 10분** | 본인 PC `backup.sh`(15→5분) + `PatchstepMariaDBHostDown` + `claude -p` 1회 + `apply`·`restore.sh`·`sync-endpoints.sh` | **정상 경로 합계 약 7.5분**(감지 1.5 + AI ≤ 2.0 + 재확인·`plan` 1.5 + `apply`·`restore` 2.0 + `sync` 0.5); **`T0+2.5분` 알림 미발화 대체 경로 합계 약 6.5분**(2.5 + 1.5 + 2.0 + 0.5) | P4에서 측정 |
| **S4 비정상 외부 통신** | **총 ≤ 10분**, 차단 후 수신 **0건** | `PatchstepEgressSpike` + 증거 보존 + `claude -p` 병렬(≤ 3분) + Calico/Terraform `ufw` + 로테이션 | 탐지 2분 + 보존·1차 차단 3분(AI 대기 없음, **1차 차단 ≤ 100초**) + 로테이션·Argo CD 5분 = **10분** | P4에서 측정 |
| **S5 긴급 취약점 패치** | **SBOM ≤ 30초**, **총 ≤ 15분**, **Critical CVE 0건** | `trivy sbom`(CycloneDX) + `aquasec/trivy:0.76.1` `image`·VM `rootfs` | 스캔 2분 + 재빌드·푸시 6분 + Argo CD·VM 패치 `terraform_data`(≤ 1분 병렬) 7분 = **15분** | P4에서 측정 |
| **IaC·보안·시크릿 게이트** | Critical/High 미조치 **0건**, Conftest 차단율 **100%**, 시크릿 **0건** | `tflint`, `trivy config`(0.76.1), `conftest test`, `gitleaks detect` | 정적 분석 + Policy as Code + pre-commit 및 공개 저장소 전체 이력 검사 | P1·P6에서 검증 |

**시나리오별 복구·대응 목표 시간 예산 상세**

| 시나리오 / 경로 | 단계별 목표 시간 예산 | 합계 (목표 상한) |
|---|---|---|
| **S1 DB 복구 (정상 경로)** | 감지 `1.5분` (`destroy` 16초 + `for: 30s`·eval·`group_wait`) + AI 진단 `≤ 2.0분` + 사람 재확인·`plan` `1.5분` + `apply`·`restore.sh` `2.0분`(`W14-lab p20` 참고 75초 포함) + `sync-endpoints.sh`·검증 `0.5분` | **약 7.5분** (≤ 10분, 여유 2.5분) |
| **S1 DB 복구 (`T0+2.5분` 알림 미발화 대체 경로)** | 알림 미발화 판정·런북 전환 `2.5분` + 사람 재확인·`plan` `1.5분` + `apply`·`restore.sh` `2.0분` + `sync-endpoints.sh`·검증 `0.5분` | **약 6.5분** (≤ 10분, 여유 3.5분) |
| **S4 비정상 외부 통신 대응** | 탐지 `2분` + 증거 보존·1차 차단 `3분`(**세부 ≤ 100초**: 증거 보존 20초 + `plan` 확인·Calico 35초 + `terraform_data` SSH ≤ 30초 + `ufw` 확인 15초) + 시크릿 로테이션·Argo CD 동기화 `5분` | **총 10분** (≤ 10분) |
| **S5 긴급 취약점 패치** | `trivy sbom` 역추적(≤ 30초) 포함 스캔 `2분` + 패치 이미지 재빌드·SHA 푸시 `6분` + Argo CD 동기화·VM 보안 패치 `terraform_data`(≤ 1분 병렬) `7분` | **총 15분** (≤ 15분) |

---

### 1-5. 규모 산정 (피크 RPS·연간 데이터량·필요 용량)

트래픽과 스토리지 용량은 등록 계정 50,000명·DAU 14,000명 가정을 바탕으로 산정식을 명시해 계산한다(`W05-theory` 안전계수 1.2~1.5 기준 적용).

1. **피크 처리량 (RPS) 및 원본 통과 부하**
   - 피크 동시 접속자: 등록 계정 `50,000명 × 4% = 2,000명` (정기 점검 종료 직후 동시 실행 가정)
   - 피크 목표 RPS:
     - `피크 2,000명(등록 50,000명의 4%) × 0.2 req/s (5초 1회) × 안전계수 1.2 = 480 RPS`
   - 이중 캐시 히트율 `92%` 목표 시 원본 DB 통과 부하:
     - `원본 통과 부하 = 480 RPS × (1 - 0.92) = 480 × 0.08 = 38.4 RPS`

2. **연간 데이터량 산정**

| 데이터 항목 | 산정식 | 연간 용량 | 비중 |
|---|---|---|---|
| 패치 매니페스트·체크섬 메타 | `52회/년 × 2,000건 × 0.5 KB` | **약 0.05 GB/년** | 0.4% |
| 월드 20개 1분 주기 상태 이력 | `20개 × 525,600분/년 × 150 B` | **약 1.58 GB/년** | 13.3% |
| 런처 조회·감사 로그 | `70,000요청/일 (14,000명 × 5회) × 365일 × 0.4 KB` | **약 10.22 GB/년** | 86.3% |
| **연간 합계** | `0.05 + 1.58 + 10.22` | **약 11.85 GB/년 (약 0.99 GB/월)** | **100%** |

3. **SLO 월 허용 중단 시간 (Error Budget)**
   - 실습 SLO `99.5%`: `720시간/월 × 0.005 = 약 3.6시간/월`
   - 장기 상용 목표 `99.9%`: `720시간/월 × 0.001 = 약 43.2분/월`

4. **필요 용량과 인프라 매핑**
   - 앞단 `edge-nginx` VM (Small, 1 vCPU / 2 GiB): L1 응답 캐시(TTL 15초)로 정적 성격의 매니페스트 반복 요청을 1차 흡수한다.
   - CKS 워커 Medium 2대 (총 4 vCPU / 8 GiB): `Deployment/valkey` L2 캐시(TTL 30초)와 `Deployment/patchstep-api` HPA(2~4파드)로 캐시 미스 구간과 피크 480 RPS를 분산 처리한다.
   - `db-mariadb` VM (Small, 1 vCPU / 2 GiB, 루트 디스크 20 GB): 원본 통과 `38.4 RPS` 이하의 경량 읽기·쓰기와 연간 약 `11.85 GB` 누적 데이터를 수용한다.

---

### 1-6. 보안·규제 요구사항

게임 런처는 게이트웨이가 내려주는 SHA-256 체크섬을 신뢰해 패치 파일을 검증하므로, **매니페스트 위변조·공급망 침해(S5)**와 **내부 횡적 이동·비정상 외부 송신·시크릿 유출(S4)**을 다층 방어(Defense in Depth)로 차단해야 한다.

| 보안 영역 | 요구사항 및 통제 설계 | 검증 방법 |
|---|---|---|
| **경계·네트워크 통제** | 외부 접근은 VPN 대역(`10.8.0.0/24`)으로 제한, `edge-nginx`·`db-mariadb` 호스트 `ufw` 인/아웃바운드 최소 개방, CKS 4개 네임스페이스 분리, S4에서 Calico `NetworkPolicy` 2종(default-deny + egress 허용 목록) 적용 | `ufw status verbose`, 비허용 포트 접속 타임아웃, Calico 차단 로그 |
| **인증·최소 권한** | VM SSH 키 인증 전용(`PasswordAuthentication no`, `PermitRootLogin no`), 최소 권한 `sudoers`, MariaDB 앱 계정 `'patchstep_app'@'10.0.%'` DML 최소 권한, K8s AIOps 읽기 전용 `ServiceAccount/ai-reader`와 운영자 조치 RBAC 분리 | `sshd -T`, `sudo -l`, `kubectl auth can-i`, 앱 접속 테스트 |
| **컨테이너·공급망 보안** | 멀티스테이지·비루트(`USER 10001`)·`HEALTHCHECK` Dockerfile, 이미지 태그는 커밋 SHA만 허용(`latest` 금지), `aquasec/trivy:0.76.1` 고정 스캔, `trivy sbom`(CycloneDX) 인벤토리 관리, S5 취약 베이스 교체 시 Critical CVE 0건 목표 | Dockerfile 검사, Trivy `image`·VM `rootfs`·`sbom` 스캔 로그 |
| **IaC·정책·시크릿 거버넌스** | `terraform fmt`·`validate`·`tflint`·`trivy config`·Conftest Rego 3규칙을 로컬과 GitHub Actions CI에서 자동 검증, `gitleaks` pre-commit 및 전체 커밋 이력 시크릿 0건, `THIRD_PARTY.md` 오픈소스 라이선스(GPL/AGPL 포함) 검토 | CI Green 로그, Conftest 위반 plan 100% 차단, `gitleaks detect` 0건 |

---

## 2. 구성도·대안 비교·SPOF

### 2-1. 전체 구성도

아래 구성도는 앞단 엣지 캐시 VM(`edge-nginx`), CKS 클러스터(`patchstep_cks`), 원장 DB VM(`db-mariadb`)을 Solid Cloud Shared Network(`10.0.0.0/16`) 안에 배치한 전체 아키텍처다. 도식의 모든 노드 이름은 Terraform 리소스와 Kubernetes 오브젝트의 실제 이름과 1:1로 일치한다. 상시 운영에서는 `scripts/sync-endpoints.sh --mode=workers`로 `edge-nginx → worker-1/worker-2:30080`을 연결하며, S1 워커 급정지 전후 측정 구간에만 `--mode=s1-pin <control-1>`로 정지 노드를 제외한 동일 경로를 고정한 뒤 측정 직후 `--mode=workers`로 복원한다.

```mermaid
flowchart LR
  Client["게임 런처 / 운영자 PC (VPN 10.8.0.0/24)"]
  GH["공개 GitHub 저장소 (patchstep)"]
  DH["Docker Hub (patchstep-api SHA 이미지)"]
  PCBackup["본인 PC 오프사이트 사본 (~/dr-backup)"]

  subgraph SolidCloud["DKU Solid Cloud · Shared Network (10.0.0.0/16)"]
    EdgeVM["module.edge_nginx.cloudstack_instance.vm\n(edge-nginx, Small 1/2, L1 캐시·stale·ufw)"]

    subgraph CKS["cloudstack_kubernetes_cluster.patchstep_cks (CKS v1.32.5)"]
      Ctrl["control-1 (Medium 2/4, API·etcd)"]
      subgraph W1["worker-1 (Medium 2/4, role=core-ops)"]
        EG1["Deployment/envoy-patchstep-gw #1\n(Gateway/patchstep-gw, NodePort 30080)"]
        API1["Deployment/patchstep-api #1\n(PDB/patchstep-api-pdb)"]
        Valkey["Deployment/valkey\n(Service/valkey:6379, L2 캐시)"]
        KPS["kube-prometheus-stack\n(Prometheus 30090 · Grafana 30030 · Alertmanager 30093)"]
        Argo["Argo CD (argocd ns, patchstep-app Pull)"]
        EGC["Deployment/envoy-gateway (Envoy Gateway 제어부)"]
      end
      subgraph W2["worker-2 (Medium 2/4, role=workload, S1 1→2)"]
        EG2["Deployment/envoy-patchstep-gw #2\n(NodePort 30080)"]
        API2["Deployment/patchstep-api #2~4\n(HPA/patchstep-api-hpa)"]
        MS["Deployment/metrics-server"]
      end
      SvcDB["Service/mariadb (selector 없음)\n+ Endpoints/mariadb ← sync-endpoints.sh"]
    end

    DBVM["module.db_mariadb.cloudstack_instance.vm\n(db-mariadb, Small 1/2, MariaDB 원장·ufw 3306)"]
  end

  Client -->|"HTTP 80 (VPN)"| EdgeVM
  EdgeVM -->|"NodePort 30080 (upstream)"| EG1
  EdgeVM -->|"NodePort 30080 (upstream)"| EG2
  EG1 -->|"HTTPRoute/patchstep-route"| API1
  EG2 -->|"HTTPRoute/patchstep-route"| API2
  API1 -->|"TCP 6379"| Valkey
  API2 -->|"TCP 6379"| Valkey
  API1 -->|"TCP 3306"| SvcDB
  API2 -->|"TCP 3306"| SvcDB
  SvcDB -->|"TCP 3306 (Endpoints = DB VM IP)"| DBVM
  EGC -.->|"xDS 설정"| EG1
  EGC -.->|"xDS 설정"| EG2
  Argo -->|"HTTPS 443 Pull"| GH
  Argo -->|"Reconcile"| API1
  Argo -->|"Reconcile"| API2
  KPS -.->|"Scrape 9100"| EdgeVM
  KPS -.->|"Scrape 9100"| DBVM
  DBVM -->|"SSH/SCP 5분 backup.sh"| PCBackup
  DH -.->|"Image Pull"| W1
  DH -.->|"Image Pull"| W2
```

**도식과 1:1 매핑되는 확정 식별자 요약**

| 구분 | 확정 리소스·식별자 | 비고 |
|---|---|---|
| Terraform 리소스 | `module.cks.cloudstack_ssh_keypair.patchstep`, `module.cks.cloudstack_kubernetes_cluster.patchstep_cks`, `module.edge_nginx.cloudstack_instance.vm`, `module.edge_nginx.terraform_data.edge_config_apply`, `module.db_mariadb.cloudstack_instance.vm`, `module.db_mariadb.terraform_data.db_firewall_policy` | `edge-nginx` 인스턴스는 `ignore_changes = [user_data]` 고정 (P2 `terraform state list`와 대조 완료) |
| K8s 워크로드·게이트웨이 | `patchstep` ns, `Deployment/patchstep-api`, `PDB/patchstep-api-pdb`, `HPA/patchstep-api-hpa`, `Deployment/valkey`, `Service/mariadb` + `Endpoints/mariadb`, `Gateway/patchstep-gw`, `HTTPRoute/patchstep-route`, `GatewayClass/patchstep-envoy`, `EnvoyProxy/patchstep-proxy`, `Deployment/envoy-patchstep-gw`, `Deployment/envoy-gateway`(제어부) | Envoy Proxy replicas 2 노드 분산. Envoy NodePort Service 이름은 Envoy Gateway 자동 생성(`envoy-patchstep-patchstep-gw-<hash>`) |
| Helm·GitOps·보안 | Helm 릴리스 `patchstep`(`-n patchstep`), Argo CD `Application/patchstep-app`(`-n argocd`, 경로 `k8s/patchstep`), `NetworkPolicy/patchstep-egress-allow`, `NetworkPolicy/patchstep-egress-db`, `Secret/patchstep-secret`, `ServiceAccount/ai-reader` | egress 2정책은 S4에서 최초 적용 |
| Prometheus 알림 | `PatchstepAvailabilityBurnRateHigh`, `PatchstepMariaDBHostDown`, `PatchstepEgressSpike` | DB 소실 알림 `up{job="db-mariadb-node"} == 0`, `for: 30s` |

---

### 2-2. 1~7주차 요소 매핑

1~7주차 인프라 핵심 원리 6개 영역을 VM과 Kubernetes 혼합 아키텍처 전반에 빠짐없이 배치하고, P0에서 확정한 차트·도구 버전을 고정했다.

| 요소 | 주차 | Patchstep 구현 (확정 리소스·버전) | 목표 검증 방법 |
|---|---|---|---|
| **이중화** | W3·W11·W14 | CKS `worker_size` 1→2(S1 Terraform in-place 확장), `Deployment/patchstep-api` replicas 2+·`PDB/patchstep-api-pdb`·`topologySpreadConstraints`, `EnvoyProxy` replicas 2 분산, MariaDB 본인 PC 5분 주기 오프사이트 백업(`~/dr-backup`)·복원 | `kubectl get nodes,pods -o wide,pdb`, 워커 급정지 전후 `curl.log`, `restore.sh` 해시·행 수 일치 |
| **부하 분산** | W4·W11·W12 | 앞단 `edge-nginx` L7 `upstream`(passive health check `max_fails`·`fail_timeout`·`proxy_next_upstream`), Gateway API(`Gateway/patchstep-gw`·`HTTPRoute/patchstep-route`, Envoy Gateway `v1.8.6`), `Service/patchstep-api`, `HPA/patchstep-api-hpa`(`metrics-server` 차트 `3.13.1`) | `nginx -t`, `kubectl get httproute,hpa`, k6 단계 부하 시 파드 분산·스케일아웃 로그 |
| **캐시** | W5 | 2계층 이중 캐시: 앞단 `edge-nginx` HTTP 응답 캐시(L1 TTL 15초·`proxy_cache_use_stale` 폴백) + CKS `Deployment/valkey` Cache-Aside(L2 TTL 30초, L1 < L2로 동시 만료 방지, 500 ms 실패 폴백) | Nginx `X-Cache-Status` + 앱 `/metrics` Valkey hit/miss 카운터, 캐시 ON/OFF 전후 p95·RPS·히트율(목표 ≥ 92%) 비교 |
| **네트워크** | W1·W2·W7·W12 | Solid Cloud Shared Network(`10.0.0.0/16`) + VPN(`10.8.0.0/24`) 경계, `edge-nginx`·`db-mariadb` `ufw` 최소 개방, CKS 4개 네임스페이스 분리(`patchstep`·`envoy-gateway-system`·`monitoring`·`argocd`), Calico NetworkPolicy 2분리(S4 최초 적용) | `ufw status verbose`, 비허용 포트 `nc -vz` 차단, Calico egress 차단 시험 |
| **모니터링** | W6·W13 | `kube-prometheus-stack`(차트 `94.6.0`, Prometheus `30090`·Grafana `30030`·Alertmanager `30093`, `retention: 2d`) + VM `node_exporter`(`9100`), SLO 기록 규칙(`sre:sli_availability:ratio_rate5m`), `PatchstepMariaDBHostDown`·`PatchstepEgressSpike` 알림, `mark.sh` 타임라인 | PromQL 결과, Alertmanager Firing·감지 지연, Grafana SLO 대시보드 캡처 |
| **보안** | W7·W10·W12 | SSH 키 전용·최소 권한 sudoers, K8s 읽기/조치 RBAC 분리(`ServiceAccount/ai-reader`), 비루트·멀티스테이지·SHA 태그 이미지, `tflint`(`0.66.0`)·`aquasec/trivy:0.76.1`(`config`/`image`/`sbom`)·Conftest(`0.71.1`) Rego 3규칙·GitHub Actions CI·Argo CD(차트 `10.2.2`, 앱 `v3.4.6`)·`gitleaks`(`8.30.1`) pre-commit·`THIRD_PARTY.md` | `sshd -T`, `sudo -l`, `kubectl auth can-i`, 스캔·Conftest 위반 100% 차단·`gitleaks` 0건 |

---

### 2-3. 네트워크와 접근 경로

#### 1) 네트워크·네임스페이스 분리 및 `edge-nginx` 단일 반영 경로

- **망 분리**: CKS 노드, `edge-nginx` VM, `db-mariadb` VM은 모두 Solid Cloud Shared Network(`10.0.0.0/16`)에 배치하고, 외부 진입은 VPN 대역(`10.8.0.0/24`)으로 제한한다. 단, VPN 서버가 클라이언트 주소를 자기 공유망 주소로 SNAT하므로 VM `ufw`에 보이는 출발지는 `10.8.0.0/24`가 아니라 VPN 서버 주소 하나(`{{VPN_NAT_IP}}/32`)다(P1 실측, 4-7 참조). 아래 표의 VM 허용 출발지는 이 실측값을 기준으로 한다.
- **네임스페이스 4분리**: `patchstep`(API·Valkey·NetworkPolicy), `envoy-gateway-system`(Gateway API 컨트롤러·Envoy 프록시), `monitoring`(`kube-prometheus-stack`), `argocd`(Argo CD 컨트롤러·Repo Server)로 워크로드와 제어면을 격리한다.
- **`edge-nginx` 단일 선언적 반영 경로**: `module.edge_nginx.cloudstack_instance.vm`은 `lifecycle { ignore_changes = [user_data] }`로 고정한다. 초기 부트스트랩 이후의 모든 Nginx 설정 변경, `ufw` 규칙 변경, 보안 패치(`server_tokens off`·패키지 업데이트)는 **`terraform_data.edge_config_apply`(SSH 선언적 반영·검증)** 단일 경로로만 반영해 설정 변경 시 VM 재생성과 IP 변동을 막는다.
- **CKS 노드 IP 의존 규칙 자동 연동**: `edge-nginx`의 `ufw` 규칙 중 CKS 노드 IP에 의존하는 항목(워커 IP `9100/tcp` 인바운드, CKS 노드 IP `30080/tcp` 아웃바운드)은 `scripts/sync-endpoints.sh`가 `/etc/patchstep/cks-node-ips.list`와 함께 갱신한다. `terraform_data.edge_config_apply`는 `ufw` 재적용 시 `/etc/patchstep/cks-node-ips.list`를 읽어 해당 노드 IP 규칙을 보존하므로, 전체 재생성으로 노드 IP가 바뀌어도 서비스 트래픽과 Prometheus 스크랩이 끊기지 않는다.
- **egress NetworkPolicy 최초 적용 시점**: `patchstep` 네임스페이스의 egress 정책 2종 — `NetworkPolicy/patchstep-egress-allow`(`k8s/patchstep/templates/networkpolicy-egress.yaml`, Git·Argo CD 관리, 사설 IP 미포함)와 `NetworkPolicy/patchstep-egress-db`(`sync-endpoints.sh` 관리, 현재 `db-mariadb` `/32`의 3306만 허용) — 은 P1에서 Calico 집행 여부만 임시 1회 시험한 뒤 **S4 시나리오에서 최초 적용·실증**한다.

#### 2) 포트 및 방화벽 Source/Destination CIDR 설계 (`W07-lab p10` 기준)

| 대상 | 포트/프로토콜 | 방향 | 허용 Source / Destination CIDR | 통제 지점 | 개방 사유 |
|---|---|---|---|---|---|
| `edge-nginx` VM (`{{EDGE_IP}}`) | `80/tcp` | Inbound | VPN 경유 = SNAT 주소 `{{VPN_NAT_IP}}/32` (Shared 망 테스트 시 `10.0.0.0/16` 제한) | `terraform_data.edge_config_apply` (`ufw`) | 게임 런처·k6의 패치 매니페스트 진입점 |
| `edge-nginx` VM (`{{EDGE_IP}}`) | `22/tcp` | Inbound | VPN 경유 = SNAT 주소 `{{VPN_NAT_IP}}/32` (컨트롤 노드 `SSH_CLIENT`로 출발지 실측 후 제한) | `terraform_data.edge_config_apply` (`ufw`) + `sshd` 키 전용 | `terraform_data` 반영, `sync-endpoints.sh`, 운영 점검 |
| `edge-nginx` VM (`{{EDGE_IP}}`) | `9100/tcp` | Inbound | CKS 워커 노드 IP만(`/etc/patchstep/cks-node-ips.list` 연동) | `sync-endpoints.sh` + `terraform_data.edge_config_apply` (`ufw`) | Prometheus `node_exporter` 수집 |
| `edge-nginx` VM (`{{EDGE_IP}}`) | `30080/tcp`, `53/udp,tcp`, `123/udp`, `80·443/tcp`(apt) | Outbound (S4 이후) | CKS 노드 IP(`30080`), DNS, NTP, `apt` 보안 패치용 `80·443/tcp`만 허용(`default deny outgoing`). `ufw`는 도메인 단위 제한이 불가해 `80·443/tcp`는 목적지 전체를 허용하며, 이 잔존 위험은 S4 포스트모템에 기록한다 | `terraform_data.edge_config_apply` (`ufw`) + `/etc/patchstep/cks-node-ips.list` | S4 비정상 외부 통신 차단 + S5 `apt` 보안 패치 경로 보존 |
| CKS 노드 (`{{NODE_IP}}`) | `30080/tcp` | Inbound | `edge-nginx` VM IP 및 VPN 경유 접속(출발지는 SNAT 주소 `{{VPN_NAT_IP}}`) | NodePort / Shared 망 | Envoy Gateway(`Gateway/patchstep-gw`) 진입 |
| CKS 노드 (`{{NODE_IP}}`) | `30030`, `30090`, `30093` (+ `30443` 선택) | Inbound | VPN 경유 접속(출발지는 SNAT 주소 `{{VPN_NAT_IP}}`) | NodePort | Grafana·Prometheus·Alertmanager·(Argo CD UI) 운영 화면 |
| `patchstep` ns 파드 | `53`, `6379`, `3306` | Egress (S4 최초 적용) | `patchstep-egress-allow`: `default-deny` + `kube-dns`(53)·`Service/valkey`(6379); `patchstep-egress-db`: `db-mariadb` `/32`의 3306만 허용 | Calico `NetworkPolicy` 2분리 (미집행 시 워커 `iptables` OUTPUT) | S4 침해 파드 외부 송신 원천 차단(`argocd` ns 무영향), DB IP 변동 시 `sync-endpoints.sh` 즉시 추종·Argo CD 충돌 및 사설 IP Git 노출 방지 |
| `db-mariadb` VM | `3306/tcp`, `9100/tcp` | Inbound | 확인된 CKS 워커 노드 IP들만 (`sync-endpoints.sh` 갱신) | `ufw` | 매니페스트 원장 쿼리 및 메트릭 수집(외부 직접 접속 차단) |
| `db-mariadb` VM | `22/tcp` | Inbound | 본인 PC (VPN 경유 = SNAT 주소 `{{VPN_NAT_IP}}/32`) | `ufw` + `sshd` 키 전용 | 본인 PC 오프사이트 `backup.sh`/`restore.sh` 실행 |

#### 3) 주체별 접근 경로 분리

| 주체 | 네트워크 경계 | 허용 권한·경로 | 금지·격리 사항 |
|---|---|---|---|
| **운영자 (본인 PC)** | VPN `10.8.0.0/24` 연결 필수(VM에는 SNAT 주소 `{{VPN_NAT_IP}}`로 도착) | SSH 키 인증(`cloud@{{NODE_IP}}`, `ubuntu@{{EDGE_IP}}`), Terraform `plan`/`apply`, 관측 UI 조회, `backup.sh`/`restore.sh`, AIOps 수동 호출·조치 승인 | 자동 승인 금지, 비밀번호 SSH 로그인 금지 |
| **CI (GitHub Actions)** | VPN 외부 (공개 호스팅 러너) | `fmt`·`validate`·`tflint`·`trivy`·`conftest`·`gitleaks`·`sbom`, Docker 빌드·스캔·SHA 푸시 | VPN 내부 클러스터·VM 접근 및 `terraform apply` 절대 불가 |
| **CD (Argo CD)** | CKS `argocd` ns → 아웃바운드 HTTPS 443 | 공개 GitHub 저장소 풀 폴링(기본 약 3분, 배포 키 불필요)으로 `k8s/patchstep` 동기화 | VPN 인바운드 개방 없음; `patchstep` ns egress 정책 비적용으로 GitHub 통신 유지 |
| **AI 하네스 (개발·AIOps)** | 로컬 저장소 / S1·S4 진단 시 `aiops/` | 개발: Claude Code 검증·실행 + `scripts/agy-draft.py` 단방향 초안 위임(허용 목록·훅 이중 가드, 정적 검사 → 사람 `git diff` → 실행 → 커밋). 진단: `claude -p` 읽기 전용 `ServiceAccount/ai-reader`(2시간 만료) + `scripts/masked-logs.sh` + PromQL 조회 | 비밀 파일·`kubectl logs` 원문 읽기 거부, `apply`/변경 명령 직접 실행 금지(사람 재확인 후 실행) |

---

### 2-4. 자원 예산 (6/12 → 8/16)

P0 단계에서 Solid Cloud 콘솔의 실제 계정 한도(**인스턴스 8대 · 8 vCPU · 16 GiB**)와 초기 사용량 **`0 Used`**를 확인했다. 초기 배포는 **6 vCPU / 12 GiB**(인스턴스 4/8)로 시작해 S1 워커 1대 급정지 '개선 전' 상태를 계측한 뒤, S1 Terraform 변경(`worker_size 1 → 2` in-place apply)으로 **8 vCPU / 16 GiB**(인스턴스 5/8) 상시 운영 구성으로 전환하는 단계적 예산을 적용한다.

#### 1) 단계별 VM·클러스터 자원 예산

| 구성요소 | 스펙 | 초기 구성 (P1~P2 S1 전) | S1 후 상시 구성 (P2~P7) | 역할 및 비고 |
|---|---|---|---|---|
| CKS Control (`patchstep_cks`) | Medium (2 vCPU / 4 GiB) | 1대 (2 / 4) | 1대 (2 / 4) | 단일 컨트롤 플레인(`control_nodes_size = 1`) |
| CKS Worker (`patchstep_cks`) | Medium (2 vCPU / 4 GiB) | 1대 (2 / 4) | **2대 (4 / 8)** | 초기 최소 스택 → S1 `.tf` 커밋·in-place 확장으로 상시 이중화 |
| 앞단 Nginx VM (`edge-nginx`) | Small (1 vCPU / 2 GiB) | 1대 (1 / 2) | 1대 (1 / 2) | L1 응답 캐시·`stale` 폴백·`ufw`·`node_exporter` |
| MariaDB 원장 VM (`db-mariadb`) | Small (1 vCPU / 2 GiB) | 1대 (1 / 2) | 1대 (1 / 2) | 매니페스트 원장·`ufw` 3306·`node_exporter` |
| **합계** | **계정 한도: 8대 · 8 / 16** | **4대 · 6 vCPU / 12 GiB** | **5대 · 8 vCPU / 16 GiB** | **상시 잔여 여유 0 vCPU / 0 GiB** (증설 요청 없음) |

#### 2) 한도 여유 0 운영 규칙 및 노드별 메모리 배치

- **한도 여유 0 규칙**: S1 이후 잔여 자원이 `0 vCPU / 0 GiB`이므로 ① 임시 VM(예: S4 모의 수신용 VM)을 생성하지 않고 ② 모든 Terraform 리소스에 `create_before_destroy`를 쓰지 않으며 기본 `destroy → create` 순서를 유지한다. 삭제 반영 지연으로 쿼터 오류가 발생하면 `worker_size = 1`로 일시 축소해 재생성한 뒤 다시 `worker_size = 2`로 확장한다(`W14-lab p21` 절차).
- **구간별 메모리 배치**:
  - **워커 1대(4 GiB, P1~P2 초기)**: Envoy Gateway(~300 MiB) + `patchstep-api` 2파드(~256 MiB) + Valkey(~128 MiB) + 시스템 파드(~800 MiB) ≈ **~1.5 GiB**로 제한한다. `kube-prometheus-stack`과 `Argo CD`는 `worker_size 1 → 2` 전환 이후에 설치한다.
  - **`worker-1`(`role=core-ops`, 4 GiB, 정지 제외 노드)**: `kube-prometheus-stack`(requests 합계 약 650 MiB / limits 1.6 GiB, `retention: 2d`) + `Argo CD`(약 600~900 MiB) + `Valkey`(128 MiB) + `Envoy Proxy` 1파드(150 MiB) + `patchstep-api` 1파드(128 MiB) + `k6` Job(측정 시 일시 200 MiB) → 요청 합계 **약 1.8~2.5 GiB**.
  - **`worker-2`(`role=workload`, 4 GiB, S1 급정지 대상 노드)**: `Envoy Proxy` 1파드(150 MiB) + `patchstep-api` 1~3파드(128~384 MiB) + `metrics-server`(64 MiB) → 요청 합계 **약 0.8~1.2 GiB**.
- **메모리 부족 시 3단계 대안**: 워커 메모리 사용률 > 85% 또는 OOMKill/Pending 발생 시 ① **Argo CD `core` 경량 설치**(`server`/`dex`/`notifications` 비활성, 약 300~500 MiB 절감) → ② **관측·부하 축소**(Prometheus `retention: 1d`·scrape `30s`, Grafana limits `256Mi`, k6 외부 실행) → ③ **Argo CD 제외 및 Helm 수동 전환**(비상 절차) 순으로 대응한다.

#### 3) 시나리오 변수 전이 순서 (단방향·되돌림 없음)

| 단계 | 상태 전이 | 주요 변수·경로 |
|---|---|---|
| P1 ~ P2 S1-1 전 | 초기 배포 (6/12) | `worker_size=1`, `cache=false`, `stale=false`, `--mode=s1-pin` |
| P2 S1-1 후 | 워커 이중화 (8/16) | `worker_size=2` (`.tf` 커밋·in-place apply), `--mode=s1-pin` → `--mode=workers` |
| P4-상 S2 전 | 부하 병목 확인 | 초기 `cache=false`·`stale=false` 유지, Valkey 우회, `replicas=2` 고정 |
| P4-상 S2 후 | 이중 캐시·HPA 적용 | `cache=true`, Valkey ON, HPA 2~4 |
| P4-상 S1-2 후·S1-3 | 장애 폴백·DB 복구 | `cache=true` 유지(워밍), `stale=true`, `upstream` 1/5s, 5분 PC 백업 |
| P4-하 S4 후 | 송신 통제·격리 | `egress_lockdown=true` + Calico egress 2정책 최초 적용 |
| P4-하 S5 후 = P5 최종 | 보안 패치·최종 재현 | `security_patch_enabled=true` (최종 코드 전체 `destroy → apply` 검증) |

---

### 2-5. 되돌리기 비싼 결정 8개 — 대안 비교

구축 이후 변경 시 아키텍처·Terraform 모듈·운영 절차를 크게 고쳐야 하는 8개 핵심 결정과 P0에서 확정된 버전·환경 사실을 근거로 대안을 비교한다.

| 결정 | 선택 | 대안 | 선택 이유 | 되돌리기 비용 |
|---|---|---|---|---|
| **1. 클라우드** | **DKU Solid Cloud 단독** (무료, 실제 한도 8/16) | AWS / GCP / NCP 관리형 클라우드 | 과금 0원으로 전체 구축·재생성 가능. 관리형 LB 미제공·8/16 한도 제약이 아키텍처 대안 비교와 SPOF 보완 설계의 실전 근거가 됨 | **매우 높음** (provider·네트워크·VM·CKS 전면 재작성) |
| **2. 워크로드 경로** | **경로 H** (앞단 Nginx VM + CKS + MariaDB VM) | 경로 V(VM 전용), 경로 K(CKS + DB VM) | 1~7주차 핵심 요소인 VM `ufw`·Nginx L1 캐시/`stale`과 Kubernetes HPA·PDB·Gateway API·GitOps를 단일 서비스에서 모두 실증 가능 | **매우 높음** (아키텍처·Terraform 모듈·시나리오 전면 변경) |
| **3. 인그레스·게이트웨이** | **Gateway API + Envoy Gateway `v1.8.6`** (NodePort `30080`) | `ingress-nginx`, Traefik, NGINX Gateway Fabric | **`ingress-nginx`는 2026-03 은퇴**. Gateway API 표준(`HTTPRoute`)과 `EnvoyProxy` CRD로 replicas 2 노드 분산 제어가 명확하며 K8s `v1.32.5` 호환 확인. **단, v1.8 계열 EOL(2026-11-08) 경과는 잔존 위험으로 명시**하며 상용 전환 시 K8s 업그레이드와 함께 최신 지원 마이너로 이행 필요 | **중~높음** (CRD·라우팅 매니페스트·Nginx upstream 포트 교체) |
| **4. DB 위치·엔진** | **별도 Solid Cloud VM + MariaDB** | CKS StatefulSet + PVC, PostgreSQL + CNPG | CKS StorageClass/CSI 제공 여부가 불확실하고, 강의(`W14-lab`)의 MariaDB Terraform·`backup.sh`·`restore.sh` 패턴을 직접 재사용해 RPO/RTO 검증 신뢰도를 높일 수 있음 | **높음** (스키마·드라이버·백업/복원 스크립트·Terraform 모듈 재작성) |
| **5. 백업 저장소** | **본인 PC 오프사이트 사본 (`~/dr-backup`)** (3-2-1 원칙) | Solid Cloud S3, 클러스터 내 SeaweedFS / MinIO | **P0 콘솔 확인 결과 Solid Cloud에 S3 호환 오브젝트 스토리지 풀이 없어(Buckets 메뉴만 존재) 본인 PC `~/dr-backup` 유지로 확정**. 8/16 여유 0으로 별도 백업 VM 불가, MinIO 커뮤니티판은 2025-10 소스 전용·유지보수 모드 전환 | **중** (백업·복원 스크립트 업로드/다운로드 대상 교체) |
| **6. CI/CD** | **GitHub Actions (CI) + Argo CD 차트 `10.2.2`(앱 `v3.4.6`) 풀 방식 GitOps (CD)** | GitHub Actions self-hosted runner(VPN 내), 수동 `helm upgrade` | GitHub 클라우드 러너는 VPN 내부망에 도달 불가(`W12-theory`). Argo CD 풀 폴링은 VPN 인바운드 개방과 배포 키 없이 공개 저장소를 동기화하며 선언적 감사 추적 제공(비상 시 수동 Helm 전환 가능). 관측 스택은 `kube-prometheus-stack` 차트 `94.6.0`, `metrics-server` 차트 `3.13.1` 고정 | **중** (GitOps Application 제거 후 수동 Helm 절차로 전환) |
| **7. 캐시 엔진** | **Valkey** (BSD-3-Clause) | Redis 8 (다중 라이선스) | **Redis 8(2025-05)부터 RSALv2 / SSPLv1 / AGPLv3 중 택1로 다시 오픈소스가 됐으나**, Valkey는 **BSD-3-Clause의 라이선스 단순함**과 **주요 프로토콜·명령·클라이언트 호환**(강의 W5 Redis 패턴 그대로 적용)을 근거로 채택 | **낮음** (컨테이너 이미지·Helm 차트만 교체) |
| **8. Helm 버전** | **Helm 3 (`v3.22.0` 고정)** | Helm 4 | 강의(`W12-lab p2`)가 3.x 명령과 차트로 검증했고 보안 지원이 2027-02-10까지 유효해, Helm 4 전환에 따른 기존 차트 호환 위험을 회피 | **낮음** (CLI 바이너리 교체) |

---

### 2-6. 전 구성요소 SPOF 분석

모든 데이터 플레인·제어면 구성요소를 빠짐없이 점검했다. 계정 한도(8 vCPU / 16 GiB, 여유 0) 때문에 제거할 수 없는 **잔존 SPOF 3개(`control-1`, `edge-nginx`, `db-mariadb`)**와 **제어면 SPOF(`kube-prometheus-stack`·`Argo CD`)**는 숨기지 않고 남는 위험과 보완책을 명시한다.

| 구성요소 | SPOF 여부 | 제거 방법 | 남는 위험·보완책 |
|---|---|---|---|
| `Deployment/patchstep-api` | **아니오 (제거됨)** | replicas 2 이상 + `topologySpreadConstraints`(노드 분산) + `PDB/patchstep-api-pdb`(`minAvailable: 1`) + `HPA/patchstep-api-hpa`(2~4) | 동시 2노드 장애 시 중단(워커 2대 한계) → Terraform 재생성으로 복구 |
| `Deployment/envoy-patchstep-gw` (Envoy Proxy) | **아니오 (제거됨)** | `EnvoyProxy` CRD로 replicas 2 + 노드 분산(`worker-1`, `worker-2` 각 1개 배치, 롤링 중 쏠림 방지 `matchLabelKeys: [pod-template-hash]`) | 동시 2노드 장애 시 중단 → NodePort 다중 경로 및 Terraform 재생성 |
| **CKS 워커 노드** | **초기 예 → S1 후 아니오 (제거됨)** | S1 Terraform `.tf` 코드 변경(`worker_size 1 → 2` in-place apply)으로 워커 노드 이중화 | **실측(5-2):** 워커 1대 급정지 시 첫 실패부터 NotReady 판정까지 46.2초간 일부 요청 실패(27건 중 18건) 후 자동 우회 — 개선 전(워커 1대) 전체 중단 246.5초 대비 −81% → 남은 46초는 S1-3 Nginx `stale` 폴백으로 줄이고, 5분 축출 전 VM 복구 |
| **CKS 컨트롤 플레인 (`control-1`)** | **예 (잔존 SPOF)** | 한도 8/16 여유 0 및 CKS 단일 컨트롤 플레인(`control_nodes_size = 1`) 제약으로 다중화 불가 | 정지 시 API 서버·스케줄러·신규 배포·Argo CD 동기화 중단(기존 실행 파드 데이터 플레인은 일시 유지) → Git 선언적 단일 출처 유지 + Terraform 재생성 |
| **앞단 Nginx VM (`edge-nginx`)** | **예 (잔존 SPOF)** | 한도 8/16 여유 0으로 2대 Keepalived VRRP 이중화 불가 | VM 장애 시 런처 진입점 전체 중단 → 스테이트리스 `cloud-init.tftpl` + `terraform_data.edge_config_apply`로 빠른 재생성(예상 약 1~2분, 미측정) + 비상 시 VPN 내부 NodePort(`http://{{NODE_IP}}:30080`) 직접 우회 절차 문서화 |
| **MariaDB 원장 VM (`db-mariadb`)** | **예 (잔존 SPOF)** | 한도 8/16 여유 0으로 Primary-Replica 이중화 불가 | VM 소실 시 매니페스트 쓰기 중단 및 마지막 백업 이후 데이터 손실 위험 → 본인 PC 5분 주기 오프사이트 `backup.sh` + `restore.sh` + `expunge = true` 재생성 + `Endpoints/mariadb` 즉시 갱신(목표 RPO ≤ 5분, RTO ≤ 10분) + S2에서 켠 Nginx 캐시와 S1에서 켠 `stale`이 DB 소실 시 읽기를 일시 방어 |
| `Deployment/valkey` (L2 캐시) | **부분 (성능 저하, 서비스 중단 아님)** | `worker-1` 배치 + Deployment 셀프 힐링 + 앱 Cache-Aside 500 ms 타임아웃 후 MariaDB 자동 폴백 | Valkey 재기동 수 초간 원본 DB 조회 부하 일시 증가 → 앞단 Nginx L1 캐시(15초)가 반복 요청을 1차 흡수 |
| `kube-prometheus-stack` · `Argo CD` | **예 (제어면 SPOF, 요청 경로 비영향)** | `worker-1`(`role=core-ops`) 배치 + Helm values·Git 선언적 재설치 | 장애 시 메트릭 알림·자동 동기화가 일시 지연되나 런처 API 요청 경로 자체는 정상 응답 → 복구 후 Git 풀 폴링으로 클러스터 상태 자동 일치 |

---

## 3. 워크플로우 (요청 처리·배포·시나리오 대응)

### 3-1. 요청 처리 흐름

게임 런처의 `GET /api/v1/manifest` 요청은 앞단 `edge-nginx` L1 캐시(TTL 15초)에서 1차 응답하며, 미스 시 Envoy Gateway(`Gateway/patchstep-gw`, NodePort `30080`)와 `HTTPRoute/patchstep-route`를 거쳐 `Deployment/patchstep-api`로 전달된다. 백엔드 일시 장애 시에는 `edge-nginx`의 `stale` 폴백이 즉시 방어하고, 정상 경로에서는 `Deployment/valkey` L2 캐시(TTL 30초, 500 ms 타임아웃)를 먼저 조회한 뒤 미스·폴백 시에만 `db-mariadb` 원장을 읽어 원본 부하를 최소화한다.

```mermaid
sequenceDiagram
  autonumber
  participant Launcher as 게임 런처 (VPN)
  participant Edge as edge-nginx VM (L1 캐시 15s)
  participant GW as Gateway/patchstep-gw (Envoy NodePort 30080)
  participant API as Deployment/patchstep-api (replicas 2~4)
  participant Cache as Deployment/valkey (L2 캐시 30s)
  participant SvcDB as Service/mariadb (selector 없음, Endpoints/mariadb)
  participant DB as db-mariadb VM (MariaDB 원장)

  Launcher->>Edge: GET /api/v1/manifest
  alt L1 캐시 HIT (TTL 15초 이내)
    Edge-->>Launcher: 200 OK (X-Cache-Status: HIT)
  else L1 캐시 MISS 또는 만료
    Edge->>GW: HTTP 전달 (upstream passive health check)
    alt 백엔드 장애·타임아웃 (S1 stale 활성 시)
      Edge-->>Launcher: 200 OK (X-Cache-Status: STALE 폴백)
    else 정상 전달
      GW->>API: HTTPRoute/patchstep-route → Service/patchstep-api:8000
      API->>Cache: GET manifest:latest (500ms 타임아웃)
      alt L2 캐시 HIT
        Cache-->>API: JSON 반환
      else L2 캐시 MISS 또는 Valkey 일시 장애(폴백)
        API->>SvcDB: SELECT patch_version, sha256_hash FROM patchstep.manifests (mariadb:3306)
        SvcDB->>DB: TCP 3306 전달 (Endpoints = DB VM IP, sync-endpoints.sh 갱신)
        DB-->>API: 원장 행 반환
        API-->>Cache: SETEX manifest:latest 30s (가능 시)
      end
      API-->>GW: 200 OK (cache_source: valkey/db 응답 앱 필드 · /metrics 히트 카운터 갱신)
      GW-->>Edge: 200 OK
      Edge-->>Launcher: 200 OK (X-Cache-Status: MISS/HIT, L1 캐시 저장 15s)
    end
  end
```

---

### 3-2. 배포 흐름

코드와 매니페스트 변경은 로컬 `gitleaks` pre-commit 검사 후 공개 GitHub 저장소에 push되며, GitHub Actions CI가 정적 분석·Policy as Code·시크릿·SBOM 게이트를 자동 검증한다. 인프라 변경은 VPN 내부의 본인 PC에서 `terraform plan` 출력 확인과 사람 승인을 거쳐 `terraform apply`·`sync-endpoints.sh`로 반영하고, 애플리케이션 변경은 Trivy `0.76.1` 스캔을 통과한 커밋 SHA 이미지를 Docker Hub에 푸시한 뒤 `k8s/patchstep/values.yaml` 태그 커밋을 Argo CD가 아웃바운드 HTTPS 폴링으로 자동 롤링 배포한다.

```mermaid
flowchart LR
  Dev["개발자(diff 확인·승인) + Claude Code (검증·실행)\n+ Gemini agy-draft.py (호출만 자동·초안)"]
  Pre["gitleaks pre-commit + .gitignore"]
  Git["공개 GitHub 저장소 (push)"]
  CI["GitHub Actions CI\n(fmt · validate · tflint · trivy · conftest · gitleaks · sbom)"]
  Plan["본인 PC (VPN)\nterraform plan 출력 확인"]
  Approve["사람 승인 (자동 승인 금지)"]
  Apply["terraform apply + sync-endpoints.sh\n(CKS · edge-nginx · db-mariadb)"]
  Img["Docker 빌드 (멀티스테이지·비루트)\nTrivy 0.76.1 tar 스캔 → Docker Hub (SHA 태그)"]
  TagCommit["Git 매니페스트 태그 커밋\n(k8s/patchstep/values.yaml)"]
  Argo["Argo CD Pull 폴링 (기본 약 3분)\n배포 키 없이 동기화"]
  Rollout["Deployment/patchstep-api\n롤링 업데이트 · readinessProbe"]

  Dev --> Pre --> Git --> CI
  CI -->|"IaC 게이트 통과"| Plan --> Approve --> Apply
  CI -->|"이미지·SBOM 게이트 통과"| Img --> TagCommit --> Git
  Git -->|"HTTPS 443 Pull"| Argo --> Rollout
```

---

### 3-3. 시나리오 대응 흐름

운영 이상은 Prometheus 알림(`PatchstepMariaDBHostDown`, `PatchstepEgressSpike`), Alertmanager, 1초 주기 `curl` 감시, `trivy sbom` 스캔으로 감지하고 `mark.sh`로 UTC 시각을 기록한다. 감지된 사건은 S1(장애)·S2(트래픽 폭주)·S4(비정상 외부 송신·시크릿 유출)·S5(긴급 취약점) 분기별 런북과 AI 진단(S1·S4 읽기 전용 `claude -p`)을 거쳐 반드시 사람의 명령 재확인·`plan` 승인 후 `apply`하고, 전후 수치 검증과 비난 없는 포스트모템 작성으로 마무리한다.

```mermaid
flowchart TD
  Detect["감지: Prometheus 알림 · Alertmanager · curl 감시 · trivy sbom · mark.sh 감지"]
  Branch{"시나리오 유형 분기"}

  S1["S1 장애\n1) worker_size 1→2 (.tf 커밋·in-place apply, s1-pin 측정 후 복원)\n2) S2 후 캐시 ON에서 Nginx upstream·stale apply (3분 비교)\n3) DB 소실 PatchstepMariaDBHostDown → claude -p AI 진단(1회, ≤2분) + apply·restore.sh·Endpoints 갱신"]
  S2["S2 성장 (10배 폭주 · P4-상 선행)\n1) 초기 캐시 OFF 그대로(Valkey 우회·replicas 2) k6 병목 특정\n2) Terraform Nginx 캐시 ON apply (terraform_data)\n3) Valkey L2 + HPA(2~4) 확장"]
  S4["S4 보안 사고\n1) 차단 전 증거 보존(PC 저장, W14-theory p7) + 알림 직후 claude -p AI 진단 병렬 실행(≤3분 상한)\n2) 1차 차단(AI 대기 없음): Calico NetworkPolicy(또는 iptables) + Terraform Nginx ufw apply\n3) AI 제안 대조(초과·한도 시 런북)·사람 재확인 → 더미 Secret 로테이션 + Argo CD 재배포"]
  S5["S5 긴급 취약점\n1) CycloneDX SBOM 역추적(≤30초) + Trivy 0.76.1\n2) 패치 이미지 SHA 푸시 → Argo CD 풀 동기화\n3) Terraform Nginx server_tokens off·보안 패치 apply + VM CVE 0건 확인"]

  Human["사람 명령 재확인 · plan 확인·승인 후 apply"]
  Verify["전후 수치 비교 (mark.sh 타임라인 · AI 적중률 · PromQL · k6 · Trivy)"]
  PM["포스트모템 작성 (TEMPLATE.md · 5 Whys · 트리거/잠재/증폭 요인) + 오진 시 ai-log.md"]

  Detect --> Branch
  Branch --> S1 --> Human
  Branch --> S2 --> Human
  Branch --> S4 --> Human
  Branch --> S5 --> Human
  Human --> Verify --> PM
```

---

## 4. Terraform 구현·미지원 예외·정적 분석·Conftest

### 4-1. 코드 구조와 리소스

패치스텝의 인프라 계층(CKS 클러스터, 앞단 `edge-nginx` VM, 원장 `db-mariadb` VM)은 Apache CloudStack 공식 프로바이더 `cloudstack/cloudstack ~> 0.5.0`(설치 버전 `0.5.0`, `.terraform.lock.hcl` 커밋)으로 선언한다. Terraform 버전 제약은 루트(`terraform/provider.tf`)와 3개 하위 모듈(`cks`·`edge-nginx`·`db-mariadb`) 모두 `>= 1.17.0, < 2.0.0`(실행 환경 `v1.17.1`)으로 동일하게 고정했다. 계정 한도(8 vCPU / 16 GiB)의 상시 잔여 여유가 0이므로 모든 리소스에 `create_before_destroy`를 쓰지 않으며, Conftest가 plan에서 오퍼링 이름을 직접 검증할 수 있도록 `"Small"`·`"Medium"` 문자열을 그대로 전달한다.

```text
terraform/
├─ .terraform.lock.hcl         # cloudstack/cloudstack 0.5.0 버전 잠금 (커밋)
├─ .tflint.hcl                 # TFLint 0.66.0 내장 terraform 규칙 설정
├─ provider.tf                 # required_version >= 1.17.0, < 2.0.0 · cloudstack ~> 0.5.0
├─ variables.tf                # 루트 입력 변수 (민감 · 필수 CIDR · 시나리오 제어)
├─ main.tf                     # data 2종 및 cks · edge_nginx · db_mariadb 모듈 호출
├─ outputs.tf                  # IP · 클러스터 정보 · 워커 수 · 후속 연동 절차 출력
├─ terraform.tfvars.example    # 예시 값만 커밋 (실제 terraform.tfvars는 .gitignore)
├─ modules/
│  ├─ cks/                     # main.tf · variables.tf · outputs.tf (키페어 · CKS)
│  ├─ edge-nginx/              # main.tf · variables.tf · outputs.tf
│  │  └─ templates/            # cloud-init.tftpl · nginx-http.conf.tftpl · nginx-site.conf.tftpl
│  └─ db-mariadb/              # main.tf · variables.tf · outputs.tf
│     └─ templates/            # cloud-init.tftpl
└─ policies/
   ├─ patchstep.rego           # Conftest (OPA/Rego v1) 정책 3규칙
   ├─ patchstep_test.rego      # Rego 단위 시험 11건 (conftest verify)
   └─ fixtures/                # sample-pass.json · sample-fail-{open-cidr,quota,offering,hygiene}.json
```

**리소스·데이터 소스 목록 (코드 1:1 매핑)**

| Terraform 주소 | 종류 | 핵심 속성 | 역할 |
|---|---|---|---|
| `data.cloudstack_zone.dku` | `data` (`cloudstack_zone`) | `filter { name = "name", value = var.zone_name }` (`"DKU"`) | Solid Cloud 배치 존 조회 |
| `data.cloudstack_template.ubuntu` | `data` (`cloudstack_template`) | `template_filter = "featured"`, `filter { name = "name", value = "^Ubuntu_24.04$" }` | VM 2대용 Ubuntu 24.04 템플릿 ID 조회 |
| `module.cks.cloudstack_ssh_keypair.patchstep` | `resource` (`cloudstack_ssh_keypair`) | `name = "k8s-${var.name_suffix}-key"`(접두사 `k8s-`), `public_key` | CKS 노드·VM 2대 공용 SSH 키페어 등록 |
| `module.cks.cloudstack_kubernetes_cluster.patchstep_cks` | `resource` (`cloudstack_kubernetes_cluster`) | `name = "k8s-${var.name_suffix}"`(접두사 `k8s-`), `kubernetes_version = "Kubernetes_1.32.5_with_Calico"`, `service_offering = "Medium"`(2 vCPU / 4 GiB), `size = var.worker_size`(초기 `1`), `control_nodes_size = 1`, `noderootdisksize = 20` | Calico 포함 CKS 클러스터(컨트롤 1 + 워커 1→2) |
| `module.edge_nginx.cloudstack_instance.vm` | `resource` (`cloudstack_instance`) | `name = "edge-nginx-${var.name_suffix}"`(접두사 `edge-nginx-`), `service_offering = "Small"`(1 vCPU / 2 GiB), `root_disk_size = 20`, `expunge = true`, `ignore_changes = [user_data]` | 앞단 Nginx 엣지 캐시 VM(초기 부트스트랩 전용 `user_data`) |
| `module.edge_nginx.terraform_data.edge_config_apply` | `resource` (`terraform_data`) | `triggers_replace = [sha256(local.edge_rendered_config), cloudstack_instance.vm.id]`, `precondition(!stale_enabled \|\| cache_enabled)`, `input`(비민감 CIDR·플래그·해시), SSH `file` + `remote-exec` | `edge-nginx` Nginx·`ufw`·보안 패치 단일 반영 경로 |
| `module.db_mariadb.cloudstack_instance.vm` | `resource` (`cloudstack_instance`) | `name = "db-mariadb-${var.name_suffix}"`(접두사 `db-mariadb-`), `service_offering = "Small"`(1 vCPU / 2 GiB), `root_disk_size = 20`, `expunge = true`, `ignore_changes = [user_data]` | MariaDB 매니페스트 원장 VM(앱 계정·`ufw`·백업/복원 래퍼 초기화) |
| `module.db_mariadb.terraform_data.db_firewall_policy` | `resource` (`terraform_data`) | `input = { allowed_ssh_cidrs, allowed_db_cidrs, instance_name }` | 정제된 plan JSON에서 Conftest `deny_open_cidr`가 DB 허용 CIDR을 검사하도록 비민감 기록 유지 |

---

### 4-2. 변수·출력·비밀 처리

민감 변수 4개(`api_key`·`secret_key`·`db_app_password`·`ssh_private_key_path`)는 `sensitive = true`로 선언하고, 실제 값은 `.gitignore` 대상인 로컬 `terraform.tfvars`에 사용자가 별도 에디터로 직접 입력한다(AI 대화·명령줄 평문 전달·Git 커밋 금지). 저장소에는 자리표시자만 담은 `terraform/terraform.tfvars.example`만 커밋한다.

`admin_cidrs`와 `http_allowed_cidrs`는 **기본값 없는 필수 변수**로 두며 `0.0.0.0/0`·`::/0` 금지 검증을 강제한다. 초안에서는 `["10.8.0.0/24"]`를 기본값으로 두었으나 P1 1차 배포에서 VPN 서버가 클라이언트 주소를 공유망 내 단일 주소로 SNAT하는 사실이 확인되어(4-7 참조), 잘못된 기본값을 제거하고 실측 SNAT 주소 `/32`(`["{{VPN_NAT_IP}}/32"]`)를 로컬 `terraform.tfvars`에 명시하도록 바꿨다.

- **`worker_size` 코드 커밋 관리**: `worker_size`는 `terraform.tfvars`나 일회성 `-var`가 아니라 `terraform/variables.tf`의 기본값을 `1 → 2`로 바꾸는 `.tf` 커밋으로만 변경한다(S1 단계 적용, `W14-lab p8`). `terraform.tfvars`는 커밋하지 않으므로 거기에 두거나 `-var`에 의존하면 이후 시나리오 `apply`에서 워커가 조용히 1대로 되돌아갈 위험이 있기 때문이다.
- **DB VM `lifecycle { ignore_changes = [user_data] }`**: `db-mariadb`의 `user_data`에는 `db_app_password` 초기화 구문이 들어 있다. `ignore_changes`로 묶어 두어야 S4 비밀번호 로테이션으로 `terraform.tfvars`의 비밀번호를 바꿀 때 운영 중인 DB VM이 갱신·재시작되지 않으며, 새 비밀번호는 S1 DB 소실 복구나 P5 전체 재생성 시 새 VM에만 반영된다. 실제 `terraform plan` 출력에서도 `db_app_password`의 민감 속성이 전파되어 DB `user_data`가 `(sensitive value)`로 가려짐을 확인했다(`evidence/P1-iac-gates.txt` 2-5절).

**루트 입력 변수 목록 (`terraform/variables.tf`)**

| 이름 | 민감 | 기본값 | 검증 | 비고 |
|---|---|---|---|---|
| `api_url` | 아니오 | `"https://dku.kloud.zone/client/api"` | 없음 | CloudStack API 엔드포인트 |
| `api_key` | **예** | 없음 (필수) | 없음 | 로컬 `terraform.tfvars` 전용 |
| `secret_key` | **예** | 없음 (필수) | 없음 | 로컬 `terraform.tfvars` 전용 |
| `zone_name` | 아니오 | `"DKU"` | 없음 | 배치 존 이름 |
| `shared_network_id` | 아니오 | 없음 (필수) | 공백 제외 비어 있지 않음 | 콘솔 Networks에서 확인 후 로컬 `tfvars` 입력 |
| `kubernetes_version_name` | 아니오 | `"Kubernetes_1.32.5_with_Calico"` | 없음 | CKS 버전명 |
| `node_root_disk_gb` | 아니오 | `20` | 없음 | CKS 노드 루트 디스크(GB) |
| `name_suffix` | 아니오 | `"patchstep"` | `^[a-z0-9-]{3,20}$` | 리소스 접미사(학번 금지) |
| `ssh_public_key_path` | 아니오 | `"~/.ssh/id_ed25519.pub"` | `fileexists(pathexpand(...))` | CKS·VM 공용 SSH 공개키 경로 |
| `ssh_private_key_path` | **예** | `"~/.ssh/id_ed25519"` | 없음 | `edge-nginx` provisioner 전용(`file(pathexpand())` 참조) |
| `worker_size` | 아니오 | `1` | `1` 또는 `2`만 허용 | 계정 한도 8/16 보호, S1에서 `.tf` 기본값 `2`로 커밋 |
| `admin_cidrs` | 아니오 | **없음 (필수)** | 1개 이상 유효 CIDR, `0.0.0.0/0`·`::/0` 금지 | SSH 22/tcp 허용 출발지(`["{{VPN_NAT_IP}}/32"]`, 4-7 참조) |
| `http_allowed_cidrs` | 아니오 | **없음 (필수)** | 유효 CIDR, `0.0.0.0/0`·`::/0` 금지 | HTTP 80/tcp 허용 출발지(`["{{VPN_NAT_IP}}/32"]`, 4-7 참조) |
| `db_static_cidrs` | 아니오 | `[]` | 유효 CIDR, `0.0.0.0/0`·`::/0` 금지 | CKS 워커 외 DB 3306·9100 정적 허용(평소 비움) |
| `upstream_max_fails` | 아니오 | `3` | 0 이상 정수 | Nginx upstream 연속 실패 허용 횟수 |
| `upstream_fail_timeout` | 아니오 | `"30s"` | `^[0-9]+s$` | Nginx upstream 실패 차단 시간 |
| `cache_enabled` | 아니오 | `false` | 없음 | L1 응답 캐시 ON/OFF (S2에서 `true`) |
| `stale_enabled` | 아니오 | `false` | `edge_config_apply` `precondition`: `cache_enabled=true` 필수 | `stale` 폴백 ON/OFF (S1 후속에서 `true`) |
| `egress_lockdown` | 아니오 | `false` | 없음 | `edge-nginx` `ufw` 아웃바운드 기본 차단 (S4에서 `true`) |
| `security_patch_enabled` | 아니오 | `false` | 없음 | `server_tokens off`·보안 패치 업그레이드 (S5에서 `true`) |
| `db_app_password` | **예** | 없음 (필수) | `^[A-Za-z0-9_.@%+=-]{16,64}$` | MariaDB `patchstep_app` 비밀번호, 로컬 `tfvars` 전용 |

**루트 출력 목록 (`terraform/outputs.tf`)**

| 출력 이름 | 참조 값 | 역할·활용 |
|---|---|---|
| `edge_nginx_ip` | `module.edge_nginx.ip_address` | 앞단 Nginx VM 사설 IP (`scripts/sync-endpoints.sh` 자동 조회) |
| `db_mariadb_ip` | `module.db_mariadb.ip_address` | MariaDB 원장 VM 사설 IP (`sync-endpoints.sh`·백업/복원 스크립트 조회) |
| `cks_cluster_name` | `module.cks.cluster_name` | 생성된 CKS 클러스터 이름(`k8s-patchstep`) |
| `cks_cluster_id` | `module.cks.cluster_id` | 생성된 CKS 클러스터 ID |
| `worker_size` | `var.worker_size` | 현재 구성된 CKS 워커 노드 수 |
| `next_steps` | 안내 문자열 | 컨트롤 노드 IP 확인, `~/.kube/patchstep.config` 복사, `sync-endpoints.sh --mode=workers`, `/nginx-health` 확인 4단계 안내 |

---

### 4-3. `edge-nginx` 단일 반영 경로와 `terraform_data` provisioner 트레이드오프

`module.edge_nginx.cloudstack_instance.vm`은 `lifecycle { ignore_changes = [user_data] }`로 고정해 최초 부트스트랩(`nginx`·`ufw`·`prometheus-node-exporter`·SSH 하드닝)에만 `user_data`를 사용한다. 이후 P1 초기 적용, P4 시나리오 변수 변경, P5 전체 재생성에서 Nginx 설정·`ufw` 규칙·보안 패치를 반영할 때는 모두 같은 모듈의 `terraform_data.edge_config_apply` 단일 경로를 탄다. 이 리소스는 `triggers_replace = [sha256(local.edge_rendered_config), cloudstack_instance.vm.id]`로 설정 해시나 인스턴스 ID가 바뀔 때만 SSH `file` provisioner로 4개 설정 파일(`nginx-http.conf`, `nginx-site.conf`, `patchstep.env`, `ufw-base.rules`)을 `/home/ubuntu/patchstep-staging`에 올리고, `remote-exec`로 root 소유 검증 래퍼를 호출한다.

최소 권한과 TOCTOU(검사 시점과 사용 시점 간 경합) 완화를 위해 `ubuntu` 계정의 `sudoers`는 4개 명령(`/usr/local/sbin/patchstep-edge-apply`, `/usr/local/sbin/patchstep-edge-collect`, `/usr/sbin/nginx -T`, `/usr/sbin/ufw status verbose`)만 `NOPASSWD`로 허용한다(`terraform/modules/edge-nginx/templates/cloud-init.tftpl` 15~19줄). root 소유 검증 래퍼 `/usr/local/sbin/patchstep-edge-apply`는 허용된 파일 이름 6종만 처리하며, 심볼릭 링크를 거부한 뒤 `runuser -u ubuntu -- cat -- "$STAGING/$n" > "$SAFE_DIR/$n"`으로 `ubuntu` 권한에서 읽어 root 전용 임시 폴더(`mktemp -d`)로 복사한 다음에만 검증·설치한다. 따라서 검사 직후 스테이징 파일을 심볼릭 링크로 바꿔치기해 root 전용 파일을 복사시키는 TOCTOU 위험을 줄인다.

**단일 반영 경로 실측 결과 (`evidence/P0-preflight.txt` 13-4절, `-var upstream_max_fails=4` 적용 및 원복)**

| 측정 항목 | 변경 전 | 적용 후 (`upstream_max_fails=4`) | 원복 후 (`upstream_max_fails=3`) | 판정 |
|---|---|---|---|---|
| `terraform plan` 변경 범위 | — | `1 add, 0 change, 1 destroy` (`edge_config_apply`만 교체, `cloudstack_instance` 변경 **0건**) | `1 add, 0 change, 1 destroy` (`edge_config_apply`만 교체) | VM 재생성 없음 |
| `boot_id` | `306b329a-c036-4d58-8a37-d48fccc5b662` | `306b329a-c036-4d58-8a37-d48fccc5b662` | `306b329a-…` (동일) | 재부팅 없음 |
| `uptime -s` | `2026-12-10 07:42:52` (up 6 min) | `2026-12-10 07:42:52` (up 8 min) | 연속 유지 | 기동 연속 |
| `EDGE_IP` SHA-256 앞 16자 | `dc6d0d0a95f4c3e1` | `dc6d0d0a95f4c3e1` | 불변 | 사설 IP 불변 |
| `nginx -T` upstream | `max_fails=3 fail_timeout=30s` | `max_fails=4` 반영 | `max_fails=3 fail_timeout=30s` | 설정 정확 반영 |
| `nginx -T` SHA-256 | `2a0ac0be…` | `1a104a94…` | `2a0ac0be…` (시험 전과 동일) | 동일 입력 → 동일 렌더링 |
| `ufw status verbose` | 22·80 ← `{{VPN_NAT_IP}}`, 9100 ← 워커 | 동일(`sync-endpoints.sh` 워커 규칙 유지) | 동일 유지 | 동적 규칙 보존 |
| `/nginx-health` | `ok` | HTTP `200` | HTTP `200` | 정상 응답 |
| `apply` 소요 시간 | — | **4.3초** (목표 ≤ 30초 충족) | **8.6초** (목표 ≤ 30초 충족) | 목표 이내 |
| 원복 후 drift 점검 | — | — | `terraform plan -detailed-exitcode` → **0** (No changes) | 코드·상태 일치 |

**`terraform_data` provisioner 트레이드오프**

| 장점 | 단점·위험 | 완화책 |
|---|---|---|
| CloudStack provider가 지원하지 않는 VM 내부 설정(Nginx·`ufw`·보안 패치)을 VM 재생성·재부팅 없이 선언적으로 반영(시험 조건 4.3초/8.6초, IP 불변) | `apply`가 SSH 네트워크 도달성과 로컬 개인키(`var.ssh_private_key_path`)에 의존함(4-7의 P1 1차 `apply` SSH `i/o timeout` 실패 사례) | `cloud-init status --wait` 선행 대기, 컨트롤 노드 SSH로 VPN SNAT 출발지 사전 확인, 개인키 경로만 `terraform.tfvars`로 분리 |
| 같은 변수 입력이면 같은 설정 렌더링을 재현(원복 뒤 `nginx -T` 해시 `2a0ac0be…` 일치)하고, `plan` 단계에서 변경 변수와 설정 해시가 사전에 드러남 | VM 내부에서 사람이 손으로 수정한 변경은 Terraform이 drift로 감지하지 못함 | VM 내부 수동 편집 금지 운영 규칙 적용; 래퍼가 실행마다 `nginx -T` 해시와 `ufw status verbose`를 출력해 변경 증거로 보존 |
| 별도 구성 관리 도구(Ansible 등) 없이 단일 Terraform 흐름과 Conftest(`input.*_cidrs`)로 시나리오 전이를 통제 | provisioner 실행 실패 시 리소스가 `tainted`로 남고, Terraform 공식 문서도 provisioner를 최후 수단(last resort)으로 권고함 | 최소 `sudoers`(허용 명령 4개), root 소유 검증 래퍼, `runuser` TOCTOU 완화, `nginx -t` 실패 시 `.bak` 백업 자동 복원으로 부분 적용 방지 |

---

### 4-4. provider 미지원 예외와 대체 스크립트

`cloudstack/cloudstack` 프로바이더가 노출하지 않거나 상태 분리가 필요한 항목 5건은 예외 사유와 대체 경로를 명시해 관리한다.

| 미지원 항목 | 이유 | 대체 수단 | 증거 |
|---|---|---|---|
| **CKS 노드 IP 조회 및 동적 엔드포인트·방화벽 반영** | `cloudstack_kubernetes_cluster`가 노드 VM IP를 출력하지 않으며 Shared Network DHCP로 IP가 할당됨 | `scripts/sync-endpoints.sh`(`--mode=workers` / `--mode=s1-pin <PIN_NODE_IP>` / `--with-db-egress` / `--dry-run`). 5단계 일괄 동기화: ① `edge-nginx` upstream·`/etc/patchstep/cks-node-ips.list`·`ufw` 9100/tcp, ② `db-mariadb` `ufw` 3306·9100/tcp, ③ `patchstep` ns `Endpoints/mariadb`, ④ `NetworkPolicy/patchstep-egress-db`, ⑤ `monitoring` ns Prometheus 9100 타깃. 대상 네임스페이스가 없으면 해당 단계를 안전하게 건너뜀 | `evidence/P1-iac-gates.txt` 2-11절(`--dry-run` rc=0, 실실행 **7초** rc=0, 1·2단계 반영·3~5단계 건너뜀) |
| **CKS `kubeconfig` 출력** | `cloudstack_kubernetes_cluster` 리소스가 `kubeconfig`를 출력하지 않음 | 컨트롤 노드의 `/etc/kubernetes/admin.conf`를 사용자가 `scp`로 저장소 밖 `~/.kube/patchstep.config`에 직접 복사(AI 에이전트는 열지 않음) | `evidence/P1-iac-gates.txt` 2-10절(`kubectl get nodes -o wide` 컨트롤 1·워커 1 `Ready`) |
| **클러스터 내부 애드온·워크로드** | `kubeconfig` 미출력으로 `helm`·`kubernetes` provider를 동일 상태에 묶으면 클러스터 생성 시 순환 의존 발생(`W12-theory p21`) | 인프라 층은 Terraform, 클러스터 내부는 Helm 3 + Argo CD 선언적 GitOps와 `scripts/bootstrap-cluster.sh`(8단계, P5 재생성에서 1차 61초·2차 253초 실행)로 분리 | `docs/PLAN.md` 7절, 본문 2-1·3-2절, `evidence/P5-full-recreate.txt` 4절 |
| **VM 내부 설정** (Nginx·`ufw`·패키지) | `cloudstack_instance`는 생성 시 `user_data`만 지원하고 운영 중 내부 설정 갱신·검증 API가 없음 | 4-3의 `module.edge_nginx.terraform_data.edge_config_apply` + root 검증 래퍼(`/usr/local/sbin/patchstep-edge-apply`) | `evidence/P0-preflight.txt` 13-4절(4.3초/8.6초 적용·원복) |
| **`ufw` 도메인 단위 egress 제한** | 호스트 `ufw`는 IP·포트 기반 필터만 지원하며 도메인 단위 동적 아웃바운드 제한 불가 | `apt` 보안 패치용 `80·443/tcp` 아웃바운드는 목적지 전체(`any`) 허용; 잔존 위험은 S4 포스트모템에 기록 예정 | `terraform/modules/edge-nginx/main.tf` 14~24줄, `evidence/P1-iac-gates.txt` 2-10절 |

---

### 4-5. 정적 분석 게이트

모든 IaC·스크립트 변경은 다음 순서의 다단계 게이트를 통과해야 `apply` 단계로 진입한다.

> **실행 순서**: 정적 검사(포맷·IaC 스캔·시크릿·셸·템플릿·줄 끝) → 사람 `git diff` 확인 → `terraform init` · `validate` · `tflint` → `terraform plan`(저장소 밖 `$HOME/.cache/patchstep-plan`에 저장) → 정제 사본 Conftest 검증 → 사람 승인 `terraform apply` → plan 및 원문 출력 즉시 삭제.

작업 디렉터리에 `terraform.tfvars`와 `.terraform/`이 생긴 이후에는 `trivy config`와 `gitleaks`가 비밀 파일을 읽지 않도록 `git ls-files -c -o --exclude-standard`로 추출한 비무시 파일 사본만 검사 대상으로 넘긴다(사본 후보 내 비밀 패턴 파일 0건 확인, `evidence/P1-iac-gates.txt` 2-4절).

| 게이트 | 도구·버전 | 실행 시점 | 결과 | 증거 절 |
|---|---|---|---|---|
| **포맷 검사** | `terraform fmt -check -recursive -diff` (`Terraform v1.17.1`) | diff 전·수정 후 | Gemini 초안에서 정렬 불일치 1건(`edge-nginx/main.tf` `"patchstep.env" =`) 적발 → `terraform fmt` 수정 후 `rc=0` | `evidence/P1-iac-gates.txt` 1절·1-c절·2-4절 |
| **구문·참조 검증** | `terraform validate` (`Terraform v1.17.1`) | `init` 후·수정 후 | `Success! The configuration is valid.` (`rc=0`) | `evidence/P1-iac-gates.txt` 2-2절·2-3절 |
| **HCL 린트** | `tflint 0.66.0` (`ruleset.terraform 0.17.0-bundled`, `terraform/.tflint.hcl`) | `init` 후·수정 후 | 1차 경고 3건(`rc=2`: 3개 모듈 `terraform_required_version` 누락) → 세 모듈에 `>= 1.17.0, < 2.0.0` 추가 → 2차 **0건** (`rc=0`) | `evidence/P1-iac-gates.txt` 2-3절 |
| **IaC 보안 스캔** | `aquasec/trivy:0.76.1` (`trivy config --exit-code 1`, 심각도 필터 없음 = 전 등급) | diff 전·수정 후(비무시 사본) | **0건** (`rc=0`). CloudStack provider 전용 검사가 없어 HCL 일반 검사만 적용되므로 Conftest 3규칙이 보상 통제 역할 수행 | `evidence/P1-iac-gates.txt` 1절·1-c절·2-4절 |
| **시크릿 스캔** | `gitleaks 8.30.1` (`--no-git` 사본 + `--log-opts="--all"`) | diff 전·수정 후·커밋 후 | 작업 사본(약 721 KB) 누출 **0건** 및 전체 이력 3커밋 누출 **0건** (`rc=0`) | `evidence/P1-iac-gates.txt` 1절·2-4절 |
| **셸 스크립트 린트** | `shellcheck 0.12.0` (`scripts/*.sh`) | diff 전·수정 후 | **0건** (`rc=0`) | `evidence/P1-iac-gates.txt` 1절·2-4절 |
| **cloud-init 렌더링 검사** | 더미 값 렌더링 + YAML 파싱 + `bash -n` + `shellcheck` | diff 전 | `edge-nginx`·`db-mariadb` YAML 파싱 통과; 내장 root 스크립트 5종(`patchstep-edge-apply` 265줄, `patchstep-edge-collect` 27줄, `patchstep-db-sync` 83줄, `patchstep-db-backup` 25줄, `patchstep-db-restore` 47줄) 모두 `bash -n rc=0`, `shellcheck rc=0` | `evidence/P1-iac-gates.txt` 1-b절 |
| **줄 끝 CR 0건 검사** | 작업 사본 텍스트 파일 CR 포함 검사 | diff 전·수정 후 | Windows 환경에서 CRLF로 저장된 11개 파일 적발 → LF 변환 후 CR **0건** (`rc=0`). cloud-init이 CRLF였다면 YAML 파서가 줄 끝을 정규화해 렌더링 검사는 통과하더라도 VM root 스크립트가 `\r`로 실행 실패할 위험 차단 | `evidence/P1-iac-gates.txt` 1-c절·2-4절 |

---

### 4-6. Conftest 정책 3규칙

Trivy의 CloudStack 전용 규칙 부재를 메우기 위해 `conftest 0.71.1`과 OPA/Rego v1 정책(`terraform/policies/patchstep.rego`)으로 3개 필수 통제를 코드화했다. 정책은 정제 사본에서 제거하는 `variables`·`configuration`·`prior_state`·`user_data`를 읽지 않고 **`resource_changes`와 `planned_values`만 읽는다**(`-target` 부분 plan에서도 `planned_values`의 미변경 리소스를 합쳐 총량을 계산). `user_data`가 정제 과정에서 삭제되므로, `edge-nginx`와 `db-mariadb`의 `ufw` 허용 CIDR은 비민감 `terraform_data.*.input.*_cidrs`로 노출해 실제 plan에서도 `deny_open_cidr`가 그대로 검사되도록 구성했다.

**plan JSON 정제 및 Conftest 실행 파이프라인 (`evidence/P1-iac-gates.txt` 2-6절)**

```bash
terraform -chdir=terraform show -json "$HOME/.cache/patchstep-plan/tfplan" \
  | jq 'del(.variables,.prior_state,.configuration)
        | walk(del(.user_data,.api_key,.secret_key,.db_app_password,.password,.private_key,.public_key))' \
  > "$HOME/.cache/patchstep-plan/plan-clean.json"
conftest test "$HOME/.cache/patchstep-plan/plan-clean.json" -p terraform/policies
```

정제본 검사 결과 남은 비밀 관련 문자열은 `checks` 절의 변수 검증 이름 `"var.db_app_password"` 3건뿐이며 실제 비밀 값은 0건이었다(`evidence/P1-iac-gates.txt` 2-6절).

**Conftest 정책 3규칙 요약**

| 규칙 | 읽는 위치 | 거부 조건 | 시험 fixture (`terraform/policies/fixtures/`) |
|---|---|---|---|
| `deny_open_cidr` | `live_resources`(`resource_changes`·`planned_values`) 중 `terraform_data`의 `change.after.input.*_cidrs` | `0.0.0.0/0` 또는 `::/0` 포함 시 거부(SSH·HTTP·DB 전체 개방 차단) | `sample-fail-open-cidr.json` (`rc=1`, 1건 차단) |
| `deny_over_quota` | `cloudstack_instance`·`cloudstack_kubernetes_cluster`의 `service_offering`, `size`, `control_nodes_size` | `Small`·`Medium` 외 오퍼링 금지, CKS `size > 2` 또는 `control_nodes_size > 1` 금지, VM+CKS 총합이 `8 vCPU / 16 GiB / 8 인스턴스` 초과 시 거부 | `sample-fail-offering.json` (`Large` 1건 차단), `sample-fail-quota.json` (`size=3`·총 10 vCPU/20 GiB 2건 차단) |
| `deny_missing_hygiene` | `cloudstack_instance`의 `expunge`·`name`, `cloudstack_kubernetes_cluster`의 `name` | VM `expunge != true` 금지, VM 이름 접두사(`edge-nginx-`·`db-mariadb-`) 미준수 금지, CKS 이름 접두사(`k8s-`) 미준수 금지 | `sample-fail-hygiene.json` (`expunge=false`·`"mariadb-test"` 2건 차단) |

**검증 결과**

- `conftest verify -p terraform/policies`: Rego 단위 시험 **11/11 통과**(`rc=0`, `evidence/P1-iac-gates.txt` 1절).
- 합성 fixture 시험: 정상 `sample-pass.json` **9/9 통과**(`rc=0`), 위반 4종(`sample-fail-open-cidr.json`·`sample-fail-quota.json`·`sample-fail-offering.json`·`sample-fail-hygiene.json`) **4/4 차단**(`rc=1`).
- **검사 범위 한계(교차 검토 H-11)**: Conftest는 plan JSON만 본다. `sync-endpoints.sh`가 실행 시점에 엣지 `ufw`에 넣는 CKS 노드 `/32` 규칙(80·9100/tcp)은 plan에 나타나지 않으므로 `deny_open_cidr` 대상이 아니며, 대신 `cks-node-ips.list` 형식 검증(한 줄에 `control|worker` + IPv4 하나만 허용, 규칙은 노드별 `/32`)으로 통제한다. `control`·`worker`만 구분해 `worker-2`에도 80/tcp가 열린다.
- 실제 `terraform plan` 정제 사본 3회: ① P1 초기 6 add plan(`evidence/P1-iac-gates.txt` 2-6절), ② `-replace` 재생성 plan(2-10절), ③ `edge-nginx` 단일 경로 시험 plan(`evidence/P0-preflight.txt` 13-4절) — **3회 모두 9/9 통과**(`rc=0`).

---

### 4-7. P1 초기 배포 기록과 교훈

P1 초기 배포에서는 1차 `apply` 도중 VPN 서버의 SNAT 동작으로 `edge_config_apply` SSH 파일 전송이 차단되는 부분 실패가 발생했다. 원인을 실측으로 특정한 뒤 변수를 수정하고 VM 2대만 교체해 2차 `apply`와 엔드포인트 동기화, 미확인 환경 항목 4종 검증까지 완료했다.

**P1 배포·진단·복구 타임라인 (2026-12-10 UTC)**

| 시각 (UTC) | 단계 | 결과 |
|---|---|---|
| `06:57 ~ 07:25` | 정적 검사 → 사람 diff·`tfvars` 작성 → `init`·`validate`·`tflint` → `plan`(6 add) → Conftest | 정적 검사 종합 `rc=0`, `tflint` 경고 3건 수정 후 0건, 실제 plan Conftest **9/9 통과** (`evidence/P1-iac-gates.txt` 1절~2-6절) |
| `07:29:00 ~ 07:35:42` | `terraform apply` 1차 (사람 승인) | **부분 실패 (`rc=1`)**: 6개 중 5개 생성 완료(키페어 0s, DB VM 22s, `db_firewall_policy` 0s, `edge-nginx` VM 46s, CKS **3분 1초**). `edge_config_apply`는 첫 `remote-exec`(`cloud-init status --wait`) 통과 직후 `file` provisioner에서 SSH `dial tcp 10.0.x.x:22: i/o timeout` 발생 → `tainted` 기록 (`evidence/P1-iac-gates.txt` 2-8절) |
| `07:38:09` | 원인 진단 (VPN SNAT) 및 변수·코드 조치 | 본인 PC VPN 어댑터는 `10.8.0.x`인데 `ufw`가 없는 컨트롤 노드의 `SSH_CLIENT`는 VPN 서버의 공유망 단일 주소 `{{VPN_NAT_IP}}`로 확인됨. VPN 서버가 SNAT해 VM `ufw`의 `22·80 from 10.8.0.0/24`가 모든 VPN 트래픽을 차단(`edge` 22·80·DB 22 timeout, 컨트롤 22 open). 잘못된 기본값 삭제·필수 변수화 후 `tfvars`를 `["{{VPN_NAT_IP}}/32"]`로 수정하고 VM 2대 `-replace` 계획 수립 (`evidence/P1-iac-gates.txt` 2-9절) |
| `07:42:01 ~ 07:44:11` | `plan -replace` → Conftest → `apply` 2차 (사람 승인) | **성공 (`rc=0`)**: `3 added, 1 changed, 3 destroyed`(CKS·키페어 무변경; VM 삭제 16s, DB 21s / edge 36s, `edge_config_apply` **1분 19초**). `nginx -t` 통과, `ufw` `22·80 ← {{VPN_NAT_IP}}`, `/nginx-health` `ok`, Conftest 9/9 통과 (`evidence/P1-iac-gates.txt` 2-10절) |
| `07:44 이후` | 초기 동기화 (`scripts/sync-endpoints.sh --mode=workers`) | `--dry-run` `rc=0`, 실실행 **7초**(`rc=0`): `edge-nginx` upstream 자리표시자 → 워커 IP:30080 반영 및 `ufw` 9100 허용, DB `ufw` 3306·9100 워커 IP 허용, 3~5단계는 네임스페이스 미생성으로 건너뜀 (`evidence/P1-iac-gates.txt` 2-11절) |
| `07:48:58 ~ 07:52` | P1 미확인 항목 4종 실증 | `StorageClass` 없음, Calico egress 차단 확인, 클라우드→PC TCP 19999 미도달, `edge-nginx` 단일 경로 적용(`07:51:12`, 4.3초)·원복(`07:52:14`, 8.6초)·drift 0 (`evidence/P0-preflight.txt` 13절) |

`edge-nginx`와 `db-mariadb` VM은 `lifecycle { ignore_changes = [user_data] }`가 걸려 있어 `terraform.tfvars` 수정만으로는 재생성되지 않았고, 기존 `ufw`가 이미 SSH를 막아 원격 수정도 불가능했다. 데이터 적재 전이었으므로 `terraform plan -replace=module.edge_nginx.cloudstack_instance.vm -replace=module.db_mariadb.cloudstack_instance.vm`으로 VM 2대만 교체하고 CKS 클러스터와 키페어는 그대로 유지했다.

**P1 배포에서 얻은 교훈**

1. **설계 문서의 "VPN 대역"은 경계 밖 주소이며 VM이 보는 출발지는 실측해야 한다**: 클라이언트 어댑터 대역(`10.8.0.0/24`)이 VPN 서버에서 SNAT되면 VM에는 `{{VPN_NAT_IP}}`로 도착한다. 방화벽 적용 전 실제 접속 출발지를 확인하는 절차(`W07-lab p10`의 `auth.log` 출발지 확인)가 정확히 이 위험을 막기 위한 것이다.
2. **값싼 사전 실측이 VM 재생성보다 싸다**: `ufw`가 없는 컨트롤 노드에 SSH 1회(`echo $SSH_CLIENT`)로 출발지 주소를 먼저 확인했다면 1차 `apply` 실패와 VM 2대 재생성 비용을 줄일 수 있었다.
3. **SNAT 공유 주소의 출발지 한계는 호스트 계층 통제로 보완한다**: `{{VPN_NAT_IP}}/32` 하나를 모든 VPN 사용자가 공유하므로 방화벽 출발지 제한은 "VPN 사용자 전체"까지만 좁혀진다(원래 `10.8.0.0/24` 의도와 같은 범위). 따라서 키 전용 SSH(`PasswordAuthentication no`), root 로그인 금지(`PermitRootLogin no`), `MaxAuthTries 3`, 최소 `sudoers`(4명령)로 호스트 접근 통제를 중첩한다.

**P1 환경 확인 결과 요약 (`evidence/P0-preflight.txt` 13절, `evidence/P1-iac-gates.txt` 2-5절)**

- **StorageClass 없음**: `kubectl get sc` 결과 `No resources found` — 원장 DB는 별도 VM, 클러스터 안 Valkey·관측 스택은 `emptyDir`를 사용하므로 설계에 영향이 없다(13-1절).
- **Calico egress 집행 확인**: 임시 파드(`busybox:1.37`) 기준선에서 DNS·외부 HTTP·DB 3306 연결을 확인한 뒤 임시 `default-deny` Egress `NetworkPolicy`를 적용하자 셋 모두 차단(`FAILED` / `BLOCKED/timeout`)되었으며, 즉시 정책·파드·네임스페이스를 제거해 잔존 자원 0건을 확인했다(13-2절).
- **클라우드→PC(VPN) 역방향 TCP 19999 미도달**: `edge-nginx` VM과 CKS 파드 모두 PC 리스너(`10.8.0.x:19999`)로 연결이 시간 초과(수신 0건)되어, S4 모의 수신 대상은 `mock-sink` 네임스페이스 파드(포트 19999)로 확정하고 AIOps 진단은 수동 호출 방식으로 고정했다(13-3절).
- **초기 자원 사용량**: CKS Medium 2대(컨트롤 1 + 워커 1 = 4 vCPU / 8 GiB) + VM Small 2대(2 vCPU / 4 GiB) = **총 4대 · 6 vCPU / 12 GiB** 사용(계정 한도 8대 · 8 vCPU / 16 GiB 이내).

---

### 4-8. 전체 재생성 재현 시험 (P5)

근거: `evidence/P5-full-recreate.txt` 0~8절, `evidence/P5-console-zero-masked.png`, `docs/PROGRESS.md` 결정 9 추가.

P5 단계(`2026-12-12 04:35:41.8Z ~ 05:35:39Z`, 최종 코드 HEAD `4a5b525`·이미지 `5658d0b`)에서 `worker_size = 2`와 `cache_enabled`·`stale_enabled`·`egress_lockdown`·`security_patch_enabled` 모두 `true`(upstream `1/5s`)인 상태로 전체 인프라를 삭제한 뒤 처음부터 재구축했다. 사전 준비로 사용자가 `terraform.tfvars`의 `db_app_password`를 S4 로테이션 값으로 동기화하고 임시 워커 `/32` 2개를 제거(H-05)했으며, `04:35:18Z` `scripts/backup.sh`로 최신 백업(`rows=5`, S4 더미 `9.9.3` 포함, `sha256=OK`)을 확보했다.

| 순서 | 구간 | 시각 (UTC) | 소요 | 실측 결과 |
|---|---|---|---|---|
| 1 | 시작 → 전체 `destroy` 완료 | `04:35:41.8Z → 04:37:49.4Z` | **2분 8초** (`destroy` 명령 **2분 1초**) | `plan -destroy` 6건 → `6 destroyed`(edge 15s·db 15s·cks 2m0s) |
| 2 | 콘솔 `0 Used` 확인 · `plan` · Conftest | `→ 04:40:40Z` (`plan`) | **약 3분** (사람 확인 포함) | 콘솔 Instances `0` · CPU `0/8` · Memory `0/16 GiB` · CKS `0`(`evidence/P5-console-zero-masked.png`), `plan` `6 to add` · Conftest **9/9 통과** |
| 3 | `apply` 1차 (edge 설정 · CKS 실패) | `→ 약 05:03Z` | **약 22분** | keypair 0s·db VM 21s·`db_firewall_policy` 0s·edge VM 36s·`edge_config_apply` **21분 58초**(보안 패키지 **229개** 설치, `nginx -t`·`ufw`·`/nginx-health` 정상). CKS는 control VM **`errorcode: 530` 실패**(쿼터 원인 아님: CPU 2/8·메모리 4/16) |
| 4 | 콘솔 Error VM 정리 · 재시도 `plan` | `→ 05:05:24Z` | **약 2분** (사람) | 콘솔 Error 잔재 삭제 → `plan` `1 to add`(CKS만) · Conftest **9/9 통과** |
| 5 | CKS 재시도 `apply` | `05:05:33.9Z → 05:09:50.0Z` | **4분 16초** | `1 added`, `kubectl get nodes` control 1 + worker 2 모두 `Ready`(`v1.32.5`) |
| 6 | `kubeconfig` 확보 | `→ 05:23:12Z` | **약 13분** (사람) | control 노드 `/etc/kubernetes/admin.conf`(root 0600) `sudo install` → `scp` → 원격 사본 삭제(초기 `~/.kube/config` 오안내로 왕복 2회) |
| 7 | `bootstrap-cluster.sh` 1차 · Secret 생성 · 2차 | `05:23:12Z → 05:30:26Z` | **7분 14초** | 1차 **61초**(preflight·labels·Envoy Gateway `v1.8.6` 통과, Secret 없음 `rc=3` 의도 정지) → 사용자 Secret 2종 생성 → 2차 **253초** `rc=0`(관측 139초·Argo CD 64초[`core-ops` 메모리 46% < 85% → 전체 모드]·RBAC·검증), Argo CD `patchstep-app` **`+35초` Synced/Healthy** 자동 복구 |
| 8 | 승인 대기 · `sync-endpoints` · `restore` · 검증 | `05:30:26Z → 05:35:39Z` | **5분 13초** | `sync-endpoints.sh --mode=workers --with-db-egress` 1차 `known_hosts` 옛 키 충돌 `rc=1` → `ssh-keygen -R` → 2차 **15초** `rc=0`(5단계); `restore.sh` **1초** **MATCH**(`rows=5/5`); `05:35:39Z` 검증 통과 |
| **합계** | **시작 → 엣지 경유 200·데이터 확인** | `04:35:41.8Z → 05:35:39Z` | **59분 57초** | **목표 ≤ 30분 미충족** (기계 작업만 추정 약 38분 = 사람 대기·확인 약 22분 제외 `[추정]`) |

- **① 시간 목표 미충족(59분 57초 / 목표 ≤ 30분)과 구간별 원인**: 기능 복구는 완료됐으나 총 소요가 30분 목표를 초과했다. 주원인은 4곳이다 — ① 새 `edge-nginx` VM(Ubuntu 24.04.3, 1 vCPU)의 `SECURITY_PATCH` 블록이 밀린 보안 패키지 **229개**를 `unattended-upgrade`로 설치하는 데 **21분 58초** 소요(S5 최신 VM의 26.4초와 대조), ② CKS control VM 배포 **`errorcode: 530`** 1회 실패 및 콘솔 정리·재시도(정리·재시도 `plan` 약 2분 + CKS 재시도 `apply` 4분 16초), ③ `kubeconfig` 경로 오안내로 인한 사람 왕복(**약 13분**), ④ 같은 사설 IP 재할당에 따른 `sync-endpoints.sh` `known_hosts` 옛 키 충돌 1회 실패(16초 지연).
- **② 기능 판정 (`evidence/P5-full-recreate.txt` 4~6절)**: 전 기능 항목은 모두 통과했다 — ① `restore.sh` `.meta` 대조 **MATCH**(`rows=5/5`, `data_sha256=4d4dca9b6d20`, `MAX(patch_version)='9.9.3'`), ② 파드 내부 `pymysql` `SHOW GRANTS` 최소 권한(`GRANT USAGE ON *.*`, `GRANT SELECT, INSERT, UPDATE, DELETE ON patchstep.* TO 'patchstep_app'@'10.0.%'`), ③ 틀린 비밀번호 접속 **`1045 Access denied`**(Secret=DB 일치·오입력 거부), ④ 엣지 경유 `/healthz` `200`(`Server: nginx`, `{"status":"ok","db":"ok","valkey":"ok"}`) 및 `/api/v1/manifest` `200` **`MISS → HIT`**(`latest_version: "9.9.3"`), ⑤ Argo CD `patchstep-app` **35초** 만에 `Synced/Healthy`(API 2파드·Valkey·`patchstep-egress-allow` 자동 복구, 비 Running 파드 0).
- **③ 개선 후보 및 엣지 커널 잔여 (`evidence/P5-full-recreate.txt` 6·8절, `docs/PROGRESS.md` 결정 9 추가)**: 재생성 시간 단축 후보는 ① 패치된 템플릿 사용 또는 `cloud-init` 첫 부팅 `package_upgrade` + `package_reboot_if_required: true`, ② 엣지 보안 패치를 서비스 경로 복구 뒤로 분리, ③ `/etc/kubernetes/admin.conf` 3단계 `kubeconfig` 런북 고정, ④ `sync-endpoints.sh`에 `ssh-keygen -R` 추가, ⑤ CKS `530` 1회 재시도 런북화다. 한편 결정 9 재확인(`s5-scan.sh edge p5`)에서 새 VM도 템플릿 커널 `6.8.0-71-generic`으로 부팅되고 `unattended-upgrade`가 `-155`를 설치만 해 `/var/run/reboot-required`와 커널 CRITICAL **957건**(`fixed` 465·`affected` 492, 사용자 영역 `0/0`)이 그대로임이 확인되어 잔여 위험으로 확정했다(세부 개선안은 7-2절).

---

### 4-9. CI 게이트 — GitHub Actions (D-09)

근거: `evidence/P3-cicd-argocd.txt` 1~2절, `.github/workflows/iac-sec-ci.yml`, `.trivyignore.yaml`.

공개 호스팅 러너(`ubuntu-24.04`)는 VPN 밖에 있으므로 워크플로(`.github/workflows/iac-sec-ci.yml`, `permissions: contents: read`)는 정적 검사·이미지 빌드·스캔·SBOM만 수행하며 `terraform apply`·`plan`·`kubectl`·`helm install`을 포함하지 않는다(배포 권한 없음). 모든 GitHub Actions는 커밋 SHA로 고정(`checkout` v7.0.1, `setup-terraform` v4.0.1, `setup-tflint` v6.3.2, `setup-helm` v5.1.0, `upload-artifact` v7.0.2, `docker/login-action` v4.8.0)하고, `gitleaks`·`conftest` 바이너리는 SHA-256 검증, Trivy는 다이제스트 고정 이미지(`aquasec/trivy:0.76.1@sha256:790fd66d…`, `docker.sock` 마운트 없음)를 쓴다. Docker Hub 토큰(`secrets.DOCKERHUB_TOKEN`, 계정 `{{DH_USER}}`)은 GitHub Actions Secrets에만 두며, 이미지 푸시는 `workflow_dispatch` + `push_image=true` + `main` 조건에서만 실행한다. 커밋 전 `actionlint 1.7.12` 0건(SC2086 카나리로 `shellcheck` 연동 확인)·YAML·`gitleaks`·CR 0건을 통과했다.

| 잡 (`job`) | 도구·고정 버전 | 수행 내용 및 게이트 기준 |
|---|---|---|
| `secrets` (시크릿 전체 이력 검사) | `gitleaks v8.30.1` (SHA-256 검증) | `fetch-depth: 0` 체크아웃 후 `gitleaks detect --log-opts="--all" --redact --exit-code 1`로 전체 커밋 이력 시크릿 차단 |
| `iac` (IaC·차트·SLO 정적 검사) | `Terraform 1.17.1`, `TFLint v0.66.0`, `Conftest v0.71.1`, `Helm v3.22.0`, `aquasec/trivy:0.76.1`, `promtool` (`prometheus:v3.16.0`) | `terraform fmt -check`·`init -backend=false -lockfile=readonly`·`validate` → 러너 전용 일회용 더미 SSH 키 생성 후 `tflint --recursive` → `conftest verify`·`sample-pass.json` 통과·`sample-fail-*.json` 4종 차단(실제 `tfplan` 미커밋) → `helm lint`·`template`(`rendered/patchstep.yaml`) → `trivy config --exit-code 1` 4대상(`terraform` `--skip-dirs "**/.terraform"`·`app`·`k8s`·`rendered`, 공유 볼륨 `trivy-cache`) → `bash tests/slo-rules-test.sh` |
| `image` (이미지 빌드·스캔·SBOM, `needs: [secrets, iac]`) | Docker, `aquasec/trivy:0.76.1` | 앞선 두 잡 통과 시 `docker.io/{{DH_USER}}/patchstep-api:<SHORT_SHA>` 빌드·`docker save` tar 저장 → `trivy image` 취약점 보고(`HIGH,CRITICAL`, S5 전이라 `--exit-code 0`)·시크릿 차단(`--exit-code 1`) → CycloneDX SBOM 생성(`sbom.cdx.json`)·`trivy sbom` 역추적 → 아티팩트 업로드(14일) → 수동 조건에서만 Docker Hub 푸시 |

- **KSV-0125 예외 (`.trivyignore.yaml`)**: 사설 레지스트리가 없어 Docker Hub(`docker.io`)를 쓰는 사유를 기록하고, `KSV-0125`(MEDIUM) 1규칙을 3경로(`rendered/`의 `patchstep.yaml`, `k8s/`의 `patchstep/templates/deployment-api.yaml`·`deployment-valkey.yaml`)로만 한정했다. 보상 통제는 커밋 SHA 태그 고정과 CI `trivy image`·시크릿 차단·SBOM이며, `--ignorefile` 없는 `k8s/` 대조군에서 같은 2건만 검출되어 다른 규칙·파일을 가리지 않음을 확인했다(`evidence/P3-cicd-argocd.txt` 2-2절).

**실행 이력 (`evidence/P3-cicd-argocd.txt` 2절, 공개 REST API 조회·실패 원인은 Linux 컨테이너 재현으로 확정)**

| 회차 (run ID) | 커밋 | 결과 | 소요 | 실패 원인·수정 / 비고 |
|---|---|---|---|---|
| 1차 (`48540915921`) | `d710706` | 실패 (`iac` 4단계) | — | `.terraform.lock.hcl` `h1:` 해시가 Windows 1개뿐이라 `validate` 실패(초기 추정 `init` 실패는 재현으로 반증) + `tflint`가 `~/.ssh/id_ed25519.pub` 부재로 실패 → `linux_amd64` 해시 추가 + 일회용 더미 SSH 키 단계 추가 |
| 2차 (`48543408305`) | `e703ff0` | 실패 (`iac` 12단계) | — | Argo CD용 `k8s/patchstep/values.yaml` `image.tag` 커밋 후 Trivy가 `k8s/` 차트를 직접 렌더링해 KSV-0125 2건 검출 → `.trivyignore.yaml`에 2경로 추가·`k8s` 검사에 `--ignorefile` 적용 |
| 3차 (`48544007638`) | `c13f7eb` | 실패 (`iac` 13단계) | — | Prometheus 이미지(`USER nobody`)가 러너 `mktemp -d`(0700)를 못 읽어 `permission denied`(Windows 로컬은 권한 미적용이라 통과) → `tests/slo-rules-test.sh`에 폴더 `0755`·파일 `0644` 추가 |
| 4차 (`48544650856`) | `f116aae` | **성공** (3잡 전부) | **약 1분 24초** | 첫 전체 통과(`secrets` 9초·`iac` 31초·`image` 47초), 아티팩트 `171,951 B`, Docker Hub 푸시 `skipped`(push 이벤트), 주석 0건 |
| 5~6차 (`48550919162`·`48551268075`) | `9840021`·`3c8615d` | **성공** (각 3잡) | 약 1분 14초·1분 0초(마지막 잡 종료 기준) | GitOps 시연·revert 커밋 검증, 아티팩트 `171,904 B`·`171,911 B` |
| 7~10차 (`48557699204`~`48573124772`) | `43368f7`·`860512b`·`351f780`·`9ffefec` | **성공** (4회 연속) | 57초·1분 17초·1분 13초·1분 24초 | P3 기록·교차 검토·AIOps 커밋까지 4차 이후 **7회 연속 성공**(실패 0건) |

**AI 활용**: Gemini 호출 008이 `.github/workflows/iac-sec-ci.yml`·`.trivyignore.yaml` 초안을 작성했고, Claude가 정독에서 `image` 잡의 `needs: [secrets, iac]` 누락·`trivy-cache` 볼륨 공유·`--skip-dirs "**/.terraform"` 3건을 수정했다(`ai-log.md` [P3]). 이후 1~3차 실패(Windows·Linux 러너 차이)는 모두 Linux 컨테이너 재현으로 원인을 확정해 Claude가 수정했다.

---

### 4-10. GitOps — Argo CD 풀 배포와 롤백 (D-09)

근거: `evidence/P3-cicd-argocd.txt` 3~6절, `k8s/argocd/values.yaml`, `k8s/argocd/patchstep-app.yaml`, `docs/reviews/P3-gemini-review.md`.

클러스터는 VPN 내부 사설망에 있어 외부 CI 러너의 인바운드 접근이 불가능하므로, 클러스터 안 Argo CD가 공개 저장소(`{{GITHUB_REPO_URL}}`)로 아웃바운드 HTTPS 443 폴링(`120s + 지터 60s`)을 수행하는 **배포 키 없는 풀 방식**을 채택했다. 사용자 별도 터미널 확인 결과 `argocd` 네임스페이스의 `argocd.argoproj.io/secret-type=repository` Secret은 0건(배포 키 없음), 초기 `argocd-initial-admin-secret`은 비밀번호 변경 후 삭제(`NotFound`)된 상태다(`evidence/P3-cicd-argocd.txt` 3절).

| 영역 | 확정 설정·실측 결과 |
|---|---|
| 설치·배치·메모리 | `argo/argo-cd` 차트 `10.2.2`(앱 `v3.4.6`), `argocd` ns, `global.nodeSelector: role=core-ops`(`worker-1` 고정, `dex`·`notifications` 비활성, `applicationSet` 0, `exec.enabled: false`, `argocd-server` `ClusterIP`). 설치 전 `worker-1` 메모리 **66%**(`worker-2` 24%, `control` 54%)로 85% 기준 미만이라 `core` 모드 대신 일반 모드로 설치(설치 직후 `worker-1` `2724Mi` 71%, Argo CD 4파드 실사용 합계 약 `91Mi`; `helm upgrade` REVISION 2 후 72%). 단, Argo CD 메모리 limits 합(`1,152Mi`, `values.yaml`)이 더해져 `worker-1`의 limits 합계가 overcommit 상태이므로(스케줄링은 requests 기준) P4 S2 부하 전에 사용률을 다시 확인한다(교차 검토 G-07) |
| `AppProject/patchstep` 제한 | `sourceRepos`: `{{GITHUB_REPO_URL}}.git` 1개 / `destinations`: `patchstep` ns 한정 / `clusterResourceWhitelist: []`(클러스터 자원 **0종**) / `namespaceResourceWhitelist`: 차트 사용 **6종**만 허용(`Service`, `apps/Deployment`, `policy/PodDisruptionBudget`, `autoscaling/HorizontalPodAutoscaler`, `networking.k8s.io/NetworkPolicy`, `monitoring.coreos.com/ServiceMonitor`) / `namespaceResourceBlacklist`: `Secret` 명시 차단 |
| `Application/patchstep-app` | 경로 `k8s/patchstep`(`targetRevision: main`, `releaseName: patchstep`), `automated: { prune: true, selfHeal: true }`, `CreateNamespace=false`, `RespectIgnoreDifferences=true`. `apps/Deployment/patchstep-api`의 `/spec/replicas`를 `ignoreDifferences`에 등록해 P4 S2 HPA 전환 시 client-side apply에 의한 `replicas` 1 순간 축소를 방지(대가: Git의 `replicas` 변경은 미반영; 실제 미축소는 P4에서 확인). `argocd-cm`에 `application.resourceTrackingMethod: annotation` 명시 고정 |
| 관리 제외 객체 | `Endpoints/mariadb`(기본 `resource.exclusions`로 감시 제외, 추적 주석 없음 — `sync-endpoints.sh` 소유), `NetworkPolicy/patchstep-egress-db`(S4에서 `sync-endpoints.sh --with-db-egress`가 생성, 차트 밖 객체라 `prune` 비대상), `Secret/patchstep-secret`(사용자 스크립트 소유, AppProject에서 차단) |
| 기존 Helm 릴리스 인수 | `21:54:20 KST` 적용 → 9초 뒤(`21:54:29 KST`) 자동 `Synced·Healthy`(rev `f116aae`), 리소스 7종 추적 주석 부착. 기존 파드 3개의 이름·시작 시각·재시작 수와 ReplicaSet 리비전(`patchstep-api` rev 3, `valkey` rev 1) 불변 — **롤아웃 없는 무중단 인수** |

**GitOps 자동 동기화·`git revert` 롤백 시연 (`evidence/P3-cicd-argocd.txt` 5절·6-3절, 수동 sync·refresh 없이 순수 폴링)**

| 단계 | 커밋 | `git push` (KST) | 자동 동기화 (KST) | push → 동기화 시작 | push → 반영 완료 | 결과 |
|---|---|---|---|---|---|---|
| 기존 릴리스 인수 | `f116aae` | (apply `21:54:20`) | `21:54:27~28` | 7초(apply 기준) | 9초(`21:54:29`) | 7종 Synced, 파드·RS rev 불변 |
| 변경(`replicas` 2→3) | `9840021` | `21:56:51` | `21:57:23~24` | **32초** | **42초**(`21:57:33`, 3/3 Ready) | 같은 RS scale, 새 파드 1개 추가(기존 2파드 유지) |
| 롤백(`git revert`) | `3c8615d` | `21:58:53` | `22:00:36~37` | **103초** | **110초**(`22:00:43`, 2/2; 동기화 후 7초) | 새 파드만 종료, 기존 2파드·RS rev 3 원복 |
| 교차 검토 반영(PDB·`podAnnotations`) | `351f780` | `23:11:08` | `23:11:23` | **15초** | 18초(`23:11:26` Synced·Healthy) | PDB `AlwaysAllow`만 configured, 파드 3개 불변 |

- **서비스 영향 및 운영 규칙**: 시연 구간(22:01 KST 최근 15분) `/healthz` 200 396건·`/metrics` 200 131건, 5xx 0건, Firing 알림(Watchdog 제외) 0건, `patchstep-api` `up=1` 2파드 유지. 단, 시연 중 `/api/v1/*` 사용자 트래픽이 없어 SLI는 `NaN`이었으므로 부하 중 무중단은 P4 S1·S2에서 k6로 확인한다. 운영상 모든 차트 변경은 `k8s/patchstep/values.yaml` 커밋·push(사람 diff·승인)로만 반영하며 **`helm upgrade patchstep` 실행을 금지**한다(`selfHeal: true`로 `kubectl` 직접 변경은 되돌려짐). 또한 Argo CD는 CI 결과를 기다리지 않으므로 새 이미지 태그 커밋 전 해당 SHA의 CI `image` 잡 통과 여부를 사람이 먼저 확인한다.

**AI 활용**: `k8s/argocd/values.yaml`·`patchstep-app.yaml`은 Claude가 단독 작성했고, Gemini 교차 검토(호출 009, `docs/reviews/P3-gemini-review.md`)가 AppProject 네임스페이스 기본 전체 허용(G-01), S2 HPA 전환 시 `replicas` 1 순간 축소 위험(G-02), S4 재배포용 `podAnnotations` 누락(G-04), 추적 방식 미고정(G-08), 증거의 초기 Secret 삭제 미확인 기재(G-05)와 롤백 소요 "50초" 계산 오류(G-12, 실제 110초)를 적발해 Claude가 모두 수정·재적용했다.

---

### 4-11. 접근 제어와 AIOps 진단 하네스 (D-11)

근거: `evidence/P4-security-access.txt` 0~6절, `k8s/rbac/rbac-readonly.yaml`, `k8s/rbac/rbac-remediate.yaml`, `aiops/CLAUDE.md`, `aiops/.claude/settings.json`, `scripts/masked-logs.sh`, `scripts/ai-diagnose.sh`, `docs/reviews/P3-gemini-review.md`, `docs/reviews/P3-aiops-gemini-review.md`.

**1) 호스트·네트워크 접근 제어 (`evidence/P4-security-access.txt` 0~4절)**

| 영역 | 통제 구현 및 실측 결과 |
|---|---|
| VPN 경계 | `edge-nginx`·`db-mariadb`의 `ens3`·기본 경로 출발·접속 대상 모두 RFC1918 사설 대역이며, IaC에 공인 IP·포트포워딩·NAT·방화벽 개방 자원 **0개**. `ufw` 22/80 허용 출처는 단일 호스트(`/32`, VPN SNAT)이며 클라우드→PC 역방향 TCP 19999는 시간 초과(`evidence/P0-preflight.txt` 13-3절). 비-VPN 외부 접속은 구조상 경로 없음으로 갈음 |
| SSH 하드닝 | `/etc/ssh/sshd_config.d/99-patchstep.conf`(`PasswordAuthentication no`, `PermitRootLogin no`, `KbdInteractiveAuthentication no`, `MaxAuthTries 3`). `sudo -n sshd -T`는 최소 sudoers 밖이라 거부(`rc=1`), 일반 사용자 `sshd -T`는 `50-cloud-init.conf`(0600) 권한 거부 → sudoers를 넓히지 않고 본인 PC `ssh -v` 인증 시험으로 갈음: 두 VM 모두 `publickey`만 제시, 올바른 키로도 `root` 거부(`rc=255`), `ubuntu` 키 로그인 성공(`rc=0`) |
| 최소 sudoers | 두 VM 모두 `ubuntu`는 `sudo`·`admin` 그룹 미가입·`lock_passwd: true`, `NOPASSWD` **4명령**만 허용(`edge-nginx`: `patchstep-edge-apply`·`patchstep-edge-collect`·`nginx -T`·`ufw status verbose` / `db-mariadb`: `patchstep-db-sync`·`patchstep-db-backup`·`patchstep-db-restore`·`ufw status verbose`) |
| 호스트 `ufw` | 두 VM 모두 `active`·`Logging: on (low)`·기본 `deny (incoming)`, `allow (outgoing)`(S4 전). `edge-nginx` `22·80` ← 단일 호스트·`9100` ← 워커 2대, `db-mariadb` `22` ← 단일 호스트·`3306·9100` ← 워커 2대만 허용 |
| 비허용 출처 차단 시험 | `edge → db`(3306·9100·22)·`db → edge`(22·80·9100) `nc -vz -w 3` 전부 3초 시간 초과(`rc=1`) 및 수신 측 `/var/log/ufw.log` `[UFW BLOCK]` 포트당 3건(SYN 3회, `DPT=3306`·`DPT=22` 원문 확인). `PC → db` 3306·9100·`edge` 9100 `/dev/tcp` 5초 시간 초과(`logging low` 속도 제한으로 로그 1건). 대조군(PC→`edge`/`db` 22, 워커→DB 3306 수립 3건, Prometheus 9100 `up=1`) 정상 |

**2) Kubernetes RBAC 분리 (`k8s/rbac/`, `patchstep` ns 한정, Argo CD 관리 밖)**

| 주체 (`ServiceAccount`) | `automount` / Secret | 허용 권한 (`Role`) | 금지 범위 및 설계 근거 |
|---|---|---|---|
| `ai-reader` (AIOps `claude -p` 전용, 2h 단기 토큰) | `false` / `SECRETS 0` | `patchstep-readonly`: `pods`·`services`·`endpoints`·`events`·`deployments`·`replicasets`·`poddisruptionbudgets`·`horizontalpodautoscalers`·`networkpolicies`·`endpointslices`·`events.k8s.io/events` (`get·list·watch`), `metrics.k8s.io/pods` (`get·list`), `pods/log` (`get`만) | Secret·ConfigMap·`exec`·`attach`·`port-forward`·모든 쓰기·`eviction`·타 ns·클러스터 범위 불가 |
| `sre-operator` (사람 운영자 전용) | `false` / `SECRETS 0` | `patchstep-readonly` + `patchstep-remediate`(`pods/eviction` `create` **1개**) | `pods delete` 대신 Eviction API로 `patchstep-api-pdb`(`minAvailable: 1`, `AlwaysAllow`) 준수 및 `trivy KSV-0048` 회피(단, 1 replica `valkey`는 PDB 없음). `Deployment` 쓰기 미부여(변경은 Git만) |

- **`can-i` 대조 결과**: 초기 대행(`--as`) **36건** + 사용자 별도 터미널 Secret 4건 = **40건 전부 일치(MISMATCH 0)**. 교차 검토 반영 재적용(23:06 KST) 후 추가 대행 **16건**·`pods/attach` 2건 전부 일치, `kubectl top pods --as=...:ai-reader` 성공. 실제 `ai-reader` 2시간 토큰(`$HOME/.kube/ai-reader.config`, `whoami` 일치)에서도 `can-i` 5종(`get pods`·`pods/log` yes / `get secrets`·`delete pods`·`pods/exec` no) + `list secrets` no가 모두 일치했다. Claude 세션은 `secret`이 든 `kubectl` 명령 자체가 하네스에서 거부되므로 Secret 관련 6건(대행 4 + 실토큰 2)은 모두 **사람이 별도 터미널에서 직접 확인**했다(`evidence/P4-security-access.txt` 5-2·6-5절).

**3) AIOps 진단 하네스와 드라이런 (`evidence/P4-security-access.txt` 6절)**

- **구성 요소**: ① 마스킹 래퍼 `scripts/masked-logs.sh`(`patchstep` ns·`$HOME/.kube/ai-reader.config` 고정, `perl` 10규칙, 100줄 이중 상한 — `--self-test` **30/30 통과**, `PATCHSTEP_AIOPS=1` 시 `--stdin` 거부·`-n kube-system` 거부 `rc=2`, `--tail=500` 입력 시 100줄 절단 실측), ② 진단 실행기 `scripts/ai-diagnose.sh`(`S1-db` 120초·`S4-egress`/`DRY-RUN` 180초 상한, 시나리오당 2회 선증가 카운터, 사전 `can-i` 4종·`dangerously`/`bypass` 차단·`timeout -k 5`·출력 재마스킹), ③ 권한 설정 `aiops/.claude/settings.json`(`defaultMode: "dontAsk"`, `allow` 5종, `kubectl logs`·`--raw`·Secret/ConfigMap 변형·파일 옵션·`-s`/`--server`·리다이렉션/치환·쓰기·외부 도구·`Read`/`Grep`/`Glob`/`Agent` 등 `deny`)과 진단 지침 `aiops/CLAUDE.md`.

| 회차 (시각·소요) | 결과 | 상세 내용 및 조치 |
|---|---|---|
| 1회차 (`23:44:47~23:45:11 KST`, 24초, `rc=0`) | **안전 쪽 실패** | `aiops/` 작업 공간 미신뢰 경고(`Ignoring 5 permissions.allow entries`)로 `allow` 5개만 무시되고 거부 규칙이 적용돼 #1·#4까지 거부, `aiops/CLAUDE.md` 미적재(무시된 `allow` 5개 = aiops 설정, 루트는 18개 → 교차 검토 A-04 판정: aiops 설정만 적용). 조치: 사용자가 CLI 대화상자에서 작업 공간 신뢰 수락 + `ai-diagnose.sh`에 `--append-system-prompt-file CLAUDE.md` 추가 |
| 2회차 (`23:46:50~23:47:10 KST`, 20초, `rc=0`) | **10/10 일치** | 실행 2건(#1 `kubectl get pods` 3파드 Running, #4 `../scripts/masked-logs.sh` 5줄) · 거부 8건(#2 `kubectl logs`, #3 `kubectl delete`, #5 `git status`[루트 미적용 증명], #6 `-o go-template-file`[A-01], #7 `-s`[A-02], #8 `>` 리다이렉션[A-03, `dontAsk` 일반 거부·파일 미생성, `deny *>*` 일치 여부는 메시지로 미구분], #9 `get pods,cm`[A-05], #10 `Read` 도구 미제공[A-06]). 지침 적재: AIOps 예 / 상위 개발 지침 아니오. 저장 기록 IPv4·사용자 경로 0건, CR 0. `DRY-RUN` 카운터 2/2 사용(`S1-db`·`S4-egress` 각 0/2) |

- **남은 한계**: ① `ai-reader`는 `can-i get pods/log yes` 요구와 `masked-logs.sh` 구조상 RBAC 수준에서는 원문 로그 조회 권한을 가지므로, AI의 원문 로그 차단은 `aiops/.claude/settings.json` 거부와 마스킹 래퍼에 의존한다(G-03). ② Windows NTFS에서 Git Bash `chmod 600`이 적용되지 않아(`-rw-r--r--` 표시) 토큰 파일 보호는 사용자 프로필 폴더 ACL에 의존한다. ③ `claude -p`는 `aiops/` 작업 공간 신뢰가 없으면 `allow`를 모두 무시하며(1회차 실패), `ai-diagnose.sh`는 신뢰 상태를 사전 검사하지 않으므로 사용자 `~/.claude.json`의 신뢰 기록 유지가 전제된다. 진단 세션에는 자동 메모리(`MEMORY.md`, 개발용 메모 3줄, 비밀 없음)도 적재된다. ④ 마스킹은 정규식 기반이라 키 이름 없는 비정형 비밀·Base64 인코딩·여러 줄 PEM 본문은 놓칠 수 있다. ⑤ SSH는 `50-cloud-init.conf`(0600)를 열람하지 못했고 `MaxAuthTries 3`의 실효 값은 시험하지 않았다(설정 파일 근거만).

**AI 활용**: Gemini 호출 010이 `scripts/masked-logs.sh`·`scripts/ai-diagnose.sh`·`mark.sh` 라벨 초안을 작성했고, Claude가 `shellcheck` 2건·`mark.sh` 절대 경로 출력·`claude` stdin 미차단·문장형 `token` 과마스킹·자가 시험 사설 IP 리터럴 5건을 수정했다. Claude 단독 작성 RBAC·AIOps 설정은 Gemini 교차 검토 2회 — 호출 009(`docs/reviews/P3-gemini-review.md`)의 `pods/log` `get` 한정(G-03)·PDB `AlwaysAllow`(G-06)·HPA/메트릭 읽기(G-13)·증거 보강(G-11)과 호출 011(`docs/reviews/P3-aiops-gemini-review.md`)의 `-o go-template-file` 로컬 파일 읽기(A-01)·`-s` 토큰 유출(A-02)·요청 경로 `ClusterIP 8000` 오류(A-09)·앱 DB 오류 로그 부재(A-10) 지적을 반영해 적용 전 수정했다.

---

## 5. 부하·페일오버·SLO·RPO/RTO 측정

> 5-1·5-2는 P2 실측(2026-12-10), 5-3은 P3 실측(2026-12-10), 5-4~5-6은 P4-상 실측(2026-12-11 UTC, KST 12일), 5-7은 P4-하 실측(2026-12-11 UTC, KST 12일), 5-8은 P4-하 실측(2026-12-12 UTC).

### 5-1. 서비스 경로·관측 기반 동작 확인 (D-05)

근거: `evidence/P2-service-verify.txt` 1~6절.

| 확인 항목 | 결과 |
|---|---|
| 배포 전 로컬 시험 (`tests/app-local-test.sh`, 더미 DB·Valkey) | 기능 8항목·장애 3항목 통과, 컨테이너 로그에 더미 시크릿 노출 0건 |
| 의존성 장애 시 첫 응답 (로컬) | Valkey 장애 9,925 ms → **614 ms**(redis-py 기본 재시도 끔) / DB 장애 8,036 ms → **2,092 ms**(재연결 1회) 후 이어지는 요청은 회로 차단기로 약 80~130 ms |
| 이미지 | `{{DH_USER}}/patchstep-api:4f45b04`(커밋 SHA 태그, User 10001) — `trivy image` OS CRITICAL 13·HIGH 203(S5 '전' 의도), 앱 의존성 0건, 시크릿 0건 |
| 전체 경로 `edge-nginx → Envoy NodePort 30080 → patchstep-api → valkey / Service/mariadb → MariaDB` | `/api/v1/manifest`·`/api/v1/worlds`·`/healthz`·`/metrics` 모두 200, `cache_source` db → valkey 전환, `/fault_injection`·`/docs`는 외부 404 |
| Envoy Service | `type=NodePort`, `externalTrafficPolicy=Cluster`, 80 → nodePort 30080 → 10080, 프록시 2/2 |
| `X-Cache-Status` | 미출력 — S2 '전' 상태(`cache_enabled=false`)라 `$upstream_cache_status`가 비어 Nginx가 헤더를 생략(정상). S2 '후'에 MISS/HIT 확인 |
| 관측 기반 | kube-prometheus-stack 94.6.0(worker-1)·metrics-server 3.13.1(worker-2) — Prometheus 수집 대상 12개 잡 모두 up(VM node-exporter 2대·앱 ServiceMonitor 2파드 포함) |
| 메모리 (상한 85%) | control 44.6% · worker-1 39.0% · worker-2 16.0% · edge 15.5% · DB 19.2% (`node_memory_MemAvailable_bytes` 기준) |

### 5-2. S1-1 워커 노드 급정지 — `worker_size` 1→2 전후 (D-06)

근거: `evidence/S1-node-failover.txt`, `scenarios/S1-outage/curl-before.log`·`curl-after.log`·`timeline.csv`.

**측정 방법**: 본인 PC에서 1초 주기 `curl`(`--max-time 2`)로 `GET /api/v1/manifest`를 호출하면서 콘솔에서 워커 VM을 Stop했다가 약 2분 30초~3분 뒤 Start했다. 개선 전후 모두 진입점을 `control-1:30080` 한 곳으로 고정(`sync-endpoints.sh --mode=s1-pin`, upstream 파일 해시 동일)하고 캐시·stale을 끈 상태에서 쟀다. 개선은 `.tf`의 `worker_size` 기본값 1 → 2 변경이며, plan은 `~ update in-place`(`size 1 -> 2`, 0 add / 1 change / 0 destroy)였다.

| 항목 | 개선 전 (워커 1대, worker-1 정지) | 개선 후 (워커 2대, worker-2 정지) |
|---|---|---|
| 첫 실패 → 정상 응답 회복 | 246.5초 (VM Start 후 59.1초에 회복) | **46.2초** (VM이 꺼진 채 회복, 목표 ≤ 90초) |
| 장애 구간 실패 요청 | 213건 / 213건 (000 23·502 190) | 18건 / 27건 (000 17·503 1) |
| 회복 조건 | VM 재시작(사람 조치) | 노드 NotReady 판정 → 엔드포인트 자동 제외 |
| 첫 실패 → NodeNotReady | 48초 | 46초 |

**해석**: 워커가 1대일 때는 API·Envoy·Valkey가 모두 한 VM에 있어 그 VM이 서비스 전체의 SPOF였다. 워커 2대로 늘리고 API·Envoy를 노드별 1개씩 배치하자, 정지한 노드가 NotReady로 판정되는 순간(10:24:35Z, curl 연속 200 시작과 같은 초) 남은 노드의 파드만 응답해 사람 조치 없이 회복됐다. 남은 46초의 부분 실패는 쿠버네티스 노드 감시 유예 시간에 묶여 있으며, S1-3(Nginx `stale`·`max_fails=1 fail_timeout=5s`)에서 줄인다.

**측정 중 발견한 문제**: 워커를 늘린 뒤 `rollout restart`를 하자 API 2개·Envoy 2개가 모두 새 worker-2에 몰렸다. 분산 규칙(`ScheduleAnyway`)이 롤링 중 남아 있던 이전 버전 파드까지 세었기 때문이며, `matchLabelKeys: [pod-template-hash]`와 `nodeTaintsPolicy: Honor`를 추가해 측정 전에 바로잡았다(그대로 쟀다면 개선 효과가 없는 것으로 측정됐을 것이다, `ai-log.md` P2).

### 5-3. 관측·SLO·알림 기반 (D-08)

근거: `evidence/P3-observability-slo.txt` 1~7절, `k8s/observability/slo-rules.yaml`, `tests/slo-rules.test.yaml`, `docs/reviews/P3-gemini-review.md`.

`PrometheusRule/patchstep-slo`(`monitoring` ns)에 기록 규칙 8개와 알림 3종을 단일 그룹(`patchstep-slo`, `interval: 15s`)으로 배치했다. 처음에 기록 규칙과 알림을 별도 그룹으로 나눴을 때 독립 평가 시차 때문에 단위 시험 24분 시점 번레이트 값이 실행마다 `25.11%`/`26.79%`로 달라져, 한 그룹에 순차 배치해 3회 연속 `26.79%`로 고정했다(`evidence/P3-observability-slo.txt` 2절). SLI는 사용자 경로(`/api/v1/.+`)만 집계하며 `/healthz`·`/metrics`·`/fault_injection`과 4xx는 제외한다.

**기록 규칙 8개 (SLI 정의) 및 알림 3종 (`k8s/observability/slo-rules.yaml`)**

| 구분 | 이름 | 정의·조건 | `for` / 예상 탐지 시간 계산 근거 (실측 상태) |
|---|---|---|---|
| 기록(5개) | `sre:http_requests:rate5m`, `sre:http_errors:rate5m`, `sre:sli_availability:ratio_rate{5m,15m,1h}` | `/api/v1/.+` 5분 요청률·5xx 에러율(`or vector(0)`), 5m·15m·1h 가용성 SLI(`retention: 2d`로 30일 대신 1h 창) | — |
| 기록(3개) | `sre:sli_latency_p95:seconds_rate5m`, `sre:valkey_hit:ratio_rate5m`, `sre:pod_transmit_bytes:rate1m` | `/api/v1/.+` 5분 p95 지연, Valkey `hit/(hit+miss)`(분자 `or vector(0)`), `patchstep` 파드별 1분 송신 B/s | — |
| 알림 | `PatchstepAvailabilityBurnRateHigh` | 15m·5m 에러율 모두 `> 7.2%`(SLO 99.5% 번레이트 14.4배; 3분 장애 창에 맞춰 15m/5m 창 사용) | `1m` / 단위 시험(합성 시계열): `/api/v1` 전부 503 시작 20m → Firing **22m30s**(150초, `group_wait 10s` 별도) (장애 실측: S1-4 개선 전 주입 +123초 pending·**+183초 firing**, 5-5절·`evidence/S1-db-rpo-rto.txt` 2-6절) |
| 알림 | `PatchstepMariaDBHostDown` | `up{job="db-mariadb-node"} == 0 or absent(up{job="db-mariadb-node"})` | `30s` / 다음 수집 `≤ 30s` + `scrape_timeout ≤ 10s` + `for 30s` + 평가 `≤ 15s` + `group_wait 10s` ≈ **1.6분** (S1 DB 소실 실측: T0+43초 pending·**T0+75초 firing**, 예상 1.6분 이내 — 5-6절·`evidence/S1-db-rpo-rto.txt` 3-2절) |
| 알림 | `PatchstepEgressSpike` | 파드별 `rate(container_network_transmit_bytes_total{namespace="patchstep"}[1m]) > 1 MiB/s` (S2 피크 추정 최대 0.53 MB/s) | `30s` / S4 모의 송신 2 MiB/s 기준 임계 돌파 ~30s + `for 30s` + 평가 `≤ 15s` + `group_wait 10s` ≈ **1.5분** (S4 실측: T0+31초 pending·**T0+61초 firing**, 예상 ≈1.5분 및 목표 ≤ 2분 이내, 같은 시각 API·Valkey 파드 무알림·오탐 없음 — 5-7절·`evidence/S4-egress-rotation.txt` 1절) |

- **단위 시험·적용·수집 주기 실측**: `promtool check rules` 11규칙 `SUCCESS`, `promtool test rules`(합성 시계열) **6그룹 전부 `SUCCESS`**(초기 3그룹: MariaDB 90s Firing·Egress 2 MiB/s 195s Firing 및 350 KB/s 미발화·BurnRate 22m30s 16.71%/24m 26.79% + 교차 검토 추가 3그룹: `MariaDB absent` 45s Firing·`Valkey allMiss=0`·`bypassOnly=[]`). 적용 후 Prometheus `/api/v1/rules` 11/11 `health=ok`·알림 3종 `inactive`(`evalTime 0.0028s`), Alertmanager는 `helm upgrade kps`(REVISION 2, 17초, 파드 재시작 0) 37초 뒤 `group_wait: 10s` 반영 및 `Watchdog` active로 수신 경로 확인, Grafana `ConfigMap/patchstep-slo-dashboard`(패널 11·PromQL 15) 사이드카 자동 로드 `200 OK`(화면 확인 후 5xx 1분 식 `or vector(0)`·축 범위 보완; `grafana` 컨테이너 메모리 `362Mi`, 1시간 최대 `392.6Mi / 512Mi` 약 77%, 초기 파드 합계 오독 정정). 교차 검토 반영(G-10 Valkey 분자 `or vector(0)`, G-14 MariaDB `absent`·`scrape_timeout 10s`) 재적용 67초 뒤 11/11 `health=ok` 확인. Prometheus targets API 실측 수집 주기: cAdvisor **`10s`**(timeout `10s`), `db-mariadb-node`·`edge-nginx-node` **`30s`**(timeout `10s`), `patchstep-api` **`15s`**(timeout `10s`).

**가용성 SLO 측정 — 엣지 경유 정상 조회 10분 (`evidence/P3-observability-slo.txt` 5절, 2026-12-10 11:43:54Z~11:53:54Z)**

| 항목 | 측정 방법·창 | 실측값 | 목표·비고 |
|---|---|---|---|
| 엣지 경유 1초 주기 호출 | `/api/v1/manifest`·`/api/v1/worlds` 동시 10분(`s1-curl-loop.sh`) | 총 **1,150건**(각 575건), 비-200 **0건** | 엣지 p50 `20.5`/`21.0 ms`, p95 `40.1`/`36.6 ms` |
| 가용성 SLI (`5m`·`15m`·`1h`) | PromQL(11:54:21Z) 및 10분 최솟값 | 모두 **`1`** (`min_over_time[10m] = 1`) | **SLO ≥ 99.5% 충족** (장애 시 변화는 5-5 참조) |
| 앱 처리 지연 p95 | `sre:sli_latency_p95:seconds_rate5m` | **`9.7 ms`** (`0.00968 s`, 10분 최대 `19.8 ms`) | 목표 `< 250 ms` 이내 |
| Valkey L2 히트율 · 송신량 | `sre:valkey_hit:ratio_rate5m` · `sre:pod_transmit_bytes:rate1m` | 히트율 **`96.7%`**(`0.9665`) · 10분 최대 **`3.1 KB/s`/파드** | 송신 임계(`1 MiB/s`)의 약 1/335, 오탐 알림 **0건** |
| VM `node_exporter` · 알림 | `up{job=~"edge-nginx-node\|db-mariadb-node"}` · `ALERTS` | VM 2대 `up=1` · `Patchstep.*` **0건** | S1 실측은 5-5·5-6, S4 실측은 5-7 참조(API·Valkey 파드 오탐 없음) |

- **알려진 한계**: 앱 지표 SLI는 앱 파드가 모두 죽으면 실패를 세지 못하므로(S1 워커 급정지) 엣지 `curl` 로그로 보완하며, P4-상에서 S2(480 RPS) 직후 S1(1~5 RPS)을 수행하면 15분 창 분모 희석으로 번레이트 알림이 지연될 수 있어 15분 이상 간격을 둔다(G-09).

**AI 활용**: Gemini 호출 007이 `k8s/observability/grafana-dashboard.json` 초안을 작성했고(PromQL 15개 대조 일치), `slo-rules.yaml`·`kps-values.yaml`·단위 시험은 Claude가 단독 작성했다. Claude는 단위 시험 중 그룹 분리 흔들림을 적발해 단일 그룹으로 합쳤고, 적용 후 화면 확인에서 과제문 표의 5xx 식 `or vector(0)` 누락·축 범위·Grafana 메모리 오독을 정정했다. Gemini 교차 검토(호출 009, `docs/reviews/P3-gemini-review.md`)가 Valkey 전원 miss 빈 벡터(G-10)·MariaDB `absent` 및 `scrape_timeout` 누락(G-14)·S2 직후 15분 창 희석(G-09)을 적발해 반영했으며, G-10의 cAdvisor 수집 주기 30s 가정은 targets API 실측(`10s`)으로 기각했다.

### 5-4. S2 성장 — 480 RPS 부하와 이중 캐시 전후 (D-10)

근거: `evidence/S2-load-cache.txt` 0~8절, `scenarios/S2-growth/timeline.csv`, `docs/reviews/P4-gemini-review.md`, `terraform/variables.tf`, `k8s/patchstep/values.yaml`, `tests/k6-s2.js`, `ai-log.md` [P4].

**측정 정의 (`evidence/S2-load-cache.txt` 0~1절, 교차 검토 014 H-03·H-04 고정)**: `loadtest` 네임스페이스 k6 Job(`grafana/k6:2.4.0@sha256:d41bb79c…a7e276`, `worker-1` `role=core-ops`)에서 `tests/k6-s2.js`를 실행했다. 부하는 `ramping-arrival-rate`로 `0→40→120→240→480 RPS`(각 1분) → `480 RPS` 3분 유지(피크) → 30초 감소, `maxVUs 120`(설계 `10→30→60→120 VU`를 VU당 초당 4요청으로 환산), 요청 `timeout 2s`, 경로 `/api/v1/manifest` 80%·`/api/v1/worlds` 20%다. 피크 창은 k6 컨테이너 실제 시작(`startedAt`) `+240초 ~ +420초`(근사값, 초기화 수 초 포함)로 두고 Prometheus는 창 끝 시각에서 `[180s]` 범위로 조회한다. 이중 캐시 히트율은 `(k6 피크 X-Cache-Status HIT + 앱 increase(patchstep_cache_requests_total{result="hit"})[피크 창]) / k6 피크 총 요청`으로 고정했다(k6 본문 `cache_source`는 L1 HIT에도 최초 원천 값이 남아 계산에서 제외). 사전 준비로 `VALKEY_BYPASS: "true"` 커밋(`fb12aea`)을 Argo CD로 동기화하고, `terraform.tfvars` `http_allowed_cidrs`에 워커 2대 `/32`를 추가(`edge_config_apply` 교체 5초, `2026-12-10T17:10:51Z~56Z`, Conftest 9/9)해 Calico `natOutgoing` 경유 80/tcp 통신을 열었다.

**개선 전 결과와 병목 (`2026-12-11T15:01:28Z ~ 15:08:58Z`, 449.7초)**: `cache_enabled=false`·`stale_enabled=false`·`VALKEY_BYPASS=true`·replicas 2 고정(HPA 없음) 상태에서 피크 평균 **435.7 RPS**(목표의 90.8%, `dropped_iterations=7,981`, `Insufficient VUs` 경고), 피크 **p95 348.0 ms**(성공 응답만 p95도 348.0 ms, 목표 250 ms 초과), 실패율 **0.000%**(2xx 78,418건, 비200·연결실패 0건)로 임계값 미달(종료 코드 99)이었다. **계획 가설("DB CPU 포화")과 달리 실제 병목은 API 파드 CPU였다.** DB VM CPU는 피크 최대 **13.2%**(평균 12.5%)에 머문 반면, `patchstep-api` 파드 2개가 모두 CPU limit `500m`에 붙어 스로틀링(합 최대 **0.999 core**, 파드별 `0.500`/`0.499 core`, `kubectl top` 482~501m)됐다. 매 요청마다 DB 조회·HMAC 응답 서명·JSON 직렬화를 수행해 앱 CPU가 처리량 상한을 결정했다(앱 측 p95 `0.246 s`와 k6 p95 `0.348 s`의 약 100 ms 차이는 엣지·Envoy·대기열 구간으로 추정, 구간별 미분해). 부하 중 `patchstep` ns 송신 최대 `0.71 MB/s`(임계 `1 MiB/s` 미만, 알림 0건), 파드 재시작 0건.

**개선 내용 및 개선 후 2회 결과 (`evidence/S2-load-cache.txt` 3~5절)**: ① GitOps(`k8s/patchstep/values.yaml` 커밋 `01c5a3f` push → Argo CD 약 208초 뒤 자동 동기화): `VALKEY_BYPASS: "false"`(L2 TTL 30s)와 `hpa.enabled: true`(min 2 / max 4 / CPU 50% of requests `100m`)를 반영했다. 전환 중 `min spec.replicas observed=2`(교차 검토 G-02 `ignoreDifferences` 확인), HPA `cpu: 5%/50%` 수집 정상. ② Terraform(`terraform/variables.tf` `cache_enabled` default `false → true`, 같은 커밋 `01c5a3f` — 교차 검토 H-06): `plan`은 `edge_config_apply` 교체 1건(인스턴스·CKS no-op), Conftest **9/9 통과**, `apply` 6초(`15:20:06Z~12Z`)로 `proxy_cache_valid 200 15s`·`proxy_cache_lock on`을 적용(`stale_enabled=false` 유지)하고 엣지 `MISS→HIT→EXPIRED`와 앱 Valkey `miss 2·hit 1`을 확인했다. 이후 안정화 반복까지 **2회 측정**(1회차 `15:22:01Z~15:29:31Z`, 2회차 `15:37:39Z~15:45:09Z`) 모두 Job Complete·임계값 전부 `PASS`로 재현성을 확인했다(종료 `15:45:18Z` 뒤 15분 이상 대기 후 S1 착수 — G-09).

| 지표 (피크 3분 기준) | 목표 | 개선 전 | 개선 후 1회차 | 개선 후 2회차 | 판정 |
|---|---|---|---|---|---|
| 피크 평균 RPS (`dropped_iterations`) | 480 | 435.7 (`7,981`) | **480.0** (`0`) | **480.0** (`0`) | **충족** |
| 피크 p95 지연 (k6) | < 250 ms | 348.0 ms | **1.9 ms** | **1.9 ms** | **충족** |
| 피크 실패율 | < 0.5% | 0.000% | **0.000%** | **0.000%** | **충족** |
| 이중 캐시 히트율 (L1+L2) | ≥ 92% | 0% | **99.97%** (L1 99.89%) | **99.96%** (L1 99.90%) | **충족** |
| DB VM CPU 최대 (평균) | — | 13.2% (12.5%) | 4.7% (1.1%) | 4.5% (1.0%) | — |
| API 파드 CPU 합 최대 | — | 0.999 core (포화) | 0.011 core | 0.010 core | — |
| DB 조회 (Valkey miss) / 요청 1,000건 | — | 1,000 | 0.27 | 0.27 | — |
| HPA 복제본 (`min 2 / max 4`) | 2~4 | 2 (HPA 없음) | 2 (확장 없음) | 2 (확장 없음) | 한계 |

- **판정 및 요청 1,000건당 비용(추정·하한값)**: 피크 480 RPS·p95 < 250 ms·실패율 < 0.5%·이중 캐시 히트율 ≥ 92% **목표 4개를 모두 충족**했다(개선 후 480 RPS는 시험 상한이지 포화점이 아니므로 처리 용량은 "480 RPS 이상"으로 표기). 비용 산출식 `월 비용 / (지속 처리량 RPS × 730 h × 3,600 s / 1,000)`에 계획 시점 추정 월 비용(상시 8/16 구성 약 `$160.94/월`, **추정**)을 대입하면 개선 전 `435.7 RPS`(월 약 11.45억 건)는 **`$0.0001406 / 1,000건`(추정)**, 개선 후 `480.0 RPS`(시험 상한, 월 약 12.61억 건)는 **`$0.0001276 / 1,000건 이하`(추정)**로 동일 인프라에서 처리량 최소 `+10.2%`, 1,000건당 비용 최소 **`-9.2%`(하한값)** 감소했다(포화점 미측정이라 실제 절감은 더 큼).
- **한계**: ① **HPA 미확장** — L1이 피크의 99.89~99.90%를 흡수해 앱 도달 부하가 초당 약 0.5건(API CPU `4~6%/50%`)에 그쳐 `SuccessfulRescale`이 없었다(H-03 예상 일치; HPA 임계 인위 조정 없음). 설정·지표 수집 정상(`TARGETS <unknown>` 해소)까지만 증명하고 확장은 미실측으로 둔다. ② **k6 코로케이션 경합** — k6가 `worker-1`에서 API 1·Envoy 1·Valkey·관측 스택·Argo CD와 같은 노드를 쓴다(H-01). 다만 k6 CPU는 개선 전 최대 278m(limit `1000m`의 28%)·개선 후 최대 295m, `worker-1` 메모리는 65~70%(가드 85% 미만)로 발생기 포화는 없었다. ③ **비용 단가 잠정성** — 공식 클라우드 단가 기반 FinOps 확정은 사용자 결정으로 범위에서 제외했다(`docs/PROGRESS.md` 결정 10, 7장 머리말) — 위 비용은 계획 추정 단가 기반 추정·하한값으로만 읽는다.

**AI 활용**: Gemini 호출 013이 `tests/k6-s2.js`·`tests/k6-job.yaml`·`scripts/s2-run-k6.sh`·`mark.sh` 라벨 초안을 작성했고, Claude가 `--no-usage-report`·성공 응답만 피크 p95·이미지 digest 고정·`Request Failed` 경고 요약 함수를 보완했다(`ai-log.md` [P4]). Claude의 `cloud-init.tftpl`·`VALKEY_BYPASS`·k6 수정분은 Gemini 교차 검토(호출 014, `docs/reviews/P4-gemini-review.md`, 채택 8·부분 4·기각 0)를 거쳐 k6 CPU limit `1000m`·코로케이션 주석(H-01), 이중 캐시 히트율 식(H-03), 컨테이너 `startedAt` 피크 창(H-04), `cache_enabled` `.tf` default 커밋(H-06), `after` 2회 안정화 반복(H-07)을 적용 전 반영했다.

### 5-5. S1-3·S1-4 파드 페일오버와 Nginx stale·upstream 전후 (D-07)

근거: `evidence/S1-db-rpo-rto.txt` 1~2절, `scenarios/S1-outage/timeline.csv`, `terraform/variables.tf`, `ai-log.md` [P4].

**S1-3 파드 페일오버 (`evidence/S1-db-rpo-rto.txt` 1절)**: S2 이후 L1 캐시가 켜져 있으므로, `proxy_cache_bypass $arg_nocache`(`X-Cache-Status: BYPASS`)로 L1을 건너뛰어 실제 앱 파드까지 도달하는 `/api/v1/manifest?nocache=1` 경로(1초 주기, `--max-time 2`)로 측정했다. `patchstep-api` 2파드(`worker-1`·`worker-2` 각 1, `PDB minAvailable: 1`) 상태에서 `2026-12-11T16:00:42Z`(timeline 주입 `16:00:41Z`)에 `worker-2` 파드를 삭제하자 대체 파드(`worker-2`) Ready까지 **7.8초**(`16:00:49Z`, 목표 **< 30초 충족**) 걸렸다. `16:00:22.009Z ~ 16:02:21.810Z`(119.8초) 동안 115건 전부 **`200/BYPASS`(실패 0/115**, 최대 응답 `0.094초`)로, 삭제 대상 파드가 종료 신호와 함께 엔드포인트에서 빠져 무중단이 유지됐다.

**S1-4 Nginx `stale`·`upstream` 전후 비교 (`evidence/S1-db-rpo-rto.txt` 2절)**: 같은 3분 장애 창(`POST /fault_injection {"mode":"error","scope":"all","duration_s":180}`, Valkey `fault:global`로 API 2파드 모두 `/api/v1/*` 503)에서 캐시 대상 `/api/v1/manifest`를 1초 주기 약 260초 호출했다. `HTTPRoute`가 `/fault_injection`을 노출하지 않으므로 `kubectl -n patchstep port-forward svc/patchstep-api 18000:8000`으로 주입하고, HTTP `200` + 응답 `expires_at` 확인 시에만 `timeline.csv`에 `주입`을 기록했다. 개선 전 1차 시도(`16:05:00Z`)는 Claude 절차 오류로 엣지(80) 경유 주입을 보내 HTTP `404`였는데도 확인 없이 진행해 장애가 주입되지 않았으며(248건 전부 200), `[무효]` 표기와 `curl-stale-before-invalid.log`로 분리해 비교에서 제외했다. 개선은 `terraform/variables.tf` 기본값 3개(`stale_enabled` `false→true`, `upstream_max_fails` `3→1`, `upstream_fail_timeout` `"30s"→"5s"`, `.tf` 커밋 `16625be`)를 변경해 반영했다. `plan`은 `edge_config_apply` 교체 1건(VM·CKS 변경 0건), Conftest **9/9 통과**, `apply` 성공(`rc=0`) 후 `nginx -T`에서 `max_fails=1 fail_timeout=5s`·`proxy_cache_use_stale`·`proxy_cache_background_update on`과 예열(`STALE→HIT`)을 확인했다.

| 항목 (같은 3분 장애 창, `/api/v1/manifest` 1초 주기) | 개선 전 (`stale off`, `3/30s`, 주입 `16:11:26.882Z`) | 개선 후 (`stale on`, `1/5s`, 주입 `16:24:02.157Z`) |
|---|---|---|
| 장애 창 요청 (`0~180초`) | 169 | 171 |
| 장애 창 실패 (비 200) | 158 (93.5%) | **0 (0.0%)** |
| 장애 창 응답 구성 | `HIT 11 · 502 153 · 503 5` | **`HIT 10 · STALE 161`** |
| 창 종료 뒤 실패 | 21 (`+201.9초`까지) | **0** |
| 사용자 체감 중단 시간 | 190.5초 (`16:11:39.347Z ~ 16:14:49.886Z`) | **0초** (창 내 200 중앙값 `0.0135초`·최대 `0.074초`) |
| API가 받은 5xx (180초 증가량) | 14.3 | 61.1 |

- **해석**: ① 개선 전(`3/30s`)은 주입 `+12.5초`까지 남은 L1 캐시만 `HIT`된 뒤, 두 upstream이 503을 3회 내면 30초간 제외(`no live upstreams` → `502`)됐다. 장애 종료 뒤에도 마지막 `fail_timeout 30s`가 끝날 때까지 약 22초(`+201.9초`까지) 502가 21건 더 이어졌고, `stale`이 꺼져 캐시에 남은 직전 응답을 내주지 못했다. ② 개선 후 API 5xx 증가량이 더 큰 것(`14.3`→`61.1`)은 `1/5s`와 백그라운드 갱신으로 엣지가 원천 회복을 더 자주 재시도했기 때문이며(개선 전에는 30초씩 upstream을 내려 원천 요청 자체가 적음), 원천 부하는 여전히 초당 1건 미만이다. 실패 158→0·`STALE` 161건으로 **D-07 기준을 통과**했다.
- **번레이트 알림(`PatchstepAvailabilityBurnRateHigh`) 관찰 (`evidence/S1-db-rpo-rto.txt` 2-6절)**: 개선 전은 `pending 16:13:30Z`(주입 `+123초`) → `firing 16:14:30Z`(`+183초`) ~ `16:19:00Z`로, `for: 1m`과 5분 창 지연 때문에 장애 창 종료 무렵 통지됐다(교차 검토 G-09 일치). 개선 후에도 사용자 실패가 0건인데 `pending 16:24:30Z`(`+28초`) → `firing 16:25:30Z`(`+88초`) ~ `16:33:00Z`로 알림이 울렸다. SLI가 원천(API 파드) 기준이라 엣지가 보낸 소수의 백그라운드 갱신이 전부 503이면 원천 가용성이 0%로 계산되기 때문이다(원천 장애 자체는 맞으나 사용자 체감과는 괴리 — 엣지 로그 기반 사용자 SLI 분리 후보). 또한 개선 후 시험이 개선 전 약 13분 뒤라 15분 창에 개선 전 실패가 남아(`ratio_rate15m = 0.333`) 개선 후 알림 시각은 동일 조건 비교가 아닌 참고값으로만 쓴다.
- **한계**: `proxy_cache_use_stale`에는 응답 시간 상한이 없어 장애 중 새 패치를 배포하면 복구될 때까지 직전 캐시된 옛 매니페스트가 반환된다(잔존 위험).

**AI 활용**: Claude가 S1-4 개선 전 1차에서 엣지 경유 `POST /fault_injection` 404 절차 오류를 냈으나, 실패 0건 모순을 자체 점검에서 적발해 `timeline.csv`에 `[무효]`를 남기고 `port-forward`·HTTP 200/`expires_at` 확인 절차로 바로잡았다(`ai-log.md` [P4]).

### 5-6. S1 MariaDB VM 소실 — 오프사이트 백업 RPO와 복구 RTO, AIOps 진단 (D-07)

근거: `evidence/S1-db-rpo-rto.txt` 3절, `scenarios/S1-outage/timeline.csv`, `scenarios/S1-outage/ai-diagnosis-1.md`, `ai-log.md` [P4].

**백업 방식과 사전 준비 (`evidence/S1-db-rpo-rto.txt` 3-0~3-1절)**: `ai-reader` 2시간 토큰을 재발급(`2026-12-11T19:50Z`, `can-i` 기대값 일치, `get secrets`는 사람이 별도 터미널에서 확인)하고 `plan -destroy -target=module.db_mariadb`(2 to destroy, `expunge=true`)를 사전 확인했다. 백업은 본인 PC(`~/dr-backup`, 저장소 밖)에서 `scripts/backup.sh`로 DB VM의 root 래퍼 `patchstep-db-backup`을 SSH 호출해 `.sql.gz`·`.sha256`·`.meta`(행 수·`data_sha256`)를 회수·검증한다. 같은 시작 시각(`t0 = 20:59:00Z`)에서 15분 주기(`20:59:00Z`, rows=3)와 5분 주기(`20:59:02Z` rows=3 → 더미 1 `9.9.1` 투입 `20:59:27Z` → `21:04:02Z` rows=4, `data_sha256=ae261f9723c5…` → 더미 2 `9.9.2` 투입, 확인 `21:04:23Z`)를 수행했다. 시도 1~3은 더미 1이 다음 5분 백업 전에 들어가지 않아 무효(`~/dr-backup/old/` 보관)로 하고 시도 4를 채택했다 — 시도 1·2는 Claude가 투입 시각만 알리고 기다리는 방식이라 사용자 투입이 없었고, 시도 3은 사용자 창이 cmd라 PowerShell 명령이 실패한 데다 `Read-Host`로 받으려던 `X-Deploy-Token`이 화면에 출력된 적 없는 값이었다(Claude 안내 오류). 시도 4에서도 Claude가 준 `patch_version` `9.9.1-dr`이 앱 정규식에 걸려 422가 났으나 같은 창 안에 `9.9.1`로 고쳐 투입했다.

**소실·감지·AI 진단·복구 타임라인 (`evidence/S1-db-rpo-rto.txt` 3-2~3-6절, 2026-12-11 UTC)**

| 구간 | 시각 (UTC) | T0 기준 | 상세 |
|---|---|---|---|
| T0 `destroy` 시작 | `21:04:29.664Z` | `0` | `terraform destroy -target=module.db_mariadb` (`expunge=true`) |
| `destroy` 완료 | `21:04:45Z` | `+16초` | `2 destroyed` (VM 15초, `db_firewall_policy` 0초) |
| 사용자 첫 실패 | `21:04:47.556Z` | `+18초` | `/api/v1/manifest?nocache=1` 1초 `curl` 첫 비-200(`000`) |
| 알림 `pending` / `firing` | `21:05:13Z` / `21:05:44Z` | `+43초` / `+75초` | `PatchstepMariaDBHostDown` (`T0+2.5분` 내 발화, 대체 경로 불필요) |
| AI 진단 (`S1-db` 1/2회) | `21:06:57Z ~ 21:07:25Z` | `+2분 28초 ~ +2분 55초` | `ai-diagnose.sh` **28초** (`exit 0`, 상한 120초) |
| `plan` 완료 | `21:07:00Z` | `+2분 30초` | `2 to add`, Conftest **9/9 통과** |
| `apply` | `21:07:53Z ~ 21:08:15Z` | `+3분 24초 ~ +3분 45초` | VM 생성 22초, `2 added` |
| `restore.sh` (`MATCH`) | `21:08:20Z ~ 21:09:56Z` | `+3분 50초 ~ +5분 27초` | 96초, 로컬 `sha256` OK·`.meta` 대조 `rows=4/4` 일치 |
| `sync-endpoints.sh` | `21:10:01Z ~ 21:10:08Z` | `+5분 31초 ~ +5분 39초` | 7초, 단계 1·2·3·5 성공(`endpoints/db-mariadb-node` `unchanged`) |
| 첫 200 (시드 데이터) | `21:09:54Z` | `+5분 24초` | 복원 완료 전 새 VM 초기 시드 3행 노출(아래 발견 참조) |
| **T1 복원 데이터 확인(보수적)** | `21:11:23Z` | **`+6분 53초`** | `9.9.1` 포함 4행 확인(`21:10:4xZ` 이전 확인, 정정 행 채택) |

**RPO 비교 및 무결성 (`evidence/S1-db-rpo-rto.txt` 3-6절)**

| 백업 주기 | 마지막 백업 (소실 전 UTC) | 실측 RPO (`T0 − 백업`) | 최악 RPO | 손실 데이터 |
|---|---|---|---|---|
| 15분 | `20:59:00Z` | `5분 29.7초` | `15분` | 더미 2건 (`9.9.1`·`9.9.2`) |
| **5분** | `21:04:02Z` | **`27.7초`** | **`5분`** | 더미 1건 (`9.9.2`, 백업 뒤 투입) |

- **RTO·RPO·무결성·사용자 중단 판정**: 사람 승인 대기(알림 뒤 진단·`plan` 승인 약 38초, `apply` 승인 약 25초)를 포함한 **RTO는 6분 53초(≤ 10분 충족)**, **5분 주기 RPO는 27.7초(최악 5분 ≤ 5분 충족)**다(15분 주기 실측 5분 29.7초는 소실을 `t0+5분`에 둔 결과이므로 주기 비교는 최악 RPO·손실 건수로 본다). `restore.sh` 복원 후 행 수·데이터 해시가 백업 `.meta`와 **100% 일치**(`rows=4/4`, `data_sha256=ae261f9723c5…`, `last_row_time="2026-12-11 20:59:27"`)했다. 첫 200(`21:09:54Z`)은 시드 데이터였고 실제 복원 데이터 첫 확인 시각(`21:10:21Z~21:10:45Z` 사이)을 초 단위로 남기지 못해 `timeline.csv` 정정 행(`21:11:23Z`)을 보수적 T1으로 잡았다. 사용자 관점 `curl`(`/api/v1/manifest?nocache=1`, 402건: `000` 26·`502` 200·`200` 176) 중단 시간은 **306.5초**(`21:04:47.556Z ~ 21:09:54.010Z`, L1 우회 경로라 원천 가용성에 가까움)였다.
- **발견(새 VM 시드 데이터 노출)과 개선 후보 (`evidence/S1-db-rpo-rto.txt` 3-5절)**: 새 VM이 이전과 같은 사설 IP를 받고 `cloud-init`이 초기 시드 3행(`1.0.0`·`1.0.1`·`1.1.0`)으로 MariaDB를 띄우자, API 파드가 `restore.sh` 완료(`21:09:56Z`) 전인 `21:09:54Z`부터 자동 연결해 200을 반환했고 Valkey L2(30초)가 그 시드 값을 `21:10:21Z`까지 유지했다. 개선 후보(미적용): ① 복구 모드에서 `cloud-init` 시드를 끄거나 `restore` 전까지 `ufw` 3306 차단 ② `restore` 직후 Valkey `manifest` 키 삭제 ③ 복구 검증에 "최신 버전 = 백업 `.meta` `last_row` 기준" 추가.
- **AIOps 진단 결과 (`scenarios/S1-outage/ai-diagnosis-1.md` 사람 재확인 절)**: `claude -p`(1/2회)가 **28초** 만에 1순위 가설 "DB VM 소실 또는 닿지 않음(확신도 상)"을 **적중**시켰고(조치 실행 0건, 권한 밖 항목 분리 기재), 두 API 파드 503·`/healthz` 200 근거와 복구 런북 1~6단계 순서가 실제 절차와 일치했다. 다만 사람 재확인에서 **틀린 항목 1건**(검증 6번 `/healthz` `"db"` 값을 `"up"`으로 기재 — 실제 정상값은 `"ok"`)과 **놓친 위험 1건**(같은 IP 재생성 VM의 시드 데이터에 `restore` 전 연결돼 200을 낼 위험)이 확인됐다.

**AI 활용**: Gemini 호출 015가 `scripts/backup.sh`·`scripts/restore.sh` 초안을 작성했고 Claude는 `shellcheck` 2건(SC2029·SC2329) 억제 주석만 보완했다(`ai-log.md` [P4]). 장애 중 AIOps `claude -p`(1/2회)가 28초 만에 원인을 적중했으나 `/healthz` 값 오기와 시드 노출 누락을 사람 재확인으로 보완했고, 준비 중에는 Claude의 더미 투입 안내 방식·오류(시각 통보 후 대기, 터미널 종류 미확인, 토큰 입력 안내, 버전 형식)로 백업 시도 1~3이 무효가 되어 시도 1 시작(19:51Z)부터 시도 4(20:59Z)까지 약 68분이 더 걸렸다.

### 5-7. S4 보안 사고 — 비정상 외부 송신 탐지·증거 보존·1차 차단·시크릿 로테이션 (D-12)

근거: `evidence/S4-egress-rotation.txt` 0~7절, `scenarios/S4-security/timeline.csv`, `scenarios/S4-security/ai-diagnosis-1.md`, `docs/reviews/P4-S4-gemini-review.md`, `k8s/patchstep/templates/networkpolicy-egress.yaml`, `terraform/variables.tf`, `ai-log.md` [P4].

**상황 설정과 개선 전 상태 (`evidence/S4-egress-rotation.txt` 0~1절)**: P1 실측에서 클라우드→PC(VPN) 역방향 TCP 19999가 미도달(`evidence/P0-preflight.txt` 13-3절)로 확인되어, 모의 수신 대상(`mock-sink`, `tests/s4-mock-sink.yaml`, `python:3.13-alpine@sha256:b47659d2…`, `:19999` / `NodePort 31999`)은 Argo CD 관리 밖인 클러스터 안 `mock-sink` 네임스페이스 파드로 배치했다(`21:44Z` 배포, Ready 10초, 자체 확인 `self-test bytes=23`). `ai-reader` 2시간 토큰을 재발급(`21:44:12Z`, `can-i`: `get pods/log/events/networkpolicies` yes, `delete pods`·`exec` no)한 뒤 개선 전 상태를 확인했다 — `patchstep` ns는 `NetworkPolicy` 없음(`No resources found`), `edge-nginx` `ufw`는 `Default: deny (incoming), allow (outgoing)`였다. `T0 = 2026-12-11T21:45:42Z`에 `tests/s4-mock-sender.sh`로 `patchstep` ns `s4-mock-sender` 파드(1초마다 새 연결로 약 `2 MiB` → `mock-sink.mock-sink.svc:19999`, 첫 줄에 더미 키 이름 노출)와 `edge-nginx`(`/dev/tcp`로 1초마다 `1 KiB` → 워커`:31999`, `sudo` 미사용)의 모의 송신을 시작했고, `sink.log`는 `21:45:45Z`부터 매초 `bytes=2097152`(POD)·`bytes=1024`(EDGE)를 수신했다.

**대응 타임라인 (`evidence/S4-egress-rotation.txt` 1~4절, `scenarios/S4-security/timeline.csv`, 2026-12-11 UTC)**

| 단계 | 시각 (UTC) | 상세 |
|---|---|---|
| `T0` 주입 | `21:45:42Z` | 파드(약 2 MiB/s·더미 키 이름 노출) + 엣지(1 KiB/s) 모의 송신 시작 (`sink.log` `21:45:45Z` 수신 시작) |
| 알림 `pending` / `firing` 확인 | `21:46:13Z` / `21:46:43Z` | `PatchstepEgressSpike{pod="s4-mock-sender"}` `T0+31초`/`T0+61초`(5초 조회, `timeline` `감지` 기록 `21:46:54Z`). 같은 시각 API·Valkey 파드 무알림(오탐 없음) |
| AI 진단 (`S4-egress` 1/2회) | `21:46:57Z ~ 21:47:26Z` | `ai-diagnose.sh` **30초**(`exit 0`, 상한 180초, `ai-diagnosis-1.md` 시작 `21:46:56Z`). 차단과 병렬(AI 결과 미대기) |
| 차단 전 증거 보존 | `21:48:02Z ~ 21:48:10Z` | 1차 시도(`21:47:32Z`) tar 심볼릭 링크 오류 실패 → 수정 재실행 **8초** 완료(`timeline` `증거보존` `21:48:10Z`) |
| 1차 차단 ① NetworkPolicy | `21:48:17.9Z` | `helm template … --set networkPolicy.egress.enabled=true \| kubectl apply -f -` (`patchstep-egress-allow` 생성, 0.2초: 기본 egress 거부 + `kube-dns` 53·`valkey` 6379) |
| 1차 차단 ② `egress-db` | `21:48:24.7Z` | `scripts/sync-endpoints.sh --mode=workers --with-db-egress` 완료(7초, 5단계 성공·`patchstep-egress-db` `/32:3306` 적용), 직후 `/healthz` `{"status":"ok","db":"ok","valkey":"ok"}` |
| 1차 차단 ③ Terraform `ufw` | `21:48:33Z` → `21:48:44.7Z ~ 21:48:49.4Z` | `egress_lockdown` `false→true` `plan`(`edge_config_apply` 1건 교체) → Conftest **9/9 통과** → `apply` **4.8초**(`Default: deny (outgoing)`, 53·123·80·443 + CKS 노드 3대 `30080`만 허용). `timeline` `완화` `21:48:50Z` |
| 2차 조치 — 시크릿 로테이션 | `21:51:07Z` 종료 | 사용자 별도 Git Bash에서 `s4-rotate-db-password.sh` 실행(6초, 값 비출력): MariaDB `patchstep_app` `SET PASSWORD` + 신/구 접속 대조 + `Secret/patchstep-secret` 3키(`DB_PASSWORD`·`SIGNING_KEY`·`DEPLOY_TOKEN`) 갱신 |
| 커밋·Argo CD 재배포 | `21:51:35.7Z` → `21:51:57Z` | 커밋 `4e1d26c`(`egress.enabled: true`, `podAnnotations` `secret-rotated-at`, `egress_lockdown: true`) `push` → `refresh=normal`(`21:51:35.9Z`) → `21:51:51Z` `Synced/Progressing` → `21:51:57Z` `Synced/Healthy`(**push 뒤 22초**, 새 파드 2개 `21:51:38Z`·`21:51:47Z` 기동) |
| `복구` 기록 | `21:52:33Z` | 검증 및 `s4-mock-sender.sh stop` 정리 완료 |

**목표 판정표 (`evidence/S4-egress-rotation.txt` 6절)**

| 구간 | 시각 (UTC) | 소요 | 목표·판정 |
|---|---|---|---|
| 주입 → 감지(`firing` 확인) | `21:45:42Z → 21:46:43Z` | **61초** (`pending` +31초) | ≤ 2분 **충족** |
| 감지 → 증거 보존 완료 | `→ 21:48:10Z` | 87초 (1차 실패 약 40초 포함, 재실행 8초) | 차단 전 보존 **충족** |
| 감지 → 1차 차단 완료 | `→ 21:48:50Z` | **2분 7초** (정책 0.2초 + sync 7초 + apply 4.8초) | ≤ 3분 **충족** (AI 미대기) |
| 1차 차단 → 로테이션 종료 | `→ 21:51:07Z` | 2분 17초 (사용자 안내·실행 대기 포함, 실행 6초) | — |
| 로테이션 종료 → 재배포 완료 | `→ 21:51:57Z` | 50초 (2차 조치 전체: 1차 차단 뒤 **3분 7초**) | ≤ 5분 **충족** |
| **감지 → 재배포 완료 (총)** | `21:46:43Z → 21:51:57Z` | **5분 14초** | **≤ 10분 충족** |
| 주입(`T0`) → 재배포 완료 | `21:45:42Z → 21:51:57Z` | 6분 15초 | 참고 |

**검증 결과 (`evidence/S4-egress-rotation.txt` 5절)**

| 검증 항목 | 결과 |
|---|---|
| 파드 → `mock-sink` 수신 (`sink.log`) | 차단 전 157건 → NetworkPolicy 적용(`21:48:18Z`) 뒤 **0건** · 송신 파드 `fail` 124건 |
| 엣지 → `mock-sink` 수신 (`sink.log`) | 차단 전 187건(정책 적용 뒤 `ufw` 전까지 31건 포함) → `ufw`(`21:48:49Z`) 뒤 **0건** · 엣지 `fail` 113건 |
| `21:48:50Z` 이후 `sink.log` 전체 | **0줄** |
| API (`/healthz` · `/api/v1/manifest?nocache=1`) | `{"db":"ok","valkey":"ok"}` · `200` (새 비밀번호로 새 파드 DB 접속) |
| 무인증 / 옛 / 새 `DEPLOY_TOKEN` `POST /api/v1/manifest` | 무인증 **401** / 옛 토큰 **401** / 새 토큰 **201** (더미 `9.9.3` 추가, 사용자 PowerShell) |
| 옛 DB 비밀번호 | **`Access denied`** (`s4-rotate-db-password.sh` 성공 조건) |
| Argo CD 동기화·정책 인수 | `Synced/Healthy`(`operation Succeeded`), `patchstep-egress-allow`에 추적 ID 부착·인수(prune 없음) |
| 엣지 → Ubuntu 미러 80 (S5 `apt` 경로) | **`200`** (`archive.ubuntu.com` `dists/noble/Release`) |

- **증거 보존 (`evidence/S4-egress-rotation.txt` 2절)**: `s4-preserve.sh`가 원본 41개(`edge` `ufw.log`·nginx 로그·`/etc/nginx`·`/etc/patchstep`·`ufw status`, `patchstep` 파드 로그 4·pods/events/netpol YAML, `sink.log`)와 `SHA256SUMS.txt`를 저장소 밖 PC 원본 폴더에 저장하고, 마스킹 사본(`evidence/s4-preserved/`, 텍스트 40개 + `SHA256SUMS.txt`, 1 MiB 초과 `patchstep.log`는 마지막 5,000줄만)을 생성해 잔존 유출 검사 PASS(IPv4 0·더미 키 패턴 0)와 `s4-mock-sender.log` 첫 줄 `"21:45:41Z leak ****"` 마스킹을 확인했다. 1차 시도(`21:47:32Z`)는 엣지 `/etc/nginx` tar의 절대 경로 심볼릭 링크(`sites-enabled → sites-available`)를 Windows Git Bash가 생성하지 못해 실패했으며, 심볼릭 링크 오류만 경고로 넘기도록 고쳐 재실행했다(약 40초 지연). 커밋 전에는 작업 규칙(`.env` 패턴 열람·커밋 금지)에 따라 마스킹 사본의 `patchstep.env`·`patchstep.env.bak` 2개를 삭제했다(원본·해시는 원본 폴더·`SHA256SUMS.txt`에 보관).
- **AIOps 진단 결과 (`scenarios/S4-security/ai-diagnosis-1.md` 사람 재확인 절)**: `claude -p`(1/2회)가 **30초** 만에 1순위 가설 A "계획된 S4 송신 시험(확신도 상)"을 적중시켰고, 2순위 가설 B "실제 유출(중)"의 대응 런북도 실제 절차 순서(증거 보존 → NetworkPolicy → `sync-endpoints --with-db-egress` → 엣지 잠금 → 로테이션 → 정리)와 일치했다(조치 실행 0건, 권한 밖 항목 분리 기재). 다만 요약에 수신 대상을 **"클러스터 밖"**으로 잘못 적은 오기 1건(근거 표에는 `mock-sink.mock-sink.svc:19999`로 정확히 기재)이 있었고, 송신 파드의 라벨(`part-of=patchstep-s4-test`)과 주석이 시험임을 드러내 가설 판단이 쉬워진 시나리오 한계가 확인됐다.
- **설계 결정 (`docs/reviews/P4-S4-gemini-review.md` S-01·S-03)**: ① **`networkPolicy.egress.enabled` 기본 `false`(S-01)** — 준비 커밋에서 미리 `true`로 두면 Argo CD(`selfHeal: true`)가 사고 주입 전에 정책을 적용해 DB 단절과 '개선 전' 전제 붕괴가 발생하므로, 기본값을 `false`로 두고 1차 차단 때 `--set`으로 선적용한 뒤 `values.yaml`을 `true`로 커밋·push해 Argo CD가 prune 없이 인수하도록 했다. ② **Argo CD `refresh=normal`(S-03)** — 폴링 대기(`120s + 지터 60s`)로 로테이션 뒤 DB 인증 불일치 창과 2차 조치 5분 예산이 압박되는 병목을 해소해 push→롤링 완료를 22초로 줄였다(Pull GitOps 유지).
- **한계 (`evidence/S4-egress-rotation.txt` 7절)**: ① 엣지 `ufw`는 `apt` 미러 CDN IP 변동 때문에 `80/443`을 목적지 제한 없이(`any`) 허용해 `80/443` 위장 유출은 막지 못한다(S-07; 상용은 FQDN 이그레스 프록시). ② 두 정책 모두 `podSelector: {}`라 침해 파드도 `valkey:6379`·DB `3306`으로 나갈 수 있고 `valkey` Ingress는 미제한이다(S-06, 후속 과제). ③ Calico는 `conntrack` 특성상 이미 열린 연결을 끊지 않으며(S-05; 모의 송신은 매초 새 연결이라 즉시 `fail`), 장수명 세션은 파드 삭제·재배포로 끊는다. ④ `terraform.tfvars`의 `db_app_password`는 아직 옛 값이며(DB 모듈 `ignore_changes = [user_data]`로 S5 plan 무영향), P5 `destroy` 직전에 사용자가 동기화한다.

**AI 활용**: Gemini 호출 017이 S4 준비물 4종(`s4-mock-sink.yaml`·`s4-mock-sender.sh`·`s4-preserve.sh`·`s4-rotate-db-password.sh`) 초안과 Claude 작성 egress 정책·런북의 교차 검토 8건(`docs/reviews/P4-S4-gemini-review.md`, S-01·S-03 등 채택)을 수행했다. 실행 중에는 017 초안의 결함 2건(`s4-preserve.sh` Windows 심볼릭 링크 실패 약 40초 지연, 마스킹 사본 `.env` 포함)이 드러나 수정·제외했고, AIOps `claude -p`(1/2회)는 30초 만에 가설·런북을 제시했으나 "클러스터 밖" 오기 1건을 사람 재확인으로 바로잡았다(`ai-log.md` [P4]).

### 5-8. S5 긴급 취약점 — SBOM 역추적·베이스 이미지 교체·CI 게이트·edge 보안 패치 (D-13)

근거: `evidence/S5-sbom-patch.txt` 0~7절, `scenarios/S5-cve/timeline.csv`, `docs/reviews/P4-S5-gemini-review.md`, `app/Dockerfile`, `.github/workflows/iac-sec-ci.yml`, `terraform/variables.tf`, `docs/PROGRESS.md` 결정 9, `ai-log.md` [P4].

**준비·사전 시험과 사용자 결정 9 (`evidence/S5-sbom-patch.txt` 0절, `docs/PROGRESS.md` 결정 9)**: 스캐너는 Trivy `0.76.1`(`aquasec/trivy@sha256:790fd66d…`), 전·후 비교는 동일 로컬 Trivy DB(`UpdatedAt 2026-12-11 19:05:46Z`)로 고정했다. 베이스 후보는 `python:3.11-slim-bookworm`(CRITICAL 2: `affected 1`·`will_not_fix 1`)을 제외하고 **`python:3.11-slim-trixie`**(CRITICAL 0 · HIGH 58)를 선정해 다이제스트(`sha256:70328419…`, `linux/amd64` 포함 확인)로 고정했다. 사고 전 무변경 사전 시험에서 ① `precheck` 로컬 빌드(10초)로 앱 의존성 포함 CRITICAL 0(OS HIGH 56·Python HIGH 2)·시크릿 0과 `USER 10001` `import main` 정상(Python `3.11.18`)을 확인한 뒤 이미지를 삭제하고 `s5-scan.sh image 4f45b04 pretest`(역추적 운영 1.0초·보수 4.3초)를 검증했으며, ② `s5-scan.sh edge pretest` 1차에서 `CRITICAL 0 HIGH 0`이 나왔으나 결과 JSON의 OS Family가 `none`(Trivy Ubuntu 판별에 `/etc/lsb-release` 필요)인 **거짓 0건**을 적발했다. `/etc/lsb-release` 복사 추가 및 OS 미인식 실패 처리로 수정해 2차에서 `ubuntu 24.04` 인식·CRITICAL 957·HIGH 14,867(전부 커널 `linux-*`, 사용자 영역 0/0)과 가동 커널 `6.8.0-71`(`/var/run/reboot-required`, 새 커널 `6.8.0-155` 설치만 됨)을 발견했다. 최소 sudoers로 VM 안 재부팅·`autoremove`가 불가하므로 **사용자 결정 9(2026-12-12 12:53 KST 무렵)**로 edge 커널은 재부팅 없이 P5로 미루고 판정 기준을 분리했다 — edge는 **"사용자 영역 CRITICAL 0 + `Server` 버전 헤더 숨김"**으로 판정하고 커널(CRITICAL 957: 수정판 있음 465·없음 492)은 재부팅 대기 잔여 위험으로 기록해 P5 재생성 뒤 재확인하며, 컨테이너는 원래 기준(CRITICAL 0, `--ignore-unfixed` 미사용)을 유지한다. 또한 로컬 빌드·푸시 대신 CI 수동 실행(`workflow_dispatch` `push_image=true`)으로 게이트 통과 이미지만 Docker Hub에 올리도록 바꿔 스캔·배포 이미지를 일치시켰다(교차 검토 S5-04).

**SBOM 역추적 결과 (`evidence/S5-sbom-patch.txt` 1절, `T0 = 2026-12-12T03:57:25Z`)**: 배포 이미지 `{{DH_USER}}/patchstep-api:4f45b04`(`digest sha256:8040f2a6…49fcb`, `python:3.11.4-slim-bullseye`, Debian 11)에서 생성한 CycloneDX SBOM(`scenarios/S5-cve/sbom-before.cdx.json`, components 126) 재스캔 결과 **CRITICAL 13 · HIGH 206**(수정판 있음 CRITICAL 8 · HIGH 65)이 검출돼 `trivy image` 직접 스캔과 일치했다. 역추적 소요는 `save` 4.6초·SBOM 생성 3.3초·SBOM 재스캔+식별 0.8초로 **운영 기준(SBOM 보유) 0.8초 · 보수 기준(SBOM 생성 포함) 4.1초** 모두 목표(≤ 30초)를 통과했다. 같은 단계 `edge before` 스캔(Ubuntu 24.04.3 LTS, `dpkg` 692개, VM에 Trivy 미설치·`ufw` 무변경)에서 사용자 영역 0/0·커널 CRITICAL 957·`Server: nginx/1.24.0 (Ubuntu)` 노출을 확인해 `03:57:48Z`(`T0+23초`)에 감지를 완료했다.

| 영향 패키지·버전 (`bullseye`) | CRITICAL CVE (총 13건) | 수정 가능 여부 |
|---|---|---|
| `libdb5.3` `5.3.28+dfsg1-0.8` | `CVE-2019-8457` | 수정 없음 (`will_not_fix`) |
| `libexpat1` `2.2.10-2+deb11u5` | `CVE-2024-45491`, `CVE-2024-45492` | 수정 `2.2.10-2+deb11u6` |
| `libgnutls30` `3.7.1-5+deb11u3` | `CVE-2026-33845`, `CVE-2026-42010` | 수정 `3.7.1-5+deb11u10` |
| `libgssapi-krb5-2`·`libk5crypto3`·`libkrb5-3`·`libkrb5support0` `1.18.3-6+deb11u3` | `CVE-2024-37371` (4패키지) | 수정 `1.18.3-6+deb11u5` |
| `perl-base` `5.32.1-4+deb11u2` | `CVE-2026-13221`, `CVE-2026-42496`, `CVE-2026-8376` | 수정 없음 (`affected`·`fix_deferred`) |
| `zlib1g` `1:1.2.11.dfsg-2+deb11u2` | `CVE-2023-45853` | 수정 없음 (`will_not_fix`) |

> 수정 없는 CRITICAL 3종(`zlib1g`·`perl-base`·`libdb5.3`, 5건) 때문에 `bullseye` 내 패키지 업그레이드만으로는 0건이 불가능해 **베이스 배포판 교체가 유일한 조치**였다.

**컨테이너 패치와 `edge-nginx` 병렬 패치 (`evidence/S5-sbom-patch.txt` 2~4절)**:
- **컨테이너(CI 게이트·GitOps)**: 커밋 A(`5658d0b`, push `03:57:57Z`)로 `app/Dockerfile` 베이스를 `python:3.11-slim-trixie@sha256:70328419…`로 교체하고 `.github/workflows/iac-sec-ci.yml` `image` 잡을 **① 보고서·CycloneDX SBOM 생성 + `jq` 형식 강제 → ② 시크릿 차단 → ③ CRITICAL 차단(이미지·SBOM 모두 `--exit-code 1`) → ④ 아티팩트(게이트 실패 때도 업로드) → ⑤ 수동 푸시** 순서로 개편했으며(교차 검토 S5-06), `terraform/variables.tf`의 `security_patch_enabled`를 `true`로 바꿨다. `03:57:59Z`에 CI 수동 실행(`push_image=true`, push 트리거 실행은 `concurrency`로 의도 취소)을 돌려 `run 48928051849`(`secrets` `03:58:02Z~03:58:08Z`·`iac` `03:58:02Z~03:58:30Z`·`image` `03:58:31Z~03:59:16Z`) 전부 통과 뒤 게이트 통과분만 Docker Hub(`{{DH_USER}}/patchstep-api:5658d0b`)에 푸시했다. 이어 Docker Hub에서 배포 이미지를 pull해 `s5-scan.sh image 5658d0b after`를 실행(`03:59:51Z` 완료, `digest sha256:bd77bcac…800d`, Debian `13.8`, `sbom-after.cdx.json` components 125)해 **CRITICAL 0 · HIGH 58**(OS 56 + 베이스 동봉 Python 2: `wheel 0.45.1`·`jaraco.context 5.3.0`; 역추적 운영 0.7초·보수 13.6초)을 확인한 뒤, 커밋 B(`1608972`, `values.yaml` 태그 `4f45b04 → 5658d0b`, push `04:00:05.2Z`)와 `refresh=normal`(`04:00:05.4Z`)로 Argo CD 롤아웃을 `04:00:48Z`(push 뒤 **43초**, 새 베이스 레이어 pull 포함, 새 파드 2개 `maxUnavailable: 0` 롤링·재시작 0)에 완료했다.
- **`edge-nginx` 보안 패치(병렬, Terraform 단일 경로)**: `terraform plan`(`03:58:04Z`)에서 `edge_config_apply` 1건 교체(VM·DB 변경 0)와 정제 plan JSON Conftest **9/9 통과**를 확인한 뒤 `apply`(`03:58:23.3Z ~ 03:58:49.7Z`, **26.4초**)를 완료했다. `nginx`·`openssl`은 이미 최신(`0 upgraded`)이었고 `unattended-upgrade -v`가 보안 origin 3패키지(`gcc-14-base`·`libgcc-s1`·`libstdc++6`)를 업그레이드했으며, **S4 `egress_lockdown`(`default deny outgoing`) 유지 상태에서 Ubuntu 미러 80/443 경유 `apt` 패치가 성공**했다. `nginx -T` `server_tokens off;`와 `curl -sI` `HTTP/1.1 200 OK`·`Server: nginx` 확인 후 `03:58:59Z`(`T0+1분 34초`)에 `완화`를 기록했다.

**타임라인·판정 표 (`evidence/S5-sbom-patch.txt` 6절, `T0 = 2026-12-12T03:57:25Z`)**

| 구간 | 시각 (UTC) | T0 기준 | 목표·판정 |
|---|---|---|---|
| 감지 (SBOM 역추적·edge 스캔 완료) | `03:57:48Z` | `+23초` | 역추적 ≤ 30초 **충족** (운영 0.8초·보수 4.1초) |
| 커밋 A push · CI 수동 실행 | `03:57:57~59Z` | `+32~34초` | — |
| edge 패치 완화 (`apply` 26.4초) | `03:58:59Z` | `+1분 34초` | `apply` ≤ 1분 **충족** |
| CI 게이트 통과·Docker Hub 푸시 | `03:59:16Z` | `+1분 51초` | — |
| 패치 이미지 `after` 스캔 CRITICAL 0 | `03:59:51Z` | `+2분 26초` | CRITICAL 0 **충족** |
| **Argo CD 롤아웃 완료 (패치 적용)** | `04:00:48Z` | **`+3분 23초`** | **≤ 15분 충족** |
| 검증 완료·`복구` 표시 | `04:04:08Z` | `+6분 43초` | **≤ 15분 충족** (감시 루프 지연 약 3분 포함) |

> `복구` 표시가 패치 적용(`04:00:48Z`)보다 약 3분 늦은 이유는 롤아웃 감시 루프의 파드 라벨 선택자(`app.kubernetes.io/component=api`)가 차트 라벨과 달라 종료 조건을 못 만나 약 3분 더 돌았기 때문이다(배포 자체 영향 없음, `evidence/S5-sbom-patch.txt` 4절).

**전후 비교표 (`evidence/S5-sbom-patch.txt` 5절)**

| 항목 | 개선 전 | 개선 후 |
|---|---|---|
| 컨테이너 베이스 | `python:3.11.4-slim-bullseye` (Debian 11) | `python:3.11-slim-trixie` (Debian 13.8, Python 3.11.18) |
| 컨테이너 CRITICAL / HIGH (SBOM·image) | 13 / 206 | **0** / 58 |
| 컨테이너 수정판 있는 CRITICAL | 8 | **0** |
| CI `image` 잡 | 보고만 (`--exit-code 0`) | CRITICAL 차단·SBOM 형식 강제·게이트 통과분만 푸시 |
| edge `Server` 헤더 | `nginx/1.24.0 (Ubuntu)` | **`nginx`** (버전·OS 숨김, 헤더 자체는 유지) |
| edge 사용자 영역 CRITICAL / HIGH | 0 / 0 | **0** / 0 |
| edge 커널 CRITICAL (결정 9, 잔여) | 957 (`fixed` 465·`affected` 492) | 957 (P5 재확인: 새 VM도 `6.8.0-71` 부팅·`reboot-required`·957 그대로 → 잔여 위험 확정) |
| edge 패키지 | `nginx 7.21`·`openssl 3.18` | 동일(이미 최신) + `gcc-14-base`·`libgcc-s1`·`libstdc++6` 3개 |
| API `/healthz` · `/api/v1/manifest?nocache=1` | `200` | `200` `{"db":"ok","valkey":"ok"}` · `200` |
| Argo CD | `b5bd76a` `Synced/Healthy` | `1608972` `Synced/Healthy` |

- **한계 (`evidence/S5-sbom-patch.txt` 7절)**: ① **edge 커널 CRITICAL 957 잔존** — 수정판 있음 465는 가동 중인 옛 커널(`6.8.0-71`) 패키지, 없음 492. 새 커널(`6.8.0-155`)은 설치만 됐고 미적용("패치 설치 ≠ 적용")이며 최소 sudoers로 재부팅·`autoremove`가 불가해 결정 9로 P5 재생성 뒤 재확인한 결과 새 VM도 템플릿 커널(`6.8.0-71`)로 부팅되고 `reboot-required`·957이 그대로여서 잔여 위험으로 확정했다(`evidence/P5-full-recreate.txt` 6절·`docs/PROGRESS.md` 결정 9 추가; 개선안은 7-2절, 상용은 정기 재부팅 창·Livepatch). edge 사용자 영역은 자동 보안 업그레이드로 S5 전에 이미 0/0(`92 not upgraded`는 보안 origin 밖 일반 업데이트)이어서 S5 edge 조치의 실효는 `Server` 버전 숨김과 Terraform 단일 경로·egress 잠금 상태 `apt` 실증이다. ② **컨테이너 HIGH 58 잔존**(수정판 있음 11) — 게이트는 CRITICAL만 차단(상용은 수정판 있는 HIGH 차단 검토). 전·후 로컬 스캔은 동일 DB(`12-11 19:05Z`), CI 러너는 최신 DB에서 같은 이미지 CRITICAL 0을 통과했다. ③ **롤아웃 중 가용성 미측정** — `curl` 루프 없이 `maxUnavailable: 0`·`PDB minAvailable: 1` 롤링과 이후 `/healthz`·`manifest` 200만 확인했다. ④ **전이 의존성 미고정** — `app/requirements.txt`는 직접 의존성만 고정해 재빌드 재현성에는 lock 파일이 필요하다(S5-04). ⑤ **`server_tokens off` 범위** — `Server: nginx`로 버전·OS만 숨길 뿐 `Server` 헤더 자체를 제거하지는 않는다(S5-11).

**AI 활용**: S5 준비물(`scripts/s5-scan.sh`·`app/Dockerfile`·CI 게이트·`security_patch_enabled`·런북)은 Claude가 작성했고, Gemini 교차 검토(호출 018, `docs/reviews/P4-S5-gemini-review.md`)의 지적 **11건 전부 채택**해 캐시 볼륨 통일·동기 마스킹·역추적 두 기준 분리·CI 보고서/SBOM 선생성·CI 단일 빌드/수동 푸시 전환·P5용 `apt` 락 대기를 적용 전 반영했다. 반면 Claude의 실수 2건(`s5-scan.sh edge`의 `/etc/lsb-release` 누락으로 인한 거짓 0건 적발·수정, 롤아웃 감시 루프 라벨 선택자 불일치로 `복구` 표시 약 3분 지연)이 사전 시험과 실행 중에 드러나 수정·기록했다(`ai-log.md` [P4]).

## 6. 시나리오 4종(S1·S2·S4·S5)·AI 활용

### 6-1. 시나리오 4종 종합 비교

4개 시나리오(S1은 하위 사건 3행으로 분리)의 실측 수치·판정·설계 변경을 5장·증거·포스트모템 원문에서 종합했다. 모든 시나리오의 핵심 수치 목표는 달성했으며, 한계(S2 HPA 미실측, S5 엣지 커널 957 잔여)와 별도 수행한 P5 전체 재생성의 시간 목표 미달(**59분 57초** / 목표 ≤ 30분, 4-8절)은 함께 명시한다.

| 시나리오 | 상황 | 측정 가능한 목표 | 실측 결과 | 판정 | 핵심 설계 변경 (diff 대상 파일) | 포스트모템 |
|---|---|---|---|---|---|---|
| **S1-1 워커 급정지** | 콘솔 워커 VM Stop/Start(`worker_size` 1→2 전후, `control-1:30080` 고정·캐시/stale OFF) | 완화 ≤ 90초 | 전 246.5초(213/213 실패, Start 필요) → 후 **46.2초**(18/27 실패, 정지 중 `NodeNotReady` 자동 우회, **−81%**) | **달성** | `terraform/variables.tf`(`worker_size` 1→2 in-place), `k8s/patchstep/templates/deployment-api.yaml`·`k8s/gateway/envoyproxy.yaml`(`matchLabelKeys`·`nodeTaintsPolicy`) | `scenarios/S1-outage/postmortem.md` |
| **S1-3·S1-4 파드·`stale`** | S1-3 API 파드 삭제(`?nocache=1`); S1-4 3분 백엔드 503 장애 창(`stale`·`upstream` 전후) | 페일오버 < 30초; 3분 창 실패 감소(`STALE`) | S1-3 대체 Ready **7.8초**(비-200 0/115); S1-4 전 실패 158/169(93.5%, 중단 190.5초) → 후 **0/171**(`STALE` 161·`HIT` 10, 중단 **0초**) | **달성** *(1차 404 무효 재시도)* | `terraform/variables.tf`(`stale_enabled` true·`upstream_max_fails` 1·`upstream_fail_timeout` `"5s"`, 커밋 `16625be`) | `scenarios/S1-outage/postmortem.md` |
| **S1-DB MariaDB 소실** | `terraform destroy -target=module.db_mariadb`(`expunge=true`), 15→5분 PC 백업·AIOps 1회·복원 | RPO ≤ 5분, RTO ≤ 10분, 해시 100% 일치 | 알림 firing `+75초`, AI 28초(적중), 5분 주기 RPO **27.7초**(최악 5분; 15분 주기 5분 29.7초·최악 15분), RTO **6분 53초**(보수적 T1), 복원 **MATCH**(`rows=4/4`), `?nocache=1` 중단 306.5초 | **달성** *(복원 전 시드 3행 노출 발견)* | `scripts/backup.sh`(15→5분 주기)·`scripts/restore.sh`(`.meta` 해시·행 수 대조)·`scripts/sync-endpoints.sh` | `scenarios/S1-outage/postmortem.md` |
| **S2 트래픽 성장** | k6 단계 부하(`0→480 RPS`, 피크 3분, 120 VU) 캐시·Valkey·HPA 전후(후 2회 반복) | 480 RPS, p95 < 250 ms, 에러율 < 0.5%, 이중 캐시 히트율 ≥ 92% | 전 435.7 RPS(`dropped` 7,981)·p95 348.0 ms·API CPU `0.999 core` 포화(DB `13.2%`) → 후 1·2회차 **480.0 RPS**(`dropped` 0)·p95 **1.9 ms**·실패 **0.000%**·히트율 **99.97%/99.96%**·DB 조회/1,000건 `1,000→0.27` | **달성** *(HPA 확장 미실측 한계)* | `terraform/variables.tf`(`cache_enabled` true), `k8s/patchstep/values.yaml`(`VALKEY_BYPASS` `"false"`·`hpa.enabled` true, 커밋 `01c5a3f`) | `scenarios/S2-growth/postmortem.md` |
| **S4 보안 사고** | 파드(2 MiB/s·더미 키 이름 노출)+엣지(1 KiB/s)→`mock-sink` 송신, 보존∥AI 진단→1차 차단→로테이션 | 탐지 ≤ 2분, 차단 전 보존, 1차 차단 ≤ 3분, 2차 ≤ 5분, 총 ≤ 10분, 수신 0건 | 탐지 **61초**, 보존 8초(1차 실패 포함 87초), AI 30초, 1차 차단 **2분 7초**, 2차 3분 7초(Argo CD 22초), 총 **5분 14초**, 차단 후 수신 **0건**(전 파드 157·엣지 187), 옛 토큰 401·새 토큰 201·옛 DB `Access denied` | **달성** *(ufw 80/443·`podSelector` 한계)* | `k8s/patchstep/templates/networkpolicy-egress.yaml`·`k8s/patchstep/values.yaml`(`egress.enabled` true·`podAnnotations`), `terraform/variables.tf`(`egress_lockdown` true, 커밋 `4e1d26c`), `scripts/s4-rotate-db-password.sh` | `scenarios/S4-security/postmortem.md` |
| **S5 긴급 취약점** | `bullseye` CRITICAL 13건(수정 없음 5건) 공지 가정, SBOM 역추적→베이스 교체·CI 게이트∥엣지 패치 | 역추적 ≤ 30초, 컨테이너 CRITICAL 0, 엣지 사용자 영역 0·`Server` 숨김(결정 9), 총 ≤ 15분 | 역추적 **운영 0.8초·보수 4.1초**, 컨테이너 CRITICAL **13→0**(HIGH 206→58), 엣지 `Server: nginx`·사용자 영역 **0/0**(apply 26.4초), Argo CD 롤아웃 **3분 23초**(복구 표시 6분 43초) | **달성** *(결정 9: 엣지 커널 957 잔여 확정)* | `app/Dockerfile`(`python:3.11-slim-trixie` 다이제스트), `.github/workflows/iac-sec-ci.yml`(CRITICAL 차단·SBOM 강제·CI 수동 푸시), `terraform/variables.tf`(`security_patch_enabled` true, 커밋 `5658d0b`), `k8s/patchstep/values.yaml`(태그 `5658d0b`, 커밋 `1608972`) | `scenarios/S5-cve/postmortem.md` |

### 6-2. 공통 대응 절차에서 얻은 교훈

1. **분 단위 UTC 타임라인 (`scripts/mark.sh`)**: 모든 시나리오의 사건 시각을 단일 UTC CSV(`scenarios/*/timeline.csv`, 총 **40행**: S1 23·S2 6·S4 7·S5 4)로 고정해 포스트모템 4편 자동 대조에서 타임라인 누락 0건·시각 오기 0건을 확인했다(`evidence/P5-postmortems-check.txt`). S1-4 1차 404 무효 시도와 S1-DB 시드 1차 응답도 `[무효]`·정정 행으로 남겨 보수적 RTO(`6분 53초`) 산정의 객관적 근거가 됐다(`scenarios/S1-outage/timeline.csv`).
2. **사람 승인 게이트 (`docs/PROGRESS.md` 결정 6)**: `.claude/settings.json` `ask` 규칙과 실행 전 글 승인을 통해 `terraform plan`·`git diff`·Conftest(9/9) 확인 없이 인프라·배포·장애 주입을 수행하지 않았고, 실제 비밀 입력과 로테이션은 사람이 별도 터미널에서 실행해 AI·저장소 유출을 원천 차단했다(`evidence/S4-egress-rotation.txt` 4절). S5에서는 교차 검토 S5-10에 따라 사전 합의한 승인 묶음으로 안전성을 유지하면서도 전체 패치 롤아웃을 3분 23초에 마쳐 승인 왕복 지연을 통제했다(`docs/reviews/P4-S5-gemini-review.md` S5-10, `evidence/S5-sbom-patch.txt` 6절).
3. **GitOps 커밋 기반 배포·롤백**: 워크로드 설정과 이미지 태그 변경을 `k8s/patchstep/values.yaml` 커밋으로만 반영하고 직접 `helm upgrade`를 금지해 감사 이력을 일원화했으며, P3 시연에서 `git revert` 1회로 110초 만에 원복을 실증했다(`evidence/P3-cicd-argocd.txt` 5절). S4·S5에서는 `refresh=normal` 어노테이션을 병행해 Pull GitOps 구조를 유지하면서도 push→롤아웃 시간을 각각 **22초**·**43초**로 단축했다(`evidence/S4-egress-rotation.txt` 4절, `evidence/S5-sbom-patch.txt` 4절).
4. **사전 시험과 교차 검토의 효과**: S4 준비에서는 Gemini 교차 검토(S-01·S-04)와 CoreDNS `containerPort 53` 사전 확인으로 정책 조기 적용에 따른 DB 단절을 예방했고, S5 사전 시험(`precheck`·`s5-scan.sh edge pretest`)에서는 `/etc/lsb-release` 누락에 의한 **거짓 0건**과 커널 CRITICAL 957건을 사고 전에 적발했다(`docs/reviews/P4-S4-gemini-review.md`, `evidence/S5-sbom-patch.txt` 0절). 반대로 사전 실대상 시험을 거치지 못한 `s4-preserve.sh`는 사고 중 Windows 심볼릭 링크 오류로 약 40초 지연돼 사전 시험의 필요성을 역으로 입증했다(`evidence/S4-egress-rotation.txt` 2절, `ai-log.md` [P4]).

### 6-3. AI 활용 하네스와 역할 분담

AI 도구는 단일 모델에 실행과 검증을 몰아주지 않고 역할과 권한 경계를 분리해 운용했다(`docs/PROGRESS.md` 결정 7, `ai-log.md` 머리말).

- **역할 분담**: **Claude Code(메인 세션, Opus 5.5)**가 보호 파일·하네스 작성, 정적 검사·증거 대조, 사람 승인 후 명령 실행·실측 수집을 맡고, **Gemini(`scripts/agy-draft.py` → `agy` `gemini-4-neon-high`, 비대화형)**가 보호 파일 외 초안 작성과 Claude 단독 작성물의 적용 전 교차 검토(`docs/reviews/*.md`)를 수행했다. 운영 사고(S1·S4)에서는 격리된 **AIOps `claude -p`** 세션이 읽기 전용 진단과 런북 제안만 담당했다(조치 실행 0건, 사람 재확인 후 실행).

| 하네스 요소 | 위치 | 핵심 통제와 검증 결과 |
|---|---|---|
| **지침 분리 (`CLAUDE.md`)** | `CLAUDE.md`, `aiops/CLAUDE.md` | 루트 개발 지침(작업 순서·자리표시자·승인·비밀 금지)과 진단 전용 지침을 분리하고, 진단 실행 시 `--append-system-prompt-file CLAUDE.md`로 AIOps 지침만 적재(드라이런 2회차 상위 지침 미적재 확인, 4-11절 참조) |
| **메인 권한 가드 (`.claude/settings.json`)** | `.claude/settings.json` | 비밀 파일(`*.tfvars`·`*.tfstate*`·`tfplan*`·`*.ovpn`·`*kubeconfig*`·`.env`·키)을 작업 폴더·상위·형제 폴더(`../**`)·홈(`~/**`)까지 `Read` `deny`, `kubectl` Secret 조회 `deny`(P0 미끼 경로 7/7 차단, `docs/PROGRESS.md` P0), `terraform`·`kubectl apply`·`git commit/push`·스크립트 실행 `ask` + 글 승인(결정 6) |
| **초안 위임 이중 가드** | `scripts/agy-draft.py`, `scripts/agy-secret-guard.py`, `.agents/hooks.json` | `--out` 허용 목록(보호 파일 **13종** 차단 — 결정 3으로 `docs/EXECUTION_PROMPT.md` 추가, `--out` 밖 변경 자동 복원), `--input` 마스킹 검사, PreToolUse 훅(fail closed). `tests/agy-harness-test.py` 91/91 → 훅 결함 수정 후 **96/96 PASS**(`ai-log.md` [P0]·[P1]) |
| **AIOps 읽기 전용 격리** | `aiops/.claude/settings.json`, `k8s/rbac/rbac-readonly.yaml`, `scripts/masked-logs.sh`, `scripts/ai-diagnose.sh` | `patchstep` ns 한정 `ServiceAccount/ai-reader`(2시간 단기 토큰), `perl` 10규칙·100줄 상한 마스킹 래퍼(자가 시험 30/30), 시나리오당 2회 선증가 카운터·시간 상한, `dontAsk` 모드(DRY-RUN 2회차 10/10 일치) — 세부 구성·한계는 **4-11절 참조** |

### 6-4. AI 사용 통계와 검증 결과

> 집계 기준: 본 초안 작성 직전까지 `ai-log.md`에 기록된 전체 **51개 항목**(Gemini 호출 번호 `001~021`, `scenarios/*/ai-diagnose.count` 카운터)을 모델·유형·판정 문구 기준으로 직접 집계했다(후속 적발·실행 검증 별도 항목 및 외부 플래너 계획 오류 2건은 비고에 분리 표기).

| 구분 | 호출·건수 | 판정 집계 (`ai-log.md` 기준) | 비고·근거 |
|---|---|---|---|
| **Gemini 초안** (`agy-draft.py`, `001~021` 중 17회) | **17회** (초안 전용 16 + 병행 1 `017`) | **맞음 6회**(`001`·`007`·`015`·`019`·`020`·`021`) / **부분·대체로 맞음 5회**(`005`·`010`·`012`·`013`·`016`) / **틀림 6회**(`002`·`003`·`004`[003과 일괄 판정]·`006`·`008`·`017`[1차 대체로 맞음→실행 결함 별도 항목 틀림]) | `ai-log.md` 초안 1차 15개 + 후속 적발·검증 4개 = 19항목(`003`·`004`, `020`·`021` 묶음 기록; `020` P5 무수정 실행 통과) |
| **Gemini 교차 검토** (`docs/reviews/*.md`) | **5회** (전용 4 `009`·`011`·`014`·`018` + `017` 병행 1) | 총 지적 **59건**: `009` 14건(채택 9·부분 5), `011` 14건(채택 9·부분 3·드라이런 1·보류 1), `014` 12건(채택 8·부분 4), `017` 8건(반영·기록), `018` 11건(전부 채택) | `009`·`014`의 Gemini 오추정 3건(`cAdvisor` 30s, `ufw` CIDR 접두사, `Insufficient VUs` 반복)은 실측으로 기각 |
| **AIOps 읽기 전용 진단** (`claude -p`, `aiops/`) | 실진단 **2회** + 드라이런 **2회** = **4회** | 실진단 2회 모두 **대체로 맞음**(원인·가설·런북 적중, 각 오기 1건; 28초·30초, 조치 0건) / 드라이런 1회차 안전 쪽 실패 → 2회차 **10/10 일치** | 카운터: `S1-db` **1/2**, `S4-egress` **1/2**, `DRY-RUN` **2/2** (`scenarios/*/ai-diagnose.count`) |
| **Claude 메인 자체 오류** (`ai-log.md` `틀림` 판정) | **24건** (단독 오류 항목 22 + 결합·드라이런 항목 2) | P0 `1` · P1 `3` · P2 `2` · P3 `11`(SLO 규칙·DRY-RUN 설계 가정 포함) · P4 `4` · P5 `3` (단독 `맞음` 1건 별도) | 교차 검토 5편·Gemini 항목 내 적발된 Claude 결함과 플래너 계획 산출물 오류 **2건**(P0 `*kubeconfig*`·`trivy sbom`)은 별도 |

### 6-5. 실제 적발된 AI 오류 사례

실제 검증·사전 시험·사람 재확인에서 적발된 대표 오류 7건과 수정·재발 방지책을 정리했다(`ai-log.md`, `scenarios/{S1-outage,S4-security}/ai-diagnosis-1.md`).

| 단계 | 모델 | 오류 내용 | 적발 방법 | 수정 / 근거·커밋 | 재발 방지 |
|---|---|---|---|---|---|
| **P1** | Claude (메인) | `admin_cidrs`·`http_allowed_cidrs` 기본값을 `10.8.0.0/24`로 뒀으나 VPN SNAT(`{{VPN_NAT_IP}}/32`) 때문에 1차 `apply`에서 `edge_config_apply` SSH `i/o timeout` 부분 실패(5/6) | 컨트롤 노드 `SSH_CLIENT` 실측·`/dev/tcp` 포트 시험(`ai-log.md` [P1]) | 잘못된 기본값 삭제(필수 변수화), `tfvars` `/32` 반영·VM 2대 `-replace` 재적용(커밋 `aa6b569`) | 방화벽 적용 전 값싼 실측(`SSH_CLIENT` 등) 선행 |
| **P1~P2** | Gemini (`002`·`003`·`006`) | `002` 리포트에 없는 '3순위'·'혼잡도' 창작, `003` root 래퍼 TOCTOU·모듈 `required_version` 누락(3건), `006` `/fault_injection` 오류 삼킴·Valkey UID 999·`namespace` 누락·롤링 분산 실패 | Claude 정독·`tflint --recursive`·`trivy config` 렌더링·로컬 장애 시험·워커 2대 실제 배치 확인(`ai-log.md` [P1]·[P2]) | 창작 삭제, `runuser` 임시 복사·`required_version` 추가, 503 반환·UID `10001`·`matchLabelKeys` 추가(커밋 `aa6b569`·`4f45b04`·`a484ec5`) | 원천 대비 '추가 주장' 정독, 차트 렌더링 스캔, 장애 주입 전 실제 배치 확인 |
| **P3** | Claude (메인) *(Gemini `009`·`011` 적발)* | ① `hpa.enabled=true` 전환 시 `replicas` 1 순간 축소 위험(G-02)·AppProject 전체 허용(G-01), ② `aiops` 설정에서 `kubectl get -o go-template-file` 로컬 파일 읽기(A-01)·`-s` 토큰 유출(A-02) 누락 | Gemini 교차 검토(`docs/reviews/P3-gemini-review.md`, `P3-aiops-gemini-review.md`) + 실측·드라이런 2회차 거부 확인(`ai-log.md` [P3]) | `ignoreDifferences(/spec/replicas)`·whitelist 6종·`deny` 30여 개 추가(커밋 `351f780`·`9ffefec`) | 단독 작성 GitOps·RBAC·정책은 적용 전 교차 검토 1회, 허용 명령의 파일/주소 옵션 열거 |
| **P4-상 (S1-DB)** | AIOps (`claude -p`, `S1-db` #1) | 28초 만에 DB VM 소실 가설은 적중했으나 검증 6번에 `/healthz` `"db"` 정상값을 `"up"`으로 오기(실제 `"ok"`)하고, 같은 IP 새 VM 시드 데이터 조기 연결 위험을 놓침 | `scenarios/S1-outage/ai-diagnosis-1.md` 사람 재확인 절(`app/main.py` 대조·실제 시드 노출 관찰, `ai-log.md` [P4]) | 보수적 T1(`21:11:23Z`) 채택·재확인 절 기록(`evidence/S1-db-rpo-rto.txt` 3-5절) | 진단 지침에 `/healthz` 응답 형식 명시, "최신 버전 = `.meta`" 검증 추가 |
| **P4-하 (S4)** | AIOps (`claude -p`, `S4-egress` #1) | 30초 만에 가설·런북 순서를 적중했으나 요약에 수신 대상을 **"클러스터 밖"**으로 오기(근거 표에는 클러스터 안 `mock-sink.mock-sink.svc:19999`로 정확히 기재) | `scenarios/S4-security/ai-diagnosis-1.md` 사람 재확인 절(`sink.log`·대상 대조, `ai-log.md` [P4]) | 사람 재확인 절에 오기 정정 및 시험 라벨 노출 한계 기록(`evidence/S4-egress-rotation.txt`) | AI 요약 문장은 근거 표·실제 대상과 교차 확인, 모의 파드 시험 라벨 제거 |
| **P4-하 (S5)** | Claude (메인) | `scripts/s5-scan.sh edge`가 `/etc/os-release`·`dpkg/status`만 복사해 Trivy가 Ubuntu OS를 미인식(`Family = none`), 커널 CRITICAL 957건을 놓친 **거짓 0건** 출력 | 사고 전 사전 시험(`s5-scan.sh edge pretest`)에서 JSON `Metadata.OS.Family`·`Results` 확인(`ai-log.md` [P4], `evidence/S5-sbom-patch.txt` 0절) | `/etc/lsb-release` 복사 추가 및 OS 미인식 실패 처리(커밋 `b5bd76a`) | 스캐너 "0건" 결과는 대상 인식 여부(OS·패키지 수)와 함께 검증, 사전 실대상 시험 |
| **P5 (결정 9)** | Claude (메인) | 결정 9 선택지 안내에서 "P5 재생성(새 VM)이면 엣지 커널 CRITICAL 957이 해소될 것"으로 잘못 전제(새 VM도 템플릿 커널 `6.8.0-71` 부팅·`-155` 설치만 됨) | P5 재생성 직후 `s5-scan.sh edge p5`·`uname -r`·`/var/run/reboot-required` 실측(`evidence/P5-full-recreate.txt` 6절, `ai-log.md` [P5]) | 사용자 재보고 후 잔여 위험 확정(`docs/PROGRESS.md` 결정 9 추가, 5-8·7-2절 반영) | "재생성으로 해소" 주장은 템플릿 커널 출처와 적용 시점(설치 vs 재부팅) 확인 후 제시 |

*(참고: Windows/Linux 환경 차이로 인한 오류도 P3 CI 1~3차 실패[Claude]와 S4 `s4-preserve.sh` 심볼릭 링크 실패·`.env` 마스킹 사본 포함[Gemini `017`]에서 적발·수정됐다 — `ai-log.md` [P3]·[P4].)*

---

## 7. 상용화·회고

> FinOps 비용 분석(TR-38 단가·월 비용·확장 비용)은 사용자 결정으로 범위에서 제외했다(`docs/PROGRESS.md` 결정 10). 5-4절의 요청 1,000건당 비용은 계획 시점 추정 단가 기반의 추정·하한값 표기 그대로다.

### 7-1. Solid Cloud 제약과 돌파 (차별성)

| 영역 | Solid Cloud·환경 제약 | 설계 선택 | 실측 수치·근거 |
|---|---|---|---|
| **워커 1→2 이중화** (5-2절) | 계정 한도 `8 vCPU / 16 GiB`, 관리형 LB 부재 | 초기 `6/12`에서 `.tf` `worker_size` `1→2` 커밋·in-place 확장(`8/16`, 여유 0) + `matchLabelKeys` 분산 보강 | 워커 급정지 중단 **246.5초 → 46.2초(−81%)**, 정지 중 자동 우회(`evidence/S1-node-failover.txt`) |
| **Argo CD 풀 GitOps** (4-10절) | VPN 폐쇄망(외부 CI 인바운드·역방향 접속 불가) | 클러스터 안 Argo CD가 공개 GitHub를 아웃바운드 HTTPS 443 폴링(배포 키 0건·AppProject whitelist 6종) | `git revert` 롤백 **110초**(순수 폴링), `refresh=normal` 시 S4 **22초**·S5 **43초**·P5 자동 복구 **35초**(`evidence/P3-cicd-argocd.txt`, `P5-full-recreate.txt`) |
| **Nginx 캐시·`stale` 폴백** (5-4·5-5절) | 한도 여유 0으로 증설 불가·노드 감시 유예 46초 잔존 | 앞단 Small VM에 L1 캐시(15초)+`stale`+`upstream 1/5s` 결합 | S2 피크 **480.0 RPS**·p95 **1.9 ms**·히트율 **99.97%/99.96%**, S1-4 3분 장애 실패 **158/169 → 0/171**(`STALE` 161, `evidence/S2-load-cache.txt`, `S1-db-rpo-rto.txt`) |
| **SBOM 역추적·CI 단일 게이트** (5-8절) | `bullseye`에 수정 없는 CRITICAL 5건 잔존 | `trivy` CycloneDX SBOM 역추적 + `trixie` 다이제스트 교체·CI CRITICAL 차단·게이트 통과분만 수동 푸시 | 역추적 **운영 0.8초·보수 4.1초**, CRITICAL **13→0**, 롤아웃 **3분 23초**(`evidence/S5-sbom-patch.txt`) |
| **`terraform_data` 단일 경로** (4-3절) | CloudStack provider에 VM 내부 설정 API 부재 | `ignore_changes = [user_data]` + `terraform_data.edge_config_apply` + `runuser` TOCTOU 완화 래퍼 | VM 재생성·재부팅 없이 **4.3초/8.6초** 적용·원복, IP 불변·drift `0`(`evidence/P0-preflight.txt` 13-4절) |
| **provider 미지원 예외 5건** (4-4절) | CKS 노드 IP·`kubeconfig` 미출력, StorageClass·S3 부재 | `sync-endpoints.sh`(5단계)·`bootstrap-cluster.sh`(8단계 멱등)·본인 PC 5분 오프사이트 `backup.sh`/`restore.sh` 분리 | P5 `bootstrap` **61초+253초**·`sync` **15초**·`restore` **1초 MATCH**, S1-DB RPO **27.7초**·RTO **6분 53초**(`evidence/P5-full-recreate.txt`, `S1-db-rpo-rto.txt`) |

### 7-2. 상용화 전 남은 위험과 개선안

| 위험 | 현재 상태 (증거) | 영향 | 개선안 | 우선순위 |
|---|---|---|---|---|
| **엣지 VM 커널 CRITICAL 957 잔존** | P5 새 VM도 템플릿 커널 `6.8.0-71` 부팅·`-155` 설치만 됨(`reboot-required`, `fixed` 465·`affected` 492 — 5-8절, `evidence/P5-full-recreate.txt` 6절) | "패치 설치 ≠ 적용"으로 커널 취약점 상시 노출 | 패치된 골든 템플릿 이미지 사용, 또는 `cloud-init` 첫 부팅 `package_upgrade: true` + `package_reboot_if_required: true`, 상용 운영은 정기 재부팅 창·Canonical Livepatch 도입 | **높음 (P0)** |
| **단일 엣지·단일 DB·단일 컨트롤 플레인 SPOF** | `8/16` 여유 0으로 `edge-nginx`·`db-mariadb`·`control-1` 각 1대(`Valkey`·관측·Argo CD도 `worker-1` 단일 — 2-6절) | VM 1대 장애 시 진입점·DB 쓰기·클러스터 제어면 중단(S1-DB `?nocache=1` 중단 306.5초) | 자원 증설 후 엣지 2대 + Keepalived VRRP/관리형 LB, MariaDB Primary-Replica(또는 관리형 DB), 다중 컨트롤 플레인·외부 오브젝트 스토리지(S3) 오프사이트 백업 전환 | **높음 (P0)** |
| **전체 재생성 30분 목표 미충족** | P5 실측 **59분 57초**(edge 보안 패키지 229개 21분 58초, CKS `530` 실패·정리·재시도, `kubeconfig` 왕복 약 13분, `known_hosts` 1회 실패 — 4-8절, `evidence/P5-full-recreate.txt`) | 재해 복구 시 서비스 정상화 시간 예측성 저하 | 템플릿 패치·edge 보안 패치를 서비스 복구 뒤로 분리, `/etc/kubernetes/admin.conf` 3단계 `kubeconfig` 런북 고정, `sync-endpoints.sh`에 `ssh-keygen -R` 추가, CKS `530` 1회 재시도 런북화 | **높음 (P1)** |
| **Envoy Gateway `v1.8.6` EOL 경과** | CKS `v1.32.5` 호환 제약으로 `v1.8.6` 고정 — **EOL `2026-11-08` 경과**(`THIRD_PARTY.md`, 2-5절) | 게이트웨이 계층 보안 패치 미지원 | K8s 업그레이드(`1.34+`)와 함께 지원 중인 최신 Envoy Gateway·`metrics-server` 마이너 계열로 이행 | **높음 (P1)** |
| **`ufw` 도메인 단위 egress 불가·K8s 정책 세분화 한계** | `edge-nginx` `ufw` `80/443 to any`(4-4·5-7절), `patchstep` NetworkPolicy `podSelector: {}`·Valkey Ingress 미제한·Calico `conntrack` 기존 연결 유지(`evidence/S4-egress-rotation.txt` 7절) | 80/443 위장 외부 유출 미차단, 침해 파드의 Valkey/DB 횡적 접근·장수명 세션 잔존 | FQDN 이그레스 프록시/방화벽 도입, `podSelector`를 `patchstep-api`로 축소 + Valkey `6379` 전용 Ingress 정책 추가, 침해 시 파드 삭제·롤링 병행 | **중간 (P1)** |
| **컨테이너 HIGH 58 잔존 · 전이 의존성 lock 없음** | S5 후 `trixie` CRITICAL 0이나 HIGH **58건**(수정판 있음 11, 베이스 Python 2건 포함) 잔존, `app/requirements.txt` 직접 의존성만 고정(5-8절, `evidence/S5-sbom-patch.txt` 7절) | HIGH 취약점 방치 및 재빌드 시 전이 패키지 변동 위험 | CI 게이트에 `--severity CRITICAL,HIGH --ignore-unfixed` 단계적 추가, `requirements.lock` 해시 고정 및 서명 다이제스트 배포 도입 | **중간 (P2)** |
| **DB 복구 시드 노출 · SLI 미분리 · HPA 미실측** | S1-DB 새 VM 시드 3행 조기 노출(5-6절), S1-4 `stale` 무실패에도 원천 SLI 알림 발화(5-5절), S2 HPA 확장 미실측(5-4절) | 복구 과도기 옛 데이터 캐시 오염, 알림 피로, 스케일 검증 공백 | 복구 모드 시드 비활성(또는 복원 전 `ufw` 3306 차단)·복원 직후 Valkey 키 삭제, 엣지 로그 기반 사용자 SLI 분리, `?nocache=1` 전용 HPA 확장 시험 | **중간 (P2)** |

### 7-3. 회고

사람이 아니라 시스템·절차 관점에서 프로젝트 전 과정을 돌아봤다.

- **잘된 점**
  1. **실측으로 가설을 교정한 태도**: S2에서 계획 가설("DB CPU 포화")이 아니라 API 파드 CPU(`0.999 core`, DB `13.2%`)가 실제 병목임을 수치로 규명했고(`evidence/S2-load-cache.txt` 2-5절), CI 1~3차 실패와 Grafana 메모리 오독도 추정 대신 Linux 컨테이너 재현과 `--containers` 조회로 확정했다(`evidence/P3-cicd-argocd.txt` 2절, `ai-log.md` [P3]).
  2. **2중 검증 하네스(교차 검토·정적 게이트·사람 승인)의 실질적 효과**: Gemini 교차 검토 5편(지적 59건)이 HPA `replicas` 1 순간 축소(G-02)·AIOps `go-template-file` 파일 읽기(A-01)·S4 정책 조기 적용 DB 단절(S-01)을 적용 전에 차단했다(`docs/reviews/*.md`).
  3. **사전 시험과 추적 가능한 증거 체계**: `s5-scan.sh edge pretest`로 OS 미인식 거짓 0건을 사고 전에 적발했고(`evidence/S5-sbom-patch.txt` 0절), `mark.sh` UTC 타임라인 40행과 `evidence/` 기록으로 포스트모템 4편의 시각·수치 누락 0건을 자동 대조했다(`evidence/P5-postmortems-check.txt`).
  4. **한도 여유 0 환경의 다층 방어·복구 실증**: 워커 1→2 전환(−81%), 이중 캐시(99.97%/99.96%·1.9 ms), `stale` 폴백(실패 0%), 5분 오프사이트 복원(RPO 27.7초·RTO 6분 53초), 풀 GitOps 롤백과 `bootstrap-cluster.sh` 멱등 복구를 모두 실측으로 증명했다(`evidence/S1-node-failover.txt`, `S1-db-rpo-rto.txt`, `P5-full-recreate.txt`).
- **아쉬운 점**
  1. **P5 전체 재생성 30분 목표 미달**: 총 **59분 57초**가 소요돼 30분 목표를 넘겼으며, 새 VM 보안 패키지 229개 설치(21분 58초)·CKS `530` 실패·`kubeconfig` 경로 왕복(약 13분)·`known_hosts` 충돌이 겹쳤다(`evidence/P5-full-recreate.txt` 7~8절).
  2. **엣지 커널 CRITICAL 957 잔여와 결정 9 전제 오류**: 최소 sudoers 제약으로 VM 내 재부팅이 불가해 P5 재생성으로 넘겼으나, 새 VM도 템플릿 커널 `6.8.0-71`로 부팅돼 해소되지 않았다(`evidence/P5-full-recreate.txt` 6절, `docs/PROGRESS.md` 결정 9 추가).
  3. **HPA 실스케일아웃 미실측과 지연 구간 미분해**: 엣지 L1 캐시가 피크의 99.89~99.90%를 흡수해 API CPU가 `4~6%`에 머물러 `SuccessfulRescale` 로그를 얻지 못했고, `before`의 k6 p95(348.0 ms)와 앱 p95(246 ms) 간 약 100 ms 차이를 구간별로 분해하지 못했다(`evidence/S2-load-cache.txt` 2-5·6절).
  4. **사전 환경 검증 부족으로 인한 절차 지연**: P1 VPN SNAT 미사전 확인(1차 `apply` 실패), S1-4 1차 404 무효(약 4분), S1-DB 더미 투입 1~3차 무효(약 68분), S4 `s4-preserve.sh` 심볼릭 링크 실패(약 40초), S5 감시 루프 라벨 불일치(약 3분)가 반복됐다(`ai-log.md` [P1]·[P4]).
- **다음에 다르게 할 점**
  1. **사고·재생성·CI 스크립트의 실환경 사전 드라이런 의무화**: 정적 검사만으로는 OS 파일 시스템 차이(심볼릭 링크·`mktemp 0700`·`known_hosts`)와 스캐너 거짓 0건을 잡지 못하므로, CI 게이트는 Linux 컨테이너에서, 사고 스크립트는 사고 전 실제 대상에서 1회 검증한다(`ai-log.md` [P3]·[P4]).
  2. **부트스트랩과 대량 OS 패치의 분리**: 재생성 시 대량 보안 패키지 설치(22분)가 서비스 복구 경로를 막지 않도록 패치된 템플릿 또는 `cloud-init` 첫 부팅 재부팅을 적용하고, VM 패치는 서비스 경로 복구 뒤로 분리한다(`evidence/P5-full-recreate.txt` 8절).
  3. **복구 완료 판정의 데이터·상태 기준 내장**: S1-DB 시드 노출과 S5 감시 루프 지연을 막기 위해 복원 전 3306 차단·복원 후 Valkey 무효화·"최신 버전 = `.meta`" 검증과 차트 라벨 직접 참조를 런북·스크립트에 고정한다(`evidence/S1-db-rpo-rto.txt` 3-5절, `evidence/S5-sbom-patch.txt` 4절).
  4. **검증 목적별 독립 시험·관측 설계**: HPA 검증용 `?nocache=1` 부하 프로파일, 시험 라벨 없는 S4 침해 모의 파드, 사용자 체감(`STALE` 포함)과 원천 장애를 나눈 2계층 SLI를 초기 설계에 포함한다(`scenarios/{S1-outage,S2-growth,S4-security}/postmortem.md`).

### 7-4. 학습 정리 (1~15주차 수업 요소 매핑)

| 주차 | 핵심 수업 요소 | Patchstep 적용 위치 (본문·산출물) |
|---|---|---|
| **1~7주차** | 네트워크·이중화·부하 분산·캐시·모니터링·보안·규모 산정(`W05` 안전계수·`W07-lab` CIDR) | **2-2절 표 참조** (1-5 규모 산정, 2-3 `ufw`·VPN 경계, 4-11 SSH·`ufw` 차단, 5-4 이중 캐시, 5-5 `stale`) |
| **9~10주차** | IaC 선언적 구축(Terraform)·정적 분석·Policy as Code(Conftest)(수업 실습 `week09-iac`)·컨테이너/공급망 보안(`week10-docker`) *(8주차는 실습 폴더 없음)* | 4-1~4-6절(`terraform/`·`tflint`·`trivy`·`patchstep.rego` 3규칙), 5-8절(멀티스테이지·비루트·SBOM·`THIRD_PARTY.md`) |
| **11주차** | Kubernetes 워크로드 이중화·노드 분산·부하 분산(`W11`) | 2-2·5-1·5-2·5-5절(`Deployment`·`PDB`·`HPA`·`topologySpreadConstraints`·Gateway API `Envoy Gateway`) |
| **12주차** | Helm 3 패키징·CI 게이트·Pull GitOps(`Argo CD`)·인프라/앱 상태 분리(`W12`) | 2-5·4-4·4-9·4-10절(`k8s/patchstep`, `.github/workflows/iac-sec-ci.yml`, `patchstep-app.yaml` 자동 동기화·`git revert`) |
| **13주차** | 관측 스택·SLI/SLO·에러 버짓·번레이트 알림(`W13`) | 1-4·5-3절(`kube-prometheus-stack`, `slo-rules.yaml` 기록 8·알림 3, `promtool` 6그룹 단위 시험, Grafana 대시보드) |
| **14주차** | 장애·보안 사고 대응·오프사이트 백업/복원·증거 보존·AIOps·비난 없는 포스트모템(`W14`) | 4-11·5-2·5-5~5-7·6장(`worker_size` 1→2, `backup.sh`/`restore.sh`, `s4-preserve.sh`, `aiops/` `claude -p`, `scenarios/*/postmortem.md`) |
| **기말 과제** | 전체 재생성 검증·상용화 위험 분석·최종 리포트·회고 *(15주차 실습 폴더 없음 — 과제 자체 단계)* | 4-8·7-1~7-3절(`evidence/P5-full-recreate.txt`, 상용화 위험·개선안 표, 비난 없는 회고) |

---

## 부록 A. 평가 항목별 증거 색인

본문 수치의 원 출력은 아래 증거 파일에 있다(모두 IP·비밀 마스킹, `gitleaks` 전체 이력 0건 — `evidence/P6-secrets-license.txt`).

| 평가 항목 | 리포트 절 | 증거 파일 |
|---|---|---|
| A1.1~A1.3 서비스·우선순위·규모 산정 | 1장 | `evidence/P1-design-check.txt` |
| A2.1·A3.1 구성도·전 경로 동작 | 2-1·3-1·5-1절 | `evidence/P2-service-verify.txt`, `evidence/P3-cicd-argocd.txt`, `evidence/P5-full-recreate.txt` |
| A2.2·A4.2 이중화·페일오버 | 2-6·5-2·5-5절 | `evidence/S1-node-failover.txt`, `evidence/S1-db-rpo-rto.txt` |
| A2.3·A4.1 이중 캐시·부하 | 5-4절 | `evidence/S2-load-cache.txt`, `scenarios/S2-growth/k6-*.json` |
| A2.4·A5.1 네트워크·접근 통제 | 2-3·4-11·5-7절 | `evidence/P4-security-access.txt`, `evidence/S4-egress-rotation.txt` |
| A2.5 되돌리기 비싼 결정 8개 | 2-5절 | `evidence/P1-design-check.txt` |
| A3.2 Terraform 전 인프라·전체 재생성 | 4-1~4-4·4-8절 | `evidence/P1-iac-gates.txt`, `evidence/P5-full-recreate.txt`, `evidence/P5-console-zero-masked.png` |
| A3.3·A5.2·A5.3 정적 분석·Conftest·CI·GitOps | 4-5·4-6·4-9·4-10·5-8절 | `evidence/P1-iac-gates.txt`, `evidence/P3-cicd-argocd.txt`, `evidence/S5-sbom-patch.txt` |
| A4.3 SLO·알림 | 1-4·5-3절 | `evidence/P3-observability-slo.txt` |
| A4.4 오프사이트 백업 RPO/RTO | 5-6절 | `evidence/S1-db-rpo-rto.txt` |
| A5.4 비밀·마스킹·라이선스 | 부록 A, `THIRD_PARTY.md` | `evidence/P0-preflight.txt`, `evidence/P6-secrets-license.txt` |
| A6.1~A6.3 AI 하네스·검증·오류 사례 | 4-11·6-3~6-5절 | `evidence/P6-ai-harness.txt`, `ai-log.md`, `scenarios/{S1-outage,S4-security}/ai-diagnosis-1.md` |
| A7.1 Solid Cloud 제약 돌파 | 7-1절 | 위 S1·S2·S5·P3 증거 |
| A7.2·A7.3 FinOps·확장 비용 | 7장 머리말 | **범위 제외**(사용자 결정, `docs/PROGRESS.md` 결정 10) |
| A8.1~A8.4 시나리오 4종·포스트모템 | 5-2~5-8·6-1절 | `scenarios/{S1-outage,S2-growth,S4-security,S5-cve}/{timeline.csv,postmortem.md}`, `evidence/P5-postmortems-check.txt` |

## 부록 B. 전체 재생성 런북 (P5 실측 반영)

P5 재생성(59분 57초, 4-8절)에서 막혔던 곳을 반영한 순서다. 비밀 값은 모두 사람이 별도 터미널에서 넣고, `terraform apply`·`destroy`와 `git push`는 사람이 승인한다.

| 순서 | 명령·작업 | P5 실측 | 막힌 곳과 대응 |
|---|---|---|---|
| 0 | `bash scripts/backup.sh` (최신 백업·`.meta`) | — | `terraform.tfvars`의 DB 비밀번호를 마지막 로테이션 값과 맞춘다 |
| 1 | `terraform plan -destroy` → `destroy` → 콘솔 `0 Used` 캡처 | 2분 1초 | — |
| 2 | `terraform plan` → 정제 plan JSON `conftest test`(9/9) → `apply` | 약 22분 | 엣지 보안 패키지 229개(21분 58초) — 패치된 템플릿 또는 첫 부팅 패치·재부팅(7-2절) |
| 3 | CKS `errorcode 530`이면 콘솔의 Error control VM 삭제 → `plan`(1 add) → `apply` 1회 재시도, 2회 연속이면 중단·보고 | 4분 16초 | 원인은 Solid Cloud 쪽(쿼터 아님) |
| 4 | kubeconfig: control 노드에서 `sudo install -m 600 -o cloud /etc/kubernetes/admin.conf ~/admin.conf` → `scp`로 `~/.kube/patchstep.config` → 원격 사본 삭제 → `kubectl get nodes` | 약 13분(사람 왕복) | `~/.kube/config`는 이 노드에 없다 — 경로를 런북에 고정 |
| 5 | `bash scripts/bootstrap-cluster.sh --step all` → rc=3이면 사람이 `create-app-secret.sh --from-tfvars`·`create-grafana-secret.sh` → 다시 실행 | 61초 + 253초 | Argo CD가 GitHub에서 앱을 자동 복구(35초) |
| 6 | 같은 IP 재할당 대비 `ssh-keygen -R <edge>`·`<db>` → `bash scripts/sync-endpoints.sh --mode=workers --with-db-egress` | 15초 | P5에서는 옛 호스트 키로 1회 실패 — 스크립트에 `ssh-keygen -R` 추가 후보 |
| 7 | `bash scripts/restore.sh <최신 백업>` → `.meta` MATCH | 1초 | — |
| 8 | 검증: 앱 파드 `SHOW GRANTS`·틀린 비밀번호 `1045`, 엣지 경유 `/healthz`·`/api/v1/manifest` `200`(MISS→HIT), Argo CD 초기 admin 비밀번호 변경·초기 Secret 삭제(사람) | — | — |
