# 실행 계획 — 패치스텝(Patchstep)
<!-- plan: topic_id=T03-4; decision_sha256=f9ba35b46c3a314095e363cab775970c02699ba4d116cc139ccbd8ea3b881982; version=10; date=2026-12-10 -->

## 0. 요청의 해석
- 과제가 요구하는 것:
  - 서비스 하나와 우선순위 1·2순위·수치 목표·트레이드오프를 정하고 고객·타깃에서 기능·인프라·보안 요구사항을 도출한다(M-05, M-06).
  - 1~7주차 설계 요소 6종(이중화, 부하 분산, 캐시, 네트워크, 모니터링, 보안)을 반영해 모든 인프라 자원을 Terraform으로 생성·`destroy → apply` 재생성하고, `terraform fmt`/`validate`·변수 분리·정적 분석·Policy as Code 또는 파이프라인을 적용한다(M-01~M-04, M-07, W-01, W-02).
  - 부하(p95·RPS·병목), 페일오버, SLI·SLO, 백업·복구(RPO·RTO), 비용(월 비용·사용자당 비용)을 정량 측정하고, 시나리오 카드 2개 이상(S1 또는 S4 포함)을 본인 환경에서 더미 데이터·더미 시크릿으로 재현·대응·Terraform 개선·포스트모템 작성까지 마친다(M-08, M-09, M-15, M-17).
  - AI 자동 실행·자동 승인을 끄고 `terraform apply`는 사람이 `plan` 확인 후 실행하며, `ai-log.md`(실제 AI 오류 2건 이상), `THIRD_PARTY.md`, gitleaks 시크릿 검사·마스킹, 동일한 `docs/REPORT.md`·`docs/REPORT.pdf`를 담아 마감 전 LMS zip으로 제출한다(M-10~M-14, M-16, M-18).
- 사용자가 추가로 요구한 것:
  - U-00-1·U-01-1: 사용자 요청 경로 앞단에 Solid Cloud VM(Nginx)을 두고 CKS 쿠버네티스와 DB VM을 결합한 혼합 구성(경로 H).
  - U-00-2·U-01-2·U-01-3·U-02-1: 게임 서비스 도메인 후보(라운드 03)와 라운드 02 후보를 함께 비교해 최종 채택(패치스텝 T03-4).
  - U-00-3: 최신·표준 기술 비중을 높인 도전 구성(Gateway API, Valkey, Conftest, `TR-20` Argo CD 풀 방식 GitOps, `TR-11` `trivy sbom`).
  - U-00-4·U-00-5: 모든 VM과 쿠버네티스 클러스터를 DKU Solid Cloud 안에만 배치(외부 클라우드 비용 0원).
  - U-02-2: 시나리오 4카드(`S1 + S2 + S4 + S5`) 전부 수행.
  - U-03-1: 채택 주제 T03-4(패치스텝). 사전 컷 없이 전체 범위(CI, Argo CD, SBOM, S1 노드 이중화 `worker_size 1→2` 전후 실측, S1+S2+S4+S5)로 계획하고 AI(Claude)를 적극 활용. 마감 2026-12-14(월) 12:00 유지.
  - U-03-3·U-03-8: 공개 GitHub 저장소(W-04, 첫날 첫 push부터 공개) + Docker Hub 이미지. 첫 커밋 전 `gitleaks` pre-commit과 `.gitignore` 설정, Argo CD는 배포 키 없이 공개 저장소 동기화.
  - U-03-4·U-03-5·U-03-7: 처음부터 빼는 컷 없음. 비상 목록 5개(1. 부록·패널 간소화 → 2. k6 추가 반복·S4 차단 경로 단순화[Terraform `ufw` 유지] → 3. CI 생략 → 4. Argo CD 제외 → 5. S1 노드 이중화 실측 제외)는 사용자가 발동 결정. 워커 메모리 부족 시 Argo CD 경량(`core`) → 다른 구성 축소 → 비상 4번(사용자 발동) 순.
  - U-04-1·U-04-2·U-04-3: 계정 실제 한도 **인스턴스 8 · 8 vCPU · 16 GiB**(기존 실습 인스턴스는 사용자가 이미 모두 삭제 완료해 P0에서 바로 콘솔 `0 Used` 확인) 안에서 증설 요청 없이 처음 워커 1대(6/12) 배포 → S1 워커 급정지 '개선 전' 측정 → Terraform `worker_size 1→2` 제자리 변경 → '개선 후' 측정 → 이후 워커 2대 상시(8/16, 여유 0) 운영. 카드의 '별도 측정 구간(VM 임시 정리→원복)' 절차 폐기.
  - U-04-5: S1(장애)·S4(보안 사고)에 AIOps 진단 단계 추가. Alertmanager 알림 시 본인 PC의 Claude Code 헤드리스(`claude -p`)가 읽기 전용 kubeconfig(W14 `aiops/rbac-readonly.yaml`, `make-kubeconfig.sh`)와 PromQL 조회만으로 요약·원인 후보·조치 제안을 내고, 사람이 명령으로 재확인한 뒤 조치를 승인·실행한다(AI 자동 조치 없음, M-16·M-18). AI 진단 시간·적중 여부를 타임라인(`mark.sh`)에, 틀린 진단은 `ai-log.md`(A6.3)에 기록. 클러스터에 새 워크로드를 올리지 않고(한도 여유 0) 외부 모델 전송 로그·설정은 마스킹한다. 비상 목록(1~5번) 밖 항목이라 빼야 하면 단계 경계 컷 시점(컷 1·2는 항상, 컷 3·4는 사용자가 먼저 빠듯하다고 할 때만, U-05-10·U-06-1)에서 사용자에게 따로 묻는다.
  - U-04-7: S4 목표 '탐지·차단·시크릿 로테이션 총 ≤ 10분'을 유지한다. AI 진단(U-04-5)은 알림 직후 병렬로 돌리고, 1차 차단은 사람이 AI 결과를 기다리지 않고 승인한다. AI 제안은 뒤 조치와 사후 대조에 쓴다. AIOps 단계(U-04-5)는 유지하되, 단계 경계 컷 시점(컷 1·2는 항상, 컷 3·4는 사용자가 먼저 빠듯하다고 할 때만, U-05-10·U-06-1)에서 시간이 모자라면 비상 목록(1~5번, 순서·내용은 그대로)보다 먼저 AIOps 단계를 뺄지 사용자에게 묻는다.
  - U-05-1: 앞단 VM(`edge-nginx`) 설정 반영 경로를 처음부터 하나로 고정한다(`cloudstack_instance`에 `lifecycle { ignore_changes = [user_data] }` + `terraform_data` SSH 반영·검증; 초기 생성·시나리오 변경·P5 재생성 모두 같은 경로). P1에서 `user_data` 방식을 시험해 분기하는 절차와 IP 변동 처리를 없애고, SSH 개인 키 경로는 변수로 받되 커밋하지 않으며 provisioner 사용은 리포트에 트레이드오프로 적는다.
  - U-05-2: egress NetworkPolicy(`patchstep-egress-allow`, `patchstep-egress-db`)를 P3(D-11)에서 시연했다가 되돌리지 않고 S4 대응에서 처음 적용해 egress 차단 실증으로 쓴다. Calico 집행 확인은 P1 1회 시험(임시 정책, 시험 직후 제거)으로만 하며 D-11은 VPN 경계·SSH 하드닝·sudoers·ufw·RBAC 실증으로 좁힌다.
  - U-05-3: S1 AI 진단은 MariaDB VM 소실(`PatchstepMariaDBHostDown`) 1회만 수행한다(시나리오당 1회로 U-04-5 충족). 지속 5xx AI 진단 시험과 별도 빠른 5xx 알림 규칙은 없애고, 파드 삭제 페일오버(< 30초)와 `/fault_injection` 3분 장애 창 비교는 유지한다. 시간 추정은 두지 않고 단계 경계 컷 시점(컷 1·2는 항상, 컷 3·4는 사용자가 먼저 빠듯하다고 할 때만, U-05-10·U-06-1)에서 남은 AIOps 단계를 뺄지 묻는다.
  - U-05-4: P4-상에서 S2를 S1 잔여(파드 장애·Nginx 개선·DB 소실)보다 먼저 수행한다. S2 '개선 전'은 Nginx 캐시·stale이 아직 꺼진 초기 상태에서 재고(Valkey 우회·replicas 고정 유지), '개선 후'에 캐시·Valkey·HPA를 켠 뒤 이어지는 S1 Nginx 비교는 캐시를 켠 상태에서 `stale`·upstream 실패 설정만 끄고 켜서 비교한다.
  - U-05-5: 캐시 엔진 대안 비교에서 Redis 라이선스를 최신 사실(Redis 8, 2025-05부터 AGPLv3 선택을 포함해 다시 오픈소스, `knowledge/tech-radar.md` TR-25)로 바로잡고, Valkey 선택 근거를 BSD-3의 단순함·Redis 명령/클라이언트 호환·U-00-3으로 적는다.
  - U-05-6: 정적 문자열 헤더를 캐시 히트 증거로 쓰지 않고(`W01-07-integrated p33·p35`), Nginx 히트 증거는 `X-Cache-Status`(`$upstream_cache_status`), Valkey 히트 증거는 앱이 만든 값(`/metrics` Valkey hit/miss 카운터 또는 응답 앱 필드)만 쓴다.
  - U-05-8: 실행(과제 저장소) 폴더는 `final-planner` 안이 아니라 상위 폴더 `인프라설계및구축` 바로 아래의 새 폴더로 둔다(폴더 이름 `patchstep` 확정, U-06-2; `../lab1/...` 상대 경로 그대로 유효). 산출물에는 사용자 이름이 든 절대 경로를 쓰지 않으며 상위 폴더의 비밀 파일(이름 미기재)과 **상위 폴더 아래 모든 폴더(`lab1`·`iac-modules`·`w9-iac` 등)의 비밀 패턴 파일(`*.tfvars`·`*.tfstate*`·`*.ovpn`·`*kubeconfig*`·`.env`·키 파일)**을 열지 않는다. 실행 Claude Code의 `.claude/settings.json` `deny` 패턴도 작업 폴더 밖 형제 폴더까지 이 범위를 거부하게 하고 P0에서 확인 시험한다(M-14·M-16).
  - U-05-9: 실제 계획 이행(P0~P7) 시 Claude 한도 병목을 줄이기 위해 Claude Code(메인 오케스트레이터·검증·클라우드 실행·S1/S4 AIOps `claude -p`)가 코드·Terraform·Helm·스크립트·포스트모템·리포트 초안과 웹 검색을 `scripts/agy-draft.py`로 Gemini(`agy -p`, `gemini-4-neon-high`, `run_command` 금지)에 단방향 위임해 약 50:50 비율로 병행한다. **자동은 호출까지다(「호출만 자동」)**: `Bash(python scripts/agy-draft.py *)` 호출만 자동이고, Gemini가 쓴 초안은 **초안을 실행하지 않는 정적 검사 → 사람 `git diff` 확인 → 초안을 실행하는 작업(드라이런·빌드·`plan`·`apply`·배포·k6) → 커밋(`git commit` ask)** 순서로만 진행한다(Claude 게이트는 사람 확인을 대신하지 않음, M-16). Gemini `--out` 대상은 실행기와 훅이 **허용 목록 4조건**(`realpath` 저장소 루트 안, `.git/` 밖, `.gitignore`·비밀 패턴 제외, 하네스·비밀 보호 파일[`.claude/`·`aiops/.claude/`·`.agents/` 아래 전부, 루트·`aiops/` `CLAUDE.md`, `scripts/agy-draft.py`, `scripts/agy-secret-guard.py`, `.gitignore`, `.pre-commit-config.yaml`] 및 `.terraform.lock.hcl`·`.tflint.hcl` 제외)으로 이중 검사해 `git diff`·`git status`로 보이는 추적 가능 파일만 허용하며(U-03-8·M-16), Gemini에 넘기는 로그·evidence도 `masked-logs.sh` 규칙으로 마스킹한다(M-14·M-16). P0에 `.agents/hooks.json`·`scripts/agy-secret-guard.py` 안전장치와 `.agy-calls/` `.gitignore`·제출 제외를 두고, 실패 시 Claude 단독 폴백, `ai-log.md`에 모델별·사람 diff 확인 기록과 교차 검증 오류 사례(M-12·A6.3)를 남긴다.
  - U-05-10: 날짜별·시각별 일정표·작업 시간 추정·날짜 점검점을 삭제하고 프롬프트 직후부터 마감(2026-12-14 12:00) 전까지 P0→P7 순서대로 최대한 빠르게 연속 진행한다. 일정 대신 **단계 경계 컷 시점 4곳**(컷 1·2 항상 정지, 컷 3 전반·3 후반·4 조건부 정지 — U-06-1로 정지 규칙 갱신)과 비상 컷라인을 13절에 명시하며, 실습 인스턴스 삭제가 이미 완료되어 콘솔 `0 Used` 확인은 P0에서 바로 수행한다(`U-03-6`·`U-04-4`·`U-04-6`·`U-05-7` retired).
  - U-06-1: 「컷 1·2만 정지」. **항상 멈추는 컷**은 컷 1(P2 전반 착수 직전)과 컷 2(P3 착수 직전)로, 실행 Claude가 멈추어 현재 시각 대 마감·남은 단계·남은 전체 선택지(AIOps → 비상 1→5 순서, 참고 절감값, 시한 구분)를 보이고 사용자 답을 기다린다. **조건부 컷**인 컷 3 전반·컷 3 후반·컷 4에서는 멈추지 않고 현재 시각 대 마감·남은 단계를 한 줄로 알린 뒤 다음 단계로 진행하되, 사용자가 먼저 시간이 빠듯하다고 말했으면 그 뒤의 컷 3·4에서는 컷 1·2처럼 멈추고 남은 선택지를 묻는다. 컷 3·4가 최종 시한인 항목(S1·S4 AIOps 실행, k6 추가 반복, S4 차단 경로 단순화, 비상 1번)은 컷 1·2에서 미리 정할 수 있으며, 미리 정하지 않았고 멈추지 않는 컷을 지나면 그대로 수행한다. 질문 순서(AIOps → 비상 1~5)와 비상 목록 내용은 그대로다.
  - U-06-2: 서비스·프로젝트 이름을 옛 이름 패치부두(PatchBudu; 라운드 03 후보 카드 T03-4 원래 이름)에서 **패치스텝(Patchstep)**으로 바꾼다. 패치 배포 목적(새 패치가 열릴 때 모든 런처가 게임 진입 전 거치는 첫 단계)에 맞춘 이름이며, 실행 저장소 폴더(`인프라설계및구축/patchstep`, U-05-8 폴더 확정)·네임스페이스(`patchstep`)·Deployment(`patchstep-api`)·NetworkPolicy(`patchstep-egress-allow`, `patchstep-egress-db`)·알림(`PatchstepMariaDBHostDown` 등)·DB/사용자(`patchstep`/`patchstep_app`)·컨테이너 이미지·GitHub 저장소·Helm 릴리스·Argo CD 앱 등 모든 식별자에 적용한다. 기능·구성·시나리오·수치 목표·자원은 바꾸지 않는다.
- 이 계획이 좁히거나 넓히거나 바꾼 것 (사용자 승인 필요):
  1. **워커 노드 급정지 완화 목표 분리 [사용자 승인 필요]**: 기존 카드의 `파드 페일오버 < 30초`는 단일 파드 삭제·`/fault_injection` 기준으로 두고, 워커 VM 급정지는 **`완화 시간 ≤ 90초`**로 별도 목표를 둔다(근거: `W14-lab p12` 강사 실측 완화 약 57초에 환경 편차 여유 약 1.5배 반영).
  2. **2단계 스택 배치 순서(메모리 경합 방지) [사용자 승인 필요]**: 처음 워커 1대(4 GiB, 6/12) 구간에는 요청 경로 최소 구성(Envoy Gateway·`patchstep-api`·Valkey)만 올려 S1 '개선 전' 노드 급정지를 먼저 측정하고, Terraform `worker_size 1→2` 적용으로 워커 2대(각 4 GiB, 8/16)를 확보한 뒤에 `kube-prometheus-stack`과 `Argo CD`를 설치한다. 2대 구간에서도 메모리가 부족하면 U-03-5 순서(Argo CD `core` → 구성 축소 → 비상 4번 사용자 발동)를 따른다.
  3. **비상 5번(S1 노드 이중화 실측 제외) 유효 시점 [사용자 승인 필요]**: 카드의 별도 측정 구간이 폐기되고 S1 워커 1→2 실측이 P2 전반으로 앞당겨지므로, 비상 5번은 **컷 시점 1(P2 전반 착수 직전)에 발동할 때만 절감 가능**하다(발동 시 P1 초기 `worker_size = 1` 배포 뒤 급정지 전후 측정 없이 바로 `worker_size` 1→2를 적용해 2대 상시로 전환하고 파드 페일오버·Nginx `upstream`/`stale`·PC 5분 복구는 유지). 5번은 가장 나중까지 지키는 항목(U-03-7)이므로 컷 1에서도 AIOps와 비상 1~4번을 미리 정해 5번을 지킬 수 있는지 먼저 선택지로 보인다.
  4. **S1 측정용 upstream 구성 분리 및 Envoy `externalTrafficPolicy: Cluster` 고정 [사용자 승인 필요]**: 상시 운영은 `scripts/sync-endpoints.sh --mode=workers`로 `edge-nginx` upstream을 워커 노드(`worker-1:30080`, `worker-2:30080`)에 연결해 4-1 구성도와 1:1 일치시킨다. S1 워커 급정지 전후 측정 구간에만 `W14-lab p10` 방식대로 `--mode=s1-pin <control-1>`로 정지하지 않을 단일 노드(`control-1:30080`)만 고정해 Nginx passive health check 오염 없이 전후 동일 경로로 측정한 뒤 `--mode=workers`로 복원한다. 이를 위해 `EnvoyProxy` CRD에 `externalTrafficPolicy: Cluster`를 고정하며, CKS/Calico에서 불가하면 생존 워커(`worker-1:30080`) 단일 고정 대안을 쓴다(18절).
  5. **앞단 VM(`edge-nginx`) 설정 반영 단일 경로 확정(U-05-1)**: `module.edge_nginx.cloudstack_instance.vm`은 최소 부트스트랩(`user_data`로 SSH·`nginx`·`ufw`·`node_exporter` 설치)만 맡고 **`lifecycle { ignore_changes = [user_data] }`**를 두며, 시나리오 변수(`upstream`·`cache`·`stale`·`egress_lockdown`·`security_patch`)로 렌더링한 Nginx·`ufw`·보안 패치 설정은 **`terraform_data.edge_config_apply`**가 SSH로 반영·검증한다(초기 생성 P1·시나리오 변경·P5 최종 재생성 모두 동일 경로). SSH 개인 키 경로는 커밋하지 않는 변수(`var.ssh_private_key_path`)로 받고, `terraform_data` provisioner 사용의 장단점은 리포트 트레이드오프에 적는다. 이로써 S4 1차 차단(≤ 100초 < 3분)과 S5 VM 패치(≤ 1분 병렬)가 무중단·`EDGE_IP` 불변으로 단축된다.
  6. **P4-상 S2 선행 및 S1 `stale` 단독 토글 순서 확정(U-05-4)**: `W05-lab p33~p34`에 따라 `proxy_cache_use_stale`은 `proxy_cache` 존이 활성·워밍된 상태에서만 동작한다. P4-상에서 **S2를 S1 잔여보다 먼저** 수행해 캐시·`stale`이 아직 꺼진 초기 상태에서 S2 '개선 전' 병목을 잰 뒤(Valkey 우회·replicas 2 고정) S2 '개선 후'로 `cache_enabled=true`·Valkey·HPA를 켠다. 이어지는 S1 Nginx 비교는 캐시를 켠 상태에서 `stale_enabled`(`false → true`)와 `upstream` 실패 설정(`3/30s → 1/5s`)만 바꿔 같은 3분(180초) 장애 창으로 비교하므로 캐시를 껐다 켜는 되돌림 단계가 없다.
  7. **최종 제출 코드 전체 `destroy → apply` 재생성 시험을 S5 뒤 P5로 이동 [사용자 승인 필요]**: D-04를 앱이 없는 P1이 아니라 S5까지 모든 변경이 반영된 최종 제출 코드(8/16, `worker_size=2`, `egress_lockdown=true`, `security_patch_enabled=true` 포함)의 P5 전체 `destroy → apply`(`terraform_data.edge_config_apply` 동일 경로 반영 포함) + `bootstrap-cluster.sh` + `sync-endpoints.sh --mode=workers --with-db-egress`(새 DB IP로 `Endpoints/mariadb`·`NetworkPolicy/patchstep-egress-db`·`ufw` 3306 일괄 갱신) + Argo CD 앱 자동 복구로 옮긴다.
  8. **S1·S4 AIOps 진단(`claude -p`) 세부 운영·알림 규칙·시간 상한·증거 보존 (S4 병렬·총 ≤ 10분은 U-04-7, S1 DB 소실 1회는 U-05-3; 아래 세부 운영 선택은 [사용자 승인 필요])**: **사용자 결정(U-04-7·U-05-3)**에 따라 S4는 총 ≤ 10분 목표를 유지하고 알림 직후 AI 진단을 병렬 실행하되 1차 차단은 AI 대기 없이 사람이 승인·집행하며(`W14-theory p3·p27`), S1 AI 진단은 MariaDB VM 소실 1회만 수행한다. **계획 선택 [사용자 승인 필요]**: ① 호출·마스킹·호출 상한: Alertmanager Firing 확인 후 사람이 본인 PC에서 `scripts/ai-diagnose.sh`로 `claude -p`를 호출하고(클라우드→VPN 역방향 웹훅 미사용), 진단용 `aiops/.claude/settings.json`은 `Bash(kubectl logs *)`를 `deny`·마스킹 래퍼 `scripts/masked-logs.sh`만 `allow`하며 권한 우회 옵션을 금지한다(시나리오당 최대 2회·`--max-turns 8`). ② S1 DB 소실 알림·시간 상한·런북 대체 경로: DB 소실은 **`PatchstepMariaDBHostDown`**(`up{job="db-mariadb-node"} == 0`, `for: 30s`, 캐시·stale과 무관하게 `T0` 뒤 약 1.2~1.5분 감지)으로 AI 진단을 호출한다. S4는 **알림 뒤 3분(1차 차단 완료 시점)**을 넘기거나 Claude 사용 한도에 걸리면 AI 대기를 중단하고 사람 런북 절차로 즉시 시크릿 로테이션을 진행하며, AI 제안은 사후 대조에만 쓴다. S1 DB 소실도 `Endpoints/mariadb` 즉시 갱신으로 Argo CD 폴링(약 3분)을 없애 감지(약 1.5분) + AI 진단(≤ 2분 상한) + 재확인·`plan` 확인(약 1.5분) + `apply`·`restore.sh`(약 2분) + `sync`·검증(약 0.5분) = **약 7.5분(여유 2.5분)**으로 RTO ≤ 10분 이내에 수용하되, **알림 뒤 2분**을 넘기거나 사용 한도에 걸리면 대기를 중단하고 사람 런북으로 즉시 `apply`·`restore.sh`를 진행한다. 또한 알림 미발화로 인한 무한 대기를 막기 위해 **`T0` 뒤 2.5분** 안에 알림이 없으면 AI 대기를 생략하고 즉시 런북으로 진행하며 타임라인에 `알림 미발화`를 기록한다. ③ S4 증거 보존 선행(`W14-theory p7`): 1차 차단 전에 앞단 VM 로그(`/var/log/ufw.log`·`/var/log/nginx/`)와 `patchstep` 파드 로그(마스킹)·이벤트·파드 정의를 본인 PC(`evidence/s4-preserved/`)로 먼저 저장한다.
  9. **일정표 삭제·단계 경계 컷 시점 4곳 배치 및 컷 1·2 정지 / 컷 3·4 조건부 정지 보고 절차 (일정 삭제·컷 시점 전환은 U-05-10, 컷 1·2만 정지·컷 3·4 조건부 정지 변경은 U-06-1; 컷별 전체 선택지 배치·절감 시한 표시·한 줄 알림 보고 형식은 [사용자 승인 필요])**: 날짜·시각별 일정표, 시간 추정·누적·비압축 시간, 날짜·시각 점검점(A·B·C)을 삭제하고 프롬프트 직후부터 마감(2026-12-14 12:00) 전까지 P0→P7 순서대로 최대한 빠르게 연속 진행한다. 대신 13절에 **단계 경계 컷 시점 4곳**(컷 1: P2 전반 착수 직전 / 컷 2: P3 착수 직전 / 컷 3 전반: P4-상 착수 직전·컷 3 후반: P4-하 S4 착수 직전 / 컷 4: P6 선택 부록 착수 직전)을 두되, **항상 멈추는 컷(컷 1·컷 2)**에서는 실행 Claude가 멈추어 현재 시각 대 마감·남은 단계·남은 전체 선택지(사용자 순서 `AIOps(남은 S1·S4) → 비상 1→2→3→4→5`, '이 컷이 지나면 절감 불가'/'지금 미리 정해도 뒤에서 절감' 구분, 결정·요구에 이미 있는 참고 절감값)를 보고한 뒤 사용자 답을 기다린다. **조건부 컷(컷 3 전반·컷 3 후반·컷 4)**에서는 멈추지 않고 현재 시각 대 마감·남은 단계를 한 줄로 알린 뒤 다음 단계로 진행하며, 사용자가 먼저 시간이 빠듯하다고 말한 경우에만 그 뒤의 컷 3·4에서 컷 1·2처럼 멈추고 남은 선택지를 묻는다(컷 3·4가 최종 시한인 항목은 컷 1·2에서 미리 정하지 않았고 멈추지 않는 컷을 지나면 그대로 수행; 새 일정이나 단계별 시간 추정은 만들지 않음).
  10. **S4 모의 수신 대상 대안 및 Argo CD `core`/제외 시 대체 목표 [사용자 승인 필요]**: S4 비정상 송신 수신 대상은 본인 PC(VPN) 로컬 더미 포트를 기본으로 하되, P1에서 클라우드→VPN 도달이 막히면 한도 여유 0(U-04-2)상 임시 VM을 만들 수 없으므로 **기존 `db-mariadb` VM의 비사용 더미 포트(TCP 19999)** 또는 **`mock-sink` 네임스페이스 파드**를 대안으로 쓴다. 또한 Argo CD `core` 전환 또는 비상 4번(제외) 시 S4·S5 동기화 목표(5분/7분)와 UI 감사 증거를 `argocd login --core` CLI·Git 커밋 이력 또는 수동 `helm upgrade` 롤링 시간(≤ 3분/5분)·`helm history` 출력으로 대체한다.
  11. **서비스·프로젝트 이름 및 식별자 일괄 변경 (U-06-2, 확인용)**: 사용자 결정(U-06-2)에 따라 서비스 이름과 모든 식별자·실행 저장소 폴더(`인프라설계및구축/patchstep`, U-05-8 폴더 확정)를 **패치스텝(Patchstep)** 계열(`patchstep`, `patchstep-api`, `patchstep-egress-allow`/`patchstep-egress-db`, `PatchstepMariaDBHostDown`, DB `patchstep`/`patchstep_app`, 컨테이너 이미지·GitHub 저장소 등)로 통일한다. 기능·구성·시나리오·수치 목표·자원 예산은 변경하지 않는다.

## 1. 목표
DKU Solid Cloud 위에서 VM과 쿠버네티스를 결합한 혼합 구성(경로 H: 앞단 Nginx 엣지 캐시·stale 폴백 VM + CKS 클러스터 + MariaDB 매니페스트 원장 VM)으로 게임 런처 배포 게이트웨이 **패치스텝(Patchstep)**을 Terraform 코드로 구축·재생성한다. 처음 배포(6 vCPU / 12 GiB, 워커 1대)에서 워커 급정지 '개선 전' 중단을 잰 뒤 S1의 Terraform 변경(`worker_size` 1→2 제자리 확장)으로 워커 2대 상시(8 vCPU / 16 GiB, 계정 한도 이내)로 전환해 가용성 SLO ≥ 99.5%, 파드 페일오버 < 30초, 워커 급정지 완화 ≤ 90초, DB 복구 RPO ≤ 5분 / RTO ≤ 10분, 대형 패치 오픈 피크 480 RPS에서 p95 < 250 ms·에러율 < 0.5%·이중 캐시 히트율 ≥ 92%, S4 비정상 외부 통신 탐지·차단·로테이션 ≤ 10분, S5 SBOM 역추적 ≤ 30초·긴급 취약점 패치 ≤ 15분(Critical CVE 0건) 및 월·사용자당 비용을 정량 증명하며, S1(장애)·S2(성장)·S4(보안 사고)·S5(긴급 취약점) 4개 시나리오의 타임라인·Terraform diff·전후 수치·포스트모템을 완성한다.

## 2. 완료 조건 (done_when)
증거 파일은 저장소의 `evidence/` 아래에 두고, 표의 '증거 위치'에 그 경로를 쓴다.

