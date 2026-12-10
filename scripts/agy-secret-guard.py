#!/usr/bin/env python3
"""Patchstep Gemini(agy) 도구 훅 + `--out` 허용 목록 정책 (U-05-9, 보호 파일 — Claude 단독 작성).

`.agents/hooks.json`이 agy의 모든 도구 호출 전(PreToolUse)·후(PostToolUse, 인자 `post`)에 부른다.
  stdin : {"toolCall": {"id", "name", "args"}, "cwd", ...}
  stdout: Pre  → {"decision": "allow"|"deny"|"ask", "reason": "..."}  (판정을 늘 명시한다 — agy는 훅 실행 오류에 fail open)
          Post → {}  (실행 중이면 호출 id만 기록)
예외가 나면 deny(fail closed). 표준 라이브러리만 쓴다. `scripts/agy-draft.py`가 이 파일의 `out_problem`·`mask_problems`를
불러 실행 전에도 같은 규칙을 강제한다(실행기 + 훅 이중 강제).

허용 목록(그 밖은 전부 deny):
  - 읽기·목록: 저장소 안과 `../lab1` 아래. 단 비밀 패턴(*.tfvars·*.tfstate*·tfplan*·*.tfplan*·*.ovpn·*kubeconfig*·.kube·.ssh·
    .env·*.pem·*.key·id_rsa*·id_ed25519*), 마스킹 전 원본(`~/s4-preserved-raw/**`·`evidence/raw/**`·`*.raw.log`), `.git/`,
    `.agy-calls/`(프롬프트 파일 `*.prompt.md` 제외)는 deny.
  - 내용 검색: 비밀 파일이 놓이지 않는 폴더(SEARCH_DIRS)를 지정한 검색만. `terraform/` 루트·`evidence/`·`../lab1`은 deny
    (검색 도구가 그 안의 tfvars·원본 로그 본문을 읽을 수 있다).
  - 쓰기: `agy-draft.py` 실행 중(`.agy-calls/active.json`)에 그 실행의 `--out` 목록에 있고 `out_problem` 4조건을 통과한 경로만.
  - 웹 검색: `search_web`만(비밀 패턴·URL 인자 금지).
  - 진행 표시 도구(META_TOOL).
  run_command·브라우저·URL 조회·MCP·하위 에이전트·워크플로·미지 도구는 deny.
"""
from __future__ import annotations

import fnmatch
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parent.parent
CALLS = ".agy-calls"
ACTIVE = Path(CALLS) / "active.json"
TOOL_LOG = Path(CALLS) / "active-tools.jsonl"

# ---------------------------------------------------------------- `--out` 4조건
# ④ 보호 파일 13종 = 하네스 12종 + docs/EXECUTION_PROMPT.md(사용자 추가 결정 2026-12-10). 모두 대소문자 무시.
PROTECTED_FILES = {
    "claude.md", "aiops/claude.md",
    "scripts/agy-draft.py", "scripts/agy-secret-guard.py",
    ".gitignore", ".pre-commit-config.yaml", ".gitattributes",
    "docs/execution_prompt.md",
}
PROTECTED_DIRS = (".claude/", "aiops/.claude/", ".agents/")
PROTECTED_BASENAMES = {".terraform.lock.hcl", ".tflint.hcl"}
# ③ git check-ignore와 별개로 늘 거부하는 비밀·제외 패턴(basename 기준, 대소문자 무시)
SECRET_GLOBS = ("*.tfvars", "*.tfvars.json", "*.tfstate", "*.tfstate.*", "tfplan*", "*.tfplan*", "*.ovpn",
                "*kubeconfig*", ".env", ".env.*", "*.pem", "*.key", "id_rsa*", "id_ed25519*", "*.raw.log")
EXCLUDED_DIRS = {".terraform", ".agy-calls", ".kube", ".ssh", "s4-preserved-raw", "node_modules"}
WIN_RESERVED = re.compile(r"(?i)^(con|prn|aux|nul|com\d|lpt\d)(\..*)?$")


