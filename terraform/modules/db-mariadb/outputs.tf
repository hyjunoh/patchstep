# MariaDB 모듈 출력값

output "ip_address" {
  description = "db-mariadb VM 사설 IP"
  value       = cloudstack_instance.vm.ip_address
}

output "instance_id" {
  description = "db-mariadb VM ID"
  value       = cloudstack_instance.vm.id
}

output "name" {
  description = "db-mariadb VM 이름"
  value       = cloudstack_instance.vm.name
}
