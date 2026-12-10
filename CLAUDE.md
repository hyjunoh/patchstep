# Patchstep 기말 과제 작업 지침 (CLAUDE.md)

## 목적과 단일 출처
- 목표: DKU Solid Cloud 혼합 구성(경로 H)으로 게임 런처 패치 게이트웨이 **패치스텝(Patchstep)** 구축·검증·4시나리오(S1·S2·S4·S5) 대응·제출.
- 단계 절차·우선 규칙은 `docs/EXECUTION_PROMPT.md`, 긴 근거·도식·미확인 대안은 `docs/PLAN.md`를 읽으며 **둘이 다르면 `docs/EXECUTION_PROMPT.md`를 따른다**. 마감: `2026-12-14 12:00`(일정표 없이 P0→P7 연속 진행).
- 사용자 추가 결정(`docs/PROGRESS.md` 사전 결정 절)은 `docs/EXECUTION_PROMPT.md`보다 우선한다.

## 핵심 불변식 (어기지 않는다)
- **사람의 `git diff` 확인이 모든 실행과 `git push`보다 먼저 온다. GitOps 배포는 커밋 뒤 동기화로 한다(예외: S4 1차 차단 `NetworkPolicy/patchstep-egress-allow`만 사전 diff 후 `kubectl apply`[ask]로 즉시 적용하고 같은 파일을 커밋·push해 Argo CD와 맞춘다).**
- `terraform apply`·`destroy`, 장애 주입, S4 더미 시크릿 투입, `git commit`·`git push`는 자동 승인 없이 매번 사람 승인을 받는다(M-16·M-18).

## 세션 재개 · 진행 · 컷 규칙
- 새 세션 시작 시 `docs/PROGRESS.md`(완료 단계·컷·시간 압박·사전 결정), `git log --oneline -20`, **`docs/EXECUTION_PROMPT.md`의 우선 규칙(role 절)과 현재 단계**를 먼저 읽고 이어간다.
- 단계 종료 조건(D-ID)을 명령 출력으로 증명하기 전에는 다음 단계로 넘어가지 않는다. 같은 오류가 2회 연속 나면 멈추고 원인·선택지를 보고한다.
- 컷 1(P2 전)·컷 2(P3 전)는 항상 정지해 상태·선택지(AIOps→비상 1~5)를 보고하고 대기한다. 컷 3 전반·3 후반·4는 `docs/PROGRESS.md`에 시간 압박이 미선언이면 고정 한 줄 알림만 출력하고 진행하며, 사용자가 빠듯하다고 말한 뒤에만 정지한다.

## 비밀 · 안전 금지
- 작업 폴더·상위 폴더·모든 형제 폴더(`../lab1` 등)의 `*.tfvars`, `*.tfstate*`, `tfplan*`, `*.tfplan*`, `*.ovpn`, `*kubeconfig*`, `.env`, 키 파일(`*.pem`, `*.key`, `id_rsa*`, `id_ed25519*`)과 상위 폴더 비밀 파일은 열지 않는다.
- 실제 시크릿·개인정보·학번·이름·공인 IP·사용자 이름 절대 경로를 코드·로그·문서·AI 입력에 넣지 않는다(`****`·`{{STUDENT_ID}}`·`{{NAME}}` 사용). 비밀번호는 별도 터미널·비출력 stdin으로만 주입하고, S4 마스킹 전 원본은 저장소 밖 `~/s4-preserved-raw/`에 보관한다(`evidence/s4-preserved/`는 마스킹 사본·`SHA256SUMS.txt`만 커밋).
- 재현은 본인 환경과 더미 데이터/더미 시크릿으로만 수행한다. 이미지는 커밋 SHA 태그, Trivy는 `0.76.1`, Helm은 `v3.22.0`으로 고정한다.

## Gemini 위임 (`scripts/agy-draft.py`)
- 초안 작성·웹 검색은 `python scripts/agy-draft.py` 호출만 자동이며, 입력 로그/증거는 사전 마스킹한다(`~/s4-preserved-raw/`·`evidence/raw/`·`*.raw.log` 원본 읽기 금지).
- `--out` 보호 파일 13종(하네스 12종 + `docs/EXECUTION_PROMPT.md`)은 Gemini가 쓰지 못한다(실행기·훅 이중 강제).
- 초안은 미실행 정적 검사(`fmt`, `trivy config`, `gitleaks`, `shellcheck`, `helm lint`) → 사람 `git diff` 확인 → 실행(`plan`, 빌드, 배포, k6) → 커밋 순으로 처리한다. 실패 시 `ai-log.md`에 기록하고 Claude 단독 폴백한다.

## 검증 · 기록
- 공통 게이트: `terraform fmt -check -recursive`, `terraform validate`, `tflint`, `trivy config`, `conftest test`, `gitleaks detect --log-opts="--all"`.
- 매 단계 종료 시 `evidence/` 증거 저장, `docs/PROGRESS.md`·`docs/REPORT.md` 해당 절·`ai-log.md`(모델·확인 방법·실제 오류만)를 갱신한다.
