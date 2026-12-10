# PROGRESS — 패치스텝(Patchstep)

> 세션 재개 시: 이 파일 → `git log --oneline -20` → `docs/EXECUTION_PROMPT.md`의 role 절과 현재 단계 순으로 읽는다.
> 마감: **2026-12-14(월) 12:00 KST** (지각 전제 없음)

## 컷 시점 및 시간 상태
- 시간 압박 선언 여부: 미선언
- 사전 결정 항목 (컷 1·2 결정): AIOps(S1·S4)=유지 | 비상1=유지 | 비상2=유지 | 비상3=유지 | 비상4=유지 | 비상5=유지
- 지나간 컷 이력:
  - 컷 1: 2026-12-10 17:08 KST 정지·보고(마감까지 약 90.9시간, 남은 단계 P2~P7) → 사용자 결정(17:10 KST): **전부 유지**(AIOps·비상 1~5 발동 없음, 비상 5 미발동 = S1 워커 1→2 급정지 전후 실측 수행) → P2 착수

## 사용자 추가 결정 (2026-12-10 13:30 KST, `docs/EXECUTION_PROMPT.md`보다 우선)
1. **Conftest `deny_open_cidr`**: 정제된 실제 plan(`resource_changes`·`planned_values`만)에는 `ufw` 허용 CIDR이 `user_data`/`variables`에만 있어 읽을 값이 없다. → P1에서 허용 CIDR을 **비민감 변수로 노출**(예: `terraform_data.edge_config_apply`의 `input`에 `allowed_admin_cidrs`·`allowed_db_cidrs` 목록)해 실제 plan에서 검사한다. 노출이 불가하면 리포트(4장)·`evidence/P1-iac-gates.txt`에 **"`deny_open_cidr`는 합성 fixture로만 시험"**이라고 명시한다.
2. **egress NetworkPolicy 파일 위치**: `k8s/patchstep/networkpolicy-egress.yaml` 대신 **`k8s/patchstep/templates/networkpolicy-egress.yaml`**(Helm 차트 템플릿 경로)에 둔다. S4 1차 차단의 `kubectl apply` 대상도 이 파일(또는 `helm template` 렌더 결과)로 한다.
3. **Gemini `--out` 보호 목록**: `docs/EXECUTION_PROMPT.md`를 추가한다(보호 파일 12종 → **13종**, `agy-draft.py`·`agy-secret-guard.py` 이중 강제 및 P0 거부 시험 대상).

4. **P2 초안 diff 확인 위임 (2026-12-10 17:30 KST)**: 사용자 지시 "diff는 알아서 검증으로 확인하고 진행해" — P2 초안(Gemini 006 앱·Dockerfile·Helm·Gateway, `scripts/sync-endpoints.sh` 3단계 수정, `scripts/create-app-secret.sh`)의 사람 `git diff` 확인을 Claude의 정적 검사·정독 검증으로 대신한다. **범위는 이 P2 초안에 한함**(이후 초안은 다시 확인 요청). `terraform apply`·장애 주입·Docker Hub push·`git commit`·`git push`의 매번 사람 승인은 그대로 유지.

## 단계 체크리스트
- [x] P0 저장소·가드레일·위임 하네스·미확인 사항 확인 (D-01 P0분) — 2026-12-10 14:30 KST 종료, 증거 커밋 41550bf push
- [x] P1 설계·Terraform·단일 경로·Calico 시험 (D-01 완료, D-02, D-03) — 2026-12-10 17:05 KST 종료, 커밋 aa6b569 push → ★ 컷 1(항상 정지) 보고·대기
- [ ] P2 앱·Gateway·S1 워커 1→2·관측 기반 (D-05, D-06) → ★ 컷 2(항상 정지) — D-05·D-06 증명 완료, 커밋·push 대기
- [ ] P3 관측·SLO·CI·Argo CD·보안·AIOps 준비 (D-08, D-09, D-11) → ★ 컷 3 전반(조건부)
- [ ] P4-상 S2 + S1 잔여·AIOps (D-10, D-07) → ★ 컷 3 후반(조건부)
- [ ] P4-하 S4 + S5 (D-12, D-13)
- [ ] P5 전체 destroy→apply·포스트모템·FinOps (D-04, D-14, D-15)
- [ ] P6 리포트·ai-log·gitleaks·PDF (D-16, D-17) → ★ 컷 4(조건부)
- [ ] P7 최종 push·zip·검수 (D-18)

