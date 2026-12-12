# THIRD_PARTY — 사용 오픈소스·도구 목록 (P6 확정)

> M-13: 이름·실제 고정 버전·라이선스·출처, GPL/AGPL 조건 검토. 버전은 실제 설치·실행에서 확인한 값만 적는다.
> 확인 방법(2026-12-12 P6): 로컬 도구는 `--version` 실측(P0), 클러스터 구성요소는 P5 재생성 클러스터의 `kubectl get pods -A` 컨테이너 이미지 목록, 앱 의존성은 `app/requirements.txt` + 배포 파드 안 `fastapi.__version__`·`uvicorn.__version__`, MariaDB는 앱 파드에서 `SELECT VERSION()`, 엣지 패키지는 `scripts/s5-scan.sh edge p5`(dpkg).
> 라이선스는 각 프로젝트 공식 저장소의 LICENSE 파일 기준이다. 수정·재배포한 오픈소스는 없다(자체 코드 `app/`·`scripts/`·`terraform/`·`k8s/`만 공개).

## 1. 로컬 도구 (본인 PC)

| 이름 | 버전(실측/고정) | 라이선스 | 공식 출처 | 비고 |
|---|---|---|---|---|
| Terraform CLI | v1.17.1 (실측) | BUSL-1.1 (v1.6+) | https://github.com/hashicorp/terraform | 오픈소스 아님(소스 공개). 본인 인프라 구축에만 사용 — 경쟁 상용 제품 제공이 아니므로 BUSL 추가 사용 허가 범위 안 |
| CloudStack Terraform Provider | 0.5.0 (`.terraform.lock.hcl`, 제약 `~> 0.5.0`) | Apache-2.0 | https://github.com/cloudstack/terraform-provider-cloudstack | |
| kubectl | v1.32.5 (실측) | Apache-2.0 | https://github.com/kubernetes/kubectl | CKS 1.32.5와 일치 |
| Helm | v3.22.0 (고정, 공식 zip SHA-256 대조) | Apache-2.0 | https://github.com/helm/helm | v3.22.2 존재하나 계획 고정값 유지 |
| Trivy | 0.76.1 (고정, `aquasec/trivy:0.76.1@sha256:790fd66d…6c06c`) | Apache-2.0 | https://github.com/aquasecurity/trivy | CVE-2026-33634 대응 고정. 로컬·CI 같은 다이제스트 |
| TFLint | 0.66.0 (실측, CI `tflint_version: v0.66.0`) | MPL-2.0 | https://github.com/terraform-linters/tflint | |
| Conftest | 0.71.1 (실측, OPA 1.21.1, 공식 zip SHA-256 대조) | Apache-2.0 | https://github.com/open-policy-agent/conftest | |
| gitleaks | 8.30.1 (실측, pre-commit rev v8.30.1) | MIT | https://github.com/gitleaks/gitleaks | |
| pre-commit | 4.7.0 (실측, `uv tool`) | MIT | https://github.com/pre-commit/pre-commit | |
| ShellCheck | 0.12.0 (실측) | GPL-3.0 | https://github.com/koalaman/shellcheck | 로컬 정적 검사 도구로만 실행 |
| jq | 1.8.2 (실측) | MIT | https://github.com/jqlang/jq | plan JSON 정제 |
| k6 (로컬) | v1.2.3 (실측) | AGPL-3.0 | https://github.com/grafana/k6 | P0 확인용. S2 측정은 아래 클러스터 Job 이미지 |
| Docker Desktop | 4.102.0 (Engine 29.10.1, 실측) | 상용(Docker Subscription Service Agreement; 개인·교육 무료) | https://www.docker.com/products/docker-desktop/ | 로컬 빌드·Trivy 컨테이너 실행. Docker Engine(Moby)은 Apache-2.0 |
| Python (CPython) | 3.15.2 (실측) | PSF-2.0 | https://www.python.org/ | 하네스 스크립트 실행 |
| Git | 2.56.0.windows.4 (실측) | GPL-2.0 | https://git-scm.com/ | 내부 도구 사용(배포·수정 없음) |
| Antigravity CLI (agy) | 1.5.27 (실측) | 상용 도구(라이선스 문서 미확인) | 미확인 | Gemini 초안 위임 |
| Claude Code | 2.1.340 (실측) | 상용 | https://claude.com/claude-code | 메인 세션·AIOps `claude -p` |