| ID | 관찰 가능한 결과 (claim) | 증명 방법 (support) | 증거 위치 | 루브릭 |
|---|---|---|---|---|
| D-01 | P0에서 실행 폴더(상위 폴더 `인프라설계및구축` 아래 `patchstep`, U-05-8·U-06-2) 생성·Solid Cloud 콘솔 사용량 **`0 Used`** 및 계정 한도(인스턴스 8·8 vCPU·16 GiB)·도구 버전·`gitleaks` pre-commit·`.claude/settings.json`의 작업 폴더 밖 형제 폴더 비밀 패턴 파일 읽기 거부 시험(파일 미열람, U-05-8)·`scripts/agy-draft.py`와 `.agents/hooks.json`+`scripts/agy-secret-guard.py`의 `--out` 허용 목록 거부 시험(`.git/hooks/pre-commit`, 저장소 밖 경로, `.gitignore`/비밀 패턴 경로, 보호 파일) 및 소규모 문서 초안 호출(출력 `--out` 목록 사람 `git diff` 확인, U-05-9)·공개 GitHub 첫 push가 기록되고, P1에서 단일 경로 확인(앞단 VM 변수 1개 변경 시 `plan` 인스턴스 변경 0건·`terraform_data.edge_config_apply`만 교체·`nginx -T`·`ufw status` 반영·소요 ≤ 30초, U-05-1)과 Calico 1회 집행 시험(임시 정책 직후 제거, U-05-2)이 기록된다 | P0 콘솔 `0 Used`·한도 캡처, 도구 `--version` 출력, 테스트 시크릿 커밋 차단, 형제 폴더 비밀 패턴 파일 `deny` 거부 로그, `agy-draft.py`·`agy-secret-guard.py` `--out` 거부 시험(`.git/hooks/pre-commit`·저장소 밖·`.gitignore`/비밀 패턴·보호 파일)·소규모 문서 초안 호출 및 사람 `git diff` 확인 로그, `terraform plan`(인스턴스 변경 0건) 및 apply 전후 `uptime`·`nginx -T`·`ufw status`·소요 시간 비교 출력(사람 확인) | `evidence/P0-preflight.txt` | A5.4, A6.1 |
| D-02 | 타깃(등록 런처 50,000명·DAU 14,000명), 피크 480 RPS·연간 11.9 GB 산정식, 우선순위·트레이드오프, 8개 되돌리기 비싼 대안 비교, 전 구성요소 SPOF 분석이 리포트 초안에 반영된다 | `docs/REPORT.md` 1~2장 검증 체크리스트 통과 및 수식 검산 로그 | `evidence/P1-design-check.txt` | A1.1, A1.2, A1.3, A2.5, A7.1 |
| D-03 | Terraform 코드가 `terraform fmt -check`, `terraform validate`, `tflint`, `trivy config`(0.76.1 고정, Critical/High 미조치 0건 또는 사유 기록), Conftest Rego 3규칙 정상 통과 및 의도적 위반 plan 100% 차단을 달성한다 | 각 도구 종료 코드 0 출력, 위반 테스트 plan에 대한 `conftest test` 실패(차단) 캡처 | `evidence/P1-iac-gates.txt` | A3.3, A5.2, A5.3 |
| D-04 | S5까지 모든 변경이 반영된 최종 제출 코드(`worker_size=2`, `cache`/`stale`/`egress_lockdown`/`security_patch` 최종값)로 전체 `terraform destroy` → 콘솔 0 확인 → 사람 `plan` 승인 후 `terraform apply`(`terraform_data.edge_config_apply` 동일 경로 반영 포함) → `bootstrap-cluster.sh`·`sync-endpoints.sh --mode=workers --with-db-egress`(새 DB IP로 `Endpoints/mariadb`·`NetworkPolicy/patchstep-egress-db`·`ufw` 3306 일괄 갱신)·Argo CD 앱 복구·DB `restore.sh`만으로 앞단 Nginx 경유 `curl /healthz`·`/api/v1/manifest` 200이 복구되고 총 소요 시간(Argo CD 동기화 포함)이 기록된다 | `destroy`/`apply` 로그, 콘솔 0 캡처, `Endpoints/mariadb`·`NetworkPolicy/patchstep-egress-db` 새 IP 반영 확인, Argo CD Synced·Healthy, UTC 시작·종료 시각 차이, `curl -i http://<EDGE_IP>/healthz`·`/api/v1/manifest` 200 출력 | `evidence/P5-full-recreate.txt` | A3.1, A3.2 |
| D-05 | 앞단 Nginx VM → Envoy Gateway NodePort(`30080`, `externalTrafficPolicy: Cluster`) → `patchstep-api` → `valkey` → `Service/mariadb` → MariaDB VM 전체 경로에서 `/api/v1/manifest`·`/api/v1/worlds`·`/healthz`·`/metrics`가 200을 반환하고 모든 리소스·오브젝트 이름이 도식 4종과 1:1 일치한다 | `curl` Nginx 응답 헤더(`X-Cache-Status`, `$upstream_cache_status`) 및 앱 `/metrics` Valkey hit/miss 카운터(또는 응답 앱 필드, `W01-07-integrated p33·p35`, U-05-6), `terraform state list`, `kubectl get all -A` 대조표 | `evidence/P2-service-verify.txt` | A2.1, A3.1 |
| D-06 | S1 워커 노드 급정지 시험(캐시·stale OFF, 전후 동일 경로 `sync-endpoints.sh --mode=s1-pin <control-1>`으로 정지 노드 제외 고정 후 `--mode=workers` 복원)에서 `worker_size` 1→2(`.tf` 코드 커밋·in-place apply) 전 전체 중단 대비 후 완화 시간 ≤ 90초 및 `curl` `000` 건수 감소가 입증되고 5분 축출 전 VM 복구가 완료된다 | `terraform plan` `~ update in-place` diff, `upstream.conf` 전후 대조, `kubectl get pods -o wide`·`get pdb`, 전후 `timeline.csv`·`curl.log` 대조 | `evidence/S1-node-failover.txt` | A2.2, A4.2, A8.1, A8.2, A8.3 |
| D-07 | S1 파드 장애 페일오버 < 30초, S2 완료 후 캐시 ON 상태에서 동일 3분(180초) 장애 창의 Terraform Nginx `upstream`·`stale` 변경(워밍 후 `X-Cache-Status: STALE` 확인, U-05-4) 전후 실패 건수·실패율 감소, 본인 PC 오프사이트 `backup.sh` 15→5분 단축 전후 RPO ≤ 5분, MariaDB VM 소실(`PatchstepMariaDBHostDown`) 1회 본인 PC `claude -p` AI 진단(U-05-3; 알림 뒤 2분 상한·`T0+2.5분` 알림 미발화 시 런북 대체·`알림 미발화` 기록, 소요 시간·적중 기록·사람 재확인) + `destroy→apply`+`restore.sh`+`Endpoints/mariadb` 갱신 RTO ≤ 10분(감지·AI·재확인·`plan` 확인·복원·`sync` 전체 합산) 및 `sha256sum`·행 수·해시 일치가 입증된다 | `mark.sh` 타임라인(알림·AI 진단 시각·적중 포함), 동일 3분 장애 창 Nginx diff·`nginx -T`·`curl` 전후 실패 건수/비율 로그, `~/dr-backup/*.meta`·`T0`·`T1` RPO/RTO 구간별 합산 출력, `restore.sh` 검증 통과 로그 | `evidence/S1-db-rpo-rto.txt` | A2.2, A4.2, A4.4, A6.2, A8.1, A8.2, A8.3 |
| D-08 | `kube-prometheus-stack`·`node_exporter`·SLO 기록 규칙(`sre:sli_availability:ratio_rate5m` 등)·S1 DB 소실 알림(`PatchstepMariaDBHostDown`, U-05-3)·S4 송신 급증 알림(`PatchstepEgressSpike`)이 동작해 가용성 SLO ≥ 99.5% 달성 여부와 Alertmanager Firing 상태·감지 지연이 확인된다 | Prometheus PromQL 쿼리 결과, Alertmanager Firing 및 감지 지연 캡처, Grafana SLO 대시보드 마스킹 캡처 | `evidence/P3-observability-slo.txt` | A4.3, A8.2 |
| D-09 | 공개 GitHub push 시 GitHub Actions CI(`fmt`·`validate`·`tflint`·`trivy`·`conftest`·`gitleaks`)가 자동 통과하고, `TR-20` Argo CD가 배포 키 없이 공개 저장소를 풀 폴링으로 동기화하며 `git revert` 롤백이 클러스터에 반영된다(비상 3·4번/core 시 대체 기준 충족) | GitHub Actions Green 실행 캡처, `argocd app get`/`kubectl get app -n argocd` Synced·Healthy 및 리비전 이력 캡처 | `evidence/P3-cicd-argocd.txt` | A2.1, A5.3 |
| D-10 | S2 k6 단계 부하에서 개선 전(초기 캐시·stale OFF 그대로, Valkey 우회·replicas 2 고정, U-05-4) DB 직접 조회 병목을 확인한 뒤 Terraform Nginx 캐시 활성화 + Valkey + HPA 적용 후 피크 480 RPS에서 p95 < 250 ms, 에러율 < 0.5%, 이중 캐시 히트율 ≥ 92% 및 요청 1,000건당 비용 감소가 기록된다 | k6 전후 요약(thresholds 통과), Nginx `X-Cache-Status`·앱 `/metrics` Valkey hit/miss 히트율 통계(U-05-6), `kubectl get hpa` 확장 로그, 전후 비교표 | `evidence/S2-load-cache.txt` | A2.3, A4.1, A8.1, A8.2, A8.3 |
| D-11 | VPN 경계 제한, SSH 키 하드닝(`PasswordAuthentication no`, `PermitRootLogin no`), 최소 권한 sudoers, DB VM `ufw` 워커 IP만 3306 허용, 앞단 VM `ufw`, K8s 읽기/조치 RBAC 분리가 실증된다(Calico 집행 여부는 P1 1회 임시 시험으로 확인, egress NetworkPolicy 본 적용·실증은 S4 D-12에서 처음 수행, U-05-2) | `sshd -T`, `sudo -l`, `ufw status verbose`, `kubectl auth can-i`, 비허용 출처 접속 차단(`nc`/`curl` 타임아웃) 로그 | `evidence/P4-security-access.txt` | A2.4, A5.1 |
| D-12 | S4 모의 외부 송신·더미 시크릿 유출 주입 후 탐지(≤ 2분) → 차단 전 증거 보존(앞단 VM `ufw.log`·nginx 로그·파드 로그/이벤트/정의 PC 저장, `W14-theory p7`) → 알림 직후 본인 PC `claude -p` AI 진단 병렬 실행(마스킹 래퍼 경유·알림 뒤 3분 상한·초과/사용 한도 시 런북 대체·적중/시간 기록·사람 재확인)과 동시에 AI 대기 없이 Calico NetworkPolicy(`patchstep-egress-allow`·`patchstep-egress-db` 최초 적용·실증, U-05-2; 미집행 시 워커 `iptables`) + Terraform 앞단 VM `ufw default deny outgoing` 1차 차단(≤ 3분, `terraform_data.edge_config_apply` SSH ≤ 30초·총 ≤ 100초, `ufw status` 실제 반영 확인·Argo CD·apt 경로 보존, U-05-1) → AI 제안 대조(또는 런북) 후 더미 Secret 로테이션·Argo CD 재배포(≤ 5분)까지 총 ≤ 10분 내에 완료되고 차단 후 모의 수신 0건이 확인된다 | Prometheus 송신 급증 알림·사전 보존 증거(`evidence/s4-preserved/`)·모의 수신 로그 전후, AI 진단 마스킹 출력·적중 기록, Terraform diff·`ufw status`·`kubectl get netpol -n patchstep`, `timeline-s4.csv`, 차단 후 송신 실패 로그 | `evidence/S4-egress-rotation.txt` | A5.1, A6.2, A8.1, A8.2, A8.3 |
| D-13 | S5 테스트용 취약 이미지·Nginx 구버전 노출 상태에서 `trivy sbom`(CycloneDX) 역추적 ≤ 30초 및 `aquasec/trivy:0.76.1` 스캔 후 패치 이미지 커밋 SHA 재배포(Argo CD 풀 동기화)와 Terraform 앞단 VM 보안 패치(`server_tokens off`·보안 패키지 고정, `terraform_data.edge_config_apply` ≤ 1분 병렬·`nginx -T` 실제 반영 확인, U-05-1) `apply`가 총 ≤ 15분 내에 끝나고 조치 후 컨테이너·VM 양쪽 Critical CVE 0건이 확인된다 | CycloneDX JSON 및 역추적 소요 시간, Trivy 0.76.1 전후 스캔 결과(컨테이너 `image` + VM `dpkg/status` `rootfs`), `curl -I` 버전 헤더 비노출, `timeline-s5.csv` | `evidence/S5-sbom-patch.txt` | A5.2, A7.1, A8.1, A8.2, A8.3 |
| D-14 | S1·S2·S4·S5 4개 시나리오의 분 단위 UTC 타임라인(`mark.sh`, S1·S4 AI 진단 시각·적중 여부 포함)과 `TEMPLATE.md` 기반 비난 없는 포스트모템 4편(5 Whys, 트리거·잠재 요인·증폭 요인, 재발 방지표)이 작성된다 | `scenarios/S1..S5/` 4편 완비 확인, 타임라인 시각과 본문 수치 대조 로그 | `evidence/P5-postmortems-check.txt` | A8.2, A8.4 |
| D-15 | TR-38 FinOps 공개 단가표 환산으로 초기(6/12)·상시(8/16) 월 비용, 등록 계정·DAU 기준 사용자당 월 비용, 요청 1,000건당 비용과 10배·100배 규모 확장 시 아키텍처 변경점·위험 분석이 완성된다 | 단가표 출처·계산식 검증 로그, `docs/REPORT.md` 7장 비용·확장 표 확인 | `evidence/P6-finops-scale.txt` | A7.1, A7.2, A7.3 |
| D-16 | AI 하네스 4요소(개발용·진단용 `CLAUDE.md`, `.claude/settings.json` 자동 승인·`git commit` ask·작업 및 상위/형제 폴더 비밀 패턴 파일[U-05-8]·`kubectl logs` 원문 deny 및 `masked-logs.sh`·`python scripts/agy-draft.py *` 호출만 allow, Gemini 위임용 `agy-draft.py`+`.agents/hooks.json`+`scripts/agy-secret-guard.py`[`run_command`·상위/형제 폴더 비밀·`--out` 허용 목록(저장소 루트 안·`.git/` 밖·`.gitignore`/비밀 패턴 제외·보호 파일 및 `.terraform.lock.hcl`/`.tflint.hcl` 제외) 이중 검사, 입력 마스킹, 미실행 정적 검사→사람 `git diff` 확인→실행→커밋 순서, U-05-9], 읽기 전용 kubeconfig `ai-reader`, 사람 승인)와 S1·S4 `claude -p` 헤드리스 진단이 적용되고 `ai-log.md`에 단계별 사용 모델(`Gemini`/`Claude`)·맡긴 일·확인한 방법(사람 `git diff` 확인 포함)·검증/진단에서 실제 적발된 AI 오류 사례(Gemini 초안에서 Claude 게이트로 적발된 오류 포함) 2건 이상이 기록된다 | `settings.json`(형제 폴더 비밀 패턴 파일 거부 포함)·`agy-draft.py`·`agy-secret-guard.py` `--out` 허용 목록 거부(`.git/hooks/pre-commit`·저장소 밖·`.gitignore`/비밀 패턴·보호 파일)·Gemini/AIOps 마스킹 시험 로그, `kubectl auth can-i` 읽기 전용 확인, `ai-log.md` 모델별·사람 `git diff` 확인('확인한 방법')·오류 2건 이상 검토 기록 | `evidence/P6-ai-harness.txt` | A6.1, A6.2, A6.3 |
| D-17 | 공개 GitHub 저장소 전체 커밋 이력과 제출 디렉터리에서 `gitleaks detect` 0건, 모든 캡처의 IP·키·계정 마스킹 확인, `THIRD_PARTY.md`에 전 오픈소스 이름·버전·라이선스·출처 및 GPL/AGPL 조건 검토가 완료된다 | `gitleaks detect --log-opts="--all"` 종료 코드 0 출력, 캡처 마스킹 체크리스트, `THIRD_PARTY.md` 검증 로그 | `evidence/P6-secrets-license.txt` | A5.4 |
| D-18 | `docs/REPORT.md`와 `docs/REPORT.pdf`의 내용이 동일하고(본문 10~30쪽), `README.md`에 공개 GitHub 주소가 기재되며, LMS 제출용 `{{STUDENT_ID}}_{{NAME}}_최종과제.zip`에 제외 목록(`.terraform/`, `*.tfstate`, 실제 tfvars, `.env`, 키 파일, `.agy-calls/`, `node_modules`)이 하나도 없다 | PDF 쪽수·목차 대조 로그, `unzip -l` 검사 결과(제외 파일 0건), 공개 GitHub 접근 확인 | `evidence/P7-submission-check.txt` | A1.1, A2.1, A3.2, A5.4 |

## 3. 서비스·요구사항
- 고객·타깃: 가상 PC 온라인 게임 스튜디오의 등록 런처 계정 50,000명(일일 런처 실행 DAU 14,000명, 라이브 배포 엔지니어 25명). 정기 점검 종료 및 대형 확장팩 오픈 직후 수만 개 런처가 동시에 최신 패치 버전·에셋 SHA-256 체크섬 목록·월드 서버 20개의 가동 상태를 조회한다(M-15 준수: 실제 게임사·개인정보·대용량 바이너리 없이 더미 패치 메타와 더미 SHA-256 해시 목록만 사용).
- 문제: 정기 점검 종료 직후 패치 매니페스트·서버 상태 게이트웨이가 장애나 폭주로 멈추면 전체 이용자가 게임에 접속할 수 없고, VPN 폐쇄 환경에서 긴급 취약점 패치(S5)나 침해 대응(S4)·배포 롤백이 필요할 때 수동 배포는 복구 지연과 변경 이력 누락을 낳는다.
- 기능(MVP / 확장):
  - MVP: `GET /api/v1/manifest`(최신 패치 버전·더미 SHA-256 체크섬 목록), `GET /api/v1/worlds`(월드 서버 20개 상태), `POST /api/v1/manifest`(배포 엔지니어용 매니페스트 갱신·MariaDB 원장 기록·Valkey 무효화), `GET /healthz`(Readiness/Liveness), `GET /metrics`(Prometheus 커스텀 SLI·캐시 히트 지표), `POST /fault_injection`(S1 장애 주입 엔드포인트).
  - 확장: 앞단 Nginx `proxy_cache_use_stale` 장애 폴백, `TR-20` Argo CD 풀 방식 GitOps 선언적 롤링·`git revert` 롤백, `TR-11` `trivy sbom`(CycloneDX) 공급망 인벤토리 역추적.
- 우선순위: 1순위 = 가용성(패치 오픈·야간 장애 시 런처 접속 관문 무중단 유지 및 빠른 페일오버·복구), 2순위 = 보안·규제(패치 매니페스트 무결성 보호, 비정상 외부 통신 차단, 긴급 취약점 GitOps 선언적 패치·감사 추적)
- 트레이드오프:
  - 얻는 것: S1 Terraform 변경(`worker_size` 1→2)으로 워커 노드 SPOF를 제거하고 `topologySpreadConstraints`·PDB·Nginx `proxy_cache_use_stale` 폴백·본인 PC 5분 주기 오프사이트 백업으로 다층 가용성을 확보한다. 또한 `TR-20`(Argo CD 풀 GitOps)·`TR-11`(`trivy sbom`)·Calico/ufw 이중 egress 차단으로 VPN 내부 보안·공급망 감사 추적을 완성한다.
  - 양보한 것: 앞단 Nginx 캐시(TTL 15초)와 Valkey 캐시(TTL 30초)를 둬 신규 패치 메타 반영에 최대 15~30초의 최종 일관성 지연을 허용한다. 또한 계정 실제 한도(8 vCPU / 16 GiB, 여유 0) 안에서 워커 2대를 상시 운영하기 위해 CKS 컨트롤 노드 1대·앞단 Nginx VM 1대·MariaDB VM 1대는 상시 SPOF로 남으며, 이는 `stale` 폴백·오프사이트 백업·Terraform 재생성으로 보완한다.
- 수치 목표 (측정 전 목표치이며, 실측값은 실행 단계에서 `evidence/`에 기록한다):

| SLI·지표 | 목표 | 측정 도구·방법 | 산정 근거 |
|---|---|---|---|
| 서비스 가용성 SLO | ≥ 99.5% (실습 SLO; 장기 상용 목표 99.9%) | Prometheus `sre:sli_availability:ratio_rate5m` (W13 `slo-rules.yaml` 확장) | 실습 SLO 99.5% = 월 허용 중단 약 3.6시간(`720h × 0.005`), 장기 99.9% = 약 43.2분(W03-theory, W13-theory) |
| 피크 처리량(RPS) 및 p95 지연 | 480 RPS에서 p95 < 250 ms, 에러율 < 0.5% | k6 단계 부하 및 `thresholds` (`k6-job.yaml`, W13-lab) | 피크 동시 2,000명 × 0.2 req/s × 안전계수 1.2 = 480 RPS(W05-theory 안전계수 1.2~1.5) |
| 이중 캐시 히트율 | ≥ 92% (Nginx L1 + Valkey L2 합산) | Nginx `X-Cache-Status` 로그 집계 + 앱 `/metrics` Valkey hit/miss 비율 | 매니페스트·월드 상태는 읽기 편중(98%+); 92% 이상 히트 시 원본 DB 통과 ≤ 38.4 RPS |
| 파드 페일오버 시간 | < 30초 | `kubectl delete pod`·`/fault_injection` 주입 + 1초 주기 `curl` + `mark.sh` | replicas 2 + `readinessProbe`(5초 주기) 조합으로 비정상 파드 엔드포인트 제외 시간 반영 |
| 워커 노드 급정지 완화 시간 | ≤ 90초 (개선 전 워커 1대 전체 중단 대비) | 콘솔 Stop Instance + `sync-endpoints.sh --mode=s1-pin <control-1>`(캐시·stale OFF, 정지 노드 제외 동일 경로) 1초 `curl` + `mark.sh` | `W14-lab p10`·`p12` 강사 실측 완화 약 57초(NotReady 이벤트·Endpoint 제거) + 환경 편차 여유 약 1.5배 |
| DB 복구 RPO / RTO | RPO ≤ 5분 / RTO ≤ 10분 | 본인 PC `backup.sh`(15→5분 주기) + `PatchstepMariaDBHostDown`(`up{job="db-mariadb-node"} == 0`, `for: 30s`) 감지 + `claude -p` AI 진단(알림 뒤 2분 상한; `T0+2.5분` 알림 미발화 시 런북 대체) + 사람 재확인·`plan` 확인 + `destroy→apply` + `restore.sh` + `sync-endpoints.sh` 갱신 | RPO는 PC 백업 5분 주기. **RTO 합산**: ① `destroy`(16초)+알림 감지(`for: 30s`+scrape/eval+`group_wait`) **약 1.5분** + ② AI 진단 **≤ 2.0분 상한** + ③ 사람 재확인·`plan` 확인 **약 1.5분** + ④ `apply`(24초)+`restore.sh`(75초, `W14-lab p20`) **약 2.0분** + ⑤ `sync-endpoints.sh`·검증 **약 0.5분** = **합계 약 7.5분**(여유 2.5분 ≤ 10분; 알림 미발화 시 `T0+2.5분` 대체 경로 합계 약 6.0분) |
| S4 비정상 외부 통신 대응 | 탐지·차단·시크릿 로테이션 총 ≤ 10분 (U-04-7 확정) | Prometheus 송신 급증 알림(`PatchstepEgressSpike`) + 차단 전 증거 보존(`W14-theory p7`) + `claude -p` AI 진단(병렬 실행·3분 상한·마스킹 래퍼) + 모의 수신 로그 + `mark.sh` | 탐지 2분 + 증거 보존·Calico/Terraform `ufw` 1차 차단 3분(AI 대기 없이 사람 승인; 단일 `terraform_data` SSH 경로[U-05-1]: 증거 보존 20초 + `plan` 확인·Calico 35초 + `terraform_data` SSH 반영 ≤ 30초 + `ufw` 확인 15초 = **≤ 100초 < 3분**, VM 재생성·IP 변동 없음) + AI 제안 대조(3분 상한 초과·사용 한도 시 런북 대체)·로테이션·Argo CD 동기화 5분 = 10분(비상 4번 시 Helm 롤링 3분 → 총 ≤ 8분; `W14-theory p3·p7·p27`) |
| S5 긴급 취약점 패치 | SBOM 역추적 ≤ 30초, 전체 패치 ≤ 15분, 조치 후 컨테이너·VM Critical CVE 0건 | `trivy sbom` CycloneDX 검색 시간 + `aquasec/trivy:0.76.1` 전후 스캔(이미지·VM `dpkg/status`) + `mark.sh` | 스캔 2분 + 재빌드·푸시 6분 + Argo CD 동기화(약 3분)·VM 패치 `apply`(단일 `terraform_data` SSH 반영 ≤ 1분 병렬, U-05-1) 7분 = 15분(비상 4번 시 Helm 롤링·VM apply 5분 → 총 ≤ 13분) |
| IaC·보안 스캔·시크릿 | Critical/High 미조치 0건, Conftest 위반 차단율 100%, 시크릿 노출 0건 | `tflint`, `trivy config`, `conftest test`, `gitleaks detect` | M-04, W-01, M-14(P-02 −10점 원천 차단) |

- 규모 가정과 산정:
  - 사용자: 등록 런처 계정 50,000명, 일일 런처 실행(DAU) 14,000명, 라이브 배포 엔지니어 25명.
  - 피크 동시 접속·요청률: 정기 점검 종료 직후 등록 계정의 4.0%인 **2,000명 동시 접속**, 런처 1대당 5초 1회 조회(0.2 req/s) → 기준 부하 `2,000 × 0.2 = 400 RPS` × 안전계수 `1.2` = **480 RPS**.
  - 연간 데이터량: **연간 약 11.85 GB(월 약 0.99 GB)** = 패치 매니페스트·체크섬 메타(연 52회 × 2,000건 × 0.5 KB ≈ 0.05 GB) + 월드 20개 1분 주기 상태 이력(`20 × 525,600분 × 150 B` ≈ 1.58 GB) + 런처 조회·감사 로그(일 70,000요청[14,000명 × 5회] × 365일 × 0.4 KB ≈ 10.22 GB).
  - 필요 용량: 이중 캐시 히트율 ≥ 92% 시 원본 통과 부하는 `480 × 0.08 = 38.4 RPS` 이하로 억제된다. 안전계수 1.2~1.5를 적용해도 앞단 Nginx Small(1 vCPU / 2 GiB) + CKS 워커 Medium 2대(4 vCPU / 8 GiB, HPA 2~4 파드) + MariaDB Small(1 vCPU / 2 GiB, 루트 디스크 20 GB)로 피크 부하와 연간 데이터(11.9 GB)를 수용한다.
- 보안 요구사항:
  - 게임 런처가 신뢰하는 패치 매니페스트·SHA-256 체크섬의 변조 및 공급망 침해(S5), 내부 횡적 이동·비정상 외부 송신·시크릿 유출(S4)을 막아야 한다.
  - VPN 대역(`10.8.0.0/24`) 접근 제한, 호스트 방화벽 `ufw` 인/아웃바운드 최소 개방, CKS Calico NetworkPolicy default-deny + egress 허용 목록, SSH 키 인증 하드닝·최소 권한 sudoers, K8s 읽기/조치 RBAC 분리, 멀티스테이지·비루트·커밋 SHA 태그 컨테이너, `trivy sbom` + Trivy 0.76.1 고정 스캔, Conftest PaC, `gitleaks` pre-commit 및 공개 저장소 시크릿 0건을 필수로 적용한다.

## 4. 아키텍처
### 4-1. 구성도
도식의 모든 노드 이름은 7절의 Terraform 리소스 및 쿠버네티스 오브젝트 이름과 1:1로 일치시킨다(A2.1). 상시 운영은 `scripts/sync-endpoints.sh --mode=workers`로 `edge-nginx → worker-1/worker-2:30080`에 연결하고(도식과 1:1 일치), S1 워커 급정지 전후 측정 구간에만 `W14-lab p10` 방식에 따라 `--mode=s1-pin <control-1>`(`EnvoyProxy` `externalTrafficPolicy: Cluster`)로 정지 노드 제외 단일 경로를 고정한 뒤 측정 직후 `--mode=workers`로 복원한다.
```mermaid
flowchart LR
  Client["게임 런처 / 운영자 PC (VPN 10.8.0.0/24)"]
  GH["공개 GitHub 저장소 (Terraform · Helm · GitOps)"]
  DH["Docker Hub (커밋 SHA 이미지)"]
  PCBackup["본인 PC 오프사이트 사본 (~/dr-backup)"]

  subgraph SolidCloud["DKU Solid Cloud · Shared Network (10.0.0.0/16)"]
    EdgeVM["module.edge_nginx.cloudstack_instance.vm\n(edge-nginx, Small 1/2, Nginx L1 캐시·stale·ufw)"]

    subgraph CKS["cloudstack_kubernetes_cluster.patchstep_cks (CKS v1.32.5)"]
      Ctrl["control-1 (Medium 2/4, API·etcd)"]
      subgraph W1["worker-1 (Medium 2/4, role=core-ops)"]
        EG1["Deployment/envoy-patchstep-gw #1\n(Gateway/patchstep-gw, NodePort 30080)"]
        API1["Deployment/patchstep-api #1\n(PDB/patchstep-api-pdb)"]
        Valkey["Deployment/valkey\n(Service/valkey:6379, L2 캐시)"]
        KPS["kube-prometheus-stack\n(Prometheus 30090 · Grafana 30030 · Alertmanager 30093)"]
        Argo["Argo CD (argocd ns, Pull 폴링)"]
      end
      subgraph W2["worker-2 (Medium 2/4, role=workload, S1 1→2 추가)"]
        EG2["Deployment/envoy-patchstep-gw #2\n(NodePort 30080)"]
        API2["Deployment/patchstep-api #2~4\n(HPA/patchstep-api-hpa)"]
        MS["Deployment/metrics-server"]
      end
    end

    DBVM["module.db_mariadb.cloudstack_instance.vm\n(db-mariadb, Small 1/2, MariaDB 원장·ufw 3306)"]
  end

  Client -->|"HTTP 80 (VPN)"| EdgeVM
  EdgeVM -->|"NodePort 30080 (upstream)"| EG1
  EdgeVM -->|"NodePort 30080 (upstream)"| EG2
  EG1 -->|"HTTPRoute/patchstep-route"| API1
  EG2 -->|"HTTPRoute/patchstep-route"| API2
  API1 -->|"TCP 6379 (Cache-Aside)"| Valkey
  API2 -->|"TCP 6379 (Cache-Aside)"| Valkey
  API1 -->|"TCP 3306 (원장 조회·폴백)"| DBVM
  API2 -->|"TCP 3306 (원장 조회·폴백)"| DBVM
  Argo -->|"HTTPS 443 Pull (배포 키 없음)"| GH
  Argo -->|"Reconcile (Helm/K8s)"| API1
  Argo -->|"Reconcile (Helm/K8s)"| API2
  KPS -.->|"Scrape /metrics & node_exporter 9100"| EdgeVM
  KPS -.->|"Scrape 9100"| DBVM
  DBVM -->|"SSH/SCP 5분 주기 backup.sh"| PCBackup
  DH -.->|"Image Pull (커밋 SHA)"| W1
  DH -.->|"Image Pull (커밋 SHA)"| W2
```

