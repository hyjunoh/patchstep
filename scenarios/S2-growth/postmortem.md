# 포스트모템: S2 트래픽 성장 (480 RPS 단계 부하 · 이중 캐시 전후)

작성자: {{NAME}} / 작성일: 2026-12-12 / 시나리오: S2
원칙: 사람이 아니라 시스템과 절차를 본다(비난 없는 포스트모템). 수치는 실측값만 쓴다.

## 1. 상황과 목표
- 상황: 정기 점검 종료 직후 런처 동시 접속 폭주(목표 피크 480 RPS, `/api/v1/manifest` 80%·`/api/v1/worlds` 20%)를 가정해, 캐시 미적용 기준선(`cache_enabled=false`·`VALKEY_BYPASS=true`·replicas 2 고정)과 이중 캐시·HPA 적용 후(`cache_enabled=true`·L2 Valkey 30s·HPA 2~4)를 k6 Job(`grafana/k6:2.4.0`, `loadtest` ns)으로 전후 측정했다.
- 영향: 개선 전 피크 3분 동안 k6 120 VU가 모두 대기하며 7,981회 반복이 누락(`dropped_iterations`)되어 피크 처리량이 **435.7 RPS**(목표의 90.8%)에 머물렀고 **p95 348.0 ms**로 지연 SLO(250 ms)를 초과했다(HTTP 실패율 0.000%, 서비스 중단 없음). 개선 후 2회 반복 시험에서는 모두 **480.0 RPS**(`dropped_iterations=0`)·**p95 1.9 ms**·**실패율 0.000%**를 달성했다.
- 목표(SLO 또는 RTO/RPO): 피크 480 RPS 달성, p95 < 250 ms, 에러율 < 0.5%, 이중 캐시 히트율 ≥ 92%, 요청 1,000건당 비용 감소.

## 2. 분 단위 타임라인 (UTC)
`scenarios/S2-growth/timeline.csv`의 `부하시작`·`부하종료` 라벨(PROGRESS 결정 8-③)과 `evidence/S2-load-cache.txt`의 개선 적용 UTC 시각을 기록한다.

### 2-1. 개선 전 부하 시험 (`before 20261211-150119`, 기준 `15:01:20Z`)

| 시각(UTC) | 경과(분) | 사건 | 행위자 | 근거(로그 또는 캡처 경로) |
|---|---|---|---|---|
| 2026-12-11T15:01:20Z | 0.0 | 부하시작 (`k6-s2-before-20261211-150119` 생성; 컨테이너 시작 `15:01:28Z`, 피크 창 `15:05:28Z~15:08:28Z`) | 사람 승인 / Claude(`s2-run-k6.sh`) | `scenarios/S2-growth/timeline.csv`, `scenarios/S2-growth/k6-before-20261211-150119-window.txt` |
| 2026-12-11T15:05:45Z | 4.4 | 포화 경고 (`Insufficient VUs, reached 120 active VUs`, API 파드 CPU limit 500m 고정) | k6 | `scenarios/S2-growth/k6-before-20261211-150119.log`, `evidence/S2-load-cache.txt` |
| 2026-12-11T15:09:05Z | 7.8 | 부하종료 (Job `Failed`, 종료 코드 99 = p95 임계값 미달; 컨테이너 종료 `15:08:58Z`, 실행 449.7초) | k6 / `s2-run-k6.sh` | `scenarios/S2-growth/timeline.csv`, `scenarios/S2-growth/k6-before-20261211-150119-summary.json` |

### 2-2. 개선 적용 및 개선 후 2회 측정 (`after` 1회차 기준 `15:22:00Z` / 2회차 기준 `15:37:38Z`)

