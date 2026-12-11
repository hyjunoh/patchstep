# AIOps 진단 기록 (S4-egress #1/2)

- 시나리오: `S4-egress`
- 알림 이름: `PatchstepEgressSpike`
- 회차: `1/2`
- 시작 시각: `2026-12-11T21:46:56Z` / `2026-12-12 06:46:56 KST`
- 종료 시각: `2026-12-11T21:47:26Z` / `2026-12-12 06:47:26 KST`
- 소요 시간: `30초` (상한 `180초`)
- 종료 코드: `0`
- 사용 옵션: `claude -p <프롬프트> --max-turns 8 --permission-mode dontAsk --setting-sources project --strict-mcp-config --append-system-prompt-file CLAUDE.md --output-format text`
- 메모: PatchstepEgressSpike firing pod=s4-mock-sender

## 진단 출력 (마스킹됨)

# PatchstepEgressSpike 1차 진단 — `s4-mock-sender` (2026-12-12 06:47 KST)

`s4-mock-sender` 파드가 약 1초에 2 MiB씩 클러스터 밖 대상으로 데이터를 보내고 있습니다. 이 네임스페이스에는 송신을 막는 NetworkPolicy가 없어서 송신이 전부 성공하고 있습니다. 로그에는 비밀로 보이는 값이 찍힌 줄이 하나 있습니다. 조치는 하나도 실행하지 않았습니다.

## 1. 원인 가설

| # | 가설 | 확신도 | 한 줄 이유 |
|---|---|---|---|
| A | 계획된 S4 송신 시험 파드가 알림을 일으켰다 (사고가 아님) | **상** | 라벨이 `part-of=patchstep-s4-test`이고, 받는 쪽이 `mock-sink.mock-sink.svc:19999`입니다. 코드에 "S4 더미 시크릿 노출 주입"이라는 주석이 있습니다. |
| B | `patchstep` 네임스페이스에 들어온 이상 파드가 데이터를 빼내고 비밀을 노출했다 (실제 사고) | **중** (시험 여부는 사람이 확인해야 함) | 시험이든 아니든 보이는 현상은 같습니다. 외부 송신이 막히지 않았고, 비밀이 로그에 찍혔습니다(`****`로 마스킹됨). |

## 2. 근거

| 명령 | 핵심 결과 |
|---|---|
| `kubectl get pods -n patchstep --sort-by=.metadata.creationTimestamp` | `s4-mock-sender`가 알림 79초 전에 새로 만들어졌습니다. Deployment에 속하지 않은 단독 파드입니다. `patchstep-api` 2개와 `valkey`는 정상입니다(재시작 0, valkey는 36시간 전 1회). |
| `kubectl get networkpolicy -n patchstep` | `No resources found` — 송신 제한 정책이 없습니다. |
| `kubectl describe pod s4-mock-sender -n patchstep` | 이미지는 `python:3.13-alpine`, ServiceAccount는 `default`입니다. 인라인 스크립트가 64 KiB 조각으로 연결 한 번에 2 MiB를 보내고 1초마다 반복합니다. `S4_DURATION=900`이라 약 15분 동안 이어집니다. 받는 곳은 `mock-sink.mock-sink.svc:19999`입니다. |
| `../scripts/masked-logs.sh pod/s4-mock-sender --tail=100` | 첫 줄이 `21:45:41Z leak ****`(비밀이 찍혔고 마스킹됨)이고, 그 뒤로 1초마다 `sent ok`가 이어집니다. 실패는 없습니다. |
| `kubectl top pods -n patchstep` | `s4-mock-sender`는 CPU 3m, 메모리 6Mi로 자원 사용에는 이상이 없습니다. |

**`--tail` 관련:** 힌트대로 `--tail=50`로 보면 `leak` 줄이 범위 밖이라 안 보였습니다. `--tail=100`으로 다시 봐서 찾았습니다.

## 3. 사람이 실행할 런북 단계 (제안)

