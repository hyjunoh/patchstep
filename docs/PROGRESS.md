# PROGRESS — 패치스텝(Patchstep)

> 세션 재개 시: 이 파일 → `git log --oneline -20` → `docs/EXECUTION_PROMPT.md`의 role 절과 현재 단계 순으로 읽는다.
> 마감: **2026-12-14(월) 12:00 KST** (지각 전제 없음)

## 컷 시점 및 시간 상태
- 시간 압박 선언 여부: 미선언
- 사전 결정 항목 (컷 1·2 결정): AIOps(S1·S4)=유지 | 비상1=유지 | 비상2=유지 | 비상3=유지 | 비상4=유지 | 비상5=유지
- 지나간 컷 이력:
  - 컷 1: 2026-12-10 17:08 KST 정지·보고(마감까지 약 90.9시간, 남은 단계 P2~P7) → 사용자 결정(17:10 KST): **전부 유지**(AIOps·비상 1~5 발동 없음, 비상 5 미발동 = S1 워커 1→2 급정지 전후 실측 수행) → P2 착수
  - 컷 2: 2026-12-10 20:21 KST 정지·보고(마감까지 약 87.7시간, 남은 단계 P3~P7, P2 커밋 a484ec5 push) → 사용자 결정(20:26 KST): **전부 유지**(AIOps S1·S4 하네스 준비·비상 3번 CI·비상 4번 Argo CD 모두 수행, 비상 1~2도 미발동) → P3는 새 세션에서 착수
  - 컷 3(전반): 2026-12-11 00:18 KST 고정 한 줄 알림(마감까지 약 83시간 41분, 남은 단계 P4~P7) — 시간 압박 미선언이라 정지 없이 P4-상 진행
  - 컷 3(후반): 2026-12-12 06:23 KST 고정 한 줄 알림(마감까지 약 53시간 37분, 남은 단계 P4-하~P7) — 시간 압박 미선언이라 정지 없이 P4-하 진행
  - 컷 4: 2026-12-12 15:05 KST 고정 한 줄 알림(마감까지 약 44시간 55분, 남은 단계 P6 부록·PDF, P7) — 시간 압박 미선언이라 정지 없이 선택 부록(A 증거 색인·B 재생성 런북) 작성

## 사용자 추가 결정 (2026-12-10 13:30 KST, `docs/EXECUTION_PROMPT.md`보다 우선)
1. **Conftest `deny_open_cidr`**: 정제된 실제 plan(`resource_changes`·`planned_values`만)에는 `ufw` 허용 CIDR이 `user_data`/`variables`에만 있어 읽을 값이 없다. → P1에서 허용 CIDR을 **비민감 변수로 노출**(예: `terraform_data.edge_config_apply`의 `input`에 `allowed_admin_cidrs`·`allowed_db_cidrs` 목록)해 실제 plan에서 검사한다. 노출이 불가하면 리포트(4장)·`evidence/P1-iac-gates.txt`에 **"`deny_open_cidr`는 합성 fixture로만 시험"**이라고 명시한다.
2. **egress NetworkPolicy 파일 위치**: `k8s/patchstep/networkpolicy-egress.yaml` 대신 **`k8s/patchstep/templates/networkpolicy-egress.yaml`**(Helm 차트 템플릿 경로)에 둔다. S4 1차 차단의 `kubectl apply` 대상도 이 파일(또는 `helm template` 렌더 결과)로 한다.
3. **Gemini `--out` 보호 목록**: `docs/EXECUTION_PROMPT.md`를 추가한다(보호 파일 12종 → **13종**, `agy-draft.py`·`agy-secret-guard.py` 이중 강제 및 P0 거부 시험 대상).

4. **P2 초안 diff 확인 위임 (2026-12-10 17:30 KST)**: 사용자 지시 "diff는 알아서 검증으로 확인하고 진행해" — P2 초안(Gemini 006 앱·Dockerfile·Helm·Gateway, `scripts/sync-endpoints.sh` 3단계 수정, `scripts/create-app-secret.sh`)의 사람 `git diff` 확인을 Claude의 정적 검사·정독 검증으로 대신한다. **범위는 이 P2 초안에 한함**(이후 초안은 다시 확인 요청). `terraform apply`·장애 주입·Docker Hub push·`git commit`·`git push`의 매번 사람 승인은 그대로 유지.

5. **AIOps kubeconfig 발급 스크립트 이름 (2026-12-10 20:26 KST)**: `docs/EXECUTION_PROMPT.md` P3 5단계의 `scripts/make-kubeconfig.sh` 대신 **`scripts/make-ai-reader-config.sh`**로 둔다(`*kubeconfig*` deny 규칙은 그대로 유지). 원본 `../lab1/week14-incident/aiops/make-kubeconfig.sh`는 이름 때문에 Claude가 읽을 수 없으므로 **사용자가 `cp`로 복사**하고, Claude는 사본의 기본값을 `NS="${NS:-patchstep}"`로 수정·shellcheck·문서와 `.gitignore`의 이름 참조를 갱신한다. 발급 명령은 `NS=patchstep bash scripts/make-ai-reader-config.sh ai-reader 2h`(출력 `~/.kube/ai-reader.config`는 저장소 밖).

6. **`ask` 목록 명령의 글 승인 (2026-12-10 20:48 KST)**: `.claude/settings.json` `ask` 목록 명령(`git commit/push`, `terraform init/plan/apply/destroy`, `tflint --init`, `kubectl apply/delete/rollout`, `helm upgrade/install`, `docker build/push`, `bash scripts/*`·`./scripts/*`, `agy`)은 하네스 확인 창과 별도로 **실행 전에 글로 먼저 승인**을 받는다(`cd … &&`로 이어 쓴 경우·검증용 읽기 트래픽 포함). 계기: P3 ②에서 `bash scripts/s1-curl-loop.sh`(정상 조회 10분)를 승인된 4단계 증거 수집의 일부로 보고 글 승인 없이 시작함. 결정 4(P2 diff 위임)는 P2로 종료.

7. **Gemini 협업 분담 (2026-12-10 23:11 KST)**: 사용자 지적("작업 부담이 모두 claude로…") 뒤 확정·유지. ① 보호 파일이 아닌 초안(스크립트·매니페스트·k6·리포트·포스트모템)은 Gemini 초안 → Claude 정적 검사·사실 대조 → 사람 diff ② Claude 단독 작성물(보호 파일·GitOps·RBAC·정책·급한 수정)은 적용·커밋 전에 Gemini 교차 검토 1회(`docs/reviews/<단계>-gemini-review.md`, Claude 확인 결과 표) ③ 명령 실행·디버깅·실측 증거는 Claude. 첫 교차 검토(009)에서 14건 중 14건 채택·부분 채택.

8. **P4-상 S2 준비 결정 (2026-12-11 01:47 KST)**:
   - ① 엣지 80은 "절충안"으로 한다. 사용자가 `terraform/terraform.tfvars`의 `http_allowed_cidrs`에 워커 2대 `/32`를 **추가 완료**했다(01:47 KST 전달, Claude 미열람). Claude는 `cloud-init.tftpl` 워커 80 허용을 추가하며, 이 규칙은 P5 재생성부터 동작한다. P5 재생성 뒤 tfvars의 수동 `/32`를 제거한다.
   - ② k6 Job 로그는 **저장 전에 요약**한다. `Request Failed` 경고 줄은 개수, 오류 종류별 개수, 앞 10줄 표본만 남기고 나머지 줄은 마스킹 후 그대로 둔다.
   - ③ S2 타임라인 라벨은 **`부하시작`·`부하종료`**로 한다(`docs/EXECUTION_PROMPT.md` P4-상 1단계의 "`mark.sh 주입`" 대신). 리포트·포스트모템도 같은 라벨로 적는다.