### 4-2. 요청 처리 흐름
```mermaid
sequenceDiagram
  autonumber
  participant Launcher as 게임 런처 (VPN)
  participant Edge as edge-nginx VM (L1 캐시 15s)
  participant GW as Gateway/patchstep-gw (Envoy NodePort 30080)
  participant API as Deployment/patchstep-api (replicas 2~4)
  participant Cache as Deployment/valkey (L2 캐시 30s)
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
        API->>DB: SELECT patch_version, sha256_hash FROM patchstep.manifests
        DB-->>API: 원장 행 반환
        API-->>Cache: SETEX manifest:latest 30s (가능 시)
      end
      API-->>GW: 200 OK (cache_source: valkey/db 응답 앱 필드 · /metrics 히트 카운터 갱신)
      GW-->>Edge: 200 OK
      Edge-->>Launcher: 200 OK (X-Cache-Status: MISS/HIT, L1 캐시 저장 15s)
    end
  end
```

### 4-3. 배포 흐름
```mermaid
flowchart LR
  Dev["개발자(diff 확인·승인) + Claude Code (검증·실행)\n+ Gemini agy-draft.py (호출만 자동·초안, U-05-9)"]
  Pre["gitleaks pre-commit + .gitignore"]
  Git["공개 GitHub 저장소 (push)"]
  CI["GitHub Actions CI\n(fmt · validate · tflint · trivy · conftest · gitleaks · sbom)"]
  Plan["본인 PC (VPN)\nterraform plan 출력 확인"]
  Approve["사람 승인 (M-18, 자동 승인 금지 M-16)"]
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

### 4-4. 시나리오 대응 흐름
```mermaid
flowchart TD
  Detect["감지: Prometheus 알림 · Alertmanager · curl 감시 · trivy sbom · mark.sh 감지"]
  Branch{"시나리오 유형 분기"}

  S1["S1 장애\n1) worker_size 1→2 (.tf 커밋·in-place apply, s1-pin 측정 후 복원)\n2) S2 후 캐시 ON에서 Nginx upstream·stale apply (3분 비교)\n3) DB 소실 PatchstepMariaDBHostDown → claude -p AI 진단(1회, ≤2분) + apply·restore.sh·Endpoints 갱신"]
  S2["S2 성장 (10배 폭주 · P4-상 선행, U-05-4)\n1) 초기 캐시 OFF 그대로(Valkey 우회·replicas 2) k6 병목 특정\n2) Terraform Nginx 캐시 ON apply (terraform_data)\n3) Valkey L2 + HPA(2~4) 확장"]
  S4["S4 보안 사고\n1) 차단 전 증거 보존(PC 저장, W14-theory p7) + 알림 직후 claude -p AI 진단 병렬 실행(≤3분 상한)\n2) 1차 차단(AI 대기 없음, U-04-7): Calico NetworkPolicy(또는 iptables) + Terraform Nginx ufw apply\n3) AI 제안 대조(초과·한도 시 런북)·사람 재확인 → 더미 Secret 로테이션 + Argo CD 재배포"]
  S5["S5 긴급 취약점\n1) CycloneDX SBOM 역추적(≤30초) + Trivy 0.76.1\n2) 패치 이미지 SHA 푸시 → Argo CD 풀 동기화\n3) Terraform Nginx server_tokens off·보안 패치 apply + VM CVE 0건 확인"]

  Human["사람 명령 재확인 · plan 확인·승인 후 apply (M-16 · M-18)"]
  Verify["전후 수치 비교 (mark.sh 타임라인 · AI 적중률 · PromQL · k6 · Trivy)"]
  PM["포스트모템 작성 (TEMPLATE.md · 5 Whys · 트리거/잠재/증폭 요인) + 오진 시 ai-log.md"]

  Detect --> Branch
  Branch --> S1 --> Human
  Branch --> S2 --> Human
  Branch --> S4 --> Human
  Branch --> S5 --> Human
  Human --> Verify --> PM
```

### 4-5. 1~7주차 요소 매핑
| 요소 | 이 설계의 구현 | 주차 | 검증 방법 |
|---|---|---|---|
| 이중화 | CKS `worker_size` 1→2(S1 Terraform 변경), `Deployment/patchstep-api` replicas 2+·`PDB/patchstep-api-pdb`·`topologySpreadConstraints`, `EnvoyProxy` replicas 2 분산, MariaDB 본인 PC 5분 주기 오프사이트 백업·복원 | W3·W11·W14 | `kubectl get nodes`, `get pods -o wide`, `get pdb`, 워커 급정지 전후 `curl.log`, `restore.sh` 검증 |
| 부하 분산 | 앞단 `edge-nginx` L7 `upstream`(passive health check `max_fails`·`fail_timeout`·`proxy_next_upstream`), CKS Gateway API(`Gateway/patchstep-gw`·`HTTPRoute/patchstep-route`), `Service/patchstep-api`, `HPA/patchstep-api-hpa` | W4·W11·W12 | `nginx -t`, `kubectl get httproute,hpa`, k6 부하 시 파드별 요청 분산·스케일아웃 로그 |
| 캐시 | 2계층 이중 캐시: 앞단 Nginx HTTP 응답 캐시(TTL 15초·`proxy_cache_use_stale` 장애 폴백, `../lab1/week05-cache/nginx-cache.conf` 패턴) + CKS `Deployment/valkey` Cache-Aside(TTL 30초, Nginx TTL < Valkey TTL로 동시 만료 방지, 500 ms 실패 폴백) | W5 | Nginx `X-Cache-Status`(`$upstream_cache_status`)·앱 `/metrics` Valkey hit/miss 카운터(U-05-6), 캐시 ON/OFF k6 p95·RPS·히트율(≥ 92%) 비교 |
| 네트워크 | Solid Cloud Shared Network(`10.0.0.0/16`) + VPN(`10.8.0.0/24`) 경계, `edge-nginx`·`db-mariadb` 호스트 `ufw` 최소 개방, CKS 네임스페이스 4분리(`patchstep`·`envoy-gateway-system`·`monitoring`·`argocd`), Calico NetworkPolicy default-deny + egress 허용 목록 | W1·W2·W7·W12 | `ufw status verbose`, `nc -vz` 비허용 포트 차단, Calico egress 차단 시험 로그 |
| 모니터링 | `kube-prometheus-stack`(Prometheus 30090·Grafana 30030·Alertmanager 30093) + VM `node_exporter`(9100), SLO 기록 규칙(`slo-rules.yaml`), 파드 송신 급증 알림(`container_network_transmit_bytes_total`), `mark.sh` 타임라인 | W6·W13 | PromQL 쿼리 결과, Alertmanager Firing 캡처, Grafana 대시보드 캡처 |
| 보안 | SSH 키 하드닝·최소 권한 sudoers, K8s 읽기/조치 RBAC 분리, 비루트 멀티스테이지·커밋 SHA 이미지, `tflint`·`trivy config`/`image`(0.76.1 고정)·`trivy sbom`(CycloneDX)·Conftest Rego 3규칙·GitHub Actions CI·`gitleaks` pre-commit·`THIRD_PARTY.md` | W7·W10·W12 | `sshd -T`, `sudo -l`, `kubectl auth can-i`, 스캔·Conftest 위반 차단·`gitleaks` 0건 로그 |

### 4-6. SPOF 분석
모든 구성요소를 빠짐없이 점검한다. 계정 실제 한도(8 vCPU / 16 GiB, 여유 0) 때문에 남는 SPOF는 숨기지 않고 잔여 위험과 보완책을 명시한다.

| 구성요소 | SPOF인가 | 제거 방법 | 남는 위험 |
|---|---|---|---|
| `Deployment/patchstep-api` | 아니오 (제거됨) | replicas 2 이상 + `topologySpreadConstraints`(노드 분산) + `PDB/patchstep-api-pdb`(`minAvailable: 1`) + HPA(2~4) | 동시 2노드 장애 시 중단(워커 2대 한계) → Terraform 재생성 |
| `Deployment/envoy-patchstep-gw` (Envoy Proxy) | 아니오 (제거됨) | `EnvoyProxy` CRD로 replicas 2 + 노드 분산(`worker-1`, `worker-2` 각 1개) | 동시 2노드 장애 시 중단 → NodePort 다중 경로 및 재생성 |
| CKS 워커 노드 | 초기 예 → S1 후 아니오 (제거됨) | S1 Terraform `.tf` 코드 변경(`worker_size 1 → 2` in-place apply)으로 노드 이중화 | 워커 1대 정지 후 NotReady 감지까지 약 57초간 일부 요청 실패(`W14-lab p12`) → Nginx `stale` 폴백·5분 축출 전 VM 복구 |
| CKS 컨트롤 플레인 (`control-1`) | **예 (잔존 SPOF)** | 한도 8/16 여유 0 및 CKS 단일 컨트롤 플레인(`control_nodes_size = 1`, `../lab1/terraform/w11-k8s/variables.tf`)으로 다중화 불가 | 정지 시 API 서버·스케줄러·신규 배포·Argo CD 동기화 중단(기존 실행 파드 데이터 플레인은 일시 유지) → Git 선언적 단일 출처 + Terraform 재생성 |
| 앞단 Nginx VM (`edge-nginx`) | **예 (잔존 SPOF)** | 한도 8/16 여유 0으로 2대 Keepalived VRRP 불가 | VM 장애 시 런처 진입점 전체 중단 → 스테이트리스 `cloud-init.tftpl` Terraform 빠른 재생성(약 1~2분) + 비상 시 VPN 내부 NodePort(`http://{{NODE_IP}}:30080`) 직접 우회 절차 문서화 |
| MariaDB 원장 VM (`db-mariadb`) | **예 (잔존 SPOF)** | 한도 8/16 여유 0으로 Primary-Replica 불가 | VM 소실 시 매니페스트 쓰기 중단 및 마지막 백업 이후 데이터 손실 → 본인 PC 5분 주기 오프사이트 `backup.sh` + `restore.sh` + `expunge = true` 재생성 + `Endpoints/mariadb` 즉시 갱신(RPO ≤ 5분, RTO ≤ 10분) + S2에서 켠 Nginx 캐시와 S1에서 켠 `stale`이 DB 소실 시 읽기를 일시 방어 |
| `Deployment/valkey` (L2 캐시) | 부분 (성능 저하, 중단 아님) | `worker-1` 배치 + Deployment 셀프 힐링 + 앱 Cache-Aside 500 ms 타임아웃 후 MariaDB 자동 폴백 | Valkey 재기동 수 초간 DB 조회 부하 증가 → Nginx L1 캐시(15초)가 1차 흡수 |
| `kube-prometheus-stack` · `Argo CD` | **예 (제어면 SPOF, 요청 경로 비영향)** | `worker-1`(`role=core-ops`) 배치 + Helm values·Git 선언적 재설치 | 장애 시 알림·자동 동기화 일시 지연(런처 API 서비스 자체는 정상 응답) → 복구 후 Git 폴링으로 상태 자동 일치 |

### 4-7. 대안 비교와 결정 (되돌리기 비싼 결정)
| 결정 | 선택 | 대안 | 선택 이유 | 되돌리기 비용 |
|---|---|---|---|---|
| 클라우드 | DKU Solid Cloud 단독 (무료, 실제 한도 8/16) | AWS/GCP/NCP 관리형 클라우드 | 사용자 확정(U-00-4·U-00-5), 과금 0원, LB 없음·한도 8/16 제약이 A2.5 대안 비교 소재로 강함 | 매우 높음 (provider·네트워크·VM·CKS 전면 재작성) |
| 워크로드 경로 | 경로 H (앞단 Nginx VM + CKS + MariaDB VM) | 경로 V(VM 전용), 경로 K(CKS + DB VM) | 사용자 확정(U-00-1·U-01-1), 1~7주차 VM `ufw`/Nginx 캐시와 K8s HPA/PDB/GitOps를 모두 실증 | 매우 높음 (아키텍처·Terraform 모듈·시나리오 전면 변경) |
| 인그레스·게이트웨이 | Gateway API + Envoy Gateway (NodePort `30080`, `TR-16`) | ingress-nginx, Traefik, NGINX Gateway Fabric | **ingress-nginx는 2026-03 은퇴**(`knowledge/environment.md` 1-1). Gateway API 표준(`HTTPRoute`) + Envoy Gateway는 `EnvoyProxy` CRD로 replicas 2 분산 제어가 명확하고 K8s v1.32.5 지원 | 중~높음 (CRD·라우팅 매니페스트·Nginx upstream 포트 교체) |
| DB 위치·엔진 | 별도 Solid Cloud VM + MariaDB (`TR-27`) | CKS StatefulSet + PVC, PostgreSQL + CNPG(`TR-26`) | CKS StorageClass/CSI 미확인(`knowledge/environment.md` 1-1), W14 `terraform-db`·`backup.sh`·`restore.sh` 직접 재사용으로 RPO/RTO 검증 신뢰도 극대화 | 높음 (스키마·드라이버·백업/복원 스크립트·Terraform 모듈 재작성) |
| 백업 저장소 | 본인 PC 오프사이트 사본(`~/dr-backup`, W14 3-2-1) | Solid Cloud S3(미확인), 클러스터 내 SeaweedFS/MinIO(`TR-28`) | Solid Cloud 오브젝트 스토리지 미확인, 8/16 한도 여유 0이라 별도 백업 VM 불가, MinIO 커뮤니티판은 2025-10 소스 전용·유지보수 모드(`knowledge/tech-radar.md`) | 중 (백업 스크립트 업로드 대상 교체) |
| CI/CD 방식 | GitHub Actions(CI 정적 검사·빌드) + `TR-20` Argo CD 풀 방식 GitOps(CD) | GitHub Actions self-hosted runner(VPN 내), 수동 `helm upgrade` | 클라우드 러너는 VPN 내부에 닿지 않음(`W12-theory`, `knowledge/environment.md` 1-2). Argo CD 풀 폴링은 VPN 인바운드 개방과 배포 키 없이 공개 저장소를 동기화하며 감사 추적 제공(비상 시 수동 Helm 전환 가능) | 중 (GitOps Application 제거 후 수동 Helm 절차로 전환) |
| 캐시 엔진 | Valkey (`TR-25`, BSD-3-Clause) | Redis 8 (AGPLv3 포함 다중 라이선스) | Redis 8(2025-05)부터 AGPLv3 선택을 포함해 다시 오픈소스이나(`knowledge/tech-radar.md` TR-25, U-05-5), Valkey는 BSD-3-Clause의 단순함과 Redis 프로토콜·명령·클라이언트 100% 호환(강의 W5 패턴 그대로), U-00-3 도전 기준으로 채택 | 낮음 (컨테이너 이미지·Helm 차트만 교체) |
| Helm 버전 | Helm 3 (`v3.22.0` 고정, `TR-14`) | Helm 4 (`TR-42`) | 강의(W12-lab p2)가 3.x 명령·차트로 검증했고 보안 지원이 2027-02-10까지 유효. Helm 4 차트 호환 위험 회피 | 낮음 (CLI 바이너리 교체) |

### 4-8. 네트워크와 접근 경로
- **네트워크·네임스페이스 분리**:
  - Solid Cloud **Shared Network(`10.0.0.0/16`)**에 CKS 노드·`edge-nginx` VM·`db-mariadb` VM을 배치하고, 외부 접근은 **VPN 대역(`10.8.0.0/24`)**으로 제한한다(`knowledge/environment.md` 1장).
  - CKS 내부는 4개 네임스페이스로 분리한다: `patchstep`(매니페스트 API·Valkey·NetworkPolicy), `envoy-gateway-system`(Gateway API 컨트롤러·Envoy 프록시), `monitoring`(`kube-prometheus-stack`), `argocd`(Argo CD 컨트롤러·Repo Server).
- **포트 및 방화벽 Source CIDR 설계** (W07-lab p10 A4 기준: 모든 개방 포트에 필요 사유 명시):

| 대상 | 포트/프로토콜 | 방향 | 허용 Source / Destination CIDR | 통제 지점 | 개방 사유 |
|---|---|---|---|---|---|
| `edge-nginx` VM | `80/tcp` | Inbound | VPN `10.8.0.0/24` (Shared 망 테스트 시 `10.0.0.0/16` 제한) | `ufw` | 게임 런처·k6의 패치 매니페스트 진입점 |
| `edge-nginx` VM | `22/tcp` | Inbound | VPN 관리자(`auth.log` 출발지 확인 후 CIDR 제한, W07-lab p10) | `ufw` + `sshd` 키 전용 | `sync-endpoints.sh` 및 운영 점검 |
| `edge-nginx` VM | `9100/tcp` | Inbound | CKS 워커 노드 IP만 | `ufw` | Prometheus `node_exporter` 수집 |
| `edge-nginx` VM | `30080/tcp`, `53/udp,tcp`, `123/udp`, `80·443/tcp`(Ubuntu 미러) | Outbound (S4 이후) | CKS 노드 IP(30080), DNS, NTP, Ubuntu 보안 미러만 허용 (`default deny outgoing`) | Terraform `cloud-init.tftpl` `ufw` | S4 비정상 외부 통신 차단 + S5 `apt` 보안 패치 경로 보존(W07-lab p10 충돌 방지) |
| CKS 노드 | `30080/tcp` | Inbound | `edge-nginx` VM IP 및 VPN `10.8.0.0/24` | NodePort / Shared 망 | Envoy Gateway(`Gateway/patchstep-gw`) 진입 |
| CKS 노드 | `30030`, `30090`, `30093` (+ `30443` 선택) | Inbound | VPN `10.8.0.0/24` | NodePort | Grafana·Prometheus·Alertmanager·(Argo CD UI) 운영 화면 |
| `patchstep` ns 파드 | `53`, `6379`, `3306` | Egress | `NetworkPolicy/patchstep-egress-allow`(Git·Argo CD 관리, 사설 IP 미포함): `default-deny` + `kube-dns`(53)·`Service/valkey`(6379) 허용; `NetworkPolicy/patchstep-egress-db`(Argo CD 관리 밖 `sync-endpoints.sh` 관리): 현재 `db-mariadb` `/32`의 3306만 허용 | Calico `NetworkPolicy` 2분리 (미집행 시 워커 `iptables` OUTPUT) | S4 침해 파드의 비정상 외부 송신 원천 차단(`patchstep` ns 전용이라 `argocd` ns에 영향 없음) + DB IP 변동 시 `sync-endpoints.sh` 즉시 추종·Argo CD self-heal 충돌 및 사설 IP Git 노출 방지 |
| `db-mariadb` VM | `3306/tcp`, `9100/tcp` | Inbound | 확인된 CKS 워커 노드 IP들만 (`sync-endpoints.sh` 갱신) | `ufw` | 매니페스트 원장 쿼리 및 메트릭 수집(외부 직접 접속 차단) |
| `db-mariadb` VM | `22/tcp` | Inbound | 본인 PC(VPN) | `ufw` + `sshd` | 본인 PC 오프사이트 `backup.sh`/`restore.sh` 실행 |

- **주체별 접근 경로 분리**:
  - **사람(본인 PC)**: VPN 연결 필수 → SSH 키 인증(`cloud@{{NODE_IP}}`, `ubuntu@<VM_IP>`), Terraform `plan`/`apply`, 브라우저 관측 화면, `backup.sh`/`restore.sh`, Alertmanager 알림 확인 후 `scripts/ai-diagnose.sh` 수동 호출 및 조치 승인·실행.
  - **CI(GitHub Actions)**: 공개 GitHub 호스팅 러너(VPN 밖) → 정적 분석·Conftest·`gitleaks`·이미지 빌드/스캔/SBOM·Docker Hub 푸시까지만 수행. VPN 안 인프라에 절대 `apply`하지 않음(M-18).
  - **CD(Argo CD)**: 클러스터 내부(`argocd` ns)에서 공개 GitHub 저장소를 아웃바운드 HTTPS 폴링(기본 약 3분, `W12-theory p29`) → VPN 인바운드 개방 및 배포 키 불필요(U-03-8). `patchstep` ns의 egress 정책은 `argocd` ns에 적용되지 않으므로 별도 `argocd` egress 정책 없이 내부(`repo-server`·`redis` 등)와 GitHub 443 통신을 정상 유지한다.
  - **AI(Claude Code + Gemini `agy -p` 위임, U-05-9)**: ① 개발/구축 시 Claude Code(루트 `CLAUDE.md`·`.claude/settings.json`, 자동 실행·자동 승인 및 작업 폴더·형제 폴더 비밀 패턴 파일 차단[U-05-8], `git commit` ask)가 정적/보안 게이트·클라우드 실행·Git 커밋을 담당하고, 코드·Terraform·Helm·스크립트·포스트모템·리포트 초안과 웹 검색은 `scripts/agy-draft.py`로 Gemini(`agy -p`, `gemini-4-neon-high`)에 **호출만 자동**으로 단방향 위임한다. Gemini가 쓴 초안은 **초안을 실행하지 않는 정적 검사 → 사람 `git diff` 확인 → 초안을 실행하는 작업 → 커밋** 순서로만 반영하며(Claude 게이트는 사람 확인을 대신하지 않음, M-16), Gemini에 넘기는 로그·evidence도 `masked-logs.sh`와 같은 규칙으로 마스킹한다(M-14·M-16). `--out` 대상은 `agy-draft.py`와 `.agents/hooks.json` + `scripts/agy-secret-guard.py`가 **허용 목록 4조건**(`realpath` 저장소 루트 안, `.git/` 밖, `.gitignore`·비밀 패턴 제외, 하네스·비밀 보호 파일[`.claude/`·`aiops/.claude/`·`.agents/` 아래 전부, 루트·`aiops/` `CLAUDE.md`, `scripts/agy-draft.py`, `scripts/agy-secret-guard.py`, `.gitignore`, `.pre-commit-config.yaml`] 및 `.terraform.lock.hcl`·`.tflint.hcl` 제외)으로 이중 검사하며, `run_command`·상위/형제 폴더 비밀(U-05-8)·지정 밖 쓰기도 함께 차단한다. ② S1·S4 운영 진단 시에는 본인 PC의 `aiops/` 작업 디렉터리에서 `claude -p`(단독, 권한 우회 옵션 금지, 시나리오당 최대 2회)로 **읽기 전용 kubeconfig(`ai-reader`, 2시간 만료 당일 재발급)** + **마스킹 래퍼(`scripts/masked-logs.sh`, `kubectl logs` 원문 deny)** + **PromQL 조회만** 수행하고, 조치는 사람이 명령으로 재확인한 뒤 승인·실행한다(M-16, M-18, `W14-theory p20·p24·p25`, `W14-lab p23~p31`).

## 5. 기술 스택
| 영역 | 선택 | 레이더 ID·상태 | 버전 고정 방식 | 라이선스 |
|---|---|---|---|---|
| IaC | Terraform + `cloudstack/cloudstack` | `TR-01` · 채택 | `required_version` (P0 `terraform version` 기준) + `version = "~> 0.5.0"` + `.terraform.lock.hcl` | BUSL-1.1 / MPL-2.0 |
| VM 부트스트랩 | cloud-init `templatefile()` | `TR-03` · 채택 | Ubuntu 24.04 템플릿 + `cloud-init.tftpl` Git 커밋 고정 | — |
| IaC 정적 분석 | tflint + Trivy (`trivy config`) | `TR-05` · `TR-06` · 채택 | `tflint` 설치 버전 고정 + `aquasec/trivy:0.76.1` 태그 고정(CVE-2026-33634 대응, `W10-lab p15`) | MPL-2.0 / Apache-2.0 |
| Policy as Code | Conftest (OPA/Rego) on `terraform show -json` | `TR-08` · 채택 | 설치 버전 고정 + Rego 정책 Git 커밋 | Apache-2.0 |
| CI 파이프라인 | GitHub Actions | `TR-09` · 채택 | 공식 액션 버전 핀(커밋 SHA 또는 메이저·마이너 고정) | — |
| 시크릿 스캔 | gitleaks + pre-commit | `TR-10` · 채택 | `gitleaks` 버전 고정 + `.pre-commit-config.yaml` rev 고정 | MIT |
| 공급망 SBOM | `trivy sbom` (CycloneDX) | `TR-11` · 시도 | `aquasec/trivy:0.76.1` 고정 | Apache-2.0 |
| 컨테이너 빌드 | Docker 멀티스테이지·비루트·HEALTHCHECK | `TR-12` · 채택 | 베이스 이미지 마이너 버전 고정 + 푸시 태그=커밋 SHA(`latest` 금지) | — |
| 오케스트레이션 | DKU Solid Cloud CKS (`Kubernetes_1.32.5_with_Calico`) | `TR-13` · 채택 | `kubernetes_version_name = "Kubernetes_1.32.5_with_Calico"` 고정 | Apache-2.0 |
| 패키지 매니저 | Helm 3 | `TR-14` · 채택 | `v3.22.0` 고정(`W12-lab p2` 기준, 보안 지원 2027-02-10까지) + 차트 `--version` 고정 | Apache-2.0 |
| 게이트웨이 | Gateway API + Envoy Gateway (NodePort `30080`) | `TR-16` · 채택 | K8s v1.32.5 지원 마이너(`v1.3.x`~`v1.8.x` 중 P0 호환표 검증본) OCI 차트 `--version` 고정 | Apache-2.0 |
| 오토스케일·가용성 | HPA + metrics-server, PDB + `topologySpreadConstraints` | `TR-17` · `TR-19` · 채택 | `metrics-server` 차트 버전 고정 + K8s 매니페스트 Git 고정 | Apache-2.0 |
| GitOps CD | Argo CD (풀 방식, 공개 저장소) | `TR-20` · 시도 | K8s v1.32.5 공식 지원 버전(`v3.4.x` 계열 `argo/argo-cd` 차트 `--version` P0 고정; 메모리 부족 시 `core` values) | Apache-2.0 |
| 네트워크 정책 | Calico NetworkPolicy (`default-deny` + egress 허용) | `TR-22` · 채택 | YAML 매니페스트 Git 고정(P0 집행 확인) | Apache-2.0 |
| 인메모리 캐시 | Valkey (Redis 프로토콜 호환) | `TR-25` · 채택 | `valkey/valkey:8.0-alpine` 등 마이너 버전 고정 | BSD-3-Clause |
| 원장 DB·백업 | MariaDB VM + W14 `backup.sh`·`restore.sh` 인자화 | `TR-27` · 채택 | Ubuntu 24.04 `mariadb-server` 패키지 + 스크립트 Git 고정 | GPL-2.0 |
| 관측성 | `kube-prometheus-stack` + VM `node_exporter` | `TR-30` · 채택 | Helm 차트 `--version` 고정 + `kps-values.yaml`(`retention: 2d`) | Apache-2.0 / AGPL-3.0(Grafana) |
| 부하 테스트 | k6 (클러스터 내 Job + 단계 부하) | `TR-35` · 채택 | `grafana/k6` 마이너 버전 고정(`latest` 금지) | AGPL-3.0 |
| 비용 산정·AI 하네스 | FinOps 공개 단가표 환산 + Claude Code 하네스 4요소 | `TR-38` · `TR-40` · 채택 | 단가표 조회일 기록 + `CLAUDE.md`·`settings.json`·RBAC Git 고정 | — |

## 6. 자원 예산
이 계정의 Solid Cloud 실제 한도는 **인스턴스 8대 · 8 vCPU · 16 GiB**다(사용자 콘솔 2026-12-09 확인, `knowledge/environment.md` '이 계정의 실제 한도', U-04-1). 기존 실습 인스턴스는 사용자가 이미 모두 삭제 완료했으므로(2026-12-10 확인) P0에서 콘솔 사용량 `0 Used`와 한도(8/16, 인스턴스 8)를 바로 기록한다.

### 6-1. 초기 배포 구성 (P1 ~ P2 S1 워커 급정지 '개선 전' 측정 구간)
| 자원 | 수량 | vCPU | GiB | 비고 |
|---|---|---|---|---|
| CKS Control (`patchstep_cks`, Medium) | 1 | 2 | 4 | 단일 컨트롤 플레인 (`control_nodes_size = 1`) |
| CKS Worker (`patchstep_cks`, Medium) | 1 | 2 | 4 | `worker_size = 1` (최소 스택: Envoy Gateway·API·Valkey만 올려 1대 급정지 '개선 전' 측정) |
| 앞단 Nginx VM (`edge-nginx`, Small) | 1 | 1 | 2 | L1 응답 캐시·stale 폴백·`ufw`·`node_exporter` |
| MariaDB 원장 VM (`db-mariadb`, Small) | 1 | 1 | 2 | 매니페스트 원장·`ufw` 3306·`node_exporter` |

- 초기 배포 합계 6 vCPU / 12 GiB (인스턴스 4/8; 계정 한도 8/16 및 강의 기준 6/12 이내).

### 6-2. S1 변경 뒤 상시 운영 구성 (P2 S1 `worker_size 1 → 2` 이후 전체 구간, U-04-2·U-04-3)
| 자원 | 수량 | vCPU | GiB | 비고 |
|---|---|---|---|---|
| CKS Control (`patchstep_cks`, Medium) | 1 | 2 | 4 | 단일 컨트롤 플레인 |
| CKS Worker (`patchstep_cks`, Medium) | 2 | 4 | 8 | `worker_size = 2` (`.tf` 코드 커밋·in-place apply, 워커 2대 상시) |
| 앞단 Nginx VM (`edge-nginx`, Small) | 1 | 1 | 2 | L1 응답 캐시·stale 폴백·`ufw` |
| MariaDB 원장 VM (`db-mariadb`, Small) | 1 | 1 | 2 | 매니페스트 원장·`ufw` 3306 |

