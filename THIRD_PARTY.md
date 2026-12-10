# THIRD_PARTY — 사용 오픈소스·도구 목록 (초안, P0)

> M-13: 이름·실제 고정 버전·라이선스·출처, GPL/AGPL 조건 검토. **P0 초안**이며 버전은 실제 설치·확인한 것만 적고, 나머지는 `미확인`으로 둔다. P6(D-17)에서 확정한다.

| 이름 | 버전(실측/고정) | 라이선스 | 공식 출처 | 비고 |
|---|---|---|---|---|
| Terraform CLI | v1.17.1 (실측) | BUSL-1.1 (v1.6+) | https://github.com/hashicorp/terraform | 오픈소스 아님(소스 공개). 과제 내부 사용, 재배포·경쟁 제품 아님 — P6 조건 확인 |
| CloudStack Terraform Provider | `~> 0.5.0` (고정 예정) | Apache-2.0 | https://github.com/cloudstack/terraform-provider-cloudstack | 미확인(P1 `init` 후 lock 버전 기록) |
| kubectl | v1.32.5 (실측) | Apache-2.0 | https://github.com/kubernetes/kubectl | CKS 1.32.5와 일치 |
| Trivy | 0.76.1 (고정, `aquasec/trivy:0.76.1@sha256:790fd66d…6c06c`) | Apache-2.0 | https://github.com/aquasecurity/trivy | CVE-2026-33634 대응 고정 |
| Docker Desktop | 4.102.0 (Engine 29.10.1, 실측) | 상용(Docker Subscription Service Agreement; 개인·교육 무료) | https://www.docker.com/products/docker-desktop/ | 로컬 빌드·Trivy 컨테이너 실행. Docker Engine(Moby)은 Apache-2.0 |
| python:3.11.4-slim-bullseye (S5 취약 기준 이미지) | `sha256:40319d0a…0d4952` (2023-07-22) | PSF-2.0 + Debian 패키지 각 라이선스(GPL/LGPL 포함) | https://hub.docker.com/_/python | S5 '전' 상태 재현용. 배포는 미수정 공개 이미지 그대로 |
| Helm | v3.22.0 (고정, 공식 zip SHA-256 대조) | Apache-2.0 | https://github.com/helm/helm | v3.22.2 존재하나 계획 고정값 유지 |
| gitleaks | 8.30.1 (실측, pre-commit rev v8.30.1) | MIT | https://github.com/gitleaks/gitleaks | |
| pre-commit | 4.7.0 (실측, `uv tool`) | MIT | https://github.com/pre-commit/pre-commit | |
| TFLint | 0.66.0 (실측) | MPL-2.0 | https://github.com/terraform-linters/tflint | |
| Conftest | 0.71.1 (실측, OPA 1.21.1, 공식 zip SHA-256 대조) | Apache-2.0 | https://github.com/open-policy-agent/conftest | |
| k6 | v1.2.3 (실측) | AGPL-3.0 | https://github.com/grafana/k6 | 내부 부하 시험 실행만 |
| jq | 1.8.2 (실측) | MIT | https://github.com/jqlang/jq | plan JSON 정제 |
| ShellCheck | 0.12.0 (실측) | GPL-3.0 | https://github.com/koalaman/shellcheck | 로컬 정적 검사 도구로만 실행 |
| Envoy Gateway (Helm `oci://docker.io/envoyproxy/gateway-helm`) | v1.8.6 (P0 확정) | Apache-2.0 | https://github.com/envoyproxy/gateway | K8s 1.32 지원 마지막 계열(v1.8: 1.32~1.35). **EOL 2026-11-08 경과** — CKS 1.32.5 고정 때문의 잔존 위험 |
| Argo CD (Helm `argo/argo-cd`) | 차트 10.2.2 / v3.4.6 (P0 확정) | Apache-2.0 | https://github.com/argoproj/argo-cd | 3.4 시험 K8s: 1.32~1.35 |
| kube-prometheus-stack | 차트 94.6.0 / operator v0.95.2 (P0 확정) | Apache-2.0 | https://github.com/prometheus-community/helm-charts | `kubeVersion >=1.25.0-0` |
| metrics-server | 차트 3.13.1 / 0.8.1 (P0 확정) | Apache-2.0 | https://github.com/kubernetes-sigs/metrics-server | 0.9.x는 K8s 1.34+만 지원 → 0.8.x 고정 |
| Python (CPython) | 3.15.2 (실측) | PSF-2.0 | https://www.python.org/ | 하네스 스크립트 실행 |
| Git | 2.56.0.windows.4 (실측) | GPL-2.0 | https://git-scm.com/ | 내부 도구 사용(배포·수정 없음) |
| Antigravity CLI (agy) | 1.5.27 (실측) | 미확인(상용 도구) | 미확인 | Gemini 초안 위임 |
| Claude Code | 2.1.340 (실측) | 상용 | https://claude.com/claude-code | 메인 세션 |

## GPL/AGPL 검토 (초안)
- Git(GPL-2.0)·ShellCheck(GPL-3.0): 로컬 도구로만 실행, 수정·재배포 없음 → 소스 공개 의무 없음.
- k6(AGPL-3.0): 수정 없이 내부 부하 시험에만 실행, 네트워크 서비스로 제공하지 않음 → AGPL §13 의무 해당 없음(P6 확정).
- MariaDB(GPL-2.0), Grafana·k6(AGPL-3.0): P1~P4 도입 시 추가, P6 확정.
