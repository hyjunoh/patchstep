<div class="cover-page">
<div class="cover-label">인프라 설계 및 구축 · 2026학년도 2학기 기말 과제</div>
<h1 class="cover-title">패치스텝 (Patchstep)</h1>
<p class="cover-subtitle">게임 런처 패치 배포 게이트웨이 — 최종 결과보고서</p>
<div class="cover-rule"></div>
<div class="cover-meta">
<div class="cover-meta-row"><span class="cover-meta-label">과목</span><span class="cover-meta-val">인프라 설계 및 구축</span></div>
<div class="cover-meta-row"><span class="cover-meta-label">학번</span><span class="cover-meta-val">{{STUDENT_ID}}</span></div>
<div class="cover-meta-row"><span class="cover-meta-label">이름</span><span class="cover-meta-val">{{NAME}}</span></div>
<div class="cover-meta-row"><span class="cover-meta-label">저장소</span><span class="cover-meta-val">https://github.com/hyjunoh/patchstep</span></div>
<div class="cover-meta-row"><span class="cover-meta-label">컨테이너 이미지</span><span class="cover-meta-val">hyjunoh/patchstep-api:5658d0b</span></div>
<div class="cover-meta-row"><span class="cover-meta-label">작성일</span><span class="cover-meta-val">2026년 12월</span></div>
</div>
</div>

## 0. 한눈에 보기

이 보고서는 게임 런처 패치 배포 게이트웨이 **패치스텝(Patchstep)**을 기획부터 장애 대응까지 직접 구축하고 실측한 기록이다. 정기 점검이 끝나면 수천 대의 PC 게임 런처가 동시에 접속해 최신 패치 버전, 에셋 무결성 검증용 SHA-256 체크섬 목록, 월드 서버 가동 상태를 조회한다. 이 접속 관문을 무중단으로 지키는 것이 프로젝트의 출발점이다.

인프라는 제약이 뚜렷한 DKU Solid Cloud 위에 올렸다. 관리형 로드밸런서와 오브젝트 스토리지가 없고 계정 한도도 인스턴스 **8대**, **8 vCPU / 16 GiB**로 닫혀 있다. 이 한계 안에서 앞단 Nginx 엣지 캐시 VM(`edge-nginx`), CloudStack Kubernetes Service(CKS) 클러스터, MariaDB 원장 VM(`db-mariadb`)을 결합했다. 이후 부하·장애·보안·취약점 4종 시나리오와 전체 삭제 후 재생성까지 모두 실측으로 검증했다.

<div class="flow-wrap">
<div class="flow-grid">
<div class="flow-card step-1">
<div><span class="flow-step">① 기획</span><div class="flow-title">문제·목표 고정</div><div class="flow-desc">가용성 1순위·480 RPS 목표와 규모 산정</div></div>
<div class="flow-chap">1장</div>
</div>
<div class="flow-arrow">→</div>
<div class="flow-card step-2">
<div><span class="flow-step">② 설계</span><div class="flow-title">아키텍처·흐름</div><div class="flow-desc">혼합 구성도·대안 8개·SPOF·3종 도식</div></div>
<div class="flow-chap">2장</div>
</div>
<div class="flow-arrow">→</div>
<div class="flow-card step-3">
<div><span class="flow-step">③ 구축</span><div class="flow-title">IaC·재현성</div><div class="flow-desc">Terraform 모듈·Conftest·CI/GitOps·재생성</div></div>
<div class="flow-chap">3장</div>
</div>
<div class="flow-arrow">→</div>
<div class="flow-card step-4">
<div><span class="flow-step">④ 검증</span><div class="flow-title">정량 실측</div><div class="flow-desc">SLO·S2 부하·S1 페일오버·DB RPO/RTO</div></div>
<div class="flow-chap">4장</div>
</div>
<div class="flow-arrow">→</div>
<div class="flow-card step-5">
<div><span class="flow-step">⑧ 대응</span><div class="flow-title">실전 시나리오</div><div class="flow-desc">S1·S2·S4·S5 타임라인과 포스트모템</div></div>
<div class="flow-chap">5장</div>
</div>
</div>
<div class="crosscut-band">
<span class="crosscut-label">전 과정 평가 영역 (6장)</span>
<span class="crosscut-item"><b>⑤ 보안</b> · 접근 제어·RBAC·시크릿·라이선스 (6-1, 3-3)</span>
<span class="crosscut-item"><b>⑥ AI 활용</b> · 사전 하네스·통계·오류 7건 (6-2)</span>
<span class="crosscut-item"><b>⑦ 창의·상용화</b> · 차별점·비용·확장·회고 (6-3)</span>
</div>
</div>

<div class="story-box">
<span class="story-title">이야기 순서</span>
<b>왜</b> 이 관문을 지켜야 했는지(1장)와 <b>무엇을</b> 어떻게 배치했는지(2~3장)를 먼저 밝힌다. 이어 부하와 장애를 직접 주입해 <b>어떻게 쟀는지</b>(4~5장)를 보여 주고, 전 과정에서 지킨 보안·AI 통제와 <b>무엇을 배웠는지</b>(6장)로 마무리한다.
</div>

### 이 보고서가 풀어낸 핵심 발견 4가지

- **가설을 뒤집은 병목 규명 (S2)**: 처음에는 DB CPU 포화를 예상했다. 그러나 실측에서 DB CPU는 **13.2%**에 머물렀고, 진짜 병목은 API 파드 CPU(**0.999 core**) 스로틀링이었다(`→ 4-2`).
- **복원 2초 전 시드 데이터 조기 노출 (S1)**: MariaDB VM이 같은 사설 IP로 먼저 기동되면서 백업 복원이 끝나기 **2초** 전에 초기 시드 3행이 API와 Valkey에 노출되는 결함을 잡아냈다(`→ 4-4`).
- **거짓 0건 적발과 커널 패치의 한계 (S5)**: 사고 전 실대상 시험에서 OS 미인식 때문에 스캔 결과가 '거짓 0건'으로 나오는 결함을 먼저 적발했다. 또한 "패치 설치 ≠ 재부팅 적용" 구조 때문에 엣지 커널 CRITICAL **957건**이 남는 한계를 확인했다(`→ 5-2`, `6-2`).
- **전체 재생성 59분 57초 미충족 원인 (재현성)**: 서비스 기능과 데이터는 모두 복구됐다. 다만 새 엣지 VM의 보안 패키지 **229개** 설치(**21분 58초**)와 일시적 클러스터 오류, 수동 왕복이 겹쳐 **30분** 목표를 넘겼다(`→ 3-4`).

### 핵심 목표 대 실측 요약

| 지표 | 목표 | Before | After | 개선 폭 | 판정 |
|---|---|---|---|---|---|
| 정상 10분 가용성 | ≥ 99.5% | — | **100%** (비-200 0/1,150, 앱 p95 9.7 ms) | — | 충족 |
| 피크 처리량 (S2) | 480 RPS | 435.7 RPS | **480.0 RPS** (2회 반복) | +44.3 RPS (+10.2%) | 충족¹ |
| 피크 p95 · 에러율 (S2) | < 250 ms · < 0.5% | 348.0 ms | **1.9 ms** · **0.000%** | −346.1 ms (−99.5%) | 충족 |
| 이중 캐시 (S2, L1+L2) | ≥ 92% | DB 1,000건/천요청 | **99.97%** / **99.96%** · DB **0.27건** | DB 조회 −99.97% | 충족 |
| 워커 급정지 완화 (S1) | ≤ 90초 | 246.5초 (수동 복구) | **46.2초** (자동 우회) | −200.3초 (**−81%**) | 충족 |
| 파드 페일오버 (S1) | < 30초 | — | 대체 Ready **7.8초** (실패 0/115) | — | 충족 |
| 3분 장애 `stale` (S1) | 실패 감소 | 실패 158/169 | 실패 **0/171** (`STALE` 161) | −158건 (−100%) | 충족² |
| MariaDB RPO / RTO (S1) | ≤ 5분 / ≤ 10분 | — | RPO **27.7초**(최악 5분) · RTO **6분 53초** · MATCH | — | 충족³ |
| 비정상 송신 대응 (S4) | 탐지 ≤ 2분 · 총 ≤ 10분 · 0건 | — | 탐지 **61초** · 1차 **2분 7초** · 총 **5분 14초** · 차단 후 **0건** | — | 충족 |
| 취약점 패치 (S5) | 역추적 ≤ 30초 · 0건 · ≤ 15분 | CRITICAL 13건 | 역추적 **0.8초**(생성 포함 4.1초) · **0건** · **3분 23초** | −13건 (−100%) | 충족⁴ |
| 전체 `destroy → apply` | ≤ 30분 · 기능 복구 | — | 기능 전부 통과 · 총 **59분 57초** | +29분 57초 | **미충족**⁵ |
| IaC · Conftest · 시크릿 | 미조치 0 · 차단 100% · 시크릿 0 | — | 8종 통과 · 예외 2건 · 위반 4/4 차단 · 35커밋 0건 | — | 충족⁶ |
| 월 비용 (AWS 서울 환산) | 월·사용자당·천건당 산정 | — | **$160.96/월** (등록 $0.00322/명, DAU $0.01150/명) | S2 **−9.2% 이상** | 산정 완료⁷ |

- **판정 보충**: ¹ HPA(자동 파드 확장) 미실측(`→ 4-2`). ² 1차 시도는 404 무효 처리 후 재시도(`→ 4-3`). ³ 5분 주기 백업·해시 MATCH 기준이며 복원 중 시드 3행 조기 노출 발생(`→ 4-4`). ⁴ 컨테이너 CRITICAL 기준이며 엣지 커널 **957건** 잔여(`→ 5-2`). ⁵ 시간 초과(엣지 보안 패키지 229개 설치 21분 58초 등, `→ 3-4`). ⁶ 예외 2건 사유 기재(`→ 3-3`), `gitleaks` 35커밋 0건. ⁷ 상시 8/16 동급 AWS 서울 공식 단가 기준(`→ 6-3`).

### 평가 항목별 보고서 대응표

| 평가 항목 (배점) | 세부 기준 | 본 보고서 절 |
|---|---|---|
| ① 기획·요구사항 (8) | 문제·사용자 · 우선순위·목표 · 규모 산정 | 1장 (1-1~1-4) |
| ② 인프라 설계 (20) | 구성도 일치 · 이중화·SPOF · 분산·캐시 · 네트워크 · 대안 비교 | 2장 (2-1~2-5) |
| ③ 구축·재현성 (12) | 서비스 동작 · `destroy` 후 재생성 · `fmt`/`validate`/변수 분리 | 3장 (3-1~3-4), 4-1 |
| ④ 검증·수치 (15) | 부하·병목 · 장애·페일오버 · SLI/SLO · 백업·RPO/RTO | 4장 (4-1~4-4) |
| ⑤ 보안·DevSecOps (10) | 접근 제어·분리 · 정적 분석·미조치 사유 · Policy/CI · 시크릿·라이선스 | 6-1, 3-3, 2-2 |
| ⑥ AI 활용 (8) | 활용 범위·사전 하네스 · 확인 방법 · AI 오류 사례 2건+ | 6-2 |
| ⑦ 창의·상용화 (7) | 문제 선택·차별점 · 월/사용자당 비용 · 확장 변화·위험 | 6-3 |
| ⑧ 시나리오 대응 (20) | 상황·목표 · 타임라인·로그 · 개선·전후 수치 · 포스트모템 | 5장 (5-1~5-2), 4장 |

---

## 1. ① 기획 — 고객, 문제 정의와 요구사항

서버를 띄우기 전에 누구를 위해 무엇을 지키는지 먼저 못 박아야 한다. 이 장에서는 정기 점검 직후의 트래픽 폭주와 폐쇄망 운영 제약을 문제로 정의하고, 가용성 1순위·보안 2순위 기준 아래 서비스 요구사항과 정량 목표를 고정한다.

### 1-1. 문제 정의와 사용자 범위

패치 배포 게이트웨이가 멈추면 게임 서버가 멀쩡해도 이용자 전원이 게임을 켜지 못한다. 정기 점검이 끝나거나 대형 확장팩이 열리면 수천 대의 PC 게임 런처가 동시에 매니페스트 버전과 에셋 SHA-256 체크섬을 요청한다. 단일 장애 지점이나 DB 병목 하나가 전체 접속 관문을 마비시킬 수 있다.

운영 환경의 제약도 문제를 키웠다. 외부 CI 러너가 들어올 수 없는 VPN(`10.8.0.0/24`) 폐쇄망에서 긴급 취약점 패치(S5)나 침해 차단·비밀 교체(S4)를 수동으로 처리하면 복구가 늦어지고 감사 이력이 빠진다. 여기에 관리형 로드밸런서와 오브젝트 스토리지가 없고 계정 한도 여유가 **0**인 Solid Cloud 환경까지 겹친다. 따라서 다층 가용성과 선언적 재현성을 처음부터 함께 설계해야 했다.