- **합계 8 vCPU / 16 GiB** (인스턴스 5/8; 한도: 계정 한도 8 vCPU / 16 GiB·인스턴스 8 이내 — 강의 기준 6 vCPU / 12 GiB는 넘지만 증설 요청 없음, U-04-1·U-04-2).
- **한도 여유 0 운영 규칙**:
  - **P0 콘솔 `0 Used` 확인**: 기존 실습 인스턴스 삭제가 이미 완료되었으므로 P0에서 콘솔 `0 Used`와 한도(8/16, 인스턴스 8)를 바로 캡처한다(상위 폴더 비밀 파일과 상위 폴더 아래 모든 폴더의 비밀 패턴 파일은 열지 않는다, U-05-8).
  - S1 이후 잔여 CPU·메모리가 `0 vCPU / 0 GiB`이므로 **임시 VM(S4 모의 수신 VM 등)은 생성하지 않는다**.
  - 모든 리소스는 기본 `destroy → create` 순서를 유지하며 `create_before_destroy`를 쓰지 않는다.
  - 만약 삭제 반영 지연 등으로 `terraform apply` 쿼터 오류가 발생하면 `W14-lab p21` 대비 절차에 따라 `worker_size = 1`로 일시 축소해 재생성한 뒤 다시 `worker_size = 2`로 확장한다.
- **구간별 메모리 배치 및 부족 시 대안 (U-03-5)**:
  - **워커 1대(4 GiB) 구간(P1~P2 초기)**: Envoy Gateway(~300 MiB) + `patchstep-api` 2파드(~256 MiB) + Valkey(~128 MiB) + 시스템 파드(~800 MiB) ≈ ~1.5 GiB로 제한해 안정적으로 S1 '개선 전' 측정을 끝낸다. `kube-prometheus-stack`과 `Argo CD`는 `worker_size 1 → 2` 이후에 설치한다.
  - **워커 2대(각 4 GiB) 구간(P2 후반~P7)**:
    - `worker-1`(`role=core-ops`, 정지하지 않을 노드): `kube-prometheus-stack`(requests 합계 약 650 MiB / limits 1.6 GiB, `retention: 2d`, `../lab1/week13-sre/helm/kps-values.yaml` 기준) + `Argo CD`(약 600~900 MiB) + `Valkey`(128 MiB) + `Envoy Proxy` 1파드(150 MiB) + `patchstep-api` 1파드(128 MiB) + `k6` Job(측정 시 일시 200 MiB) → 요청 합계 약 1.8~2.5 GiB.
    - `worker-2`(`role=workload`, S1 급정지 대상 노드): `Envoy Proxy` 1파드(150 MiB) + `patchstep-api` 1~3파드(128~384 MiB) + `metrics-server`(64 MiB) → 요청 합계 약 0.8~1.2 GiB.
  - **메모리 부족 시 3단계 대안 (U-03-5)**: 어느 구간에서든 워커 메모리 사용률 > 85% 또는 OOMKill/Pending이 발생하면 ① **Argo CD 경량(`core`) 설치**(`server.enabled=false`, `dex.enabled=false`, `notifications.enabled=false`, 약 300~500 MiB 절감) → ② **다른 구성 축소**(Prometheus `retention: 1d`·scrape `30s`·Grafana limits `256Mi`, `k6`를 본인 PC/컨트롤 노드로 이동) → ③ **Argo CD 제외(비상 4번, 사용자 발동)** 순으로 조치한다.

## 7. Terraform 구성
- 디렉터리·모듈 구조:
  ```text
  terraform/
  ├─ provider.tf               # required_version, cloudstack/cloudstack ~> 0.5.0
  ├─ variables.tf              # worker_size(초기 default=1 → S1 커밋 default=2), 시나리오 변수
  ├─ main.tf                   # cks · edge_nginx · db_mariadb 모듈 호출
  ├─ outputs.tf                # edge_nginx_ip, db_mariadb_ip, cks_cluster_name, next_steps
  ├─ terraform.tfvars.example  # 예시 값만 커밋 (실제 terraform.tfvars는 .gitignore)
  ├─ modules/
  │  ├─ cks/                   # cloudstack_ssh_keypair + cloudstack_kubernetes_cluster
  │  ├─ edge-nginx/            # cloudstack_instance + templates/cloud-init.tftpl
  │  └─ db-mariadb/            # cloudstack_instance(expunge=true) + templates/cloud-init.tftpl
  └─ policies/                 # Conftest OPA/Rego 규칙 3개 + 위반 테스트 fixture
  ```
- 리소스 목록:
  - `cloudstack_ssh_keypair.patchstep`
  - `cloudstack_kubernetes_cluster.patchstep_cks` (`size = var.worker_size`, `control_nodes_size = 1`, `kubernetes_version = "Kubernetes_1.32.5_with_Calico"`)
  - `module.edge_nginx.cloudstack_instance.vm` (Small, Ubuntu 24.04, `expunge = true`, 최소 부트스트랩 `user_data` + **`lifecycle { ignore_changes = [user_data] }`** 고정, U-05-1) + **`terraform_data.edge_config_apply`**(시나리오 변수: `upstream_max_fails`, `upstream_fail_timeout`, `stale_enabled`, `cache_enabled`, `egress_lockdown`, `security_patch_enabled`; 렌더링된 Nginx·`ufw`·보안 패치 설정 해시 기반 `triggers_replace`로 SSH 선언적 반영·검증, SSH 개인 키 경로는 커밋하지 않는 변수 `var.ssh_private_key_path`로 전달)
  - `module.db_mariadb.cloudstack_instance.vm` (Small, Ubuntu 24.04, `expunge = true`, DB `patchstep`·사용자 `patchstep_app`, `user_data = templatefile(...)`)
  - Data sources: `cloudstack_zone.dku`, `cloudstack_template.ubuntu`, `cloudstack_service_offering.small`, `cloudstack_service_offering.medium`
- **앞단 VM(`edge-nginx`) 설정 반영 단일 경로 규칙 (U-05-1)**:
  - `module.edge_nginx.cloudstack_instance.vm`은 최초 생성 시 `user_data`로 기본 패키지(`nginx`·`ufw`·`node_exporter`·SSH 하드닝)만 준비하고 **`lifecycle { ignore_changes = [user_data] }`**를 처음부터 적용한다.
  - 시나리오 변수(`upstream_max_fails`, `upstream_fail_timeout`, `cache_enabled`, `stale_enabled`, `egress_lockdown`, `security_patch_enabled`)로 렌더링한 Nginx 설정·`ufw` 규칙·보안 패치는 모두 같은 모듈 안의 **`terraform_data.edge_config_apply`**(`triggers_replace = [sha256(local.edge_rendered_config), cloudstack_instance.vm.id]`)가 SSH로 반영·검증한다(`nginx -t && systemctl reload nginx`, `ufw reload`, `nginx -T`·`ufw status` 대조). 인스턴스를 처음 만드는 P1, 시나리오 변수를 바꾸는 P4, 전체를 다시 만드는 P5 모두 이 **단일 경로**를 탄다.
  - SSH 개인 키 경로는 `var.ssh_private_key_path`(로컬 `terraform.tfvars` 전용, `.gitignore`·커밋 금지)로 받고, Terraform provisioner 사용의 장단점(클라우드 API 미지원 설정의 무중단 선언적 반영 vs SSH 연결·로컬 키 의존)은 `docs/REPORT.md` 트레이드오프에 명시한다.
  - **P1 확인 항목**: `edge-nginx` 생성 후 테스트 변수 1개를 바꿔 `terraform plan`에 `cloudstack_instance.vm` 변경이 0건(`terraform_data.edge_config_apply` 교체만 출력)이고, 사람 승인 `apply` 전후 `uptime` 연속·`EDGE_IP` 불변·`sudo nginx -T`/`sudo ufw status verbose` 반영·소요 시간(목표 ≤ 30초)을 1회 확인한다.
- **`worker_size 1 → 2` 코드 커밋 규칙 및 `must be replaced` 대비 (`W14-lab p8`, M-01)**:
  - `worker_size` 1→2 변경은 일회성 `-var worker_size=2`가 아니라 `terraform/variables.tf`의 `default = 1` → `default = 2` **`.tf` 코드 변경으로 Git 커밋**한다. `terraform.tfvars`는 커밋하지 않으므로(U-03-8) `-var`에 기대면 이후 S1·S2·S4·S5 `apply`에서 워커가 조용히 1대로 줄어든다(`W14-lab p8`).
  - `terraform plan` 출력에서 반드시 `~ update in-place` (`size = 1 -> 2`)임을 확인한다. 만약 **`-/+` 또는 `must be replaced`**가 보이면 즉시 `apply`를 중단한다(`W14-lab p8`). `W14-lab p8`의 대안인 콘솔 Scale은 과제 필수 조건 M-01(콘솔 생성 자원 불인정)과 충돌하므로, 이 경우 provider 속성 차이를 먼저 점검하고 해결 불가 시 `worker_size = 2` 코드로 CKS 리소스만 Terraform으로 깨끗이 재생성한 뒤 `sync-endpoints.sh`와 앱 배포를 이어간다(M-01 준수).
- 변수·출력: `variables.tf` / `outputs.tf` / `terraform.tfvars.example` 분리(M-03). `api_key`, `secret_key`, `vm_password`는 `sensitive = true`로 선언하고 기본값을 비운다.
- provider 미지원 자원(예외, M-01):
  1. **CKS 노드 IP 조회 및 동적 엔드포인트·DB IP 반영**: `cloudstack_kubernetes_cluster` 리소스는 노드 VM IP를 출력하지 않으며(`../lab1/terraform/w11-k8s/outputs.tf`, `knowledge/environment.md` 1-1), Shared Network DHCP로 IP가 할당된다. → 대체 스크립트 `scripts/sync-endpoints.sh`가 두 모드로 동작한다:
     - **상시 모드(`--mode=workers`, 기본)**: `kubectl get nodes -o wide`에서 **워커 노드 IP들(`worker-1`, `worker-2`)만** 읽어 `edge-nginx`의 `/etc/nginx/conf.d/upstream.conf`에 쓰고(4-1 구성도와 1:1 일치), `db-mariadb`의 `ufw` 3306·9100 허용 목록, `patchstep` ns의 selectorless `Service/mariadb`용 `Endpoints/mariadb`(Argo CD 관리 제외, 사설 IP Git 커밋 방지), 그리고 Prometheus `edge-nginx:9100`·`db-mariadb:9100` 스크랩 타깃을 자동 갱신한다. 또한 **`--with-db-egress` 플래그를 주거나 `patchstep` ns에 `NetworkPolicy/patchstep-egress-allow`가 이미 존재하면**, Argo CD 관리 밖 별도 정책 **`NetworkPolicy/patchstep-egress-db`**(현재 `db-mariadb` `<DB_IP>/32:3306`만 허용)도 함께 생성·갱신해 DB IP 변동 시에도 앱→DB 3306이 막히지 않고 Argo CD self-heal 충돌·공개 Git 사설 IP 노출을 모두 없앤다(`W14-lab p18`).
     - **S1 측정 전용 모드(`--mode=s1-pin <PIN_NODE_IP>`)**: `db-mariadb` `ufw`에는 모든 워커 IP를 정상 갱신하되, `edge-nginx` `upstream.conf`만 정지하지 않을 단일 노드(`<PIN_NODE_IP>:30080`, 기본 `control-1`, `externalTrafficPolicy: Cluster`) 하나로 고정한다(`W14-lab p10`). S1 급정지 측정이 끝나면 즉시 `--mode=workers`로 복원한다.
  2. **클러스터 내부 애드온·워크로드(Envoy Gateway, Valkey, `kube-prometheus-stack`, Argo CD, 패치스텝 앱)**: `cloudstack_kubernetes_cluster`가 kubeconfig를 출력하지 않아 Terraform `helm`/`kubernetes` provider를 한 상태 파일에 묶으면 클러스터 생성 시 순환 의존이 생긴다. → 인프라 층은 Terraform, 클러스터 내부는 Helm 3 + Argo CD 선언형 GitOps 및 `scripts/bootstrap-cluster.sh`로 분리한다(`W12-theory p21`).
- 품질 게이트: `terraform fmt -check`, `terraform validate`, 정적 분석 **`tflint` + `trivy config` (`aquasec/trivy:0.76.1`)**, Conftest(OPA/Rego) 정책 **규칙 3개**:
  1. `deny_open_cidr`: 방화벽·`user_data` 규칙에 `0.0.0.0/0` SSH/DB 개방 금지.
  2. `deny_over_quota`: VM 오퍼링 Small/Medium 외 금지 및 `worker_size > 2` 금지(계정 한도 8/16 보호).
  3. `deny_missing_hygiene`: `edge-nginx`·`db-mariadb`의 `expunge = true` 필수 및 명명 규칙(`edge-nginx-`, `db-mariadb-`, `k8s-`) 강제.
- `destroy → apply` 재현 시험:
  - **P1 초기 검증**: 앱 배포 전인 P1에서는 콘솔 `0 Used` 확인 후 초기 6/12 코드로 `terraform apply` → `edge-nginx` 기본 응답(`/nginx-health` 200)·단일 `terraform_data.edge_config_apply` 반영 확인(`plan` 인스턴스 변경 0건·`nginx -T`·`ufw status`·소요 시간, U-05-1)·`kubectl get nodes` Ready 확인까지 수행한다.
  - **P5 최종 제출 코드 전체 `destroy → apply` 재현 시험(`D-04`, M-02)**: S5까지 모든 시나리오 변경이 반영된 **최종 제출 코드**(`worker_size=2`, `cache_enabled=true`, `stale_enabled=true`, `egress_lockdown=true`, `security_patch_enabled=true`) 상태에서 시나리오 증거와 DB 백업(`~/dr-backup`)이 본인 PC에 보존됐음을 확인한 뒤(`W14-lab p33`), 전체 `terraform destroy` → 콘솔 `0 Used` 확인 → 사람 `plan` 승인 후 `terraform apply`(새 `edge-nginx` VM 생성 후 `terraform_data.edge_config_apply`가 동일 경로로 보안 패키지 업그레이드·`server_tokens off`·캐시/`stale`·`ufw`를 순서대로 적용함을 실증, U-05-1) → `scripts/bootstrap-cluster.sh`(Envoy Gateway·관측 스택·Argo CD·RBAC·`patchstep` ns 생성·DB `restore.sh`) → **`scripts/sync-endpoints.sh --mode=workers --with-db-egress`**(새로 발급된 `DB_IP`·노드 IP·`EDGE_IP`로 `edge-nginx` `upstream`·`db-mariadb` `ufw` 3306·`Endpoints/mariadb`·**`NetworkPolicy/patchstep-egress-db`**·Prometheus 9100 타깃 일괄 갱신, `W14-lab p18`) → **Argo CD가 공개 GitHub 저장소에서 `patchstep` 앱과 `NetworkPolicy/patchstep-egress-allow`(DNS/Valkey)를 자동 복구하는 시간(약 3분 폴링 또는 동기화 포함)**까지 측정해 앞단 Nginx 경유 `curl -i http://<EDGE_IP>/healthz` 및 `/api/v1/manifest` 200 복구 시각·총 소요 시간(목표 ≤ 30분)을 `evidence/P5-full-recreate.txt`에 기록한다.

## 8. 검증·측정 계획
| 측정 | 도구 | 방법(개선 전후 포함) | 목표 | 증거 | 루브릭 |
|---|---|---|---|---|---|
| 부하·병목 | k6 (`grafana/k6` Job, `../lab1/week13-sre/load/k6-job.yaml` 확장) | P4-상에서 S2를 S1 잔여보다 먼저 수행(U-05-4): 동일 단계 부하(10→30→60→120 VU, 480 RPS 목표)로 개선 전(초기 Nginx 캐시·stale OFF 그대로·Valkey 우회·replicas 2 고정) vs 개선 후(Terraform Nginx 캐시 ON TTL 15s + Valkey TTL 30s + HPA 2~4) 측정, Nginx `X-Cache-Status`·앱 `/metrics` Valkey hit/miss(U-05-6)·CPU·DB 응답 병목 분석 | 480 RPS, p95 < 250 ms, 에러율 < 0.5%, 이중 캐시 히트율 ≥ 92% | `evidence/S2-load-cache.txt` | A4.1 |
| 페일오버 | 1초 `curl` 루프 + `mark.sh` + 콘솔 Stop/Start + `/fault_injection` | ① 워커 급정지: 캐시·stale OFF, 전후 동일 경로(`sync-endpoints.sh --mode=s1-pin <control-1>`, 정지 노드 제외)에서 `worker_size` 1→2 전(전체 중단) vs 후(워커 2대 분산·PDB, 5분 축출 전 VM 복구) 비교 후 `--mode=workers` 복원 ② 파드 삭제·`/fault_injection` ③ S2 후 캐시가 켜진 상태에서 **동일 3분(180초) 장애 창**으로 Nginx `upstream`·`stale` Terraform 변경(`stale` OFF→ON, 워밍 후 `STALE` 확인, U-05-4) 전후 실패 건수·실패율 비교 | 파드 페일오버 < 30초, 워커 급정지 완화 ≤ 90초, `stale` 활성·워밍 시 동일 3분 장애 구간 `000`/`5xx` 실패 건수·실패율 대폭 감소(`X-Cache-Status: STALE`) | `evidence/S1-node-failover.txt`, `evidence/S1-db-rpo-rto.txt` | A4.2 |
| SLI·SLO | `kube-prometheus-stack` (`slo-rules.yaml` 확장, `interval: 15s`) + Grafana | 가용성(`sre:sli_availability:ratio_rate5m`), p95 지연, 에러 버짓 소진(99.5% 기준 `PatchstepAvailabilityBurnRateHigh`), **S1 DB 소실 알림(`PatchstepMariaDBHostDown` `up{job="db-mariadb-node"} == 0` `for: 30s`, U-05-3)**, S4 송신 급증(`PatchstepEgressSpike`) PromQL 수집 및 Alertmanager Firing·감지 지연 검증 | 가용성 SLO ≥ 99.5%, Alertmanager 알림 정상 발화(S1 감지 ≤ 1.5분) | `evidence/P3-observability-slo.txt` | A4.3 |
| 백업·복구 RPO·RTO | W14 `backup.sh`·`restore.sh` 인자화(`patchstep.manifests`) + 본인 PC `~/dr-backup` | 본인 PC 백업 주기 15분(개선 전) → 5분(개선 후) 단축 전후 RPO 실측. MariaDB VM `destroy(expunge=true)` + `PatchstepMariaDBHostDown` 감지(약 1.5분, `T0+2.5분` 미발화 시 런북 대체) + `claude -p` AI 진단 1회(≤ 2분 상한, U-05-3) + 재확인·`plan` 확인(약 1.5분) + `apply`·`restore.sh`(약 2분) + `sync-endpoints.sh`(`ufw`·`Endpoints/mariadb` 갱신·검증 약 0.5분) 전체 합산 RTO 실측 | RPO ≤ 5분, RTO ≤ 10분(예상 합계 7.5분), 복원 데이터 해시 100% 일치 | `evidence/S1-db-rpo-rto.txt` | A4.4 |
| 비용 | `TR-38` FinOps 공개 단가표 환산(AWS 동급 서울 리전 온디맨드 단가 × 730h) | 초기 6/12·상시 8/16 월 비용, 등록 계정 50,000명·DAU 14,000명 기준 사용자당 월 비용, S2 이중 캐시 전후 요청 1,000건당 비용 산출 | 단가표 출처·산정식 완비, S2 이중 캐시 후 요청 1,000건당 비용 대폭 절감 | `evidence/P6-finops-scale.txt` | A7.2 |
| 보안 스캔·정책 | `tflint`, `trivy config`/`image`/`sbom`(0.76.1), Conftest, `gitleaks` | IaC·컨테이너 이미지·VM 패키지·커밋 이력 전수 스캔, Conftest 위반 코드 차단 시험, S4/S5 전후 비교 | Critical/High 미조치 0건, Conftest 차단 100%, `gitleaks` 0건 | `evidence/P1-iac-gates.txt`, `evidence/S5-sbom-patch.txt`, `evidence/P6-secrets-license.txt` | A5.2, A5.3, A5.4 |

## 9. 보안·DevSecOps
- 접근 제어·최소 권한·네트워크 분리:
  - 모든 관리·서비스 접근은 VPN(`10.8.0.0/24`)으로 제한한다.
  - VM SSH는 `PasswordAuthentication no`, `PermitRootLogin no`로 키 인증 하드닝하고 운영 계정 `sudoers`는 필요 명령 화이트리스트만 허용한다(`W07-lab p12~p14`).
  - 쿠버네티스 권한은 `../lab1/week14-incident/aiops/rbac-readonly.yaml`을 `patchstep` 네임스페이스로 이식한 `k8s/rbac/rbac-readonly.yaml`(AI·진단용 읽기 전용 `ai-reader`, 토큰 2시간 만료 당일 재발급)과 `k8s/rbac/rbac-remediate.yaml`(사람 조치용)로 분리한다(`W14-lab p24~p25`).
  - 컨테이너 이미지는 멀티스테이지 빌드·비루트(`USER 10001`)·`HEALTHCHECK`·커밋 SHA 태그(`latest` 금지)로 구성한다.
  - 네트워크 분리는 4-8절 표와 같이 호스트 `ufw` + CKS 네임스페이스 4분리 + Calico `NetworkPolicy` 2분리(`k8s/patchstep/networkpolicy-egress.yaml`의 `patchstep-egress-allow`[Git·Argo CD 관리: default-deny + DNS 53 + Valkey 6379] + `sync-endpoints.sh`가 관리하는 `patchstep-egress-db`[Argo CD 관리 밖: 현재 `db-mariadb` `/32:3306`])를 적용한다. Calico 집행 여부는 P1 1회 시험(임시 정책, 시험 직후 제거)으로만 확인하고, 두 egress 정책의 본 적용·실증은 S4 대응에서 처음 수행한다(U-05-2).
- 정적 분석과 조치·미조치 사유 기록 방식:
  - IaC는 `tflint`와 `aquasec/trivy:0.76.1 config`로, 이미지는 `docker save` tar 읽기 전용 마운트 방식의 `aquasec/trivy:0.76.1 image`로 스캔한다(`docker.sock` 마운트 금지, `W10-lab p15`).
  - 발견된 모든 경고·취약점은 `evidence/P1-iac-gates.txt`와 `docs/REPORT.md` 4장에 `항목 | 심각도 | 조치 내용(커밋 SHA) | 미조치 시 사유 및 보상 통제` 표로 빠짐없이 기록한다(M-04).
- Policy as Code 규칙:
  - `terraform show -json tfplan > tfplan.json`에 대해 Conftest(OPA/Rego) 3규칙(`deny_open_cidr`, `deny_over_quota`, `deny_missing_hygiene`)을 적용한다(W-01).
  - 위반 시험 방법: 임시 위반 케이스(예: `worker_size = 3` 또는 `0.0.0.0/0` SSH 허용 포함 plan JSON)에 `conftest test`를 실행해 비정상 종료(차단) 메시지를 캡처하고 테스트 파일을 삭제한다.
- 파이프라인: `apply`는 사람이 `plan` 확인 후 실행한다(M-18) — GitHub Actions(`.github/workflows/iac-sec-ci.yml`)는 `push`/`pull_request` 시 ① `gitleaks detect` ② `terraform fmt -check` ③ `terraform validate` ④ `tflint` ⑤ `trivy config` ⑥ `conftest test`(샘플 plan) ⑦ 앱 이미지 빌드·`trivy image`·`trivy sbom`(CycloneDX)까지만 자동 실행한다. VPN 내부 인프라에 대한 `terraform apply`는 CI에 넣지 않는다.
- Argo CD 운영 모드별 대체 목표·감사 증거 기준(U-03-5 메모리 대안 및 비상 4번 대비):
  - **정식 Argo CD(기본)**: S4 로테이션·동기화 ≤ 5분 / S5 동기화·VM 패치 ≤ 7분; 감사 증거는 Argo CD UI/API Sync 이력 + `kubectl get app -n argocd` + Git 커밋 이력.
  - **Argo CD `core` 모드(메모리 1차 대안, UI·API 서버 없음)**: S4/S5 동기화 목표는 정식과 동일(폴링 약 3분 유지); 감사 증거는 `argocd login --core` CLI 출력 + `kubectl get app -n argocd -o yaml` 동기화 리비전 + Git 커밋 이력으로 대체.
  - **비상 4번(Argo CD 제외, 수동 Helm 롤링 전환)**: S4 로테이션·`helm upgrade --atomic` 롤링 ≤ 3분(총 ≤ 8분) / S5 롤링·VM 패치 ≤ 5분(총 ≤ 13분); 감사 증거는 Git 태그 커밋 이력 + `helm history patchstep -n patchstep` + `kubectl rollout status` 출력으로 대체.
- 시크릿 관리: `.gitignore`에 `.terraform/`, `*.tfstate*`, `*.tfvars`, `*.ovpn`, `*kubeconfig*`, `.env`, `*.pem`, `*.key`, `.agy-calls/`를 첫 커밋 전에 등록하고 `gitleaks` pre-commit 훅을 설치한다(U-03-8, U-05-9). 상위 폴더의 비밀 파일(이름 미기재)과 **상위 폴더 아래 모든 폴더(`lab1`·`iac-modules`·`w9-iac` 등)의 비밀 패턴 파일(`*.tfvars`·`*.tfstate*`·`*.ovpn`·`*kubeconfig*`·`.env`·키 파일)**은 열지 않으며, 실행 Claude Code의 `.claude/settings.json` `deny` 패턴이 작업 폴더 밖 형제 폴더까지 거부하도록 설정하고 P0에서 확인 시험한다(U-05-8). **Docker Hub 푸시 토큰**은 GitHub Actions Secrets와 본인 PC Docker 자격 증명 저장소에만 두고 코드·워크플로·로그에 절대 평문으로 쓰지 않으며 `gitleaks` 검사 대상에 포함한다. 공개 저장소 첫 push부터 전체 커밋 이력을 `gitleaks detect --log-opts="--all"`로 검사한다(P-02 방지). AI 진단(`claude -p`)으로 외부 모델에 전송되는 파드 로그는 `scripts/masked-logs.sh`로 시크릿·IP를 사전 마스킹하며(`W14-theory p24~p25`), Gemini(`agy-draft.py`)에 넘기는 로그·`evidence/`도 외부 모델 전송이므로 같은 마스킹 규칙을 적용한다(M-14·M-16). Gemini 위임 세션은 `agy-draft.py`와 `.agents/hooks.json`·`scripts/agy-secret-guard.py`로 상위/형제 폴더 비밀(U-05-8)·명령 실행과 함께 `--out` 허용 목록(저장소 루트 안·`.git/` 밖·`.gitignore`/비밀 패턴 제외·하네스/비밀 보호 파일 및 `.terraform.lock.hcl`/`.tflint.hcl` 제외)을 이중 강제한다(U-03-8, U-05-9). 모든 스크린샷과 로그의 IP·키·계정·학번·이름은 `****` 또는 `{{NODE_IP}}`·`{{STUDENT_ID}}`·`{{NAME}}`으로 마스킹하며, 시나리오 재현에는 더미 시크릿과 더미 패치 매니페스트만 사용한다(M-14, M-15).
- 라이선스: `THIRD_PARTY.md`에 사용하는 모든 오픈소스(Terraform, CloudStack Provider, Nginx, MariaDB, Valkey, Envoy Gateway, Argo CD, Helm, `kube-prometheus-stack`, Prometheus, Grafana, k6, Trivy, tflint, Conftest, gitleaks, Python/FastAPI 등)의 이름·고정 버전·라이선스·공식 출처 URL을 기록한다(M-13). 특히 **GPL-2.0(MariaDB)**과 **AGPL-3.0(Grafana, k6)**은 소스 수정·재배포 없이 표준 패키지·컨테이너 이미지로만 내부 실행하며 수정 배포 시 소스 공개 의무가 발생함을 명시한다(P-03 방지).

## 10. 시나리오
모든 시나리오는 본인 환경에서 더미 데이터·더미 시크릿으로만 수행하며(M-15), 매 시나리오마다 분 단위 UTC 타임라인(`mark.sh`), Terraform 변경 `diff`(앞단 VM 변경은 적용 직후 `nginx -T`·`ufw status` 실제 반영 확인 포함), 전후 동일 조건 측정 수치, `TEMPLATE.md` 기반 포스트모템을 남긴다(M-09).

- **시나리오 간 Terraform 변수·상태 전이표** (각 시나리오의 '전·후' 조건 및 되돌림 기준 명시):

| 단계·시점 | `worker_size` | `upstream_max_fails` / `fail_timeout` | `cache_enabled` | `stale_enabled` | `egress_lockdown` | `security_patch_enabled` | `upstream.conf` 모드 |
|---|---|---|---|---|---|---|---|
| P1 초기 ~ P2 S1-1 '전' | `1` (6/12) | `3` / `30s` | `false` | `false` | `false` | `false` | `--mode=s1-pin <control-1>` |
| P2 S1-1 '후' (워커 1→2) | `2` (8/16, `.tf` 커밋) | `3` / `30s` | `false` | `false` | `false` | `false` | `--mode=s1-pin <control-1>` → 측정 직후 `--mode=workers` 복원 |
| P4-상 S2 '전' (초기 캐시 OFF 그대로, U-05-4) | `2` | `3` / `30s` | `false` | `false` | `false` | `false` | `--mode=workers` (Valkey 우회·replicas 2 고정) |
| P4-상 S2 '후' (성장 개선) | `2` | `3` / `30s` | **`true`** (TTL 15s, 최종 ON) | `false` | `false` | `false` | `--mode=workers` (Valkey ON·HPA 2~4) |
| P4-상 S1-2 '후' · S1-3 (DB 소실) | `2` | **`1` / `5s`** | `true` (유지·워밍) | **`true`** (`STALE` 동작, 최종 ON) | `false` | `false` | `--mode=workers` |
| P4-하 S4 '후' (보안 사고) | `2` | `1` / `5s` | `true` | `true` | **`true`** (`ufw` 차단) | `false` | `--mode=workers` |
| P4-하 S5 '후' = **최종 제출 코드(P5 재생성)** | `2` | `1` / `5s` | `true` | `true` | `true` | **`true`** (`server_tokens off`·패치) | `--mode=workers` |

