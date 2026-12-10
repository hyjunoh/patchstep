# MariaDB 모듈 입력 변수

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

variable "admin_cidrs" {
  description = "SSH(22/tcp) 허용 CIDR 목록"
  type        = list(string)
}

variable "db_static_cidrs" {
  description = "워커 IP 외에 3306/tcp·9100/tcp를 열 정적 CIDR 목록"
  type        = list(string)
  default     = []
}

variable "db_app_password" {
  description = "MariaDB patchstep_app 계정 비밀번호"
  type        = string
  sensitive   = true
}
