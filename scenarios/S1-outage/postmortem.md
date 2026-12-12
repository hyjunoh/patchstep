# 포스트모템: S1 인프라 장애 (워커 급정지 · 파드 페일오버 · Nginx stale · MariaDB VM 소실)

작성자: {{NAME}} / 작성일: 2026-12-12 / 시나리오: S1
원칙: 사람이 아니라 시스템과 절차를 본다(비난 없는 포스트모템). 수치는 실측값만 쓴다.

## 1. 상황과 목표
- 상황: Patchstep 게이트웨이에서 ① 워커 노드 1대 급정지(S1-1, `worker_size` 1→2 전후), ② API 파드 1개 강제 삭제(S1-3), ③ 3분 전면 백엔드 503 장애(S1-4, Nginx `stale`·`upstream` 전후), ④ 원장 MariaDB VM 완전 소실(S1-DB, `terraform destroy` `expunge=true`) 4종 장애를 순차 주입해 복구력과 개선 효과를 실측했다.
- 영향:
  - S1-1(개선 전): 워커 1대 정지 시 API·Envoy·Valkey가 모두 멈춰 `/api/v1/manifest`가 246.5초간 100% 실패(213/213건, `000` 23·`502` 190). 개선 후(워커 2대)는 `worker-2` 정지 중 46.2초간 부분 실패(18/27건) 후 자동 우회.
  - S1-3: 캐시 우회 경로(`/api/v1/manifest?nocache=1`)에서 파드 삭제 중 비-200 0/115건(무중단).
  - S1-4(개선 전): 3분 장애 창에서 158/169건(93.5%) 실패 및 창 종료 후 `+201.9초`까지 502 21건 추가(중단 190.5초). 개선 후(`stale on`, `1/5s`)는 0/171건 실패(`STALE` 161·`HIT` 10).
  - S1-DB: MariaDB VM 소실로 캐시 우회 원천 경로 306.5초 중단(`000` 26·`502` 200), 복원 전 같은 IP 새 VM의 초기 시드 3행이 `21:09:54Z~21:10:21Z` 사이 일시 노출됨.
- 목표(SLO 또는 RTO/RPO): 가용성 SLO ≥ 99.5%, 워커 급정지 완화 ≤ 90초, 파드 페일오버 < 30초, 3분 장애 창 실패 건수·비율 감소(`X-Cache-Status: STALE`), DB 오프사이트 백업 RPO ≤ 5분, DB VM 소실 RTO ≤ 10분 및 복원 해시 100% 일치.

## 2. 분 단위 타임라인 (UTC)
`scenarios/S1-outage/timeline.csv`와 증거 파일(`evidence/S1-node-failover.txt`, `evidence/S1-db-rpo-rto.txt`)의 UTC 시각을 하위 사건별로 나눈다.

### 2-1. S1-1 워커 급정지 (`worker_size` 1→2 전후, 진입점 `control-1:30080` 고정, 캐시·stale OFF)

**개선 전 (2026-12-10, `worker-1` Stop/Start, 주입 기준 `09:21:59Z`)**

| 시각(UTC) | 경과(분) | 사건 | 행위자 | 근거(로그 또는 캡처 경로) |
|---|---|---|---|---|
| 2026-12-10T09:21:59Z | 0.0 | 주입 (`worker-1` Stop Instance; `09:22:22Z` 중복 주입 행은 분석 제외) | 사람 / Claude(`mark.sh`) | `scenarios/S1-outage/timeline.csv`, `evidence/S1-node-failover.txt` |
| 2026-12-10T09:22:16Z | 0.3 | 감지 (`curl` 첫 비-200 `502`, 정밀 `09:22:16.649Z`) | `s1-curl-loop.sh` | `scenarios/S1-outage/curl-before.log`, `scenarios/S1-outage/timeline.csv` |
| 2026-12-10T09:23:04Z | 1.1 | `worker-1` `NodeNotReady` (엔드포인트 제거 → `000`에서 `502` 전환) | Kubernetes(CKS) | `evidence/S1-node-failover.txt` |
| 2026-12-10T09:25:24Z | 3.4 | 완화 (`worker-1` Start Instance; `09:25:33Z` `NodeReady`) | 사람(콘솔) | `scenarios/S1-outage/timeline.csv`, `evidence/S1-node-failover.txt` |
| 2026-12-10T09:26:23Z | 4.4 | 복구 (이후 연속 200 시작, 정밀 `09:26:23.125Z`) | Kubernetes(CKS) | `scenarios/S1-outage/curl-before.log`, `scenarios/S1-outage/timeline.csv` |

