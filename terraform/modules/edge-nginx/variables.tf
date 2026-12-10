# 앞단 Nginx 모듈 입력 변수

variable "name_suffix" {
  description = "VM 이름 접미사"
  type        = string
}

variable "zone" {
  description = "Solid Cloud 존 이름"
  type        = string
}

variable "template_id" {
  description = "Ubuntu 24.04 템플릿 ID"
  type        = string
}

variable "service_offering" {
  description = "VM 컴퓨트 오퍼링 이름"
  type        = string
  default     = "Small"
}

variable "network_id" {
  description = "Shared Network ID"
  type        = string
}

variable "root_disk_size" {
  description = "루트 디스크 크기(GB)"
  type        = number
  default     = 20
}

variable "keypair_name" {
  description = "CloudStack SSH 키페어 이름"
  type        = string
}

variable "ssh_public_key" {
  description = "ubuntu 계정에 넣을 SSH 공개키 문자열"
  type        = string
}

variable "ssh_private_key_path" {
  description = "provisioner SSH 접속용 개인키 경로"
  type        = string
  sensitive   = true
}

variable "admin_cidrs" {
  description = "SSH(22/tcp) 허용 CIDR 목록"
  type        = list(string)
}

variable "http_allowed_cidrs" {
  description = "HTTP(80/tcp) 허용 CIDR 목록"
  type        = list(string)
}

variable "upstream_max_fails" {
  description = "Nginx upstream max_fails 값"
  type        = number
}

variable "upstream_fail_timeout" {
  description = "Nginx upstream fail_timeout 값"
  type        = string
}

variable "cache_enabled" {
  description = "L1 응답 캐시 활성화 여부"
  type        = bool
}

variable "stale_enabled" {
  description = "stale 캐시 폴백 활성화 여부"
  type        = bool
}

variable "egress_lockdown" {
  description = "ufw 아웃바운드 기본 차단 여부"
  type        = bool
}

variable "security_patch_enabled" {
  description = "보안 패치 업그레이드 및 server_tokens off 여부"
  type        = bool
}
