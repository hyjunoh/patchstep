# Patchstep 경로 H 루트 입력 변수

variable "api_url" {
  description = "CloudStack API 엔드포인트"
  type        = string
  default     = "https://dku.kloud.zone/client/api"
}

variable "api_key" {
  description = "CloudStack API Key (로컬 terraform.tfvars에만 기록)"
  type        = string
  sensitive   = true
}

variable "secret_key" {
  description = "CloudStack Secret Key (로컬 terraform.tfvars에만 기록)"
  type        = string
  sensitive   = true
}

variable "zone_name" {
  description = "리소스를 배치할 Solid Cloud 존 이름"
  type        = string
  default     = "DKU"
}

variable "shared_network_id" {
  description = "CKS와 VM을 배치할 Shared Network ID (콘솔 Networks에서 확인)"
  type        = string

  validation {
    condition     = length(trimspace(var.shared_network_id)) > 0
    error_message = "shared_network_id는 비울 수 없다. 콘솔 Networks에서 Shared Network ID를 확인해 입력한다."
  }
}

variable "kubernetes_version_name" {
  description = "Solid Cloud에 등록된 CKS Kubernetes 버전 이름 (Calico 포함)"
  type        = string
  default     = "Kubernetes_1.32.5_with_Calico"
}

variable "node_root_disk_gb" {
  description = "CKS 노드 루트 디스크 크기(GB)"
  type        = number
  default     = 20
}

variable "name_suffix" {
  description = "리소스 이름 접미사 (클러스터 k8s-<suffix>, 키페어 k8s-<suffix>-key, VM edge-nginx-<suffix> / db-mariadb-<suffix>. 학번 금지)"
  type        = string
  default     = "patchstep"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,20}$", var.name_suffix))
    error_message = "name_suffix는 소문자 영숫자와 하이픈(-) 3~20자만 허용한다."
  }
}

variable "ssh_public_key_path" {
  description = "CKS 노드 및 VM 접속용 SSH 공개키 파일 경로"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"

  validation {
    condition     = fileexists(pathexpand(var.ssh_public_key_path))
    error_message = "SSH 공개키 파일이 존재하지 않는다. 경로를 확인한다."
  }
}

variable "ssh_private_key_path" {
  description = "edge-nginx provisioner SSH 접속용 개인키 경로 (경로만 입력하며 내용은 connection에서 file(pathexpand())로만 읽는다)"
  type        = string
  default     = "~/.ssh/id_ed25519"
  sensitive   = true
}

# 계정 한도(8 vCPU / 16 GiB) 보호를 위해 1~2만 허용한다.
# 초기 배포는 default = 1(6 vCPU / 12 GiB)이었고, S1-1(워커 급정지 시 전체 중단 실측) 대응으로 default = 2(8 vCPU / 16 GiB)로 바꿨다.
variable "worker_size" {
  description = "CKS 워커 노드 수 (1 또는 2. S1에서 default를 2로 변경하는 .tf 커밋으로 관리)"
  type        = number
  default     = 2

  validation {
    condition     = contains([1, 2], var.worker_size)
    error_message = "worker_size는 계정 한도(8 vCPU / 16 GiB) 보호를 위해 1 또는 2만 허용한다."
  }
}

variable "admin_cidrs" {
  description = "VPN 관리자 SSH(22/tcp) 허용 CIDR 목록. VPN 클라이언트 대역(10.8.0.0/24)은 VPN 서버에서 SNAT되어 VM에는 VPN 서버의 공유망 주소로 도착하므로, 컨트롤 노드에서 `echo $SSH_CLIENT`의 첫 값을 /32로 적는다(기본값 없음, 로컬 terraform.tfvars 전용)"
  type        = list(string)

  validation {
    condition = length(var.admin_cidrs) > 0 && alltrue([
      for c in var.admin_cidrs : can(cidrhost(c, 0)) && !contains(["0.0.0.0/0", "::/0"], trimspace(c))
    ])
    error_message = "admin_cidrs는 0.0.0.0/0과 ::/0을 제외한 유효한 CIDR을 1개 이상 지정해야 한다."
  }
}