감지 지연 = 감지 - 주입 = 0.3분(17.6초), 완화 시간 = 완화 - 감지 = 3.1분(187.4초), 총 중단 시간 = 복구 - 주입 = 4.4분(264.1초; `curl` 감지~복구 체감 중단 4.1분 = 246.5초)

**개선 후 (2026-12-10, `worker-2` Stop/Start, 감지 기준 `10:23:49.261Z`)**

| 시각(UTC) | 경과(분) | 사건 | 행위자 | 근거(로그 또는 캡처 경로) |
|---|---|---|---|---|
| 2026-12-10T10:23:49Z | 0.0 | 감지 (`curl` 첫 비-200 `000`, 정밀 `10:23:49.261Z`; Stop 클릭 직후) | `s1-curl-loop.sh` | `scenarios/S1-outage/curl-after.log`, `scenarios/S1-outage/timeline.csv` |
| 2026-12-10T10:23:57Z | 0.1 | 주입 기록 (`worker-2` Stop Instance — 클릭 뒤 기록되어 감지보다 7.7초 늦음) | 사람 / Claude(`mark.sh`) | `scenarios/S1-outage/timeline.csv`, `evidence/S1-node-failover.txt` |
| 2026-12-10T10:24:35Z | 0.8 | 완화 (`NodeNotReady` 판정과 동시에 연속 200 자동 회복, 정밀 `10:24:35.488Z`) | Kubernetes(CKS) | `scenarios/S1-outage/curl-after.log`, `evidence/S1-node-failover.txt` |
| 2026-12-10T10:26:55Z | 3.1 | 복구 (`worker-2` Start Instance; `10:26:58Z` `NodeReady`, `10:27:00Z` 5분 축출 취소) | 사람 / Kubernetes | `scenarios/S1-outage/timeline.csv`, `evidence/S1-node-failover.txt` |

감지 지연 = 해당 없음(Stop 클릭 뒤 주입 기록 `10:23:57Z`가 첫 실패 `10:23:49.261Z`보다 7.7초 늦어 주입 기준 계산 제외), 완화 시간 = 완화 - 감지 = 0.8분(46.2초, 목표 ≤ 90초 충족), 총 중단 시간 = 0.8분(46.2초, VM 재시작보다 139.5초 앞서 자동 우회 완료)

### 2-2. S1-3 파드 페일오버 (2026-12-11, `/api/v1/manifest?nocache=1`)

| 시각(UTC) | 경과(분) | 사건 | 행위자 | 근거(로그 또는 캡처 경로) |
|---|---|---|---|---|
| 2026-12-11T16:00:41Z | 0.0 | 주입 (`worker-2` `patchstep-api` 파드 삭제, `kubectl delete pod` `16:00:42Z`) | 사람 승인 / Claude | `scenarios/S1-outage/timeline.csv`, `evidence/S1-db-rpo-rto.txt` |
| 2026-12-11T16:00:49Z | 0.1 | 복구 (대체 파드 `worker-2` Ready, 소요 7.8초; 비-200 0/115건) | Kubernetes(CKS) | `scenarios/S1-outage/curl-pod-failover.log`, `evidence/S1-db-rpo-rto.txt` |

감지 지연 = 해당 없음(비-200 0/115건으로 중단·알림 미발생), 완화 시간 = 해당 없음(무중단 페일오버), 총 중단 시간 = 0.0분(0초; 대체 파드 Ready 0.1분 = 7.8초, 목표 < 30초 충족)

### 2-3. S1-4 Nginx `stale`·`upstream` 전후 (2026-12-11, 3분 503 장애 창)
- 무효 1차 시도(`16:05:00Z ~ 16:08:01Z`): 엣지 경유 `POST /fault_injection`이 `HTTPRoute` 미노출로 HTTP 404를 반환해 장애가 주입되지 않았으나 확인 없이 진행(Claude 절차 오류, 248건 전부 200). `timeline.csv`에 `[무효]`로 표시하고 `scenarios/S1-outage/curl-stale-before-invalid.log`로 분리해 비교에서 제외했다.