## P0 진행 상세
- [x] 실행 폴더 `patchstep/`(형제: `final-planner/`, `lab1/`) 및 `docs/PLAN.md`·`docs/EXECUTION_PROMPT.md` 사본 확인, 사용자 이름 절대 경로 0건
- [x] `git init -b main`, 디렉터리 뼈대
- [x] `.gitignore`·`.gitattributes`·`.pre-commit-config.yaml`(gitleaks v8.30.1)
- [x] `pre-commit install` + 가짜 토큰 커밋 차단 시험 (gitleaks `github-pat` 탐지, commit rc=1, 커밋 미생성)
- [x] 도구 설치: tflint 0.66.0, gitleaks 8.30.1, jq 1.8.2, shellcheck 0.12.0, k6 v1.2.3(winget) / helm v3.22.0, conftest 0.71.1(공식 zip SHA-256 대조, `~/bin`) / pre-commit 4.7.0(`uv tool`), Docker Desktop 4.102.0(사용자 설치)
- [x] 차트 확정: Envoy Gateway v1.8.6(EOL 2026-11-08 경과 잔존 위험), Argo CD 차트 10.2.2(v3.4.6), kube-prometheus-stack 94.6.0, metrics-server 차트 3.13.1(0.8.1; 0.9.x는 K8s 1.34+)
- [x] 사용자 값: GitHub `https://github.com/hyjunoh/patchstep`(공개 확인), Docker Hub `hyjunoh`, 커밋 신원 `hyjunoh <82462652+hyjunoh@users.noreply.github.com>`(저장소 로컬, ID 기반 noreply)
- [x] 원격 저장소 SHA-1 재생성 확인(초기 커밋 9f12ed4 위에 기반)
- [x] 첫 커밋 9f64171 + 공개 push, 전체 이력 gitleaks 0건 (커밋 메시지 attribution 미기재 — 사용자 규칙)
- [x] `CLAUDE.md`·`.claude/settings.json`·`docs/PROGRESS.md`·`ai-log.md`·`THIRD_PARTY.md`(초안)
- [x] `.claude/settings.json` 세션 적용 확인 + 미끼 경로 `deny` 시험 (7/7 deny, 대조군 2건 not-found → 통과, `settings.local.json` 불필요)
- [x] `scripts/agy-draft.py`·`scripts/agy-secret-guard.py`·`.agents/hooks.json` + 거부 시험 (`tests/agy-harness-test.py` 91/91 PASS, pre-commit 설치 후 재시험에서 훅 해시 불변)
- [x] `agy` 소규모 초안 1회 (`README.md`, 훅 9건 판정·unguarded 0) — 사람 확인(첫 커밋 승인)
- [x] 콘솔 `0 Used`·한도(인스턴스 8·8 vCPU·16 GiB) 캡처, VPN 10.8.0.0/24 연결 확인, S3 미제공(Buckets 메뉴는 있으나 Object Storage 풀 없음) → PC `~/dr-backup` 유지
- [x] Docker Desktop 4.102.0(Engine 29.10.1, WSL2) 동작 + `aquasec/trivy:0.76.1` 확인
- [x] S5 취약 베이스 `python:3.11.4-slim-bullseye`: CRITICAL 13·HIGH 206, CycloneDX SBOM 생성·`trivy sbom` 재스캔 일치(13). 'no fix' CRITICAL 있어 S5 패치 베이스는 신규 배포판으로 선정 필요