## 2. 컨테이너 이미지·앱 의존성

| 이름 | 버전(실측/고정) | 라이선스 | 공식 출처 | 비고 |
|---|---|---|---|---|
| python:3.11-slim-trixie (배포 베이스) | `sha256:7032841967d0…4a8a34` (Python 3.11.18, 파드 실측) | PSF-2.0 + Debian 13 패키지 각 라이선스(GPL/LGPL 포함) | https://hub.docker.com/_/python | S5 패치 뒤 `app/Dockerfile` 고정. 공개 이미지 미수정 사용, 레이어는 Docker Hub 공개 이미지에 그대로 포함 |
| python:3.11.4-slim-bullseye (S5 취약 기준) | `sha256:40319d0a…0d4952` (2023-07-22) | PSF-2.0 + Debian 11 패키지 각 라이선스 | https://hub.docker.com/_/python | S5 '전' 재현용, 현재 배포 안 함 |
| FastAPI | 0.166.0 (`requirements.txt`·파드 실측) | MIT | https://github.com/fastapi/fastapi | |
| Uvicorn | 0.55.0 (`requirements.txt`·파드 실측) | BSD-3-Clause | https://github.com/encode/uvicorn | |
| PyMySQL | 1.2.4 | MIT | https://github.com/PyMySQL/PyMySQL | |
| redis-py | 8.2.0 | MIT | https://github.com/redis/redis-py | Valkey 클라이언트로 사용 |
| prometheus-client (Python) | 0.26.0 | Apache-2.0 | https://github.com/prometheus/client_python | |
| Valkey | `valkey/valkey:8.0-alpine` | BSD-3-Clause | https://github.com/valkey-io/valkey | L2 캐시 |
| k6 (S2 부하 Job) | `grafana/k6:2.4.0@sha256:d41bb79c…a7e276` | AGPL-3.0 | https://github.com/grafana/k6 | `tests/k6-job.yaml`, 내부 부하 시험만 |

## 3. 클러스터 구성요소 (P5 재생성 클러스터 실측 이미지)

| 이름 | 버전 | 라이선스 | 공식 출처 | 비고 |
|---|---|---|---|---|
| Kubernetes (CKS) | v1.32.5 (apiserver·controller-manager·scheduler·proxy), etcd 3.5.16, CoreDNS v1.11.3 | Apache-2.0 | https://github.com/kubernetes/kubernetes | DKU Solid Cloud CKS 제공 |
| Calico | v3.30.0 (node·kube-controllers) | Apache-2.0 | https://github.com/projectcalico/calico | CKS 기본 CNI |
| Kubernetes Dashboard | v2.7.0 (+ metrics-scraper v1.0.8) | Apache-2.0 | https://github.com/kubernetes/dashboard | CKS 기본 포함, 과제에서 사용 안 함 |
| Envoy Gateway (Helm `oci://docker.io/envoyproxy/gateway-helm`) | v1.8.6 / Envoy Proxy `distroless-v1.38.8` | Apache-2.0 | https://github.com/envoyproxy/gateway | K8s 1.32 지원 마지막 계열(v1.8: 1.32~1.35). **EOL 2026-11-08 경과** — CKS 1.32.5 고정 때문의 잔여 위험(REPORT 7-2) |
| Argo CD (Helm `argo/argo-cd`) | 차트 10.2.2 / v3.4.6 | Apache-2.0 | https://github.com/argoproj/argo-cd | |
| Redis (Argo CD 차트 내장 캐시) | `redis:8.2.3-alpine` | Redis 8: RSALv2 / SSPLv1 / AGPL-3.0 중 선택 | https://redis.io/legal/licenses/ | Argo CD 내부 캐시로 미수정 실행, 외부 서비스 제공 없음 |
| kube-prometheus-stack | 차트 94.6.0 / operator v0.95.2 | Apache-2.0 | https://github.com/prometheus-community/helm-charts | |
| Prometheus | v3.16.0 (distroless) | Apache-2.0 | https://github.com/prometheus/prometheus | |
| Alertmanager | v0.35.1 | Apache-2.0 | https://github.com/prometheus/alertmanager | |
| Grafana | 13.4.0 (distroless) | AGPL-3.0 | https://github.com/grafana/grafana | kps 내장, 대시보드 ConfigMap만 추가 |
| k8s-sidecar | 2.14.3 | MIT | https://github.com/kiwigrid/k8s-sidecar | Grafana 대시보드 적재 |
| kube-state-metrics | v2.20.0 | Apache-2.0 | https://github.com/kubernetes/kube-state-metrics | |
| node-exporter | v1.13.1 (클러스터 DaemonSet) | Apache-2.0 | https://github.com/prometheus/node_exporter | VM에는 Ubuntu `prometheus-node-exporter` 패키지 |
| metrics-server | 차트 3.13.1 / v0.8.1 | Apache-2.0 | https://github.com/kubernetes-sigs/metrics-server | 0.9.x는 K8s 1.34+만 지원 → 0.8.x 고정 |

