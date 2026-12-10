package main

import rego.v1

# Patchstep Conftest 정책 단위 시험 (conftest verify -p terraform/policies)

# 메시지 집합에 지정 접두사로 시작하는 항목이 있는지 확인한다.
has_prefix(msgs, prefix) if {
	some m in msgs
	startswith(m, prefix)
}

# 정상 기준 입력 (초기 6 vCPU / 12 GiB / 4 인스턴스)
base_valid_input := {
	"format_version": "1.2",
	"terraform_version": "1.17.0",
	"resource_changes": [
		{
			"address": "module.cks.cloudstack_kubernetes_cluster.patchstep_cks",
			"mode": "managed",
			"type": "cloudstack_kubernetes_cluster",
			"change": {
				"actions": ["create"],
				"after": {
					"name": "k8s-patchstep",
					"service_offering": "Medium",
					"size": 1,
					"control_nodes_size": 1,
				},
				"after_unknown": {"id": true},
			},
		},
		{
			"address": "module.edge_nginx.cloudstack_instance.vm",
			"mode": "managed",
			"type": "cloudstack_instance",
			"change": {
				"actions": ["create"],
				"after": {
					"name": "edge-nginx-patchstep",
					"service_offering": "Small",
					"expunge": true,
				},
				"after_unknown": {"id": true, "ip_address": true},
			},
		},
		{
			"address": "module.edge_nginx.terraform_data.edge_config_apply",
			"mode": "managed",
			"type": "terraform_data",
			"change": {
				"actions": ["create"],
				"after": {
					"input": {
						"allowed_ssh_cidrs": ["10.8.0.0/24"],
						"allowed_http_cidrs": ["10.8.0.0/24"],
					},
				},
				"after_unknown": {"id": true},
			},
		},
		{
			"address": "module.db_mariadb.cloudstack_instance.vm",
			"mode": "managed",
			"type": "cloudstack_instance",
			"change": {
				"actions": ["create"],
				"after": {
					"name": "db-mariadb-patchstep",
					"service_offering": "Small",
					"expunge": true,
				},
				"after_unknown": {"id": true, "ip_address": true},
			},
		},
		{
			"address": "module.db_mariadb.terraform_data.db_firewall_policy",
			"mode": "managed",
			"type": "terraform_data",
			"change": {
				"actions": ["create"],
				"after": {
					"input": {
						"allowed_ssh_cidrs": ["10.8.0.0/24"],
						"allowed_db_cidrs": [],
						"instance_name": "db-mariadb-patchstep",
					},
				},
				"after_unknown": {"id": true},
			},
		},
	],
}

# 정상 입력(초기 6/12)은 위반 0건이어야 한다.
test_pass_valid_plan if {
	msgs := deny with input as base_valid_input
	count(msgs) == 0
}

# 상시 운영 8/16 구성(worker_size=2)도 계정 한도 이내이므로 통과해야 한다.
test_pass_scaled_8_16 if {
	plan := {
		"resource_changes": [
			{
				"address": "module.cks.cloudstack_kubernetes_cluster.patchstep_cks",
				"mode": "managed",
				"type": "cloudstack_kubernetes_cluster",
				"change": {
					"actions": ["update"],
					"after": {
						"name": "k8s-patchstep",
						"service_offering": "Medium",
						"size": 2,
						"control_nodes_size": 1,
					},
				},
			},
			{
				"address": "module.edge_nginx.cloudstack_instance.vm",
				"mode": "managed",
				"type": "cloudstack_instance",
				"change": {
					"actions": ["no-op"],
					"after": {
						"name": "edge-nginx-patchstep",
						"service_offering": "Small",
						"expunge": true,
					},
				},
			},
			{
				"address": "module.db_mariadb.cloudstack_instance.vm",
				"mode": "managed",
				"type": "cloudstack_instance",
				"change": {
					"actions": ["no-op"],
					"after": {
						"name": "db-mariadb-patchstep",
						"service_offering": "Small",
						"expunge": true,
					},
				},
			},
		],
	}
	msgs := deny with input as plan
	count(msgs) == 0
}

# 삭제 액션과 change.after == null, 미지값(after_unknown)은 오탐하지 않아야 한다.
test_pass_ignore_delete_null_and_unknown if {
	plan := {
		"resource_changes": [
			{
				"address": "module.db_mariadb.cloudstack_instance.vm",
				"mode": "managed",
				"type": "cloudstack_instance",
				"change": {
					"actions": ["delete"],
					"after": null,
				},
			},
			{
				"address": "module.edge_nginx.cloudstack_instance.vm",
				"mode": "managed",
				"type": "cloudstack_instance",
				"change": {
					"actions": ["create"],
					"after": {
						"service_offering": "Small",
						"expunge": true,
					},
					"after_unknown": {
						"name": true,
					},
				},
			},
		],
	}
	msgs := deny with input as plan
	count(msgs) == 0
}

# 규칙 1 위반: terraform_data *_cidrs에 전체 개방 IPv4/IPv6 CIDR 포함
test_deny_open_cidr_ipv4 if {
	open_v4 := concat("/", ["0.0.0.0", "0"])
	plan := {
		"resource_changes": [
			{
				"address": "module.edge_nginx.terraform_data.edge_config_apply",
				"mode": "managed",
				"type": "terraform_data",
				"change": {
					"actions": ["create"],
					"after": {
						"input": {
							"allowed_ssh_cidrs": [open_v4],
						},
					},
				},
			},
		],
	}
	msgs := deny with input as plan
	count(msgs) == 1
	has_prefix(msgs, "[deny_open_cidr] ")
}

