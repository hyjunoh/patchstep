# 포스트모템: S4 보안 사고 (비정상 외부 송신 · 더미 시크릿 노출 · 1차 차단 · 로테이션)

작성자: {{NAME}} / 작성일: 2026-12-12 / 시나리오: S4
원칙: 사람이 아니라 시스템과 절차를 본다(비난 없는 포스트모템). 수치는 실측값만 쓴다.

## 1. 상황과 목표
- 상황: `patchstep` 네임스페이스에 침해 모의 파드(`s4-mock-sender`, 초당 약 2 MiB 송신·첫 줄 더미 키 이름 노출)와 `edge-nginx` VM 비정상 송신(초당 1 KiB → `mock-sink` NodePort `31999`)을 동시 주입하고, `PatchstepEgressSpike` 탐지 → 차단 전 증거 보존 ∥ AIOps 병렬 진단 → 1차 송신 차단(Calico `NetworkPolicy` 2종 + `edge-nginx` `ufw` `egress_lockdown`) → DB 비밀번호·Secret 3키 로테이션·Argo CD 재배포를 수행했다.
- 영향: 차단 전까지 모의 수신 파드(`mock-sink`)에 파드 발신 157건(건당 2 MiB)·엣지 발신 187건(건당 1 KiB)이 전달됐고 파드 로그 첫 줄에 더미 키 이름이 기록됐다. 1차 차단 완료(`21:48:50Z`) 이후 수신은 0건으로 완전 차단됐으며, 차단·로테이션 뒤 API `/healthz`(`{"status":"ok","db":"ok","valkey":"ok"}`)와 `/api/v1/manifest?nocache=1` 200·Argo CD·Ubuntu 미러 80 경로는 모두 정상을 유지했다.
- 목표(SLO 또는 RTO/RPO): 탐지 ≤ 2분, 차단 전 증거 보존, AI 진단 병렬 실행(≤ 3분 상한, 대기 없음), 1차 차단 ≤ 3분, 2차 로테이션·재배포 ≤ 5분, 총 대응(감지→재배포) ≤ 10분, 차단 후 수신 0건, 신/구 자격증명 대조 통과.

## 2. 분 단위 타임라인 (UTC)
`scenarios/S4-security/timeline.csv`와 `evidence/S4-egress-rotation.txt`의 UTC 시각을 `T0 = 2026-12-11T21:45:42Z` 기준으로 정리한다.

| 시각(UTC) | 경과(분) | 사건 | 행위자 | 근거(로그 또는 캡처 경로) |
|---|---|---|---|---|
| 2026-12-11T21:45:42Z | 0.0 | 주입 (`s4-mock-sender` 2 MiB/s·더미 키 이름 노출 + `edge-nginx` 1 KiB/s; `21:45:45Z` `sink.log` 수신 시작) | 사람 승인 / Claude(`s4-mock-sender.sh`) | `scenarios/S4-security/timeline.csv`, `evidence/S4-egress-rotation.txt` |
| 2026-12-11T21:46:43Z | 1.0 | 감지(알림 Firing, `PatchstepEgressSpike{pod="s4-mock-sender"}`, pending `21:46:13Z` +31초; `timeline.csv` 기록 `21:46:54Z` +1.2분) | Prometheus | `evidence/S4-egress-rotation.txt`, `scenarios/S4-security/timeline.csv` |
| 2026-12-11T21:46:57Z | 1.3 | AI진단시작 (`S4-egress` 1/2회; `ai-diagnosis-1.md` 시작 표기 `21:46:56Z`) — 차단과 병렬 | AIOps(`claude -p`) | `scenarios/S4-security/ai-diagnosis-1.md`, `scenarios/S4-security/timeline.csv` |
| 2026-12-11T21:47:26Z | 1.7 | AI진단완료 (소요 30초, `exit=0`, 1순위 가설·런북 순서 일치) | AIOps(`claude -p`) | `scenarios/S4-security/ai-diagnosis-1.md`, `scenarios/S4-security/timeline.csv` |
| 2026-12-11T21:47:32Z | 1.8 | 증거 보존 1차 시도 실패 (`edge` `/etc/nginx` tar 절대 경로 심볼릭 링크를 Windows Git Bash가 미생성 → 약 40초 지연) | Claude(`s4-preserve.sh`) | `evidence/S4-egress-rotation.txt`, `ai-log.md` |
| 2026-12-11T21:48:10Z | 2.5 | 증거보존 완료 (스크립트 수정 후 `21:48:02Z` 재실행 8초, 원본 41개 + 마스킹 사본·`SHA256SUMS.txt`, 차단 전 보존) | Claude(`s4-preserve.sh`) | `scenarios/S4-security/timeline.csv`, `evidence/s4-preserved/SHA256SUMS.txt` |
| 2026-12-11T21:48:18Z | 2.6 | 1차 차단 ① `NetworkPolicy/patchstep-egress-allow` 선적용 (`21:48:17.9Z`, 0.2초) → 파드 송신 수신 0건 | 사람 승인 / Claude | `evidence/S4-egress-rotation.txt` |
| 2026-12-11T21:48:25Z | 2.7 | 1차 차단 ② `sync-endpoints.sh --mode=workers --with-db-egress` 완료 (`21:48:24.7Z`, 7초, `patchstep-egress-db` `/32:3306` 적용) | 사람 승인 / Claude | `evidence/S4-egress-rotation.txt` |
| 2026-12-11T21:48:50Z | 3.1 | 완화 — 1차 차단 완료 (Terraform `egress_lockdown=true` apply `21:48:44.7Z~21:48:49.4Z` 4.8초, Conftest 9/9) → 엣지 수신 0건 | 사람 승인 / Claude | `scenarios/S4-security/timeline.csv`, `evidence/S4-egress-rotation.txt` |
| 2026-12-11T21:51:07Z | 5.4 | 2차 조치 — DB 비밀번호·`Secret/patchstep-secret` 3키 로테이션 종료(소요 6초, 값 비출력) | 사람(`s4-rotate-db-password.sh`) | `evidence/S4-egress-rotation.txt` |
| 2026-12-11T21:51:57Z | 6.3 | 재배포 완료 (커밋 `4e1d26c` push `21:51:35.7Z` → `refresh=normal` → `Synced/Healthy` 22초, `egress-allow` 인수) | 사람 승인 / Argo CD | `evidence/S4-egress-rotation.txt` |
| 2026-12-11T21:52:33Z | 6.9 | 복구 (신/구 토큰·DB 접속·Ubuntu 미러 200 검증 및 모의 송신 정리 완료) | 사람 / Claude | `scenarios/S4-security/timeline.csv`, `evidence/S4-egress-rotation.txt` |