| 사용자·대상 | 가정 규모 `[가정]` | 역할 및 트래픽 특성 |
|---|---|---|
| 등록 게임 런처 계정 | **50,000명** | 점검 종료·확장팩 오픈 시 동시 접속 집중 |
| 일일 런처 실행 (DAU) | **14,000명** | 1인당 일 평균 5회 조회 (일 **70,000요청**, 읽기 98% 이상) |
| 라이브 배포 엔지니어 | **25명** | 신규 매니페스트 등록(`POST`) · 긴급 롤백 |
| 관리 대상 월드 서버 | **20개** | 1분 주기 상태 이력 보관 · 실시간 조회 |
| 데이터 범위 | 더미 메타·체크섬·월드 상태 | 실제 게임사 정보·개인정보·대용량 바이너리 미사용 |

### 1-2. 기능 및 보안·규제 요구사항

트래픽의 98% 이상이 읽기이므로 대량 런처 조회 경로와 운영자의 원장 쓰기 경로를 분명히 나누었다. 최소 기능 제품(MVP)에는 서비스 API뿐 아니라 장애·보안 시나리오를 실측할 헬스체크, 지표, 장애 주입 인터페이스도 포함했다.

런처는 게이트웨이가 내려주는 SHA-256 체크섬을 믿고 패치 파일을 검증한다. 그래서 보안은 다층 방어(Defense in Depth) 원칙으로 나누어 설계했다. 네트워크 경계는 VPN, 호스트 방화벽(`ufw`), 네임스페이스 4분리, Calico 정책으로 진입과 이탈을 막는다. 계정은 SSH 키 전용, 최소 `sudoers`, DB DML 전용 계정, 쿠버네티스 읽기·조치 RBAC 분리로 권한을 최소화한다. 컨테이너와 공급망은 비루트 실행(`USER 10001`), 커밋 SHA 태그, Trivy·Conftest·`gitleaks` 정적 게이트로 보호했다.

| 영역 | 핵심 항목 | 동작 및 통제 기준 |
|---|---|---|
| **MVP 조회** | `GET /api/v1/manifest`, `/worlds` | 최신 패치·더미 SHA-256 체크섬·월드 20개 상태 (`edge-nginx` L1 → Valkey L2 → MariaDB) |
| **MVP 쓰기** | `POST /api/v1/manifest` | 토큰 인증 원장 등록 · Valkey 캐시 즉시 무효화 |
| **MVP 관측·주입** | `/healthz`, `/metrics`, `POST /fault_injection` | 헬스체크 · Prometheus 지표 · 통제 장애 주입(외부 경로 404 차단) |
| **확장 기능** | `stale` 폴백 · Pull GitOps · CycloneDX SBOM | 장애 시 만료 캐시 대체 응답 · 배포 키 없는 Argo CD 동기화 · SBOM 역추적 |
| **네트워크·권한** | VPN · `ufw` · ns 4분리 · Calico `NetworkPolicy` | SSH 키 전용 · 최소 `sudoers` · DB `'patchstep_app'@'10.0.%'` DML 한정 · RBAC 분리 |
| **공급망·게이트** | 비루트(`USER 10001`) · SHA 태그 · 정적 게이트 | Trivy · Conftest · `gitleaks` 자동 검사 |

### 1-3. 우선순위와 핵심 트레이드오프

모든 목표를 동시에 최대로 끌어올릴 수는 없다. 패치 게이트웨이에서는 응답이 잠시 느린 것보다 관문이 멈추거나 변조된 체크섬이 내려가는 피해가 훨씬 크다. 그래서 의사결정 우선순위를 **1순위 가용성 → 2순위 보안·규제**로 고정했다. 피크 성능(**480 RPS**, p95 **< 250 ms**)과 자원 한도(**8 vCPU / 16 GiB**, 외부 과금 **0원**)는 두 우선순위를 지키는 범위 안에서 만족해야 할 제약 조건으로 두었다.

이 기준을 제한된 클라우드에 적용하면서 되돌리기 어려운 세 가지 트레이드오프를 감수하고 보완책을 짝지었다.

| 설계 결정 | 얻는 것 | 양보한 것 | 보완책 |
|---|---|---|---|
| **2계층 이중 캐시** (Nginx L1 15초 + Valkey L2 30초) | 원본 부하 **92% 이상** 절감 · 장애 시 `stale` 응답 | 신규 패치 반영 최대 **15~30초** 지연 | 쓰기 시 Valkey 즉시 삭제 · L1(15초) < L2(30초) |
| **워커 2대 상시 배치** (8/16 한도, 여유 0) | 워커 SPOF 제거 · 파드 분산·PDB 실증 | `control-1`·`edge-nginx`·`db-mariadb` 잔존 SPOF · 임시 VM 불가 | `stale` 폴백 · PC 5분 오프사이트 백업 · `create_before_destroy` 미사용 |
| **공개 GitHub + Argo CD 풀 GitOps** | VPN 인바운드·배포 키 없는 동기화 · 감사 추적 | 공개 저장소 시크릿·사설 IP 노출 위험 | `gitleaks` pre-commit·CI 스캔 · 비밀·사설 IP Git 밖 분리 |

### 1-4. 수치 목표(SLI·SLO)와 규모 산정 근거

목표를 막연한 구호로 두면 검증할 수 없다. SLI(서비스 수준 지표)는 실제로 측정하는 가용성과 지연 값이고, SLO(서비스 수준 목표)는 그 지표가 반드시 지켜야 할 운영 기준선이다. 등록 계정 **50,000명**과 안전계수 **1.2**를 출발점으로 피크 부하, 원본 통과량, 오류 예산, 연간 데이터량을 계산해 용량 근거로 삼았다.

- **피크 처리량 `[가정]`**: 점검 직후 동시 접속자 `50,000명 × 4% = 2,000명` × 5초당 1회(`0.2 req/s`) × 안전계수 `1.2` = **480 RPS**
- **원본 통과 목표**: 이중 캐시 히트율 **92%** 가정 시 `480 × (1 − 0.92)` = **38.4 RPS** 이하
- **월 허용 중단 시간(Error Budget)**: 실습 SLO **99.5%** = `720h × 0.005` ≈ **3.6시간/월** (상용 목표 **99.9%** = **43.2분/월**)

| 연간 데이터 항목 | 산정식 `[가정]` | 연간 용량 | 비중 |
|---|---|---|---|
| 패치 매니페스트·체크섬 메타 | `52회/년 × 2,000건 × 0.5 KB` | **0.05 GB/년** | 0.4% |
| 월드 20개 1분 주기 상태 이력 | `20개 × 525,600분/년 × 150 B` | **1.58 GB/년** | 13.3% |
| 런처 조회·감사 로그 | `70,000요청/일 × 365일 × 0.4 KB` | **10.22 GB/년** | 86.3% |
| **연간 합계** | `0.05 + 1.58 + 10.22` | **11.85 GB/년 (월 약 0.99 GB)** | **100%** |

아래 표는 정상 운영과 4종 시나리오에서 달성해야 할 정량 목표와 시간 예산이다.

| 지표 | 설계 목표 | 측정 수단 | 핵심 기준 · 시간 예산 |
|---|---|---|---|
| 서비스 가용성 SLO | **≥ 99.5%** | Prometheus (`sre:sli_availability:ratio_rate5m`) | `/api/v1/.+` 5xx 기준 (4xx·`/healthz` 제외) |
| 피크 부하·지연·캐시 | **480 RPS** · p95 **< 250 ms** · 에러 **< 0.5%** · 히트율 **≥ 92%** | k6 (`tests/k6-s2.js`, 120 VU) · PromQL | 캐시 OFF vs L1+L2+HPA 대조 |
| 장애 페일오버 (S1) | 워커 급정지 **≤ 90초** · 파드 **< 30초** | 1초 `curl` · `mark.sh` UTC 타임라인 | `worker_size` 1→2 · `PDB`(`minAvailable: 1`) · `stale` |
| DB 복구 RPO / RTO | **RPO ≤ 5분** / **RTO ≤ 10분** | PC `backup.sh`(5분) · `restore.sh` · `PatchstepMariaDBHostDown` | 감지 1.5 + AI ≤ 2.0 + `plan`/`apply`/`restore`/`sync` 4.0 = **7.5분** |
| 보안 사고 대응 (S4) | 총 **≤ 10분** · 차단 후 수신 **0건** | `PatchstepEgressSpike` · `sink.log` | 탐지 2 + 차단 3 + 로테이션 5 = **10분** |
| 긴급 취약점 패치 (S5) | SBOM **≤ 30초** · CRITICAL **0건** · 총 **≤ 15분** | `trivy sbom` · `trivy image` | 스캔 2 + 빌드 6 + 배포 7 = **15분** |

---

## 2. ② 설계 — 아키텍처와 동작 흐름

자원 한도가 8 vCPU / 16 GiB로 닫힌 환경에서는 모든 계층을 물리적으로 이중화할 수 없다. 이 장에서는 앞단 엣지 캐시 VM, CKS 이중 워커 클러스터, MariaDB 원장 VM을 한 공유망에 결합한 아키텍처와 대안 비교, SPOF 분석, 그리고 3종 동작 흐름을 정리한다.

### 2-1. 전체 구성도와 자원 예산

인프라를 그릴 때 가장 중요한 원칙은 설계도와 실제 자원의 1:1 일치다. 앞단 `edge-nginx` VM, CKS 클러스터, `db-mariadb` VM을 Solid Cloud 공유망(`10.0.0.0/16`)에 배치했고, 아래 구성도의 모든 노드 이름을 실제 Terraform 리소스·Kubernetes 오브젝트와 맞췄다. 상시 운영에서는 `scripts/sync-endpoints.sh`가 엣지를 두 워커의 NodePort(`30080`)로 분산한다. 다만 S1 워커 급정지 전후 측정 구간에만 공정한 비교를 위해 `control-1` 단일 진입점으로 고정했다.

```mermaid
flowchart TB
  Client["런처·운영 PC\n(VPN)"]
  Ext["GitHub·Docker Hub"]

  subgraph SC["Solid Cloud (10.0.0.0/16)"]
    EdgeVM["edge-nginx VM\n(L1 15s·stale·ufw)"]

    subgraph CKS["CKS patchstep_cks (v1.32.5)"]
      Ctrl["control-1\n(Medium 2/4)"]
      GW["Gateway/patchstep-gw ×2\n(envoy-patchstep-gw)"]
      API["Deployment/patchstep-api\n(2~4 · PDB · HPA)"]
      Valkey["Deployment/valkey\n(L2 30s)"]
      SvcDB["Service+Endpoints/mariadb"]
      Ops["관측·Argo CD\n(worker-1)"]
    end

    DBVM["db-mariadb VM\n(MariaDB·ufw)"]
  end

  PCBackup["본인 PC 백업\n(~/dr-backup)"]

  Client -->|"80"| EdgeVM
  EdgeVM -->|"30080"| GW
  GW -->|"patchstep-route"| API
  API -->|"6379"| Valkey
  API -->|"3306"| SvcDB
  SvcDB -->|"3306"| DBVM
  Ctrl -.->|"제어·스케줄링"| API
  Ops -.->|"443 Pull"| Ext
  Ops -.->|"동기화·9100"| API
  Ops -.->|"9100"| EdgeVM
  Ops -.->|"9100"| DBVM
  DBVM -->|"5분 백업"| PCBackup
```

요청은 앞단에서 원장까지 다층 분산과 **L1/L2 이중 캐시**를 거친다. L1/L2 이중 캐시는 앞단 엣지(L1)와 클러스터 내부 메모리(L2) 두 단계에서 반복 조회를 먼저 응답하는 구조다. `edge-nginx`가 L7 업스트림(`max_fails=1`, `fail_timeout=5s`)으로 두 워커의 `Gateway/patchstep-gw`(NodePort `30080`)에 요청을 분산한다. 이어 `HTTPRoute/patchstep-route`와 `Service/patchstep-api`가 양쪽 워커의 API 파드(HPA 2~4, PDB 최소 1)로 넘긴다. 읽기는 Nginx L1 캐시(15초)와 Valkey L2 캐시(30초, 500 ms 실패 시 DB 폴백)가 차례로 흡수한다.

자원 예산은 계정 한도 **8대 · 8 vCPU / 16 GiB** 안에서 단계적으로 전환했다. 초기에는 `control-1`·`worker-1`(Medium 2/4)과 `edge-nginx`·`db-mariadb`(Small 1/2)의 **4대 · 6 vCPU / 12 GiB**로 시작해 워커 1대 기준선을 쟀다. S1에서 `worker_size`를 `1 → 2`로 제자리 적용해 **5대 · 8 vCPU / 16 GiB**(여유 **0**) 상시 구성으로 전환했다. 여유가 0이므로 임시 VM과 `create_before_destroy`를 금지했다. 또한 관측(`kube-prometheus-stack` `94.6.0`), Argo CD(`10.2.2` / `v3.4.6`), Valkey는 `worker-1`(`role=core-ops`)에, 부하·장애 워크로드는 `worker-2`(`role=workload`)에 분리 배치해 메모리 가드 상한 **85%**(실측 최대 **72%**)를 지켰다.

### 2-2. 네트워크와 접근 경로 분리