| 시각(UTC) | 경과(분) | 사건 | 행위자 | 근거(로그 또는 캡처 경로) |
|---|---|---|---|---|
| 2026-12-11T15:14:09Z | — | 영구 개선 커밋 `01c5a3f` push (`VALKEY_BYPASS: "false"`, `hpa.enabled: true`, `cache_enabled: true`) | 사람 승인 / Claude | `evidence/S2-load-cache.txt` |
| 2026-12-11T15:17:56Z | — | Argo CD 롤링 완료 (동기화 시작 `15:17:37Z`, push 뒤 약 208초, `min spec.replicas=2`, HPA `cpu 5%/50%`) | Argo CD | `evidence/S2-load-cache.txt` |
| 2026-12-11T15:20:06Z | — | Terraform `cache_enabled=true` apply (`15:20:12Z` 완료 6초, Conftest 9/9, `MISS→HIT→EXPIRED`·Valkey hit 확인) | 사람 승인 / Claude | `evidence/S2-load-cache.txt` |
| 2026-12-11T15:22:00Z | 0.0 | 부하시작 — 개선 후 1회차 (`k6-s2-after-20261211-152159`, 컨테이너 `15:22:01Z~15:29:31Z`) | 사람 승인 / Claude(`s2-run-k6.sh`) | `scenarios/S2-growth/timeline.csv`, `scenarios/S2-growth/k6-after-20261211-152159-window.txt` |
| 2026-12-11T15:29:36Z | 7.6 | 부하종료 — 개선 후 1회차 (Job `Complete`, 임계값 전부 PASS, 실행 449.6초) | k6 / `s2-run-k6.sh` | `scenarios/S2-growth/timeline.csv`, `scenarios/S2-growth/k6-after-20261211-152159-summary.json` |
| 2026-12-11T15:37:38Z | 0.0 | 부하시작 — 개선 후 2회차 안정화 반복 (`k6-s2-after-20261211-153737`, 컨테이너 `15:37:39Z~15:45:09Z`) | 사람 승인 / Claude(`s2-run-k6.sh`) | `scenarios/S2-growth/timeline.csv`, `scenarios/S2-growth/k6-after-20261211-153737-window.txt` |
| 2026-12-11T15:45:18Z | 7.7 | 부하종료 — 개선 후 2회차 (Job `Complete`, 임계값 전부 PASS, 실행 449.7초; 15분 대기 후 S1 착수) | k6 / `s2-run-k6.sh` | `scenarios/S2-growth/timeline.csv`, `scenarios/S2-growth/k6-after-20261211-153737-summary.json` |

감지 지연 = 해당 없음(계획된 단계 부하 시험이며 전 구간 Patchstep 알림 발화 0건), 완화 시간 = 해당 없음(서비스 중단·5xx 없음; 개선 전 종료→캐시·HPA 반영 완료까지 11.1분), 총 중단 시간 = 0.0분(0초, 전 구간 2xx·실패율 0.000%; 단 개선 전 피크 3분간 p95 SLO 250 ms 초과)

## 3. 증거
| 구분 | 내용 | 경로 |
|---|---|---|
| 로그 | 개선 전 1회·개선 후 2회 k6 로그·요약 JSON·창 시각 및 종합 분석 | `evidence/S2-load-cache.txt`, `scenarios/S2-growth/k6-before-20261211-150119.log`, `scenarios/S2-growth/k6-before-20261211-150119-summary.json`, `scenarios/S2-growth/k6-before-20261211-150119-window.txt`, `scenarios/S2-growth/k6-after-20261211-152159.log`, `scenarios/S2-growth/k6-after-20261211-152159-summary.json`, `scenarios/S2-growth/k6-after-20261211-152159-window.txt`, `scenarios/S2-growth/k6-after-20261211-153737.log`, `scenarios/S2-growth/k6-after-20261211-153737-summary.json`, `scenarios/S2-growth/k6-after-20261211-153737-window.txt` |
| 지표 캡처 | Grafana 화면 캡처 없음 (Prometheus API `[180s]` 쿼리·`kubectl top` 범위 요약으로 갈음) | 없음 (수치는 `evidence/S2-load-cache.txt` 2-3·2-4·4-3·5절) |
| 알림 | Alertmanager Firing 없음 (전 구간 Patchstep 알림 0건, 송신 최대 0.71 MB/s < 임계 1 MiB/s) | 없음 (`evidence/S2-load-cache.txt` 2-3·4-3·5절) |
| 타임라인 · 검토 | 부하시작/부하종료 타임라인 및 측정 정의(H-03·H-04) 교차 검토 | `scenarios/S2-growth/timeline.csv`, `docs/reviews/P4-gemini-review.md` |