1. **시험 여부 확인.** 지금 S4 시험 중인지 확인합니다. 시험이 아니면 가설 B로 보고 사고 대응으로 올립니다.
2. **차단 전 증거 보존.**
   - 원본은 저장소 밖에 둡니다: 파드 YAML과 describe 결과, 원본 로그, 송신 시각 구간.
   - 저장소에는 마스킹한 사본만 넣습니다.
3. **송신 즉시 차단.** `NetworkPolicy/patchstep-egress-allow`를 적용합니다. 기본은 꺼져 있으므로 차트 값을 켜서 Git 커밋하고 Argo CD로 동기화하거나, 런북의 예외 절차를 씁니다. 적용 뒤 `sent fail`로 바뀌는지 마스킹 로그로 확인합니다.
4. **DB 송신 허용 갱신.** `scripts/sync-endpoints.sh --mode=workers --with-db-egress`를 실행해 정책을 켠 뒤에도 API에서 DB로 가는 송신은 허용되게 합니다. 이어서 API가 200을 주는지 확인합니다.
5. **`edge-nginx` 송신 잠금.**
6. **노출 의심 시크릿 로테이션.**
   - 로그에 찍힌 키를 로테이션합니다. 시험이면 더미 키이므로, 절차를 연습하는 것으로 기록합니다.
   - 실제 사고면 DB 비밀번호 로테이션 스크립트도 실행합니다.
7. **정리.** 시험이 끝나면 `s4-mock-sender`를 삭제하고, 파드를 누가 어떻게 만들었는지(감사 로그) 확인합니다.

## 4. 확인하지 못한 것

- **실제 송신량:** Prometheus 메트릭과 알림 라벨 원문은 권한 밖이라 직접 보지 못했습니다. 스크립트 동작으로 미루어 약 2 MiB/s로 추정합니다.
- **받는 쪽:** `mock-sink` 네임스페이스와 그 파드가 실제로 시험용 싱크인지는 권한 밖이라 확인하지 못했습니다.
- **마스킹된 값:** `****` 자리에 원래 무엇이 찍혔는지는 마스킹 때문에 모릅니다. 진짜 비밀인지 더미인지는 원본 로그로 확인해야 합니다.
- **파드 생성 주체:** 누가 만들었는지 알려면 감사 로그가 필요하고, 노드 상태도 봐야 하는데 둘 다 권한 밖입니다.
- **Envoy Gateway 경로:** `envoy-gateway-system`의 데이터플레인과 이 시각 API 가용성 SLI를 보지 못했습니다.

---
## 사람 재확인 (Claude 명령 재확인, 2026-12-12 06:55 KST)
- 가설 A(계획된 S4 송신 시험) **적중**, 가설 B(실제 유출) 대응 런북도 실제 절차와 같은 순서(증거 보존 → NetworkPolicy → `sync-endpoints --with-db-egress` → edge 잠금 → 로테이션 → 정리)였다. 진단 30초, 조치 실행 0건.
- 근거 대조: 송신 파드 생성 시각·NetworkPolicy 없음·`leak ****` 마스킹 줄·`sent ok` 반복 — PC 측 sink.log(차단 전 파드 157건)·Prometheus 알림(pod=s4-mock-sender)과 일치.
- 틀린 서술 1건: 요약의 "클러스터 밖 대상으로 데이터를 보내고 있다" — 수신 대상은 클러스터 안 `mock-sink` ns 파드(근거 표에는 `mock-sink.mock-sink.svc:19999`로 정확히 적음).
- 시나리오 한계: 송신 파드 라벨(`part-of=patchstep-s4-test`)과 스크립트 주석이 시험임을 드러내 1순위 가설이 쉬워졌다. 실제 사고 재현이라면 라벨·주석 없는 송신 파드를 써야 한다.
- 권한 밖으로 남긴 항목(Prometheus 수치·mock-sink 실체·마스킹 원문·감사 로그)은 Claude가 PromQL·sink.log·원본 보존 폴더로 확인했다 → `evidence/S4-egress-rotation.txt`.