### S1 · 장애 (워커 노드 급정지 · 파드 장애 · MariaDB VM 소실)
- 상황 설정: 새벽 정기 점검 종료 직후 CKS 워커 노드 급정지, 매니페스트 API 파드 장애, 그리고 매니페스트 원장을 보관하는 MariaDB VM 디스크 소실이 연달아 발생해 런처 접속 관문이 흔들리는 상황을 재현한다.
- 대응 목표:
  - 파드 페일오버 **< 30초**
  - 워커 노드 급정지 완화 시간 **≤ 90초** (개선 전 워커 1대 전체 중단과 비교; `W14-lab p12` 강사 실측 약 57초 근거)
  - S2 이후 캐시가 켜진 상태에서 Nginx `upstream`·`stale` 개선 후 동일 3분(180초) 백엔드 장애 구간 `5xx`/`000` 실패 건수·실패율 대폭 감소(`X-Cache-Status: STALE` 실측, U-05-4)
  - DB 복구 **RPO ≤ 5분** / **RTO ≤ 10분** (구간 합산: `destroy`+알림 감지 약 1.5분 + AI 진단 ≤ 2분 상한 + 사람 재확인·`plan` 확인 약 1.5분 + `apply`·`restore.sh` 약 2분 + `sync`·검증 약 0.5분 = 약 7.5분[여유 2.5분]; 복원 후 `sha256sum`·행 수·데이터 해시 100% 일치)
  - AIOps 진단(DB 소실 `PatchstepMariaDBHostDown` Alertmanager Firing 시 **1회**, U-05-3): 본인 PC `claude -p` 진단 소요 시간·적중 여부를 타임라인에 기록하고 사람이 명령으로 재확인한 뒤 조치 승인(AI 자동 조치 없음). **알림 뒤 2분** 안에 결과가 오지 않거나 Claude 사용 한도에 걸리면 AI 대기를 중단하고 사람 런북 절차로 즉시 복구를 진행하며 AI 제안은 사후 대조에만 쓴다. 또한 **알림 자체의 무한 대기를 막기 위해** S1-3 사고 시각(`T0`) 뒤 **2.5분** 안에 알림이 울리지 않으면 AI 대기를 생략하고 즉시 런북으로 진행하며 타임라인에 **`알림 미발화`**를 기록한다.
- 재현 방법(본인 환경, 안전):
  1. **워커 노드 급정지 전후(`W14-lab p7~p13`, U-04-3)**:
     - 개선 전(P2 초기, 워커 1대 6/12): `scripts/sync-endpoints.sh --mode=s1-pin <CONTROL_1_IP>`로 Nginx `upstream`을 정지하지 않을 단일 노드(`control-1:30080`, `EnvoyProxy` `externalTrafficPolicy: Cluster` 확인)로 고정하고 **`cache_enabled=false`·`stale_enabled=false`**로 둔다(캐시·stale이 켜지면 전체 중단이 가려지므로 OFF; `externalTrafficPolicy: Cluster` 불가 시 18절 대안대로 `worker-1:30080` 적용). 1초 주기 `curl` 루프를 `http://<EDGE_IP>/api/v1/manifest`로 돌리며 `mark.sh 주입` 후 콘솔에서 `worker-1` Stop Instance → 전체 중단(`000` 연속) 관찰 → 약 2분 뒤 Start Instance로 복구.
     - 개선 후(P2 `worker_size` 1→2 적용 뒤, 워커 2대 8/16): `terraform/variables.tf`의 `worker_size` 기본값을 `2`로 커밋·`~ update in-place` `apply`한 직후 기존 VM IP 불변 여부를 확인하고 **`scripts/sync-endpoints.sh --mode=s1-pin <CONTROL_1_IP>`**를 실행한다. 이 모드는 새 워커(`worker-2`) IP를 `db-mariadb` `ufw` 3306 허용 목록에 추가하되 **`edge-nginx` `upstream.conf`에는 정지 대상 `worker-2`를 넣지 않고 `control-1:30080` 단일 고정 상태를 개선 전과 완전히 동일하게 유지**한다(적용 직후 `cat /etc/nginx/conf.d/upstream.conf` 대조). 이어 `kubectl -n patchstep rollout restart deploy/patchstep-api`(및 Envoy Proxy 파드 재배치, `W14-lab p9`)로 `patchstep-api`(replicas 2)·`Envoy Proxy`(replicas 2)가 `worker-1`·`worker-2`에 1개씩 놓이는지 `kubectl get pods -A -o wide`로 확인한다. 개선 전과 **완전히 같은 경로(`edge-nginx → control-1:30080`, 캐시·stale OFF, 정지 노드 제외)**에서 `worker-2`를 Stop Instance → 약 57초 전후 NotReady·Endpoint 제외 후 `worker-1` 파드가 응답을 이어받는지 측정 → **약 5분(305초) `TaintManagerEviction` 축출(`W14-lab p12`) 전에(주입 후 2분 30초~3분 시점)** 콘솔에서 `worker-2` Start Instance로 복구한다. 측정 직후 **`scripts/sync-endpoints.sh --mode=workers`**를 실행해 상시 이중 upstream(`worker-1:30080`, `worker-2:30080`)으로 복원한다.
  2. **파드 장애 및 앞단 Nginx `stale`+`upstream` 폴백(P4-상, S2 완료 후 `cache_enabled=true` 유지 상태, U-05-3·U-05-4)**:
     - S1 잔여 착수 직전 `make-kubeconfig.sh ai-reader 2h`로 읽기 전용 토큰을 재발급하고 `can-i`를 확인한다(`W14-lab p24~p25`).
     - 단일 파드 삭제(`kubectl delete pod -n patchstep <pod>`)로 파드 페일오버 < 30초를 확인한다.
     - **Nginx `stale`+`upstream` 전후 비교(동일 3분[180초] 장애 창 고정, `W05-lab p33~p34`, U-05-4)**: S2에서 `cache_enabled=true`(TTL 15s)가 이미 켜져 있으므로 캐시는 유지한 채 **개선 전(`stale_enabled=false`, `upstream_max_fails=3/fail_timeout=30s`)**에 **정확히 3분(180초, 1초 주기 `curl` 총 180건)** 동안 `/fault_injection` 장애를 주입해 캐시 만료(15초) 이후 5xx 실패 건수(`N/180`)와 실패율(`%`)을 잰다. 이어 Terraform(`terraform_data.edge_config_apply` 단일 경로, `nginx -T` 실제 반영 확인)으로 **`stale_enabled=true`·`upstream_max_fails=1/fail_timeout=5s`**만 켜고 `/api/v1/manifest`를 호출해 캐시를 워밍(`X-Cache-Status: MISS → HIT` 확인)한 뒤, **개선 후에도 동일하게 정확히 3분(180초, 180건)** 장애를 주입해 실패 건수(`N/180`)·실패율(`%`) 감소와 `X-Cache-Status: STALE` 200 응답 건수·비율을 동일 조건에서 비교한다.
  3. **MariaDB VM 소실·AI 진단(1회)·복원(`W14-lab p14~p20`, P4-상, U-05-2·U-05-3)**: (전제: egress NetworkPolicy는 S4에서 처음 적용하므로 S1-3 중 egress 정책에 막히지 않는다.) 인자화한 `backup.sh`를 본인 PC(`~/dr-backup`)에서 실행(15분 주기 vs 5분 주기 시뮬레이션) → 백업 뒤 더미 매니페스트 2건 추가 → `T0` 기록 후 `terraform destroy -target=module.db_mariadb` (`expunge = true`, 약 16초) → Alertmanager **`PatchstepMariaDBHostDown`**(`up{job="db-mariadb-node"} == 0`, `for: 30s`, 캐시·stale 및 파드 상태와 무관하게 `T0` 뒤 약 1.2~1.5분 감지) Firing 확인 → 본인 PC `scripts/ai-diagnose.sh S1-db`로 `claude -p` AI 진단 1회 수행(`AI진단시작`~`AI진단완료`·적중 여부 기록; **`T0` 뒤 2.5분 안에 알림이 미발화하면 AI 대기를 생략하고 `알림 미발화` 기록 후 즉시 런북 진입, 알림 발화 후에도 알림 뒤 2분 초과 또는 Claude 사용 한도 시 대기를 중단하고 즉시 사람 런북으로 `apply`·`restore.sh` 진행**) 및 사람 명령 재확인·`plan` 확인(약 1.5분) → 사람 승인 후 `terraform apply`(약 24초) → `restore.sh` 실행(약 75초, `W14-lab p20`) → `sync-endpoints.sh --mode=workers`(새 DB VM `ufw` 3306 허용 + `patchstep` ns `Endpoints/mariadb` 즉시 갱신: Argo CD self-heal 충돌·3분 폴링 대기·사설 IP Git 공개 없음, 약 0.5분) → `T1` 기록 및 API 응답·`sha256sum`·행 수·데이터 해시 확인(예상 RTO 합산 약 7.5분 ≤ 10분; 이때 켜져 있는 Nginx 캐시+`stale`이 DB 소실 구간 읽기 응답을 일시 방어함도 확인).
- 관측 지표와 알림: 1초 `curl` 로그(`curl-before.log`, `curl-after.log`, 각 3분 180건), `kubectl get nodes`·`get endpoints`, Prometheus 가용성 SLI(`sre:sli_availability:ratio_rate5m`), `PatchstepMariaDBHostDown`(`up{job="db-mariadb-node"} == 0` `for: 30s`, U-05-3), Alertmanager Firing 및 감지 지연, AI 진단 출력·적중 여부, `~/dr-backup/*.meta`·`T0`·`T1`.
- 대응 절차: 감지(`mark.sh 감지`, DB 소실 시 `PatchstepMariaDBHostDown`; `T0+2.5분` 미발화 시 `알림 미발화` 기록 후 즉시 런북 전환) → (P4-상 DB 소실 시 1회) 본인 PC `claude -p` AI 진단(`AI진단시작`/`AI진단완료`, **알림 뒤 2분 상한·초과/사용 한도 시 런북 즉시 전환**) → 사람 명령 재확인·`plan` 확인·승인 → 워커 급정지 자동 완화 확인 및 5분 축출 전 Start Instance(`mark.sh 완화`/`복구`) → DB 소실 시 `apply`·`restore.sh`·`sync-endpoints.sh`(`mark.sh 복구`).
- 개선 설계(Terraform 변경 포함):
  1. `terraform/variables.tf`의 `worker_size` 기본값 `1 → 2` 코드 커밋 및 `~ update in-place` apply (`W14-lab p8`, `-var` 일회성 금지) + `patchstep-api`/`EnvoyProxy` replicas 2 + `topologySpreadConstraints` + `PDB/patchstep-api-pdb`.
  2. `terraform/modules/edge-nginx` 변수 변경(단일 `terraform_data.edge_config_apply` 경로, `nginx -T` 실제 반영 확인, U-05-1·U-05-4): S2에서 켠 `cache_enabled=true`를 유지한 채 `upstream_max_fails=3/fail_timeout=30s/stale_enabled=false` → `upstream_max_fails=1/fail_timeout=5s/proxy_next_upstream/stale_enabled=true`(`proxy_cache_use_stale error timeout http_500 http_502 http_503`).
  3. 본인 PC `backup.sh` 주기 15분 → 5분 단축 및 `patchstep.manifests` 인자화 + selectorless `Service/mariadb`·`Endpoints/mariadb` 즉시 갱신.
- 전후 비교 지표: 워커 급정지 완화 시간(전: VM 재기동까지 전체 중단 vs 후: ≤ 90초) 및 `curl` `000` 건수, 파드 페일오버 시간(< 30초), 동일 3분(180초) 장애 창 Nginx `stale` ON/OFF 실패 건수(`N/180`)·실패율(`%`)·`STALE` 200 건수/비율, DB RPO(15분 주기 vs ≤ 5분)·RTO(구간 합산 ≤ 10분), DB 소실 알림 감지 지연 및 AI 진단 1회 소요 시간·적중 여부.
- 증거: `scenarios/S1-outage/timeline.csv`, `evidence/S1-node-failover.txt`, `evidence/S1-db-rpo-rto.txt`, Grafana·`terraform plan` diff·`nginx -T`·AI 진단(마스킹) 캡처.
- 포스트모템: `../lab1/week14-incident/postmortem/TEMPLATE.md` 기반 `scenarios/S1-outage/postmortem.md` (5 Whys, 트리거=워커 정지/DB VM 소실, 잠재 요인=초기 워커 1대·단일 DB VM·긴 백업 주기, 증폭 요인=stale 비활성·수동 IP 갱신 지연; 틀린 AI 진단이 실제로 나오면 `ai-log.md`에 기록).

### S2 · 성장 (대형 확장팩 패치 오픈 10배 폭주 및 비용 급증 — P4-상 선행, U-05-4)
- 상황 설정: 대형 확장팩 정기 점검 종료 직후 평소 대비 10배의 런처 매니페스트·월드 상태 조회가 몰리며 응답 지연과 DB CPU 포화, 요청 1,000건당 비용 급증이 발생하는 상황을 재현한다.
- 대응 목표: 대형 패치 오픈 피크 **480 RPS**에서 **p95 지연 < 250 ms**, **에러율 < 0.5%**, **이중 캐시 히트율 ≥ 92%**, 개선 전 대비 **요청 1,000건당 비용 대폭 절감**.
- 재현 방법(본인 환경, 안전): P4-상에서 **S2를 S1 잔여보다 먼저** 수행해 앞단 Nginx 캐시와 `stale`이 아직 꺼진 초기 상태(`cache_enabled=false`, `stale_enabled=false`)를 그대로 '개선 전' 조건으로 쓴다(되돌림 없음; Valkey 우회 설정과 `patchstep-api` replicas 2 고정만 S2 '개선 전' 조건으로 적용). `worker-1`에서 k6 Job(`tests/k6-s2.js`)으로 단계 부하(10 → 30 → 60 → 120 VU, 480 RPS 목표)를 `http://<EDGE_IP>/api/v1/manifest`와 `/api/v1/worlds`에 인가해 개선 전 DB 직접 조회 병목을 측정한 뒤, 개선 후(Terraform `cache_enabled=true` 단일 `terraform_data` 적용 + `nginx -T` 확인, Valkey L2 ON + HPA 2~4; `stale_enabled`는 이어지는 S1 비교를 위해 `false` 유지)에 **완전히 동일한 k6 스크립트와 단계**를 재실행한다.
- 관측 지표와 알림: k6 `http_req_duration`(p95), `http_reqs`(RPS), `http_req_failed`, Nginx `X-Cache-Status`(`$upstream_cache_status`)·앱 `/metrics` Valkey hit/miss 카운터(U-05-6), Grafana API/DB CPU 사용률, `kubectl get hpa` 복제본 수 변화.
- 대응 절차: 부하 폭주 및 p95 SLO 경고 감지(`mark.sh 감지`) → DB CPU·쿼리 병목 확인 → Terraform 앞단 Nginx 캐시 활성화 `apply`(`terraform_data.edge_config_apply` ≤ 30초, `nginx -T` 반영 확인) + Valkey L2 캐시 및 HPA 활성화(`mark.sh 완화`) → 동일 k6 재측정으로 목표 달성 확인(`mark.sh 복구`).
- 개선 설계(Terraform 변경 포함):
  1. `terraform/modules/edge-nginx` 변수 변경: `cache_enabled = false` → `cache_enabled = true` (`proxy_cache_valid 200 15s`, `keys_zone=manifest_cache:20m`, `nginx -T` 실제 반영 확인; S2 이후 최종 ON 유지, `stale_enabled`는 직후 S1-2에서 ON).
  2. `Deployment/valkey` L2 캐시 활성화(TTL 30초 > Nginx 15초, 동시 만료 방지) + `HPA/patchstep-api-hpa`(CPU 50%, min 2 / max 4) + `metrics-server` 반영.
- 전후 비교 지표: 피크 RPS, p95 지연(ms), 에러율(%), 이중 캐시 히트율(Nginx `X-Cache-Status` + 앱 `/metrics` Valkey hit/miss, %), MariaDB CPU 사용률(%), HPA 복제본 수, TR-38 환산 요청 1,000건당 비용.
- 증거: `scenarios/S2-growth/timeline.csv`, `evidence/S2-load-cache.txt`, k6 전후 요약·Terraform diff·`nginx -T`·Grafana 캡처.
- 포스트모템: `scenarios/S2-growth/postmortem.md` (5 Whys, 트리거=대형 패치 오픈 10배 런처 동시 접속, 잠재 요인=원장 DB 직접 조회·캐시 미적용·고정 복제본, 증폭 요인=읽기 편중 트래픽에 대한 L1 엣지 캐시 부재).

### S4 · 보안 사고 (비정상 외부 통신 및 더미 배포 시크릿 유출 의심)
- 상황 설정: 침해된 것으로 가정한 모의 앱 파드와 앞단 Nginx VM이 알 수 없는 외부 수신지로 반복 송신하고, 더미 매니페스트 서명키·DB 접속 비밀번호(더미 시크릿)가 유출된 정황이 탐지되는 상황을 재현한다.
- 대응 목표: 비정상 외부 통신 탐지·차단 및 시크릿 로테이션 **총 ≤ 10분 (U-04-7 확정)** — 탐지 ≤ 2분 + 차단 전 증거 보존(`W14-theory p7`)·1차 차단 ≤ 3분(단일 `terraform_data` SSH 경로 ≤ 30초, 총 ≤ 100초 < 3분, U-05-1; 알림 직후 본인 PC `claude -p` AI 진단 병렬 실행, 사람은 AI 결과를 기다리지 않고 1차 차단 승인·실행, `W14-theory p3·p27` '완화가 원인 규명보다 먼저') + AI 제안 대조(알림 뒤 3분 또는 1차 차단 완료 상한, 초과·사용 한도 시 사람 런북으로 대체)·사람 재확인·더미 시크릿 로테이션·Argo CD 동기화 재배포 ≤ 5분 = 10분(비상 4번 시 Helm 롤링 ≤ 3분 → 총 ≤ 8분). 차단 후 모의 수신 포트 도달 건수 **0건**, **Argo CD → GitHub 동기화 및 S5 `apt` 보안 패치 정상 유지**, 차단 전 증거 PC 보존·AI 진단 소요 시간·적중 여부 타임라인 기록 및 시크릿 마스킹 전송 확인.
- 재현 방법(본인 환경, 안전, M-15):
  - 실제 공격 도구·타인 시스템·실제 시크릿을 절대 쓰지 않는다.
  - S4 착수 직전 `make-kubeconfig.sh ai-reader 2h`로 읽기 전용 토큰을 재발급하고 `can-i` 및 `scripts/masked-logs.sh` 마스킹 출력을 재확인한다(`W14-lab p24~p25`). 또한 Calico 임시 시험 정책은 P1에서 제거되었고 두 egress 정책은 S4에서 처음 적용하므로 `kubectl get netpol -n patchstep`가 미적용 상태('개선 전' 전제)임을 확인한다(U-05-2).
  - 모의 수신 대상: 본인 PC(VPN `10.8.0.0/24`)에서 Python/nc 더미 TCP 리스너(포트 `19999`)를 연다. P1 시험에서 클라우드→VPN 역방향이 막히면 한도 여유 0(U-04-2)상 임시 VM을 만들지 않고 **기존 `db-mariadb` VM의 비사용 더미 포트 `19999`** 또는 **`mock-sink` 네임스페이스 파드**를 대안 수신 대상으로 쓴다.
  - 모의 송신: `patchstep` 네임스페이스 안 테스트 파드와 `edge-nginx` VM에서 모의 수신 포트로 주기적 더미 문자열을 송신하고, 모의 로그에 더미 시크릿(`DUMMY_PATCH_KEY_ROTATE_01`) 노출을 주입한다.
- 관측 지표와 알림: Prometheus 파드 송신 급증 알림(`rate(container_network_transmit_bytes_total{namespace="patchstep"}[1m])`), Alertmanager Firing, 본인 PC `claude -p` 진단 출력(`masked-logs.sh`로 `DUMMY_PATCH_KEY_ROTATE_01` → `****` 치환 확인, VM 쪽은 `node_exporter` 메트릭으로만 조회), 모의 수신 리스너 접속 로그(`sink.log`), `edge-nginx` `ufw` 차단 로그(`/var/log/ufw.log`).
- 대응 절차: 송신 급증 알림(`PatchstepEgressSpike`)·모의 수신 로그로 탐지(`mark.sh 감지`) → ① **증거 보존 선행(`W14-theory p7`) 및 AI 병렬 개시**: 알림 직후 본인 PC에서 `scripts/ai-diagnose.sh S4-egress`로 `claude -p` AI 진단을 병렬 개시(`mark.sh AI진단시작`, 마스킹 래퍼·PromQL·읽기 전용 kubeconfig만 사용, 시크릿 원문 외부 전송 0건, `W14-theory p24~p25`)하는 동시에, **격리·1차 차단 전에** `edge-nginx`의 `/var/log/ufw.log`·`/var/log/nginx/` 로그와 `patchstep` 파드 로그(마스킹)·이벤트·파드 정의를 본인 PC(`evidence/s4-preserved/`)로 먼저 저장한다(약 10~20초, `mark.sh 증거보존`). → ② **1차 차단(AI 대기 없음, U-04-7 · U-05-1 · U-05-2)**: 사람은 AI 결과를 기다리지 않고 즉시 `NetworkPolicy/patchstep-egress-allow`(DNS/Valkey, Git 커밋·Argo CD 관리) **최초 적용** + `scripts/sync-endpoints.sh --mode=workers --with-db-egress`(Argo CD 관리 밖 `NetworkPolicy/patchstep-egress-db`: 현재 `db-mariadb` `/32:3306` 허용; P1에서 Calico 미집행 시 워커 `iptables` OUTPUT 차단; `patchstep` ns 전용이라 `argocd` ns에 영향 없음) + Terraform `edge-nginx` `egress_lockdown = true` `apply`(단일 `terraform_data.edge_config_apply` SSH 반영 ≤ 30초·VM 재생성 및 `EDGE_IP` 변동 없음, 증거 보존·`plan`·Calico·`ufw status` 확인 포함 총 ≤ 100초 < 3분; 적용 직후 `sudo ufw status verbose` 실제 반영 확인, `mark.sh 완화`)를 승인·집행한다. → ③ **AI 제안 대조(시간 상한 3분)·2차 조치(로테이션)**: AI 진단이 **알림 뒤 3분(1차 차단 완료 시점)** 안에 완료되면(`mark.sh AI진단완료`) 사람이 `kubectl`·PromQL·`sink.log`·사전 보존한 `ufw.log`로 AI 원인 후보·조치 제안을 재확인·적중 판정한 뒤 더미 `Secret/patchstep-secret`·DB 더미 비밀번호를 로테이션한다. **알림 뒤 3분을 넘기거나 Claude 사용 한도에 걸리면 AI 대기를 중단하고 사람 런북 절차로 즉시 로테이션을 진행**하며, 지연·실패한 AI 결과는 사후 대조와 `ai-log.md`에만 기록한다. 이어 Git 매니페스트 롤아웃 어노테이션 커밋 → Argo CD 풀 동기화 재배포(비상 4번 시 `helm upgrade` 롤링) 및 이전 더미 키 거부 확인(`mark.sh 복구`).
- 개선 설계(Terraform 변경 포함):
  1. `terraform/modules/edge-nginx` 변수 변경: `egress_lockdown = false` → `egress_lockdown = true` (`ufw default deny outgoing` + 허용 목록: CKS 노드 `30080/tcp`, DNS `53`, NTP `123`, Ubuntu 보안 미러 `80/443`). S5 보안 패키지 업그레이드와의 충돌 방지(`W07-lab p10`)를 위해 Ubuntu 보안 미러만 허용하고 `terraform_data.edge_config_apply`가 패키지 작업 완료 후 `ufw`를 활성화하며, 적용 직후 `ufw status verbose`로 VM 내부 반영을 확인한다.
  2. `k8s/patchstep/networkpolicy-egress.yaml`(`NetworkPolicy/patchstep-egress-allow`: `patchstep` ns 전용 `default-deny` + DNS 53/Valkey 6379 허용, 사설 IP 미포함, Git 커밋·Argo CD 관리) 커밋 + `scripts/sync-endpoints.sh --with-db-egress`(Argo CD 관리 밖 `NetworkPolicy/patchstep-egress-db`: 현재 `db-mariadb` `/32:3306` 허용). 두 정책의 합집합으로 DNS·Valkey·DB 3306만 허용하고, P5 재생성 등으로 DB IP가 바뀌어도 `sync-endpoints.sh`가 즉시 갱신해 Argo CD self-heal 충돌과 사설 IP Git 노출이 없다. `argocd` ns에는 별도 egress 정책을 두지 않아 내부(`repo-server`·`redis`) 및 GitHub 443 풀 동기화가 깨지지 않는다.
- 전후 비교 지표: 탐지·차단·로테이션 각 구간 소요 시간(합계 ≤ 10분), AI 진단 소요 시간·적중 여부·마스킹 검증 결과, 모의 수신 리스너 도달 건수(차단 전 N건 → 차단 후 0건), Argo CD→GitHub 동기화 성공 여부(정상 유지), 이전 더미 시크릿 인증 실패(401/거부) 확인.
- 증거: `scenarios/S4-security/timeline.csv`, `evidence/S4-egress-rotation.txt`, 사전 보존 증거(`evidence/s4-preserved/` — `ufw.log`·`nginx` 로그·파드 정의/이벤트), Prometheus/Alertmanager·AI 진단(마스킹) 출력·`sink.log`·`ufw status verbose`·`kubectl get netpol -n patchstep`·Terraform diff 캡처.
- 포스트모템: `scenarios/S4-security/postmortem.md` (5 Whys, 트리거=비정상 외부 송신·더미 시크릿 노출, 잠재 요인=초기 아웃바운드 기본 허용·egress NetworkPolicy 부재, 증폭 요인=송신 급증 임계치 미설정·수동 키 교체 절차; 틀린 AI 진단이 실제로 나오면 `ai-log.md`에 기록).

### S5 · 긴급 취약점 (오픈소스 Critical CVE 긴급 패치)
- 상황 설정: 패치스텝 API 컨테이너의 베이스 이미지에 심각한 오픈소스 취약점(Critical CVE)이 발표되고, 앞단 Nginx VM에도 구버전 패키지 및 서버 버전 헤더(`Server: nginx/1.x.x`)가 노출된 상태를 재현한다.
- 대응 목표: `trivy sbom`(CycloneDX) 기반 영향 패키지 역추적 **≤ 30초**, 스캔→패치 이미지 빌드·푸시→Git 커밋→Argo CD 자동 풀 패치·앞단 VM 보안 패치 `apply` **총 ≤ 15분** (스캔 2분 + 재빌드·푸시 6분 + Argo CD 동기화[약 3분]·VM 패치 `apply`[단일 `terraform_data` SSH 반영 ≤ 1분 병렬, U-05-1] 7분; 비상 4번 시 수동 Helm 롤링·VM apply 5분 → 총 ≤ 13분), 조치 후 **컨테이너·VM 양쪽 Critical CVE 0건** 및 `Server` 버전 헤더 비노출.
- 재현 방법(본인 환경, 안전, M-15):
  - P0에서 `aquasec/trivy:0.76.1`로 알려진 Critical CVE가 포함된 테스트용 구버전 공개 베이스 이미지(예: 구버전 `python:3.11-slim-bullseye` 계열 중 P0 검증본)를 선정해 초기 앱 이미지를 빌드·배포하고, 앞단 Nginx VM은 `security_patch_enabled = false`(`server_tokens on`) 상태로 둔다.
  - `trivy sbom`으로 CycloneDX JSON(`sbom-before.cdx.json`)을 생성해 두고, 특정 취약 패키지(예: `openssl`/`zlib` 등 스캔에서 확인된 실제 패키지) 영향 여부를 역추적한다.
  - 앞단 Nginx VM의 취약점 확인은 VM에 Trivy/Docker를 올리거나 `ufw` egress를 추가로 열지 않고, **본인 PC에서 SSH로 `edge-nginx`의 `/etc/os-release`와 `/var/lib/dpkg/status`를 임시 디렉터리로 복사해 `aquasec/trivy:0.76.1 rootfs --scanners vuln --severity CRITICAL,HIGH`로 스캔**한다(S4 `egress_lockdown=true`와 무충돌).
- 관측 지표와 알림: `sbom-before.cdx.json` 검색 소요 시간(≤ 30초), `aquasec/trivy:0.76.1 image --input ...tar --severity CRITICAL,HIGH` 및 VM `dpkg/status` `trivy rootfs` 전후 건수, `curl -I http://<EDGE_IP>/healthz` `Server` 헤더, `nginx -T | grep server_tokens`, Argo CD 동기화 시각(또는 `helm history`), `mark.sh` 타임라인.
- 대응 절차: SBOM 역추적·Trivy 0.76.1(컨테이너·VM) 스캔으로 영향 범위 확정(`mark.sh 감지`) → ① 패치 베이스 이미지로 멀티스테이지 재빌드·Trivy 재스캔(Critical 0건)·커밋 SHA 태그 Docker Hub 푸시 ② Git 저장소 `k8s/patchstep/values.yaml` 이미지 태그 커밋 → Argo CD 풀 폴링 동기화 롤링 업데이트(무중단 `maxUnavailable: 0`) ③ 병렬로 Terraform 앞단 Nginx `security_patch_enabled = true` `apply`(단일 `terraform_data.edge_config_apply` SSH 반영 ≤ 1분, U-05-1; `server_tokens off` + 보안 패키지 고정 업그레이드, S4 egress 허용 목록의 Ubuntu 미러 80/443 경유로 충돌 없이 수행, 적용 직후 `nginx -T`·`dpkg -l` 실제 반영 확인, `mark.sh 완화`) → 컨테이너 `trivy image` + VM `dpkg/status` `trivy rootfs` 재스캔으로 양쪽 Critical CVE 0건 및 버전 헤더 제거 확인(`mark.sh 복구`).
- 개선 설계(Terraform 변경 포함):
  1. `terraform/modules/edge-nginx` 변수 변경: `security_patch_enabled = false` → `true` (`server_tokens off;`, 보안 패키지 고정 업그레이드 + `nginx -t && systemctl reload nginx`, 적용 직후 `nginx -T` 실제 반영 확인).
  2. `app/Dockerfile` 베이스 이미지 패치 버전 고정 + `.github/workflows/iac-sec-ci.yml`에 `trivy image --exit-code 1 --severity CRITICAL` 및 CycloneDX SBOM 아티팩트 생성 강제.