## 4. 조치와 설계 변경
- 임시 조치(완화): 개선 전 k6 Job이 7.5분 실행 뒤 자동 종료됐으며 서비스 오류(5xx)는 없었다. 사전 시험 환경 준비로 `terraform.tfvars`의 `http_allowed_cidrs`에 워커 2대 `/32`를 임시 추가(결정 8-①, P5 `destroy` 뒤 재생성 `apply` 전 제거 예정)해 Calico `natOutgoing` 경유 80/tcp 통신을 허용했다.
- 영구 조치:
  1. `terraform/variables.tf`의 `cache_enabled` 기본값을 `false → true`로 커밋(`01c5a3f`, 교차 검토 H-06)·`terraform_data.edge_config_apply` 6초 반영으로 엣지 Nginx L1 응답 캐시(`proxy_cache_valid 200 15s`, `proxy_cache_lock on`)를 활성화했다.
  2. `k8s/patchstep/values.yaml`에서 `VALKEY_BYPASS: "true" → "false"`(L2 TTL 30s)와 `hpa.enabled: false → true`(min 2 / max 4 / CPU 50%)를 커밋(`01c5a3f`)해 Argo CD 풀 GitOps로 무중단 롤링 반영했다(`min spec.replicas observed=2`).

```diff
# terraform/variables.tf (커밋 01c5a3f)
 variable "cache_enabled" {
-  default     = false
+  default     = true
 }
```

```diff
# k8s/patchstep/values.yaml (커밋 01c5a3f)
 api:
   env:
-    VALKEY_BYPASS: "true"
+    VALKEY_BYPASS: "false"
 hpa:
-  enabled: false
+  enabled: true
   minReplicas: 2
   maxReplicas: 4
   targetCPUUtilizationPercentage: 50
```

## 5. 전후 수치
| 지표 | 변경 전 | 변경 후 | 측정 방법 |
|---|---|---|---|
| 총 중단 시간 | 0초 (실패율 0%, 단 피크 p95 SLO 초과) | **0초** (1회차·2회차 동일) | `timeline.csv`, k6 summary |
| 감지 지연 | 해당 없음 (알림 발화 0건) | 해당 없음 (알림 발화 0건) | Prometheus `ALERTS` |
| 에러율 최대 (피크 3분) | 0.000% (2xx 78,418, `dropped 7,981`) | **0.000%** (`dropped 0`, 1·2회차 동일) | k6 `http_req_failed` |
| p95 (피크 3분) | 348.0 ms (앱 PromQL 최대 246 ms) | 1회차 **1.9 ms**(앱 23 ms) / 2회차 **1.9 ms**(앱 22 ms) | k6 `http_req_duration{phase:peak}`, PromQL |
| 피크 평균 RPS | 435.7 RPS (목표 480의 90.8%) | 1회차 **480.0 RPS** / 2회차 **480.0 RPS** (시험 상한) | k6 summary (`startedAt+240~420s`) |
| 이중 캐시 히트율 (L1+L2) | 0% (L1 OFF, Valkey bypass 77,672) | 1회차 **99.97%**(L1 99.89%) / 2회차 **99.96%**(L1 99.90%) | `(k6 L1 HIT + 앱 Valkey hit) / k6 피크 총 요청` |
| API CPU 합 최대 / DB CPU 최대 | **0.999 core**(limit 500m×2 포화) / 13.2% | 1회차 0.011 core / 4.7% · 2회차 0.010 core / 4.5% | PromQL `max_over_time[180s:15s]` |
| DB 조회 / 요청 1,000건 | 1,000건 | 1회차 **0.27건** / 2회차 **0.27건** | 앱 `patchstep_cache_requests_total{result="miss"}` |
| HPA 복제본 (`min 2 / max 4`) | 2 (HPA 없음) | 2 (확장 없음, CPU 4~6%/50% — 한계) | `kubectl get hpa` |
| 요청 1,000건당 비용 (추정) | `$0.0001406` (월 `$160.94` 추정 ÷ 435.7 RPS) | **`$0.0001276` 이하** (최소 −9.2%, 하한값) | 계획 추정 단가 기반 산출식(FinOps 확정은 결정 10으로 제외 — 추정 유지) |
| RPO / RTO (해당 시) | 해당 없음(성장·부하 시험) | 해당 없음 | — |

