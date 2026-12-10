# Patchstep 경로 H 루트 출력값

output "edge_nginx_ip" {
  description = "앞단 Nginx VM 사설 IP"
  value       = module.edge_nginx.ip_address
}

output "db_mariadb_ip" {
  description = "MariaDB 원장 VM 사설 IP"
  value       = module.db_mariadb.ip_address
}

output "cks_cluster_name" {
  description = "생성된 CKS 클러스터 이름"
  value       = module.cks.cluster_name
}

output "cks_cluster_id" {
  description = "생성된 CKS 클러스터 ID"
  value       = module.cks.cluster_id
}

output "worker_size" {
  description = "현재 구성된 CKS 워커 노드 수"
  value       = var.worker_size
}

output "next_steps" {
  description = "apply 완료 후 초기 연동 절차"
  value       = <<-EOT
    1) VPN 연결 후 Solid Cloud 콘솔에서 ${module.cks.cluster_name}-control 노드 IP를 확인한다.
    2) ssh cloud@{{NODE_IP}} 접속 후 kubeconfig를 본인 PC ~/.kube/patchstep.config로 복사한다.
    3) scripts/sync-endpoints.sh --mode=workers 를 실행해 upstream·ufw·Endpoints를 동기화한다.
    4) curl -i http://${module.edge_nginx.ip_address}/nginx-health 로 앞단 응답(200 ok)을 확인한다.
  EOT
}