**개선 전 2차 (`stale_enabled=false`, `3/30s`, 주입 기준 `16:11:26.882Z`)**

| 시각(UTC) | 경과(분) | 사건 | 행위자 | 근거(로그 또는 캡처 경로) |
|---|---|---|---|---|
| 2026-12-11T16:11:27Z | 0.0 | 주입 (`port-forward POST /fault_injection` 180s, HTTP 200·`expires_at` 확인) | 사람 승인 / Claude | `scenarios/S1-outage/timeline.csv`, `evidence/S1-db-rpo-rto.txt` |
| 2026-12-11T16:11:39Z | 0.2 | 감지 (`curl` 첫 비-200 `503`, 정밀 `16:11:39.347Z`, 주입 +12.5초) | `s1-curl-loop.sh` | `scenarios/S1-outage/curl-stale-before.log`, `evidence/S1-db-rpo-rto.txt` |
| 2026-12-11T16:14:28Z | 3.0 | 완화 (장애 창 180초 종료, Valkey `fault:global` 자동 만료 `16:14:27Z`) | Valkey | `scenarios/S1-outage/timeline.csv`, `evidence/S1-db-rpo-rto.txt` |
| 2026-12-11T16:14:30Z | 3.1 | 감지(알림 Firing, `PatchstepAvailabilityBurnRateHigh`, pending `16:13:30Z` +123초) | Prometheus | `evidence/S1-db-rpo-rto.txt` |
| 2026-12-11T16:14:50Z | 3.4 | 복구 (이후 연속 200 시작, 정밀 `16:14:49.886Z`; `fail_timeout` 잔여로 502 21건 추가) | `edge-nginx` | `scenarios/S1-outage/curl-stale-before.log`, `evidence/S1-db-rpo-rto.txt` |

감지 지연 = 0.2분(12.5초, `curl` 기준; 알림 Firing 기준 3.1분 = 183초), 완화 시간 = 2.8분(168.7초, 장애 창 자동 만료), 총 중단 시간 = 복구 - 주입 = 3.4분(203.0초; `curl` 감지~복구 체감 중단 3.2분 = 190.5초)

**개선 후 (`stale_enabled=true`, `1/5s`, 주입 기준 `16:24:02.157Z`)**

| 시각(UTC) | 경과(분) | 사건 | 행위자 | 근거(로그 또는 캡처 경로) |
|---|---|---|---|---|
| 2026-12-11T16:24:02Z | 0.0 | 주입 (`port-forward POST /fault_injection` 180s, HTTP 200) | 사람 승인 / Claude | `scenarios/S1-outage/timeline.csv`, `evidence/S1-db-rpo-rto.txt` |
| 2026-12-11T16:25:30Z | 1.5 | 원천 알림 Firing (`PatchstepAvailabilityBurnRateHigh`, pending `16:24:30Z`; 참고값 — 15분 창에 개선 전 실패 잔존, 사용자 비-200 0건) | Prometheus | `evidence/S1-db-rpo-rto.txt` |
| 2026-12-11T16:27:02Z | 3.0 | 완화 (Valkey 키 자동 만료; `timeline.csv` 기록 `16:27:21Z`, 경과 3.3분) | Valkey | `scenarios/S1-outage/timeline.csv`, `evidence/S1-db-rpo-rto.txt` |

감지 지연 = 해당 없음(사용자 비-200 0/171건; 원천 SLI 알림 +1.5분은 개선 전 창 잔존으로 참고값), 완화 시간 = 해당 없음(사용자 중단 없음), 총 중단 시간 = 0.0분(0초, `STALE` 161·`HIT` 10)

### 2-4. S1-DB MariaDB VM 소실 (2026-12-11, RPO/RTO · AIOps, 주입 기준 `21:04:29.664Z`)