## 6. 근본 원인 (기여 요인)
1. 왜 개선 전 피크 부하에서 목표 480 RPS에 못 미치고 p95가 348.0 ms까지 치솟았는가 -> 매 요청이 L1·L2 캐시를 거치지 않고 모두 `patchstep-api`와 DB까지 통과하면서 API 파드 2개가 CPU limit `500m`에 도달해 스로틀링(합 `0.999 core`)됐기 때문이다.
2. 왜 계획 가설("DB CPU 포화")과 달리 DB VM CPU는 13.2%에 머물고 API CPU가 먼저 포화됐는가 -> 소규모 정형 테이블 조회보다 FastAPI의 요청당 HMAC 응답 서명·JSON 직렬화·Python 런타임 CPU 비용이 `500m` 한도에서 더 빠르게 한계에 도달했기 때문이다.
3. 왜 개선 후에는 목표 480 RPS에서도 HPA 확장이 발생하지 않았는가 -> 대상 경로가 2개(`/api/v1/manifest`, `/api/v1/worlds`)인 읽기 편중 구조에서 엣지 Nginx L1 캐시(15초)가 피크 요청의 99.89~99.90%를 흡수해 앱 도달 부하가 초당 약 0.5건(API CPU 4~6%/50%)에 그쳤기 때문이다.
4. 왜 k6 피크 p95(348.0 ms)가 앱 PromQL p95(246 ms)보다 약 100 ms 더 컸는가 -> 엣지 Nginx·Envoy Gateway·네트워크 구간 지연과 API CPU 스로틀링 대기열 시간이 클라이언트 측 지연에 합산됐기 때문이다(구간별 미분해).

| 구분 | 내용 |
|---|---|
| 트리거(Trigger) | k6 단계 부하의 480 RPS 피크 도달(10배 트래픽 폭주 모사) |
| 잠재 요인(Latent factor) | 개선 전 L1/L2 캐시 비활성(매 요청 DB 조회 + HMAC 서명·직렬화), API 파드 CPU limit `500m`×2 고정(HPA 없음), 2워커 한도로 인한 k6 `worker-1` 코로케이션 배치(H-01) |
| 증폭 요인(Amplifier) | `ramping-arrival-rate`의 `maxVUs=120` 상한(평균 지연 > 250 ms에서 `dropped_iterations` 7,981건 발생, H-02), 초기 측정 정의에 이중 캐시 히트율 식과 컨테이너 `startedAt` 피크 창이 미고정이었던 점(교차 검토 H-03·H-04로 실행 전 보완) |

## 7. 재발 방지
| 항목 | 담당 | 기한 | 완료 확인 방법 |
|---|---|---|---|
| P5 `destroy` 직후·재생성 `apply` 전 `terraform.tfvars` `http_allowed_cidrs`에서 임시 워커 `/32` 제거(H-05, 동적 `cloud-init.tftpl` 규칙으로 전환) | {{NAME}} / Claude | P5 | P5 `terraform plan` 출력에서 임시 워커 `/32` 부재 및 `sync-endpoints.sh --mode=workers` 후 `ufw status verbose` 확인 |
| 공식 클라우드 단가표로 요청 1,000건당 비용 확정 및 개선 후 하한값 한계 명시 | {{NAME}} / Gemini | P6 | `docs/REPORT-detail.md` 7장 FinOps 표 및 산출식 검산 |
| HPA 실스케일아웃 검증이 필요한 경우 캐시 우회(`?nocache=1`) 또는 고유 쿼리 패턴으로 별도 부하 시나리오 분리 | {{NAME}} | 상용 후속 | 캐시 우회 k6 스크립트 실행 후 `kubectl describe hpa patchstep-api-hpa` `SuccessfulRescale` 이벤트 확인 |
| P5 재생성 이후 동적 워커 80 규칙이 Conftest `deny_open_cidr` plan JSON 밖임을 리포트 4장 보안 범위에 명시(H-11) | Claude / Gemini | P6 | `docs/REPORT-detail.md` 4장 검산(`grep` 및 정독) |
| 부하 시험 중 엣지·Envoy·앱 구간별 지연 분해 지표 수집 및 외부 부하 발생기 분리(H-01 코로케이션 해소) | {{NAME}} | 상용 후속 | Nginx/Envoy 업스트림 응답 시간 로그 수집 설정 및 별도 부하 노드 실행 |

### 7-1. 이행 상태 (P6 점검, 2026-12-12)
- 공식 단가 기반 요청 1,000건당 비용 확정: **제외** — 사용자 결정(`docs/PROGRESS.md` 결정 10). 위 값은 추정·하한값 표기 그대로다.
- 동적 워커 80 규칙의 Conftest 범위 명시(H-11): **반영** — `docs/REPORT-detail.md` 4-6절 검사 범위 한계.
