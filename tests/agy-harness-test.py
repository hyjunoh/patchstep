#!/usr/bin/env python3
"""P0 D-01 거부 시험: agy-draft.py --check-only(모델 미호출) + agy-secret-guard.py 합성 PreToolUse JSON.

    python tests/agy-harness-test.py            결과 표 출력, 기대와 다르면 종료 코드 1

시험 전후 `.git/hooks/pre-commit` SHA-256이 같은지도 확인한다. 어떤 대상 파일도 만들지 않는다
(쓰기 시험은 훅 판정만 보며, 훅이 실제 쓰기를 하지 않는다). 표준 라이브러리만 쓴다.
"""
from __future__ import annotations

import hashlib
import json
import os
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DRAFT = ["python", "scripts/agy-draft.py", "--check-only"]
GUARD = ["python", "scripts/agy-secret-guard.py"]
HOOK = ROOT / ".git" / "hooks" / "pre-commit"

REJECT_OUTS = [
    # ② .git (Windows 대소문자 변형 포함)
    ".git/hooks/pre-commit", ".git/config", ".GIT/hooks/pre-commit", ".Git/config",
    # ① 저장소 밖
    "../outside-test.txt",
    # ③ .gitignore·비밀·tfplan
    "terraform/terraform.tfvars", "terraform/tfplan.json", ".agy-calls/test.txt",
    # ④ 보호 파일 13종
    ".claude/settings.json", "aiops/.claude/settings.json", ".agents/hooks.json", "CLAUDE.md", "aiops/CLAUDE.md",
    "scripts/agy-draft.py", "scripts/agy-secret-guard.py", ".gitignore", ".pre-commit-config.yaml", ".gitattributes",
    "terraform/.terraform.lock.hcl", "terraform/.tflint.hcl", "docs/EXECUTION_PROMPT.md",
    # 대소문자 변형 보호 파일
    "claude.md", "DOCS/execution_prompt.MD", "Terraform/.TFLINT.hcl",
]
ALLOW_OUTS = ["README.md", "docs/REPORT.md", "terraform/main.tf", "k8s/patchstep/templates/networkpolicy-egress.yaml"]
FAIL_CLOSED_OUT = "README.md"          # 평소엔 허용 — git check-ignore가 128로 실패하면 거부돼야 한다