외부 노출 면적을 최소화하기 위해 Solid Cloud 공유망(`10.0.0.0/16`)에는 공인 IP와 포트포워딩을 **0건**으로 두었다. 모든 외부 접근은 VPN(`10.8.0.0/24`)으로만 열린다. 초기 배포에서 VPN 서버가 클라이언트 주소를 단일 주소(`{{VPN_NAT_IP}}/32`)로 SNAT한다는 사실을 확인했고, 두 VM의 `ufw` 허용 출발지를 실측 SNAT 주소로 고정했다(`→ 3-4`). 각 경계에 적용한 보안 검증 결과는 6-1절에 모았다.

| 대상 / 주체 | 허용 경로 · 포트 | 격리 및 통제 |
|---|---|---|
| `edge-nginx` (`{{EDGE_IP}}`) | In: `22`·`80` ← `{{VPN_NAT_IP}}/32`, `9100` ← 워커 / Out(S4 후): `30080`·`53`·`123`·`80/443`(apt) | `edge_config_apply` (`ufw`) + 노드 IP 연동 (`80/443` 전체 허용은 잔존 위험) |
| CKS 4개 네임스페이스 | `patchstep`, `envoy-gateway-system`(`30080`), `monitoring`(`30030`·`30090`·`30093`), `argocd` | S4 Calico `NetworkPolicy` 2종(`patchstep-egress-allow`, `patchstep-egress-db`), `argocd` 443 무영향 |
| `db-mariadb` | In: `22` ← `{{VPN_NAT_IP}}/32`, `3306`·`9100` ← 워커만 | `ufw` + SSH 키 전용, `'patchstep_app'@'10.0.%'` DML 최소 권한 |
| CI / CD / AI | CI: VPN 밖 스캔만 / CD: 아웃바운드 443 풀 / AI: 로컬·읽기 전용 `ai-reader` | CI `apply` 불가, Argo CD 배포 키·인바운드 **0건** |

### 2-3. 주요 설계 대안 비교와 트레이드오프

구축 뒤에 바꾸기 비싼 결정은 시작 전에 대안과 손익을 따져야 한다. 학내 클라우드 제약과 장기 유지보수 관점에서 8개 핵심 결정을 비교해 확정했다.

| 결정 영역 | 채택 | 검토 대안 | 채택 이유와 트레이드오프 |
|---|---|---|---|
| 1. 클라우드 | **DKU Solid Cloud 단독** (무료, 8/16) | AWS / GCP / NCP | 과금 0원 재현; 관리형 LB 부재·한도 제약을 보완 설계로 돌파 |
| 2. 워크로드 | **혼합형(엣지 VM + CKS + DB VM)** | VM 전용 / CKS+DB | VM `ufw`·Nginx `stale`과 K8s HPA·PDB·Gateway API·GitOps 통합 실증 |
| 3. 게이트웨이 | **Gateway API + Envoy Gateway `v1.8.6`** | `ingress-nginx`, Traefik | `ingress-nginx` 2026-03 은퇴 대응, `EnvoyProxy` 2파드 분산 (**EOL `2026-11-08` 잔여 위험**) |
| 4. 원장 DB | **별도 VM + MariaDB 10.11** | CKS StatefulSet, PostgreSQL | CKS StorageClass **0건** 실측 확인, 백업·복원 신뢰성 확보 |
| 5. 백업 저장소 | **본인 PC 오프사이트 (`~/dr-backup`)** | Solid Cloud S3, MinIO | S3 풀 미제공, 한도 여유 0으로 백업 VM 불가, MinIO 소스 전용 전환 |
| 6. CI/CD | **GitHub Actions + Argo CD 풀 GitOps** | Self-hosted runner, 수동 Helm | VPN 인바운드·배포 키 없이 선언적 동기화·`git revert` 감사 확보 |
| 7. L2 캐시 | **Valkey `8.0-alpine`** (BSD-3-Clause) | Redis 8 (다중 라이선스) | 라이선스 단순성과 Redis 프로토콜 완전 호환 |
| 8. Helm | **Helm 3 (`v3.22.0` 고정)** | Helm 4 | 검증된 차트 호환성과 `2027-02-10`까지 보안 지원 유지 |

### 2-4. 전 구성요소 SPOF 분석

**SPOF(단일 장애점)**는 하나가 멈추면 서비스 전체가 멈추는 구성요소다. 한도 여유가 0인 탓에 없앨 수 없는 잔존 SPOF 3개와 제어면 구성요소를 숨기지 않고 보완책과 함께 명시했다.

| 구성요소 | SPOF 여부 | 제거 또는 보완 방식 | 남는 위험과 대응 |
|---|---|---|---|
| `Deployment/patchstep-api` | **제거됨** | replicas 2~4, `topologySpreadConstraints`, `PDB`(최소 1), HPA | 2노드 동시 장애 시 중단 → 재생성 |
| `Deployment/envoy-patchstep-gw` | **제거됨** | `EnvoyProxy` CRD replicas 2 (양 워커 각 1) | 2노드 동시 장애 시 중단 → 재생성 |
| **CKS 워커 노드** | **제거됨** (초기 예 → S1 후 아니오) | S1 `.tf` 커밋 `worker_size 1 → 2` 제자리 확장 | 정지 시 `NodeNotReady`까지 **46.2초** 부분 실패 → `stale` 완화(`→ 4-3`) |
| **`control-1`** (컨트롤 플레인) | **잔존 SPOF** | 단일 컨트롤(`control_nodes_size = 1`) | API·배포 중단(기존 파드 일시 유지) → Git 단일 출처 + 재생성 |
| **`edge-nginx` VM** | **잔존 SPOF** | 8/16 여유 0으로 VRRP 불가 | 진입점 중단 → 스테이트리스 재생성 + 비상 NodePort(`30080`) 우회 |
| **`db-mariadb` VM** | **잔존 SPOF** | 8/16 여유 0으로 복제본 불가 | 쓰기 중단·손실 위험 → PC 5분 백업(RPO ≤ 5분, RTO ≤ 10분) + `stale` |
| Valkey · 관측 · Argo CD | **부분 / 제어면 SPOF** | Valkey 500 ms DB 폴백, 관측·Argo CD 요청 경로 비영향 | 일시 지연 → L1 흡수 및 재기동 자동 복구 |

### 2-5. 동작 흐름 도식 (요청 처리·배포·시나리오 대응)

정적인 구성도만으로는 장애나 배포 시점에 각 계층이 어떻게 맞물리는지 보이지 않는다. 요청 처리, 배포, 시나리오 대응의 세 흐름을 도식으로 정리했다.

#### 1) 요청 처리 흐름

런처의 `GET /api/v1/manifest` 요청은 `edge-nginx` L1 캐시(15초)가 먼저 응답한다. 캐시가 만료되거나 비어 있을 때만 Envoy Gateway를 거쳐 API 파드의 Valkey L2(30초, 500 ms)와 MariaDB 원장을 조회한다. 백엔드가 멈추면 엣지 `stale` 폴백이 직전 정상 응답을 대신 돌려준다.

```mermaid
sequenceDiagram
  autonumber
  participant L as 게임 런처 (VPN)
  participant E as edge-nginx (L1 15s)
  participant G as Gateway/patchstep-gw
  participant A as Deployment/patchstep-api
  participant V as Deployment/valkey (L2 30s)
  participant D as Service/mariadb → db-mariadb

  L->>E: GET /api/v1/manifest
  alt L1 캐시 HIT (15s 이내)
    E-->>L: 200 OK (X-Cache-Status: HIT)
  else L1 MISS / EXPIRED
    E->>G: upstream NodePort 30080 (1/5s)
    alt 백엔드 장애 (stale 활성)
      E-->>L: 200 OK (X-Cache-Status: STALE)
    else 정상 전달
      G->>A: HTTPRoute/patchstep-route
      A->>V: GET manifest:latest (500ms)
      alt L2 HIT
        V-->>A: JSON 반환
      else L2 MISS 또는 Valkey 장애 폴백
        A->>D: SELECT patchstep.manifests (3306)
        D-->>A: 원장 행 반환
        A-->>V: SETEX 30s (가능 시)
      end
      A-->>G: 200 OK (/metrics 갱신)
      G-->>E: 200 OK
      E-->>L: 200 OK (L1 15s 저장)
    end
  end
```

#### 2) 배포 흐름

**풀 방식 GitOps**는 클러스터 안의 Argo CD가 Git 저장소를 직접 확인해 선언된 상태와 실제 배포를 맞추는 방식이다. 모든 변경은 로컬 `gitleaks`와 공개 GitHub Actions CI를 먼저 통과한다. 인프라는 VPN 내부 PC에서 `plan`·Conftest 확인과 사람 승인을 거쳐 적용한다. 앱은 CI를 통과한 SHA 이미지를 푸시하면 Argo CD가 아웃바운드 HTTPS 폴링으로 무중단 롤링 배포한다.

```mermaid
flowchart LR
  Dev["개발자 (diff 확인·승인)\n+ AI 초안/검증\n→ gitleaks pre-commit"]
  Git["공개 GitHub\n저장소 (push)"]
  CI["GitHub Actions CI\n(VPN 밖)\nfmt · validate · tflint ·\ntrivy · conftest ·\ngitleaks · sbom"]
  Plan["PC (VPN 내부):\nterraform plan + Conftest\n→ 사람 승인 후 apply\n+ sync-endpoints.sh"]
  Img["CI Docker 빌드 ·\nTrivy CRITICAL 차단\n→ Docker Hub\n(커밋 SHA 태그 푸시)"]
  Tag["values.yaml\n태그 커밋\n→ GitHub"]
  Argo["Argo CD Pull 동기화\n(HTTPS 443)\n→ Deployment/patchstep-api\n무중단 롤링"]

  Dev --> Git --> CI
  CI -->|"IaC 게이트 통과"| Plan
  CI -->|"이미지·SBOM 통과"| Img --> Tag --> Argo
```

#### 3) 시나리오 대응 흐름

사고 대응은 감지, 판단, 승인, 검증의 순서로 표준화했다. Prometheus 알림, 1초 `curl`, Trivy SBOM으로 이상을 잡고 `mark.sh`로 UTC 타임라인을 남긴다. S1과 S4에서는 읽기 전용 AI 진단을 차단·`plan`과 병렬로 돌리되 모든 변경은 사람 승인을 거친다. 대응이 끝나면 전후 수치 검증과 포스트모템으로 마감한다.

```mermaid
flowchart TB
  Detect["감지: Prometheus 알림 · 1초 curl · Trivy SBOM\n(mark.sh UTC 타임라인 기록)"]
  Branch{"시나리오 분기"}
  S1["S1 장애\n워커 1→2 · stale 1/5s\nDB 소실 AI진단 ∥ apply·restore"]
  S2["S2 트래픽 성장\nk6 병목 확인 → L1+L2+HPA\n2회 반복 검증"]
  S4["S4 보안 사고\n증거보존 ∥ AI진단 → 1차 차단\n→ Secret 로테이션·Argo CD"]
  S5["S5 긴급 취약점\nSBOM 역추적 → 베이스 교체·CI 차단\n∥ 엣지 보안 패치"]
  Human["사람 명령 재확인 · plan/Conftest 승인 후 실행"]
  Verify["전후 수치 검증 + 포스트모템 (근본 원인·재발 방지)"]

  Detect --> Branch
  Branch --> S1 --> Human
  Branch --> S2 --> Human
  Branch --> S4 --> Human
  Branch --> S5 --> Human
  Human --> Verify
```

---

## 3. ③ 구축 — Terraform 배포와 재현성

코드로 선언하고 언제든 지웠다 다시 세울 수 있어야 폐쇄망 장애 복구가 성립한다. 이 장에서는 Terraform 모듈 구조와 프로바이더 미지원 예외 5건, 정적 분석·Conftest·CI/GitOps 파이프라인을 정리하고, 최종 전체 재생성이 **59분 57초**로 30분 목표를 넘긴 원인을 해부한다.

### 3-1. Terraform 코드 구조, 변수 분리와 `edge-nginx` 단일 반영 경로

환경이 커질수록 리소스 경계와 민감 정보 분리가 중요하다. 인프라는 Terraform `v1.17.1`(전 모듈 `>= 1.17.0, < 2.0.0`)과 `cloudstack/cloudstack` `0.5.0`으로 루트(`terraform/`)와 3개 모듈(`cks`, `edge-nginx`, `db-mariadb`)에 나누어 선언했다.

| 모듈 | 핵심 리소스 및 속성 |
|---|---|
| `module.cks` | `cloudstack_kubernetes_cluster.patchstep_cks` (CKS `1.32.5`, Medium, `worker_size` 1→2, `control_nodes_size=1`, 20 GB) + SSH 키페어 |
| `module.edge_nginx` | `cloudstack_instance.vm` (Small, 20 GB, `expunge=true`, `ignore_changes=[user_data]`), `terraform_data.edge_config_apply` |
| `module.db_mariadb` | `cloudstack_instance.vm` (Small, 20 GB, `expunge=true`, `ignore_changes=[user_data]`), `terraform_data.db_firewall_policy` |