감지 지연 = 감지(`21:46:43Z`) - 주입(`21:45:42Z`) = 1.0분(61초, 목표 ≤ 2분 충족; `timeline.csv` 기록 `21:46:54Z` 기준 1.2분), 완화 시간 = 완화(`21:48:50Z`) - 감지(`21:46:43Z`) = 2.1분(2분 7초, 목표 ≤ 3분 충족), 총 중단 시간 = 해당 없음(서비스 중단 없음, 별도 연속 `curl`은 미실시; 총 대응 시간 감지→재배포 완료 = 5.2분 = 5분 14초, 목표 ≤ 10분 충족; 주입→복구 기록 = 6.9분 = 6분 51초)

## 3. 증거
| 구분 | 내용 | 경로 |
|---|---|---|
| 로그 | 주입·탐지·보존·차단·로테이션·검증 전 과정 및 차단 전후 `sink.log` 집계 | `evidence/S4-egress-rotation.txt` |
| 지표 캡처 | Grafana 화면 캡처 없음 (Prometheus `/api/v1/alerts` 및 `sink.log` 건수 집계로 갈음) | 없음 (수치는 `evidence/S4-egress-rotation.txt` 1·5절) |
| 알림 | Alertmanager UI 캡처 없음 (Prometheus `/api/v1/alerts` 5초 조회 텍스트로 갈음) | 없음 (`evidence/S4-egress-rotation.txt` 1절) |
| 증거 보존 · 진단 | 마스킹 사본(`evidence/s4-preserved/`, `.env` 2건 제외, 원본 41개는 저장소 밖)·해시·타임라인·AI 진단 | `evidence/s4-preserved/SHA256SUMS.txt`, `scenarios/S4-security/timeline.csv`, `scenarios/S4-security/ai-diagnosis-1.md`, `docs/reviews/P4-S4-gemini-review.md` |

