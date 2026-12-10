# 패치스텝(Patchstep) 최종 리포트 — 게임 런처 패치 배포 게이트웨이

| 항목 | 내용 |
|---|---|
| 과목 | 「인프라 설계 및 구축」 기말 과제 |
| 작성자 | `{{STUDENT_ID}}` `{{NAME}}` |
| 공개 저장소 | `{{GITHUB_REPO_URL}}` |
| 컨테이너 이미지 | `{{DH_USER}}/patchstep-api:<COMMIT_SHA>` |
| 작성 상태 | **P2 완료분 — 1~3장 설계, 4장 Terraform 구현·P1 배포 실측, 5장 5-1~5-2(서비스 경로·관측 기반, S1-1 워커 급정지 전후 실측)** (1~3장의 성능·가용성·복구 수치는 설계 목표치이며, 나머지 실측값은 P3~P5 수행 후 5~7장에 반영 예정) |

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
- [5. 부하·페일오버·SLO·RPO/RTO 측정](#5-부하페일오버slorporto-측정)
  - [5-1. 서비스 경로·관측 기반 동작 확인 (D-05)](#5-1-서비스-경로관측-기반-동작-확인-d-05)
  - [5-2. S1-1 워커 노드 급정지 — `worker_size` 1→2 전후 (D-06)](#5-2-s1-1-워커-노드-급정지--worker_size-12-전후-d-06)
- [6. 시나리오 4종(S1·S2·S4·S5)·AI 활용](#6-시나리오-4종s1s2s4s5ai-활용)
- [7. 비용·상용화·회고](#7-비용상용화회고)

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
| **클러스터 내부 애드온·워크로드** | `kubeconfig` 미출력으로 `helm`·`kubernetes` provider를 동일 상태에 묶으면 클러스터 생성 시 순환 의존 발생(`W12-theory p21`) | 인프라 층은 Terraform, 클러스터 내부는 Helm 3 + Argo CD 선언적 GitOps와 `scripts/bootstrap-cluster.sh`로 분리(P2·P3에서 작성 예정) | `docs/PLAN.md` 7절, 본문 2-1·3-2절 |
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

P5 단계에서는 P4 시나리오까지 모두 반영한 최종 제출 코드(`worker_size = 2`, `cache_enabled = true`, `stale_enabled = true`, `egress_lockdown = true`, `security_patch_enabled = true`)로 전체 인프라를 완전히 삭제한 뒤 처음부터 다시 구축해 재현성과 복구 소요 시간을 실측할 예정이다. 목표는 전체 절차 합계 **30분 이내**다.

| 순서 | 단계 | 수행 절차 (예정) | 통과 기준 | 목표 / 실측 |
|---|---|---|---|---|
| 1 | 전체 삭제 | 사람 승인 후 `terraform destroy` 실행 | Solid Cloud 콘솔 자원 사용량 **`0 Used`** 확인 | P5에서 측정 |
| 2 | 인프라 재생성 | `terraform plan` → 정제 사본 Conftest(9/9) → 사람 승인 `terraform apply` | CKS(컨트롤 1 + 워커 2)·`edge-nginx`·`db-mariadb` 생성 및 `edge_config_apply` 완료 | P5에서 측정 |
| 3 | 클러스터 부트스트랩 | `~/.kube/patchstep.config` 복사 → `scripts/bootstrap-cluster.sh` 실행 | Envoy Gateway·`kube-prometheus-stack`·Argo CD·`metrics-server` 기동 | P5에서 측정 |
| 4 | 엔드포인트·방화벽 동기화 | `scripts/sync-endpoints.sh --mode=workers --with-db-egress` 실행 | `edge-nginx` upstream(워커 2대)·DB `ufw`·`Endpoints/mariadb`·`NetworkPolicy/patchstep-egress-db`·Prometheus 9100 타깃 반영 | P5에서 측정 |
| 5 | GitOps 복구 | Argo CD `Application/patchstep-app` 자동 동기화(및 DB 백업 복원 확인) | `patchstep` 네임스페이스 워크로드 `Ready` 및 Synced/Healthy | P5에서 측정 |
| 6 | 서비스 복구 확인 | `GET /healthz` 및 `GET /api/v1/manifest` HTTP `200` 복구 시각 측정 | 두 엔드포인트 모두 HTTP `200` 정상 응답 확인 | **목표 총 30분 이내** / P5에서 측정 |

---

## 5. 부하·페일오버·SLO·RPO/RTO 측정

> 5-1·5-2는 P2 실측(2026-12-10). 부하(S2)·SLO·RPO/RTO 절은 P3~P4에서 추가한다.

### 5-1. 서비스 경로·관측 기반 동작 확인 (D-05)

근거: `evidence/P2-service-verify.txt` 1~6절.

| 확인 항목 | 결과 |
|---|---|
| 배포 전 로컬 시험 (`tests/app-local-test.sh`, 더미 DB·Valkey) | 기능 8항목·장애 3항목 통과, 컨테이너 로그에 더미 시크릿 노출 0건 |
| 의존성 장애 시 첫 응답 (로컬) | Valkey 장애 9,925 ms → **614 ms**(redis-py 기본 재시도 끔) / DB 장애 8,036 ms → **2,092 ms**(재연결 1회) 후 이어지는 요청은 회로 차단기로 약 80~130 ms |
| 이미지 | `hyjunoh/patchstep-api:4f45b04`(커밋 SHA 태그, User 10001) — `trivy image` OS CRITICAL 13·HIGH 203(S5 '전' 의도), 앱 의존성 0건, 시크릿 0건 |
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

## 6. 시나리오 4종(S1·S2·S4·S5)·AI 활용

(P4·P5에서 작성 예정)

## 7. 비용·상용화·회고

(P5·P6에서 작성 예정)