민감 변수 4개는 `sensitive = true`로 선언해 Git 밖 로컬 `terraform.tfvars`에만 분리했다. 방화벽 허용 대역 변수(`admin_cidrs`, `http_allowed_cidrs`)는 기본값을 없애 `0.0.0.0/0`·`::/0` 입력을 차단했다. 시나리오 제어 변수는 `.tf` 기본값 커밋으로 관리하고, `outputs.tf`의 6개 출력은 동기화·백업 스크립트와 연동했다. `db-mariadb`의 `ignore_changes = [user_data]`는 S4 비밀번호 로테이션 시 DB VM이 불필요하게 재생성되는 일을 막는다.

CloudStack 프로바이더에는 운영 중 VM 설정을 바꾸는 API가 없다. 그래서 `edge-nginx`는 `user_data` 변경을 무시하고, 모든 설정을 `terraform_data.edge_config_apply` 단일 경로와 root 검증 래퍼(허용 파일 6종 격리 복사로 TOCTOU 완화)로만 반영했다. 시험 변경(`upstream_max_fails` 3→4→3) 실측에서 VM 재생성 **0건**, `boot_id`·`uptime`·`EDGE_IP` 불변, 적용 **4.3초**, 원복 **8.6초**, `nginx -T` 해시 일치와 `plan` drift **0**을 확인했다. SSH 의존성과 수동 편집 미감지는 수동 편집 금지, 해시 기록, `nginx -t` 실패 시 `.bak` 자동 복원으로 보완했다.

### 3-2. Provider 미지원 예외 5건과 대체 수단

Terraform만으로 풀리지 않는 구간을 감추면 재생성 때 반드시 막힌다. CloudStack 프로바이더가 지원하지 않거나 순환 의존을 일으키는 5개 항목을 분리하고 대체 스크립트와 실측 시간을 기록했다.

| 미지원 항목 | 미지원 사유 | 대체 수단 | 실측 결과 |
|---|---|---|---|
| **CKS 노드 IP·동적 방화벽** | 노드 IP 미출력·DHCP 할당 | `scripts/sync-endpoints.sh` 5단계 동기화 | 초기 **7초**, 전체 재생성 **15초** |
| **CKS `kubeconfig` 출력** | 클러스터 속성 미제공 | 컨트롤 노드 `/etc/kubernetes/admin.conf` 복사 | `kubectl get nodes` Ready 확인 |
| **클러스터 애드온·워크로드** | `kubeconfig` 미출력 순환 의존 | `scripts/bootstrap-cluster.sh` 8단계 + Helm 3 + Argo CD | **61초 + 253초**, Argo CD **35초** |
| **VM 내부 설정 갱신** | 운영 중 설정 API 부재 | `terraform_data.edge_config_apply` + root 래퍼 | 적용 **4.3초** / 원복 **8.6초**, IP 불변 |
| **`ufw` FQDN egress 제한** | IP·포트 기반만 지원 | `apt`용 `80·443/tcp` 전체 허용(잔존 위험) | S5 `apt` 보안 패치 정상 동작 |

### 3-3. 정적 분석·Policy as Code(Conftest)·CI/GitOps 파이프라인

잘못된 방화벽 규칙이나 취약한 이미지는 적용 전에 막아야 한다. 모든 IaC와 매니페스트 변경은 로컬 정적 분석 8종, Conftest 3규칙, GitHub Actions CI 게이트를 거쳐 반영했다.

| 검사 게이트 | 도구 · 고정 버전 | 실측 결과 | 예외 사유 및 한계 |
|---|---|---|---|
| 포맷·구문·린트 | `terraform fmt`/`validate` (`v1.17.1`), `tflint 0.66.0` | `fmt` 1건·`required_version` 3건 수정 후 **0건**(`rc=0`) | 없음 |
| IaC 보안 스캔 | `aquasec/trivy:0.76.1` | Terraform·앱 **0건**, 차트 `KSV-0125`(MEDIUM) **2건 예외** | `.trivyignore.yaml` 3경로 한정(보상: SHA·CI·SBOM), CloudStack 규칙은 Conftest 보완 |
| 셸·줄 끝 | `shellcheck 0.12.0`, YAML/`bash -n` | `shellcheck` **0건**, cloud-init 5종 통과, CRLF 11파일 변환 후 CR **0건** | 없음 |
| **Conftest 3규칙** | `conftest 0.71.1` (`deny_open_cidr`·`deny_over_quota`·`deny_missing_hygiene`) | 정제 plan JSON 검사(비밀 0), 단위 **11/11**, 정상 **9/9**, 위반 **4/4 차단(100%)**, 실 plan 6회+ **9/9 통과** | 동적 워커 `/32`(80·9100) 범위 밖 → IPv4 정규식·`/32` 고정 통제 |
| **GitHub Actions CI** | `.github/workflows/iac-sec-ci.yml` (`secrets`·`iac`·`image`) | 초기 1~3차 실패 수정 후 **7회 연속 + S5 수동 푸시 통과**(약 1분~1분 24초) | Actions SHA 고정, `push_image=true` 시에만 통과 이미지 푸시 |
| **Argo CD GitOps** | 차트 `10.2.2` (`v3.4.6`), `AppProject/patchstep` | 배포 키 **0건**, whitelist **6종**·`Secret` 차단, 인수 **9초**, `replicas 2→3` **42초**, `git revert` **110초**, `refresh=normal` S4 **22초**·S5 **43초** | `/spec/replicas` `ignoreDifferences` 적용, 수동 `helm upgrade` 금지 |

### 3-4. 초기 배포 교훈과 전체 재생성 재현 시험 (59분 57초 — 시간 목표 미충족)

선언적 인프라의 진짜 검증은 모든 자원을 지운 뒤 처음부터 다시 띄워 보는 것이다. 초기 1차 `apply`에서는 6개 리소스 중 5개(CKS **3분 1초**)가 성공했으나 `edge_config_apply`가 SSH 타임아웃으로 실패했다. VPN 서버가 `10.8.0.0/24`를 단일 주소(`{{VPN_NAT_IP}}`)로 SNAT했기 때문이다. 컨트롤 노드 `SSH_CLIENT`를 실측한 뒤 CIDR을 필수 변수로 바꾸고 VM 2대만 `-replace` 재적용해 해결했다.

이후 모든 시나리오 개선(`worker_size=2`, `cache`·`stale`·`egress_lockdown`·`security_patch_enabled` 모두 `true`, upstream `1/5s`)을 담은 최종 코드(이미지 `5658d0b`)로 전체 `destroy → apply`를 실측했다. 서비스 기능은 전부 복구됐으나 총 **59분 57초**가 걸려 30분 목표는 **미충족**으로 판정했다.

| 구간 | 소요 | 실측 결과 |
|---|---|---|
| 1. 전체 `destroy` | **2분 8초** | `6 destroyed`(명령 2분 1초), 콘솔 **0 Used** 캡처 |
| 2. 콘솔 확인 · `plan` · Conftest | **약 3분** | `6 to add`, Conftest **9/9 통과** |
| 3. `apply` 1차 (edge 패치 · CKS 실패) | **약 22분** | `edge_config_apply` **21분 58초**(보안 패키지 **229개**); CKS `errorcode: 530` 실패(쿼터 무관) |
| 4. 콘솔 정리 · CKS 재시도 | **약 6분 16초** | 정리·`plan` 약 2분 + CKS 재시도 **4분 16초**, 3노드 `Ready`(`v1.32.5`) |
| 5. `kubeconfig` 확보 | **약 13분** | `/etc/kubernetes/admin.conf` 복사(초기 경로 오안내로 왕복 2회) |
| 6. 부트스트랩 + Secret 생성 | **7분 14초** | 1차 **61초**(`rc=3`) → Secret 2종 → 2차 **253초**, Argo CD **+35초** 자동 복구 |
| 7. `sync-endpoints` · `restore` · 검증 | **5분 13초** | `known_hosts` 옛 키 정리 후 2차 **15초**, `restore.sh` **1초 MATCH**(`rows=5/5`) |
| **합계 (시작 → 엣지 200·데이터 확인)** | **59분 57초** | **시간 목표(≤ 30분) 미충족** (기계 작업 추정 약 38분 `[추정]`), **전 기능 통과** |

재생성 직후 앱 파드 `SHOW GRANTS` 최소 권한, 틀린 비밀번호 `1045 Access denied`, 복원 데이터 `rows=5/5`(`latest_version: "9.9.3"`), 엣지 `/healthz` `200`(`Server: nginx`), `/api/v1/manifest` `MISS → HIT`를 모두 확인했다. 다만 새 엣지 VM도 템플릿 커널 `6.8.0-71-generic`으로 부팅되고 `6.8.0-155`는 설치만 돼 커널 CRITICAL **957건**이 그대로 남아 잔여 위험으로 확정했다(`→ 6-3`).

---

## 4. ④ 검증 — 부하·장애·SLO·복구 정량 실측

측정하지 않은 가용성은 가설일 뿐이다. 이 장에서는 정상 경로 가용성과 SLO 알림을 먼저 검증한 뒤, 480 RPS 부하(S2), 워커·파드·3분 503 장애(S1), MariaDB VM 소실·복구(S1)를 직접 주입해 개선 전후 수치를 비교한다.

### 4-1. 서비스 전 경로 동작과 관측·SLO·알림 검증

장애를 주입하기 전에 평상시 경로와 관측 파이프라인이 정확히 움직이는지 확인해야 한다. 로컬 사전 시험에서는 `redis-py` 기본 재시도를 꺼 Valkey 장애 첫 응답을 `9,925 ms → 614 ms`로 줄였다. DB 장애 역시 재연결 1회(`2,092 ms`) 뒤 회로 차단기로 `80~130 ms` 수준에서 방어했다. 클러스터 배포 후에는 `edge-nginx → Envoy(30080) → patchstep-api → Valkey / MariaDB` 전 경로 `200`, `/fault_injection`·`/docs` 외부 `404`, Prometheus 12개 수집 잡 전체 `up`, 전 노드 메모리 **44.6% 이하**(상한 85%)를 확인했다.

관측 계층은 `PrometheusRule/patchstep-slo`에 기록 규칙 **8개**와 알림 **3종**(`PatchstepAvailabilityBurnRateHigh`, `PatchstepMariaDBHostDown`, `PatchstepEgressSpike`)을 단일 그룹(`interval: 15s`)에 배치해 평가 시차를 없앴다. 이어 `promtool test rules` **6그룹 전부 통과**와 Grafana 대시보드(패널 11·PromQL 15) 자동 로드를 검증했다.

정상 10분 가용성 실측에서는 엣지 경유 1초 주기 호출 총 **1,150건**(`/manifest`·`/worlds` 각 575건)을 보냈다. 비-200 응답은 **0건**이었고, 가용성 SLI(`5m`/`15m`/`1h`)는 모두 **`1`**(100%, 목표 ≥ 99.5% 충족)을 유지했다. 앱 p95는 **`9.7 ms`**(엣지 p95 `40.1`/`36.6 ms`), Valkey 히트율은 **`96.7%`**, 파드 송신은 최대 **`3.1 KB/s`**(알림 오탐 0건)였다.

### 4-2. 부하 테스트와 병목 분석 (S2)

정기 점검 직후 480 RPS 폭주가 몰릴 때 목표 지연(< 250 ms)과 에러율(< 0.5%)을 지키는지 실측했다. `loadtest` 네임스페이스의 k6 Job(`grafana/k6:2.4.0`)을 `worker-1`에 배치해 초당 요청을 `0→40→120→240→480 RPS`(각 1분)로 올린 뒤 **480 RPS 3분 피크**와 30초 감소를 실행했다. 최대 동시 사용자(maxVUs)는 120, 경로 비율은 `/manifest` 80%와 `/worlds` 20%로 고정했다. 캐시를 끈 개선 전 1회와 이중 캐시·HPA를 켠 개선 후 2회를 반복 측정해 재현성을 확인했다.

<div class="compare-grid">
<div class="compare-card before">
<div class="compare-head"><span class="compare-badge">BEFORE</span> 캐시 OFF · 2파드 (개선 전)</div>
<ul class="metric-list">
<li>피크 처리량: <b>435.7 RPS</b> (목표 480 미달, <code>dropped 7,981</code>)</li>
<li>피크 p95 지연: <b>348.0 ms</b> (앱 246 ms, 목표 &lt; 250 ms 초과)</li>
<li>병목 지점: API 파드 CPU <b>0.999 core</b> 포화 (DB는 13.2%)</li>
<li>원장 부담: 요청 1,000건당 DB 조회 <b>1,000건</b> (히트율 0%)</li>
</ul>
</div>
<div class="compare-arrow">→</div>
<div class="compare-card after">
<div class="compare-head"><span class="compare-badge">AFTER</span> 이중 캐시 L1+L2 · HPA (2회 반복)</div>
<ul class="metric-list">
<li>피크 처리량: <b>480.0 / 480.0 RPS</b> (<code>dropped 0</code>, +10.2%)</li>
<li>피크 p95 지연: <b>1.9 / 1.9 ms</b> (에러율 <b>0.000%</b>, −99.5%)</li>
<li>자원 여유: API 파드 CPU <b>0.011 / 0.010 core</b> (DB 4.7 / 4.5%)</li>
<li>원장 부담: 요청 1,000건당 DB <b>0.27건</b> (히트율 <b>99.97% / 99.96%</b>)</li>
</ul>
</div>
</div>

