package main

import rego.v1

# Patchstep Conftest 정책 (OPA / Rego v1)
# 정제된 plan JSON의 resource_changes와 planned_values만 읽는다.

# 허용 오퍼링 표 (vCPU, 메모리 GiB)
offering_specs := {
	"Small": {"vcpu": 1, "mem": 2},
	"Medium": {"vcpu": 2, "mem": 4},
}

# 전체 개방 금지 CIDR 목록
open_cidrs := {"0.0.0.0/0", "::/0"}

# 계정 자원 상한 (8 vCPU / 16 GiB / 8 인스턴스)
max_total_vcpu := 8
max_total_mem := 16
max_total_instances := 8

# 삭제 액션과 change.after == null 항목은 검사 대상에서 제외한다.
is_live(rc) if {
	object.get(rc, "mode", "managed") == "managed"
	change := object.get(rc, "change", {})
	actions := object.get(change, "actions", [])
	actions != ["delete"]
	after := object.get(change, "after", null)
	after != null
}

# after_unknown에 표시된 미지 속성은 오탐 방지를 위해 건너뛴다.
is_unknown(rc, attr) if {
	change := object.get(rc, "change", {})
	unknowns := object.get(change, "after_unknown", {})
	is_object(unknowns)
	object.get(unknowns, attr, false) == true
}

# 숫자 속성이 미지값(null)이거나 누락된 경우 기본값을 돌려준다.
number_or(obj, key, default_val) := raw if {
	raw := object.get(obj, key, null)
	is_number(raw)
}

number_or(obj, key, default_val) := default_val if {
	raw := object.get(obj, key, null)
	not is_number(raw)
}

# resource_changes에 이미 포함된 리소스 주소 집합 (중복 합산·삭제 리소스 재유입 방지)
all_rc_addresses contains addr if {
	some rc in object.get(input, "resource_changes", [])
	addr := object.get(rc, "address", "")
	addr != ""
}

# planned_values의 루트·자식 모듈 리소스 수집 (-target 부분 plan 보완)
planned_resources contains r if {
	pv := object.get(input, "planned_values", {})
	root := object.get(pv, "root_module", {})
	some r in object.get(root, "resources", [])
}

planned_resources contains r if {
	pv := object.get(input, "planned_values", {})
	root := object.get(pv, "root_module", {})
	some mod in object.get(root, "child_modules", [])
	some r in object.get(mod, "resources", [])
}

# 실제 검사 대상 리소스 목록 (배열로 유지해 동일 오퍼링 중복 값을 보존)
live_resources := array.concat(
	[rc |
		some rc in object.get(input, "resource_changes", [])
		is_live(rc)
	],
	[synthetic |
		some r in planned_resources
		addr := object.get(r, "address", "")
		addr != ""
		not addr in all_rc_addresses
		object.get(r, "mode", "managed") == "managed"
		vals := object.get(r, "values", null)
		vals != null
		synthetic := {
			"address": addr,
			"type": object.get(r, "type", ""),
			"mode": "managed",
			"change": {
				"actions": ["no-op"],
				"after": vals,
			},
		}
	],
)

# ---------------------------------------------------------------------------
# 규칙 1: deny_open_cidr — terraform_data input의 *_cidrs 전체 개방 금지
# ---------------------------------------------------------------------------
deny contains msg if {
	some rc in live_resources
	rc.type == "terraform_data"
	not is_unknown(rc, "input")
	data_input := object.get(rc.change.after, "input", null)
	is_object(data_input)
	some key, cidrs in data_input
	endswith(key, "_cidrs")
	is_array(cidrs)
	some cidr in cidrs
	is_string(cidr)
	trimmed := trim_space(cidr)
	trimmed in open_cidrs
	addr := object.get(rc, "address", "<unknown>")
	msg := sprintf("[deny_open_cidr] %s (%s): 전체 개방 CIDR %q 사용 금지", [addr, key, trimmed])
}

# ---------------------------------------------------------------------------
# 규칙 2: deny_over_quota — 오퍼링·클러스터 크기·계정 총량(8/16/8) 상한 보호
# ---------------------------------------------------------------------------

# (2a) cloudstack_instance 오퍼링은 Small·Medium만 허용
deny contains msg if {
	some rc in live_resources
	rc.type == "cloudstack_instance"
	not is_unknown(rc, "service_offering")
	offering := object.get(rc.change.after, "service_offering", null)
	offering != null
	not offering_specs[offering]
	addr := object.get(rc, "address", "<unknown>")
	msg := sprintf("[deny_over_quota] %s: 허용되지 않은 VM 오퍼링 %q (Small, Medium만 허용)", [addr, offering])
}

# (2b-1) CKS 워커 노드 수 size <= 2
deny contains msg if {
	some rc in live_resources
	rc.type == "cloudstack_kubernetes_cluster"
	not is_unknown(rc, "size")
	size := object.get(rc.change.after, "size", null)
	is_number(size)
	size > 2
	addr := object.get(rc, "address", "<unknown>")
	msg := sprintf("[deny_over_quota] %s: CKS 워커 수 size=%v가 상한(2)을 초과함", [addr, size])
}

