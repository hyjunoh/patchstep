# CKS 클러스터 및 SSH 키페어 모듈
terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    cloudstack = {
      source  = "cloudstack/cloudstack"
      version = "~> 0.5.0"
    }
  }
}

resource "cloudstack_ssh_keypair" "patchstep" {
  name       = "k8s-${var.name_suffix}-key"
  public_key = var.ssh_public_key
}

resource "cloudstack_kubernetes_cluster" "patchstep_cks" {
  name               = "k8s-${var.name_suffix}"
  zone               = var.zone
  kubernetes_version = var.kubernetes_version
  service_offering   = var.service_offering
  size               = var.worker_size
  control_nodes_size = 1
  network_id         = var.network_id
  noderootdisksize   = var.node_root_disk_gb
  keypair            = cloudstack_ssh_keypair.patchstep.name
  description        = "Patchstep CKS (Terraform)"
}
