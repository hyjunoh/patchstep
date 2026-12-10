# CKS 모듈 출력값

output "cluster_name" {
  description = "생성된 CKS 클러스터 이름"
  value       = cloudstack_kubernetes_cluster.patchstep_cks.name
}

output "cluster_id" {
  description = "생성된 CKS 클러스터 ID"
  value       = cloudstack_kubernetes_cluster.patchstep_cks.id
}

output "cluster_state" {
  description = "CKS 클러스터 현재 상태"
  value       = cloudstack_kubernetes_cluster.patchstep_cks.state
}

output "keypair_name" {
  description = "생성된 SSH 키페어 이름"
  value       = cloudstack_ssh_keypair.patchstep.name
}
