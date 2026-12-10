# 앞단 Nginx 모듈 출력값

output "ip_address" {
  description = "edge-nginx VM 사설 IP"
  value       = cloudstack_instance.vm.ip_address
}

output "instance_id" {
  description = "edge-nginx VM ID"
  value       = cloudstack_instance.vm.id
}

output "name" {
  description = "edge-nginx VM 이름"
  value       = cloudstack_instance.vm.name
}