## 4. 조치와 설계 변경
- 임시 조치(완화): 증거 보존 완료 직후 AI 결과를 기다리지 않고 ① `helm template … -s templates/networkpolicy-egress.yaml --set networkPolicy.egress.enabled=true | kubectl apply -f -`로 `patchstep-egress-allow`를 즉시 선적용하고, ② `scripts/sync-endpoints.sh --mode=workers --with-db-egress`로 `patchstep-egress-db`(`/32:3306`)를 열어 DB 경로를 유지한 뒤, ③ Terraform `egress_lockdown=true`를 4.8초에 적용해 `edge-nginx` 아웃바운드를 `default deny`로 잠갔다.
- 영구 조치:
  1. `k8s/patchstep/values.yaml`에 `networkPolicy.egress.enabled: true`와 `podAnnotations: { patchstep/secret-rotated-at: "2026-12-11T21:51:07Z" }`를 커밋(`4e1d26c`)하고 `argocd.argoproj.io/refresh=normal` 어노테이션으로 22초 만에 재배포·정책 인수(prune 없음)를 마쳤다(교차 검토 S-01·S-03).
  2. `terraform/variables.tf`의 `egress_lockdown` 기본값을 `false → true`로 영구 커밋(`4e1d26c`)했고, 사용자가 별도 터미널에서 `scripts/s4-rotate-db-password.sh`로 MariaDB 비밀번호와 `Secret/patchstep-secret` 3키(`DB_PASSWORD`·`SIGNING_KEY`·`DEPLOY_TOKEN`)를 값 비출력으로 교체했다.
  3. `scripts/s4-preserve.sh`에서 Windows 심볼릭 링크 오류 경고 처리와 마스킹 사본 `*.env`·`*.env.*` 제외를 반영했다.

```diff
# k8s/patchstep/values.yaml (커밋 4e1d26c)
-podAnnotations: {}
+podAnnotations: { patchstep/secret-rotated-at: "2026-12-11T21:51:07Z" }
 networkPolicy:
   egress:
-    enabled: false
+    enabled: true
```

```diff
# terraform/variables.tf (커밋 4e1d26c)
 variable "egress_lockdown" {
-  default     = false
+  default     = true
 }
```

## 5. 전후 수치
| 지표 | 변경 전 | 변경 후 | 측정 방법 |
|---|---|---|---|
| 총 중단 시간 (총 대응 시간) | 미차단 (송신 지속) | 서비스 중단 없음 / 총 대응 **5분 14초** (감지→재배포, ≤ 10분) | `timeline.csv`, `evidence/S4-egress-rotation.txt` |
| 감지 지연 | 알림 없음 | **61초** (pending 31초, ≤ 2분; 오탐 API·Valkey 0건) | Prometheus `/api/v1/alerts` |
| 에러율 최대 | 미측정(별도 연속 `curl` 없음) | 검증 `/healthz`·`manifest?nocache=1` 200 정상 | `curl` 검증 |
| p95 | 미측정 | 미측정 | — |
| 파드 → `mock-sink` 수신 | 차단 전 157건 (2 MiB/s) | **0건** (NetworkPolicy 적용 `21:48:18Z` 뒤, 파드 `fail` 124건) | `mock-sink` `sink.log`, `s4-mock-sender.sh stop` |
| 엣지 → `mock-sink` 수신 | 차단 전 187건 (1 KiB/s) | **0건** (`ufw` 적용 `21:48:49Z` 뒤, 엣지 `fail` 113건) | `mock-sink` `sink.log`, `s4-mock-sender.sh stop` |
| 자격증명 무효화 | 옛 비밀번호·토큰 유효 | 옛 DB 비밀번호 `Access denied` / 옛 토큰 **401** / 새 토큰 **201** | `s4-rotate-db-password.sh`, 사용자 PowerShell `POST` |
| 정상 외부 경로 (Argo CD · apt) | 정상 | Argo CD `Synced/Healthy` · 엣지→Ubuntu 미러 **200** | `kubectl`, `curl` |
| RPO / RTO (해당 시) | 해당 없음(보안 침해 대응) | 해당 없음 | — |

## 6. 근본 원인 (기여 요인)
1. 왜 침해 모의 파드와 `edge-nginx` VM이 비정상 목적지(`mock-sink:19999`·`:31999`)로 데이터를 유출할 수 있었는가 -> 사고 전 `patchstep` 네임스페이스에 egress `NetworkPolicy`가 없었고(`No resources found`), `edge-nginx` `ufw`도 아웃바운드가 `allow (outgoing)` 기본값이었기 때문이다.
2. 왜 S4 준비 커밋에서 `networkPolicy.egress.enabled`를 미리 켜 두지 못했는가 -> Argo CD `selfHeal: true`가 사고 주입 전에 정책을 적용해 DB 3306 단절과 '개선 전' 전제 붕괴를 일으키므로 기본값을 `false`로 두고 사고 시 `--set` 선적용 후 커밋하는 2단계 절차가 필요했기 때문이다(교차 검토 S-01).
3. 왜 차단 전 증거 보존에서 1차 시도가 실패해 약 40초 지연됐는가 -> `s4-preserve.sh`가 리눅스 엣지의 `/etc/nginx/sites-enabled` 절대 경로 심볼릭 링크를 Windows Git Bash에서 tar로 풀려다 실패했고, 사고 전 실제 대상 시험을 거치지 않았기 때문이다.
4. 왜 1차 차단 뒤에도 잔존 위험이 남아 있는가 -> ① 호스트 `ufw`는 도메인(FQDN) 제한이 불가해 `apt` 미러용 `80/443`을 목적지 전체(`any`)로 열어야 하고(S-07), ② Calico `conntrack`은 이미 열린 연결을 끊지 않으며(S-05), ③ 두 정책이 `podSelector: {}`라 침해 파드의 `valkey:6379`·DB `3306` 송신 및 `valkey` Ingress가 미제한이기 때문이다(S-06).

