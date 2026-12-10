# Patchstep 경로 H 루트 프로바이더 설정 (DKU Solid Cloud = Apache CloudStack)
terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    cloudstack = {
      source  = "cloudstack/cloudstack"
      version = "~> 0.5.0"
    }
  }
}

provider "cloudstack" {
  api_url    = var.api_url
  api_key    = var.api_key
  secret_key = var.secret_key
}