| 시각(UTC) | 경과(분) | 사건 | 행위자 | 근거(로그 또는 캡처 경로) |
|---|---|---|---|---|
| 2026-12-11T21:04:29Z | 0.0 | 주입 (`terraform destroy -target=module.db_mariadb` 시작, 정밀 `21:04:29.664Z`; `21:04:45Z` 2 destroyed) | 사람 승인 / Claude | `scenarios/S1-outage/timeline.csv`, `evidence/S1-db-rpo-rto.txt` |
| 2026-12-11T21:04:48Z | 0.3 | 사용자 첫 실패 (`curl` `?nocache=1` `000`, 정밀 `21:04:47.556Z`) | `s1-curl-loop.sh` | `scenarios/S1-outage/curl-db-loss.log`, `evidence/S1-db-rpo-rto.txt` |
| 2026-12-11T21:05:44Z | 1.2 | 감지(알림 Firing, `PatchstepMariaDBHostDown`, pending `21:05:13Z` +43초; `timeline.csv` 기록 `21:06:19Z` +1.8분) | Prometheus | `evidence/S1-db-rpo-rto.txt`, `scenarios/S1-outage/timeline.csv` |
| 2026-12-11T21:06:57Z | 2.5 | AI진단시작 (`S1-db` 1/2회) 및 `terraform plan` 병행 실행(`21:07:00Z` 완료, Conftest 9/9) | AIOps(`claude -p`) / Claude | `scenarios/S1-outage/ai-diagnosis-1.md`, `evidence/S1-db-rpo-rto.txt` |
| 2026-12-11T21:07:25Z | 2.9 | AI진단완료 (소요 28초, `exit=0`, 1순위 가설 적중) | AIOps(`claude -p`) | `scenarios/S1-outage/ai-diagnosis-1.md`, `scenarios/S1-outage/timeline.csv` |
| 2026-12-11T21:07:53Z | 3.4 | `terraform apply` 시작 (`21:08:15Z` 완료, VM 생성 22초, 2 added) | 사람 승인 / Claude | `evidence/S1-db-rpo-rto.txt` |
| 2026-12-11T21:08:20Z | 3.8 | 완화·복원 (`restore.sh` 실행 → `21:09:56Z` 완료, 96초, MATCH `rows=4/4`; `21:09:54Z` 새 VM 시드 3행 첫 200 노출) | 사람 승인 / `restore.sh` | `evidence/S1-db-rpo-rto.txt`, `scenarios/S1-outage/curl-db-loss.log` |
| 2026-12-11T21:10:01Z | 5.5 | `sync-endpoints.sh --mode=workers` 실행 (`21:10:08Z` 완료, 7초, 단계 1·2·3·5 성공) | 사람 승인 / Claude | `evidence/S1-db-rpo-rto.txt` |
| 2026-12-11T21:11:23Z | 6.9 | 복구 (보수적 T1 — 복원 데이터 `9.9.1` 포함 4행 정정 확인; `21:10:21Z` 1차 행은 시드 3행이라 정정) | 사람 / Claude | `scenarios/S1-outage/timeline.csv`, `evidence/S1-db-rpo-rto.txt` |

감지 지연 = 감지(`21:05:44Z`) - 주입(`21:04:29.664Z`) = 1.2분(74.3초, 증거 반올림 표기 +75초; `timeline.csv` 기록 `21:06:19Z` 기준 1.8분), 완화 시간 = 해당 없음(`timeline.csv` 별도 완화 행 없음; `restore.sh` 완료 `21:09:56Z` 기준 알림 후 4.2분), 총 중단 시간(RTO) = 복구(`21:11:23Z`) - 주입(`21:04:29.664Z`) = 6.9분(6분 53초, 목표 ≤ 10분 충족; `?nocache=1` 원천 `curl` 중단 5.1분 = 306.5초)

