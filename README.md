# 패치스텝 (Patchstep)

정기 점검 직후 수천 대의 PC 게임 런처가 동시에 패치 버전, SHA-256 체크섬, 월드 서버 상태를 조회하는 게임 런처 패치 배포 게이트웨이입니다. DKU Solid Cloud(8대 · 8 vCPU / 16 GiB 한도) 위에서 앞단 `edge-nginx` VM, CKS(CloudStack Kubernetes Service) 클러스터, `db-mariadb` VM의 혼합 구성으로 설계했습니다. 인프라는 Terraform 모듈과 Conftest 정책으로 선언적 구축·재생성하고, 애플리케이션은 GitHub Actions CI와 Argo CD 풀 GitOps로 배포합니다.

- **공개 저장소**: https://github.com/hyjunoh/patchstep
- **컨테이너 이미지**: Docker Hub `hyjunoh/patchstep-api:5658d0b` (커밋 SHA 태그, `latest` 미사용)
- **최종 보고서**: `docs/REPORT.pdf` (원본: `docs/REPORT.md`, 상세 실행 기록: `docs/REPORT-detail.md`)

## 완료 상태

- **P0~P6 전 단계 완료**: 설계, IaC 정적 게이트(Conftest·Trivy·`gitleaks`), 서비스 배포, 관측성·SLO, CI/Argo CD GitOps, 접근 제어·RBAC, 전체 `destroy → apply` 재생성, AI 하네스·FinOps 검토를 마쳤습니다.
- **4종 시나리오 실측 완료**: S1(장애 페일오버·DB RPO/RTO), S2(480 RPS 트래픽 성장), S4(비정상 송신 차단·시크릿 로테이션), S5(SBOM 역추적·취약점 패치)를 실측했으며, 마스킹된 근거는 `evidence/`와 `scenarios/`에 수록했습니다.

## 아키텍처 구성도

`edge-nginx` VM, CKS 클러스터, `db-mariadb` VM을 Solid Cloud 공유망(`10.0.0.0/16`)에 배치하고 모든 외부 접근을 VPN으로 격리했습니다.

```mermaid
flowchart TB
  Client["런처·운영 PC\n(VPN)"]
  Ext["GitHub·Docker Hub"]

  subgraph SC["Solid Cloud (10.0.0.0/16)"]
    EdgeVM["edge-nginx VM\n(L1 15s·stale·ufw)"]

    subgraph CKS["CKS patchstep_cks (v1.32.5)"]
      Ctrl["control-1\n(Medium 2/4)"]
      GW["Gateway/patchstep-gw ×2\n(envoy-patchstep-gw)"]
      API["Deployment/patchstep-api\n(2~4 · PDB · HPA)"]
      Valkey["Deployment/valkey\n(L2 30s)"]
      SvcDB["Service+Endpoints/mariadb"]
      Ops["관측·Argo CD\n(worker-1)"]
    end

    DBVM["db-mariadb VM\n(MariaDB·ufw)"]
  end

  PCBackup["본인 PC 백업\n(~/dr-backup)"]

  Client -->|"80"| EdgeVM
  EdgeVM -->|"30080"| GW
  GW -->|"patchstep-route"| API
  API -->|"6379"| Valkey
  API -->|"3306"| SvcDB
  SvcDB -->|"3306"| DBVM
  Ctrl -.->|"제어·스케줄링"| API
  Ops -.->|"443 Pull"| Ext
  Ops -.->|"동기화·9100"| API
  Ops -.->|"9100"| EdgeVM
  Ops -.->|"9100"| DBVM
  DBVM -->|"5분 백업"| PCBackup
```

## 핵심 실측 수치 요약

| 지표 | 목표 | 실측 | 판정 |
|---|---|---|---|
| 정상 10분 가용성 | ≥ 99.5% | **100%** (비-200 0/1,150, 앱 p95 9.7 ms) | 충족 |
| 피크 처리량 (S2) | 480 RPS | **480.0 RPS** (2회 반복) | 충족 |
| 피크 p95 · 에러율 (S2) | < 250 ms · < 0.5% | **1.9 ms** · **0.000%** | 충족 |
| 이중 캐시 (S2, L1+L2) | ≥ 92% | **99.97%** / **99.96%** · DB **0.27건** | 충족 |
| 워커 급정지 완화 (S1) | ≤ 90초 | **46.2초** (자동 우회) | 충족 |
| 파드 페일오버 (S1) | < 30초 | 대체 Ready **7.8초** (실패 0/115) | 충족 |
| 3분 장애 `stale` (S1) | 실패 감소 | 실패 **0/171** (`STALE` 161) | 충족 |
| MariaDB RPO / RTO (S1) | ≤ 5분 / ≤ 10분 | RPO **27.7초**(최악 5분) · RTO **6분 53초** · MATCH | 충족 |
| 비정상 송신 대응 (S4) | 탐지 ≤ 2분 · 총 ≤ 10분 · 0건 | 탐지 **61초** · 1차 **2분 7초** · 총 **5분 14초** · 차단 후 **0건** | 충족 |
| 취약점 패치 (S5) | 역추적 ≤ 30초 · 0건 · ≤ 15분 | 역추적 **0.8초**(생성 포함 4.1초) · **0건** · **3분 23초** | 충족 |
| 전체 `destroy → apply` | ≤ 30분 · 기능 복구 | 기능 전부 통과 · 총 **59분 57초** | **미충족** |
| IaC · Conftest · 시크릿 | 미조치 0 · 차단 100% · 시크릿 0 | 8종 통과 · 예외 2건 · 위반 4/4 차단 · 35커밋 0건 | 충족 |
| 월 비용 (AWS 서울 환산) | 월·사용자당·천건당 산정 | **$160.96/월** (등록 $0.00322/명, DAU $0.01150/명) | 산정 완료 |