| 구분 | 내용 |
|---|---|
| 트리거(Trigger) | `s4-mock-sender` 파드(2 MiB/s + 더미 키 이름 출력) 및 `edge-nginx`(1 KiB/s) 비정상 외부 송신 주입 |
| 잠재 요인(Latent factor) | 초기 egress `NetworkPolicy` 미적용, `edge-nginx` `ufw` 아웃바운드 기본 허용, `podSelector: {}` 광범위 허용 및 Valkey Ingress 미격리(S-06), `ufw`의 FQDN 필터 미지원(S-07) |
| 증폭 요인(Amplifier) | `s4-preserve.sh`의 Windows 심볼릭 링크 처리 미시험(보존 약 40초 지연) 및 마스킹 사본 `.env` 포함(커밋 전 삭제), Argo CD 기본 폴링 대기(120s+지터 60s — 교차 검토 S-03 `refresh=normal`로 실행 전 해소) |

### 6-1. AIOps 진단 회고 (`claude -p`, S4-egress #1/2)
- 실행 시각·소요: `2026-12-11T21:46:57Z ~ 21:47:26Z`(`ai-diagnosis-1.md` 시작 표기 `21:46:56Z`, **30초**, 상한 180초, `exit=0`, 1차 차단과 병렬 실행). 조치 실행 0건.
- 적중 여부: **적중** — 1순위 가설 A "계획된 S4 송신 시험(확신도 상)"을 적중시켰고, 2순위 가설 B "실제 유출(중)"의 런북 순서(증거 보존 → NetworkPolicy → `sync-endpoints --with-db-egress` → 엣지 잠금 → 로테이션 → 정리)와 근거(`leak ****` 마스킹 줄·`No resources found`)가 실제와 일치했다.
- 틀린 항목 및 시나리오 한계: ① 요약에 수신 대상을 **"클러스터 밖"**으로 오기(근거 표에는 클러스터 안 `mock-sink.mock-sink.svc:19999`로 정확히 기재). ② 송신 파드의 `part-of=patchstep-s4-test` 라벨과 주석이 시험임을 드러내 1순위 가설 판단이 쉬워진 시나리오 한계가 있었다.

## 7. 재발 방지
| 항목 | 담당 | 기한 | 완료 확인 방법 |
|---|---|---|---|
| P5 `destroy` 직전 `terraform.tfvars`의 `db_app_password`를 로테이션된 새 비밀번호와 동기화(DB 모듈 `ignore_changes=[user_data]` 상태 해소) | {{NAME}} | P5 | P5 재생성 `terraform apply` 후 새 DB VM에서 API `/healthz` `{"db":"ok"}` 확인 |
| P5 `bootstrap-cluster.sh` 및 재생성 절차에 `sync-endpoints.sh --mode=workers --with-db-egress` 명시(S-02 DB 단절 방지) | Claude | P5 | `scripts/bootstrap-cluster.sh` diff 및 P5 재생성 후 `kubectl -n patchstep get netpol` 2종·`/healthz` 200 확인 |
| `patchstep-egress-allow`·`egress-db`의 `podSelector`를 `patchstep-api`로 세분화하고 Valkey `6379` 전용 Ingress 정책 추가(S-06) | {{NAME}} / Claude | 상용 후속 | `k8s/patchstep/templates/networkpolicy-*.yaml` `helm template` + 비인가 파드에서 Valkey 6379 접속 차단 시험 |
| 엣지 아웃바운드 `80/443`의 목적지 미제한(S-07)을 FQDN 이그레스 프록시/방화벽으로 대체하고, 장수명 침해 세션은 파드 강제 삭제·롤링과 병행(S-05) | {{NAME}} | 상용 후속 | 이그레스 프록시 허용 도메인 목록(Ubuntu 보안 미러) 외 443 차단 시험 및 런북 명시 |
| 사고 대응 스크립트(`s4-preserve.sh` 등) 사전 실대상 드라이런 의무화 및 실제 침해 재현 시 시험 라벨·주석 제거 | Claude / Gemini | P6 | `docs/REPORT-detail.md` 6장 회고 반영 및 `scripts/s4-preserve.sh` `shellcheck` 0건 |