9. **S5 엣지 커널 처리 (2026-12-12 12:53 KST 무렵)**: 사전 시험에서 엣지 VM CRITICAL 957건이 전부 커널(`linux-*`)이고 사용자 영역은 CRITICAL·HIGH 0건, 엣지는 옛 커널 6.8.0-71로 가동 중(`reboot-required`, 새 커널 -155 설치만 됨)으로 확인. 사용자 결정: **재부팅 없이 P5로 미룸** — S5에서 엣지는 "사용자 영역 CRITICAL 0 + `Server` 버전 헤더 숨김"으로 판정하고 커널은 재부팅 대기 잔여 위험(수정판 있음 465·없음 492)으로 기록, P5 전체 재생성(새 VM 부팅) 뒤 `s5-scan.sh edge`로 다시 확인한다. 컨테이너는 원래 기준(CRITICAL 0, `--ignore-unfixed` 없이) 그대로.
   - **추가(2026-12-12 14:40 KST 무렵)**: P5 재생성 뒤 재확인 결과 새 VM도 템플릿 커널 6.8.0-71로 부팅되고 unattended-upgrade가 -155를 설치만 해 `reboot-required`·커널 CRITICAL 957이 그대로였다("새 VM이면 해소" 전제 틀림). 사용자 결정: **재부팅 없이 잔여 위험으로 확정**, 개선안(패치된 템플릿 또는 cloud-init 첫 부팅 `package_upgrade` + `package_reboot_if_required: true`)은 리포트에만 적는다.
10. **FinOps(D-15) 제외 (2026-12-12 13:25 KST 무렵)**: 사용자 결정 "Finops는 제외하고 진행해. 프로젝트에서도 Finops까지 할 필요는 없다" — P5의 TR-38 단가표·월 비용·사용자당·요청 1,000건당 비용·10배/100배 확장 분석(`evidence/P6-finops-scale.txt`, REPORT 7장 비용 소절)을 하지 않는다. REPORT 5-4의 기존 "요청 1,000건당 비용(추정·하한값)" 문장은 추정 표기 그대로 두고, 7장 제목·범위는 P6 리포트 정리 때 맞춘다.
11. **제출용 보고서 재작성·비용 절 간소화 (2026-12-12 15:20 KST 무렵)**: 사용자 결정 — 상세 초안을 바탕으로 `기말과제안내문.pdf` 4장 목차·6장 평가 기준에 맞춰 압축하고 이해하기 쉬운 제출용 보고서를 만든다. 작성은 Gemini, Claude는 검토(수치 대조·정정 지시)만. 상세 초안은 P6 커밋(7988f31) 뒤 `docs/REPORT-detail.md`로 보존하고 새 `docs/REPORT.md`·`docs/REPORT.pdf`(내용 동일)가 제출본, 분량 본문 15~18쪽. 안내문 ⑦의 "월 비용·사용자당 비용(3점)·규모가 커질 때 바뀌는 점(2점)"을 위해 결정 10을 **간소화**로 바꾼다: 공개 단가 환산 월 비용(6/12·8/16)·사용자당 비용·10배 확장 변화점을 보고서 1쪽 내외 + `evidence/P6-finops-scale.txt`로 작성한다.

## 단계 체크리스트
- [x] P0 저장소·가드레일·위임 하네스·미확인 사항 확인 (D-01 P0분) — 2026-12-10 14:30 KST 종료, 증거 커밋 41550bf push
- [x] P1 설계·Terraform·단일 경로·Calico 시험 (D-01 완료, D-02, D-03) — 2026-12-10 17:05 KST 종료, 커밋 aa6b569 push → ★ 컷 1(항상 정지) 보고·대기
- [x] P2 앱·Gateway·S1 워커 1→2·관측 기반 (D-05, D-06) — 2026-12-10 20:21 KST 종료, 커밋 4f45b04·a484ec5 push → ★ 컷 2(항상 정지) 보고 → 전부 유지
- [x] P3 관측·SLO·CI·Argo CD·보안·AIOps 준비 (D-08, D-09, D-11) — 2026-12-11 00:18 KST 종료, 커밋 351f780·9ffefec·⑥ 기록 커밋 push → ★ 컷 3 전반(조건부) 한 줄 알림 → 진행
- [x] P4-상 S2 + S1 잔여·AIOps (D-10, D-07) — 2026-12-12 06:23 KST 종료, 커밋 17979c6·16625be·fd615f4·22fb656·b0f4da1 push → ★ 컷 3 후반(조건부) 한 줄 알림 → 진행
- [x] P4-하 S4 + S5 (D-12, D-13) — 2026-12-12 13:20 KST 종료, 커밋 8ea582a·4e1d26c·1ee0122·b5bd76a·5658d0b·1608972·3923bbf·REPORT 5-7·5-8 커밋 push (컷 없음 → P5)
  - [x] S4 준비(06:25~06:55 KST): egress NetworkPolicy 템플릿(Claude, `networkPolicy.egress.enabled` 기본 false)·Gemini 017 초안 4종(mock-sink·sender·preserve·rotate)과 교차 검토 8건(S-01 기본값 false 채택 등) → 정적 검사 통과 → 사람 diff·준비 커밋 8ea582a → ai-reader 재발급(21:44Z, 2h) → mock-sink 배포·자체 확인
  - [x] S4 실행(2026-12-12 06:45~06:52 KST, 단계마다 사람 승인): T0 21:45:42Z 파드 2 MiB/s·엣지 1 KiB/s 모의 송신 → `PatchstepEgressSpike` firing **T0+61초** → AI 진단 S4-egress 1회(30초, 카운터 1/2, '계획된 시험' 가설 1순위·런북 일치·'클러스터 밖' 오기 1건) ∥ `s4-preserve.sh` 1차 실패(Windows 심볼릭 링크) → 수정 재실행 8초 → 1차 차단(`helm template … --set networkPolicy.egress.enabled=true | kubectl apply` + `sync-endpoints --with-db-egress` + `egress_lockdown` plan·Conftest 9/9·apply 4.8초) **감지+2분 7초** → 사용자 로테이션(6초) → 커밋 4e1d26c push → Argo CD refresh → 재배포 22초, **감지→재배포 총 5분 14초** → 차단 후 sink 수신 파드·엣지 0건, 옛 토큰 401·새 토큰 201, Argo CD가 egress-allow 인수, 엣지→Ubuntu 미러 200 → `evidence/S4-egress-rotation.txt` (D-12 완료)
  - [x] S5 SBOM·패치·CI 게이트 (D-13) — 2026-12-12 12:57~13:04 KST
    - [x] 준비(07:00~12:56 KST, 07:15~12:45 세션 중단 포함): 패치 베이스 `python:3.11-slim-trixie`(다이제스트 고정, CRITICAL 0 — bookworm은 CRITICAL 2로 제외) · `scripts/s5-scan.sh`(Claude) · CI CRITICAL 게이트·SBOM 강제 · `security_patch_enabled` true · 엣지 apt 락 대기(P5 새 VM부터) → Gemini 018 교차 검토 11건 전부 채택 → 사전 시험: precheck 빌드 10초·앱 의존성 포함 CRITICAL 0·`USER 10001` import OK(Python 3.11.18), `s5-scan.sh image 4f45b04` 역추적 운영 1.0초·보수 4.3초(CRITICAL 13), `edge` 1차 시험에서 OS 미인식 거짓 0건 적발(`/etc/lsb-release` 누락) → 수정 → 커널 CRITICAL 957 발견 → 결정 9 · 푸시는 CI 수동 실행(`push_image=true`, 게이트 통과 이미지만)으로 변경
    - [x] 실행(사람 승인 묶음): T0 03:57:25Z → SBOM 역추적 운영 0.8초·보수 4.1초(CRITICAL 13: zlib1g·perl-base·libdb5.3 수정 없음 → 베이스 교체) · edge 사용자 영역 0·커널 957·`Server: nginx/1.24.0 (Ubuntu)` → 감지 +23초 → 커밋 A 5658d0b + CI 수동 실행(게이트 통과·Docker Hub 푸시 +1분 51초) ∥ plan(edge_config_apply 1건)·Conftest 9/9·apply 26.4초 → `Server: nginx` 완화 +1분 34초 → after 스캔 CRITICAL 0·HIGH 58 → 커밋 B 1608972 → Argo CD Healthy **+3분 23초** → 검증·복구 +6분 43초(감시 루프 지연 포함) → `evidence/S5-sbom-patch.txt` (D-13 완료, edge 커널은 결정 9로 P5 재확인)