## 3. 증거
| 구분 | 내용 | 경로 |
|---|---|---|
| 로그 | S1-1 워커 급정지 전후·S1-3·S1-4(무효 포함)·S1-DB 실행 증거 및 1초 `curl` 로그 7종 | `evidence/S1-node-failover.txt`, `evidence/S1-db-rpo-rto.txt`, `scenarios/S1-outage/curl-before.log`, `scenarios/S1-outage/curl-after.log`, `scenarios/S1-outage/curl-pod-failover.log`, `scenarios/S1-outage/curl-stale-before-invalid.log`, `scenarios/S1-outage/curl-stale-before.log`, `scenarios/S1-outage/curl-stale-after.log`, `scenarios/S1-outage/curl-db-loss.log` |
| 지표 캡처 | Grafana 화면 캡처 없음 (Prometheus API 시계열·`s1-summary.py` 출력으로 갈음) | 없음 (수치는 `evidence/S1-db-rpo-rto.txt` 2-5·2-6·3-4절) |
| 알림 | Alertmanager UI 캡처 없음 (Prometheus `/api/v1/alerts`·`ALERTS` 시계열 텍스트로 갈음) | 없음 (시각은 `evidence/S1-db-rpo-rto.txt` 2-6·3-2절) |
| 타임라인 · AI 진단 | UTC 타임라인 및 `claude -p` S1-db 1차 진단·사람 재확인 | `scenarios/S1-outage/timeline.csv`, `scenarios/S1-outage/ai-diagnosis-1.md` |

## 4. 조치와 설계 변경
- 임시 조치(완화): S1-1 개선 전은 콘솔에서 `worker-1` Start Instance로 수동 복구했고, S1-1 개선 후는 CKS의 `NodeNotReady` 자동 우회 뒤 5분 축출 전 `worker-2`를 Start했다. S1-DB는 `terraform plan`/`apply`(2 added) → `scripts/restore.sh`(5분 주기 백업 `.sql.gz`, `MATCH`) → `scripts/sync-endpoints.sh --mode=workers` 순서로 복구했다.
- 영구 조치:
  1. `terraform/variables.tf`의 `worker_size` 기본값을 `1 → 2`로 커밋·in-place apply(8 vCPU / 16 GiB)해 워커 노드 SPOF를 제거하고, `deployment-api.yaml`·`envoyproxy.yaml`에 `matchLabelKeys: [pod-template-hash]`·`nodeTaintsPolicy: Honor`를 추가해 롤링 중 단일 노드 쏠림을 방지했다.
  2. `terraform/variables.tf`의 `stale_enabled`(`false → true`)·`upstream_max_fails`(`3 → 1`)·`upstream_fail_timeout`(`"30s" → "5s"`)을 `.tf` 기본값 커밋(`16625be`)으로 변경해 `terraform_data.edge_config_apply` 단일 경로로 반영했다.
  3. 본인 PC 오프사이트 백업(`scripts/backup.sh`)을 15분 주기에서 5분 주기로 단축하고 `.meta`(`rows`·`data_sha256`) 자동 대조 복원(`scripts/restore.sh`)을 정착시켰다.

```diff
# terraform/variables.tf (S1-1 워커 이중화 및 S1-4 Nginx stale·upstream 개선)
 variable "worker_size" {
-  default     = 1
+  default     = 2
 }
 variable "upstream_max_fails" {
-  default     = 3
+  default     = 1
 }
 variable "upstream_fail_timeout" {
-  default     = "30s"
+  default     = "5s"
 }
 variable "stale_enabled" {
-  default     = false
+  default     = true
 }
```

```diff
# k8s/patchstep/templates/deployment-api.yaml · k8s/gateway/envoyproxy.yaml (롤링 분산 보강)
       topologySpreadConstraints:
         - maxSkew: 1
           topologyKey: kubernetes.io/hostname
           whenUnsatisfiable: ScheduleAnyway
+          matchLabelKeys:
+            - pod-template-hash
+          nodeTaintsPolicy: Honor
```