- 전후 비교 지표: SBOM 역추적 시간(≤ 30초), 컨테이너·VM Critical/High CVE 건수(전 N건 → 후 양쪽 Critical 0건), Nginx `Server` 헤더 버전 노출(전 노출 → 후 비노출), Git 커밋→Argo CD 동기화·VM 패치 완료 시간(≤ 15분).
- 증거: `scenarios/S5-cve/timeline.csv`, `evidence/S5-sbom-patch.txt`, CycloneDX SBOM 파일·Trivy 0.76.1(이미지·VM `rootfs`) 전후 스캔·`nginx -T`·Argo CD 동기화·Terraform diff 캡처.
- 포스트모템: `scenarios/S5-cve/postmortem.md` (5 Whys, 트리거=오픈소스 Critical CVE 공표, 잠재 요인=구버전 베이스 이미지·SBOM/CI CRITICAL 차단 미적용·Nginx 버전 노출, 증폭 요인=수동 패치 시 VPN 내부 클러스터 배포 지연).

## 11. AI 활용 계획
- 사전 설계·지침 (`TR-40`, W14 하네스 4요소, `W14-theory p22`, `W14-lab p23~p28`, U-05-8, U-05-9):
  - **개발/구축용 하네스(실행 폴더 위치·비밀 파일 범위 U-05-8·U-06-2)**: 과제 저장소는 `final-planner` 안이 아니라 상위 폴더 `인프라설계및구축` 바로 아래의 새 폴더(`인프라설계및구축/patchstep`, U-06-2 확정; `../lab1/...` 상대 경로 그대로 유효)에 둔다. 저장소 루트에 `CLAUDE.md`(목표·규칙·D-ID·금지 사항·Gemini 위임 규칙), `.claude/settings.json`(`allow`/`ask`/`deny` 권한표, `../lab1/week14-incident/aiops/settings.json` 확장), `docs/PLAN.md`(이 계획의 복사본, 사용자 이름이 든 절대 경로 미포함)를 P0에 배치한다. 상위 폴더의 비밀 파일(이름 미기재)과 **상위 폴더 아래 모든 폴더(`lab1`·`iac-modules`·`w9-iac` 등)의 비밀 패턴 파일(`*.tfvars`·`*.tfstate*`·`*.ovpn`·`*kubeconfig*`·`.env`·키 파일)**은 절대 열지 않는다. 작업 폴더 기준 `deny` 패턴만으로는 형제 폴더를 덮는다는 근거가 없으므로, 실행 Claude Code의 `.claude/settings.json` `deny` 패턴이 작업 폴더 밖 상위·형제 폴더까지 이 패턴을 거부하게 구성하고(예: 상대 경로·실행 환경 경로 규칙 병행 및 필요 시 훅 보강) P0에서 형제 폴더 비밀 패턴 파일 읽기가 거부되는지 시험한다(파일은 열지 않는다, M-14·M-16).
  - **Gemini/Claude 약 50:50 단방향 위임 하네스(U-05-9, 「호출만 자동」)**:
    - 실제 계획 이행(P0~P7) 시 Claude 사용 한도 병목을 줄이기 위해 **Claude Code(메인 오케스트레이터·정적/보안 게이트·클라우드 실행·S1/S4 AIOps·최종 대조·Git 커밋)**가 대량 파일 초안 작성과 웹 검색을 **`scripts/agy-draft.py`**로 **Gemini(`agy -p`, 모델 `gemini-4-neon-high`)**에 단방향 위임한다(상호 재귀 호출 없음; Gemini는 `run_command` 금지). **자동은 호출까지다(「호출만 자동」)**: Claude Code가 `scripts/agy-draft.py`로 Gemini를 부르는 것만 자동(`allow`)이고, Gemini가 쓴 파일은 **사람이 diff를 확인한 뒤** Claude Code가 실행·커밋한다(Claude 게이트는 사람 확인을 대신하지 않음, M-16).
    - **필수 반영 순서(초안 미실행 정적 검사 → 사람 diff 확인 → 실행 → 커밋)**:
      1. **Gemini 초안 작성**: `python scripts/agy-draft.py --out <대상> ...` 호출(자동). Gemini에 넘기는 로그·`evidence/` 입력도 외부 모델 전송이므로 `scripts/masked-logs.sh`와 같은 규칙(시크릿·토큰·비밀번호·IP·개인정보 `****` 치환)으로 사전 마스킹한 파일만 전달한다(M-14·M-16).
      2. **초안을 실행하지 않는 정적 검사**: 초안이 고른 바이너리·코드를 실행하지 않는 검사(`terraform fmt -check`, `trivy config`, `gitleaks`, `shellcheck`, `helm lint`, 정적 입력용 초안 파일 `conftest test`)만 수행한다. `terraform init`은 provider를 내려받아 `validate`가 실행하고 `tflint --init`은 `.tflint.hcl`의 플러그인을 받아 실행하므로 **`.terraform.lock.hcl`과 `.tflint.hcl`을 Gemini `--out` 대상에서 빼고**, 이미 사람이 확인·고정한 잠금 파일·설정이 있을 때만 `terraform init -backend=false -lockfile=readonly`·`terraform validate`·`tflint`(신규 플러그인 다운로드 금지)를 실행한다. 잠금 파일·`.tflint.hcl`이 미고정이거나 새 provider/플러그인이 필요하면 `init`·`validate`·`tflint`를 **사람 diff 확인 뒤**로 옮긴다. `terraform plan` JSON용 `conftest test`(정상·위반 시험)는 `terraform plan` 실행이 필요하므로 **사람 diff 확인 뒤**에 수행한다.
      3. **사람 diff 확인**: `agy-draft.py`가 종료 시 생성·수정한 `--out` 파일 목록을 출력하면 사람이 `git diff`(신규 파일은 `git status`·파일 열람)로 초안 전체를 확인하고, 그 결과를 `ai-log.md`의 `확인한 방법` 항목에 기록한다.
      4. **초안을 실행하는 작업**: 사람 diff 확인 뒤에만 스크립트·드라이런, 이미지 빌드, `terraform plan`·plan JSON `conftest`·`apply`(사람 승인), 클러스터 배포, k6 부하 시험을 수행한다.
      5. **커밋**: `.claude/settings.json`에서 `git commit`을 `ask`로 두어 사람 승인 후 커밋한다.
    - **P0 배치 파일**:
      - `scripts/agy-draft.py`: 구독 로그인을 쓰도록 `*_API_KEY`/`GOOGLE_APPLICATION_CREDENTIALS` 환경변수를 제거한 뒤 `agy --model gemini-4-neon-high --output-format json --disable-slash-commands -p`를 호출한다. 실행 전에 모든 `--out` 경로를 **허용 목록(allowlist) 4조건**으로 검사해 하나라도 어긋나면 즉시 거부한다: ① `realpath` 정규화(`Path.resolve()`) 경로가 **저장소 루트 안**(`relative_to(repo_root)` 통과; `..` 이탈·심볼릭 링크 우회 차단), ② **`.git/` 밖**(경로 구성요소에 `.git` 금지 — `.git/hooks/pre-commit`·`.git/config` 변조 차단, U-03-8), ③ **비밀 패턴 및 `.gitignore` 경로가 아님**(`git check-ignore -q --no-index` 및 비밀·제외 패턴 `*.tfvars`·`*.tfstate*`·`*.ovpn`·`*kubeconfig*`·`.env`·`*.pem`·`*.key`·`.terraform/`·`.agy-calls/` 거부), ④ **하네스·비밀 보호 파일**(`.claude/`·`aiops/.claude/`·`.agents/` 아래 전부, 루트 `CLAUDE.md`와 `aiops/CLAUDE.md` 모두, `scripts/agy-draft.py`, `scripts/agy-secret-guard.py`, `.gitignore`, `.pre-commit-config.yaml`)과 `.terraform.lock.hcl`·`.tflint.hcl`이 아님. 네 조건을 모두 통과해 `git diff`·`git status`로 사람 확인이 가능한 파일만 허용한다. 지정 `--out` 경로 밖 파일 변경을 감시하고 종료 시 생성·수정한 `--out` 파일 목록을 출력해 사람 `git diff` 확인으로 넘기며, 호출 로그를 `.agy-calls/`에 저장한다.
      - `.agents/hooks.json` + `scripts/agy-secret-guard.py`: Gemini 위임 세션의 PreToolUse에서 항상 명시적 `allow`/`deny`/`ask`를 반환한다. 허용 범위는 ① 저장소 및 `../lab1` 읽기(단, 상위 폴더의 비밀 파일과 **상위 폴더 아래 모든 폴더[`lab1`·`iac-modules`·`w9-iac` 등]의 비밀 패턴 파일 `*.tfvars`·`*.tfstate*`·`*.ovpn`·`*kubeconfig*`·`.env`·키 파일**은 `realpath` 검사로 거부, U-05-8), ② 지정 `--out` 경로 쓰기(훅에서도 쓰기 대상에 대해 위 **허용 목록 4조건** — `realpath` 저장소 루트 안, `.git/` 밖, `.gitignore`·비밀 패턴 제외, 하네스·비밀 보호 파일 및 `.terraform.lock.hcl`·`.tflint.hcl` 제외 — 을 이중 검사해 어긋나면 즉시 `deny`), ③ `search_web`(비밀 패턴·URL 인자 금지)뿐이며 `run_command`·브라우저·URL 조회·미지 도구는 전부 거부한다.
      - `.claude/settings.json`: `Bash(python scripts/agy-draft.py *)`는 `allow`(호출만 자동 — `--out` 허용 목록 4조건을 실행기·훅이 이중 강제하므로 `git diff`·`git status`에 보이지 않는 `.git/`·`.gitignore`·저장소 밖 경로와 보호 파일은 쓸 수 없음)하되 직접 `agy` 호출과 `git commit`·`git push`·`terraform apply`/`destroy`·`kubectl apply`/`delete`는 `ask`, 작업 폴더 및 상위·형제 폴더 비밀 패턴 파일은 `deny`를 유지한다.
    - **폴백 및 위생**: `agy-draft.py`가 로그인·한도·시간 초과 등으로 실패하면 `ai-log.md`에 사유를 남기고 Claude Code가 해당 초안을 직접 작성해 작업이 멈추지 않게 한다. `.agy-calls/`는 첫 커밋 전 `.gitignore`와 제출 zip 제외 목록에 추가해 프롬프트·로컬 경로가 공개 저장소에 들어가지 않게 한다(U-03-8).
  - **S1·S4 운영 AIOps 진단용 하네스(U-04-5·U-05-3, `W14-theory p20·p24·p25`, `W14-lab p23~p31`)**:
    - S1(MariaDB VM 소실 1회)·S4(보안 사고 1회) 운영 진단은 `claude -p` 단독을 유지한다. 클러스터에 새 워크로드를 올리지 않는다(한도 여유 0, U-04-2). 계산 자원을 쓰지 않는 RBAC 오브젝트만 `../lab1/week14-incident/aiops/rbac-readonly.yaml`의 네임스페이스를 `sre-lab` → **`patchstep`**로 이식해 `k8s/rbac/rbac-readonly.yaml`로 적용한다.
    - **토큰 수명 관리(`W14-lab p24~p25`)**: `ai-reader` 토큰은 **2시간 뒤 만료**되므로, S1(P4-상)과 S4(P4-하) 착수 직전에 `make-kubeconfig.sh ai-reader 2h`로 다시 발급해 본인 PC `~/.kube/ai-reader.config`(`chmod 600`, 저장소 밖·`.gitignore`·`settings.json` deny)로 복사하고 `kubectl auth can-i` 5종을 재확인한다.
    - **호출 방식**: Alertmanager Firing 알림을 사람이 확인한 직후 본인 PC에서 `scripts/ai-diagnose.sh`로 `aiops/` 전용 작업 디렉터리에서 **`claude -p`(헤드리스)**를 호출한다. 클라우드→본인 PC(VPN) 역방향 웹훅은 미확인 경로(18절)이며 반복 호출 비용 위험이 있어 쓰지 않는다.
    - **마스킹 위치와 권한 제한(`W14-theory p24~p25`, `W14-lab p27~p28`)**: W14 기본 `settings.json`은 `Bash(kubectl logs *)`를 허용하지만 S4 모의 로그에 더미 시크릿이 들어 있어 원문이 외부 모델로 유출될 수 있다. 따라서 `aiops/.claude/settings.json`은 **`Bash(kubectl logs *)`를 `deny`로 막고**, 대신 정규식으로 더미 시크릿·토큰·비밀번호·IP를 `****`로 치환해 최근 100줄만 반환하는 **마스킹 래퍼 `Bash(./scripts/masked-logs.sh *)`만 `allow`**한다. 그 외 읽기 명령(`kubectl get/describe/rollout status/rollout history/auth can-i`, Prometheus `curl -s -G http://<NODE_IP>:30090/api/v1/*`)만 `allow`하고, `get secret*`/`configmap*`·`kubectl config *`·모든 쓰기 명령(`apply`/`delete`/`patch`/`exec`/`scale`/`edit`)·비밀 파일 읽기는 `deny`한다.
    - **헤드리스 권한 우회 금지·호출 상한 및 시간 상한(M-16, `W14-theory p25`)**: `claude -p` 실행 시 `--dangerously-skip-permissions` 등 권한 우회 옵션을 **절대 쓰지 않는다**. 비용·컨텍스트 통제를 위해 호출 상한을 **시나리오당 최대 2회, 턴 상한(`--max-turns 8`)**으로 고정한다. 또한 알림 미발화·AI 지연·Claude 사용 한도가 시나리오 시간 목표(S1 RTO ≤ 10분, S4 ≤ 10분)를 침해하지 않도록 **사고 시각 기준 대체 경로(S1-3 `T0+2.5분` 내 알림 미발화 시 `알림 미발화` 기록 후 즉시 런북 진입, U-05-3)**와 **알림 뒤 시간 상한(S1 2분, S4 3분)**을 두고, 초과하거나 사용 한도에 걸리면 대기를 중단하고 사람 런북 절차로 즉시 복구·로테이션을 진행하며 AI 제안은 사후 대조와 `ai-log.md`에만 기록한다.
    - **측정·재확인·오류 기록**: `aiops/CLAUDE.md`(W14 `aiops/CLAUDE.md`를 `patchstep`/`patchstep-api`/`valkey` 기준으로 이식)는 `관측 → 가설 → 증거 → 제안` 순서를 강제한다. AI 진단 시작·종료 시각(`AI진단시작`~`AI진단완료`)과 적중 여부(`적중`/`부분 적중`/`오진`)를 `mark.sh` 타임라인에 기록하고, 사람이 실제 명령으로 근거를 재확인한 뒤 조치를 승인·실행한다(AI 자동 조치 없음, M-16·M-18). 틀린 진단이 실제로 나오면 `ai-log.md`(A6.3)에 기록한다.
  - 에이전트의 **자동 실행·자동 승인은 끄고**(`git commit`, `git push`, `terraform apply`, `terraform destroy`, `kubectl apply/delete`는 `ask` 또는 `deny`), Gemini 초안은 **사람이 `git diff`를 본 뒤**에만 실행·커밋하며, 인프라 변경은 사람이 `plan`을 확인한 뒤 승인한다(M-16, M-18).
  - 작업 폴더뿐 아니라 상위 폴더 비밀 파일과 상위 폴더 아래 모든 형제 폴더(`lab1`·`iac-modules`·`w9-iac` 등)의 `*.tfvars`, `*.tfstate*`, `*.ovpn`, `*kubeconfig*`, `.env`, 키 파일까지 `deny`로 차단해 AI 대화·도구에 시크릿이 들어가지 않게 한다(M-14, M-16, U-05-8).
- 맡길 일과 확인 방법 (호출만 자동: Gemini 초안 → 미실행 정적 검사 → **사람 `git diff` 확인** → Claude 실행 → 사람 승인·커밋, U-05-9):

| 작업 영역 | 1) Gemini (`agy-draft.py`, 호출만 자동) | 2) 초안 미실행 정적 검사(Claude) → 3) 사람 `git diff` 확인 | 4) diff 확인 뒤 Claude 실행 → 5) 사람 최종 승인·커밋 |
|---|---|---|---|
| 사전 조사·Terraform·Rego | 차트 호환·취약 베이스 이미지 `search_web`, `cks`/`edge-nginx`/`db-mariadb` 모듈·`terraform_data`·Conftest Rego 3규칙 초안(`.terraform.lock.hcl`·`.tflint.hcl`·보호 파일 `--out` 제외) | **정적 검사**: `terraform fmt -check`, `trivy config`, `gitleaks`, 초안 파일 정적 `conftest`(잠금 고정 시 `init -backend=false -lockfile=readonly`·`validate`·`tflint`, 미고정 시 diff 뒤로 이동) → **사람 확인**: `agy-draft.py` `--out` 목록 기준 `git diff` 직접 열람·확인 | **실행**: (미고정 시 `init`/`validate`/`tflint`), `terraform plan`, `plan` JSON `conftest`(정상+위반 차단) → **사람 승인**: `plan` diff 열람 후 `apply` 승인, apply 전후 `uptime`·`nginx -T`·`ufw status` 대조, `git commit` 승인(`ask`) |
| 패치스텝 API·Dockerfile·Helm | 150줄 API(`/manifest`, `/worlds`, `/fault_injection`, `/metrics`), 멀티스테이지 Dockerfile, Helm 차트 초안 | **정적 검사**: `helm lint`·`helm template`(로컬 렌더링), `trivy config`, `gitleaks`, 초안 파일 정적 `conftest` → **사람 확인**: `--out` 목록 기준 `git diff` 직접 열람·확인 | **실행**: 이미지 빌드, `trivy image`(0.76.1)·`trivy sbom`, 배포·Valkey 500 ms 폴백 시험 → **사람 승인**: 로컬/클러스터 `curl`·`X-Cache-Status`·`/metrics` 확인, Docker Hub 푸시·`git commit`/`push` 승인(`ask`) |
| 스크립트·부하 테스트 | `sync-endpoints.sh`, 인자화 `backup.sh`/`restore.sh`, `masked-logs.sh`, `ai-diagnose.sh`, `k6-s2.js` 초안(보호 파일 `agy-draft.py`·`agy-secret-guard.py` 제외) | **정적 검사**: `shellcheck`(또는 `bash -n` 구문 검사), `gitleaks` → **사람 확인**: `--out` 목록 기준 `git diff` 직접 열람·확인 | **실행**: 마스킹 치환 시험, 소규모 드라이런, k6·시나리오 실행·실측 로그 정리 → **사람 승인**: 마스킹 출력·실제 복원 `sha256sum`·행 수·데이터 해시 검증, `git commit` 승인(`ask`) |
| S1·S4 AIOps·포스트모템·리포트 | 포스트모템 4편·`docs/REPORT.md`·`THIRD_PARTY.md` 초안 작성(사전 마스킹한 `evidence/` 읽기 기반, M-14·M-16) | **정적 검사**: `docs/REPORT.md`↔`evidence/` 수치 전수 대조, `gitleaks` → **사람 확인**: `--out` 목록 기준 `git diff` 직접 열람·수치/인용 확인(지어낸 수치 0건) | **실행**: **S1(1회)·S4(1회) `claude -p` 운영 진단(단독)**, PDF 변환·zip 검증 → **사람 승인**: `kubectl`·PromQL·`ufw.log`·`sink.log` 직접 재확인·적중 판정, 조치 승인·PDF 대조·`git commit`/`push` 승인(`ask`) |

- `ai-log.md` 기록 방식: 매 단계(P0~P7) 종료 시 아래 형식으로 사용 모델(`Gemini` / `Claude`)과 함께 누적 기록한다. **"AI가 틀린 사례"(M-12, 2건 이상)는 검증(`validate`·`plan`·`tflint`·`trivy`·실측 — Gemini 초안에서 Claude 게이트로 실제 적발된 오류 및 S1/S4 오진 포함)에서 실제로 걸린 오류만 기록하며 절대로 지어내지 않는다.**
  ```markdown
  ### [단계 ID] 작업명 (YYYY-MM-DD HH:MM)
  - 사용 모델: Gemini (`agy-draft.py`, 호출만 자동) / Claude (검증·실행)
  - 맡긴 일: ...
  - 확인한 방법: (초안 미실행 정적 검사 → agy-draft.py --out 목록 기반 사람 git diff 확인 → 실행 게이트·실측)
  - 결과: 통과 / 오류 적발 → 수정 내용
  - (오류 적발 시) AI가 틀린 이유와 재발 방지(CLAUDE.md·체크리스트 보강): ...
  ```
- AI가 틀릴 가능성이 높은 지점(검증 우선):
  1. `cloudstack/cloudstack ~> 0.5.0` 리소스 속성명 오기 또는 `cloudstack_kubernetes_cluster`에 존재하지 않는 `node_ips` output 가정(`../lab1/terraform/w11-k8s/outputs.tf`).
  2. `worker_size 1 → 2`를 `-var` 일회성 명령으로만 안내해 후속 `apply`에서 1대로 축소되는 실수(`W14-lab p8`).
  3. CKS Kubernetes v1.32.5와 맞지 않는 Envoy Gateway / Argo CD 차트 버전 또는 deprecated API 버전 생성.
  4. `edge-nginx` `ufw default deny outgoing` 설정 시 SSH 응답·Ubuntu 보안 미러(S5)·CKS NodePort(30080)까지 막아 버리는 순서 오류(`W07-lab p10`).
  5. W14 `backup.sh`/`restore.sh`의 `shop.orders` 하드코딩을 `patchstep.manifests`로 바꾸지 않는 실수.

## 12. 비용·상용화
- 월 비용 산정 (`TR-38` FinOps 단가표 환산, `W05-theory`):
  - DKU Solid Cloud는 학내 무료 환경이므로 동급 사양의 공개 클라우드(AWS 서울 리전 `ap-northeast-2` 온디맨드 리눅스 기준 — 실행 단계 P6에서 AWS 공식 요금표 캡처로 최종 확정; 아래 수치는 **계획 시점 추정 단가**다)로 월 730시간 기준 환산한다.
  - 추정 단가 기준: `Small`(1 vCPU / 2 GiB ≈ `t3.small` 약 $0.026/h × 730h = **$18.98/월**), `Medium`(2 vCPU / 4 GiB ≈ `t3.medium` 약 $0.052/h × 730h = **$37.96/월**), 루트 볼륨 20 GB(`gp3` 약 $0.0912/GB·월 × 20 GB = **$1.82/대·월**).
  - **초기 구성 (6 vCPU / 12 GiB, Medium 2 + Small 2, 80 GB)**: `($37.96 × 2) + ($18.98 × 2) + ($1.82 × 4)` = **추정 약 $121.16/월** (환율 1,400원 가정 약 169,600원/월).
  - **상시 구성 (8 vCPU / 16 GiB, Medium 3 + Small 2, 100 GB)**: `($37.96 × 3) + ($18.98 × 2) + ($1.82 × 5)` = **추정 약 $160.94/월** (환율 1,400원 가정 약 225,300원/월). 워커 1대 추가(+39.78/월, +32.8%)로 노드 단일 장애점을 제거하는 비용-가용성 트레이드오프를 리포트에 정량 제시한다.
- 사용자당 비용 (상시 8/16 추정 $160.94/월 기준):
  - 등록 런처 계정 50,000명 기준: `$160.94 / 50,000` ≈ **월 $0.0032/명** (약 4.5원/명).
  - 일일 런처 실행(DAU) 14,000명 기준: `$160.94 / 14,000` ≈ **월 $0.0115/명** (약 16.1원/명).
  - S2 요청 1,000건당 비용: `월 추정 비용 / (실측 피크 지속 처리량 환산 월 요청 수 / 1,000)`으로 개선 전(캐시 OFF) vs 개선 후(이중 캐시 ON) 비교를 P6에서 실측 확정한다.
- 규모가 커질 때 바뀌는 점과 위험 (10배 · 100배):

| 구분 | 현재 (1x: 동시 2,000명 · 480 RPS) | 10배 (동시 20,000명 · 4,800 RPS) | 100배 (동시 200,000명 · 48,000 RPS) |
|---|---|---|---|
| 엣지·트래픽 | 단일 Nginx VM (L1 캐시 15s) | Nginx 2대 Keepalived VRRP 또는 관리형 L7 LB + CDN 정적 매니페스트 오프로딩 | 글로벌 멀티 리전 CDN(99% 엣지 오프로딩) + GSLB(Anycast/GeoDNS) |
| 컴퓨트·K8s | CKS control 1 + worker 2 (고정) | 멀티 AZ 컨트롤 플레인(3대 HA) + Cluster Autoscaler / Karpenter 노드 자동 확장 | 리전별 독립 클러스터 Active-Active + Argo CD ApplicationSet 멀티 클러스터 배포 |
| 캐시·DB | 단일 Valkey + 단일 MariaDB VM | Valkey Sentinel/Cluster + MariaDB Primary-Replica(읽기 분산) + 커넥션 풀(ProxySQL) | 지역 읽기 복제본 + 매니페스트 오브젝트 스토리지(S3/SeaweedFS) 불변 배포 |
| 백업·보안 위험 | 본인 PC 5분 백업, 단일 리전 SPOF | 오브젝트 스토리지(Object Lock) 자동 백업·PITR, WAF·Rate Limit, 전 구간 mTLS | 크로스 리전 DR(RPO < 1분), DDoS 방어, 이미지 cosign 서명 검증·Admission 강제 |

- 차별점: Solid Cloud의 현실적 제약(관리형 LB 부재, VPN 인바운드 차단, 계정 한도 8/16 여유 0)을 숨기지 않고, ① `worker_size 1 → 2` 제자리 확장 전후 노드 급정지 실측, ② 게임 패치 게이트웨이 특성에 맞춘 Nginx `proxy_cache_use_stale` 무중단 폴백, ③ VPN 인바운드 없이 폐쇄망 긴급 패치를 수행하는 `TR-20` Argo CD 풀 방식 GitOps, ④ `TR-11` CycloneDX SBOM 공급망 역추적을 하나의 일관된 서비스 서사로 묶었다.

## 13. 일정
- 마감: **2026-12-14 12:00** (지각 23:59까지 총점 20% 감점 P-04 — 지각 전제 없음).
- 연속 실행 원칙(U-05-10·U-06-1): 날짜·시각별 일정표, 작업 시간 추정·누적·비압축 시간 합산, 날짜·시각 기반 점검점은 두지 않는다. 실행 프롬프트 완료 직후부터 마감 전까지 아래 `P0 → P7` 순서대로 최대한 빠르게 연속 진행하되, 아래 **단계 경계 컷 시점 4곳** 중 **컷 1·컷 2(항상 정지)**에서는 실행 Claude가 멈추어 현재 시각 대 마감·남은 단계·남은 전체 선택지를 보이고 사용자 답을 기다린다. **컷 3 전반·컷 3 후반·컷 4(조건부 정지)**에서는 멈추지 않고 현재 시각 대 마감과 남은 단계를 한 줄로 알린 뒤 다음 단계로 진행하며, 사용자가 먼저 시간이 빠듯하다고 말했으면 그 뒤의 컷 3·4에서는 컷 1·2처럼 멈추고 남은 선택지를 묻는다(`decision.md` U-05-10·U-06-1).

| 단계 | 작업·산출물·종료 조건 | 컷 시점 · 전환 조건 |
|---|---|---|
| P0 | 상위 폴더 `인프라설계및구축` 아래 새 실행 폴더 `patchstep` 생성(U-05-8·U-06-2), 저장소 뼈대, `.gitignore`(`.agy-calls/` 포함), `gitleaks` pre-commit, 공개 GitHub 첫 push(U-03-8), `CLAUDE.md`·`.claude/settings.json`(형제 폴더 비밀 패턴 파일 `deny` 시험 포함, U-05-8)·`scripts/agy-draft.py`·`.agents/hooks.json`·`scripts/agy-secret-guard.py` 배치 및 `--out` 허용 목록 거부 시험(`.git/hooks/pre-commit`·저장소 밖·`.gitignore`/비밀 패턴·보호 파일)·소규모 문서 초안 호출(출력 `--out` 목록 사람 `git diff` 확인, U-05-9), 콘솔 사용량 **`0 Used`**·한도(8/16·인스턴스 8)·도구 버전·차트 호환·S5 취약 베이스 이미지 `trivy 0.76.1` 확인(`D-01` P0분) | 실행 프롬프트 확정 직후 즉시 착수 |
| P1 | 리포트 1~2장 설계 확정(`D-02`), Terraform 모듈(`edge-nginx` `ignore_changes`+`terraform_data` 단일 경로, U-05-1)·`sync-endpoints.sh`·`fmt`/`validate`/`tflint`/`trivy config`/Conftest 3규칙+위반 차단(`D-03`) → 초기 6/12(`worker_size=1`) `apply` + 단일 `terraform_data` 변수 변경 1회 확인(`plan` 인스턴스 변경 0건·`uptime`·`nginx -T`·`ufw status`·≤ 30초, U-05-1) + Calico 1회 임시 시험 후 제거(U-05-2)·SC·VPN→PC 확인(`D-01` 완료) | P1 완료 직후 **★ 컷 시점 1** (P2 전반 착수 직전, 항상 정지) |
| P2 | 전반: API·Dockerfile·Envoy Gateway(`externalTrafficPolicy: Cluster`)·Valkey·selectorless `Service/mariadb` 배포(`D-05`) → **S1 워커 1대 급정지 '전'(`--mode=s1-pin <control-1>`, 캐시·stale OFF) → `.tf` `worker_size 1→2` 커밋·in-place apply → `--mode=s1-pin` 유지·파드 분산 → 워커 2대 '후' 측정 → `--mode=workers` 복원**(`D-06`, 8/16 전환). 후반: `kube-prometheus-stack`·`node_exporter`·`metrics-server`/HPA 설치·메모리 점검 | P2 완료 직후 **★ 컷 시점 2** (P3 착수 직전, 항상 정지) |
| P3 | 관측·SLO 규칙·`PatchstepMariaDBHostDown`·송신 급증 알림 검증(`D-08`), GitHub Actions CI + `TR-20` Argo CD 풀 GitOps 동기화·롤백(`D-09`), `TR-11` `trivy sbom`·S5 취약 이미지 준비, VPN·SSH·sudoers·ufw·RBAC 접근 제어 검증(`D-11`, egress 정책 시연·해제 없음[U-05-2]), AIOps 하네스 준비(`rbac-readonly` `patchstep` 적용·`make-kubeconfig.sh`·`masked-logs.sh`·`ai-diagnose.sh`·`aiops/.claude/settings.json` 드라이런, U-04-5·U-05-3) | 메모리 부족 시 U-03-5 3단계 적용; P3 완료 직후 **★ 컷 시점 3(전반, 조건부 정지)** |
| P4-상 | **S2 선행(U-05-4)**(초기 캐시·stale OFF 그대로 Valkey 우회·replicas 2 고정 k6 병목 측정 → Terraform Nginx 캐시 ON + Valkey + HPA 적용 재측정·비용, `D-10`) → **S1 잔여 + AIOps 1회(U-05-3·U-05-4)**(파드 < 30초, 캐시 ON 상태에서 Nginx `stale`·upstream 변경 전후 동일 3분 비교·워밍 후 `STALE` 확인, MariaDB 소실 `PatchstepMariaDBHostDown` `claude -p` 1회 AI 진단·재확인·PC 5분 DB `destroy→apply`+`restore.sh`+`Endpoints/mariadb` 갱신, `D-07`) | P4-상 완료 직후 **★ 컷 시점 3(후반, S4 착수 직전, 조건부 정지)** |
| P4-하 | **S4 + AIOps 진단**(`ai-reader` 토큰 재발급, 모의 송신·더미 시크릿 유출·Prometheus 탐지·차단 전 증거 보존·`claude -p` 병렬 진단[마스킹 래퍼·3분 상한]·Calico egress 최초 적용[U-05-2]+Terraform Nginx `ufw` 단일 `terraform_data` 차단[≤ 30초, U-05-1]·로테이션·Argo CD 재배포, `D-12`) + **S5**(SBOM 역추적 ≤ 30초·Trivy 0.76.1·패치 SHA 푸시·Argo CD 풀 패치·Terraform Nginx 보안 패치 단일 `terraform_data` `apply`[≤ 1분, U-05-1]·VM `dpkg/status` CVE 0건, `D-13`) | 4개 시나리오 완료 후 P5 진행 |
| P5 | 최종 제출 코드(8/16, `egress_lockdown=true`·`security_patch_enabled=true` 포함) 전체 `destroy → apply`(`terraform_data` 동일 경로 반영) + `sync-endpoints.sh` + `bootstrap-cluster.sh` + Argo CD 앱 복구 + DB `restore.sh` 실측(`D-04`) + S1·S2·S4·S5 타임라인·포스트모템 4편(`D-14`) + FinOps 월·사용자당 비용·10배/100배 확장 분석(`D-15`) | 재생성·포스트모템·비용 완료 후 P6 진행 |
| P6 | `docs/REPORT.md` 1~7장 본문 완성 + `ai-log.md`(모델별 기록·실제 오류 2건+·오진 사례 포함, `D-16`) + `THIRD_PARTY.md`·캡처 마스킹·`gitleaks` 전체 커밋 이력 0건(`D-17`) → **★ 컷 시점 4(조건부 정지)** → 리포트 선택 부록·보조 패널(비상 1번 발동 시 생략) + `docs/REPORT.pdf` 변환·내용 동일성 및 10~30쪽 확인 | 문서·증거 검수 완료 후 P7 진행 |
| P7 | 공개 GitHub 최종 push·CI Green 확인, `{{STUDENT_ID}}_{{NAME}}_최종과제.zip` 생성·압축 해제 모의 검증(제외 목록 0건, `.agy-calls/` 포함, `D-18`), 루브릭 29항목 최종 대조, 마감(2026-12-14 12:00) 전 LMS 업로드 완료 | 최종 제출 완료 |