- [x] P5 전체 destroy→apply·포스트모템 (D-04, D-14) — FinOps(D-15)는 결정 10으로 제외
  - [x] 준비: Gemini 020 `scripts/bootstrap-cluster.sh`(455.8초, 8단계·멱등·`--dry-run`·Secret 존재만 확인) → Claude 확인(Helm 저장소 URL 3개 로컬 대조·Envoy 배포 이름·Secret 스크립트 옵션, SC2088 억제) · Gemini 021 포스트모템 4편(329.2초) → 자동 대조(시각 73·수치 168·timeline 40행) 미일치 9건 전부 계산값/표기 차이 확인 → `evidence/P5-postmortems-check.txt` (D-14 완료)
  - [x] 전체 재생성(2026-12-12 13:35~14:35 KST): 백업 rows=5 → destroy 6개 2분 1초 → 콘솔 0 캡처 → plan 6 add·Conftest 9/9 → apply(edge 설정 21분 58초 — 새 VM 보안 패키지 229개, CKS control VM 530 실패) → 콘솔 Error VM 정리·재시도 4분 16초 → kubeconfig(`/etc/kubernetes/admin.conf`) → `bootstrap-cluster.sh` 1차 61초(Secret 없음 rc=3 의도 정지)·사용자 Secret 생성·2차 253초(Argo CD patchstep-app Synced/Healthy 35초) → `sync-endpoints` 1차 known_hosts 옛 키로 실패 → `ssh-keygen -R` → 2차 15초 → `restore.sh` MATCH 1초 → 최소 권한·앱 DB 접속·틀린 비밀번호 1045·엣지 경유 200 MISS→HIT → **총 59분 57초(목표 30분 미충족)** · 엣지 커널 재확인 957(결정 9 추가) → `evidence/P5-full-recreate.txt` (D-04 기능 완료, 시간 목표 미달)
- [x] P6 리포트·ai-log·gitleaks·PDF (D-16, D-17) → ★ 컷 4(조건부)
  - [x] 2026-12-12 14:45~15:10 KST: Gemini 022 리포트 초안(4-4·4-8·5-8·6장·7장 상용화·회고, 386.4초) → Claude 수치 대조(토큰 253개 중 251 일치, 2개는 집계값 직접 확인, 커밋 해시 12개 유효) · 정정 7곳(6-3 없는 `evidence/raw` deny 주장 등) · 포스트모템 S1·S2·S5 이행 상태 추가 · `THIRD_PARTY.md` 실측 확정(클러스터 이미지 25종·MariaDB 10.11.14·FastAPI 0.166.0·Redis 8 라이선스 검토) · 하네스 96/96·`--out` 거부 7/7·입력 거부 2/2·`deny` 미끼 2/2·RBAC can-i → `evidence/P6-ai-harness.txt`(D-16) · `gitleaks` 전체 이력·추적 파일 0건·마스킹 전수·캡처 3장 확인 → `evidence/P6-secrets-license.txt`(D-17) · 컷 4 한 줄 알림 → 부록 A(증거 색인)·B(재생성 런북) · `docs/REPORT.pdf` 31쪽(본문 29쪽, 제목 54·수치 215 일치)
  - [x] 제출용 보고서(결정 11, 2026-12-12 15:20~16:05 KST): Gemini 023 작성(552.3초) → Claude 검토 1차(수치 469개 대조·AWS 공개 가격 JSON으로 단가 확인) → 정정 6건 → Gemini 024 반영(259.2초) → 2차 검토 통과 → 새 `docs/REPORT.md` 80.8KB·`docs/REPORT.pdf` 16쪽(본문 14쪽, 제목·수치 MD=PDF), 상세본 `docs/REPORT-detail.md` 보존, `evidence/P6-finops-scale.txt`(상시 $160.96/월·사용자당·1,000건당·10배/100배), 포스트모템 참조를 상세본으로 변경
  - [x] 제출용 보고서 서사형 리라이팅(2026-12-12 저녁): Gemini 시범 025(0·1장·5-2) → 사용자 톤 승인 → 확장 026(2~7장·부록) → Claude 보존 대조·정정 6건 → `docs/REPORT.md` 74.9KB·`docs/REPORT.pdf` 16쪽(콜아웃 4개, 제목·수치 MD=PDF) → 사용자 육안 검수 10건 마감 조판(Gemini 027, 인쇄 스타일 `docs/report-print.css` 분리) → 15쪽·쪽 번호 → 과제 흐름 목차 재편·실습 W14 톤·디자인 개편(Gemini 028) → 23쪽 → 제출 마감(단독 표지·근거 안내 부록 A 일원화·조판, Gemini 029·030) → 23쪽(표지 1 + 본문 22) → 엔지니어링 인사이트 박스 4개 삭제(사용자 결정, 본문 중복), 커밋은 사용자 `git diff` 확인 후
- [ ] P7 최종 push·zip·검수 (D-18)
  - [x] README 최종본(Gemini 031)·제출용 보고서 커밋 41fc60d, 제출본 스테이징(계획·하네스 문서 제외, 사용자 결정)·시험 zip 검증·루브릭 29항목 대조 → `evidence/P7-submission-check.txt`
  - [x] 화면 캡처 4장 보강(2026-12-13, 사용자 결정·촬영, 제출 직전 현재 상태): Argo CD Synced/Healthy·Grafana SLO(경량 트래픽 사용자 승인)·CI 이력 #19~#27·엣지 `/healthz` 200 → 계정 마스킹 → `evidence/P7-cap-*.png`, 부록 A 행·부록 C 신설 → `docs/REPORT.pdf` 25쪽, 제출본 200개
  - [x] 제출 형식 맞춤(2026-12-13, 사용자 결정): zip 최상위 폴더 = 학번 폴더, `.agents/`·`docs/reviews/`(교차 검토는 `ai-log.md` 요약으로 대체)·`docs/PROGRESS.md` 제외, `docs/REPORT-detail.md`는 포스트모템 인용으로 유지 → 제출본 193개, 더미 시험 통과
  - [ ] 최종 push·CI 확인 → 사용자 스크립트로 학번·이름 채운 zip 생성(Claude는 값을 보지 않음) → LMS 업로드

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
- [x] ⑨ 커밋 a484ec5 push 승인 → ★ 컷 2(항상 정지) 보고 → 사용자 결정 전부 유지

