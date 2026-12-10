# 패치스텝 (Patchstep)

DKU Solid Cloud 위에서 경로 H(앞단 `edge-nginx` VM + CKS 쿠버네티스 + `db-mariadb` VM)로 구성하고 Terraform으로 구축·재생성하는 게임 런처 패치 배포 게이트웨이입니다.

- **공개 저장소**: https://github.com/hyjunoh/patchstep (W-04)
- **컨테이너 이미지**: Docker Hub `hyjunoh/patchstep-api:<COMMIT_SHA>` (`latest` 미사용)

## 현재 상태 및 목표

- **진행 상태**: P0(저장소·가드레일·사전 점검) 진행 중이며 실측 수치는 아직 없습니다. 모든 실측 결과는 측정 완료 후 `evidence/` 기준으로 채웁니다.
- **목표 (미측정)**: 가용성 SLO 99.5% 이상, 피크 480 RPS 기준 p95 250ms 미만

## 저장소 구조

- `docs/`: 실행 계획(`PLAN.md`), 단계 절차(`EXECUTION_PROMPT.md`), 진행 현황(`PROGRESS.md`), 최종 리포트(`REPORT.md`·`REPORT.pdf`)
- `terraform/`: CKS·`edge-nginx`·`db-mariadb` 모듈, `terraform.tfvars.example`, Conftest OPA/Rego 정책(`policies/`)
- `app/`: 패치스텝 매니페스트 API 서버, 멀티스테이지 `Dockerfile`, `.dockerignore`
- `k8s/`: 패치스텝 Helm 차트(`patchstep/`), Gateway API(`gateway/`), 관측성(`observability/`), Argo CD(`argocd/`), RBAC(`rbac/`)
- `scripts/`: 엔드포인트 동기화, 클러스터 부트스트랩, 백업·복구, 타임라인·장애 주입, 로그 마스킹·AIOps·초안 위임 스크립트
- `tests/`: k6 단계 부하 테스트(`k6-s2.js`, `k6-job.yaml`) 및 S4 모의 송신 스크립트
- `scenarios/`: S1(장애)·S2(성장)·S4(보안)·S5(취약점) 시나리오별 타임라인과 포스트모템
- `evidence/`: 단계·시나리오별 검증 로그 및 마스킹된 증거 자료

## 보안 안내

- 실제 `terraform.tfvars`, `*.tfstate*`, `*kubeconfig*`, 키 파일(`*.pem`, `*.key`, `.env`, `.ovpn` 등)은 절대 커밋하지 않습니다(`.gitignore` 제외 및 `gitleaks` 검사 대상).
- 문서·코드·로그·캡처에 실제 IP, 이름, 학번 등 민감 정보나 개인정보를 쓰지 않으며 자리표시자(`****`, `{{EDGE_IP}}`, `{{NODE_IP}}`, `{{STUDENT_ID}}`, `{{NAME}}`)로 마스킹합니다.
- `terraform apply`·`destroy` 및 인프라 변경은 사람이 `plan`과 `git diff`를 확인한 뒤 승인·실행합니다.