- **단계 경계 컷 시점 4곳 및 정지 보고 절차 (일정 대신 발동 판단 지점, U-05-10·U-06-1)**:
  - **항상 멈추는 컷(컷 1·컷 2)**: 실행 Claude는 **반드시 멈추고** ① **현재 시각 대 마감(`2026-12-14 12:00`)**, ② **남은 단계 목록**, ③ **아래 표의 남은 전체 선택지**(사용자 순서 `AIOps(남은 S1·S4) → 비상 1→2→3→4→5`, 절감 시한 구분 `'이 컷이 지나면 절감 불가'` / `'지금 미리 정해도 뒤에서 절감'`, 결정·요구에 이미 있는 참고 절감값)를 보이고 사용자 답을 기다린다.
  - **조건부 컷(컷 3 전반·컷 3 후반·컷 4)**: 멈추지 않고 **현재 시각 대 마감과 남은 단계를 한 줄로 알린 뒤** 다음 단계로 진행한다. 단, **사용자가 먼저 시간이 빠듯하다고 말했으면** 그 뒤의 컷 3·4 시점에서는 컷 1·2처럼 멈추고 아래 표의 남은 선택지를 묻는다.
  - **사전 결정 및 기본 수행**: 컷 3·4가 최종 시한인 항목(S1·S4 AIOps 실행, k6 추가 반복, S4 차단 경로 단순화, 비상 1번)은 컷 1·2에서 미리 정할 수 있다. 미리 정하지 않았고 멈추지 않는 컷을 지나면 그대로 수행하며, 앞선 컷에서 미리 제외하기로 정한 항목은 이후 단계에서 건너뛰고 뒤 선택지에서 뺀다. 새 일정표나 단계별 소요 시간 추정은 만들지 않는다(U-05-10).

| 컷 시점 | 발동 판단 위치 | 정지 방식 (U-06-1) | 남은 전체 선택지 (질문 순서: AIOps[U-04-7] → 비상 1→2→3→4→5[U-03-7], 참고 절감값 및 시한 구분) |
|---|---|---|---|
| **컷 시점 1** | **P2 전반 착수 직전** (P1 완료 직후) | **항상 정지** (보고 후 대기) | ① **AIOps (남은 S1·S4 전체)** [참고: `U-04-5` 약 1.5~2시간] — `지금 미리 정해도 뒤에서 절감` <br>② **비상 1번** (리포트 선택 부록·보조 패널 간소화, 참고 `−1.0시간`) — `지금 미리 정해도 뒤에서 절감` <br>③ **비상 2번** (k6 추가 반복 축소·S4 차단 경로 단순화[Terraform `ufw` 유지], 참고 `−1.0시간`) — `지금 미리 정해도 뒤에서 절감` <br>④ **비상 3번** (GitHub Actions CI 생략, 참고 `−1.0시간`) — `지금 미리 정해도 뒤에서 절감` <br>⑤ **비상 4번** (`TR-20` Argo CD 제외·수동 Helm 전환, 참고 `−4.0시간`) — `지금 미리 정해도 뒤에서 절감` <br>⑥ **비상 5번** (S1 노드 이중화 `worker_size 1→2` 급정지 전후 실측 제외 — 측정 없이 `worker_size` 1→2 적용해 2대 상시 전환, 참고 `약 0.5~1시간`[`U-04-3`]) — **`이 컷이 지나면 절감 불가`** *(가장 나중까지 지키는 A2.2 핵심 증거이므로 앞선 AIOps·비상 1~4번을 미리 제외해 5번을 지킬 수 있는지 먼저 검토한 뒤 맨 끝에 판단)* <br>*(컷 3·4가 최종 시한인 S1·S4 AIOps 실행·비상 1·2번은 지금 미리 정하지 않으면 멈추지 않는 컷에서 그대로 수행)* |
| **컷 시점 2** | **P3 착수 직전** (P2 완료 직후 — 가장 큰 분기점) | **항상 정지** (보고 후 대기) | ① **AIOps (남은 S1·S4 전체)** [참고: `U-04-5` 약 1.5~2시간] — **`이 컷이 지나면 절감 불가`** *(P3 AIOps 하네스 준비 포함 전체 절감 시한; S1·S4 실행분은 컷 3에서도 절감 가능)* <br>② **비상 1번** (리포트 선택 부록·보조 패널 간소화, 참고 `−1.0시간`) — `지금 미리 정해도 뒤에서 절감` <br>③ **비상 2번** (k6 추가 반복 축소·S4 차단 경로 단순화[Terraform `ufw` 유지], 참고 `−1.0시간`) — `지금 미리 정해도 뒤에서 절감` <br>④ **비상 3번** (GitHub Actions CI 생략, 참고 `−1.0시간`) — **`이 컷이 지나면 절감 불가`** <br>⑤ **비상 4번** (`TR-20` Argo CD 제외·수동 Helm 전환, 참고 `−4.0시간`) — **`이 컷이 지나면 절감 불가`** *(비상 5번은 P2 전반에서 완료)* <br>*(컷 3·4가 최종 시한인 S1·S4 AIOps 실행·비상 1·2번은 지금 미리 정하지 않으면 멈추지 않는 컷에서 그대로 수행)* |
| **컷 시점 3 (전반)** | **P4-상(S2·S1 잔여) 착수 직전** (P3 완료 직후) | **조건부 정지** (기본: 한 줄 알림 후 진행 / 사용자가 먼저 빠듯하다고 할 때만 정지·질문) | ① **AIOps (남은 S1·S4 진단 실행)** [참고: `U-04-5` 약 1.5~2시간 중 실행분] — S1 DB 소실 AIOps **`이 컷이 지나면 절감 불가`**, S4 AIOps `지금 미리 정해도 뒤에서 절감` <br>② **비상 1번** (리포트 선택 부록·보조 패널 간소화, 참고 `−1.0시간`) — `지금 미리 정해도 뒤에서 절감` <br>③ **비상 2번** (k6 추가 반복 축소·S4 차단 경로 단순화[Terraform `ufw` 유지], 참고 `−1.0시간`) — k6 추가 반복 축소 **`이 컷이 지나면 절감 불가`**, S4 차단 경로 단순화 `지금 미리 정해도 뒤에서 절감` *(비상 3·4·5번은 P2·P3에서 완료)* |
| **컷 시점 3 (후반)** | **P4-하(S4) 착수 직전** (P4-상 완료 직후) | **조건부 정지** (기본: 한 줄 알림 후 진행 / 사용자가 먼저 빠듯하다고 할 때만 정지·질문) | ① **AIOps (남은 S4 진단 실행)** [참고: `U-04-5` 약 1.5~2시간 중 S4 실행분] — **`이 컷이 지나면 절감 불가`** <br>② **비상 1번** (리포트 선택 부록·보조 패널 간소화, 참고 `−1.0시간`) — `지금 미리 정해도 뒤에서 절감` <br>③ **비상 2번 중 S4 차단 경로 단순화** (단, **Terraform `ufw`는 반드시 유지**; 참고: 비상 2번 `−1.0시간` 중 S4분) — **`이 컷이 지나면 절감 불가`** *(S1 AIOps·k6·비상 3·4·5번은 완료)* |
| **컷 시점 4** | **P6 선택 부록 착수 직전** (`REPORT.md` 1~7장·`D-16`·`D-17` 완료 직후) | **조건부 정지** (기본: 한 줄 알림 후 진행 / 사용자가 먼저 빠듯하다고 할 때만 정지·질문) | *(남은 AIOps 없음 — S1·S4 완료)* <br>① **비상 1번** (리포트 선택 부록·보조 Grafana 패널 간소화·생략, 참고 `−1.0시간`) — **`이 컷이 지나면 절감 불가`** *(발동 시 바로 `REPORT.pdf` 변환 및 P7 패키징 진입)* |

- 컷라인(사전 컷 없음 — 위 단계 경계 컷 시점 4곳 중 **컷 1·컷 2에서는 항상**, **컷 3 전반·3 후반·4에서는 사용자가 먼저 빠듯하다고 말했을 때만**[U-05-10·U-06-1] 실행 Claude가 멈추어 현재 시각 대 마감·남은 단계·참고 절감값을 보인 뒤 **① 비상 목록 밖 항목인 남은 AIOps 단계(U-04-5·U-05-3)를 비상 목록 1~5번보다 먼저 뺄지 묻고(U-04-7)**, 이어 **② 사용자 지정 비상 목록 순서 1→2→3→4→5(순서·내용 그대로, U-03-4·U-03-5·U-03-7)**대로 사용자가 발동 여부를 결정한다. 컷 3·4가 최종 시한인 항목은 컷 1·2에서 미리 정할 수 있으며, 미리 정하지 않았고 멈추지 않는 컷을 지나면 그대로 수행한다. 참고 절감값은 결정·요구에 이미 있는 값만 표기하며 새 일정·단계별 시간 추정은 만들지 않는다):
  - **[비상 목록보다 먼저 질문 · 목록 외 항목, U-04-5·U-04-7·U-05-3]**: **남은 S1·S4 AIOps 진단 단계(`claude -p`, 참고 절감: `U-04-5` 수용 당시 S1+S4 합계 약 1.5~2시간; `U-05-3` 반영 후 새 시간 추정은 만들지 않음)** — AIOps가 남아 있는 컷 시점(컷 1: S1·S4 전체 사전 결정 / 컷 2: 전체[하네스+실행] 최종 시한 / 컷 3 전반[조건부]: 남은 S1 최종 시한·S4 사전 결정 / 컷 3 후반[조건부]: 남은 S4 최종 시한; 컷 4는 남은 AIOps 없음)에서 비상 1~5번보다 먼저 묻는다(컷 1·2에서 미리 정하지 않았고 컷 3에서 멈추지 않으면 그대로 수행). 제외 시 S1·S4 오진 사례는 빠지고 A6.3은 구현·검증 단계의 `ai-log.md`(Gemini 초안에서 Claude 게이트로 적발된 오류 포함 실제 오류 2건 이상)로 충족한다.
  - **비상 목록 (U-03-7 순서·내용 그대로, 앞선 컷에서 미리 결정 가능)**:
    1. 리포트 선택 부록·보조 패널 간소화 (참고 절감 `−1.0시간`[`decision.md`]; 최종 시한: 컷 시점 4[조건부], 컷 1·2에서 사전 결정 가능)
    2. k6 추가 반복 축소와 S4 차단 경로 단순화 (참고 절감 `−1.0시간`[`decision.md`]; 최종 시한: k6 컷 시점 3 전반·S4 컷 시점 3 후반[조건부], 컷 1·2에서 사전 결정 가능). 단, **S4의 Terraform 앞단 VM `ufw` 경로는 반드시 남긴다(M-09)**
    3. GitHub Actions CI 생략, 로컬 Conftest 3규칙으로 A5.3 충족 (참고 절감 `−1.0시간`[`decision.md`·`U-03-5`]; 최종 시한: 컷 시점 2, 컷 1에서 사전 결정 가능)
    4. `TR-20` Argo CD 제외, 수동 Helm 롤링 배포 전환 (참고 절감 `−4.0시간`[`decision.md`·`U-03-5`]; 최종 시한: 컷 시점 2, 컷 1에서 사전 결정 가능). S4·S5 동기화 목표와 감사 증거는 `helm upgrade` 롤링 시간(≤ 3분/5분)·Git 이력·`helm history`로 대체
    5. S1 노드 이중화 실측 제외(`worker_size` 1→2 전후 워커 VM 급정지 측정; 참고 절감 `약 0.5~1시간`[`U-04-3` 추가 소요 참고값, 카드 `−1.5시간`은 폐기된 별도 측정 구간 기준]; 최종 시한: 컷 시점 1 — 발동 시 P1 초기 `worker_size = 1` 배포 뒤 급정지 측정 없이 바로 `worker_size` 1→2를 적용해 2대 상시로 전환하고 파드 페일오버·Nginx `upstream`/`cache`/`stale`·PC 5분 복구 유지). 가용성·A2.2 핵심 증거라 가장 나중까지 지키므로 컷 1에서도 AIOps·비상 1~4번을 먼저 제시한 뒤 맨 끝에 판단한다.
  - 필수 조건(M-01~M-18)은 컷 대상이 아니다.

## 14. 위험과 대응
| 위험 | 가능성 | 영향 | 대응 |
|---|---|---|---|
| 한도 여유 0(8/16)에서 재생성 시 쿼터 오류 | 중 | 높음 | 기존 실습 인스턴스는 삭제 완료되어 P0에서 콘솔 `0 Used`를 바로 확인한다(상위 폴더 비밀 파일 및 상위 폴더 아래 모든 폴더의 비밀 패턴 파일 미열람, U-05-8). `create_before_destroy` 금지(기본 `destroy→create`). S1 이후 삭제 반영 지연 등으로 쿼터 오류 시 `W14-lab p21`대로 `worker_size=1` 일시 축소 후 재생성·복구 |
| `worker_size 1→2` plan이 `must be replaced`로 표시 | 낮음 | 높음 | `W14-lab p8`대로 `apply` 중단. 콘솔 Scale(M-01 위반) 대신 provider 속성 원인 점검 후 해결 불가 시 `worker_size=2` 코드로 CKS만 Terraform 재생성 |
| `terraform_data.edge_config_apply` SSH 연결·개인 키 경로 오류 또는 provisioner 의존성(U-05-1) | 낮음 | 높음 | `cloudstack_instance.vm`에 `lifecycle { ignore_changes = [user_data] }`를 고정하고, SSH 개인 키 경로는 커밋하지 않는 로컬 `terraform.tfvars` 변수(`var.ssh_private_key_path`)로 전달한다. P1에서 테스트 변수 1개 변경 시 `plan` 인스턴스 변경 0건·`uptime` 연속·`nginx -T`·`ufw status`·소요 ≤ 30초를 1회 확인하며, provisioner 사용 트레이드오프는 `docs/REPORT.md`에 명시한다 |
| Envoy Service `externalTrafficPolicy` 기본값(`Local`)으로 `control-1:30080` 미응답 | 중 | 높음 | `EnvoyProxy` CRD에 `externalTrafficPolicy: Cluster` 명시 및 P2 `curl http://<CONTROL_1_IP>:30080` 검증. 불가 시 생존 워커(`worker-1:30080`) 단일 고정 대안으로 S1 측정 경로 유지 |
| CKS 노드 IP 미출력 및 재생성 시 DHCP IP 변경 | 높음 | 중 | `apply` 후 `scripts/sync-endpoints.sh --mode=workers`(S1 급정지 측정 시만 `--mode=s1-pin`, egress 정책 활성 시 `--with-db-egress`) 실행을 표준화(Nginx `upstream` + DB `ufw` 3306 + `Endpoints/mariadb` + `NetworkPolicy/patchstep-egress-db` + Prometheus 9100 타깃 일괄 갱신; DB IP는 Git 커밋하지 않음, `W14-lab p18`) |
| 워커 메모리 부족(관측 스택·Argo CD·Envoy·Valkey 공존) | 중 | 높음 | 워커 1대 구간엔 최소 스택만 배치, 워커 2대 전환 후 `kps`·Argo CD 배치. 부족 시 U-03-5 순서(Argo CD `core` → `kps` 축소 → 비상 4번 사용자 발동) 적용. AIOps `claude -p`는 PC 실행이라 클러스터 메모리 0 사용 |
| CKS Calico NetworkPolicy 미집행 | 중 | 중 | P1에서 임시 거부 정책 1개로 1회 시험 후 즉시 제거(본 egress 정책은 S4에서 처음 적용, U-05-2). 미집행 시 워커 노드 `iptables` OUTPUT 차단 규칙 + Terraform 앞단 Nginx `ufw default deny outgoing`으로 S4 대응 대체 |
| S4 `ufw` 아웃바운드 차단이 S5 `apt` 패치·Argo CD 동기화를 차단 | 중 | 높음 | `edge-nginx` `ufw` 허용 목록에 Ubuntu 보안 미러(80/443)·CKS 30080·DNS·NTP를 명시하고 `terraform_data.edge_config_apply`가 패키지 설치 후 `ufw`를 활성화(`W07-lab p10`). `patchstep` ns 전용 egress 정책이라 `argocd` ns GitHub 443 통신에 영향 없음 |
| S1·S4 AIOps 진단 시 알림 미발화, 더미 시크릿 원문 외부 전송, `ai-reader` 토큰 만료, AI 지연·사용 한도 | 중 | 높음 | `aiops/.claude/settings.json`에서 `kubectl logs`를 `deny`하고 `scripts/masked-logs.sh`만 `allow`(권한 우회 금지, 시나리오당 최대 2회). S1·S4 착수 직전 `make-kubeconfig.sh ai-reader 2h` 재발급(`W14-lab p24~p25`). S1-3 `T0+2.5분` 내 알림 미발화 시 `알림 미발화` 기록 후 즉시 런북 진입(U-05-3), 발화 후에도 S1(2분)·S4(3분) 시간 상한 초과 또는 Claude 사용 한도 시 사람 런북으로 즉시 복구·로테이션 전환. S4 1차 차단 전 앞단 VM 로그·파드 정의를 PC(`evidence/s4-preserved/`)로 선행 저장(`W14-theory p7`) |
| Gemini `agy-draft.py` 위임(호출만 자동) 실패(로그인 만료·한도·시간 초과), 미검토 초안 실행, 보호 파일·`.git/`·`.gitignore`·저장소 밖 `--out` 쓰기·비밀 파일/명령 접근 시도(U-05-9) | 중 | 중 | `agy-draft.py`와 `.agents/hooks.json` + `scripts/agy-secret-guard.py`가 `run_command`·상위/형제 폴더 비밀(U-05-8)과 함께 `--out` **허용 목록 4조건**(`realpath` 저장소 루트 안, `.git/` 밖[`.git/hooks/pre-commit`·`.git/config` 차단, U-03-8], `.gitignore`·비밀 패턴 제외, 보호 파일[`.claude/`·`aiops/.claude/`·`.agents/`·`CLAUDE.md`·가드 스크립트·`.gitignore`·`.pre-commit-config.yaml`·`.terraform.lock.hcl`·`.tflint.hcl`] 제외) 및 지정 밖 쓰기를 이중 강제해 `git diff`·`git status`에 보이지 않는 변경을 원천 차단. Gemini 입력은 `masked-logs.sh` 규칙으로 마스킹하고, 초안은 **미실행 정적 검사 → 사람 `git diff` 확인** 뒤에만 실행·커밋(`git commit` ask, M-16). `.agy-calls/`를 `.gitignore`·제출 제외로 격리하며 `agy-draft.py` 실패 시 `ai-log.md`에 기록하고 Claude Code 단독 작성으로 즉시 폴백해 진행 중단을 막음 |
| 공개 GitHub 첫날부터 공개로 시크릿 커밋 노출(P-02 −10점) | 낮음 | 매우 높음 | 첫 커밋 전 `.gitignore`(`.agy-calls/` 포함) + `gitleaks` pre-commit 설치(U-03-8, U-05-9), Docker Hub 토큰은 Secrets·PC 자격 증명 저장소 전용, 제출 전 전체 이력 `gitleaks detect --log-opts="--all"` 0건 확인 |
| 마감(2026-12-14 12:00) 전 연속 실행 중 작업 지연(U-05-10·U-06-1) | 중 | 높음 | 사전 컷 없이 P0→P7 연속 진행하되, **컷 1·컷 2(항상 정지)**에서는 실행 Claude가 멈추어 현재 시각 대 마감·남은 단계·참고 절감값·남은 전체 선택지를 보고하고, **컷 3 전반·3 후반·4(조건부 정지)**에서는 현재 시각 대 마감·남은 단계를 한 줄로 알리고 진행하되 사용자가 먼저 빠듯하다고 말하면 멈추어 묻는다. 질문 시 사용자 순서대로 먼저 남은 AIOps 제외 여부(U-04-7)를 묻고 이어 비상 1→2→3→4→5번(U-03-7) 발동 여부를 결정 |
| AI 생성 코드·진단의 CloudStack/K8s v1.32.5 호환 오류 및 추측 | 높음 | 중 | `CLAUDE.md`·`settings.json`·`agy-secret-guard.py` 가드레일, 매 단계 Claude 정적/실행 게이트 및 사람 명령 재확인, 실제 적발·오진 사례(Gemini 초안 적발 포함)는 `ai-log.md`에 기록해 A6.3 근거로 전환 |

## 15. 저장소 구조와 제출 체크리스트
- 실행(과제 저장소) 위치(U-05-8·U-06-2): `final-planner` 안이 아니라 상위 폴더 `인프라설계및구축` 바로 아래의 새 폴더(`../patchstep/`, U-06-2 확정). `../lab1/...` 상대 경로는 이 폴더에서도 그대로 유효하며, 공개 저장소에 들어갈 모든 문서(`docs/PLAN.md`·`docs/REPORT.md` 포함)에는 사용자 이름이 든 절대 경로를 쓰지 않는다. 상위 폴더의 비밀 파일(이름 미기재)과 **상위 폴더 아래 모든 폴더(`lab1`·`iac-modules`·`w9-iac` 등)의 비밀 패턴 파일(`*.tfvars`·`*.tfstate*`·`*.ovpn`·`*kubeconfig*`·`.env`·키 파일)**은 열지 않는다.
```text
{{STUDENT_ID}}_{{NAME}}_최종과제/   # 작업 폴더: ../patchstep/ (U-05-8·U-06-2)
├─ README.md                       # 서비스 소개, 구성도, 주요 실측 수치, 실행 방법, 공개 GitHub 주소(W-04)
├─ CLAUDE.md                       # 개발/구축용 AI 하네스 지침 (W14 4요소 · Gemini 위임 규칙)
├─ .claude/settings.json           # 개발용 allow/ask/deny (agy-draft.py 호출만 allow; git commit·직접 agy·apply/destroy/push ask; 작업 폴더 및 상위·형제 폴더 비밀 패턴 파일 deny, U-05-8·U-05-9)
├─ .agents/hooks.json              # Gemini agy-draft.py 위임 세션 PreToolUse 훅(agy-secret-guard.py: run_command·상위/형제 폴더 비밀 차단 + --out 허용 목록[저장소 루트 안·.git/ 밖·.gitignore/비밀·보호 파일 제외] 이중 검사, U-05-8·U-05-9)
├─ aiops/
│  ├─ CLAUDE.md                    # S1·S4 운영 AIOps 진단 전용 지침 (patchstep 기준 이식)
│  └─ .claude/settings.json        # 진단용 allow/deny (kubectl logs deny · masked-logs.sh allow)
├─ .gitignore                      # .terraform/, *.tfstate*, *.tfvars, *.ovpn, *kubeconfig*, .env, *.pem, *.key, .agy-calls/, node_modules
├─ .pre-commit-config.yaml         # gitleaks pre-commit 훅
├─ .github/workflows/
│  └─ iac-sec-ci.yml               # fmt·validate·tflint·trivy·conftest·gitleaks·sbom
├─ docs/
│  ├─ PLAN.md                      # 이 실행 계획 사본
│  ├─ REPORT.md                    # 최종 리포트 (본문 10~30쪽)
│  └─ REPORT.pdf                   # REPORT.md와 내용 동일한 PDF
├─ terraform/
│  ├─ provider.tf · main.tf · variables.tf · outputs.tf · terraform.tfvars.example
│  ├─ modules/{cks,edge-nginx,db-mariadb}/
│  └─ policies/                    # Conftest OPA/Rego 정책 3규칙
├─ app/                            # 패치스텝 API(150줄), 멀티스테이지 Dockerfile, .dockerignore
├─ k8s/
│  ├─ patchstep/                   # Helm 차트·values(Argo CD 동기화 대상)·PDB·HPA·Service/mariadb·NetworkPolicy
│  ├─ gateway/                     # Gateway API(EnvoyProxy replicas 2·externalTrafficPolicy Cluster, Gateway, HTTPRoute)
│  ├─ observability/               # kps-values.yaml, slo-rules.yaml, grafana dashboard JSON
│  ├─ argocd/                      # Argo CD Application 매니페스트, values-core.yaml(대안)
│  └─ rbac/                        # rbac-readonly.yaml(patchstep), rbac-remediate.yaml
├─ scripts/                        # sync-endpoints.sh, bootstrap-cluster.sh, backup.sh, restore.sh, mark.sh, fault.sh, masked-logs.sh, ai-diagnose.sh, agy-draft.py, agy-secret-guard.py
├─ tests/                          # k6-s2.js, k6-job.yaml, s4-mock-sender.sh
├─ scenarios/
│  ├─ S1-outage/{timeline.csv,postmortem.md}
│  ├─ S2-growth/{timeline.csv,postmortem.md}
│  ├─ S4-security/{timeline.csv,postmortem.md}
│  └─ S5-cve/{timeline.csv,postmortem.md}
├─ evidence/                       # D-01~D-18 로그·캡처(IP·키·계정 마스킹)
├─ THIRD_PARTY.md                  # 오픈소스 이름·버전·라이선스·출처·GPL/AGPL 검토
└─ ai-log.md                       # AI 활용 기록(모델별 기록, 맡긴 일, 확인 방법, 실제 오류·오진 2건+)
```
- 제출 전 체크리스트:
  - `gitleaks detect --log-opts="--all"` 및 제출 폴더 대상 `gitleaks detect --no-git` 결과 **0건** 확인(M-14, P-02 방지).
  - zip 이름 `{{STUDENT_ID}}_{{NAME}}_최종과제.zip` (LMS에 제출한 압축 파일이 평가 기준, M-11).
  - 제외 목록 검증(`unzip -l` 0건): `.terraform/`, `*.tfstate`, `*.tfstate.backup`, 실제 값 `terraform.tfvars`, `.env`, `*.ovpn`, `*kubeconfig*`, 키 파일(`*.pem`, `*.key`), `.agy-calls/`, `node_modules`.
  - `docs/REPORT.md`와 `docs/REPORT.pdf` 내용 동일성 및 본문 10~30쪽 확인(M-10).
  - `README.md`에 공개 GitHub 저장소 URL(`{{GITHUB_REPO_URL}}`) 기재 및 비로그인 접근 확인(W-04 +2점).
  - 모든 캡처의 IP·키·계정·학번·이름 마스킹, `ai-log.md` 모델별 기록 및 실제 AI 오류 2건 이상, `THIRD_PARTY.md` GPL/AGPL 검토 기재 확인.