## P3 진행 상세
- [x] ① 컷 2 결정 확인: 전부 유지(AIOps·CI·Argo CD 수행), 결정 4(diff 위임) 종료
- [x] ② `k8s/observability/slo-rules.yaml`(Claude, 기록 8·알림 3, 한 그룹 15s)·`grafana-dashboard.json`(Gemini 007, 패널 11)·`kps-values.yaml` group_wait 30s→10s·`tests/slo-rules.test.yaml`+`tests/slo-rules-test.sh`(promtool 단위 시험) → 정적 검사 전부 통과(그룹 분리로 값 흔들림 적발·수정) → 사람 diff → apply·대시보드 ConfigMap·`helm upgrade kps`(REVISION 2, 17초) → rules health=ok·group_wait 10s(37초 뒤 반영)·사이드카 로드 → 엣지 경유 10분 1,150건 전부 200, SLI 1·p95 9.7 ms·Valkey 96.7%, Patchstep 알림 0건 → `evidence/P3-observability-slo.txt` (Grafana 화면 캡처는 사용자 선택, 미첨부 시 미확인)
- [x] ③ CI: `.github/workflows/iac-sec-ci.yml`·`.trivyignore.yaml`(Gemini 008 + Claude 수정 3건: `needs`·trivy 캐시·`.terraform` 제외) → actionlint 0·trivy 렌더링 rc=0 → [x] 사람 diff → [x] P3 1차 커밋 d710706 push(20:59 KST)
  → CI 1차 run 48540915921 **failure**(`secrets` 통과, `iac` Terraform 단계 실패) → Linux 컨테이너 재현: lock `h1:` Windows만 → `validate` 실패, tflint는 기본 키 경로 `file()` 실패 → lock linux 해시 추가·CI 더미 키 단계 → 사본에서 전 단계 rc=0 → [x] 사람 diff → [x] 2차 커밋 e703ff0 push(21:13 KST) → CI 2차 run 48543408305 **failure**(Terraform·tflint·conftest·Helm 통과, trivy `k8s/`에서 KSV-0125 2건 — values 태그 커밋으로 trivy가 차트를 직접 렌더링) → `.trivyignore.yaml` 경로 2개 추가·`k8s` 검사 `--ignorefile` → 사본 재생 trivy 4단계 rc=0 → [x] 사람 diff → [x] 3차 커밋 c13f7eb push(21:17 KST) → CI 3차 run 48544007638 **failure**(1~12단계 통과, 13단계 promtool: 이미지 USER nobody가 mktemp 0700 폴더 읽기 불가 — 볼륨으로 재현) → 스크립트 `chmod 0755`/`0644` → [x] 사람 diff → [x] 4차 커밋 f116aae push(21:21 KST) → [x] CI 4차 run 48544650856 **success**(3 job 전부, `image` job 첫 통과·아티팩트 `patchstep-api-f116aae-scan` 172 KB·Docker Hub 푸시 단계는 push 이벤트라 skipped, 주석 0) · 5차(9840021)·6차(3c8615d) run도 success
  · 대시보드 보완(사용자 화면 확인): 5xx 1분 식 `or vector(0)`·임계선 축 범위 → [x] 사람 diff → [x] ConfigMap 재적용(21:13 KST)
- [x] ③ Argo CD 10.2.2(v3.4.6): 설치 전 worker-1 66% → 85% 미만이라 전체 모드(dex·notifications 끔, applicationset replicas 0), 로컬 렌더링으로 전 워크로드 `role=core-ops` 확인 → [x] 글 승인 → `helm install argocd`(21:25:52~21:26:38 KST, rc=0, 파드 4 Running + 훅 Job Completed, worker-1 71%, Argo CD 합계 약 91Mi) → `argocd-cm` 기본 exclusions에 Endpoints·EndpointSlice 확인 → 사용자: 초기 admin 비밀번호 별도 터미널 처리 → [x] 글 승인 → `kubectl apply -f k8s/argocd/patchstep-app.yaml`(21:54:20) → 9초 뒤 Synced·Healthy(자동, rev f116aae), 7종 추적 주석·`Endpoints/mariadb` 주석 없음, 파드·ReplicaSet rev 그대로(롤아웃 없음) → [x] 시연 커밋 9840021(replicas 2→3, 사람 diff·승인) push 21:56:51 → 32초 뒤 자동 동기화, 42초에 3/3(같은 ReplicaSet scale) → [x] `git revert` 3c8615d(사람 diff·승인) push 21:58:53 → 103초 뒤 자동 동기화, 2/2(새 파드만 종료) · 시연 중 5xx 0·알림 0(사용자 API 트래픽 없음 → SLI NaN) → `evidence/P3-cicd-argocd.txt` §3~§5 (D-09)
- [x] ④ 접근 제어·RBAC (D-11, 22:38~22:43 KST): 두 VM SSH 수집 — publickey만 제시·root 키 수락 후 거부·sudoers NOPASSWD 4개(sudo·admin 그룹 없음)·ufw 기본 deny+로그 low / `sudo sshd -T`는 최소 sudoers 밖이라 거부, 일반 사용자 `sshd -T`는 `50-cloud-init.conf`(0600) 읽기 불가 → 외부 인증 시험으로 갈음 / `nc -vz` edge→DB·DB→edge·PC→DB·PC→edge 9100 전부 시간 초과 + 수신 측 `[UFW BLOCK]`(edge↔DB는 포트당 3건, PC 출처는 `logging low` 속도 제한으로 1건 — 증거 4-3절), 대조군(22·워커→DB 3306·node_exporter up) 정상 → `k8s/rbac/rbac-readonly.yaml`(`ai-reader` 읽기)·`rbac-remediate.yaml`(`sre-operator` 읽기+`pods/eviction`; 첫 초안 pods delete는 trivy KSV-0048 → eviction) → 사람 diff·글 승인 → apply(22:41:44) → `can-i` 대행 36항목 + Secret 4항목(사용자 터미널) 전부 일치 → `evidence/P4-security-access.txt`
- [x] ④+ Gemini 교차 검토(009, 22:47~22:54 KST, `docs/reviews/P3-gemini-review.md`): Claude 단독 P3 산출물 대상 지적 14건 → Claude 확인 채택 9·부분 채택 5·전체 기각 0 → 수정 초안(AppProject whitelist·replicas ignoreDifferences+RespectIgnoreDifferences·PDB AlwaysAllow·podAnnotations·추적 방식 고정·RBAC pods/log get·HPA·metrics 읽기·valkey `or vector(0)`·MariaDB `absent`+시험 2그룹·증거 정정/보강) → promtool 6그룹·helm lint·렌더링 비교(기본값은 PDB 한 줄만)·trivy rc=0 → [x] 사람 diff → [x] 적용 4건(RBAC 23:06:18·patchstep-app 23:06:30·`helm upgrade argocd` REVISION 2 23:07:20·PrometheusRule 23:08:38, 각 읽기 확인) → [x] 커밋 351f780 push(23:11:08) → 15초 뒤 자동 동기화(PDB만 configured, 파드 불변)
- [x] ⑤ AIOps 하네스(결정 7 분담): Gemini 010 초안(`scripts/masked-logs.sh`·`scripts/ai-diagnose.sh`·`mark.sh` 라벨 4개) → Claude 정적 검사·수정 4건 / Claude 작성 `aiops/CLAUDE.md`·`aiops/.claude/settings.json`·`make-ai-reader-config.sh`(NS·클러스터 이름 patchstep, 출력 IP·홈 경로 가림)·`.gitignore` 예외 정리 → Gemini 011 교차 검토 14건(채택 9·부분 3·드라이런 판정 1·보류 1, A-01 go-template-file 로컬 파일 읽기·A-02 `-s` 토큰 유출 실결함) → 사람 diff → 자가 시험 30/30·가드 rc=2 ×2 → 토큰 2h(23:44)·can-i 4종 일치·whoami ai-reader → 실제 로그 마스킹·100줄 상한 → DRY-RUN 1/2 안전 쪽 실패(작업 공간 미신뢰로 allow 무시) → 사용자 신뢰 수락·`--append-system-prompt-file CLAUDE.md`(사람 diff) → DRY-RUN 2/2 기대값 10/10 일치(23:47). `evidence/P4-security-access.txt` 6절. `get secrets`·`list secrets`(ai-reader 토큰)는 사용자 터미널 확인 no·no(23:52) → can-i 5종 전부 일치
- [x] ⑥ REPORT 4-9(CI)·4-10(Argo CD)·4-11(접근 제어·AIOps)·5-3(관측·SLO·알림): Gemini 012 초안(291초, `--out` 밖 변경 0) → Claude 증거 대조·수정 4건(Argo CD limits 문장, 번레이트 탐지 시간 → 단위 시험 실측값, 한계 목록 분리, 5-1 Docker Hub 계정 자리표시자) + Gemini가 찾은 불일치 3건 원본 정정(PROGRESS `.trivyignore` 범위·UFW 로그 건수, `k8s/argocd/values.yaml` refresh 주석) → CI 7~10차 증거 2-6절 → `masked-logs.sh` 실행 비트 → trivy·gitleaks → [ ] 사람 diff → 커밋·push 승인 → 컷 3(전반) 한 줄 알림