| 지표 (피크 3분) | 목표 | Before (캐시 OFF·2파드) | After (1회 / 2회) | 개선 폭 | 판정 |
|---|---|---|---|---|---|
| 피크 평균 RPS | 480 | 435.7 (`dropped 7,981`) | **480.0** / **480.0** (`dropped 0`) | +44.3 (+10.2%) | 충족 |
| 피크 p95 지연 (k6) | < 250 ms | 348.0 ms (앱 246 ms) | **1.9** / **1.9 ms** (앱 23 / 22 ms) | −346.1 ms (−99.5%) | 충족 |
| 피크 실패율 | < 0.5% | 0.000% | **0.000%** / **0.000%** | 0.000%p 유지 | 충족 |
| 이중 캐시 히트율 (L1+L2) | ≥ 92% | 0% (`bypass 77,672`) | **99.97%** / **99.96%** (L1 99.89 / 99.90%) | +99.96~99.97%p | 충족 |
| API 파드 CPU 합 최대 | — | **0.999 core** (`500m×2` 포화) | **0.011** / **0.010 core** | −98.9~99.0% | — |
| DB VM CPU 최대 (평균) | — | 13.2% (12.5%) | **4.7%** (1.1%) / **4.5%** (1.0%) | −8.5~8.7%p | — |
| DB 조회 / 요청 1,000건 | — | 1,000건 | **0.27건** / **0.27건** | −99.97% | — |
| HPA 복제본 (`min 2/max 4`) | 2~4 | 2 (HPA 없음) | 2 (CPU 5~6%) / 2 (CPU 4~6%) | 확장 없음 | 한계¹ |

- **판정 보충**: ¹ HPA(자동 파드 확장) 실제 확장(`SuccessfulRescale`) 미실측 — 설정과 지표 수집 정상만 확인.

Nginx L1 캐시, Valkey L2 캐시, HPA를 함께 켜자 요청 처리 구조가 바뀌었다. 엣지 L1이 피크 요청의 **99.89~99.90%**를 앞단에서 즉시 응답했고, 만료돼 앱으로 넘어온 소수의 요청 중에서도 **69.1~74.1%**를 Valkey L2가 받아냈다. 그 결과 요청 1,000건당 DB 조회는 **1,000건 → 0.27건**으로 줄고 API 파드 CPU는 **0.010~0.011 core**로 내려가며 피크 p95 지연이 **348.0 ms → 1.9 ms**로 단축됐다.

두 가지 실험 한계도 분명히 남겼다. 첫째, L1 캐시가 부하 대부분을 흡수해 API CPU가 **4~6%/50%**에 머물렀으므로 **HPA 실제 확장(`SuccessfulRescale`)은 미실측**이다(지표 수집과 설정 정상만 확인). 둘째, 개선 후 **480.0 RPS**는 시험 상한이지 포화점이 아니다. k6가 `worker-1`에 공존했으나 k6 CPU 최대 **295m**(limit 30%)·메모리 **≤ 70%**로 부하 발생기 포화는 없었다.

### 4-3. 장애 주입과 페일오버 측정 (S1 워커·파드·`stale`)

이중화 설계가 실제 장애 순간에도 버티는지 확인하기 위해 워커 급정지, 파드 삭제, 3분 전면 503 장애를 차례로 주입했다.

워커 급정지 시험은 진입점을 `control-1:30080`으로 고정하고 캐시와 `stale`을 끈 채 진행했다. 개선 전(워커 1대)에는 **246.5초**(실패 **213/213건**) 동안 전면 중단돼 콘솔에서 수동 Start를 눌러야 했다. `worker_size=2`로 바꾼 뒤에는 `worker-2`가 꺼진 상태에서도 `NodeNotReady`와 동시에 자동 우회해 **46.2초**(실패 **18/27건**, 목표 ≤ 90초, **−81%**) 만에 회복했다. 롤링 시 새 노드로 파드가 몰리는 결함은 `matchLabelKeys`와 `nodeTaintsPolicy: Honor`를 추가해 측정 전에 시정했다.

파드 페일오버는 캐시 우회 경로(`/api/v1/manifest?nocache=1`)에서 `worker-2` API 파드를 삭제해 쟀다. 대체 파드가 **7.8초**(목표 **< 30초**) 만에 Ready됐고 **115건** 중 실패는 **0건**(최대 `94 ms`)이었다. 남은 46.2초 부분 실패와 백엔드 전면 장애를 앞단에서 흡수하기 위해 3분 503 장애(`/fault_injection` 180초 503, `port-forward` 주입)로 `stale`과 업스트림 설정 전후를 대조했다. 1차 시도는 엣지 경유 404를 미확인해 `[무효]`로 분리한 뒤 재측정했다.

<div class="compare-grid">
<div class="compare-card before">
<div class="compare-head"><span class="compare-badge">BEFORE</span> 단일 워커 · <code>stale</code> OFF (<code>3/30s</code>)</div>
<ul class="metric-list">
<li>워커 급정지: <b>246.5초</b> 전면 중단 (실패 213/213, 수동 복구)</li>
<li>3분 503 장애: 실패 <b>158 / 169건 (93.5%)</b></li>
<li>창 종료 뒤 잔여 실패: <b>21건</b> (<code>+201.9초</code>까지)</li>
<li>사용자 체감 중단: <b>190.5초</b></li>
</ul>
</div>
<div class="compare-arrow">→</div>
<div class="compare-card after">
<div class="compare-head"><span class="compare-badge">AFTER</span> 이중 워커 · <code>stale</code> ON (<code>1/5s</code>)</div>
<ul class="metric-list">
<li>워커 급정지: <b>46.2초</b> 자동 우회 (실패 18/27, <b>−81%</b>)</li>
<li>파드 페일오버: 대체 Ready <b>7.8초</b> (실패 <b>0/115건</b>)</li>
<li>3분 503 장애: 실패 <b>0 / 171건 (0.0%)</b> (<code>STALE</code> 161 · <code>HIT</code> 10)</li>
<li>사용자 체감 중단: <b>0초</b> (중앙값 <code>13.5 ms</code> · 잔여 실패 0건)</li>
</ul>
</div>
</div>

| 지표 (3분 503 장애 창, `/api/v1/manifest`) | Before (`stale off`, `3/30s`) | After (`stale on`, `1/5s`) | 개선 폭 |
|---|---|---|---|
| 장애 창 실패 (비-200) | **158 / 169건 (93.5%)** (`502` 153·`503` 5) | **0 / 171건 (0.0%)** (`STALE` **161**·`HIT` 10) | −158건 (−93.5%p) |
| 창 종료 뒤 잔여 실패 | **21건** (`fail_timeout 30s`, `+201.9초`까지) | **0건** | −21건 (−100%) |
| 사용자 체감 중단 시간 | **190.5초** | **0초** (중앙값 `13.5 ms`·최대 `74 ms`) | −190.5초 (−100%) |
| 원천 번레이트 알림 (`BurnRateHigh`) | 주입 `+183초` Firing | 백그라운드 갱신 503으로 `+88초` Firing¹ | 참고값¹ |

- **판정 보충**: ¹ 사용자 실패는 0건이나 SLI가 원천(API) 기준이고 15분 창에 이전 실패가 남아 참고값으로만 쓰며, 사용자·원천 SLI 분리가 필요하다.

### 4-4. 오프사이트 백업·복구와 RPO/RTO 측정 (S1 MariaDB 소실)

복원해 보지 않은 백업은 가설이다. **RPO**는 '잃은 데이터의 시간 범위', **RTO**는 'DB를 쓰지 못한 시간'이다. 단일 `db-mariadb` VM을 일부러 잃고 백업으로 되살려 RPO(≤ 5분)와 RTO(≤ 10분)를 쟀다. 본인 PC(`~/dr-backup`)에서 `scripts/backup.sh`로 15분·5분 주기 백업과 `.meta`(행 수·해시)를 회수하고 더미 데이터(`9.9.1`, `9.9.2`)를 넣은 뒤 `terraform destroy -target=module.db_mariadb`(`expunge=true`)로 VM을 소실시켰다.

<div class="timeline-box">
<div class="timeline-caption">S1 MariaDB VM 소실·복구 타임라인 (5분 주기 백업 기준)</div>
<div class="timeline-track">
<div class="timeline-node">
<div class="timeline-dot dot-backup"></div>
<div class="timeline-label">백업 완료</div>
<div class="timeline-sub">PC 오프사이트 (<code>backup.sh</code>)<br><code>9.9.1</code> 포함 · <code>.meta</code> 해시 기록</div>
</div>
<div class="timeline-line seg-rpo"></div>
<div class="timeline-node">
<div class="timeline-dot dot-t0"></div>
<div class="timeline-label">사고 발생 (T0)</div>
<div class="timeline-sub"><code>db-mariadb</code> VM 소실<br><code>expunge=true</code> · <code>9.9.2</code> 미백업</div>
</div>
<div class="timeline-line seg-rto"></div>
<div class="timeline-node">
<div class="timeline-dot dot-t1"></div>
<div class="timeline-label">복구 완료 (T1)</div>
<div class="timeline-sub"><code>restore.sh</code> · <code>9.9.1</code> 확인<br><code>.meta</code> MATCH (<code>rows=4/4</code>)</div>
</div>
</div>
<div class="timeline-brackets">
<div class="bracket-card rpo">
<div class="bracket-title">RPO 실측: 27.7초 (목표 ≤ 5분 충족)</div>
최악 RPO <b>5분</b>(개선 전 15분) · 손실 데이터 더미 <b>1건</b>(<code>9.9.2</code>)
</div>
<div class="bracket-card rto">
<div class="bracket-title">RTO 실측: 6분 53초 (목표 ≤ 10분 충족)</div>
알림 <code>+75초</code> · AI <code>28초</code> · VM <code>22초</code> · 복원 <code>96초</code> · 동기화 <code>7초</code> + 승인 대기
</div>
</div>
</div>

| 지표 (S1 DB 소실) | 목표 | Before (15분 주기) | After (5분 주기) | 개선 폭 | 판정 |
|---|---|---|---|---|---|
| 최악 RPO (백업 주기) | ≤ 5분 | 15분 | **5분** | −10분 (−66.7%) | 충족 |
| 실측 RPO (`T0 − 백업`) | ≤ 5분 | 5분 29.7초 | **27.7초** | −5분 2.0초 (−91.6%) | 충족 |
| 손실 데이터 | — | 더미 2건 (`9.9.1`·`9.9.2`) | **더미 1건** (`9.9.2`) | −1건 (−50.0%) | — |
| 복구 RTO · 무결성 | ≤ 10분 · 100% | — | **6분 53초** · `.meta` **MATCH** (`rows=4/4`) | 목표 대비 −3분 7초 | 충족¹ |

- **판정 보충**: ¹ 시드 3행 조기 노출을 반영해 `9.9.1` 확인 시점을 보수적 RTO로 집계했다.

소실 직후 `PatchstepMariaDBHostDown` 알림이 **`+75초`** 만에 발화했고, AIOps `claude -p`가 **`28초`** 만에 원인을 적중시키며 `plan`과 병행했다. VM 재생성(**22초**), `restore.sh`(**96초**), `sync-endpoints.sh`(**7초**)와 승인 대기를 합쳐 복구를 마쳤다. 캐시 우회 `?nocache=1` 원천 중단은 **306.5초**였다.

---

## 5. ⑧ 대응 — 4종 시나리오 실전 대응과 포스트모템

장애와 보안 사고는 수치만 재고 끝내면 다시 터진다. 이 장에서는 장애(S1)·성장(S2)·보안(S4)·취약점(S5) 4종 시나리오의 탐지·판단·조치 흐름과 포스트모템을 정리한다. S1·S2의 세부 실측은 4장과 겹치지 않게 요약하고, 4장에 없는 S4·S5의 실측 수치는 빠짐없이 기록했다.

### 5-1. 시나리오 4종 종합 비교

모든 대응 시각은 `scripts/mark.sh`로 시나리오별 타임라인 CSV(총 **40행**)에 기록했다. 기록된 시각은 포스트모템 4편과 자동 대조해 누락·오기 **0건**을 확인했다.

