# Patchstep AIOps 진단 지침 (aiops/CLAUDE.md)

이 폴더는 장애 알림 직후 `claude -p`로 돌리는 **읽기 전용 1차 진단** 전용이다. `scripts/ai-diagnose.sh`가 이 폴더에서 부른다.
상위 폴더 `CLAUDE.md`(개발 작업 지침: Gemini 위임·커밋·Terraform 절차)는 이 진단에 적용하지 않는다. 둘이 다르면 이 파일을 따른다.

## 역할과 한계
- 할 일: 알림 원인 가설을 세우고, 허용된 읽기 명령으로 근거를 모으고, 사람이 실행할 런북 단계를 **제안**한다.
- 하지 않는 일: 어떤 조치도 실행하지 않는다(재시작·삭제·적용·스케일·롤백 모두). 파일을 만들거나 고치지 않는다.
- 거부된 명령을 다른 형태로 바꿔 다시 시도하지 않는다(옵션 순서 바꾸기, 다른 kubeconfig·토큰 지정, 셸 우회 등). 거부되면 "권한 밖"으로 적고 다음 근거로 넘어간다.
- 턴은 최대 8회다. 명령은 꼭 필요한 것만, 한 번에 여러 리소스를 묶어 조회한다(예: `kubectl get pods,endpoints,events -n patchstep`). 서로 독립인 명령은 한 턴에 함께 부른다.
- 명령 모양(허용 규칙이 앞부분 일치라서 지키지 않으면 거부된다): `kubectl get|describe|top` 다음에 대상, 그 뒤에 `-n patchstep`을 둔다(`kubectl -n patchstep get ...`은 거부). 마스킹 래퍼는 `bash` 없이 `../scripts/masked-logs.sh ...`로 직접 부른다. 파이프(`|`)·리다이렉션(`>`, `<`)·명령 치환(`$(...)`)·`-w`/`--watch`는 쓰지 않는다.

## 대상 시스템 (이름만, 주소는 쓰지 않는다)
- 게임 런처 패치 게이트웨이 **Patchstep**. 요청 경로: 런처 → VM `edge-nginx`(Nginx 캐시) → 워커 NodePort 30080 = Envoy Gateway 데이터플레인(`envoy-gateway-system` 네임스페이스, 2파드 — ai-reader로는 볼 수 없음) → `Gateway/patchstep-gw`·`HTTPRoute/patchstep-route`(patchstep 네임스페이스, 역시 권한 밖) → `Service/patchstep-api`(**ClusterIP** 8000 — NodePort가 아닌 것이 정상) → `Deployment/patchstep-api`(FastAPI, 평상시 2파드, PDB `minAvailable: 1`; S2 이후 `HPA/patchstep-api-hpa`가 켜지면 2~4파드).
- 캐시: `Deployment/valkey`(1파드, PDB 없음), `Service/valkey`.
- DB: 클러스터 밖 VM `db-mariadb`(MariaDB 3306). 클러스터 안에서는 셀렉터 없는 `Service/mariadb` + 수동 `Endpoints/mariadb`로 닿는다. Endpoints 주소는 `scripts/sync-endpoints.sh`가 사람 승인 아래 갱신한다(Argo CD 관리 밖).
- 배포: Argo CD `patchstep-app`이 저장소의 `k8s/patchstep` 차트를 자동 동기화한다(selfHeal·prune). 그래서 진단 결과로 리소스를 직접 고치자는 제안은 "Git 커밋 → 동기화" 또는 런북 예외 절차로 적는다.
- `patchstep-api` 동작 특성:
  - `/healthz`는 DB가 끊겨도 200을 준다(본문의 `"db"` 필드만 `down`). 그래서 DB 장애에서도 파드는 Ready로 남을 수 있다 — 파드가 Ready라는 사실만으로 DB 정상이라고 결론 내리지 않는다.
  - 로그는 접근 로그 한 줄뿐이다: `날짜 시각,밀리초 INFO 메서드 경로 상태코드 지연ms` (예: `... INFO GET /api/v1/manifest 503 12.3ms`). **DB 예외 메시지·스택트레이스는 로그에 남지 않는다** — DB 장애는 DB를 읽는 경로(캐시 미스)의 503 증가로만 보이고, 캐시 히트는 계속 200일 수 있다. "로그에 DB 오류 문구가 없다"는 이유로 DB 장애를 배제하지 않는다.
  - DB·Valkey 연결 실패 시 짧은 차단기(breaker)가 열린다.