## P4 진행 상세
- [x] ① Gemini 013 초안 검토(01:49~01:55 KST): `grafana/k6:2.4.0` 태그·인덱스 digest·UID 12345, 오프라인 탐침으로 k6 2.4.0 `handleSummary` 구조·하위 지표·종료 코드 99·경고 형식 확인, `k6 inspect`(총 7분 40초), `k6 run` 시스템 환경변수 기본 true, Calico `natOutgoing: true`, worker-1 메모리 73%·CPU requests 46%. `startRate 0` 유지(10→30→60→120 VU = VU당 초당 4요청 환산 40→120→240→480 RPS, 판정은 피크 3분). Claude 보완: `--no-usage-report`·digest 고정·성공 응답만 피크 p95·경고 요약 함수. 정적 검사: shellcheck 0·`bash -n`·trivy KSV-0125 MEDIUM 1건(Docker Hub, CI 범위 밖 — 기록만)·gitleaks 경로 한정 0·CR 0
- [x] ② Claude 수정: `cloud-init.tftpl` 워커 분기 80 허용(+주석, user_data base64 약 18.9KB < 32KB) · `values.yaml` `VALKEY_BYPASS: "true"`(렌더링 차이 1줄) → `terraform fmt`·`validate`·`helm lint` 통과
- [x] ②+ Gemini 교차 검토 014(01:55~02:01 KST, 378.5초, 도구 28회·거부 0·`--out` 밖 변경 0, `docs/reviews/P4-gemini-review.md`): 지적 12건 → 채택 8·부분 4·기각 0. 반영: Job 주석·CPU limit 1000m(H-01), 이중 캐시 히트율 정의 고정(H-03), k6 컨테이너 실제 시작·종료·피크 창 기록(H-04), cloud-init 주석 /32 제거 시점(H-05, 결정 8-① 시점 변경 — **사용자 동의 2026-12-11 02:07 KST**), `cache_enabled`는 `.tf` default 커밋(H-06), 실행 순서 4항목(H-07), 로그 임시 파일(H-08), 피크 2xx 0건 null·p90·주석(H-10), 경고 일치 조건(H-12) → 정적 검사 재실행 전부 통과
- [x] 사람 `git diff` → 커밋 `fb12aea`·push(02:07:45 KST) → Argo CD 동기화 02:10:00~02:10:21 KST(push 뒤 약 135초), API 롤링 2/2, `VALKEY_BYPASS=true` 확인
- [x] `terraform plan`(02:08 KST, `edge_config_apply` 교체 1건·인스턴스 no-op ×3)·Conftest 9/9 → apply(02:10:51~56 KST, 5초) → ufw `80/tcp ALLOW IN {{WORKER1_IP}}·{{WORKER2_IP}}`를 노드 IP와 라벨 대조로 확인, plan 폴더 삭제
- [x] (중단 2026-12-11 02:12 ~ 2026-12-12 00:00 KST, 사용자 요청) 재개 점검: HEAD·Argo CD·노드·파드 그대로, Valkey 재시작 1회는 2026-12-10 18:25 KST(P2 S1-1 worker-1 Stop/Start) 흔적. Docker Desktop이 꺼져 있어 trivy 첫 실행이 docker 연결 실패(rc=1) → 00:11 KST 무렵 재시작 뒤 재실행 rc=0
- [x] `before`(00:01:19~00:09:06 KST, 사람 승인): 피크 435.7 RPS(목표 480의 90.8%)·p95 348.0 ms·실패 0%·dropped 7,981, **병목은 API 파드 CPU(2개 모두 limit 500m 고정), DB VM CPU 최대 13.2%**(계획 가설 "DB 포화"와 다름 — 실측대로 기록). Patchstep 알림 없음, 송신 최대 0.71 MB/s. → `evidence/S2-load-cache.txt` 0~2절
- [x] 개선 코드: `variables.tf` `cache_enabled` default true + `values.yaml` `VALKEY_BYPASS: "false"`·`hpa.enabled: true` → 정적 검사 통과 → 사람 diff·커밋 `01c5a3f`(+ 사용자 쪽 커밋 `c6ed069` timeline 1줄 포함) push 00:14:09 KST. 교차 검토는 014가 개선 후 상태를 전제로 검토(H-03·H-06)해 추가 호출 없음
- [x] 개선 적용: Argo CD 00:17:37 동기화(push 뒤 약 208초)·00:17:56 롤링 완료, **spec.replicas 최소 2(G-02 통과)**, HPA `cpu: 5%/50%` → plan(`cache_enabled false→true`, 인스턴스 no-op)·Conftest 9/9 → apply(00:20:06~12 KST, 6초) → `nginx -T` 캐시 지시어 확인 → MISS→HIT·16초 뒤 EXPIRED, Valkey miss 2·hit 1
- [x] `after` 1회차(00:21:59~00:29:36)·2회차(00:37:37~00:45:18 KST, 각 사람 승인): 피크 480.0 RPS·p95 1.9 ms·실패 0%·dropped 0·이중 캐시 히트율 99.97%/99.96%·DB CPU 최대 4.7%/4.5% → 목표 4개 충족. **HPA 확장 없음**(cpu 4~6%/50% — 캐시가 부하 흡수, 확장 로그 미실측으로 기록). 1,000건당 비용(추정 단가) $0.0001406 → $0.0001276 이하(최소 9.2% 감소, 하한값). → `evidence/S2-load-cache.txt` 3~8절 (D-10)
- [x] S2 기록 커밋 `17979c6`(승인) → 01:00 KST 이후 S1 잔여 착수(S2 종료 뒤 15분 이상, G-09)
- [x] S1-3 파드 페일오버(01:00:42 KST, 사람 승인): worker-2 API 파드 삭제 → 대체 파드 Ready 7.8초, `?nocache=1` 경로 200 115/115(BYPASS)·최대 0.094초 → **D-07 < 30초 통과**
- [x] S1-4 개선 전(stale off, max_fails 3/30s): 1차는 엣지 경유 주입 404로 **무효**(Claude 절차 오류, timeline `[무효]`·로그 이름 변경·ai-log) → 2차 port-forward 주입(01:11:27 KST): 장애 창 실패 158/169(93.5%), 창 종료 뒤 502 21건(+201.9초까지), 중단 190.5초, 번레이트 알림 pending +123초·firing +183초
- [x] stale 개선 `.tf` default(`stale_enabled` true, `upstream_max_fails` 1, `upstream_fail_timeout` 5s) + curl 로그 `x_cache_status` 열·`s1-summary.py` 조합 집계·백업/복구 래퍼(Gemini 015) → 커밋 `16625be`·push → plan(`edge_config_apply` 교체 1건)·Conftest 9/9 → apply(rc=0) → `nginx -T` 확인·plan 폴더 삭제
- [x] S1-4 개선 후(01:24:02 KST 주입, 사람 승인): 장애 창 실패 **0/171**(HIT 10·STALE 161), 창 종료 뒤 0 → **D-07 stale 전후 감소 통과**. 알림은 개선 후에도 울림(원천 SLI라 사용자 실패 0이어도 firing, 15분 창에 개선 전 실패 잔존 — 알림 시각은 참고값). → `evidence/S1-db-rpo-rto.txt` 1~2절
- [x] S1 DB VM 소실(2026-12-12 05:50~06:11 KST, 단계마다 사람 승인): `ai-reader` 재발급·can-i 5종 → 15분·5분 주기 백업(시도 1~3은 더미 투입 시점 불일치로 무효 — Claude 안내 오류 3건, ai-log) → 시도 4: t0 20:59:00Z, 더미 9.9.1 → 5분 #2(21:04:02Z, rows 4) → 더미 9.9.2 → **T0 21:04:29.664Z** destroy(2 destroyed) → `PatchstepMariaDBHostDown` pending +43초·firing +75초 → **AI 진단 1회(28초, 원인 적중, 카운터 1/2)** → plan(2 to add)·Conftest 9/9 → apply(22초) → `restore.sh` MATCH rows 4/4(96초) → `sync-endpoints` 7초 → **T1(보수적) 21:11:23Z, RTO 6분 53초 ≤ 10분**, **5분 주기 RPO 27.7초**(15분 주기 5분 29.7초·최악 15분), 사용자 중단 306.5초 → `evidence/S1-db-rpo-rto.txt` 3절 (D-07 완료)
  - 발견: 같은 IP로 재생성된 VM의 cloud-init 시드(3행)에 API가 restore 전에 붙어 21:09:54Z부터 200(옛 데이터, Valkey 30초 유지) → T1을 "복원 데이터 확인"으로 잡음. 개선 후보(P5 런북): 복구 모드 시드 끄기 또는 restore 전 3306 차단, restore 뒤 Valkey manifest 키 삭제, 검증에 "최신 버전 = .meta"