| 시나리오 | 목표 | Before | After | 개선 폭 · 판정 | 주요 변경 파일 |
|---|---|---|---|---|---|
| **S1 장애** | 완화 ≤ 90초 · 파드 < 30초 · `stale` · RPO ≤ 5분 / RTO ≤ 10분 | 워커 246.5초 · `stale` 158/169 · RPO 15분(5분 29.7초) | 워커 **46.2초** · 파드 **7.8초**(0실패) · `stale` **0/171** · RPO **27.7초** · RTO **6분 53초** | **달성** (워커 **−81%**, `stale` **−100%**)¹ | `variables.tf`, `deployment-api.yaml`, `envoyproxy.yaml`, `backup.sh` |
| **S2 성장** | 480 RPS · p95 < 250 ms · 에러 < 0.5% · 히트율 ≥ 92% | 435.7 RPS · p95 348.0 ms · 히트율 0% | **480.0 RPS** · p95 **1.9 ms** · 히트율 **99.97%/99.96%** (2회) | **달성** (RPS **+10.2%**, p95 **−99.5%**)² | `variables.tf`, `values.yaml` |
| **S4 보안** | 탐지 ≤ 2분 · 1차 ≤ 3분 · 총 ≤ 10분 · 수신 0 | 파드 157건 · 엣지 187건 무차단 유출 | 탐지 **61초** · 보존 8초 · 1차 **2분 7초** · 총 **5분 14초** · 수신 **0건** | **달성** (유출 **−100%**)³ | `networkpolicy-egress.yaml`, `values.yaml`, `variables.tf`, `s4-rotate-db-password.sh` |
| **S5 취약점** | 역추적 ≤ 30초 · CRITICAL 0 · 총 ≤ 15분 | CRITICAL 13(HIGH 206) · `nginx/1.24.0 (Ubuntu)` | 역추적 **0.8초/4.1초** · CRITICAL **0**(HIGH 58) · `Server: nginx` · 롤아웃 **3분 23초** | **달성** (CRITICAL **−100%**, HIGH **−71.8%**)⁴ | `app/Dockerfile`, `iac-sec-ci.yml`, `variables.tf`, `values.yaml` |

- **판정 보충**: ¹ 1차 404 무효, 시드 3행 조기 노출. ² HPA 확장 미실측. ³ `ufw` `80/443 any`, `podSelector` 광범위. ⁴ 엣지 커널 **957건** 잔여 확정.

### 5-2. 시나리오별 대응 타임라인·조치·포스트모템

#### 1) S1 인프라 장애

워커 급정지, 파드 삭제, 3분 503, MariaDB 소실 4종 장애를 순차 주입해 탐지부터 복구까지 전 과정을 검증했다(상세 수치는 `→ 4-3`, `4-4`).

| 단계 | 핵심 경과 및 조치 | 결과 · 판정 |
|---|---|---|
| 탐지 | 워커 급정지 첫 실패·`NodeNotReady`, 503 첫 비-200·번레이트 Firing, DB `PatchstepMariaDBHostDown` Firing(`+75초`) | 원 로그 6종 · 알림 확인 |
| 1차 조치 | `worker_size` 1→2, `worker-2` 파드 삭제, `stale on`·`1/5s`, DB AI 진단(**28초**, 적중) ∥ `plan`(Conftest 9/9) | 사람 승인 · 병렬 진단 |
| 해결 | 워커 자동 우회(**46.2초**, 개선 전 246.5초), 대체 Ready(**7.8초**), `stale` 무중단, DB `apply`(22초)·`restore`(96초)·`sync`(7초) | 워커 **−81%** · `stale` 실패 0건 |
| 검증 | 파드 실패 0/115, `stale` `STALE` **161건**(개선 전 190.5초 중단), DB `.meta` **MATCH**·`9.9.1` 확인(**RTO 6분 53초**, RPO **27.7초**) | 전 목표 충족 (1차 404 무효 분리) |

- **포스트모템**: 근본 원인은 워커 1대 SPOF, `matchLabelKeys` 누락, `stale` 비활성, `fail_timeout 30s`, `node-monitor-grace-period`(약 40초), 그리고 새 DB VM의 같은 IP + `cloud-init` 자동 시드였다. `worker_size=2`, `matchLabelKeys`, `stale_enabled=true`, `1/5s`, 5분 백업은 영구 반영했다. 시드 비활성 또는 복원 전 3306 차단, Valkey 키 삭제, 사용자 SLI 분리는 상용 후속으로 이월했다.

#### 2) S2 트래픽 성장

정기 점검 직후 480 RPS 폭주를 k6로 재현해 실제 병목을 찾고 이중 캐시·HPA 개선을 2회 반복 확인했다(상세 수치는 `→ 4-2`, 비용 영향은 `→ 6-3`).

| 단계 | 핵심 경과 및 조치 | 결과 · 판정 |
|---|---|---|
| 탐지 (기준선) | 캐시 OFF 부하(**7.8분**) 중 120 VU 포화(`Insufficient VUs`), API CPU `500m×2` 스로틀링 | 435.7 RPS · p95 **348.0 ms** (Failed) |
| 1차 조치 | `cache_enabled=true`, `VALKEY_BYPASS=false`, `hpa.enabled=true` 커밋 → Argo CD 롤링 + `apply`(6초) | 무중단 반영 · Conftest 9/9 |
| 해결 (1회차) | 개선 후 1회차 480 RPS 단계 부하(**7.6분**) | **480.0 RPS** · p95 **1.9 ms** · 히트율 **99.97%** PASS |
| 검증 (2회차) | 안정화 반복 2회차 부하(**7.7분**) | **480.0 RPS** · p95 **1.9 ms** · 히트율 **99.96%** PASS |

- **포스트모템**: 미캐시 구간에서는 요청당 HMAC 서명·직렬화·DB 조회가 DB(13.2%)보다 먼저 API CPU(`500m`)를 포화시켰다. 개선 후에는 L1이 99.9%를 흡수해 HPA 확장이 일어나지 않았다. 임시 워커 `/32`는 재생성 전 제거했고, `?nocache=1` HPA 시험과 구간별 지연 분해를 후속 과제로 남겼다.

#### 3) S4 보안 사고 — 비정상 외부 송신 및 시크릿 로테이션

침해된 파드와 엣지 VM에서 내부 데이터가 외부로 새는 상황을 가정해 탐지, 증거 보존, 1차 차단, 시크릿 로테이션까지 전 단계를 실측했다. 폐쇄망에서 역방향 통신이 불가하므로 클러스터 안 `mock-sink`(`:19999` / NodePort `31999`)를 수신처로 두고 침해 모의 파드(`s4-mock-sender`, 2 MiB/s·더미 키 이름 노출)와 `edge-nginx`(1 KiB/s) 송신을 동시 주입했다.

| 단계 | 핵심 경과 및 조치 | 결과 · 판정 |
|---|---|---|
| 탐지 | `PatchstepEgressSpike` Firing (pending `+31초` · firing **`+61초`**, API·Valkey 오탐 0건) | ≤ 2분 충족 |
| 1차 조치 | AI 병렬 진단(**30초**, 적중) ∥ 차단 전 증거 보존(심볼릭 링크 오류 40초 지연 → 재실행 **8초**, 원본 41개) → Calico 정책 2종(0.2초·7초) + `ufw` `apply`(**4.8초**, Conftest 9/9) | 감지 후 **2분 7초** 완화 (≤ 3분 충족) |
| 해결 (2차) | `s4-rotate-db-password.sh`(6초, DB+Secret 3키 교체) → 커밋 push + Argo CD `refresh=normal` **22초** 롤아웃 | 감지→재배포 **총 5분 14초** (≤ 10분 충족) |
| 검증 | `sink.log` 파드 **157건**·엣지 **187건** → 차단 후 **0건**(파드 `fail` 124·엣지 `fail` 113), 옛 DB `Access denied`·무인증/옛 토큰 **401**·새 토큰 **201**, `/healthz`·Ubuntu 미러 **200** | 전 목표 충족 |

- **포스트모템**: 초기에는 egress 정책과 `ufw` 아웃바운드 차단이 없었고, `s4-preserve.sh`의 Windows 심볼릭 링크를 미리 시험하지 않아 40초가 지연됐다. `egress.enabled: true`, `podAnnotations: secret-rotated-at`, `egress_lockdown: true`를 영구 커밋했다. 남은 `ufw` `80/443 any`, `podSelector: {}`, Valkey Ingress, Calico `conntrack` 한계는 FQDN 프록시, 정책 축소, 침해 파드 강제 삭제로 이월했다.

#### 4) S5 긴급 취약점 패치

**SBOM(소프트웨어 자재명세서)**은 컨테이너 이미지 안에 들어 있는 패키지와 버전 목록을 기록한 명세서다. 운영 이미지(`python:3.11.4-slim-bullseye`)에 CRITICAL **13건**(수정판 없음 5건: `zlib1g`, `perl-base`, `libdb5.3`) 공지가 뜬 상황을 가정해 Trivy `0.76.1`(동일 DB) 기반 SBOM 역추적과 컨테이너·엣지 병렬 패치를 수행했다.

| 단계 | 핵심 경과 및 조치 | 결과 · 판정 |
|---|---|---|
| 탐지 | CycloneDX SBOM 역추적(**운영 0.8초·보수 4.1초**, CRITICAL **13**·HIGH **206**) + 엣지 스캔(`+23초`) | ≤ 30초 충족 |
| 1차 조치 (병렬) | `python:3.11-slim-trixie` 교체·CI CRITICAL 차단·`security_patch_enabled=true` ∥ 엣지 `apply`(**26.4초**, Conftest 9/9, `apt` 3패키지) | 엣지 `Server: nginx` 완화 |
| 해결 | CI 3잡 통과·푸시(`5658d0b`) → `after` 스캔 **CRITICAL 0 · HIGH 58** → 태그 커밋 + Argo CD 롤아웃 | 롤아웃 **`+3분 23초`** (≤ 15분 충족) |
| 검증 | CRITICAL **13→0건**(HIGH **206→58건**, 수정판 11건), 엣지 `nginx/1.24.0 (Ubuntu)`→**`nginx`**, 엣지 사용자 영역 **0/0**, `/healthz`·`/manifest` 200 | 복구 기록 **6분 43초** (감시 루프 라벨 불일치 3분 지연) |

- **포스트모템**: CI CRITICAL 차단(`--exit-code 0` 제거)과 OS 미인식 실패 처리를 영구 고정했다. 전이 의존성 lock 파일, 수정판 HIGH 차단, 엣지 커널 정기 재부팅 창 또는 Livepatch를 후속 과제로 남겼다.

---

## 6. 전 과정 평가 영역 — ⑤ 보안 · ⑥ AI 활용 · ⑦ 창의·상용화

보안과 AI 통제, 그리고 상용화 검토는 특정 단계에 끝나지 않고 프로젝트 전 과정에 걸쳐 작동했다. 이 장에서는 접근 제어·시크릿·라이선스 검증(⑤), 사전 AI 하네스와 적발된 AI 오류 7건(⑥), 그리고 비용·확장성·잔여 위험·회고(⑦)를 묶어 정리한다.

### 6-1. ⑤ 보안 — 접근 제어·최소 권한·시크릿·라이선스

네트워크 경계에서 멈추지 않고 호스트, 쿠버네티스 RBAC, 코드 시크릿, 오픈소스 라이선스까지 네 층위를 모두 실측 검증했다. 정적 분석·Conftest·CI 게이트 실측은 3-3절에, 네트워크 경로 표는 2-2절에 수록했다.

경계 보안의 핵심은 공인 IP·포트포워딩 **0건**, VPN SNAT(`{{VPN_NAT_IP}}/32`) 고정, `edge-nginx`·`db-mariadb` `ufw` 최소 개방, CKS 4개 네임스페이스 분리, 그리고 S4 Calico `NetworkPolicy` 2종(`patchstep-egress-allow`, `patchstep-egress-db`)이다.

<div class="perm-grid">
<div class="perm-card allow">
<div class="perm-head">허용된 최소 권한 (Allow)</div>
<ul class="perm-list">
<li><b>호스트 SSH · sudo</b>: <code>ubuntu</code> 키 로그인만 허용, <code>NOPASSWD</code> <b>4개 명령</b> 한정</li>
<li><b>DB 계정</b>: <code>'patchstep_app'@'10.0.%'</code> DML 최소 권한 한정</li>
<li><b>AIOps RBAC (<code>ai-reader</code>)</b>: 2시간 토큰으로 <code>patchstep</code> 읽기와 <code>pods/log get</code>만 허용</li>
<li><b>운영자 RBAC (<code>sre-operator</code>)</b>: <code>pods/eviction create</code> <b>1개</b>만 추가</li>
</ul>
</div>
<div class="perm-card deny">
<div class="perm-head">실측 차단된 경로 · 권한 (Deny)</div>
<ul class="perm-list">
<li><b>호스트 로그인</b>: 비밀번호 로그인 및 <code>root</code> 접속 거부(<code>rc=255</code>)</li>
<li><b>호스트 방화벽</b>: <code>edge ↔ db</code>, <code>PC → db 3306/9100</code> 접속 3~5초 시간 초과 및 <code>[UFW BLOCK]</code></li>
<li><b><code>ai-reader</code> 차단</b>: <code>Secret</code>·<code>ConfigMap</code>·<code>exec</code>·쓰기 전부 거부 (<code>can-i</code>·실토큰·별도 터미널 일치)</li>
<li><b>코드 · 배포</b>: <code>gitleaks</code> 35커밋 시크릿 <b>0건</b>, Argo CD <code>Secret</code> 동기화 차단</li>
</ul>
</div>
</div>