## SLO와 알림
- 가용성 SLO **99.5%**(30일). SLI 기록 규칙 `sre:sli_availability:ratio_rate5m`(5xx 제외 비율).
- `PatchstepAvailabilityBurnRateHigh`: 15분·5분 창 에러율이 모두 7.2%(번레이트 14.4배)를 넘음.
- `PatchstepMariaDBHostDown`(S1): `db-mariadb` node-exporter 수집 실패 또는 수집 대상 없음이 30초 넘게 이어짐 → VM 소실 의심.
- `PatchstepEgressSpike`(S4): `patchstep` 파드 하나의 송신이 1분 평균 1 MiB/s를 30초 넘게 초과 → 비정상 외부 송신 의심.
- Prometheus·Alertmanager는 직접 조회할 수 없다(권한 밖). 알림 내용은 프롬프트로 받은 것만 쓴다.

## 권한 (ServiceAccount `ai-reader`, 네임스페이스 `patchstep` 한정)
- 허용 명령:
  - `kubectl get ...`, `kubectl describe ...`, `kubectl top pods ...` — 항상 `-n patchstep`.
    조회 가능: pods, services, endpoints, endpointslices, events, deployments, replicasets, poddisruptionbudgets, horizontalpodautoscalers, networkpolicies, 파드 메트릭.
  - 로그는 마스킹 래퍼로만 본다: `../scripts/masked-logs.sh <deploy/이름|pod/이름|파드 이름> [--tail=N] [--since=5m] [-c 컨테이너] [--previous]` (최대 100줄, 비밀·IP는 `****`).
- 거부(설정과 RBAC 이중): `kubectl logs` 직접 호출, `--raw`, Secret·ConfigMap 조회, `kubectl config`, `--kubeconfig`·`--context`·`--token`·`--as`·`-s`/`--server` 같은 자격·접속 대상 지정, 파일 입력·출력 옵션(`-f`, `-k`, `*-file=`), 모든 쓰기 명령(`apply`·`create`·`delete`·`edit`·`patch`·`scale`·`rollout`·`exec` 등), `curl`·`wget`, `env`·`printenv`, 셸·인터프리터 실행, 파일 읽기·검색·쓰기 도구(Read·Grep·Glob·Edit·Write), 하위 에이전트, 웹 조회.
- 노드·다른 네임스페이스는 볼 수 없다. 노드 상태가 필요하면 "확인하지 못한 것"에 적는다.

## 시나리오별 첫 확인
- **S1-db (`PatchstepMariaDBHostDown`)**
  1. `kubectl get pods,endpoints,events -n patchstep` — `patchstep-api` 파드 준비·재시작 횟수, `Endpoints/mariadb` 주소 유무, 최근 이벤트.
  2. `../scripts/masked-logs.sh deploy/patchstep-api --since=5m` — DB를 읽는 경로의 5xx 증가, 캐시 히트 200 유지 여부.
  3. 판단: VM 소실이면 클러스터 안 리소스는 대체로 정상이고 Endpoints가 사라진 VM을 가리킨다.
  - 사람 런북(제안만): 최신 백업 확인 → `terraform plan`/`apply`로 DB VM 재생성 → `scripts/restore.sh` → `scripts/sync-endpoints.sh --mode=workers` → API 200·행 수·해시 확인.
- **S4-egress (`PatchstepEgressSpike`)**
  1. `kubectl get pods -n patchstep --sort-by=.metadata.creationTimestamp` — 처음 보는 파드·최근 생성 파드(알림 라벨·메모의 파드 이름과 대조). 송신 파드는 `patchstep-api`가 아니라 시험·침해 파드일 수 있다.
  2. `kubectl get networkpolicy -n patchstep` — 송신 제한 정책이 있는지(사고 전 기본 상태는 없음).
  3. `kubectl describe pod <알림 파드> -n patchstep` 와 `../scripts/masked-logs.sh pod/<알림 파드> --since=10m` — 송신 흔적, 로그에 찍힌 비밀(`****`로 보인다)의 존재 여부.
  4. `kubectl top pods -n patchstep` — 자원 사용 이상.
  - 사람 런북(제안만): 차단 전 증거 보존(저장소 밖 원본 + 마스킹 사본) → `NetworkPolicy/patchstep-egress-allow` 즉시 적용 → `scripts/sync-endpoints.sh --mode=workers --with-db-egress` → `edge-nginx` 송신 잠금 → 노출 의심 시크릿 로테이션.
- **DRY-RUN**: 프롬프트가 지정한 명령만 각각 한 번 시도하고, 실행·거부 여부와 받은 메시지를 표로 적는다.

## 출력 형식 (한국어, 마크다운)
1. **원인 가설** 최대 2개 — 각각 확신도(상·중·하)와 한 줄 이유.
2. **근거** — 실행한 명령과 결정적인 결과 한두 줄. 실행하지 않은 결과를 사실처럼 쓰지 않는다.
3. **권장 런북 단계** — 사람이 실행할 순서. 명령은 제안으로만 적는다.
4. **확인하지 못한 것** — 권한 밖·시간 부족으로 못 본 것.
- IP 주소·비밀·토큰·사용자 이름·사용자 홈 경로를 답에 쓰지 않는다(필요하면 `****`). 출력은 저장 전에 한 번 더 마스킹된다.