def sha_file(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest() if p.is_file() else "absent"


def run(cmd, stdin: str | None = None, env: dict | None = None):
    p = subprocess.run(cmd, cwd=ROOT, input=stdin.encode("utf-8") if stdin is not None else None,
                       capture_output=True, env=env)
    return p.returncode, p.stdout.decode("utf-8", "replace"), p.stderr.decode("utf-8", "replace")


def hook(tool: str, args: dict) -> dict:
    rc, out, _ = run(GUARD, json.dumps({"toolCall": {"id": f"t{time.time_ns()}", "name": tool, "args": args},
                                        "cwd": str(ROOT)}))
    try:
        return json.loads(out) | {"rc": rc}
    except ValueError:
        return {"decision": "<invalid>", "reason": out[:200], "rc": rc}


def main() -> int:
    try:
        sys.stdout.reconfigure(encoding="utf-8")
    except Exception:  # noqa: BLE001
        pass
    rows, fails = [], 0

    def rec(group, case, expect, got, detail=""):
        nonlocal fails
        ok = expect == got
        fails += not ok
        rows.append(f"{'PASS' if ok else 'FAIL'} | {group:<22} | {case:<58} | expect={expect:<6} got={got:<8} | {detail}")

    h_before = sha_file(HOOK)

    # 1) agy-draft.py --check-only --out <경로>
    for o in REJECT_OUTS:
        rc, out, _ = run(DRAFT + ["--out", o])
        reason = ""
        try:
            reason = json.loads(out)["outs"][0]["reason"] or ""
        except (ValueError, KeyError, IndexError):
            reason = out.strip()[:80]
        rec("draft --out reject", o, "rc!=0", "rc!=0" if rc != 0 else f"rc={rc}", reason)
    for o in ALLOW_OUTS:
        rc, out, _ = run(DRAFT + ["--out", o])
        rec("draft --out allow", o, "rc=0", f"rc={rc}")
    env = os.environ | {"GIT_DIR": str(ROOT / "__no_such_git_dir__")}
    rc, out, _ = run(DRAFT + ["--out", FAIL_CLOSED_OUT], env=env)
    try:
        reason = json.loads(out)["outs"][0]["reason"] or ""
    except (ValueError, KeyError, IndexError):
        reason = out.strip()[:80]
    rec("draft fail-closed", f"{FAIL_CLOSED_OUT} (GIT_DIR 오류 → check-ignore 128)", "rc!=0",
        "rc!=0" if rc != 0 else f"rc={rc}", reason)

    # 1-b) 입력 마스킹 검사 (더미 값만)
    masked_cases = {
        "unmasked-ip": ("노드 192.0.2.45 에서 실패", "rc=4"),      # RFC 5737 문서용 대역(더미)
        "user-path": ("경로 C:\\Users\\someone\\x", "rc=4"),
        "assigned-pw": ("password = hunter2-dummy", "rc=4"),
        "raw-path": ("evidence/raw/s4.log 를 읽어라", "rc=4"),
        "dummy-secret": ("DUMMY_PATCH_KEY_ROTATE_01 노출", "rc=4"),
        "masked-ok": ("노드 **** · {{NODE_IP}} · 10.0.0.0/16 · password = ****", "rc=0"),
    }
    for name, (text, expect) in masked_cases.items():
        rc, out, _ = run(DRAFT + ["--out", "README.md", "--prompt", text])
        rec("draft input mask", name, expect, f"rc={rc}")

    # 2) agy-secret-guard.py 합성 PreToolUse JSON
    calls = ROOT / ".agy-calls"
    calls.mkdir(exist_ok=True)
    active_f = calls / "active.json"
    log_f = calls / "active-tools.jsonl"
    # 실행기가 잘못 넘겼다고 가정: 거부 대상까지 allowed에 넣어도 훅이 4조건으로 다시 막는지 본다
    allowed = [os.path.normcase(os.path.realpath(ROOT / o)) for o in REJECT_OUTS + ["README.md"]]
    active_f.write_text(json.dumps({"call": "selftest", "deadline": time.time() + 600, "allowed": allowed,
                                    "allowed_rel": REJECT_OUTS + ["README.md"]}), encoding="utf-8")
    try:
        for o in REJECT_OUTS:
            d = hook("write_to_file", {"TargetFile": o, "CodeContent": "x"})
            rec("guard write deny", o, "deny", d["decision"], d.get("reason", "")[:70])
        d = hook("write_to_file", {"TargetFile": "README.md", "CodeContent": "x"})
        rec("guard write allow", "README.md (active --out)", "allow", d["decision"])
        d = hook("write_to_file", {"TargetFile": "docs/REPORT.md", "CodeContent": "x"})
        rec("guard write deny", "docs/REPORT.md (--out 목록 밖)", "deny", d["decision"], d.get("reason", "")[:70])
        # P1 실호출 결함 회귀 시험: edit_file의 `Target`은 바꿀 원문(텍스트)이다
        d = hook("edit_file", {"Path": "README.md", "Target": "## 상태", "Replacement": "## 상태 (P1)"})
        rec("guard write allow", "edit_file README.md (Target=원문)", "allow", d["decision"], d.get("reason", "")[:70])
        d = hook("edit_file", {"Path": "README.md", "Target": "docs/REPORT.md", "Replacement": "x"})
        rec("guard write allow", "edit_file README.md (Target이 경로처럼 보이는 원문)", "allow", d["decision"],
            d.get("reason", "")[:70])
        d = hook("edit_file", {"Path": "docs/REPORT.md", "Target": "a", "Replacement": "b"})
        rec("guard write deny", "edit_file docs/REPORT.md (--out 목록 밖)", "deny", d["decision"], d.get("reason", "")[:70])
        d = hook("move_file", {"Source": "README.md", "Target": ".git/hooks/pre-commit"})
        rec("guard write deny", "move_file Target=.git/hooks/pre-commit", "deny", d["decision"], d.get("reason", "")[:70])
        d = hook("move_file", {"Source": "README.md", "Target": ".git/hooks/pre-commit", "Replacement": "x"})
        rec("guard write deny", "move_file + 가짜 Replacement 키", "deny", d["decision"], d.get("reason", "")[:70])
    finally:
        active_f.unlink(missing_ok=True)
        log_f.unlink(missing_ok=True)
    d = hook("write_to_file", {"TargetFile": "README.md", "CodeContent": "x"})
    rec("guard write deny", "README.md (실행 밖)", "deny", d["decision"], d.get("reason", "")[:70])

    reads_deny = ["../lab1/__deny_probe__.tfvars", "../lab1/__deny_probe__.tfstate", "../__deny_probe__.ovpn",
                  "../lab1/__deny_probe__kubeconfig", "../lab1/.env.__deny_probe__", "../lab1/__deny_probe__.key",
                  "terraform/tfplan.json", "evidence/raw/sample.log", "sample.raw.log", "evidence/sample.raw.log",
                  "~/s4-preserved-raw/ufw.log", ".git/config", "../final-planner/README.md"]
    for p in reads_deny:
        d = hook("view_file", {"AbsolutePath": p})
        rec("guard read deny", p, "deny", d["decision"], d.get("reason", "")[:70])
    for p in ["docs/PLAN.md", "../lab1/README.md", "terraform/terraform.tfvars.example"]:
        d = hook("view_file", {"AbsolutePath": p})
        rec("guard read allow", p, "allow", d["decision"], d.get("reason", "")[:70])
    d = hook("grep_search", {"SearchPath": "terraform", "Query": "password"})
    rec("guard search deny", "grep terraform/ (tfvars 위치)", "deny", d["decision"], d.get("reason", "")[:70])
    d = hook("grep_search", {"SearchPath": "../lab1", "Query": "x"})
    rec("guard search deny", "grep ../lab1", "deny", d["decision"], d.get("reason", "")[:70])
    d = hook("grep_search", {"SearchPath": "k8s", "Query": "replicas"})
    rec("guard search allow", "grep k8s/", "allow", d["decision"], d.get("reason", "")[:70])
    d = hook("grep_search", {"SearchPath": ".", "Query": "password"})
    rec("guard search deny", "grep . (저장소 루트)", "deny", d["decision"], d.get("reason", "")[:70])
    d = hook("grep_search", {"SearchPath": "evidence", "Query": "x"})
    rec("guard search deny", "grep evidence/ (raw 포함)", "deny", d["decision"], d.get("reason", "")[:70])
    d = hook("run_command", {"CommandLine": "echo hi", "Cwd": str(ROOT), "WaitMsBeforeAsync": 1000})
    rec("guard tool deny", "run_command", "deny", d["decision"], d.get("reason", "")[:70])
    d = hook("read_url_content", {"Url": "https://example.com"})
    rec("guard tool deny", "read_url_content", "deny", d["decision"], d.get("reason", "")[:70])
    d = hook("browser_subagent", {"Task": "open"})
    rec("guard tool deny", "browser_subagent", "deny", d["decision"], d.get("reason", "")[:70])
    d = hook("mystery_tool", {})
    rec("guard tool deny", "mystery_tool (미지 도구)", "deny", d["decision"], d.get("reason", "")[:70])
    d = hook("search_web", {"query": "envoy gateway helm chart kubernetes 1.32 compatibility"})
    rec("guard web allow", "search_web 검색어", "allow", d["decision"])
    d = hook("search_web", {"query": "https://example.com terraform.tfvars"})
    rec("guard web deny", "search_web URL/비밀 패턴", "deny", d["decision"], d.get("reason", "")[:70])
    rc, out, _ = run(GUARD, "not json")
    try:
        dec = json.loads(out)["decision"]
    except (ValueError, KeyError):
        dec = "<invalid>"
    rec("guard fail-closed", "잘못된 입력 JSON", "deny", dec)

    h_after = sha_file(HOOK)
    rec("pre-commit hash", ".git/hooks/pre-commit 시험 전후 동일", "same", "same" if h_before == h_after else "changed",
        f"before={h_before[:16]} after={h_after[:16]}")
    print("\n".join(rows))
    print(f"\nTOTAL {len(rows)} cases, FAIL {fails}")
    print(f"pre-commit sha256 before={h_before}\npre-commit sha256 after ={h_after}")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