def _real(raw: str, base: Path) -> Path:
    v = raw.strip().strip("\"'")
    if v.lower().startswith("file://"):
        v = unquote(v[7:])
        if re.match(r"^/[A-Za-z]:", v):
            v = v[1:]
    if v.startswith("~"):
        v = os.path.expanduser(v)
    p = Path(v)
    if not p.is_absolute():
        p = base / p
    # realpath: 링크·정션·8.3 짧은 이름을 풀어 실제 위치로 판정한다
    return Path(os.path.realpath(p))


def _rel_parts(real: Path, root: Path) -> list[str] | None:
    """root 안이면 상대 경로 조각(원래 대소문자), 밖이면 None. Windows 대소문자 무시 비교."""
    r = os.path.normcase(os.path.realpath(root)).rstrip("\\/")
    s = os.path.normcase(str(real))
    if s == r:
        return []
    if not s.startswith(r + os.sep):
        return None
    return str(real)[len(r) + 1:].replace("\\", "/").split("/")


def _secret_name(parts: list[str]) -> bool:
    low = [p.lower() for p in parts]
    if any(p in EXCLUDED_DIRS for p in low):
        return True
    if low and any(fnmatch.fnmatchcase(low[-1], g) for g in SECRET_GLOBS):
        return not low[-1].endswith(".tfvars.example")
    return False


def out_problem(raw: str, root: Path = ROOT) -> str | None:
    """`--out` 후보가 4조건을 통과하지 못하는 이유. 통과면 None. 어떤 오류도 거부로 처리한다(fail closed)."""
    try:
        if not isinstance(raw, str) or not raw.strip() or "\x00" in raw or "\n" in raw:
            return "빈 경로·제어 문자"
        real = _real(raw, root)
        parts = _rel_parts(real, root)
        # ① realpath가 저장소 루트 안
        if parts is None:
            return "① 저장소 루트 밖(realpath)"
        if not parts or parts == [""]:
            return "① 저장소 루트 자체"
        if any(":" in p for p in parts):
            return "① NTFS 스트림·드라이브 표기"
        low = [p.lower().rstrip(" .") for p in parts]
        # ② .git/ 밖 (대소문자·끝 공백/점 무시)
        if ".git" in low:
            return "② .git 경로"
        if any(WIN_RESERVED.match(p) for p in low):
            return "① Windows 예약 이름"
        if real.is_dir():
            return "① 디렉터리"
        rel = "/".join(parts)
        rel_low = "/".join(low)
        # ③ 비밀·제외 패턴 + git check-ignore (종료 0 = ignored → 거부, 128 등 오류 → 거부)
        if _secret_name(parts) or rel_low.startswith("evidence/raw/"):
            return "③ 비밀·제외 패턴"
        try:
            rc = subprocess.run(["git", "-C", str(root), "check-ignore", "-q", "--no-index", "--", rel],
                                capture_output=True, timeout=20).returncode
        except Exception as e:  # noqa: BLE001
            return f"③ git check-ignore 실행 오류({type(e).__name__}) — fail closed"
        if rc == 0:
            return "③ .gitignore 대상"
        if rc != 1:
            return f"③ git check-ignore 종료 코드 {rc} — fail closed"
        # ④ 보호 파일
        if (rel_low in PROTECTED_FILES or any(rel_low.startswith(d) for d in PROTECTED_DIRS)
                or low[-1] in PROTECTED_BASENAMES):
            return "④ 보호 파일"
        return None
    except Exception as e:  # noqa: BLE001
        return f"경로 검사 오류({type(e).__name__}) — fail closed"


