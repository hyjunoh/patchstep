# CKS 모듈 입력 변수

variable "name_suffix" {
  description = "클러스터 및 키페어 이름 접미사"
  type        = string
}

variable "zone" {
  description = "Solid Cloud 존 이름"
  type        = string
}

variable "kubernetes_version" {
  description = "CKS Kubernetes 버전 이름"
  type        = string
}

variable "service_offering" {
  description = "CKS 노드 컴퓨트 오퍼링 이름"
  type        = string
  default     = "Medium"
}

variable "worker_size" {
  description = "CKS 워커 노드 수 (1 또는 2)"
  type        = number
}

variable "network_id" {
  description = "클러스터가 사용할 Shared Network ID"
  type        = string
}

variable "node_root_disk_gb" {
  description = "CKS 노드 루트 디스크 크기(GB)"
  type        = number
  default     = 20
}

variable "ssh_public_key" {
  description = "노드 접속용 SSH 공개키 문자열"
  type        = string
}
