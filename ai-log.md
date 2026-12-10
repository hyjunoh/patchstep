# AI 활용 로그 (ai-log.md)

> 형식: `docs/EXECUTION_PROMPT.md` reporting 절 2. 오류는 검증·진단에서 **실제로 적발된 것만** 기록한다(M-12).
> 모델: Claude = Claude Code(Opus 5.5, 메인 세션: 하네스 작성·정적 검사·실행·검증) / Gemini = `scripts/agy-draft.py` → agy `gemini-4-neon-high`(초안, 호출만 자동)

### [P0] Gemini 위임 하네스 작성 (2026-12-10 13:40)
- 사용 모델: Claude (보호 파일이라 Gemini 위임 없이 단독 작성)
- 맡긴 일: `scripts/agy-draft.py`, `scripts/agy-secret-guard.py`, `.agents/hooks.json`, `tests/agy-harness-test.py` — `--out` 4조건(보호 파일 13종 포함)·입력 마스킹·훅 허용 목록
- AI 결과 요약: 실행기(`--check-only`·범위 복원·훅 기록 감사)와 훅(읽기/검색/쓰기/웹 검색 허용 목록, fail closed) 작성
- 확인 방법: `python tests/agy-harness-test.py`(모델 미호출, 합성 PreToolUse JSON, `GIT_DIR` 오류로 check-ignore 128 실발생) → 89건 중 1 FAIL → 수정 후 91/91 PASS
- 판정: **틀림** (자체 시험에서 적발)
- 무엇을 어떻게 고쳤는가 & 재발 방지: 훅의 `NOT_PATH_KEY` 정규식에 `search`가 들어 있어 agy 검색 도구 인자 `SearchPath`를 경로로 인식하지 못했다. 그 결과 `grep k8s/`(허용 대상)가 deny되고, `grep terraform/`·`grep ../lab1` 거부도 의도한 이유(검색 폴더 제한)가 아니라 "경로 없음"으로 우연히 통과하고 있었다. `search`를 제외 목록에서 빼고, 거부 사유까지 표에 출력하며 루트·`evidence/` 검색 거부 시험 2건을 추가했다(첫 커밋에 반영). 재발 방지: 거부 시험은 판정뿐 아니라 **거부 사유**도 확인한다.

### [P0] 실행 계획 산출물 검토 — 비밀 패턴과 필수 스크립트 이름 충돌 (2026-12-10 13:45)
- 사용 모델: 플래너가 만든 계획(`docs/EXECUTION_PROMPT.md`, final-planner의 AI 작성자·검증자 파이프라인 산출물) / 적발: Claude
- 맡긴 일: (계획 단계) 저장소 구조·`.gitignore`·`.claude/settings.json` deny 설계
- AI 결과 요약: `.gitignore`·deny에 `*kubeconfig*` 패턴을 두면서, 같은 계획이 커밋 대상 `scripts/make-kubeconfig.sh`(P3 AIOps 토큰 발급)와 `../lab1/week14-incident/aiops/make-kubeconfig.sh` 복사를 요구한다.
- 확인 방법: 하네스 작성 중 `git check-ignore` 규칙과 저장소 구조를 대조
- 판정: **틀림** (검증 중 적발)
- 무엇을 어떻게 고쳤는가 & 재발 방지: `.gitignore`에 `!scripts/make-kubeconfig.sh` 예외를 추가했다. Claude의 `Read(**/*kubeconfig*)` deny 때문에 이 스크립트를 Read/Edit할 수 없는 문제는 P3 착수 전에 처리 방식(이름 변경 vs 예외)을 정한다(`docs/PROGRESS.md` 열린 문제).

### [P0] README.md 초기 골격 초안 (2026-12-10 13:44)
- 사용 모델: Gemini (`scripts/agy-draft.py`, 호출만 자동, `gemini-4-neon-high`)
- 맡긴 일: `README.md` 초기 골격(소개·상태·구조·자리표시자·보안 안내)
- AI 결과 요약: 30줄 README 생성, 실측 수치 없이 목표치를 '목표(미측정)'로 표기
- 확인 방법: `--out README.md` 1개 → 훅 Pre 9건 전부 판정(unguarded 0, `--out` 밖 변경 0) → 마스킹 스캔 clean → Claude가 저장소 URL·이미지 이름 2줄 추가 → 사람이 첫 커밋(9f64171) 파일 목록·diff 요약 확인 후 승인
- 판정: 맞음 (지어낸 수치·실제 값 없음)

### [P0] 실행 계획 산출물 검토 — `trivy sbom` 명령 용법 오류 (2026-12-10 14:25)
- 사용 모델: 플래너가 만든 계획(`docs/EXECUTION_PROMPT.md` P0 7단계·S5) / 적발: Claude
- 맡긴 일: (계획 단계) S5 SBOM 생성·역추적 절차 설계
- AI 결과 요약: "`trivy sbom --format cyclonedx`로 … SBOM 생성"이라고 적었다.
- 확인 방법: `docker run --rm aquasec/trivy:0.76.1 sbom --help` → "Scan SBOM for vulnerabilities and licenses / Usage: trivy sbom [flags] SBOM_PATH"
- 판정: **틀림** (실행 전 도구 도움말로 적발)
- 무엇을 어떻게 고쳤는가 & 재발 방지: 생성은 `trivy image --input base.tar --format cyclonedx --output …`, 역추적·재스캔은 `trivy sbom <SBOM>`으로 나눠 실행해 CRITICAL 13건 일치를 확인했다(`evidence/P0-preflight.txt` 11절). S5·CI(`iac-sec-ci.yml`) 작성 때 같은 구분을 적용한다. 재발 방지: 계획의 CLI 문법은 고정 버전 도구의 `--help`로 먼저 확인한다.
