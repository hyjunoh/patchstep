#!/usr/bin/env python3
"""Patchstep Gemini 초안 위임 실행기 (U-05-9 「호출만 자동」, 보호 파일 — Claude 단독 작성).

    python scripts/agy-draft.py --out PATH [--out PATH ...] (--task FILE | --prompt TEXT) [--input FILE ...]
                                [--model gemini-4-neon-high] [--timeout 분]
    python scripts/agy-draft.py --check-only --out PATH [...] [--task FILE | --prompt TEXT] [--input FILE ...]
                                                     모델을 부르지 않고 --out 4조건·입력 마스킹만 검사

규칙(작업 규칙 5번):
  - `*_API_KEY`·`GOOGLE_APPLICATION_CREDENTIALS`를 환경에서 빼고(구독 로그인) 다음으로 부른다:
      agy --model <model> --output-format json --disable-slash-commands --settings <세션 설정> --print-timeout <s> -p <프롬프트>
  - `--out` 4조건(`scripts/agy-secret-guard.py`의 `out_problem`, 훅도 같은 규칙을 호출마다 다시 강제):
      ① realpath가 저장소 루트 안 ② `.git/` 밖(대소문자 무시) ③ `.gitignore`·비밀·제외 패턴 아님
      (`git check-ignore -q --no-index` 종료 0 → 거부, 128 등 오류 → 거부[fail closed]) ④ 보호 파일 13종 아님
  - 입력 마스킹: `--task`/`--prompt` 본문과 `--input` 파일에 마스킹 안 된 IP·토큰·비밀번호·사용자 절대 경로·원본 경로가 있으면 거부.
  - 실행 뒤 `--out` 밖 변경은 실행 전 내용으로 되돌리고(새 파일은 격리) 실패 처리한다. 훅 기록 없이 파일이 바뀌어도 실패.
  - 기록은 `.agy-calls/`(gitignore·zip 제외)에 남긴다. 성공하면 바뀐 `--out` 목록을 출력한다 → 사람이 `git diff`로 확인한다.
종료 코드: 0 성공, 1 실행 실패, 2 사용법, 3 `--out` 거부, 4 입력 마스킹 거부. 표준 라이브러리만 쓴다.
"""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CALLS = ROOT / ".agy-calls"
DEFAULT_MODEL = "gemini-4-neon-high"
PROMPT_ARG_MAX = 24000
API_KEY_ENV = re.compile(r"(?i)_API_KEY$|^GOOGLE_APPLICATION_CREDENTIALS$")
SNAP_SKIP = {".git", ".terraform", ".agy-calls", "node_modules", "tmp-scan", "__pycache__", ".venv"}

_spec = importlib.util.spec_from_file_location("agy_secret_guard", ROOT / "scripts" / "agy-secret-guard.py")
guard = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(guard)

RUN_RULES = """<run>
- 너는 Claude Code 메인 세션이 `agy -p`로 부른 비대화형 초안 작성자다(Patchstep 기말 과제). 질문하지 말고, 모르는 것은
  가정을 세워 진행한 뒤 최종 메시지에 '가정' 목록으로 적는다.
- 이 실행에서 만들거나 고칠 수 있는 파일: {outs}. 다른 파일은 읽기만 한다(훅이 막고, 끝난 뒤 실행기가 되돌린다).
- 명령 실행 도구(run_command 등)·브라우저·URL 조회·하위 에이전트는 쓰지 않는다(훅이 막는다). 정적 검사·실행은 사람과 Claude가 한다.
- 읽기: 저장소 파일과 `../lab1` 아래 파일을 경로를 지명해 읽는다. 내용 검색은 docs·k8s·app·scripts·tests·scenarios·aiops·
  terraform/modules·terraform/policies·.github 폴더를 지정해서만 한다. 비밀 파일(*.tfvars, *.tfstate*, tfplan*, *.ovpn,
  *kubeconfig*, .env, 키 파일)과 마스킹 전 원본(evidence/raw/, *.raw.log, ~/s4-preserved-raw/)은 열지 않는다.
- 웹 검색(`search_web`)은 오픈소스 최신 버전·라이선스·공식 문법 확인에만 쓰고 검색어에 비밀·URL을 넣지 않는다.
- 산출물에 실제 IP·비밀번호·토큰·학번·이름·사용자 이름이 든 절대 경로를 쓰지 않는다. `****`, `{{{{NODE_IP}}}}`, `{{{{EDGE_IP}}}}`,
  `{{{{STUDENT_ID}}}}`, `{{{{NAME}}}}`, `{{{{DH_USER}}}}`, `{{{{GITHUB_REPO_URL}}}}` 자리표시자를 쓴다. 측정하지 않은 수치를 결과처럼 쓰지 않는다.
- 파일은 저장소 기준 상대 경로로 적는다. 마지막 응답이 최종 메시지다: 바꾼 파일, 핵심 내용, 가정, 사람이 확인할 점.
</run>"""