- [x] REPORT 5-4~5-6·5-3 실측 반영(Gemini 016 초안, 260.3초, 도구 21회·거부 0·`--out` 밖 변경 0 → Claude 증거 대조 수정: 더미 2 투입 시각을 확인 시각으로 정정, 무효 시도 1~3 사유 정정, `can-i` 표기) + 증거 3-2절 "plan 병행 아님" 오기 정정(Gemini 적발) → P4-상 종료 → 컷 3(후반) 한 줄 알림 → P4-하
- REPORT S2 절(전후 비교·병목 정정·HPA 한계)은 S1 잔여와 함께 P4-상 끝에 작성(Gemini 초안 후보).
- S2 측정 정의(H-03 고정): 이중 캐시 히트율 = `(k6 피크 X-Cache-Status HIT + 앱 increase(patchstep_cache_requests_total{result="hit"}) 피크 창) / k6 피크 총 요청`. k6 `cache_source`는 L1 HIT에도 원천 값이 남아 계산에서 뺀다. 피크 창 = k6 컨테이너 시작 +240~+420초(근사). 요청 1,000건당 비용은 P6에서 확정(계획 추정 단가 ÷ 실측 지속 처리량), S2 증거에는 달성 RPS·성공 RPS·계산식을 남긴다.

## 열린 문제
- ~~`scripts/make-kubeconfig.sh` vs `*kubeconfig*` 패턴~~ → 해결: 사용자 추가 결정 5(이름 `scripts/make-ai-reader-config.sh`). `.gitignore`의 `!scripts/make-kubeconfig.sh` 예외 삭제(새 이름은 패턴 비해당, `git check-ignore` 확인).
- 엣지 80 허용: k6 Job(클러스터 안)은 워커 노드 IP로 edge에 도착(Calico `natOutgoing: true` 확인) → 사용자 결정 "절충안"(2026-12-11, P4-상): tfvars 워커 `/32` 추가(사용자 완료) + `cloud-init.tftpl` 워커 80 허용(P5 재생성부터, 커밋 `fb12aea`). P5에서 /32 제거 시점은 교차 검토 H-05에 따라 "destroy 뒤·재생성 apply 전"(사용자 동의 2026-12-11 02:07 KST). 리포트 4장에 P5 이후 워커 80이 9100과 같은 동적 /32 규칙(plan JSON 밖)임을 적는다(H-11).
- [교차 검토 H-06] HPA를 끄는 커밋(`hpa.enabled=false`)을 하게 되면 Argo CD가 `/spec/replicas`를 무시하므로 Deployment가 3~4로 남을 수 있다 → 그때는 replicas를 확인하고 필요하면 사람 승인 뒤 조정한다.
- ~~P3 CI 게이트: 차트 렌더링 trivy KSV-0125~~ → `.trivyignore.yaml`(KSV-0125 1규칙, paths 3개: `rendered/`의 `patchstep.yaml` + CI 2차 실패 뒤 추가한 `k8s/`의 두 템플릿, 사유 기록)로 CI `rendered/`·`k8s/` 검사에 `--ignorefile` 적용(대조군으로 다른 규칙 미은폐 확인).
- ~~Grafana OOM 위험~~ → 정정(12:14Z): 494·518Mi는 파드 합계(사이드카 2개 limit 없음), `grafana` 컨테이너는 362Mi·1h 최대 392.6Mi / limit 512Mi(77%), 재시작 0 → 조치 불필요, 추이만 관찰.
- `PatchstepEgressSpike` 임계 1 MiB/s: S2에서 API·Valkey 파드 오탐 여부 기록(추정 최대 0.53 MB/s), S4 모의 송신은 약 2 MiB/s로 설계(`tests/s4-mock-sender.sh`).
- Argo CD 전환 뒤 기존 Helm 릴리스 기록(`patchstep` REVISION 1~3)은 남는다 → 이후 `patchstep`에 `helm upgrade` 금지, 리포트에 기록.
- Argo CD `selfHeal: true`: `patchstep` ns 차트 객체를 `kubectl`로 바꾸면 되돌려진다 → S2 설정 변경·S5 이미지 태그는 `k8s/patchstep/values.yaml` 커밋·push로만(사람 diff·승인). 반영은 폴링 120s+지터 60s 안(시연 실측 32·103초).
- Argo CD는 CI 결과를 기다리지 않는다 → S5에서 새 태그를 `values.yaml`에 커밋하기 전에 그 SHA의 CI `image` job(시크릿 차단·SBOM)이 green인지 확인.
- S4 1차 차단(`NetworkPolicy/patchstep-egress-allow`, 결정 2 차트 템플릿): `helm template` 렌더 결과를 `kubectl apply`하면 추적 주석이 없어 Argo CD가 prune하지 않는다 → 같은 템플릿을 커밋·push하면 Argo CD가 인수(P4에서 확인).
- [교차 검토 반영 — P4 사전 점검] S2 개선 단계에서 `hpa.enabled=true` 커밋 직후 `patchstep-api` replicas가 2 미만으로 떨어지지 않는지 확인(G-02: ignoreDifferences·RespectIgnoreDifferences 적용 전제, 떨어지면 즉시 기록). S2 k6 실행 전 worker-1 메모리(Argo CD·kps 상주, limits overcommit) 확인(G-07). S2 종료 뒤 15분 이상 지나 S1 착수(15분 창 희석으로 번레이트 알림 지연 — G-09). `for: 1m`·최소 트래픽 가드는 S1 실측 뒤 판단.
- [교차 검토 반영 — S4 런북] 1차 차단은 `helm template patchstep k8s/patchstep -n patchstep -s templates/networkpolicy-egress.yaml | kubectl apply -f -`(템플릿 원본 직접 apply 금지), 2차 재배포는 `values.yaml` `podAnnotations` 커밋·push. 폴링 대기(최대 180초)를 줄일지(Application refresh 어노테이션) S4 착수 전 결정(G-04·G-08).
- ~~[교차 검토 반영 — ⑤] `ai-reader` 원문 로그 우회~~ → `aiops/.claude/settings.json` deny(`kubectl logs*`·`kubectl * logs*`·`*--raw*`·파일 옵션·`-s`·리다이렉션 등) + 드라이런 확인. RBAC상 원문 로그 읽기 권한이 남는 한계는 리포트에 명시(G-03).
- [⑤ AIOps 운영 전제] ① `claude -p`는 작업 공간 신뢰가 없으면 allow만 무시하고 전부 거부한다(DRY-RUN 1회차). `ai-diagnose.sh` 사전 확인은 신뢰 상태를 검사하지 않으므로 신뢰 기록(사용자 `~/.claude.json`)을 지우지 않는다. ② 진단 세션에도 자동 메모리(MEMORY.md, 개발용 메모 3줄)가 들어간다(1회차 모델 답) — 비밀 없음, 영향 낮음, 기록만. ③ Windows NTFS에서 `chmod 600` 미적용(`-rw-r--r--` 표시) — 사용자 프로필 ACL 의존. ④ DRY-RUN 카운터 2/2 소진(S1-db·S4-egress 카운터는 각 0/2). ⑤ 마스킹 래퍼 직접 실행 경로는 `../scripts/masked-logs.sh`(요구 문구 `./scripts/...`와 다름 — 작업 디렉터리 `aiops/` 기준).
- 세션 셸에 `KUBECONFIG`가 비어 있을 수 있음(대화 이어 붙인 뒤 21:22 KST 발견) → 명령마다 `export KUBECONFIG="$HOME/.kube/patchstep.config"`(파일 내용은 열지 않음).

