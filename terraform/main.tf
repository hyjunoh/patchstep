# Patchstep 경로 H 루트 구성 (CKS + edge-nginx VM + db-mariadb VM)
# 계정 한도 여유가 0이므로 create_before_destroy는 어디에도 사용하지 않는다.

data "cloudstack_zone" "dku" {
  filter {
    name  = "name"
    value = var.zone_name
  }
}

data "cloudstack_template" "ubuntu" {
  template_filter = "featured"

  filter {
    name  = "name"
    value = "^Ubuntu_24.04$"
  }
}

locals {
  ssh_public_key = trimspace(file(pathexpand(var.ssh_public_key_path)))
}

# 오퍼링은 Conftest가 plan에서 이름을 검사할 수 있도록 문자열("Small"/"Medium")을 직접 넘긴다.
module "cks" {
  source = "./modules/cks"

  name_suffix        = var.name_suffix
  zone               = data.cloudstack_zone.dku.name
  kubernetes_version = var.kubernetes_version_name
  service_offering   = "Medium"
  worker_size        = var.worker_size
  network_id         = var.shared_network_id
  node_root_disk_gb  = var.node_root_disk_gb
  ssh_public_key     = local.ssh_public_key
}

module "edge_nginx" {
  source = "./modules/edge-nginx"

  name_suffix            = var.name_suffix
  zone                   = data.cloudstack_zone.dku.name
  template_id            = data.cloudstack_template.ubuntu.id
  service_offering       = "Small"
  network_id             = var.shared_network_id
  root_disk_size         = 20
  keypair_name           = module.cks.keypair_name
  ssh_public_key         = local.ssh_public_key
  ssh_private_key_path   = var.ssh_private_key_path
  admin_cidrs            = var.admin_cidrs
  http_allowed_cidrs     = var.http_allowed_cidrs
  upstream_max_fails     = var.upstream_max_fails
  upstream_fail_timeout  = var.upstream_fail_timeout
  cache_enabled          = var.cache_enabled
  stale_enabled          = var.stale_enabled
  egress_lockdown        = var.egress_lockdown
  security_patch_enabled = var.security_patch_enabled
}

module "db_mariadb" {
  source = "./modules/db-mariadb"

  name_suffix      = var.name_suffix
  zone             = data.cloudstack_zone.dku.name
  template_id      = data.cloudstack_template.ubuntu.id
  service_offering = "Small"
  network_id       = var.shared_network_id
  root_disk_size   = 20
  keypair_name     = module.cks.keypair_name
  ssh_public_key   = local.ssh_public_key
  admin_cidrs      = var.admin_cidrs
  db_static_cidrs  = var.db_static_cidrs
  db_app_password  = var.db_app_password
}