## P1 진행 상세
- [x] ① 리포트 1~3장 초안(Gemini 002) → 검산·정적 대조 47항목 PASS + Claude 정독 수정(지어낸 '3순위' 등) → `evidence/P1-design-check.txt` — [x] 사람 `git diff`
- [x] ② Terraform(003)·Rego/fixture/sync(004) 초안 → Claude 수정 A~E(TOCTOU·tfvars 주입·DB ignore_changes·`.tflint.hcl`) → 미실행 정적 검사 전부 rc=0, 위반 fixture 4/4 차단 → `evidence/P1-iac-gates.txt` 1절 — [x] 사람 `git diff`
- [x] Gemini 훅 결함(edit_file `Target` 오판) 수정 + 회귀 시험 5건 → 96/96 PASS
- [x] ③ 사용자 `terraform.tfvars` 작성 → `init`(cloudstack v0.5.0, lock 생성)·`validate` rc=0·`tflint` 1차 3경고(모듈 `required_version` 누락)→수정→rc=0 → 정적 검사 재실행 rc=0(trivy·gitleaks는 git 비무시 파일 사본만) → plan `6 to add`(6 vCPU/12 GiB) → 정제 JSON conftest 9/9 → `evidence/P1-iac-gates.txt` 2절
- [x] ④ apply 1차(16:29~16:35 KST) rc=1: 5/6 생성, `edge_config_apply` SSH 시간 초과 → 원인 **VPN SNAT**(VM에는 출발지가 VPN 서버 공유망 주소 `{{VPN_NAT_IP}}`/32로 도착) → `admin_cidrs`·`http_allowed_cidrs` 잘못된 기본값 삭제(필수 변수)·tfvars.example 갱신·사용자 tfvars 수정 → `plan -replace` edge·DB VM → apply 2차(16:42~16:44) rc=0 `3 added, 1 changed, 3 destroyed` → kubeconfig(사용자 scp) → `kubectl get nodes` 2대 Ready → `sync-endpoints.sh --mode=workers` rc=0(7초, 3~5단계는 ns 없음으로 건너뜀) → plan 폴더 삭제. `evidence/P1-iac-gates.txt` 2-8~2-11절
- [x] ⑤ SC 없음(무영향) · Calico 임시 egress default-deny 집행 확인 후 즉시 제거 · VPN→PC 19999 미도달 → S4 모의 수신 = `mock-sink` ns 파드 확정, AIOps 수동 호출 · 단일 경로(`-var upstream_max_fails=4`): plan 인스턴스 0건·boot_id 동일·EDGE_IP 불변·`max_fails` 반영·ufw 유지·4.3초 → 복원 8.6초·`nginx -T` 해시 원복·drift 0. `evidence/P0-preflight.txt` 13절
- [x] ⑥ 리포트 4장(Gemini 005 → Claude 정독 수정 3건) + 2-3 네트워크 표 SNAT 정정 + 머리말 작성 상태 갱신 → 1~3장 검산 재실행(FAIL 1건은 4장의 금지값 설명 `0.0.0.0/0` 언급, 정상) → 정적 검사 8종·validate·tflint·하네스 96/96 rc=0 — [ ] 사람 `git diff` → 커밋·push 승인
- 클라우드 현재 상태: CKS `k8s-patchstep`(control 1 + worker 1) + `edge-nginx-patchstep` + `db-mariadb-patchstep` = 6 vCPU/12 GiB, edge upstream=워커:30080(앱 없음), DB 빈 스키마+더미 3건/월드 20
- k6 Job(클러스터 안)이 edge 80에 붙으면 출발지는 워커 노드 IP → P4 전 `http_allowed_cidrs` 또는 worker IP 80 허용 규칙 필요(현재 미반영)