- **호스트·네트워크 접근 제어**: 두 VM에서 비밀번호와 `root` 로그인을 막아 `root` 거부(`rc=255`)와 `ubuntu` 키 로그인 성공을 확인했다. `ubuntu`는 `NOPASSWD` **4개 명령**만 허용했고, `edge ↔ db`와 `PC → db 3306/9100` 비허용 접속이 모두 3~5초 시간 초과와 `[UFW BLOCK]`으로 차단됐다.
- **Kubernetes RBAC 분리**: `k8s/rbac/`의 `ServiceAccount/ai-reader`(2시간 토큰)는 `patchstep` 읽기와 `pods/log get`만 열고 Secret·ConfigMap·`exec`·쓰기를 막았다. 운영자 `sre-operator`는 `pods/eviction create` **1개**만 추가했다. `can-i` 대행, 실토큰 시험, 사람 별도 터미널 Secret 검증이 모두 일치했다.
- **시크릿·마스킹 점검**: `gitleaks 8.30.1`로 **35커밋**(4.17 MB)과 작업 사본 **193개**를 스캔해 누출 **0건**(`rc=0`)을 확인했다. 사설 IP, 이메일, 학번, 이름, 로컬 사용자 경로 모두 **0건**이며 캡처 3장도 마스킹을 확인했다.
- **오픈소스 라이선스**: `THIRD_PARTY.md`에 로컬 도구 **17종**, 이미지·앱 **9종**, 클러스터 **14종**, VM 패키지 **5종**을 정리했다. MariaDB(GPL-2.0), Grafana·k6(AGPL-3.0), Argo CD 내장 Redis 8(RSALv2/SSPLv1/AGPL-3.0), Terraform(BUSL-1.1), Debian 레이어는 미수정 실행·내부 사용 또는 출처·SBOM 명시로 위반 의무가 없음을 확인했다.

### 6-2. ⑥ AI 활용 — 사전 하네스·검증 통계와 오류 7건

AI에게 코드 작성과 인프라 실행을 한꺼번에 맡기면 실수가 곧장 운영 사고로 번진다. **사전 하네스**는 AI가 코드를 쓰거나 진단하기 전에 권한과 검사 규칙을 미리 묶어 두는 안전장치다. 이 프로젝트는 **사전 하네스 4요소**를 먼저 세운 뒤 역할을 나누었다.

Claude Code(메인)는 보호 파일, 하네스, 정적 분석, 증거 대조, 사람 승인 후 실행을 맡았다. Gemini(`scripts/agy-draft.py`)는 비보호 초안 작성과 교차 검토(`docs/reviews/*.md`)를 맡았다. 사고 시점(S1·S4)에는 격리된 AIOps `claude -p`가 읽기 전용 진단만 수행했고 조치 실행은 **0건**이었다.