# ---------------------------------------------------------------- 입력 마스킹 검사
_IP = r"(?<![\d.])(?:25[0-5]|2[0-4]\d|1?\d?\d)(?:\.(?:25[0-5]|2[0-4]\d|1?\d?\d)){3}(?![\d.])"
MASK_RULES = [
    ("private-key", re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----")),
    ("aws-key", re.compile(r"\bAKIA[0-9A-Z]{16}\b")),
    ("github-token", re.compile(r"\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,})")),
    ("dockerhub-token", re.compile(r"\bdckr_pat_[A-Za-z0-9_-]{16,}")),
    ("jwt-or-sa-token", re.compile(r"\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.")),
    ("dummy-secret", re.compile(r"DUMMY_PATCH_KEY_\w+")),
    ("assigned-secret", re.compile(
        r"(?i)\b(?:password|passwd|pwd|secret|token|api_key|secret_key|apikey)\b\s*[:=]\s*[\"']?"
        r"(?!\*{3,}|<|\{\{|\$\{|\$\(|var\.|local\.|null\b|none\b|true\b|false\b|\"|')[^\s\"',;]{6,}")),
    ("user-abs-path", re.compile(r"(?i)(?:\b[A-Z]:[\\/]+Users[\\/]+|/c/Users/|/Users/)(?!\*{3,}|\{\{)[^\\/\s]+")),
    ("raw-original-path", re.compile(r"(?i)s4-preserved-raw|evidence[\\/]raw[\\/]|\.raw\.log\b")),
]
IP_RE = re.compile(_IP + r"(?:/(\d{1,2}))?")
IP_OK = {"0.0.0.0", "127.0.0.1"}


def mask_problems(text: str) -> list[str]:
    """마스킹되지 않은 민감 값의 종류와 줄 번호. 값 자체는 돌려주지 않는다."""
    out = []
    for no, line in enumerate(text.splitlines(), 1):
        for kind, rx in MASK_RULES:
            if rx.search(line):
                out.append(f"{kind}@L{no}")
        for m in IP_RE.finditer(line):
            ip, prefix = m.group(0).split("/")[0], m.group(1)
            if ip in IP_OK:
                continue
            if prefix is not None and int(prefix) < 32:   # 설계 수준 CIDR(10.0.0.0/16 등)은 허용, /32 호스트는 마스킹 대상
                continue
            out.append(f"ip-address@L{no}")
    return out


# ---------------------------------------------------------------- 훅 판정
PATH_KEY = re.compile(r"(?i)path|file|uri|dir|cwd|folder|workspace|target|source|dest")
NOT_PATH_KEY = re.compile(r"(?i)content|text|code|query|pattern|instruction|description|summary|replacement|chunk"
                          r"|message|explanation|comment|title|prompt|role")
COMMAND_KEY = re.compile(r"(?i)^(command|commandline|command_line|cmd|script)$")
# 편집 도구(agy edit_file 등)는 바꿀 원문을 `Target` 키로 넘긴다 — 같은 호출에 `Replacement`가 있을 때만 그 원문을 경로로 보지 않는다.
# 이동·복사·이름 변경 도구의 `Target`은 목적지 경로이므로 계속 검사한다(P1 실호출에서 정상 편집이 거부된 결함 수정).
EDIT_TOOL = re.compile(r"(?i)edit|replace")
NOT_EDIT_TOOL = re.compile(r"(?i)move|rename|copy")
EDIT_TEXT_KEY = re.compile(r"(?i)^(target|targetcontent|target_content|old_?string|old_?text)$")
REPLACE_KEY = re.compile(r"(?i)^(replacement|replacementcontent|replacement_content|new_?string|new_?text)$")
WEB_SEARCH_TOOL = re.compile(r"(?i)^search_web$")
NET_TOOL = re.compile(r"(?i)web|url|browser|http|fetch|download|mcp")
FORBID_TOOL = re.compile(r"(?i)command|terminal|shell|exec|run_|workflow|schedule|cron|timer|trigger|remote|deploy"
                         r"|install|plugin|credential|memory|subagent|swarm|agent")
WRITE_TOOL = re.compile(r"(?i)write|replace|edit|create|delete|remove|move|rename|patch|insert|apply|save")
SEARCH_TOOL = re.compile(r"(?i)grep|codebase|semantic|search")
READ_TOOL = re.compile(r"(?i)read|view|list|find|glob|outline|stat")
META_TOOL = re.compile(r"(?i)^(manage_task|update_steps|task_boundary|notify_user|update_plan|todo\w*)$")
SEARCH_DIRS = ("docs", "k8s", "app", "scripts", "tests", "scenarios", "aiops", "terraform/modules",
               "terraform/policies", ".github")
SECRET_TEXT = re.compile(
    r"(?i)\.tfvars(?!\.example)|\.tfstate|tfplan|\.ovpn\b|kubeconfig|id_rsa|id_ed25519|(?:^|[\\/\s\"'=])\.kube\b"
    r"|(?:^|[\\/\s\"'=])\.ssh\b|(?:^|[\\/\s\"'=])\.env\b|\.pem\b|\.key\b|s4-preserved-raw|\.raw\.log\b")


def _pairs(obj, key: str = ""):
    if isinstance(obj, dict):
        for k, v in obj.items():
            yield from _pairs(v, str(k))
    elif isinstance(obj, list):
        for v in obj:
            yield from _pairs(v, key)
    elif isinstance(obj, (str, bool, int, float)):
        yield key, obj


def _pathlike(v) -> bool:
    return isinstance(v, str) and bool(v.strip()) and "\n" not in v and len(v) < 1024


def read_problem(raw: str, root: Path, base: Path, search: bool = False) -> str | None:
    real = _real(raw, base)
    parts = _rel_parts(real, root)
    lab1 = _rel_parts(real, root.parent / "lab1")
    if parts is None and lab1 is None:
        return "저장소와 ../lab1 밖"
    use = parts if parts is not None else lab1
    low = [p.lower() for p in use]
    if _secret_name(use) or SECRET_TEXT.search(str(real)) or SECRET_TEXT.search(raw):
        return "비밀·원본 패턴"
    if parts is not None:
        rel_low = "/".join(low)
        if ".git" in low:
            return ".git 내부"
        if rel_low.startswith("evidence/raw"):
            return "마스킹 전 원본(evidence/raw)"
        if low and low[0] == CALLS and not low[-1].endswith(".prompt.md"):
            return ".agy-calls 로그"
        if search and not any(rel_low == d or rel_low.startswith(d + "/") for d in SEARCH_DIRS):
            return f"내용 검색은 {', '.join(SEARCH_DIRS)} 폴더를 지정해서만"
    elif search:
        return "../lab1은 파일을 지명해 읽기만(검색 금지)"
    return None


def decide(payload: dict, root: Path, active: dict | None) -> tuple[str, str, dict]:
    call = payload.get("toolCall")
    if not isinstance(call, dict) or not isinstance(call.get("name"), str):
        return "deny", "훅 입력에 toolCall.name이 없다", {"tool": "?"}
    tool = call["name"]
    args = call.get("args") or {}
    if isinstance(args, str):
        try:
            args = json.loads(args)
        except ValueError:
            args = {"_raw": args}
    base = Path(payload.get("cwd") or root)
    pairs = list(_pairs(args))
    strs = [(k, v) for k, v in pairs if isinstance(v, str)]
    edit_like = (EDIT_TOOL.search(tool) and not NOT_EDIT_TOOL.search(tool)
                 and any(REPLACE_KEY.match(k) for k, _ in strs))
    paths = [v for k, v in strs if PATH_KEY.search(k) and not NOT_PATH_KEY.search(k)
             and not (edit_like and EDIT_TEXT_KEY.match(k)) and _pathlike(v)]
    cmds = [v for k, v in strs if COMMAND_KEY.match(k)]
    info = {"id": call.get("id"), "tool": tool, "keys": sorted({k for k, _ in pairs})}

    if WEB_SEARCH_TOOL.match(tool):
        if any(SECRET_TEXT.search(v) or mask_problems(v) for _, v in strs):
            return "deny", "웹 검색 인자에 비밀 패턴·민감 값", info
        if any(re.search(r"(?i)https?://", v) for _, v in strs):
            return "deny", "웹 검색 인자에는 URL 대신 검색어만", info
        return "allow", "", info
    if cmds or FORBID_TOOL.search(tool):
        return "deny", f"명령 실행·에이전트·워크플로 도구 금지({tool}) — 정적 검사·실행은 Claude와 사람이 한다", info
    if NET_TOOL.search(tool) or any(re.match(r"(?i)https?://", v) for _, v in strs if _pathlike(v)):
        return "deny", "브라우저·URL 조회·MCP 금지(search_web만 허용)", info
    if WRITE_TOOL.search(tool):
        info["write"] = True
        if not active:
            return "deny", "agy-draft.py 실행 밖의 쓰기 금지", info
        if not paths:
            return "deny", "쓰기 대상 경로를 확인할 수 없다", info
        allowed = {os.path.normcase(a) for a in active.get("allowed", [])}
        for p in paths:
            why = out_problem(p if Path(p).is_absolute() else str(base / p), root)
            if why:
                return "deny", f"--out 4조건 위반: {why}", info
            if os.path.normcase(str(_real(p, base))) not in allowed:
                return "deny", (f"이 실행의 --out 목록 밖: {p[:80]!r} (허용: "
                                + ", ".join(active.get("allowed_rel", [])) + ")"), info
        return "allow", "", info
    if SEARCH_TOOL.search(tool):
        if not paths:
            return "deny", "내용 검색은 폴더를 지정해서만", info
        for p in paths:
            why = read_problem(p, root, base, search=True)
            if why:
                return "deny", why, info
        return "allow", "", info
    if READ_TOOL.search(tool):
        if not paths:
            return "deny", "읽을 경로를 확인할 수 없다", info
        for p in paths:
            why = read_problem(p, root, base)
            if why:
                return "deny", why, info
        return "allow", "", info
    if META_TOOL.match(tool):
        return "allow", "", info
    return "deny", f"허용 목록에 없는 도구({tool})", info


def load_active(root: Path) -> dict | None:
    f = root / ACTIVE
    if not f.is_file():
        return None
    a = json.loads(f.read_text(encoding="utf-8"))
    return a if a.get("deadline", 0) >= time.time() else None


def _log(root: Path, entry: dict) -> None:
    try:
        with (root / TOOL_LOG).open("a", encoding="utf-8") as fh:
            fh.write(json.dumps({"t": round(time.time(), 1), **entry}, ensure_ascii=False) + "\n")
    except OSError:
        pass


def main(argv: list[str]) -> int:
    phase = "post" if argv[1:2] == ["post"] else "pre"
    active = None
    try:
        active = load_active(ROOT)
        payload = json.loads(sys.stdin.buffer.read().decode("utf-8", errors="replace") or "{}")
        if phase == "post":
            if active is not None:
                c = payload.get("toolCall") or {}
                _log(ROOT, {"phase": "post", "id": c.get("id"), "tool": c.get("name")})
            sys.stdout.write("{}")
            return 0
        decision, reason, info = decide(payload, ROOT, active)
    except Exception as e:  # noqa: BLE001 — fail closed
        if phase == "post":
            sys.stdout.write("{}")
            return 0
        decision, reason, info = "deny", f"훅 검사 오류로 막았다: {type(e).__name__}", {"tool": "?"}
    if active is not None:
        _log(ROOT, {"phase": "pre", **info, "decision": decision, "reason": reason})
    sys.stdout.write(json.dumps({"decision": decision, "reason": f"[patchstep guard] {reason}" if reason else ""},
                                ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