## P2 진행 상세
- [x] ① 앱·Dockerfile·Gateway 4종·Helm 차트 초안(Gemini 006, 542.8초, 20파일) + `scripts/create-app-secret.sh`(Claude) + `scripts/sync-endpoints.sh` 3단계를 `Endpoints/mariadb`만 적용하도록 수정(Service는 차트 소유)
- [x] ② Claude 검증(사전 결정 4로 diff 확인 위임): 정적 검사 8종 rc=0·`helm lint`/`template`(태그 미지정·latest 거부)·trivy(app·gateway 0건, 차트 렌더링 KSV-0125 MEDIUM 2건 = Docker Hub 사용으로 미조치·사유 기록) → 정독·로컬 시험에서 Gemini 초안 오류 5건 수정(fault all 거짓 성공·Valkey UID 999·namespace 누락·selector 들여쓰기·장애 시 장시간 대기) → Claude 차단기 보완 후 남은 첫 요청 지연 2건 수정(redis-py 재시도 9.9s→0.61s, DB 이중 재연결 8.0s→2.09s)
- [x] ③ `tests/app-local-test.sh`(Claude, 스키마는 DB cloud-init 템플릿에서 추출) 기능 8·장애 3·로그 비밀 노출 0 → `evidence/P2-service-verify.txt` 1~3절, `ai-log.md` P2 2건
- [x] ④ P2 코드 커밋 `4f45b04`(로컬, 미push) → 이미지 `hyjunoh/patchstep-api:4f45b04` 빌드·`trivy image`(OS C13·H203 = S5 '전' 의도, 앱 의존성 0, 시크릿 0) → Docker Hub push(digest `sha256:8040f2a6…49fcb`, 익명 pull 200) — 증거 4절
- [x] ⑤ 사용자 Secret 생성(서버 측 apply로 수정 후 실행) → Envoy Gateway v1.8.6 → `helm install patchstep`(4f45b04) → Gateway 4종 → `sync-endpoints --mode=workers` → D-05: 엣지 경유 manifest·worlds·healthz·metrics 200, cache_source db→valkey, NodePort 30080·Cluster, control·worker :30080 GET 200(HEAD는 405), `X-Cache-Status`는 cache OFF라 미출력(정상) — 도식 불일치 1건(`Service/mariadb` 누락) REPORT 수정 예정. 증거 5절
- [x] ⑥-a S1-1 전 측정: worker-1 Stop/Start → 전체 중단 246.5초(213/213 실패), 주입→복구 264.1초 (`curl-before.log`, timeline)
- [x] ⑥-b `worker_size` 1→2: 사람 diff → plan `~ update in-place`(size 1→2, 0/1/0)·Conftest 9/9 → apply 승인(136초) → IP 불변·drift 0 → s1-pin 재실행(upstream 해시 동일) → role 라벨 → 분산 실패 발견·수정(`matchLabelKeys`·`nodeTaintsPolicy`, helm REVISION 2) → API·Envoy 워커별 1개
- [x] ⑥-c S1-1 후 측정(worker-2 Stop/Start 승인): 감지→회복 **46.2초**(목표 ≤ 90초), 실패 18/27건, NodeNotReady 시각 = 회복 시각, 축출 전 복구(취소 이벤트) → `--mode=workers` 복원(upstream 2대) — `evidence/S1-node-failover.txt` 5~7절
- [x] ⑦ kps 값·metrics-server 값·`create-grafana-secret.sh`(Claude) → 사람 diff → 사용자 Grafana Secret → kps 94.6.0(120초)·metrics-server 3.13.1(29초, kubelet 인증서 노드 자체 CA 확인 → `--kubelet-insecure-tls`) → sync 단계 5 → 차트 `serviceMonitor.enabled=true`(REVISION 3) → 수집 12잡 up, 메모리 최대 44.6% — 증거 6절
- [x] ⑧ REPORT: 도식 2-1·3-1에 `Service/mariadb`+`Endpoints/mariadb`·Envoy Gateway 제어부 추가, 식별자 표 보완, SPOF 워커 행 실측 반영, 5-1·5-2 신규
- [ ] ⑨ 커밋·push 승인 → ★ 컷 2(항상 정지)

## 열린 문제
- **`scripts/make-kubeconfig.sh` vs `*kubeconfig*` 패턴(P3 전 결정)**: `.gitignore`에는 `!scripts/make-kubeconfig.sh` 예외를 추가함. 그러나 `.claude/settings.json`의 `Read(**/*kubeconfig*)`·`Bash(cat *kubeconfig*)` deny 때문에 Claude가 이 스크립트를 Read/Edit할 수 없고, Gemini 훅도 막는다. 선택지: (a) 이름을 `scripts/make-ai-reader-config.sh`로 바꾸기(권장, deny 유지) (b) 이름 유지 + Bash `sed`로만 편집.