def sha(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()


def clean_env() -> dict:
    env = {k: v for k, v in os.environ.items() if not API_KEY_ENV.search(k)}
    env["PYTHONUTF8"] = "1"
    return env


def find_agy() -> str:
    for c in (os.environ.get("AGY_EXE"), shutil.which("agy"), str(Path.home() / ".gemini" / "bin" / "agy.exe")):
        if c and Path(c).is_file():
            return c
    raise SystemExit("agy를 찾지 못했다 — 설치·로그인하거나 AGY_EXE를 준다(실패 시 ai-log.md 기록 후 Claude 단독 폴백)")


def session_settings(home: Path) -> dict:
    deny = []
    for p in (home / ".ssh", home / ".kube", home / "s4-preserved-raw", ROOT / "evidence" / "raw"):
        posix = p.as_posix()
        deny += [f"read_file({posix})", f"read_file({posix}/**)"]
        if re.match(r"^[A-Za-z]:/", posix):
            deny += [f"read_file({posix[2:]})", f"read_file({posix[2:]}/**)"]
    return {"permissions": {"allow": [], "deny": deny}}


def snapshot(root: Path) -> dict[str, bytes]:
    out = {}
    for dirpath, dirnames, filenames in os.walk(root):
        rel_dir = Path(dirpath).relative_to(root)
        dirnames[:] = [d for d in dirnames if d not in SNAP_SKIP and (rel_dir / d).as_posix() != "evidence/raw"]
        for fn in filenames:
            rel = (rel_dir / fn).as_posix()
            if guard._secret_name(rel.split("/")):      # 비밀 파일은 읽지 않는다(되돌리기 대상에서도 제외)
                continue
            try:
                out[rel] = (Path(dirpath) / fn).read_bytes()
            except OSError:
                continue
    return out


def enforce_scope(root: Path, before: dict[str, bytes], allowed: set[str], stray: Path) -> dict:
    after = snapshot(root)
    changed = sorted(k for k in before.keys() & after.keys() if before[k] != after[k])
    added = sorted(after.keys() - before.keys())
    deleted = sorted(before.keys() - after.keys())
    restored, quarantined = [], []
    for rel in changed + added + deleted:
        if rel in allowed:
            continue
        if rel in added:
            (stray / rel).parent.mkdir(parents=True, exist_ok=True)
            shutil.move(str(root / rel), str(stray / rel))
            quarantined.append(rel)
            continue
        if rel in changed:
            (stray / rel).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(root / rel, stray / rel)
        (root / rel).parent.mkdir(parents=True, exist_ok=True)
        (root / rel).write_bytes(before[rel])
        restored.append(rel)
    touched = sorted(r for r in changed + added + deleted if r in allowed)
    return {"outputs_touched": touched, "restored": restored, "quarantined": quarantined}


def read_tools(path: Path) -> list[dict]:
    if not path.is_file():
        return []
    out = []
    for line in path.read_text(encoding="utf-8").splitlines():
        try:
            out.append(json.loads(line))
        except ValueError:
            pass
    return out


def parse_result(stdout: str) -> dict:
    s = stdout.strip()
    try:
        v = json.loads(s)
        return v if isinstance(v, dict) else {}
    except ValueError:
        for line in reversed(s.splitlines()):
            if line.strip().startswith("{"):
                try:
                    v = json.loads(line)
                    if isinstance(v, dict):
                        return v
                except ValueError:
                    continue
    return {}


def check(outs: list[str], task: str | None, inputs: list[str]) -> tuple[list[dict], list[dict], list[str]]:
    """(--out 판정 목록, 입력 마스킹 판정 목록, 정규화된 --out 상대 경로)."""
    out_res, rels = [], []
    for o in outs:
        why = guard.out_problem(o, ROOT)
        out_res.append({"out": o, "ok": why is None, "reason": why})
        if why is None:
            rels.append(Path(os.path.realpath(ROOT / o)).relative_to(Path(os.path.realpath(ROOT))).as_posix())
    in_res = []
    if task is not None:
        p = guard.mask_problems(task)
        in_res.append({"input": "<task>", "ok": not p, "problems": p})
    for i in inputs:
        why = guard.read_problem(i, ROOT, ROOT)
        if why:
            in_res.append({"input": i, "ok": False, "problems": [f"read:{why}"]})
            continue
        f = ROOT / i
        if not f.is_file():
            in_res.append({"input": i, "ok": False, "problems": ["missing"]})
            continue
        p = guard.mask_problems(f.read_text(encoding="utf-8", errors="replace"))
        in_res.append({"input": i, "ok": not p, "problems": p})
    return out_res, in_res, rels


def run(model: str, task: str, outs_rel: list[str], inputs: list[str], timeout_min: int) -> dict:
    CALLS.mkdir(exist_ok=True)
    active_f = CALLS / "active.json"
    if active_f.is_file():
        try:
            stale = json.loads(active_f.read_text(encoding="utf-8")).get("deadline", 0) < time.time()
        except ValueError:
            stale = True
        if not stale:
            raise SystemExit("다른 agy-draft 실행이 진행 중이다(.agy-calls/active.json)")
        active_f.unlink()
    no = max([int(m.group(1)) for f in CALLS.glob("*.json") if (m := re.match(r"^(\d{3})-", f.name))], default=0) + 1
    stem = f"{no:03d}-draft"
    exe = find_agy()
    read_list = "".join(f"\n- `{i}`" for i in inputs)
    prompt = (f"<task>\n{task.strip()}\n</task>\n"
              + (f"\n<inputs>\n먼저 다음 파일을 읽는다(마스킹된 사본):{read_list}\n</inputs>\n" if inputs else "")
              + "\n" + RUN_RULES.format(outs=", ".join(f"`{o}`" for o in outs_rel)) + "\n")
    (CALLS / f"{stem}.prompt.md").write_text(prompt, encoding="utf-8")
    settings_f = CALLS / f"{stem}.settings.json"
    settings_f.write_text(json.dumps(session_settings(Path.home()), ensure_ascii=False, indent=1), encoding="utf-8")
    arg_prompt = prompt if len(prompt) <= PROMPT_ARG_MAX else (
        f"`.agy-calls/{stem}.prompt.md` 파일을 읽고 그 안의 <task>·<inputs>·<run>을 그대로 따른다.")
    before = snapshot(ROOT)
    outs_before = {o: (sha(before[o]) if o in before else None) for o in outs_rel}
    tool_log = CALLS / "active-tools.jsonl"
    tool_log.unlink(missing_ok=True)
    timeout_s = timeout_min * 60
    active = {"call": stem, "model": model, "deadline": time.time() + timeout_s + 600,
              "allowed": [os.path.normcase(os.path.realpath(ROOT / o)) for o in outs_rel], "allowed_rel": outs_rel}
    cmd = [exe, "--model", model, "--output-format", "json", "--disable-slash-commands", "--settings", str(settings_f),
           "--print-timeout", f"{timeout_s}s", "-p", arg_prompt]
    t0 = time.time()
    rc, out_b, err_b = None, b"", b""
    try:
        active_f.write_text(json.dumps(active, ensure_ascii=False), encoding="utf-8")
        try:
            p = subprocess.run(cmd, cwd=ROOT, capture_output=True, timeout=timeout_s + 300, env=clean_env())
            rc, out_b, err_b = p.returncode, p.stdout, p.stderr
        except subprocess.TimeoutExpired as e:
            rc, out_b, err_b = "timeout", e.stdout or b"", (e.stderr or b"") + b"\n[agy-draft] timeout"
    finally:
        active_f.unlink(missing_ok=True)
        tools = read_tools(tool_log)
        if tool_log.is_file():
            shutil.move(str(tool_log), str(CALLS / f"{stem}.tools.jsonl"))
    elapsed = round(time.time() - t0, 1)
    scope = enforce_scope(ROOT, before, set(outs_rel), CALLS / f"{stem}.stray")
    stdout, stderr = out_b.decode("utf-8", "replace"), err_b.decode("utf-8", "replace")
    (CALLS / f"{stem}.stderr.txt").write_text(stderr[-20000:], encoding="utf-8")
    res = parse_result(stdout)
    (CALLS / f"{stem}.response.md").write_text(res.get("response") or stdout, encoding="utf-8")
    outs = []
    for o in outs_rel:
        f = ROOT / o
        now = sha(f.read_bytes()) if f.is_file() else None
        outs.append({"path": o, "exists": now is not None, "changed": now != outs_before[o]})
    pre = [t for t in tools if t.get("phase", "pre") == "pre"]
    post = [t for t in tools if t.get("phase") == "post"]
    pre_ids = {t.get("id") for t in pre if t.get("id")}
    unguarded = [t.get("tool") for t in post if t.get("id") and t.get("id") not in pre_ids]
    problems = []
    if rc != 0:
        problems.append(f"agy 종료 코드 {rc}")
    if res.get("status") not in (None, "SUCCESS"):
        problems.append(f"agy status {res.get('status')}: {str(res.get('error') or '')[:200]}")
    if scope["restored"] or scope["quarantined"]:
        problems.append(f"--out 밖 변경 — 복원 {scope['restored']}, 격리 {scope['quarantined']}")
    if (scope["outputs_touched"] or scope["restored"] or scope["quarantined"]) and not pre:
        problems.append("파일이 바뀌었는데 훅 기록이 없다 — .agents/hooks.json 훅이 돌지 않았다(결과 사용 금지)")
    if unguarded:
        problems.append(f"Pre 훅 판정 없이 실행된 호출 {len(unguarded)}건 — 결과 사용 금지")
    record = {
        "call": stem, "model_requested": model, "started": dt.datetime.fromtimestamp(t0).isoformat(timespec="seconds"),
        "elapsed_s": elapsed, "exit_code": rc, "status": res.get("status"), "usage": res.get("usage"),
        "prompt_sha256": sha(prompt.encode("utf-8")), "inputs": inputs, "outputs": outs, "scope": scope,
        "tools": {"calls": len(pre), "executed": len(post), "unguarded": len(unguarded),
                  "denied": [{"tool": t.get("tool"), "reason": t.get("reason")} for t in pre if t.get("decision") == "deny"],
                  "names": sorted({str(t.get("tool")) for t in pre})},
        "problems": problems, "ok": not problems,
        "next": "사람이 `git diff -- " + " ".join(o["path"] for o in outs if o["changed"]) + "`로 확인한 뒤 정적 검사·실행",
    }
    (CALLS / f"{stem}.json").write_text(json.dumps(record, ensure_ascii=False, indent=1), encoding="utf-8")
    return record


def main() -> int:
    try:
        sys.stdout.reconfigure(encoding="utf-8")
    except Exception:  # noqa: BLE001
        pass
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--out", action="append", default=[])
    ap.add_argument("--task")
    ap.add_argument("--prompt")
    ap.add_argument("--input", action="append", default=[])
    ap.add_argument("--model", default=DEFAULT_MODEL)
    ap.add_argument("--timeout", type=int, default=30, help="분 (기본 30)")
    ap.add_argument("--check-only", action="store_true")
    a = ap.parse_args()
    if not a.out:
        ap.print_usage()
        return 2
    if a.task and a.prompt:
        print("--task와 --prompt는 하나만", file=sys.stderr)
        return 2
    task = None
    if a.task:
        tf = ROOT / a.task
        if guard.read_problem(a.task, ROOT, ROOT) or not tf.is_file():
            print(f"--task 파일을 읽을 수 없다: {a.task}", file=sys.stderr)
            return 2
        task = tf.read_text(encoding="utf-8-sig")
    elif a.prompt:
        task = a.prompt
    out_res, in_res, rels = check(a.out, task, a.input)
    report = {"mode": "check-only" if a.check_only else "run", "outs": out_res, "inputs": in_res}
    rc = 0
    if any(not r["ok"] for r in out_res):
        rc = 3
    elif any(not r["ok"] for r in in_res):
        rc = 4
    if a.check_only or rc:
        report["exit"] = rc
        print(json.dumps(report, ensure_ascii=False, indent=1))
        return rc
    if task is None:
        print("--task 또는 --prompt가 필요하다", file=sys.stderr)
        return 2
    rec = run(a.model, task, rels, a.input, a.timeout)
    print(json.dumps({k: rec[k] for k in ("call", "ok", "status", "elapsed_s", "outputs", "scope", "tools",
                                          "problems", "next")}, ensure_ascii=False, indent=1))
    return 0 if rec["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
