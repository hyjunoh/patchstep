# MariaDB 원장 VM 모듈
terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    cloudstack = {
      source  = "cloudstack/cloudstack"
      version = "~> 0.5.0"
    }
  }
}

resource "cloudstack_instance" "vm" {
  name             = "db-mariadb-${var.name_suffix}"
  display_name     = "db-mariadb-${var.name_suffix}"
  service_offering = var.service_offering
  template         = var.template_id
  zone             = var.zone
  network_id       = var.network_id
  root_disk_size   = var.root_disk_size
  expunge          = true
  keypair          = var.keypair_name

  user_data = templatefile("${path.module}/templates/cloud-init.tftpl", {
    ssh_public_key  = var.ssh_public_key
    admin_cidrs     = var.admin_cidrs
    db_static_cidrs = var.db_static_cidrs
    db_app_password = var.db_app_password
  })

  # user_data에는 앱 계정 비밀번호가 들어 있다. S4 로테이션으로 tfvars 값이 바뀌어도 운영 중인 DB VM을
  # 갱신·재시작하지 않게 무시하고, 새 값은 S1 DB 소실 복구·P5 전체 재생성 때 새 VM에만 반영한다.
  lifecycle {
    ignore_changes = [user_data]
  }
}

# user_data는 민감 값(db_app_password)을 포함해 정제된 plan JSON에서 제거되므로,
# Conftest deny_open_cidr가 방화벽 허용 CIDR을 검사할 수 있도록 동일 변수의 비민감 기록을 둔다.
resource "terraform_data" "db_firewall_policy" {
  input = {
    allowed_ssh_cidrs = var.admin_cidrs
    allowed_db_cidrs  = var.db_static_cidrs
    instance_name     = cloudstack_instance.vm.name
  }
}