## 5. 전후 수치
| 지표 | 변경 전 | 변경 후 | 측정 방법 |
|---|---|---|---|
| 총 중단 시간 (S1-1 워커 급정지) | 246.5초 (주입~복구 264.1초, Start 필요) | **46.2초** (정지 중 자동 우회, −81%) | `s1-curl-loop.sh`, `s1-summary.py`, `timeline.csv` |
| 총 중단 시간 (S1-3 파드 페일오버) | 해당 없음(단일 기준선) | **0초** (대체 파드 Ready 7.8초, 목표 < 30초) | `curl-pod-failover.log` (`?nocache=1`) |
| 총 중단 시간 (S1-4 Nginx `stale`·`1/5s`) | 190.5초 (창 종료 후 `+201.9초`까지 502) | **0초** (`STALE` 161 · `HIT` 10) | `curl-stale-before.log`, `curl-stale-after.log` |
| 감지 지연 (S1-1 / S1-4 / S1-DB) | S1-1 `curl` 17.6초 / S1-4 `curl` 12.5초·알림 183초 | S1-1 주입 기록 지연으로 미산출 / S1-4 사용자 실패 0 / S1-DB 알림 **75초**(`curl` 18초) | `s1-summary.py`, Prometheus `/api/v1/alerts` |
| 에러율 최대 (장애 구간 실패율) | S1-1 100%(213/213) / S1-4 93.5%(158/169) | S1-1 66.7%(18/27, 전체 5.5%) / S1-3 0% / S1-4 **0.0%**(0/171) | `s1-summary.py`, 구간 집계 |
| p95 (장애 창 응답 시간) | S1-4 창 내 200 11건 최대 20 ms(p95 미산출) | S1-3 최대 94 ms / S1-4 중앙값 13.5 ms·최대 74 ms (PromQL p95 미수집) | `s1-curl-loop.sh` `time_total_s` |
| RPO / RTO (S1-DB MariaDB 소실) | 15분 주기: 실측 5분 29.7초(최악 15분, 2건 손실) / RTO 미측정 | 5분 주기: 실측 **27.7초**(최악 5분, 1건 손실) / RTO **6분 53초**(≤ 10분, 해시 100% 일치) | `backup.sh`, `restore.sh`, `timeline.csv` |

## 6. 근본 원인 (기여 요인)
1. 왜 초기 워커 1대·DB VM 정지 및 백엔드 503 시 전체 서비스가 중단됐는가 -> 워커 1대에 API·Envoy·Valkey가 몰려 있었고(SPOF), 앞단 `edge-nginx`의 `stale` 폴백이 꺼져 있으며 `upstream` 차단 시간이 30초(`3/30s`)로 길어 원천 장애·복구 직후에도 502를 그대로 반환했기 때문이다.
2. 왜 워커를 2대로 늘린 직후에도 분산이 실패했는가 -> `topologySpreadConstraints`에 `matchLabelKeys: [pod-template-hash]`가 없어 롤링 중 남아 있던 이전 ReplicaSet 파드까지 계산돼 새 파드가 `worker-2`에 몰렸기 때문이다.
3. 왜 워커 2대 전환 뒤에도 46.2초의 부분 실패가 남았는가 -> Kubernetes `node-monitor-grace-period`(약 40초) 동안 정지 노드가 `Ready`로 남아 `kube-proxy`가 죽은 파드로 트래픽을 계속 보냈기 때문이다.
4. 왜 S1-DB 복원 과정에서 복원 완료 전 시드 데이터가 응답으로 노출됐는가 -> 새 DB VM이 이전과 같은 사설 IP를 할당받고 `cloud-init`이 초기 시드 3행으로 MariaDB를 먼저 기동하자, API 파드가 `restore.sh` 종료(`21:09:56Z`) 2초 전(`21:09:54Z`)에 자동 연결해 Valkey L2(30초)에 시드 응답을 캐시했기 때문이다.
5. 왜 S1-4 1차 시도와 S1-DB 백업 준비 1~3차가 무효가 됐는가 -> 장애 주입 HTTP 200·`expires_at` 확인 절차가 자동화되지 않았고, 사용자 터미널 환경(cmd vs PowerShell)·시크릿 입력 경로·버전 정규식(`9.9.1-dr` 422)을 실행 전 대조하지 않았기 때문이다.

| 구분 | 내용 |
|---|---|
| 트리거(Trigger) | 워커 VM 급정지(S1-1), API 파드 삭제(S1-3), `POST /fault_injection` 3분 503 주입(S1-4), `terraform destroy -target=module.db_mariadb`(S1-DB) |
| 잠재 요인(Latent factor) | 초기 워커 1대 SPOF, `topologySpreadConstraints` `matchLabelKeys` 누락, `stale_enabled=false`·`3/30s` 설정, 8/16 한도로 인한 `db-mariadb`·`edge-nginx`·`control-1` 잔존 SPOF, `cloud-init` 초기 시드 자동 기동, 원천 SLI와 사용자 체감 SLI 미분리 |
| 증폭 요인(Amplifier) | `fail_timeout=30s`로 인한 장애 종료 후 22초 잔여 502, Valkey L2 30초 캐시의 시드 응답 유지, 번레이트 알림 `for: 1m`·5m/15m 창 지연(+183초 통지), 주입 성공 확인·백업 투입 안내 절차 미흡(준비 68분·1차 시도 4분 손실) |

