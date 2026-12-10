# tflint 0.66.0 설정 (보호 파일 — Claude 작성, Gemini --out 금지)
# 외부 플러그인을 내려받지 않고 tflint 내장 terraform 규칙만 쓴다(cloudstack 전용 규칙 세트는 없다).
config {
  call_module_type = "local"
  force            = false
}

plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

# 모듈마다 required_version·provider 버전 고정 여부까지 본다.
rule "terraform_required_version" {
  enabled = true
}

rule "terraform_required_providers" {
  enabled = true
}

rule "terraform_naming_convention" {
  enabled = true
}

rule "terraform_documented_variables" {
  enabled = true
}

rule "terraform_documented_outputs" {
  enabled = true
}