## 미결 선택 (사용자 결정 대기, 급하지 않음)
- Harness²(harness-kit) 방침 쪽 정렬 옵션 — 현재 구조 유지 중: (a) Gemini에 정적 검사 명령만 fullmatch로 허용(자기 점검 루프), (b) Gemini 지침을 보호 파일 `AGENTS.md`로 이동(agy 네이티브 로드). 설치된 `/harness` 스킬 사본이 키트보다 옛 버전(작업자 기본값 표기 불일치) → 쓸 계획이면 키트 `setup.py` 재실행.
- `{{STUDENT_ID}}`·`{{NAME}}` 값: P7 zip 이름용. 2026-12-11 사용자가 대화로 전달했으나 저장소·메모에는 기록하지 않는다(M-14) → P7에서 다시 받는다.
- ~~GitHub Actions Secret `DOCKERHUB_TOKEN` 이름 미확인~~ → 사용자 `gh` CLI 설치(2.106.1, 2026-12-12) 뒤 `gh secret list`로 이름 `DOCKERHUB_TOKEN` 확인(값 미조회), 워크플로 참조 `secrets.DOCKERHUB_TOKEN`과 일치. CI 상태도 `gh run list`로 조회 가능.

## 세션 인계 메모 (P3 → P4, 2026-12-11 01:42 KST)
- 현재: P3 완료·컷 3(전반) 통과 뒤 **P4-상 착수 직후 중단**(사용자: P4는 새 세션에서 진행). HEAD `2322847`(origin/main 동기). 미커밋: Gemini 013 초안 4개(`tests/k6-s2.js`·`tests/k6-job.yaml`·`scripts/s2-run-k6.sh` 신규, `scripts/mark.sh` 라벨 `부하시작|부하종료` 추가)와 이 파일. 클러스터·VM·Terraform 변경 없음. AIOps 카운터 S1-db 0/2·S4-egress 0/2.
- 엣지 80 결정(사용자 "절충안으로 진행해"):
  1. **완료(01:47 KST 전달)**: 사용자가 `terraform/terraform.tfvars`의 `http_allowed_cidrs`에 워커 2대 `/32`를 추가했다. Claude는 tfvars를 열지 않으며, 결과는 plan으로만 확인한다.
  2. Claude는 같은 커밋에서 `terraform/modules/edge-nginx/templates/cloud-init.tftpl` 노드 루프의 `role == worker` 분기에 `ufw allow in proto tcp from "$node_ip" to any port 80`과 주석을 추가한다. 주석 내용: 현재 VM은 `ignore_changes=[user_data]` 때문에 적용되지 않고 P5 재생성부터 동작하며, 그때 tfvars의 수동 /32를 제거한다.
  3. 기대 plan은 인스턴스 변경 0건에 `terraform_data.edge_config_apply`(ufw-base.rules 트리거) 교체만이다. apply 뒤 edge `ufw status`에서 워커 80 허용을 확인한다.
  4. 즉시 재생성을 비추천한 사유는 리포트 트레이드오프에 넣는다: 2~3분 중단, DHCP IP 변경, 단일 반영 경로 이탈, P1 SSH 실패 재현 위험, 15~20분 소요, D-11 증거 연속성.