## 미결 선택 (사용자 결정 대기, 급하지 않음)
- Harness²(harness-kit) 방침 쪽 정렬 옵션 — 현재 구조 유지 중: (a) Gemini에 정적 검사 명령만 fullmatch로 허용(자기 점검 루프), (b) Gemini 지침을 보호 파일 `AGENTS.md`로 이동(agy 네이티브 로드). 설치된 `/harness` 스킬 사본이 키트보다 옛 버전(작업자 기본값 표기 불일치) → 쓸 계획이면 키트 `setup.py` 재실행.
- `{{STUDENT_ID}}`·`{{NAME}}` 값: P7 zip 이름용, 미수신(P7 전까지).

## 세션 인계 메모 (P0 → P1, 2026-12-10 14:30 KST)
- 현재: **P1 착수 전**. HEAD `41550bf`(origin/main 동기). 다음 세션은 P1 1단계부터(컷 없이 바로 진행, 컷 1은 P1 완료 직후 항상 정지).
- P1 순서: ① `python scripts/agy-draft.py --out docs/REPORT.md --task <과제 파일> [--input docs/PLAN.md …]`로 리포트 1~2장 초안 → 정적 대조 → 사람 diff → `evidence/P1-design-check.txt` ② Terraform(`provider/main/variables/outputs/tfvars.example`, `modules/{cks,edge-nginx,db-mariadb}`)·`terraform/policies/`(Rego 3규칙 + `fixtures/sample-*.json`)·`scripts/sync-endpoints.sh` 초안 → 미실행 정적 검사(`terraform fmt -check -recursive`, trivy config, gitleaks, shellcheck) → 사람 diff ③ `.tflint.hcl` 고정·`init`·`validate`·`tflint` → 사용자 `terraform.tfvars` 작성 → plan(`$HOME/.cache/patchstep-plan`, 저장소 밖) → 정제 사본 conftest ④ 6/12 apply(승인) ⑤ 단일 경로·Calico·SC·VPN 19999 실증.
- 사용자 추가 결정 1(`deny_open_cidr` 비민감 CIDR 노출)은 P1 ②에서 반영.
- 환경 메모:
  - 도구는 재부팅 후 모두 PATH에 있음(helm·conftest=`~/bin`, pre-commit=`~/.local/bin`, 나머지 winget). Helm은 v3.22.0 고정(winget 기본은 4.x — 쓰지 않음).
  - Python은 uv 관리 환경: `pip --user` 불가(PEP 668) → `uv tool`/`uv run` 사용.
  - Git Bash에서 docker 볼륨 마운트: `MSYS_NO_PATHCONV=1` + `$(pwd -W)`(Windows 경로) 사용. Trivy DB 캐시 볼륨 이름 `patchstep-trivy-cache`.
  - PATH에 Windows 경로를 앞에 붙이면 `sort.exe`가 GNU sort를 가림 — 뒤에 덧붙일 것.
  - Gemini 하네스 변경 시 `python tests/agy-harness-test.py` 91/91 재확인. `--check-only`로 `--out` 사전 검사.
  - 커밋 메시지에 Co-Authored-By 등 attribution 금지(사용자 규칙).
  - S5 패치 베이스: `python:3.11.4-slim-bullseye`의 'no fix' CRITICAL(zlib1g·perl-base·libdb5.3) 때문에 신규 배포판 베이스로 선정해야 Critical 0 가능.

## 다음 할 일
- P1 착수(새 세션): 리포트 1~2장 설계 초안(Gemini) + Terraform·Conftest·sync-endpoints.sh 초안 → 정적 검사 → 사람 git diff
- P1 사용자 작업: 로컬 `terraform/terraform.tfvars` 작성(AI에 값 입력 금지)