- **한계**: HPA 실확장 미실측(L1 고적중으로 API CPU 4~6%), 엣지 커널 CRITICAL **957건** 잔여(재부팅 미적용), 전체 재생성 30분 목표 미충족(**59분 57초**). 상세 조건과 개선안은 `docs/REPORT.md` 참조.

## 재현 방법

비밀 값 입력은 사람이 별도 터미널에서 수행하고, `terraform destroy`·`apply`와 `git push`는 사람 승인 후 실행합니다(상세 런북: `docs/REPORT.md` 부록 B).

1. **변수 준비**: `terraform/terraform.tfvars.example`을 `terraform/terraform.tfvars`로 복사해 Solid Cloud API 키, `shared_network_id`, SSH 키 경로, VPN SNAT CIDR(`{{VPN_NAT_IP}}/32`), `db_app_password`를 채웁니다(기존 데이터 보존 시 `scripts/backup.sh`로 백업·`.meta` 확보).
2. **정리·계획·정책 검증**: 재생성 시 `terraform plan -destroy` → `terraform destroy` 후 콘솔 `0 Used`를 확인합니다. `terraform plan` 출력을 `jq`로 정제해 `conftest test`(9/9) 통과를 확인합니다.
3. **인프라 배포**: `terraform apply`로 CKS·`edge-nginx`·`db-mariadb`를 생성합니다(CKS `errorcode 530` 발생 시 콘솔 Error VM 삭제 후 `plan`·재시도).
4. **`kubeconfig` 확보**: 컨트롤 노드의 `/etc/kubernetes/admin.conf`를 `~/.kube/patchstep.config`로 복사하고 원격 임시 사본을 삭제합니다.
5. **클러스터 부트스트랩**: `scripts/bootstrap-cluster.sh`를 실행합니다(`rc=3` 시 사람이 별도 터미널에서 Secret 2종을 생성한 뒤 재실행하면 Argo CD가 앱·Valkey·egress 정책을 자동 복구).
6. **엔드포인트 동기화**: `ssh-keygen -R <edge> <db>`로 기존 호스트 키 충돌을 정리한 뒤 `scripts/sync-endpoints.sh --mode=workers --with-db-egress`를 실행합니다.
7. **DB 복원 및 최종 검증**: `scripts/restore.sh ~/dr-backup/<최신.sql.gz>`로 `.meta` MATCH를 확인하고, 앱 `SHOW GRANTS`·`1045`, 엣지 `/healthz`·`/api/v1/manifest`(`200`, `MISS→HIT`), `s5-scan.sh edge` 및 Argo CD admin 정리를 검증합니다.

## 저장소 구조

- `docs/`: 실행 계획(`PLAN.md`), 단계 절차(`EXECUTION_PROMPT.md`), 진행 현황(`PROGRESS.md`), 최종 보고서(`REPORT.md`·`REPORT.pdf`), 상세 실행 기록(`REPORT-detail.md`), PDF 인쇄 스타일(`report-print.css`)
- `terraform/`: CKS·`edge-nginx`·`db-mariadb` 모듈, `terraform.tfvars.example`, Conftest OPA/Rego 정책(`policies/`)
- `app/`: 패치스텝 매니페스트 API 서버, 멀티스테이지 `Dockerfile`, `.dockerignore`
- `k8s/`: 패치스텝 Helm 차트(`patchstep/`), Gateway API(`gateway/`), 관측성(`observability/`), Argo CD(`argocd/`), RBAC(`rbac/`)
- `scripts/`: 엔드포인트 동기화, 클러스터 부트스트랩, 백업·복구, 타임라인·장애 주입, 로그 마스킹·AIOps·초안 위임 스크립트
- `tests/`: k6 단계 부하 테스트(`k6-s2.js`, `k6-job.yaml`) 및 S4 모의 송신 스크립트
- `scenarios/`: S1(장애)·S2(성장)·S4(보안)·S5(취약점) 시나리오별 타임라인과 포스트모템
- `evidence/`: 단계·시나리오별 검증 로그 및 마스킹된 증거 자료
- `ai-log.md` · `THIRD_PARTY.md`: AI 활용·오류 검증 기록 및 오픈소스 라이선스 목록

## 보안 안내

- 실제 `terraform.tfvars`, `*.tfstate*`, `*kubeconfig*`, 키 파일(`*.pem`, `*.key`, `.env`, `.ovpn` 등)은 절대 커밋하지 않습니다(`.gitignore` 제외 및 `gitleaks` 검사 대상).
- 문서·코드·로그·캡처에 실제 IP, 이름, 학번 등 민감 정보나 개인정보를 쓰지 않으며 자리표시자(`****`, `{{EDGE_IP}}`, `{{NODE_IP}}`, `{{STUDENT_ID}}`, `{{NAME}}`)로 마스킹합니다.
- `terraform apply`·`destroy` 및 인프라 변경은 사람이 `plan`과 `git diff`를 확인한 뒤 승인·실행합니다.