- Gemini 013 결과: SUCCESS, 380.8초, `--out` 밖 변경 0, 도구 35회·거부 0, CR 0(4개 파일). Claude 1차 읽기 결과(정적 검사는 아직 안 함, `ai-log.md` 기록은 검토 완료 뒤):
  1. 사양 해석: EXECUTION_PROMPT의 "10→30→60→120 VU, 480 RPS"를 `ramping-arrival-rate`로 구현했다. 0→40→120→240→480 RPS(각 1분), 480 유지 3분(peak 240~420초), 30초 감소, `maxVUs 120`. `startRate 0`(램프 4분)을 유지할지 결정해야 한다.
  2. 라벨: **결정 8-③으로 `부하시작|부하종료` 유지**(EXECUTION_PROMPT 643행 "`mark.sh 주입`" 대신).
  3. 로그 크기: **결정 8-②로 반영 완료(01:50 KST, Claude 수정)**. `s2-run-k6.sh`에 `summarize_k6_log`를 추가해 masked-logs 뒤 `Request Failed` 줄을 `request_failed_lines`·`request_failed_by_kind`·앞 10줄 표본으로 줄인다. 합성 로그 시험 결과: 31줄 입력이 18줄로 줄었고, 종류별 timeout 26·reset 1·eof 1, 다른 경고와 `K6_SUMMARY_JSON`은 순서대로 남았으며, 빈 입력도 정상이다. shellcheck 0건.
  4. 미검증: `grafana/k6:2.4.0` 태그 존재(`docker manifest inspect`), k6 2.x `handleSummary` 데이터 구조(`data.metrics[name].values`, 임계값에 등록한 하위 지표 노출), 이미지 기본 UID 12345.
  5. 마스킹: 요약 JSON의 키 이름과 숫자는 규칙 6·8·9에 걸리지 않을 것으로 판단했다. 첫 실행 뒤 `-summary.json` 파싱으로 확인한다. 대상 IP는 k6 경고 줄에 나오지만 규칙 8이 가린다.
  6. 메모리: worker-1 약 71%에 k6 limit 512Mi를 더하면 최대 약 84%로, 가드 85%에 가깝다. 실행 직전 `kubectl top node`로 다시 확인한다.
  7. 승인: `s2-run-k6.sh`는 안에서 `kubectl apply`(Namespace `loadtest`, ConfigMap `k6-s2-script`, Job)를 하므로 실행 전체가 ask 목록(결정 6)이다. `loadtest`는 Argo CD 관리 밖이고 Job은 `ttlSecondsAfterFinished 3600`이다.
  8. 정적 검사: `shellcheck scripts/s2-run-k6.sh scripts/mark.sh`는 0건(01:50 KST)이다. 남은 검사는 `MSYS_NO_PATHCONV=1` trivy config `tests/k6-job.yaml`, gitleaks(경로 한정), CR이다.
- P4-상 실행 순서(새 세션):
  1. 위 검토·정적 검사를 끝내고 남은 항목(1·4·5·6)을 판단한다. `cloud-init.tftpl`을 고치고, `k8s/patchstep/values.yaml`을 `VALKEY_BYPASS: "true"`(S2 개선 전)로 바꾼다(tfvars는 사용자가 수정 완료). 결정 7에 따라 Claude 단독 변경(템플릿·values)은 Gemini 교차 검토 1회를 받는다(`docs/reviews/P4-gemini-review.md`). 사람 diff → 커밋·push(승인) → Argo CD 동기화·API 파드 롤링을 확인한다.
  2. `terraform plan`(기대: `edge_config_apply` 교체만)과 Conftest → apply(승인) → ufw를 확인한다.
  3. `bash scripts/s2-run-k6.sh before`(승인) → p95·RPS·에러율·DB CPU·X-Cache-Status·`/metrics`를 기록한다.
  4. 개선 후: Terraform `cache_enabled=true`(plan·apply)와 `VALKEY_BYPASS=false`·`hpa.enabled=true` 커밋(G-02 replicas ≥ 2 확인) → `after` 재실행 → `evidence/S2-load-cache.txt`(요청 1,000건당 비용 포함).
  5. S2 종료 15분 뒤 S1 잔여(파드 페일오버, stale 180초 비교, MariaDB VM 소실과 AIOps S1-db 1회, 백업/복구) → 컷 3(후반) 한 줄 알림.

## 세션 인계 메모 (P2 → P3, 2026-12-10 20:26 KST)
- 현재: **P3 착수 전**(컷 2 통과, 전부 유지). HEAD `a484ec5`(origin/main 동기) + 이 파일의 미커밋 변경(컷 2 결정·결정 5·인계 메모) → P3 첫 커밋에 함께 포함.
- 클라우드 상태: CKS control 1 + worker 2(`worker_size=2`, 8 vCPU/16 GiB 전부 사용) + edge-nginx + db-mariadb. worker-1 `role=core-ops`(API 1·Envoy 1·Valkey·envoy-gateway·kps), worker-2 `role=workload`(API 1·Envoy 1·metrics-server). edge upstream = `--mode=workers`(워커 2대:30080). patchstep helm REVISION 3(이미지 `4f45b04`), kps 94.6.0(Grafana 30030·Prometheus 30090·Alertmanager 30093), 수집 12잡 up, 메모리 최대 44.6%(worker-1 limits 합 84%).
- P3 순서(`docs/EXECUTION_PROMPT.md` P3 절): ① 컷 2 결정 확인(위 기록) ② `k8s/observability/slo-rules.yaml`(lab1 week13 확장: `interval: 15s`·`sre:sli_availability:ratio_rate5m`·p95·`PatchstepAvailabilityBurnRateHigh`·`PatchstepMariaDBHostDown`[`up{job="db-mariadb-node"} == 0`, `for: 30s`]·`PatchstepEgressSpike`)·`grafana-dashboard.json` → 사람 diff → 적용·`group_wait: 10s` 확인 → `evidence/P3-observability-slo.txt` ③ `.github/workflows/iac-sec-ci.yml`(apply 없음, Docker Hub 토큰은 Actions Secrets — 사용자 등록) → Actions Green, Argo CD 10.2.2 설치(메모리 85% 초과 시 core) → `k8s/argocd/patchstep-app.yaml`(`Endpoints/mariadb`·`NetworkPolicy/patchstep-egress-db` 관리 제외) → 동기화·`git revert` 롤백 → `evidence/P3-cicd-argocd.txt` ④ `sshd -T`·`sudo -l`·`ufw`·`nc -vz` 차단·`k8s/rbac/rbac-readonly.yaml`·`rbac-remediate.yaml`(`patchstep` ns)·`can-i` → `evidence/P4-security-access.txt` ⑤ AIOps: 사용자 `cp ../lab1/week14-incident/aiops/make-kubeconfig.sh scripts/make-ai-reader-config.sh` → NS 기본값 수정 → `ai-reader` 2h → `can-i` 5종, `aiops/CLAUDE.md`·`aiops/.claude/settings.json`·`scripts/masked-logs.sh`·`scripts/ai-diagnose.sh` → 사람 diff → 드라이런 ⑥ 기록·커밋 → 컷 3(전반) 한 줄 알림.
- 주의: P2 diff 위임(결정 4)은 끝났으므로 P3 초안은 모두 사람 `git diff` 확인을 다시 받는다. Claude 세션은 `kubectl` Secret 생성·조회가 거부됨(Argo CD 초기 admin 비밀번호도 사용자가 별도 터미널에서 처리). kubectl 출력의 사설 IP는 증거 저장 시 마스킹.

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
- P7: 공개 GitHub 최종 push·CI Green 확인 → (사용자 결정 2026-12-12: 학번·이름은 사용자 실행 스크립트로 직접 입력, Claude는 값을 받지 않음) `{{STUDENT_ID}}_{{NAME}}_최종과제.zip` 생성(제외 파일 0건 검사) → 루브릭 대조 `evidence/P7-submission-check.txt` → 사용자 LMS 업로드(마감 2026-12-14 12:00). README 상태 줄 갱신.
- P3 사용자 작업: GitHub Actions Secrets(Docker Hub 토큰) 등록(S5 수동 푸시 전까지), 각 초안 `git diff` 확인, 커밋·push 승인. Argo CD admin 비밀번호는 사용자가 변경 완료(22:33 KST 전달) — 초기 Secret(`argocd-initial-admin-secret`)은 사용자 터미널 조회 결과 NotFound(삭제 확인).