## 4. VM 패키지 (Ubuntu 24.04.3, apt)

| 이름 | 버전(실측) | 라이선스 | 공식 출처 | 비고 |
|---|---|---|---|---|
| Nginx | 1.24.0-2ubuntu7.21 | BSD-2-Clause | https://nginx.org/LICENSE | `edge-nginx` (S5 뒤 `server_tokens off`) |
| OpenSSL | 3.0.13-0ubuntu3.18 | Apache-2.0 (3.x) | https://www.openssl.org/source/license.html | `edge-nginx` |
| MariaDB Server | 10.11.14-MariaDB-0ubuntu0.24.04.1 | GPL-2.0 | https://mariadb.org/about/ | `db-mariadb` |
| ufw | Ubuntu 24.04 패키지 | GPL-3.0 | https://launchpad.net/ufw | 호스트 방화벽 |
| prometheus-node-exporter | Ubuntu 24.04 패키지 | Apache-2.0 | https://github.com/prometheus/node_exporter | edge·db 9100 |

## GPL/AGPL·특수 라이선스 검토 (P6 확정)
- **MariaDB(GPL-2.0)**: Ubuntu 공식 패키지를 수정 없이 설치·실행만 하고, 앱은 네트워크 프로토콜(PyMySQL, MIT)로 접속한다 → 바이너리 배포·링크가 없어 소스 공개 의무 없음.
- **Grafana(AGPL-3.0)**: 공식 이미지를 수정 없이 내부 관측용으로 실행(VPN 안, 외부 공개 없음). AGPL §13은 *수정본*을 네트워크로 제공할 때 소스 제공 의무 → 해당 없음. 추가한 것은 대시보드 JSON(ConfigMap)뿐이며 Grafana 코드 수정이 아니다.
- **k6(AGPL-3.0)**: 로컬 v1.2.3·클러스터 Job 2.4.0 모두 수정 없이 내부 부하 시험만 실행, 네트워크 서비스로 제공하지 않음 → 의무 해당 없음.
- **Redis 8(RSALv2/SSPLv1/AGPL-3.0)**: Argo CD 차트가 내장 캐시로 띄우는 공식 이미지를 수정 없이 실행. Redis를 서비스로 제공하지 않으므로 RSALv2·SSPL 제한(관리형 서비스 제공)과 AGPL §13(수정본) 어느 쪽도 해당 없음. 앱의 L2 캐시는 BSD-3-Clause Valkey로 선택했다.
- **Git(GPL-2.0)·ShellCheck(GPL-3.0)·ufw(GPL-3.0)**: 도구로 실행만, 수정·재배포 없음 → 의무 없음.
- **Debian/Ubuntu 기반 이미지 레이어(GPL/LGPL 패키지 포함)**: Docker Hub에 공개한 `patchstep-api` 이미지에는 미수정 Debian 패키지가 그대로 들어 있다. 출처는 공식 `python:3.11-slim-trixie` 다이제스트로 고정해 밝혔고, 해당 패키지 소스는 Debian 공식 아카이브(https://sources.debian.org/)에서 그대로 제공된다(SBOM: `scenarios/S5-cve/sbom-after.cdx.json`).
- **Terraform(BUSL-1.1)**: 본인 과제 인프라 구축에만 사용, Terraform과 경쟁하는 호스팅·임베디드 제품 제공이 아님 → 허용 범위.