### 6-1. AIOps 진단 회고 (`claude -p`, S1-db #1/2)
- 실행 시각·소요: `2026-12-11T21:06:57Z ~ 21:07:25Z` (**28초**, 상한 120초, `exit=0`, `terraform plan`과 병행 실행해 복구 경로 지연 없음). 조치 실행 0건.
- 적중 여부: **적중** — 1순위 가설 "DB VM 소실 또는 닿지 않음(확신도 상)"과 근거(두 API 파드 manifest 503·`/healthz` 200·`Endpoints/mariadb` 유지), 7단계 런북 순서(VM 확인→백업 확인→plan/apply→`restore.sh`→`sync-endpoints`→검증→사후)가 실제 원인·절차와 일치했다.
- 틀린 항목 및 놓친 위험: ① 검증 6번에 `/healthz` `"db"` 정상값을 `"up"`으로 오기(실제는 `"ok"`). ② 같은 IP 재생성 VM의 초기 시드 데이터에 `restore.sh` 전 연결돼 200을 반환할 위험을 놓쳤다(실제 발생).

## 7. 재발 방지
| 항목 | 담당 | 기한 | 완료 확인 방법 |
|---|---|---|---|
| DB 복구 모드 시드 비활성 또는 `restore.sh` 전 `ufw` 3306 차단 및 복원 후 Valkey manifest 키 삭제 반영 | Claude | P5 | `scripts/restore.sh`·`terraform/modules/db-mariadb/templates/cloud-init.tftpl` diff 및 P5 재생성 복원 검증 로그 |
| 복구 검증 절차와 `aiops/CLAUDE.md`에 `/healthz` `"db":"ok"` 형식과 "최신 버전 = 백업 `.meta` `last_row`" 확인 추가 | Claude | P5 | `aiops/CLAUDE.md` diff 및 `grep '"db":"ok"' aiops/CLAUDE.md` |
| 엣지 Nginx 로그 기반 사용자 SLI(`STALE` 포함 2xx)와 원천 SLI 알림 명칭 분리 및 `proxy_cache_use_stale` 시간 상한 검토 | {{NAME}} | 상용 후속 | `k8s/observability/slo-rules.yaml` 알림 분리 규칙 및 `promtool test rules` 통과 |
| 장애 주입·더미 투입 명령의 성공 조건(HTTP 200·`expires_at`·앱 스키마 정규식·PowerShell 한 줄 기준) 사전 검증 체크리스트화 | Claude | P6 | `docs/REPORT-detail.md` 6장 운영 교훈 반영 및 `ai-log.md` 대조 |
| 잔존 SPOF 3종(`control-1`·`edge-nginx`·`db-mariadb`)의 전체 재생성 30분 이내 재현 검증 | {{NAME}} / Claude | P5 | P5 `terraform destroy`→`apply`→`bootstrap-cluster.sh`→`sync-endpoints.sh` 실측 증거(`evidence/`) |

### 7-1. 이행 상태 (P6 점검, 2026-12-12)
- 시드 비활성·`restore.sh` 전 3306 차단·복원 후 Valkey 키 삭제: **미이행** — 상용화 개선안으로 이월(`docs/REPORT-detail.md` 7-2절).
- `aiops/CLAUDE.md`의 `"db":"ok"`·`.meta` 확인 추가: **미이행** — 남은 AIOps 진단이 없어 이월.
- 사용자 SLI 분리: 상용 후속(변경 없음).
- 성공 조건 사전 검증: `docs/REPORT-detail.md` 6-2·6-5절과 `ai-log.md`에 교훈으로 반영.
- 전체 재생성 30분 이내: **미충족** — P5 실측 59분 57초(`evidence/P5-full-recreate.txt` 7절), 원인·개선안은 `docs/REPORT-detail.md` 4-8·7-2절.