variable "http_allowed_cidrs" {
  description = "edge-nginx HTTP(80/tcp) 허용 CIDR 목록. VPN 경유 접속은 admin_cidrs와 같은 SNAT 주소(/32)로 도착한다(기본값 없음, 로컬 terraform.tfvars 전용)"
  type        = list(string)

  validation {
    condition = alltrue([
      for c in var.http_allowed_cidrs : can(cidrhost(c, 0)) && !contains(["0.0.0.0/0", "::/0"], trimspace(c))
    ])
    error_message = "http_allowed_cidrs는 0.0.0.0/0과 ::/0을 제외한 유효한 CIDR만 허용한다."
  }
}

variable "db_static_cidrs" {
  description = "CKS 워커 IP 외에 MariaDB 3306/tcp·9100/tcp를 열 정적 CIDR 목록 (평소에는 비움)"
  type        = list(string)
  default     = []

  validation {
    condition = alltrue([
      for c in var.db_static_cidrs : can(cidrhost(c, 0)) && !contains(["0.0.0.0/0", "::/0"], trimspace(c))
    ])
    error_message = "db_static_cidrs는 0.0.0.0/0과 ::/0을 제외한 유효한 CIDR만 허용한다."
  }
}

# 시나리오 제어 변수 (edge-nginx 단일 경로 terraform_data.edge_config_apply로 반영)
# S1 stale 비교(P4-상): 개선 전 3/30s에서 180초 장애 창 실패를 잰 뒤 개선 후 1/5s로 바꿨다(.tf default 관리 — 교차 검토 H-06).
variable "upstream_max_fails" {
  description = "Nginx upstream 서버당 최대 연속 실패 횟수 (S1 stale 비교 개선으로 3 → 1)"
  type        = number
  default     = 1

  validation {
    condition     = var.upstream_max_fails >= 0 && floor(var.upstream_max_fails) == var.upstream_max_fails
    error_message = "upstream_max_fails는 0 이상의 정수여야 한다."
  }
}

variable "upstream_fail_timeout" {
  description = "Nginx upstream 실패 감지·차단 시간 (초 단위, 예: 30s. S1 stale 비교 개선으로 30s → 5s)"
  type        = string
  default     = "5s"

  validation {
    condition     = can(regex("^[0-9]+s$", var.upstream_fail_timeout))
    error_message = "upstream_fail_timeout은 숫자+s 형식(예: 30s)이어야 한다."
  }
}

# 초기 배포는 default = false였고, S2 개선(개선 전 측정: 피크 435.7 RPS·p95 348 ms, API 파드 CPU limit 포화)으로
# default = true(L1 TTL 15s)로 바꿨다. -var로만 켜면 이후 apply에서 되돌아가므로 .tf default로 관리한다(교차 검토 H-06).
variable "cache_enabled" {
  description = "edge-nginx L1 응답 캐시 활성화 여부 (S2 개선에서 default true로 변경하는 .tf 커밋으로 관리)"
  type        = bool
  default     = true
}

# S1 stale 비교 개선: 같은 180초 장애 창에서 캐시 만료 뒤에도 마지막 정상 응답(STALE)을 내주도록 켰다.
variable "stale_enabled" {
  description = "edge-nginx stale 캐시 폴백 활성화 여부 (cache_enabled=true일 때만 가능, S1 stale 비교 개선에서 default true)"
  type        = bool
  default     = true
}

variable "egress_lockdown" {
  description = "edge-nginx ufw 아웃바운드 기본 차단 활성화 여부 (S4에서 true 전환)"
  type        = bool
  default     = false
}

variable "security_patch_enabled" {
  description = "edge-nginx 보안 패치 업그레이드 및 server_tokens off 적용 여부 (S5에서 true 전환)"
  type        = bool
  default     = false
}

variable "db_app_password" {
  description = "MariaDB patchstep_app 계정 비밀번호. 사용자가 별도 터미널(에디터)에서 로컬 terraform.tfvars(.gitignore)에 직접 입력한다. AI 대화·명령줄 평문·커밋 금지"
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^[A-Za-z0-9_.@%+=-]{16,64}$", var.db_app_password))
    error_message = "db_app_password는 영숫자와 _.@%+=- 조합 16~64자여야 한다."
  }
}
