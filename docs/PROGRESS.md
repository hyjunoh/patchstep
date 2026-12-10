# PROGRESS — 패치스텝(Patchstep)

> 세션 재개 시: 이 파일 → `git log --oneline -20` → `docs/EXECUTION_PROMPT.md`의 role 절과 현재 단계 순으로 읽는다.
> 마감: **2026-12-14(월) 12:00 KST** (지각 전제 없음)

## 컷 시점 및 시간 상태
- 시간 압박 선언 여부: 미선언
- 사전 결정 항목 (컷 1·2 결정): AIOps(S1·S4)=유지 | 비상1=유지 | 비상2=유지 | 비상3=유지 | 비상4=유지 | 비상5=유지
- 지나간 컷 이력: (없음)

## 사용자 추가 결정 (2026-12-10 13:30 KST, `docs/EXECUTION_PROMPT.md`보다 우선)
1. **Conftest `deny_open_cidr`**: 정제된 실제 plan(`resource_changes`·`planned_values`만)에는 `ufw` 허용 CIDR이 `user_data`/`variables`에만 있어 읽을 값이 없다. → P1에서 허용 CIDR을 **비민감 변수로 노출**(예: `terraform_data.edge_config_apply`의 `input`에 `allowed_admin_cidrs`·`allowed_db_cidrs` 목록)해 실제 plan에서 검사한다. 노출이 불가하면 리포트(4장)·`evidence/P1-iac-gates.txt`에 **"`deny_open_cidr`는 합성 fixture로만 시험"**이라고 명시한다.
2. **egress NetworkPolicy 파일 위치**: `k8s/patchstep/networkpolicy-egress.yaml` 대신 **`k8s/patchstep/templates/networkpolicy-egress.yaml`**(Helm 차트 템플릿 경로)에 둔다. S4 1차 차단의 `kubectl apply` 대상도 이 파일(또는 `helm template` 렌더 결과)로 한다.
3. **Gemini `--out` 보호 목록**: `docs/EXECUTION_PROMPT.md`를 추가한다(보호 파일 12종 → **13종**, `agy-draft.py`·`agy-secret-guard.py` 이중 강제 및 P0 거부 시험 대상).

## 단계 체크리스트
- [x] P0 저장소·가드레일·위임 하네스·미확인 사항 확인 (D-01 P0분) — 2026-12-10 14:25 KST 종료 조건 충족 (증거 커밋 승인 대기)
- [ ] P1 설계·Terraform·단일 경로·Calico 시험 (D-01 완료, D-02, D-03) → ★ 컷 1(항상 정지)
- [ ] P2 앱·Gateway·S1 워커 1→2·관측 기반 (D-05, D-06) → ★ 컷 2(항상 정지)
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
- [x] 도구 설치: tflint 0.66.0, gitleaks 8.30.1, jq 1.8.2, shellcheck 0.12.0, k6 v1.2.3(winget) / helm v3.22.0, conftest 0.71.1(공식 zip SHA-256 대조, `~/bin`) / pre-commit 4.7.0(`uv tool`) — Docker Desktop은 사용자 설치 중
- [x] 차트 확정: Envoy Gateway v1.8.6(EOL 2026-11-08 경과 잔존 위험), Argo CD 차트 10.2.2(v3.4.6), kube-prometheus-stack 94.6.0, metrics-server 차트 3.13.1(0.8.1; 0.9.x는 K8s 1.34+)
- [x] 사용자 값: GitHub `https://github.com/hyjunoh/patchstep`(공개 확인), Docker Hub `hyjunoh`, 커밋 신원 `hyjunoh <hyjunoh@users.noreply.github.com>`(저장소 로컬)
- [x] 원격 저장소 SHA-1 재생성 확인(초기 커밋 9f12ed4 위에 기반)
- [x] 첫 커밋 9f64171 + 공개 push, 전체 이력 gitleaks 0건 (커밋 메시지 attribution 미기재 — 사용자 규칙)
- [x] `CLAUDE.md`·`.claude/settings.json`·`docs/PROGRESS.md`·`ai-log.md`·`THIRD_PARTY.md`(초안)
- [x] `.claude/settings.json` 세션 적용 확인 + 미끼 경로 `deny` 시험 (7/7 deny, 대조군 2건 not-found → 통과, `settings.local.json` 불필요)
- [x] `scripts/agy-draft.py`·`scripts/agy-secret-guard.py`·`.agents/hooks.json` + 거부 시험 (`tests/agy-harness-test.py` 91/91 PASS — pre-commit 설치 후 해시 불변 재시험 필요)
- [x] `agy` 소규모 초안 1회 (`README.md`, 훅 9건 판정·unguarded 0) — [ ] 사람 `git diff` 확인
- [x] 콘솔 `0 Used`·한도(인스턴스 8·8 vCPU·16 GiB) 캡처, VPN 10.8.0.0/24 연결 확인, S3 미제공(Buckets 메뉴는 있으나 Object Storage 풀 없음) → PC `~/dr-backup` 유지
- [x] Docker Desktop 4.102.0(Engine 29.10.1, WSL2) 동작 + `aquasec/trivy:0.76.1` 확인
- [x] S5 취약 베이스 `python:3.11.4-slim-bullseye`: CRITICAL 13·HIGH 206, CycloneDX SBOM 생성·`trivy sbom` 재스캔 일치(13). 'no fix' CRITICAL 있어 S5 패치 베이스는 신규 배포판으로 선정 필요

## 열린 문제
- **`scripts/make-kubeconfig.sh` vs `*kubeconfig*` 패턴(P3 전 결정)**: `.gitignore`에는 `!scripts/make-kubeconfig.sh` 예외를 추가함. 그러나 `.claude/settings.json`의 `Read(**/*kubeconfig*)`·`Bash(cat *kubeconfig*)` deny 때문에 Claude가 이 스크립트를 Read/Edit할 수 없고, Gemini 훅도 막는다. 선택지: (a) 이름을 `scripts/make-ai-reader-config.sh`로 바꾸기(권장, deny 유지) (b) 이름 유지 + Bash `sed`로만 편집.

## 다음 할 일
- P0 증거 커밋·push(승인) → P1 착수: 리포트 1~2장 설계 초안(Gemini) + Terraform·Conftest·sync-endpoints.sh 초안 → 정적 검사 → 사람 git diff
- P1 사용자 작업: 로컬 `terraform/terraform.tfvars` 작성(AI에 값 입력 금지)