# (2b-2) CKS 컨트롤 노드 수 control_nodes_size <= 1
deny contains msg if {
	some rc in live_resources
	rc.type == "cloudstack_kubernetes_cluster"
	not is_unknown(rc, "control_nodes_size")
	ctrl := object.get(rc.change.after, "control_nodes_size", null)
	is_number(ctrl)
	ctrl > 1
	addr := object.get(rc, "address", "<unknown>")
	msg := sprintf("[deny_over_quota] %s: CKS 컨트롤 노드 수 control_nodes_size=%v가 상한(1)을 초과함", [addr, ctrl])
}

# (2b-3) CKS 오퍼링은 Small·Medium만 허용
deny contains msg if {
	some rc in live_resources
	rc.type == "cloudstack_kubernetes_cluster"
	not is_unknown(rc, "service_offering")
	offering := object.get(rc.change.after, "service_offering", null)
	offering != null
	not offering_specs[offering]
	addr := object.get(rc, "address", "<unknown>")
	msg := sprintf("[deny_over_quota] %s: 허용되지 않은 CKS 오퍼링 %q (Small, Medium만 허용)", [addr, offering])
}

# (2c) VM + CKS 전체 노드 합산 한도 검사
vm_quota_entries := [entry |
	some rc in live_resources
	rc.type == "cloudstack_instance"
	offering := object.get(rc.change.after, "service_offering", "")
	spec := object.get(offering_specs, offering, {"vcpu": 0, "mem": 0})
	entry := {
		"count": 1,
		"vcpu": spec.vcpu,
		"mem": spec.mem,
	}
]

cks_quota_entries := [entry |
	some rc in live_resources
	rc.type == "cloudstack_kubernetes_cluster"
	workers := number_or(rc.change.after, "size", 0)
	controls := number_or(rc.change.after, "control_nodes_size", 1)
	nodes := workers + controls
	offering := object.get(rc.change.after, "service_offering", "")
	spec := object.get(offering_specs, offering, {"vcpu": 0, "mem": 0})
	entry := {
		"count": nodes,
		"vcpu": nodes * spec.vcpu,
		"mem": nodes * spec.mem,
	}
]

total_vcpu := sum([e.vcpu | some e in vm_quota_entries]) + sum([e.vcpu | some e in cks_quota_entries])

total_mem := sum([e.mem | some e in vm_quota_entries]) + sum([e.mem | some e in cks_quota_entries])

total_instances := sum([e.count | some e in vm_quota_entries]) + sum([e.count | some e in cks_quota_entries])

exceeds_total_quota if {
	total_vcpu > max_total_vcpu
}

exceeds_total_quota if {
	total_mem > max_total_mem
}

exceeds_total_quota if {
	total_instances > max_total_instances
}

deny contains msg if {
	exceeds_total_quota
	msg := sprintf(
		"[deny_over_quota] 총 자원 합계가 계정 한도(%d vCPU / %d GiB / %d 인스턴스)를 초과함: %d vCPU, %d GiB, %d 인스턴스",
		[max_total_vcpu, max_total_mem, max_total_instances, total_vcpu, total_mem, total_instances],
	)
}

# ---------------------------------------------------------------------------
# 규칙 3: deny_missing_hygiene — expunge=true 및 리소스 명명 규칙 강제
# ---------------------------------------------------------------------------

valid_instance_name(name) if {
	startswith(name, "edge-nginx-")
}

valid_instance_name(name) if {
	startswith(name, "db-mariadb-")
}

# (3a) cloudstack_instance의 expunge == true 필수
deny contains msg if {
	some rc in live_resources
	rc.type == "cloudstack_instance"
	not is_unknown(rc, "expunge")
	expunge := object.get(rc.change.after, "expunge", false)
	expunge != true
	addr := object.get(rc, "address", "<unknown>")
	msg := sprintf("[deny_missing_hygiene] %s: expunge는 반드시 true여야 함 (현재: %v)", [addr, expunge])
}

# (3b) cloudstack_instance 이름 접두사 강제 (edge-nginx- 또는 db-mariadb-)
deny contains msg if {
	some rc in live_resources
	rc.type == "cloudstack_instance"
	not is_unknown(rc, "name")
	name := object.get(rc.change.after, "name", null)
	is_string(name)
	not valid_instance_name(name)
	addr := object.get(rc, "address", "<unknown>")
	msg := sprintf("[deny_missing_hygiene] %s: VM 이름 %q은(는) edge-nginx- 또는 db-mariadb-로 시작해야 함", [addr, name])
}

# (3c) cloudstack_kubernetes_cluster 이름 접두사 강제 (k8s-)
deny contains msg if {
	some rc in live_resources
	rc.type == "cloudstack_kubernetes_cluster"
	not is_unknown(rc, "name")
	name := object.get(rc.change.after, "name", null)
	is_string(name)
	not startswith(name, "k8s-")
	addr := object.get(rc, "address", "<unknown>")
	msg := sprintf("[deny_missing_hygiene] %s: CKS 클러스터 이름 %q은(는) k8s-로 시작해야 함", [addr, name])
}