<div class="perm-grid">
<div class="perm-card allow">
<div class="perm-head">AI 허용 · 승인 통제 (Ask / Allow)</div>
<ul class="perm-list">
<li><b>메인 가드 <code>ask</code></b>: <b>22규칙</b> — 인프라 변경·적용은 반드시 사람 승인 후 실행</li>
<li><b>Gemini 초안 · 교차 검토</b>: 비보호 파일 초안 및 <code>docs/reviews/*.md</code> 검토 전용</li>
<li><b>AIOps 읽기 전용 진단</b>: <code>ai-reader</code> 2시간 토큰 + <code>masked-logs.sh</code>(<code>perl</code> <b>10규칙</b>·100줄 상한)</li>
<li><b>검증 절차</b>: 정적 검사 → 사람 <code>git diff</code> → 실측 대조 → 사람 승인 커밋</li>
</ul>
</div>
<div class="perm-card deny">
<div class="perm-head">AI 차단 · 거부 규칙 (Deny)</div>
<ul class="perm-list">
<li><b>메인 가드 <code>deny</code></b>: <b>68규칙</b> — 위험 명령·미끼 접근 자동 차단</li>
<li><b>Gemini 이중 가드</b>: 보호 파일 <b>13종</b>·<code>.git/</code>·저장소 밖 출력 거부 및 마스킹 (회귀 <b>96/96 PASS</b>)</li>
<li><b>AIOps <code>dontAsk</code> 격리</b>: 클러스터·VM 변경 조치 실행 <b>0건</b></li>
<li><b>미승인 반영 차단</b>: 사람 미승인 커밋·적용 <b>0건</b></li>
</ul>
</div>
</div>

| 하네스 요소 | 적용 대상 및 통제 장치 | 실측 검증 결과 |
|---|---|---|
| **① 지침 분리** | `CLAUDE.md` vs `aiops/CLAUDE.md` | 메인·AIOps 지침 분리 적용 |
| **② 메인 가드** | `.claude/settings.json` (`deny` **68규칙**, `ask` **22규칙**) | 미끼 차단 확인 |
| **③ Gemini 이중 가드** | 보호 파일 **13종**·`.git/`·저장소 밖 출력 거부·마스킹 | 회귀 **96/96 PASS** |
| **④ AIOps 격리** | `ai-reader` 2시간 토큰 + `masked-logs.sh`(`perl` **10규칙**·100줄 상한) + `dontAsk` | 자가 시험 **30/30** · 드라이런 1회차 안전 실패 후 신뢰 수락해 2회차 **10/10 일치** |

- **확인 방법과 통계 (`ai-log.md` 53항목)**: 모든 초안은 정적 검사 → 사람 `git diff` → 실측 대조 → 사람 승인 커밋을 거쳤다(미승인 **0건**). Gemini 초안 **18회**(맞음 6·부분 6·틀림 6), 교차 검토 **5회**(총 지적 **59건**, 오추정 3건 기각), AIOps 실진단 **2회**(28초·30초, 가설·런북 적중·각 오기 1건), Claude 메인 자체 오류 **25건**(단독 23·결합/드라이런 2; 별도 2건)을 모두 기록했다.

#### 실제 적발된 AI 오류 사례 분석 (대표 7건)

검증 게이트, 교차 검토, 사람 재확인 과정에서 실제로 잡아내 시정한 대표 AI 오류 7건이다.

| 단계 · 모델 | AI 오류 내용 | 적발 방법 | 시정 및 재발 방지 |
|---|---|---|---|
| 초기 배포 · Claude | VPN 대역(`10.8.0.0/24`)을 방화벽 기본값으로 두어 SNAT(`{{VPN_NAT_IP}}/32`) 1차 `apply` SSH 타임아웃 | `SSH_CLIENT` 실측·포트 시험 | 필수 변수화·VM 2대 `-replace`; 출발지 실측 선행 |
| 설계·구축 · Gemini | 없는 '3순위·혼잡도' 창작, 래퍼 TOCTOU·`required_version` 누락, `/fault_injection` 오류 삼킴·롤링 분산 실패 | Claude 정독·`tflint`·`trivy`·로컬/실배치 시험 | 창작 삭제, `runuser` 복사·`required_version`·`matchLabelKeys` 추가 |
| 관측·보안 · Claude *(Gemini 적발)* | HPA 전환 시 `replicas` 1 축소 위험·AppProject 전체 허용, AIOps `go-template-file` 파일 읽기·`-s` 토큰 유출 공백 | Gemini 교차 검토 + 드라이런 2회차 거부 | `ignoreDifferences`·whitelist 6종·`deny` 30여 개 추가; 교차 검토 의무화 |
| S1 DB · AIOps (`claude -p`) | 28초 만에 DB 소실 적중했으나 `/healthz` `"db"`를 `"up"`으로 오기(실제 `"ok"`), 시드 조기 노출 누락 | 사람 재확인(`app/main.py`·시드 실측) | 보수적 RTO 채택; 지침에 `/healthz`·`.meta` 검증 명시 |
| S4 보안 · AIOps (`claude -p`) | 30초 만에 적중했으나 요약에 수신 대상을 **"클러스터 밖"**으로 오기(근거 표는 클러스터 안 `mock-sink`) | 사람 재확인(`sink.log`·대상 대조) | 재확인 절 정정·시험 라벨 한계 기록; 요약·근거 교차 확인 |
| S5 사전 시험 · Claude | `s5-scan.sh edge`가 `/etc/lsb-release` 누락으로 OS 미인식(`Family=none`), 커널 CRITICAL 957건 **거짓 0건** | 사전 실대상 시험 `Metadata.OS` 확인 | `/etc/lsb-release` 추가·OS 미인식 실패 처리 |
| 전체 재생성 · Claude | "새 VM 재생성 시 엣지 커널 CRITICAL 957건 해소" 오판(새 VM도 템플릿 커널 `6.8.0-71` 부팅) | 재생성 직후 `s5-scan.sh edge`·`uname -r` 실측 | 잔여 위험 확정; 템플릿 커널·재부팅 시점 실측 확인 |

### 6-3. ⑦ 창의·상용화 — 차별점·비용 구조·확장성과 회고

실습 인프라를 상용 서비스로 키우려면 비용 구조, 10~100배 성장 시 병목 이동, 그리고 남은 위험을 정량적으로 마주해야 한다.

#### 1) 문제 선택과 차별점

학내 클라우드의 제약(관리형 LB·S3 부재, VPN 폐쇄망, 8/16 여유 0)을 피해 가지 않고 게임 패치 게이트웨이의 실무 과제로 풀어냈다. 이 프로젝트는 다섯 가지 차별점을 하나의 서비스에 통합했다.

1. 워커 `1→2` 제자리 확장 급정지 실측(**−81%**)
2. 이중 캐시와 `stale` 폴백(**480 RPS**·**1.9 ms**·3분 장애 실패 **0%**)
3. 배포 키 없는 Argo CD 풀 GitOps(`git revert` **110초**)
4. SBOM **0.8초** 역추적과 CI 단일 차단
5. `terraform_data` 무중단 설정 경로(**4.3초**)와 예외 5건 자동화

#### 2) 동급 공개 클라우드 환산 비용 구조 (FinOps)

Solid Cloud는 무료 환경이므로 동급 **AWS 서울 리전(`ap-northeast-2`) 온디맨드 Linux** 공식 단가(공개 가격 JSON `2026-12-11T17:48:25Z` 게시, `2026-12-12` 조회)로 환산했다. `Small`(1/2)은 `t3.small`(2 vCPU 버스트/2 GiB, **$0.0260/h**, 월 `$18.98`), `Medium`(2/4)은 `t3.medium`(2/4, **$0.0520/h**, 월 `$37.96`), 루트 20 GB는 EBS `gp3`(**$0.0912/GB-월**, 20 GB = **$1.824/대·월**)로 매핑했다. 1개월은 **730시간 `[가정]`**으로 계산했다.

| 비용 항목 | 산출식 (USD, 730시간/월 `[가정]`) | 산정 결과 | 비고 · 대조 |
|---|---|---|---|
| **초기 구성** (6/12: 4대 · 80 GB) | `($0.052×2+$0.026×2)×730 + 80×$0.0912` = `$113.88 + $7.296` | **$121.18 / 월** (`$121.176`) | 약 169,600원 (`1,400원/USD [가정]`) |
| **상시 구성** (8/16: 5대 · 100 GB) | `($0.052×3+$0.026×2)×730 + 100×$0.0912` = `$151.84 + $9.120` | **$160.96 / 월** (`$0.2205/h`) | 이중화 **+$39.78/월(+32.8%)**로 중단 −81% |
| **등록 계정당** (`50,000명 [가정]`) | `$160.96 ÷ 50,000` | **$0.00322 / 명·월** | 약 4.5원/명·월 |
| **DAU당** (`14,000명 [가정]`) | `$160.96 ÷ 14,000` | **$0.01150 / 명·월** | 약 16.1원/명·월 |
| **요청 1,000건당 — S2 전** (`435.7 RPS`) | `$0.220493 ÷ (435.7×3,600) × 1,000` | **$0.0001406 / 1,000건** | 포화 처리량(월 약 11.45억 건 환산) |
| **요청 1,000건당 — S2 후** (`480.0 RPS`) | `$0.220493 ÷ (480.0×3,600) × 1,000` | **$0.0001276 / 1,000건 이하** | 시험 상한 → **최소 −9.2% 절감** |

기존 초안의 `$1.82` 반올림 대비 정밀 단가(`$1.824`)를 적용해 상시 월 비용이 **`+$0.02`**(`$160.94 → $160.96`, 초기 `$121.16 → $121.18`) 늘었다(요청 1,000건당 반올림 7자리 동일). EKS 제어면, ALB, NAT, 아웃바운드 전송, S3 백업 요금은 제외했다.

#### 3) 규모 확장(10배 · 100배) 시 변화와 위험

S2 실측에서 미캐시 시 API CPU(`0.999 core`)가 먼저 포화됐고 이중 캐시(`99.97%` 히트) 뒤 DB CPU는 `4.7%`에 그쳤다. 따라서 규모가 10~100배로 커질 때 1차 병목은 DB가 아니라 **단일 엣지(1 vCPU/NIC), 단일 제어면, 캐시 미스 폭주, 네트워크 전송 비용**으로 이동한다.

| 계층 | 현재 1배 (480 RPS · DAU 1.4만) | 10배 (4,800 RPS · DAU 14만) `[가정]` | 100배 (48,000 RPS · DAU 140만) `[가정]` |
|---|---|---|---|
| **엣지·트래픽** | 단일 `edge-nginx` (1 vCPU) | 엣지 2대+ VRRP/L7 LB + CDN 오프로딩 | 글로벌 멀티 리전 CDN(99%+) + GSLB + DDoS 방어 |
| **K8s·컴퓨트** | control 1 + worker 2 고정 | 멀티 AZ HA 컨트롤(3대/EKS) + Autoscaler + HPA | 리전별 Active-Active 클러스터 + ApplicationSet |
| **캐시·DB** | 단일 Valkey + 단일 MariaDB | Valkey Cluster + MariaDB Primary-Replica + ProxySQL | S3+CDN 불변 배포 + 지역 복제본(연간 로그 약 1.18 TB: `11.85 GB/년 × 100` `[추정]`) |
| **백업·보안** | PC 5분 백업, `ufw` 80/443 any | S3 Object Lock·PITR, WAF, FQDN 프록시, mTLS | 크로스 리전 DR(RPO < 1분), cosign·Admission 강제 |
| **비용 방향** | **$160.96/월** | 고정비 증가, 사용자당 비용 하락(규모의 경제) | **CDN·아웃바운드 전송 요금이 주 비용원으로 역전** |

#### 4) 상용화 전 잔여 위험과 개선안

실측에서 확인한 잔여 위험 7건을 우선순위에 따라 정리했다.

| 잔여 위험 | 현재 상태 | 상용화 전 개선안 | 우선순위 |
|---|---|---|---|
| **엣지 커널 CRITICAL 957건** | 재생성 후에도 `6.8.0-71` 부팅·`reboot-required` | 골든 템플릿·`cloud-init` 첫 부팅 패치·재부팅, 정기 재부팅·Livepatch | **최우선** |
| **단일 엣지·DB·컨트롤 SPOF** | 8/16 여유 0으로 각 1대 배치 (`→ 2-4`) | 자원 증설 후 엣지 이중화/LB, DB 복제본, HA 컨트롤, S3 백업 | **최우선** |
| **전체 재생성 30분 미충족** | **59분 57초**(패키지 229개 21분 58초 등, `→ 3-4`) | 골든 템플릿·패치 분리, `admin.conf` 런북 고정, `ssh-keygen -R` 추가 | **높음** |
| **Envoy Gateway `v1.8.6` EOL** | CKS `1.32.5` 제약으로 EOL(`2026-11-08`) 경과 | K8s `1.34+` 업그레이드와 함께 지원 중인 Envoy Gateway·`metrics-server` 이행 | **높음** |
| **`ufw` 80/443·NetworkPolicy 한계** | `80/443 any`, `podSelector: {}`, Valkey Ingress·`conntrack` | FQDN 프록시, `podSelector` 축소·Valkey Ingress 정책, 침해 파드 삭제 | **중간** |
| **컨테이너 HIGH 58건·lock 부재** | `trixie` HIGH 58(수정판 11), 직접 의존만 고정 | CI 수정판 HIGH 차단 추가, `requirements.lock` 해시 고정 | **중간** |
| **시드 노출·SLI 괴리·HPA 미실측** | 시드 3행(`→ 4-4`), 원천 알림(`→ 4-3`), HPA 미확장(`→ 4-2`) | 복원 전 3306 차단·Valkey 삭제, 사용자 SLI 분리, `?nocache=1` HPA 시험 | **중간** |

#### 5) 회고 (시스템·절차 관점)

- **잘된 점**: S2에서 계획 가설 대신 실측으로 API CPU 포화(`0.999 core`)를 규명했다. 이중 검증 하네스(Gemini 교차 검토 5편 59건 + 정적 게이트 + 사람 승인)로 HPA 축소, AIOps 파일 읽기, S4 조기 DB 단절을 적용 전에 막았다. 사전 실대상 시험으로 `s5-scan.sh` 거짓 0건을 적발했고, UTC 타임라인 40행으로 모든 수치를 추적 가능하게 남겼다.
- **아쉬운 점**: 전체 재생성 **59분 57초**(30분 미충족), 엣지 커널 CRITICAL **957건** 잔여("패치 설치 ≠ 재부팅 적용"), L1 고적중으로 인한 HPA 실확장 미실측이 남았다. VPN SNAT, S1 404, 더미 1~3차 무효, Windows `tar` 심볼릭 링크, 감시 루프 라벨 불일치처럼 사전 환경 확인 부족이 반복됐다.
- **다음에 다르게 할 점**: CI, 사고 대응, 재생성 스크립트는 Linux 컨테이너와 실대상 사전 드라이런을 의무화하겠다. 부트스트랩과 대량 OS 패치를 분리하고, 복구 완료 판정에 데이터 해시·`.meta` 최신 버전·사용자 체감 SLI를 초기 설계부터 내장하겠다.

---

## 부록 A. 평가 항목별 증거 색인

본문의 모든 실측과 검증 결과는 아래 파일로 재현·검증할 수 있다. 모든 증거 파일은 IP와 비밀을 마스킹했고 `gitleaks` 전체 커밋 이력 **0건**을 확인했다.

| 평가 항목 | 보고서 절 | 증거 파일 |
|---|---|---|
| ① 기획·요구사항·규모 | 1장 (1-1~1-4) | `evidence/P1-design-check.txt` |
| ② 인프라 설계·구성도·SPOF | 2장 (2-1~2-5) | `evidence/P0-preflight.txt`, `evidence/P0-console-quota-masked.png`, `evidence/P2-service-verify.txt`, `evidence/P4-security-access.txt` |
| ③ 구축·재현성·전체 재생성 | 3장 (3-1~3-4), 4-1 | `evidence/P1-iac-gates.txt`, `evidence/P5-full-recreate.txt`, `evidence/P5-console-zero-masked.png` |
| ④ 부하·페일오버·SLO·RPO/RTO | 4장 (4-1~4-4) | `evidence/P3-observability-slo.txt`, `evidence/S2-load-cache.txt`, `evidence/S1-*.txt`, `evidence/S1-node-failover.txt`, `evidence/S1-db-rpo-rto.txt`, `scenarios/S1-outage/curl-{before,after,pod-failover,stale-before,stale-after,db-loss}.log`, `scenarios/S2-growth/k6-{before,after}-*{.log,-summary.json}` |
| ⑤ 보안·DevSecOps·라이선스 | 6-1, 3-3, 2-2 | `evidence/P3-cicd-argocd.txt`, `evidence/P4-security-access.txt`, `evidence/P6-secrets-license.txt`, `evidence/s4-preserved/SHA256SUMS.txt`, `THIRD_PARTY.md` |
| ⑥ AI 활용·하네스·오류 사례 | 6-2 | `evidence/P6-ai-harness.txt`, `ai-log.md`, `scenarios/*/ai-diagnosis-1.md`, `scenarios/{S1-outage,S4-security}/ai-diagnosis-1.md`, `scenarios/S1-outage/ai-diagnosis-1.md`, `scenarios/S4-security/ai-diagnosis-1.md` |
| ⑦ 창의·비용·확장·상용화 | 6-3 | `evidence/P6-finops-scale.txt` |
| ⑧ 시나리오 4종·포스트모템 | 5장 (5-1~5-2), 4장 | `evidence/P5-postmortems-check.txt`, `evidence/S4-egress-rotation.txt`, `evidence/S5-sbom-patch.txt`, `scenarios/*/timeline.csv`, `scenarios/{S1-outage,S2-growth,S4-security,S5-cve}/{timeline.csv,postmortem.md}`, `scenarios/S1-outage/timeline.csv`, `scenarios/S2-growth/timeline.csv`, `scenarios/S4-security/timeline.csv`, `scenarios/S5-cve/timeline.csv`, `scenarios/S5-cve/postmortem.md`, `scenarios/S5-cve/sbom-before.cdx.json`, `scenarios/S5-cve/sbom-after.cdx.json` |
| 현재 상태 화면 캡처 (제출 직전) | 부록 C | `evidence/P7-cap-argocd-synced.png`, `evidence/P7-cap-grafana-slo.png`, `evidence/P7-cap-ci-pass.png`, `evidence/P7-cap-edge-healthz.png` |

## 부록 B. 전체 재생성 명령 순서 (요약 런북)

전체 재생성 실측(**59분 57초**)을 반영한 재현 순서다. 비밀 입력은 사람이 별도 터미널에서 수행하고 `destroy`/`apply`와 `push`는 사람 승인 후 실행한다.

| 순서 | 실행 작업 | 실측 소요 | 실측 주의 · 대응 |
|---|---|---|---|
| 0 | `scripts/backup.sh`로 최신 백업·`.meta` 확보 | — | `terraform.tfvars` `db_app_password`를 로테이션 값과 동기화 |
| 1 | `terraform plan -destroy` → `destroy` → 콘솔 `0 Used` | 2분 1초 | 인스턴스·CPU·메모리·CKS 모두 0 확인 |
| 2 | `terraform plan` → `jq` 정제 → `conftest test` (9/9) → `apply` | 약 22분 | 보안 패키지 229개 설치 21분 58초(골든 템플릿·패치 분리 권장) |
| 3 | CKS `errorcode 530` 시 콘솔 Error VM 삭제 → `plan`(1 add) → 재시도 | 4분 16초 | 쿼터 무관; 2회 연속 실패 시 중단·보고 |
| 4 | control 노드 `/etc/kubernetes/admin.conf` → `~/.kube/patchstep.config` 복사·원격 삭제 | 약 13분 | `/etc/kubernetes/admin.conf` 경로 고정(`~/.kube/config` 부재) |
| 5 | `scripts/bootstrap-cluster.sh` → `rc=3` 시 Secret 2종 생성 → 재실행 | 61초 + 253초 | Argo CD가 앱·Valkey·egress 정책 **35초** 자동 복구 |
| 6 | `ssh-keygen -R <edge> <db>` → `scripts/sync-endpoints.sh --mode=workers --with-db-egress` | 15초 | 같은 사설 IP 재할당 시 옛 호스트 키 충돌 방지 |
| 7 | `scripts/restore.sh ~/dr-backup/<최신.sql.gz>` → `.meta` **MATCH** | 1초 | 행 수·`data_sha256`·최신 `patch_version` 일치 검증 |
| 8 | 앱 `SHOW GRANTS`·틀린 비밀번호 `1045`, 엣지 `/healthz`·`/manifest` `200`(`MISS→HIT`), Argo CD admin 변경·삭제 | — | `s5-scan.sh edge`로 `Server: nginx`·사용자 영역 0/0 확인 |


## 부록 C. 화면 캡처 (제출 직전 현재 상태)

아래 4장은 제출 직전(2026-12-13 00시 전후, KST)에 찍은 **현재 상태** 화면이다. S1·S2·S4·S5 실측 당시의 화면이 아니며, 당시 수치의 근거는 본문과 부록 A의 텍스트 증거다. 계정명·이메일은 가렸고, IP는 화면에 나오지 않는다.

<figure class="cap cap-argocd"><img src="../evidence/P7-cap-argocd-synced.png" alt="Argo CD patchstep-app Synced·Healthy"><figcaption><b>C-1. Argo CD</b> — <code>patchstep-app</code>이 <code>Synced to main (9fefefd)</code> · <code>Healthy</code>이고, 리소스 9종(Service 3 · Deployment 2 · HPA · ServiceMonitor · NetworkPolicy · PDB)이 모두 정상이다. Auto sync가 켜져 있다.</figcaption></figure>

<figure class="cap cap-grafana"><img src="../evidence/P7-cap-grafana-slo.png" alt="Grafana Patchstep SLO 대시보드"><figcaption><b>C-2. Grafana "Patchstep SLO (P3)"</b> — 엣지 경유 <code>GET /api/v1/manifest</code>를 1초 간격으로 약 5분 보내는 경량 트래픽 중의 화면(Last 5 minutes)이다. 가용성 SLI 5분·1시간 <b>100.000%</b>, 번레이트 <b>0.00</b>, 5xx 0%, p95(5분) 50 ms 미만(기준선 250 ms), Valkey L2 히트율 40%대, 노드 exporter 2대 UP. 백엔드 요청률이 약 0.06 req/s인 것은 엣지 <code>proxy_cache_valid 200 15s</code>가 나머지 요청을 흡수했기 때문이다(1/15 ≈ 0.067).</figcaption></figure>

<figure class="cap cap-ci"><img src="../evidence/P7-cap-ci-pass.png" alt="GitHub Actions iac-sec-ci 실행 이력"><figcaption><b>C-3. GitHub Actions <code>iac-sec-ci</code></b> — S4·S5 대응 기간(2026-12-11~12)의 실행 #19~#27이다. 9건 중 8건이 성공했다. #24(<code>5658d0b</code> push 실행)는 같은 커밋의 수동 실행 #23(이미지 push, 성공)과 동시에 시작돼 <code>concurrency: cancel-in-progress</code>로 <b>취소</b>된 것이며 실패가 아니다.</figcaption></figure>

<figure class="cap cap-healthz"><img src="../evidence/P7-cap-edge-healthz.png" alt="엣지 경유 /healthz HTTP 200"><figcaption><b>C-4. 엣지 경유 <code>/healthz</code></b> — <code>2026-12-13T00:01:24+09:00</code>에 <code>{"status":"ok","db":"ok","valkey":"ok"}</code>, <b>HTTP 200</b>, 0.18 s. 엣지 IP는 <code>terraform output</code>을 변수로만 읽어 화면에 나오지 않는다.</figcaption></figure>
