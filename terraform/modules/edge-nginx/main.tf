# 앞단 Nginx VM 및 단일 설정 반영 경로 모듈
terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    cloudstack = {
      source  = "cloudstack/cloudstack"
      version = "~> 0.5.0"
    }
  }
}

locals {
  ufw_base_rules = "${join("\n", concat(
    [for c in var.admin_cidrs : "allow in tcp 22 from ${trimspace(c)}"],
    [for c in var.http_allowed_cidrs : "allow in tcp 80 from ${trimspace(c)}"],
    [
      "allow out udp 53 to any",
      "allow out tcp 53 to any",
      "allow out udp 123 to any",
      "allow out tcp 80 to any",
      "allow out tcp 443 to any",
    ],
  ))}\n"

  edge_files = {
    "nginx-site.conf" = templatefile("${path.module}/templates/nginx-site.conf.tftpl", {
      cache_enabled = var.cache_enabled
      stale_enabled = var.stale_enabled
    })
    "nginx-http.conf" = templatefile("${path.module}/templates/nginx-http.conf.tftpl", {
      security_patch_enabled = var.security_patch_enabled
    })
    "patchstep.env"  = <<-EOT
      UPSTREAM_MAX_FAILS=${var.upstream_max_fails}
      UPSTREAM_FAIL_TIMEOUT=${var.upstream_fail_timeout}
      EGRESS_LOCKDOWN=${var.egress_lockdown}
      SECURITY_PATCH=${var.security_patch_enabled}
    EOT
    "ufw-base.rules" = local.ufw_base_rules
  }

  edge_rendered_config = jsonencode(local.edge_files)
}

# user_data는 최초 부트스트랩 전용이며 이후 설정 변경은 terraform_data.edge_config_apply로만 반영한다.
resource "cloudstack_instance" "vm" {
  name             = "edge-nginx-${var.name_suffix}"
  display_name     = "edge-nginx-${var.name_suffix}"
  service_offering = var.service_offering
  template         = var.template_id
  zone             = var.zone
  network_id       = var.network_id
  root_disk_size   = var.root_disk_size
  expunge          = true
  keypair          = var.keypair_name

  user_data = templatefile("${path.module}/templates/cloud-init.tftpl", {
    ssh_public_key = var.ssh_public_key
    admin_cidrs    = var.admin_cidrs
  })

  lifecycle {
    ignore_changes = [user_data]
  }
}

# P1·P4·P5 모든 시나리오 설정 변경이 거치는 단일 경로 (인스턴스 재생성 없이 무중단 반영)
resource "terraform_data" "edge_config_apply" {
  triggers_replace = [
    sha256(local.edge_rendered_config),
    cloudstack_instance.vm.id,
  ]

  # Conftest deny_open_cidr가 정제된 plan JSON에서 읽을 수 있도록 비민감 값만 기록한다.
  input = {
    allowed_ssh_cidrs      = var.admin_cidrs
    allowed_http_cidrs     = var.http_allowed_cidrs
    upstream_max_fails     = var.upstream_max_fails
    upstream_fail_timeout  = var.upstream_fail_timeout
    cache_enabled          = var.cache_enabled
    stale_enabled          = var.stale_enabled
    egress_lockdown        = var.egress_lockdown
    security_patch_enabled = var.security_patch_enabled
    config_sha256          = sha256(local.edge_rendered_config)
  }

  lifecycle {
    precondition {
      condition     = !var.stale_enabled || var.cache_enabled
      error_message = "stale_enabled는 cache_enabled=true일 때만 켤 수 있다"
    }
  }

  connection {
    type        = "ssh"
    host        = cloudstack_instance.vm.ip_address
    user        = "ubuntu"
    private_key = file(pathexpand(var.ssh_private_key_path))
    timeout     = "5m"
  }

  provisioner "remote-exec" {
    inline = [
      "cloud-init status --wait >/dev/null 2>&1 || true",
      "test -x /usr/local/sbin/patchstep-edge-apply",
      "install -d -m 0700 /home/ubuntu/patchstep-staging",
    ]
  }

  provisioner "file" {
    content     = local.edge_files["nginx-http.conf"]
    destination = "/home/ubuntu/patchstep-staging/nginx-http.conf"
  }

  provisioner "file" {
    content     = local.edge_files["nginx-site.conf"]
    destination = "/home/ubuntu/patchstep-staging/nginx-site.conf"
  }

  provisioner "file" {
    content     = local.edge_files["patchstep.env"]
    destination = "/home/ubuntu/patchstep-staging/patchstep.env"
  }

  provisioner "file" {
    content     = local.edge_files["ufw-base.rules"]
    destination = "/home/ubuntu/patchstep-staging/ufw-base.rules"
  }

  provisioner "remote-exec" {
    inline = [
      "sudo /usr/local/sbin/patchstep-edge-apply",
      "sudo /usr/sbin/ufw status verbose",
    ]
  }
}