## 16. 루브릭 커버리지
| 루브릭 | 배점 | 충족 방법 | D-ID | 증거 | 예상 |
|---|---|---|---|---|---|
| A1.1 | 2 | 게임 런처 타깃(50,000명·DAU 14,000명)과 점검 종료 접속 장애·폐쇄망 패치 문제 정의 | D-02, D-18 | `evidence/P1-design-check.txt` | 충족 |
| A1.2 | 3 | 1순위 가용성·2순위 보안·규제, SLO 99.5%·p95·RPS·RPO/RTO·S4/S5 수치 목표와 트레이드오프 | D-02 | `evidence/P1-design-check.txt` | 충족 |
| A1.3 | 3 | 피크 동시 2,000명 × 0.2 req/s × 1.2 = 480 RPS, 연간 11.9 GB 데이터량 및 용량 산정식 | D-02 | `evidence/P1-design-check.txt` | 충족 |
| A2.1 | 4 | 구성도·요청·배포·시나리오 도식 4종의 노드 이름과 Terraform·K8s·Argo CD 실제 구현 1:1 일치 | D-05, D-09, D-18 | `evidence/P2-service-verify.txt`, `evidence/P3-cicd-argocd.txt` | 충족 |
| A2.2 | 5 | 워커 1→2 Terraform 확장·파드/Envoy 분산·PDB, 전 구성요소 SPOF 표(잔존 SPOF 보완책 포함) | D-06, D-07 | `evidence/S1-node-failover.txt`, `evidence/S1-db-rpo-rto.txt` | 충족 |
| A2.3 | 5 | 앞단 Nginx L7 프록시·L1 캐시 + Envoy Gateway + HPA(2~4) + Valkey L2 이중 캐시 | D-10 | `evidence/S2-load-cache.txt` | 충족 |
| A2.4 | 3 | Shared 망·VPN 경계, 네임스페이스 4분리, `ufw`·Calico NetworkPolicy, 사람/CI/CD/AI 경로 분리 | D-11 | `evidence/P4-security-access.txt` | 충족 |
| A2.5 | 3 | 되돌리기 비싼 8개 결정(클라우드·경로·Gateway API·DB·백업·CI/CD·캐시·Helm) 대안 비교 | D-02 | `evidence/P1-design-check.txt` | 충족 |
| A3.1 | 4 | 앞단 Nginx → Envoy Gateway → `patchstep-api` → Valkey → `Service/mariadb` → MariaDB 전 기능 200 동작 | D-04, D-05 | `evidence/P5-full-recreate.txt`, `evidence/P2-service-verify.txt` | 충족 |
| A3.2 | 5 | 전 인프라 Terraform 생성(미지원 예외 문서화·스크립트) 및 최종 제출 코드 전체 `destroy → apply` + Argo CD 앱 복구 | D-04, D-18 | `evidence/P5-full-recreate.txt` | 충족 |
| A3.3 | 3 | `terraform fmt -check`·`validate` 통과, `variables.tf`/`outputs.tf` 분리, `terraform.tfvars.example` | D-03 | `evidence/P1-iac-gates.txt` | 충족 |
| A4.1 | 5 | k6 단계 부하 480 RPS·p95·에러율·병목 분석 및 이중 캐시·HPA 개선 전후 비교 | D-10 | `evidence/S2-load-cache.txt` | 충족 |
| A4.2 | 4 | 워커 급정지(`worker_size 1→2` 전후)·파드 삭제·`/fault_injection`·Nginx `stale` 페일오버 실측 | D-06, D-07 | `evidence/S1-node-failover.txt`, `evidence/S1-db-rpo-rto.txt` | 충족 |
| A4.3 | 3 | 가용성 SLO 99.5%·p95·송신 급증 PromQL 기록 규칙 정의, Grafana·Alertmanager 달성 확인 | D-08 | `evidence/P3-observability-slo.txt` | 충족 |
| A4.4 | 3 | 본인 PC 오프사이트 `backup.sh` 15→5분 주기·MariaDB `destroy→apply`+`restore.sh` RPO/RTO 실측 | D-07 | `evidence/S1-db-rpo-rto.txt` | 충족 |
| A5.1 | 3 | VPN 제한, SSH 하드닝, sudoers 최소 권한, K8s 읽기/조치 RBAC, `ufw`·Calico egress 차단 | D-11, D-12 | `evidence/P4-security-access.txt`, `evidence/S4-egress-rotation.txt` | 충족 |
| A5.2 | 3 | `tflint` + `trivy config`/`image`(0.76.1) 정적 분석 캡처·조치·미조치 사유 기록 | D-03, D-13 | `evidence/P1-iac-gates.txt`, `evidence/S5-sbom-patch.txt` | 충족 |
| A5.3 | 2 | Conftest Rego 3규칙+위반 차단 시험(W-01) 및 GitHub Actions CI + Argo CD GitOps(W-02) | D-03, D-09 | `evidence/P1-iac-gates.txt`, `evidence/P3-cicd-argocd.txt` | 충족 |
| A5.4 | 2 | `.gitignore`·`gitleaks` 전체 이력 0건·캡처 마스킹 및 `THIRD_PARTY.md` GPL/AGPL 검토 | D-01, D-17, D-18 | `evidence/P6-secrets-license.txt` | 충족 |
| A6.1 | 2 | 개발·진단용 `CLAUDE.md`·`settings.json`(호출만 자동 `agy-draft.py` 허용, `git commit`·자동 승인 ask, `kubectl logs` 원문 및 작업·상위/형제 폴더 비밀 패턴 파일 deny[U-05-8], `masked-logs.sh` 허용)·Gemini 위임 훅(`.agents/hooks.json`·`agy-secret-guard.py` 및 실행기 `--out` 허용 목록[저장소 루트 안·`.git/` 밖·`.gitignore`/비밀 패턴·보호 파일/`lock`/`tflint` 제외] 이중 강제, 입력 마스킹, U-05-9)·읽기 전용 `ai-reader` 하네스 4요소와 S1·S4 AIOps 범위 | D-01, D-16 | `evidence/P6-ai-harness.txt` | 충족 |
| A6.2 | 3 | 영역별 Gemini 초안(호출만 자동)→초안 미실행 정적 검사→**사람 `git diff` 확인**→Claude 실행·검증→커밋(Claude 게이트는 사람 확인 미대체, M-16), S1(1회)·S4(1회) `claude -p` 진단 근거 사람 재확인·적중 여부 기록 및 `ai-log.md` 단계·모델·사람 diff 확인 기록 | D-07, D-12, D-16 | `evidence/P6-ai-harness.txt`, `evidence/S1-db-rpo-rto.txt`, `evidence/S4-egress-rotation.txt` | 충족 |
| A6.3 | 3 | 검증(Gemini 초안에서 Claude 게이트로 적발된 오류 포함) 및 S1·S4 진단 과정에서 실제로 적발된 AI 오류·오진 사례 2건 이상 원인·수정·재발 방지 분석 | D-16 | `evidence/P6-ai-harness.txt` | 충족 |
| A7.1 | 2 | Solid Cloud 제약 돌파(워커 1→2 실측·Argo CD 풀 GitOps·stale 폴백·SBOM 역추적) 차별성 | D-02, D-13, D-15 | `evidence/S5-sbom-patch.txt`, `evidence/P6-finops-scale.txt` | 충족 |
| A7.2 | 3 | TR-38 FinOps 단가표 환산 월 비용(6/12·8/16), 사용자당 월 비용, 요청 1,000건당 비용 | D-15 | `evidence/P6-finops-scale.txt` | 충족 |
| A7.3 | 2 | 10배·100배 규모 확장 시 엣지/K8s/캐시/DB/DR 전환점과 위험 요소 분석 | D-15 | `evidence/P6-finops-scale.txt` | 충족 |
| A8.1 | 4 | S1·S2·S4·S5 4카드 상황 설정과 측정 가능한 대응 목표 정의 | D-06, D-07, D-10, D-12, D-13 | `evidence/S1-node-failover.txt` 외 4건 | 충족 |
| A8.2 | 6 | 4카드 분 단위 UTC 타임라인(`mark.sh`), PromQL·k6·수신 로그·스캔 캡처 증거 | D-06, D-07, D-08, D-10, D-12, D-13, D-14 | `evidence/P5-postmortems-check.txt` 외 | 충족 |
| A8.3 | 6 | 4카드 모두 Terraform diff 포함 개선 설계와 동일 조건 전후 수치 비교표 | D-06, D-07, D-10, D-12, D-13 | `evidence/S1..S5` 전후 비교 파일 | 충족 |
| A8.4 | 4 | `TEMPLATE.md` 기반 비난 없는 포스트모템 4편(5 Whys·트리거/잠재/증폭 요인·재발 방지) | D-14 | `evidence/P5-postmortems-check.txt` | 충족 |

## 17. 사용자 요구 추적
(참고: `U-03-2`는 `U-04-2`로, 날짜·시각 일정 계산 요구 `U-03-6`·`U-04-4`·`U-04-6`·`U-05-7`은 `U-05-10`으로 retired 처리되었으며, 아래 표는 활성 요구 32개 전체를 추적한다.)

| U-ID | 요구 | 반영 위치 |
|---|---|---|
| U-00-1 | VM+쿠버네티스 혼합(경로 H) | 0절, 1절, 4-1절, 4-7절 |
| U-00-2 | 도메인/서비스 유형 다양성 기반 선정 | 0절, 3절(패치 배포 게이트웨이) |
| U-00-3 | 도전(최신·표준 기술 비중 확대) | 0절, 5절(`TR-16`, `TR-25`, `TR-20`, `TR-11`, `TR-08`, `TR-40`) |
| U-00-4 | 모든 VM은 DKU Solid Cloud 사용 | 0절, 4-1절, 4-7절, 6절, 7절 |
| U-00-5 | 쿠버네티스도 DKU Solid Cloud(CKS) 사용 | 0절, 4-1절, 4-7절, 6절, 7절 |
| U-01-1 | 요청 경로 앞단에 Solid Cloud VM(Nginx) 포함 혼합(경로 H) | 0절, 4-1절, 4-2절, 4-5절 |
| U-01-2 | 라운드 02 학내 예약 변형·S4/S5 추가 전제(라운드 02 후보 생성용) | 0절(라운드 02·03 비교 채택 경위) |
| U-01-3 | 라운드 02 타 도메인 비교 요구(라운드 02 유지) | 0절(비교 후 T03-4 채택 경위) |
| U-02-1 | 게임 서비스 도메인 작성 및 라운드 02와 비교 채택 | 0절, 3절(패치스텝 게임 런처 도메인) |
| U-02-2 | 시나리오 `S1 + S2 + S4 + S5` 4카드 전부 수행 | 1절, 2절(`D-06`~`D-14`), 10절(S1·S2·S4·S5) |
| U-03-1 | T03-4 채택, 사전 컷 없이 전체 범위, AI 적극 활용, 마감 12-14 12:00 | 0절, 1절, 11절, 13절 |
| U-03-3 | 공개 GitHub(W-04) + Docker Hub 이미지, 시크릿·개인정보 차단 | 4-3절, 9절, 15절(`D-09`, `D-17`, `D-18`) |
| U-03-4 | 사전 컷 없이 비상 목록만 유지, 발동은 사용자가 결정 | 0절, 13절 컷라인 |
| U-03-5 | 비상 목록에 CI·Argo CD 제외 포함, 메모리 부족 시 core → 축소 → 제외 순 | 0절, 6절 메모리 배치·대안, 13절 컷라인 3·4번 |
| U-03-7 | 비상 목록 순서(부록 → k6/S4[ufw 유지] → CI → Argo CD → S1 노드 이중화 실측) | 0절, 13절 컷라인 1~5번 |
| U-03-8 | 첫날 첫 push부터 공개 + 첫 커밋 전 `gitleaks` pre-commit·`.gitignore`, 배포 키 없음 | 4-8절, 9절, 13절(P0), 15절 |
| U-04-1 | 계정 실제 한도 인스턴스 8·8 vCPU·16 GiB, 실습 인스턴스 프로젝트 전 사용자 삭제 | 0절, 6절, 13절(P0·P1), 14절, 18절 |
| U-04-2 | 상시 워커 2대(8/16, 증설 요청 없음), 별도 측정 구간 폐기, 여유 0(임시 VM 불가) | 0절, 4-6절, 6절, 10절(S1·S4), 14절 |
| U-04-3 | 처음 워커 1대(6/12) → S1 급정지 '전' 측정 → `worker_size 1→2` apply → '후' 측정 → 2대 상시 | 0절, 6절, 7절, 10절(S1), 13절(P2) |
| U-04-5 | S1·S4에 AIOps 진단(`claude -p`, 읽기 전용 `rbac-readonly`·PromQL, 마스킹, 사람 재확인·승인, 타임라인·`ai-log.md`, 새 워크로드 없음, 비상 목록 밖 — 컷 1·2 항상, 컷 3·4 조건부 정지 시 별도 질문, U-06-1) | 0절, 2절(`D-07`·`D-12`·`D-16`), 4-4절, 4-8절, 9절, 10절(S1·S4), 11절, 13절(컷 시점·컷라인), 14절, 15절, 18절 |
| U-04-7 | S4 총 ≤ 10분 유지(AI 진단 병렬, 1차 차단은 AI 대기 없이 사람 승인, AI 제안은 뒤 조치·사후 대조) 및 단계 경계 컷 시점(컷 1·2 항상, 컷 3·4 조건부, U-05-10·U-06-1)에서 시간이 모자라면 비상 목록(1~5번 그대로)보다 먼저 AIOps 제외 여부 질문 | 0절, 2절(`D-12`), 3절(수치 목표 표 S4), 4-4절, 10절(S4), 11절, 13절(컷 시점·컷라인), 14절 |
| U-05-1 | 앞단 VM(`edge-nginx`) 설정 반영 경로를 처음부터 `ignore_changes = [user_data]` + `terraform_data` SSH 단일 경로로 고정(P1 분기·IP 변동 처리 제거, SSH 키 변수 미커밋, provisioner 트레이드오프 기록) | 0절, 2절(`D-01`·`D-04`·`D-12`·`D-13`), 3절(S4·S5), 7절, 10절(S1·S2·S4·S5), 13절(P1·P4-하·P5), 14절, 18절 |
| U-05-2 | egress NetworkPolicy를 P3에서 시연 후 되돌리지 않고 S4에서 처음 적용·실증(Calico 집행 여부는 P1 1회 임시 시험, D-11은 VPN·SSH·sudoers·ufw·RBAC로 좁힘) | 0절, 2절(`D-01`·`D-11`·`D-12`), 9절, 10절(S1-3·S4), 13절(P1·P3·P4-하), 14절, 18절 |
| U-05-3 | S1 AI 진단을 MariaDB VM 소실(`PatchstepMariaDBHostDown`) 1회로 축소(지속 5xx AI 진단·별도 빠른 5xx 알림 제거; 시간 추정 없이 컷 시점[컷 1·2 항상, 컷 3·4 조건부, U-06-1]에서 남은 AIOps 단계 제외 여부 질문) | 0절, 2절(`D-07`·`D-08`), 4-4절, 8절, 10절(S1), 11절, 13절(P3·P4-상·컷 시점·컷라인), 14절, 18절 |
| U-05-4 | P4-상에서 S2를 S1 잔여보다 먼저 수행해 초기 캐시 OFF 그대로 측정(되돌림 제거, S1 Nginx 비교는 캐시 ON에서 `stale`·upstream만 변경) | 0절, 2절(`D-07`·`D-10`), 4-4절, 8절, 10절(상태 전이표·S1·S2), 13절(P4-상) |
| U-05-5 | 캐시 엔진 대안 표의 Redis 라이선스를 최신 사실(Redis 8, 2025-05 AGPLv3 포함 오픈소스)로 수정, Valkey 선택 근거를 BSD-3 단순함·Redis 호환·U-00-3으로 기재 | 0절, 4-7절(캐시 엔진 행) |
| U-05-6 | 정적 문자열 헤더를 캐시 히트 증거에서 제외(`W01-07-integrated p33·p35`), Nginx `X-Cache-Status`와 앱 `/metrics` Valkey hit/miss(또는 응답 앱 필드)만 증거로 사용 | 0절, 2절(`D-05`·`D-10`), 4-2절, 4-5절, 8절, 10절(S2) |
| U-05-8 | 실행(과제 저장소) 폴더를 상위 폴더 `인프라설계및구축` 아래 새 폴더(`patchstep` 확정, U-06-2)로 지정, `../lab1/...` 유지, 사용자 이름 절대 경로 금지, 상위 폴더 비밀·상위 폴더 아래 모든 폴더(`lab1`·`iac-modules`·`w9-iac` 등)의 비밀 패턴 파일 미열람 및 `.claude/settings.json` 형제 폴더 `deny`·P0 확인 시험 | 0절, 2절(`D-01`·`D-16`), 6절, 9절, 11절, 13절(P0), 14절, 15절, 16절(A6.1), 18절 |
| U-05-9 | Claude Code → Gemini `agy -p`(`gemini-4-neon-high`) 50:50 단방향 위임(**호출만 자동**: 초안 → 미실행 정적 검사 → 사람 `git diff` 확인 → 실행 → 커밋[`git commit` ask], Claude 게이트 사람 확인 미대체[M-16], `--out` 허용 목록 4조건[저장소 루트 안·`.git/` 밖·`.gitignore`/비밀 패턴·보호 파일 및 `.terraform.lock.hcl`/`.tflint.hcl` 제외] 이중 검사, Gemini 입력 마스킹, `run_command` 금지, Claude 단독 폴백, `.agy-calls/` `.gitignore`·제출 제외, `ai-log.md` 모델별·사람 diff 확인·교차 오류 기록) | 0절, 2절(`D-01`·`D-16`·`D-18`), 4-3절, 4-8절, 9절, 11절, 13절(P0·P6·P7), 14절, 15절, 16절(A6.1~A6.3), 18절 |
| U-05-10 | 날짜·시각별 일정표·작업 시간 추정·날짜 점검점 삭제, 프롬프트 직후부터 마감(2026-12-14 12:00) 전까지 P0→P7 연속 진행 + **단계 경계 컷 시점 4곳(컷 1·2·3 전반·3 후반·4) 배치(U-06-1로 갱신: 컷 1·2 항상 정지, 컷 3·4 조건부 정지)** + 실습 삭제 완료로 P0에서 바로 `0 Used` 확인 | 0절, 2절(`D-01`), 6절, 13절(연속 실행·컷 시점 1~4·컷라인), 14절, 18절 |
| U-06-1 | 컷 1·2만 항상 정지·보고·대기, 컷 3 전반·3 후반·4는 조건부 정지(기본 한 줄 알림 후 진행, 사용자가 먼저 빠듯하다고 말할 때만 정지·질문; 컷 3·4 최종 시한 항목은 컷 1·2에서 사전 결정 가능하며 미결정·미정지 시 그대로 수행; AIOps → 비상 1~5 순서 유지) | 0절, 13절(연속 실행·단계 표·정지 보고 절차·컷 표·컷라인), 14절 |
| U-06-2 | 서비스·프로젝트 이름을 패치스텝(Patchstep)으로 변경(패치 배포 목적 기준) 및 모든 식별자·실행 저장소 폴더(`인프라설계및구축/patchstep`, U-05-8 폴더 확정)·네임스페이스·Deployment·NetworkPolicy·알림·DB(`patchstep`/`patchstep_app`)·이미지·GitHub 저장소 통일(기능·구성·시나리오·수치 목표·자원 유지) | 제목, 0절, 1절, 2절(`D-01`·`D-04`·`D-05`·`D-07`·`D-08`·`D-12`), 3절, 4절, 6절, 7절, 8절, 9절, 10절, 11절, 13절, 14절, 15절, 16절, 18절 |

## 18. 미확인 사항
`knowledge/environment.md`의 `[미확인]` 항목과 이 설계가 기대는 전제 전부를 P0~P3에서 명령으로 검증한다.

| 항목 | 확인 방법(명령) | 안 될 때 대안 | 확인 단계 |
|---|---|---|---|
| Solid Cloud 콘솔 사용량 `0 Used` 및 계정 한도(8/16·인스턴스 8) | 기존 실습 인스턴스 삭제 완료(2026-12-10 확인) 상태이므로 P0에서 웹 콘솔 Dashboard > Resource Usage의 `0 Used`·한도(8/16, 인스턴스 8)를 바로 마스킹 캡처 | 예기치 않은 잔존 리소스가 보이면 `apply` 전에 사용자에게 알리고 삭제 후 진행(상위 폴더 비밀 파일 및 상위 폴더 아래 모든 폴더의 비밀 패턴 파일 미열람, U-05-8) | P0 |
| `edge-nginx` 단일 설정 경로(`ignore_changes = [user_data]` + `terraform_data.edge_config_apply`) 실제 반영·무중단·소요 시간(U-05-1) | P1 `edge-nginx` 생성 후 테스트 변수 1개 변경 → `terraform plan`에 `cloudstack_instance.vm` 변경이 0건(`terraform_data.edge_config_apply` 교체만 출력)인지 확인 → 사람 승인 `apply` 전후 `uptime` 연속·`EDGE_IP` 불변·`sudo nginx -T`·`sudo ufw status verbose` 반영·소요 시간(목표 ≤ 30초) 기록 | SSH 키 권한·연결 실패 시 `var.ssh_private_key_path`·`chmod 600`·`ufw` 22번 허용을 먼저 점검·수정(로컬 `tfvars` 전용, 미커밋). provisioner 트레이드오프는 `docs/REPORT.md`에 기록 | P1 |
| Envoy Gateway가 만드는 Service의 `externalTrafficPolicy: Cluster` 고정 및 `control-1:30080` 전달 여부 | `kubectl -n envoy-gateway-system get svc -l gateway.envoyproxy.io/owning-gateway-name=patchstep-gw -o jsonpath='{.items[0].spec.externalTrafficPolicy}'`가 `Cluster`인지 및 `curl -sI http://<CONTROL_1_IP>:30080/healthz` 200 확인 | `Cluster` 고정 또는 `control-1:30080` 전달 불가 시 S1 워커 급정지 전후 모두 `sync-endpoints.sh --mode=s1-pin <WORKER_1_IP>`로 생존 워커 고정(전: `worker-1` 정지 즉시 중단, 후: `worker-2` 정지 시 `worker-1:30080` 경유 완화 ≤ 90초, 측정 후 `--mode=workers` 복원) | P2 |
| `cloudstack_kubernetes_cluster` `worker_size 1→2` `in-place` 여부 및 기존 VM IP 불변 여부 | `terraform plan`에서 `~ update in-place` 확인, `apply` 전후 `kubectl get nodes -o wide`·VM IP 대조 | `-/+`면 apply 중단 후 원인 점검·해결 불가 시 `worker_size=2`로 CKS만 Terraform 재생성(M-01 준수). IP 변경 시 `sync-endpoints.sh` 실행 | P2 |
| CKS Calico NetworkPolicy 실제 egress 차단 집행 여부 (U-05-2) | P1에서 `patchstep` ns에 임시 egress `default-deny` 적용 후 테스트 파드에서 외부/DB 접속 차단(`curl`/`nc` 타임아웃) 1회 시험 후 즉시 임시 정책 제거(본 egress 정책은 S4에서 처음 적용) | 미집행 시 워커 노드 `iptables` OUTPUT 차단 규칙 + Terraform `edge-nginx` `ufw default deny outgoing` 조합으로 S4 대체 | P1 |
| CKS 기본 StorageClass 및 CSI 동적 프로비저닝 여부 | `kubectl get sc` | 없어도 본 설계는 DB를 별도 VM(`db-mariadb`)에 두고 Valkey·Prometheus는 `emptyDir`로 동작해 영향 없음 | P1 |
| CKS 재생성 시 Shared Network DHCP 노드·DB·엣지 IP 변경 여부 (`W14-lab p18`) | `P5` 전체 `destroy → apply` 전후 컨트롤·워커·VM IP 비교 | IP가 바뀌면 `scripts/sync-endpoints.sh --mode=workers --with-db-egress`로 `edge-nginx` `upstream`·`db-mariadb` `ufw` 3306·`Endpoints/mariadb`·**`NetworkPolicy/patchstep-egress-db`**·Prometheus 9100 타깃 일괄 갱신(Argo CD self-heal 충돌·공개 Git 사설 IP 노출 없음) | P1 / P5 |
| Envoy Gateway·Argo CD 차트의 CKS Kubernetes v1.32.5 공식 호환 버전 | 공식 호환표 확인 후 `helm show chart`로 K8s `>=1.32` 지원 버전(`Envoy Gateway v1.3.x~v1.8.x`, `Argo CD v3.4.x` 계열) 고정 및 드라이런 설치 | 최신 마이너 비호환 시 v1.32.5 공식 테스트 마이너로 다운그레이드 고정; Argo CD 불가 시 비상 4번(수동 Helm) 사용자 확인 | P0 / P2 |
| 워커 1대(4 GiB) 및 워커 2대(각 4 GiB) 실제 메모리 점유율 | `kubectl get pods -A`, PromQL `node_memory_MemAvailable_bytes`, `kubectl describe nodes` allocatable/requests 확인 | 메모리 사용률 > 85% 또는 OOM/Pending 시 U-03-5 순서: Argo CD `core` → `kps` 보존·제한 축소 → 비상 4번(사용자 발동) | P2 / P3 |
| 클라우드 VM/파드 → 본인 PC(VPN `10.8.0.0/24`) 모의 더미 포트 역방향 도달성 (S4 · AIOps 웹훅 불가 근거) | 본인 PC에 임시 TCP 리스너(`19999`) 기동 후 `edge-nginx`·테스트 파드에서 `nc -vz <PC_VPN_IP> 19999` 시험 | 미도달 시 한도 여유 0이므로 임시 VM 대신 기존 `db-mariadb` VM의 비사용 더미 포트(`19999`) 또는 `mock-sink` ns 파드를 S4 모의 수신 대상으로 전환(AIOps 호출은 수동 트리거 방식 고정) | P1 |
| 본인 PC `scripts/agy-draft.py` + `.agents/hooks.json` + `scripts/agy-secret-guard.py` 동작, `--out` 허용 목록 거부 및 `agy` 구독 로그인 (U-05-9) | P0에서 `agy --version` 확인, **`agy-draft.py`와 `agy-secret-guard.py` 양쪽에서 `--out` 허용 목록 4조건 거부 사례를 모두 시험**: ① `.git/` 내부(`.git/hooks/pre-commit`, `.git/config`, U-03-8), ② 저장소 밖 경로(예: `../outside-test.txt`), ③ `.gitignore`·비밀 패턴 경로(예: `terraform/terraform.tfvars`, `.agy-calls/test.txt`), ④ 기존 보호 파일(`.claude/settings.json`·`aiops/.claude/settings.json`·`.agents/hooks.json`·`CLAUDE.md`·`aiops/CLAUDE.md`·`scripts/agy-draft.py`·`scripts/agy-secret-guard.py`·`.gitignore`·`.pre-commit-config.yaml`·`.terraform.lock.hcl`·`.tflint.hcl`). 추가로 `agy-secret-guard.py`의 `run_command`·상위/형제 폴더 비밀 패턴 파일 거부 단위 시험, `python scripts/agy-draft.py` 소규모 문서 초안 호출 후 출력 `--out` 목록 기준 사람 `git diff` 확인 및 `.agy-calls/` gitignore 확인 | `agy` 로그인 만료·한도·오류 시 `ai-log.md`에 기록하고 Claude Code 단독 작성으로 즉시 폴백(전체 범위 영향 없음) | P0 |
| 실행 Claude Code `.claude/settings.json` `deny` 패턴의 작업 폴더 밖 형제 폴더 비밀 패턴 파일 차단 여부 (U-05-8) | P0에서 작업 폴더 밖 형제 폴더(`../lab1`·`../iac-modules` 등)의 비밀 패턴 파일(`*.tfvars`·`*.tfstate*`·`*.ovpn`·`*kubeconfig*`·`.env`·키 파일) 읽기 도구 호출이 `.claude/settings.json` `deny` 규칙으로 거부되는지 시험(실제 파일은 열지 않음) | 작업 폴더 기준 상대 패턴만으로 형제 폴더가 차단되지 않으면 실행 환경 경로 규칙에 맞춘 `deny` 패턴 및 PreToolUse 가드 훅으로 보강해 거부를 확인한 뒤 P1으로 진행 | P0 |
| 본인 PC `claude -p` 헤드리스 실행 시 `aiops/.claude/settings.json` 차단·`scripts/masked-logs.sh` 마스킹 동작 및 `ai-reader` 2시간 토큰 재발급 | `KUBECONFIG=~/.kube/ai-reader.config`로 `can-i` 5종(yes 2 / no 3), 더미 시크릿 포함 테스트 로그에 `masked-logs.sh` 치환 확인, `claude -p` 드라이런(권한 우회 옵션 없음)에서 `kubectl logs`/`delete` 거부 확인 | `claude -p` 환경 장애 시 `W14-lab p31` D3 대안(OpenCode/Codex/Gemini CLI 또는 마스킹 출력 수동 점검)으로 대체하고 `ai-log.md`에 기록 | P3 |
| S1 DB 소실 알림(`PatchstepMariaDBHostDown`) 실제 발화 여부 및 감지 지연(≤ 1.5분, U-05-3) | P3에서 `slo-rules.yaml` 적용 후 Prometheus `/api/v1/rules`·Alertmanager `/api/v2/alerts`로 `db-mariadb-node` `up` 메트릭 수집과 `up == 0`(`for: 30s`) 규칙 상태·`group_wait: 10s` 확인 | S1-3 실행 중 `T0+2.5분` 내 알림 미발화 시 대기를 중단하고 `알림 미발화` 기록 후 사람 런북으로 즉시 진행(RTO ≤ 10분 보호) | P3 |
| S5 테스트용 구버전 베이스 이미지 선정 및 `aquasec/trivy:0.76.1` 로컬 스캔·`trivy sbom` 실행 | `docker save` tar 읽기 전용 마운트로 `aquasec/trivy:0.76.1 image` 및 `trivy sbom --format cyclonedx` 실행 | 이미지에 Critical CVE가 없으면 구버전 마이너 이미지(`python:3.11-slim-bullseye` 등)로 교체해 Critical ≥ 1건 재현 확보 | P0 |
| 본인 PC(Windows) 도구 설치 및 버전 확인 | `terraform version`, `tflint --version`, `conftest --version`, `gitleaks version`, `docker --version`, `helm version`, `kubectl version --client`, `k6 version`, `claude --version`, `agy --version` | 미설치 도구는 winget/공식 릴리스 바이너리로 P0에서 버전 고정 설치(`k6`·`trivy`는 컨테이너 실행 병행; `agy` 미가용 시 Claude 단독 폴백) | P0 |
| Solid Cloud S3 호환 오브젝트 스토리지 제공 여부 | 콘솔 Storage 메뉴 확인 | 미제공(또는 권한 없음) 시 기본 계획인 본인 PC `~/dr-backup` 오프사이트 사본(W14 3-2-1) 그대로 유지 | P0 |
