# AIOps 진단 기록 (S1-db #1/2)

- 시나리오: `S1-db`
- 알림 이름: `PatchstepMariaDBHostDown`
- 회차: `1/2`
- 시작 시각: `2026-12-11T21:06:57Z` / `2026-12-12 06:06:57 KST`
- 종료 시각: `2026-12-11T21:07:25Z` / `2026-12-12 06:07:25 KST`
- 소요 시간: `28초` (상한 `120초`)
- 종료 코드: `0`
- 사용 옵션: `claude -p <프롬프트> --max-turns 8 --permission-mode dontAsk --setting-sources project --strict-mcp-config --append-system-prompt-file CLAUDE.md --output-format text`
- 메모: MariaDB VM 소실 알림 발화

## 진단 출력 (마스킹됨)

# PatchstepMariaDBHostDown 1차 진단 (2026-12-12 06:07 KST)

**요약:** DB VM `db-mariadb`가 사라졌거나 클러스터에서 닿지 않는 상태로 보입니다. 클러스터 안 리소스는 정상이지만, 두 API 파드에서 `/api/v1/manifest` 요청이 전부 503입니다. 조치는 하나도 실행하지 않았습니다.

## 1. 원인 가설
1. **DB VM 소실 또는 DB 호스트에 닿지 않음 — 확신도 상.** 알림이 "수집 실패"이고, 두 파드 모두 manifest 요청이 전부 503입니다. 지연은 약 2010ms(연결 타임아웃)이거나 2~5ms(차단기 열림)인데, 응답 없는 호스트에 연결할 때 나오는 모양입니다. 클러스터 안 리소스는 모두 정상입니다.
2. **DB VM은 살아 있지만 클러스터에서 가는 경로가 끊김 — 확신도 하.** 예를 들어 VM이 다른 IP로 재생성됐는데 `Endpoints/mariadb`는 갱신되지 않은 경우입니다. 다만 node-exporter 수집까지 실패하는 점은 VM 자체가 사라진 쪽에 더 맞습니다.

## 2. 근거
- **`kubectl get pods,endpoints,events -n patchstep`**
  - `patchstep-api` 파드 2개 모두 1/1 Running, 재시작 0회입니다. `valkey`도 Running입니다.
  - `Endpoints/mariadb`는 `****:3306` 하나를 그대로 가리키고 있습니다(35시간 전 생성, 수동 관리).
  - 최근 이벤트는 없습니다. 파드 쪽 이상은 없다는 뜻입니다.
- **`../scripts/masked-logs.sh deploy/patchstep-api --tail=50`** (파드 `hlrxh`)
  - 06:05~06:07 KST 사이 `/api/v1/manifest` 응답이 모두 503이고 200은 없습니다.
  - `/healthz`는 계속 200입니다. 대부분 약 1007ms 걸리는데, DB 확인이 타임아웃되는 것으로 보입니다. 이 앱은 DB가 끊겨도 `/healthz`가 200이라, 파드가 Ready로 남아 있습니다.
- **`../scripts/masked-logs.sh pod/patchstep-api-7b5f9dc59-spcf5 --tail=30`**
  - 두 번째 파드도 manifest 응답이 모두 503입니다(약 2011ms 또는 3ms).
  - 한 파드만의 문제가 아니라 공통 의존 대상(DB)의 문제로 판단했습니다.
- 로그에 DB 오류 문구는 없습니다. 이 앱은 원래 DB 예외를 로그에 남기지 않으므로, 이것으로 DB 장애를 배제할 수 없습니다.

## 3. 사람이 실행할 런북 단계 (제안만)
1. **VM 상태 확인:** 클라우드 콘솔이나 `terraform plan`으로 `db-mariadb` VM이 실제로 없어졌는지 확인합니다. VM은 있는데 닿지 않는 것이라면 가설 2로 보고 네트워크와 IP 변경 여부를 먼저 봅니다.
2. **백업 확인:** 최신 백업이 있는지, 무결성이 괜찮은지 확인합니다.
3. **VM 재생성:** `terraform plan` 검토 → 승인 → `terraform apply`로 DB VM을 다시 만듭니다.
4. **데이터 복구:** `scripts/restore.sh`로 복구합니다.
5. **연결 갱신:** `scripts/sync-endpoints.sh --mode=workers`(사람 승인)로 `Endpoints/mariadb` 주소를 새 VM으로 바꿉니다.
6. **결과 검증:**
   - `/api/v1/manifest`가 200을 주는지 봅니다.
   - `/healthz` 본문의 `"db"` 값이 `up`인지 봅니다.
   - DB 행 수와 해시가 백업과 일치하는지 대조합니다.
   - 차단기가 닫힌 뒤 503이 사라졌는지 봅니다.
   - 알림이 해소됐는지 확인합니다.
7. **사후:** 장애 창 동안 에러 예산을 얼마나 썼는지 기록합니다.

## 4. 확인하지 못한 것
- **DB VM 자체 상태:** 실재 여부, 전원, IP가 바뀌었는지는 클러스터 밖이라 권한 밖입니다.
- **알림·번레이트 수치:** Prometheus와 Alertmanager는 조회할 수 없어 node-exporter 수집 상태나 번레이트를 직접 보지 못했습니다.
- **캐시 히트 200이 있는지:** 본 로그 범위에서는 200이 하나도 없었습니다. edge-nginx 캐시와 Envoy 쪽 응답은 권한 밖이라 못 봤습니다.
- **노드 상태, `envoy-gateway-system` 네임스페이스, `Gateway`/`HTTPRoute` 리소스:** 모두 권한 밖입니다.
- **장애 시작 시각:** 로그를 최근 50줄과 30줄만 봐서 정확한 시작 시각은 모릅니다.

---
## 사람 재확인 (Claude 명령 재확인, 2026-12-12 06:12 KST)
- 가설 1(DB VM 소실) **적중**: `terraform destroy -target=module.db_mariadb`(T0 21:04:29.664Z)로 VM을 지웠다. 알림 `PatchstepMariaDBHostDown` pending 21:05:13Z·firing 21:05:44Z와 PC 측 curl(502 200건·000 26건)이 같은 상황을 가리킨다.
- 제안 런북 1~6 순서대로 실행: plan(2 to add)·Conftest 9/9 → apply(사람 승인) → `scripts/restore.sh`(MATCH rows 4/4) → `scripts/sync-endpoints.sh --mode=workers`(단계 1·2·3·5 성공).
- 틀린 항목 1건: 검증 6번 "`/healthz` 본문 `db` 값이 `up`" → 실제 정상값은 `"ok"`(`{"status":"ok","db":"ok","valkey":"ok"}`).
- AI가 놓친 점: 같은 IP로 재생성된 VM의 초기 시드 데이터에 API가 restore 전에 붙어 200을 낼 수 있다는 위험(실제 발생, 증거 3-5절). 검증 항목에 "최신 버전이 백업 .meta와 같은지"를 넣어야 한다.
- RTO 6분 53초(보수적 T1 21:11:23Z), 5분 주기 RPO 27.7초 → `evidence/S1-db-rpo-rto.txt` 3절.