test_deny_open_cidr_ipv6 if {
	plan := {
		"resource_changes": [
			{
				"address": "module.db_mariadb.terraform_data.db_firewall_policy",
				"mode": "managed",
				"type": "terraform_data",
				"change": {
					"actions": ["create"],
					"after": {
						"input": {
							"allowed_db_cidrs": ["::/0"],
						},
					},
				},
			},
		],
	}
	msgs := deny with input as plan
	count(msgs) == 1
	has_prefix(msgs, "[deny_open_cidr] ")
}

# 규칙 2a 위반: cloudstack_instance 허용 외 오퍼링
test_deny_over_quota_2a_instance_offering if {
	plan := {
		"resource_changes": [
			{
				"address": "module.db_mariadb.cloudstack_instance.vm",
				"mode": "managed",
				"type": "cloudstack_instance",
				"change": {
					"actions": ["create"],
					"after": {
						"name": "db-mariadb-patchstep",
						"service_offering": "Large",
						"expunge": true,
					},
				},
			},
		],
	}
	msgs := deny with input as plan
	count(msgs) == 1
	has_prefix(msgs, "[deny_over_quota] ")
}

# 규칙 2b 위반: CKS size > 2, control_nodes_size > 1, 허용 외 오퍼링
test_deny_over_quota_2b_cks_limits if {
	plan := {
		"resource_changes": [
			{
				"address": "module.cks.cloudstack_kubernetes_cluster.patchstep_cks",
				"mode": "managed",
				"type": "cloudstack_kubernetes_cluster",
				"change": {
					"actions": ["create"],
					"after": {
						"name": "k8s-patchstep",
						"service_offering": "Large",
						"size": 3,
						"control_nodes_size": 2,
					},
				},
			},
		],
	}
	msgs := deny with input as plan
	count(msgs) == 3
	has_prefix(msgs, "[deny_over_quota] ")
}

# 규칙 2c 위반: 개별 규칙은 정상이지만 전체 합계(9 vCPU / 18 GiB)가 한도(8/16) 초과
test_deny_over_quota_2c_total_limit if {
	plan := {
		"resource_changes": [
			{
				"address": "module.cks.cloudstack_kubernetes_cluster.patchstep_cks",
				"mode": "managed",
				"type": "cloudstack_kubernetes_cluster",
				"change": {
					"actions": ["create"],
					"after": {
						"name": "k8s-patchstep",
						"service_offering": "Medium",
						"size": 2,
						"control_nodes_size": 1,
					},
				},
			},
			{
				"address": "module.edge_nginx.cloudstack_instance.vm",
				"mode": "managed",
				"type": "cloudstack_instance",
				"change": {
					"actions": ["create"],
					"after": {
						"name": "edge-nginx-patchstep",
						"service_offering": "Small",
						"expunge": true,
					},
				},
			},
			{
				"address": "module.db_mariadb.cloudstack_instance.vm",
				"mode": "managed",
				"type": "cloudstack_instance",
				"change": {
					"actions": ["create"],
					"after": {
						"name": "db-mariadb-patchstep",
						"service_offering": "Small",
						"expunge": true,
					},
				},
			},
			{
				"address": "module.extra.cloudstack_instance.vm",
				"mode": "managed",
				"type": "cloudstack_instance",
				"change": {
					"actions": ["create"],
					"after": {
						"name": "edge-nginx-extra",
						"service_offering": "Small",
						"expunge": true,
					},
				},
			},
		],
	}
	msgs := deny with input as plan
	count(msgs) == 1
	has_prefix(msgs, "[deny_over_quota] ")
}

# 규칙 3a 위반: cloudstack_instance expunge != true
test_deny_missing_hygiene_3a_expunge if {
	plan := {
		"resource_changes": [
			{
				"address": "module.edge_nginx.cloudstack_instance.vm",
				"mode": "managed",
				"type": "cloudstack_instance",
				"change": {
					"actions": ["create"],
					"after": {
						"name": "edge-nginx-patchstep",
						"service_offering": "Small",
						"expunge": false,
					},
				},
			},
		],
	}
	msgs := deny with input as plan
	count(msgs) == 1
	has_prefix(msgs, "[deny_missing_hygiene] ")
}

# 규칙 3b 위반: cloudstack_instance 이름 접두사 위반
test_deny_missing_hygiene_3b_instance_name if {
	plan := {
		"resource_changes": [
			{
				"address": "module.db_mariadb.cloudstack_instance.vm",
				"mode": "managed",
				"type": "cloudstack_instance",
				"change": {
					"actions": ["create"],
					"after": {
						"name": "mariadb-test",
						"service_offering": "Small",
						"expunge": true,
					},
				},
			},
		],
	}
	msgs := deny with input as plan
	count(msgs) == 1
	has_prefix(msgs, "[deny_missing_hygiene] ")
}

# 규칙 3c 위반: cloudstack_kubernetes_cluster 이름 접두사 위반
test_deny_missing_hygiene_3c_cks_name if {
	plan := {
		"resource_changes": [
			{
				"address": "module.cks.cloudstack_kubernetes_cluster.patchstep_cks",
				"mode": "managed",
				"type": "cloudstack_kubernetes_cluster",
				"change": {
					"actions": ["create"],
					"after": {
						"name": "cluster-patchstep",
						"service_offering": "Medium",
						"size": 1,
						"control_nodes_size": 1,
					},
				},
			},
		],
	}
	msgs := deny with input as plan
	count(msgs) == 1
	has_prefix(msgs, "[deny_missing_hygiene] ")
}
