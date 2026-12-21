#!/usr/bin/env python3
"""finish-gaps CLI: init | status | add | add-req | start | verify <id> | verify-all |
block <id> <blocker> | reopen <id> | approve | review-stamp | audit-stamp | progress | report.

Two modes:
  list   (default) the approved gap list is the contract.
  vision the approved requirements ledger (REQ-001...) is the contract; gaps are work
         items under requirements that the agent may add (never remove) until a fresh
         audit of the current code finds nothing left.

Python 3 standard library only. Shared helpers here are imported by gate.py.
"""
from __future__ import annotations

import argparse
import datetime as _dt
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

GAPS_FILE = "GAPS.json"
PROGRESS_FILE = "PROGRESS.md"
STATE_DIR = ".gaps"
VALID_STATUS = ("todo", "in_progress", "passed", "blocked")
VALID_OWNER = ("agent", "human")
HASH_FIELDS = ("id", "title", "acceptance_criteria", "verify_command", "owner")
REQ_HASH_FIELDS = ("id", "area", "title", "description", "acceptance_criteria", "verify_command", "owner")
GAP_ID_RE = r"G-[A-Z]?\d{2,}"
REQ_ID_RE = r"REQ-\d{3,}"
# Paths excluded from the working-tree fingerprint: they change as a side
# effect of verifying, so including them would make every verify "a change".
FINGERPRINT_EXCLUDES = (
    f":(glob){STATE_DIR}/**", f":(glob){GAPS_FILE}", f":(glob){PROGRESS_FILE}",
    ":(glob)**/__pycache__/**", ":(glob)**/*.pyc", ":(glob)**/.pytest_cache/**",
    ":(glob)**/*.xcresult/**", ":(glob)**/DerivedData/**", ":(glob)**/.DS_Store",
)

DEFAULT_CONFIG = {
    "reverify": "changed",          # always | changed | final-only
    "stall_limit": 6,               # no-progress blocks before the gate gives up
    "gate_timeout_sec": 900,        # total gate runtime per stop
    "command_timeout_sec": 600,     # one verify / global check
    "test_globs": [
        "test_*.py", "*_test.py", "tests/*", "*/tests/*", "test/*", "*/test/*",
        "*/__tests__/*", "*.test.*", "*.spec.*", "*Tests.swift", "*Test.swift",
        "*Tests/*", "*_test.go", "*Test.java", "*Test.kt", "spec/*",
    ],
    "skip_guard_exclude": [".gaps/*", ".claude/*", ".agents/*", ".codex/*"],
    "commit_evidence": True,
    "max_audit_rounds": 10,         # vision mode: audits that may find more work before giving up
}

VAGUE_BLOCKERS = (
    "needs more work", "more work needed", "complex", "too complex", "hard",
    "difficult", "not sure", "unclear", "todo", "tbd", "later", "wip",
    "in progress", "blocked", "stuck", "doesn't work", "does not work",
    "not working", "failing", "broken", "need help", "needs investigation",
    "investigate", "n/a", "unknown", "something wrong", "issue",
)
MIN_BLOCKER_LEN = 40

SKIP_PATTERNS = [
    r"XCTSkip", r"\.skip\(", r"@pytest\.mark\.skip", r"pytest\.skip\(",
    r"@unittest\.skip", r"\bxit\(", r"\bxdescribe\(", r"\bxtest\(",
    r"@Disabled\b", r"@Ignore\b", r"\bt\.Skip\(", r"\.only\(",
]


class GapsError(Exception):
    """User-facing error; printed without a traceback."""


# ---------------------------------------------------------------- utilities

def now_iso() -> str:
    return _dt.datetime.now(_dt.timezone.utc).replace(microsecond=0).isoformat()


def run(cmd, cwd, timeout=None, shell=False, env=None):
    """Run a command, return (exit_code, combined_output, timed_out)."""
    try:
        p = subprocess.run(
            cmd, cwd=str(cwd), shell=shell, capture_output=True, text=True,
            timeout=timeout, env=env, errors="replace",
        )
        out = (p.stdout or "") + (("\n" + p.stderr) if p.stderr else "")
        return p.returncode, out, False
    except subprocess.TimeoutExpired as e:
        out = (e.stdout or "") if isinstance(e.stdout, str) else ""
        return 124, out + f"\n[finish-gaps] command timed out after {timeout}s", True
    except FileNotFoundError as e:
        return 127, str(e), False


def git(root, *args, check=False):
    code, out, _ = run(["git", *args], root)
    if check and code != 0:
        raise GapsError(f"git {' '.join(args)} failed: {out.strip()}")
    return code, out.strip()


def require_git(root):
    if shutil.which("git") is None:
        raise GapsError("git is not installed. Install git and retry.")
    code, _ = git(root, "rev-parse", "--is-inside-work-tree")
    if code != 0:
        raise GapsError(f"{root} is not inside a git repository. Run `git init` first.")


def find_root(start=None) -> Path:
    env = os.environ.get("FINISH_GAPS_ROOT")
    if env:
        return Path(env).resolve()
    start = Path(start or os.getcwd()).resolve()
    if shutil.which("git"):
        code, out, _ = run(["git", "rev-parse", "--show-toplevel"], start)
        if code == 0 and out.strip():
            return Path(out.strip().splitlines()[0]).resolve()
    return start


def tool_cmd(root) -> str:
    """How the agent should invoke this CLI from the repo root."""
    here = Path(__file__).resolve()
    try:
        return "python3 " + str(here.relative_to(Path(root).resolve()))
    except ValueError:
        return f"python3 {here}"


def tail(text, n=60) -> str:
    lines = (text or "").rstrip().splitlines()
    return "\n".join(lines[-n:])


# ----------------------------------------------------------- GAPS.json I/O

def gaps_path(root) -> Path:
    return Path(root) / GAPS_FILE


def load(root):
    p = gaps_path(root)
    if not p.exists():
        return None
    try:
        data = json.loads(p.read_text())
    except json.JSONDecodeError as e:
        raise GapsError(f"{GAPS_FILE} is not valid JSON: {e}")
    validate(data)
    return data


def save(root, data):
    p = gaps_path(root)
    tmp = p.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")
    os.replace(tmp, p)


VISION_STALL_LIMIT = 20


def config(data):
    cfg = dict(DEFAULT_CONFIG)
    if is_vision(data):
        # Vision mode exists to stop early hand-backs; only give up after a long no-progress run.
        cfg["stall_limit"] = VISION_STALL_LIMIT
    cfg.update((data or {}).get("config") or {})
    return cfg


def validate(data):
    """Structural validation mirroring schema/gaps.schema.json (stdlib only)."""
    errs = []
    if not isinstance(data, dict):
        raise GapsError(f"{GAPS_FILE} must be a JSON object")
    if data.get("version") != 1:
        errs.append("version must be 1")
    if not isinstance(data.get("gaps"), list):
        errs.append("gaps must be a list")
    seen = set()
    for i, g in enumerate(data.get("gaps") or []):
        where = f"gaps[{i}]"
        if not isinstance(g, dict):
            errs.append(f"{where} must be an object")
            continue
        gid = g.get("id")
        if not isinstance(gid, str) or not re.fullmatch(GAP_ID_RE, gid or ""):
            errs.append(f"{where}.id must look like G-001 or G-R01")
        if gid in seen:
            errs.append(f"duplicate id {gid}")
        seen.add(gid)
        if g.get("owner") not in VALID_OWNER:
            errs.append(f"{gid}: owner must be agent or human")
        if g.get("status") not in VALID_STATUS:
            errs.append(f"{gid}: status must be one of {', '.join(VALID_STATUS)}")
        if not isinstance(g.get("acceptance_criteria"), list):
            errs.append(f"{gid}: acceptance_criteria must be a list")
        if g.get("status") == "blocked" and not g.get("blocker"):
            errs.append(f"{gid}: blocked gaps need a blocker")
    if data.get("mode", "list") not in ("list", "vision"):
        errs.append("mode must be list or vision")
    reqs = data.get("requirements") or []
    if not isinstance(reqs, list):
        errs.append("requirements must be a list")
        reqs = []
    req_ids = set()
    for i, r in enumerate(reqs):
        rid = r.get("id") if isinstance(r, dict) else None
        if not isinstance(rid, str) or not re.fullmatch(REQ_ID_RE, rid or ""):
            errs.append(f"requirements[{i}].id must look like REQ-001")
            continue
        if rid in req_ids:
            errs.append(f"duplicate id {rid}")
        req_ids.add(rid)
        if r.get("owner") not in VALID_OWNER:
            errs.append(f"{rid}: owner must be agent or human")
        if r.get("status") not in VALID_STATUS:
            errs.append(f"{rid}: status must be one of {', '.join(VALID_STATUS)}")
        if not isinstance(r.get("acceptance_criteria"), list):
            errs.append(f"{rid}: acceptance_criteria must be a list")
        if r.get("status") == "blocked" and not r.get("blocker"):
            errs.append(f"{rid}: blocked requirements need a blocker")
    for g in data.get("gaps") or []:
        ref = g.get("requirement") if isinstance(g, dict) else None
        if ref and ref not in req_ids:
            errs.append(f"{g.get('id')}: requirement {ref} does not exist")
    if errs:
        raise GapsError(f"{GAPS_FILE} is invalid:\n  - " + "\n  - ".join(errs))


def is_vision(data):
    return (data or {}).get("mode") == "vision"


def items(data):
    """Requirements and gaps: everything that can be verified."""
    return list(data.get("requirements") or []) + list(data["gaps"])


def get_gap(data, gid):
    for g in items(data):
        if g["id"] == gid:
            return g
    raise GapsError(f"No gap or requirement with id {gid}. Known: {', '.join(g['id'] for g in items(data))}")


get_item = get_gap


def gap_canonical(g):
    return {k: g.get(k) for k in HASH_FIELDS + ("requirement",)}


def canonical(data):
    """What approval locks. List mode: the gaps. Vision mode: the requirements ledger
    and vision sources; gaps are add-only work items protected by the ledger instead."""
    if is_vision(data):
        reqs = sorted(({k: r.get(k) for k in REQ_HASH_FIELDS} for r in data.get("requirements") or []),
                      key=lambda r: r["id"])
        out = {"mode": "vision", "requirements": reqs,
               "vision_sources": list(data.get("vision_sources") or []),
               "global_checks": list(data.get("global_checks") or [])}
    else:
        gaps = sorted(
            ({k: g.get(k) for k in HASH_FIELDS} for g in data["gaps"]),
            key=lambda g: g["id"],
        )
        out = {"gaps": gaps, "global_checks": list(data.get("global_checks") or [])}
    if int(data.get("hash_version") or 1) >= 2:
        # v2 (every approval since vision mode): gate limits, the approval commit used by the
        # test-deletion guard, and the vision documents' content are part of the contract.
        # v1 lists (approved earlier) keep their original hash.
        out["hash_version"] = 2
        out["config"] = data.get("config") or {}
        out["approved_commit"] = data.get("approved_commit")
        if is_vision(data):
            out["vision_digest"] = data.get("vision_digest") or {}
    return out


def vision_digest(root, data):
    """sha256 of each vision source's content, so trimming the vision is detected."""
    out = {}
    for src in data.get("vision_sources") or []:
        p = Path(root) / src
        out[src] = hashlib.sha256(p.read_bytes()).hexdigest() if p.exists() else None
    return out


def ledger_path(root):
    return Path(root) / STATE_DIR / "ledger.json"


def write_ledger(root, data):
    p = ledger_path(root)
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(json.dumps({g["id"]: gap_canonical(g) for g in data["gaps"]}, indent=2,
                            sort_keys=True, ensure_ascii=False) + "\n")


def human_confirmed(root, r):
    """A human requirement counts only with evidence: a passing verify or a `confirm` log."""
    if root is None:
        return False
    ev = read_evidence(root, r["id"])
    return bool(ev) and ev.get("exit_code") == "0"


def progress(data, root=None):
    """Vision completion, computed from requirement statuses (never estimated)."""
    reqs = data.get("requirements") or []
    # A requirement with open work under it is not done, whatever its last verify said.
    busy = {g.get("requirement") for g in data["gaps"]
            if g["owner"] == "agent" and g["status"] in ("todo", "in_progress")}
    done = {r["id"] for r in reqs if r["status"] == "passed" and r["id"] not in busy
            and (r["owner"] == "agent" or human_confirmed(root, r))}
    total = len(reqs)
    passed = len(done)
    agent = [r for r in reqs if r["owner"] == "agent"]
    return {
        "total": total, "passed": passed,
        "pct": round(100.0 * passed / total, 1) if total else 0.0,
        "agent_total": len(agent), "agent_passed": sum(1 for r in agent if r["id"] in done),
        "done": done,
        "human": [r["id"] for r in reqs if r["owner"] == "human" and r["id"] not in done],
        "blocked": [r["id"] for r in reqs if r["status"] == "blocked"],
        "open": [r["id"] for r in agent if r["status"] in ("todo", "in_progress")],
    }


def progress_line(data, root=None):
    p = progress(data, root)
    return (f"Vision: {p['passed']}/{p['total']} requirements verified ({p['pct']}%); "
            f"agent-owned {p['agent_passed']}/{p['agent_total']}")


def compute_hash(data) -> str:
    blob = json.dumps(canonical(data), sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return hashlib.sha256(blob.encode()).hexdigest()


def snapshot_path(root):
    return Path(root) / STATE_DIR / "approved.json"


def sorted_open(data):
    return sorted(
        (g for g in data["gaps"] if g["owner"] == "agent" and g["status"] in ("todo", "in_progress")),
        key=lambda g: (0 if g["status"] == "in_progress" else 1, g.get("priority", 99), g["id"]),
    )


# --------------------------------------------------------------- git state

def head_sha(root):
    code, out = git(root, "rev-parse", "HEAD")
    return out if code == 0 else None


def tree_fingerprint(root) -> str:
    """Hash of the working tree (tracked + untracked, honoring .gitignore),
    excluding finish-gaps bookkeeping files. Uses a throwaway index so the
    user's real index is never touched."""
    root = Path(root)
    code, prefix = git(root, "rev-parse", "--show-prefix")
    prefix = prefix if code == 0 else ""
    fd, idx = tempfile.mkstemp(prefix="finish-gaps-idx-")
    os.close(fd)
    os.unlink(idx)
    env = dict(os.environ, GIT_INDEX_FILE=idx)
    try:
        if head_sha(root):
            run(["git", "read-tree", "HEAD"], root, env=env)
        else:
            run(["git", "read-tree", "--empty"], root, env=env)
        excl = [":(exclude," + e[2:] for e in FINGERPRINT_EXCLUDES]
        run(["git", "add", "-A", "--", ".", *excl], root, env=env)
        # Removing excluded paths keeps the fingerprint stable when they change.
        run(["git", "rm", "-r", "--cached", "-q", "--ignore-unmatch", "--", *FINGERPRINT_EXCLUDES], root, env=env)
        c, tree, _ = run(["git", "write-tree"], root, env=env)
        tree = tree.strip()
        if c != 0:
            raise GapsError(f"could not fingerprint working tree: {tree}")
        if prefix:
            c, sub, _ = run(["git", "rev-parse", f"{tree}:{prefix.rstrip('/')}"], root)
            tree = sub.strip() if c == 0 else tree
        return tree
    finally:
        if os.path.exists(idx):
            os.unlink(idx)


# ---------------------------------------------------------------- progress

def append_progress(root, line):
    p = Path(root) / PROGRESS_FILE
    if not p.exists():
        p.write_text("# Progress\n\nOne line per completed step. Newest last.\n\n")
    with p.open("a") as f:
        f.write(line.rstrip() + "\n")


# ------------------------------------------------------------ verification

def evidence_rel(gid):
    return f"{STATE_DIR}/evidence/{gid}.log"


def project_env(root, extra=None):
    """os.environ plus KEY=VALUE lines from .gaps/env (e.g. SCHEME, SIM_UDID)."""
    env = dict(os.environ)
    p = Path(root) / STATE_DIR / "env"
    if p.exists():
        for line in p.read_text().splitlines():
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                k, _, v = line.partition("=")
                env[k.strip()] = v.strip().strip('"').strip("'")
    env.update(extra or {})
    return env


def run_verify(root, gap, timeout=None):
    """Run a gap's verify_command and write evidence. Returns (ok, output)."""
    root = Path(root)
    cfg_timeout = timeout or DEFAULT_CONFIG["command_timeout_sec"]
    cmd = gap.get("verify_command")
    if not cmd:
        raise GapsError(f"{gap['id']} has no verify_command")
    (root / STATE_DIR / "evidence").mkdir(parents=True, exist_ok=True)
    started = now_iso()
    sha = head_sha(root) or "no-commits"
    tree = tree_fingerprint(root)
    env = project_env(root, {"FINISH_GAPS_GAP_ID": gap["id"],
                             "FINISH_GAPS_EVIDENCE_DIR": str(root / STATE_DIR / "evidence")})
    code, out, timed_out = run(cmd, root, timeout=cfg_timeout, shell=True, env=env)
    log = (
        f"# finish-gaps evidence\n"
        f"gap: {gap['id']}\n"
        f"command: {cmd}\n"
        f"command_sha256: {hashlib.sha256(cmd.encode()).hexdigest()}\n"
        f"commit: {sha}\n"
        f"tree: {tree}\n"
        f"started: {started}\n"
        f"finished: {now_iso()}\n"
        f"exit_code: {code}\n"
        f"timed_out: {str(timed_out).lower()}\n"
        f"--- output ---\n{out}\n"
    )
    (root / evidence_rel(gap["id"])).write_text(log)
    return code == 0, out, {"commit": sha, "tree": tree, "exit_code": code}


def read_evidence(root, gid):
    p = Path(root) / evidence_rel(gid)
    if not p.exists():
        return None
    meta = {}
    text = p.read_text(errors="replace")
    head, _, body = text.partition("--- output ---")
    for line in head.splitlines():
        if ":" in line and not line.startswith("#"):
            k, _, v = line.partition(":")
            meta[k.strip()] = v.strip()
    meta["output"] = body
    return meta


def evidence_is_current(root, gap, tree):
    ev = read_evidence(root, gap["id"])
    if not ev:
        return False
    cmd_hash = hashlib.sha256((gap.get("verify_command") or "").encode()).hexdigest()
    return ev.get("exit_code") == "0" and ev.get("tree") == tree and ev.get("command_sha256") == cmd_hash


def verify_gap(root, data, gid, quiet=False):
    gap = get_gap(data, gid)
    cfg = config(data)
    ok, out, meta = run_verify(root, gap, cfg["command_timeout_sec"])
    if ok:
        gap["status"] = "passed"
        gap["evidence"] = evidence_rel(gid)
        gap["blocker"] = None
        append_progress(root, f"- {now_iso()} {gid} passed at {meta['commit'][:10]} ({gap['title']})")
    else:
        if gap["status"] == "passed":
            gap["status"] = "todo"
        gap["evidence"] = evidence_rel(gid)
    save(root, data)
    if not quiet:
        state = "PASSED" if ok else f"FAILED (exit {meta['exit_code']})"
        print(f"{gid}: {state}. Evidence: {evidence_rel(gid)}")
        if not ok:
            print("--- last 60 lines ---")
            print(tail(out))
    return ok


# ---------------------------------------------------------------- commands

def cmd_init(root, args):
    require_git(root)
    p = gaps_path(root)
    (root / STATE_DIR / "evidence").mkdir(parents=True, exist_ok=True)
    if p.exists() and not args.force:
        print(f"{GAPS_FILE} already exists. Use `add` to add gaps, or --force to overwrite.")
    else:
        data = {
            "version": 1,
            "mode": "vision" if args.vision else "list",
            "project": args.project or root.name,
            "approved": False,
            "approved_hash": None,
            "approved_commit": None,
            "global_checks": [],
            "config": {},
            "gaps": [],
        }
        if args.vision:
            missing = [v for v in args.vision if not (root / v).exists()]
            if missing:
                raise GapsError(f"vision source(s) not found: {', '.join(missing)}")
            data["vision_sources"] = list(args.vision)
            data["requirements"] = []
        if args.preset:
            preset = load_preset(args.preset)
            data["global_checks"] = [c for c in [preset.get("build")] if c]
        if args.from_file:
            src = json.loads(Path(args.from_file).read_text())
            items = src.get("gaps", src) if isinstance(src, dict) else src
            for i, g in enumerate(items, 1):
                data["gaps"].append(new_gap(data, g, i))
        validate(data)
        save(root, data)
        print(f"Created {p}")
    prog = root / PROGRESS_FILE
    if not prog.exists():
        append_progress(root, f"- {now_iso()} initialized finish-gaps")
    data = load(root)
    if is_vision(data):
        print(f"Vision mode. Next: turn {', '.join(data.get('vision_sources') or [])} into requirements with "
              f"`{tool_cmd(root)} add-req ...`, then `{tool_cmd(root)} status -v` and ask the human to approve.")
    else:
        print(f"Next: add gaps with `{tool_cmd(root)} add ...` (or edit {GAPS_FILE} while unapproved), "
              f"then show the table with `{tool_cmd(root)} status` and ask the human to run approve.")


def load_preset(name):
    here = Path(__file__).resolve().parent
    for cand in (here / "presets" / f"{name}.json", here.parent / "presets" / f"{name}.json"):
        if cand.exists():
            return json.loads(cand.read_text())
    raise GapsError(f"Unknown preset {name}")


def next_id(data, review=False):
    nums = []
    for g in data["gaps"]:
        m = re.fullmatch(r"G-(R?)(\d+)", g["id"])
        if m and bool(m.group(1)) == review:
            nums.append(int(m.group(2)))
    n = max(nums, default=0) + 1
    return f"G-R{n:02d}" if review else f"G-{n:03d}"


def new_gap(data, g, priority_default):
    return {
        "id": g.get("id") or next_id(data),
        "title": g["title"],
        "description": g.get("description", ""),
        "acceptance_criteria": list(g.get("acceptance_criteria") or []),
        "verify_command": g.get("verify_command"),
        "owner": g.get("owner", "agent"),
        "priority": int(g.get("priority", priority_default)),
        "status": "todo",
        "blocker": None,
        "evidence": None,
        **({"requirement": g["requirement"]} if g.get("requirement") else {}),
    }


def next_req_id(data):
    nums = [int(r["id"][4:]) for r in data.get("requirements") or []]
    return f"REQ-{max(nums, default=0) + 1:03d}"


def cmd_add_req(root, args):
    data = must_load(root)
    if not is_vision(data):
        raise GapsError("add-req is for vision mode. Start with `init --vision <doc>`.")
    if data.get("approved"):
        raise GapsError("The requirements ledger is approved and locked. New work goes in as gaps "
                        "under an existing requirement (`add --requirement REQ-...`). Changing the "
                        "ledger itself needs the human to re-approve.")
    rid = args.id or next_req_id(data)
    if any(r["id"] == rid for r in data["requirements"]):
        raise GapsError(f"{rid} already exists")
    if args.owner == "agent" and not args.verify:
        raise GapsError("Agent requirements need --verify (a command that exits 0 only when the "
                        "requirement is truly met end to end).")
    if not args.criteria:
        raise GapsError("Give at least one --criteria 'GIVEN ... WHEN ... THEN ...'.")
    data["requirements"].append({
        "id": rid, "area": args.area or "General", "title": args.title,
        "description": args.description or "", "acceptance_criteria": args.criteria,
        "verify_command": args.verify, "owner": args.owner, "status": "todo",
        "blocker": None, "evidence": None,
    })
    save(root, data)
    print(f"Added {rid} [{args.area or 'General'}]: {args.title}")


def cmd_add(root, args):
    data = must_load(root)
    if is_vision(data):
        if not args.requirement:
            raise GapsError("Vision mode: every gap must cite the requirement it serves "
                            "(--requirement REQ-001). See `status -v` for the ledger.")
        if not any(r["id"] == args.requirement for r in data.get("requirements") or []):
            raise GapsError(f"No requirement {args.requirement}.")
    elif args.requirement:
        raise GapsError("--requirement is only for vision mode.")
    gid = args.id or next_id(data, review=args.review)
    if any(g["id"] == gid for g in data["gaps"]):
        raise GapsError(f"{gid} already exists")
    if args.owner == "agent" and not args.verify:
        raise GapsError("Agent gaps need --verify (a command that exits 0 only when the gap is done).")
    if not args.criteria:
        raise GapsError("Give at least one --criteria 'GIVEN ... WHEN ... THEN ...'.")
    gap = new_gap(data, {
        "id": gid, "title": args.title, "description": args.description or "",
        "acceptance_criteria": args.criteria, "verify_command": args.verify,
        "owner": args.owner, "priority": args.priority or len(data["gaps"]) + 1,
        "requirement": args.requirement,
    }, len(data["gaps"]) + 1)
    data["gaps"].append(gap)
    save(root, data)
    print(f"Added {gid}: {args.title}")
    if data.get("approved") and is_vision(data):
        print("Vision mode: the gate enforces this gap now (no re-approval needed). It can be "
              "worked, verified or blocked, but never removed or edited.")
    elif data.get("approved"):
        print("The list was approved earlier, so this addition needs the human to re-approve "
              f"(`{tool_cmd(root)} approve`). Stop and ask them.")


def must_load(root):
    data = load(root)
    if data is None:
        raise GapsError(f"No {GAPS_FILE} in {root}. Run `{tool_cmd(root)} init` first.")
    return data


def cmd_status(root, args):
    data = must_load(root)
    if args.json:
        print(json.dumps(data, indent=2))
        return
    approved = "approved" if data.get("approved") else "NOT approved (planning)"
    if data.get("approved") and data.get("approved_hash") != compute_hash(data):
        approved = "APPROVAL BROKEN (list changed since approval)"
    print(f"{data.get('project')}: {approved}" + (" [vision mode]" if is_vision(data) else ""))
    if is_vision(data):
        print(f"Vision sources: {', '.join(data.get('vision_sources') or [])}")
        print(progress_line(data, root))
        rrows = [("REQ", "AREA", "OWNER", "STATUS", "TITLE", "VERIFY")]
        for r in sorted(data.get("requirements") or [], key=lambda r: (r.get("area", ""), r["id"])):
            rrows.append((r["id"], (r.get("area") or "")[:18], r["owner"], r["status"], r["title"][:50],
                          (r.get("verify_command") or "-")[:50]))
        w = [max(len(x[i]) for x in rrows) for i in range(len(rrows[0]))]
        for x in rrows:
            print("  ".join(c.ljust(v) for c, v in zip(x, w)))
        print()
        if not data["gaps"]:
            print("No gaps yet (work items are added under requirements).")
    rows = [("ID", "PRI", "OWNER", "STATUS", "TITLE", "VERIFY")]
    for g in sorted(data["gaps"], key=lambda g: (g.get("priority", 99), g["id"])):
        rows.append((g["id"], str(g.get("priority", "")), g["owner"], g["status"],
                     g["title"][:50], (g.get("verify_command") or "-")[:60]))
    widths = [max(len(r[i]) for r in rows) for i in range(len(rows[0]))]
    for r in rows:
        print("  ".join(c.ljust(w) for c, w in zip(r, widths)))
    counts = {s: sum(1 for g in data["gaps"] if g["status"] == s) for s in VALID_STATUS}
    print(" | ".join(f"{k}: {v}" for k, v in counts.items()))
    if args.verbose:
        for g in items(data):
            ref = f" (serves {g['requirement']})" if g.get("requirement") else ""
            area = f" [{g['area']}]" if g.get("area") else ""
            print(f"\n{g['id']}{area} {g['title']}{ref}")
            if g.get("description"):
                print(f"  {g['description']}")
            for c in g["acceptance_criteria"]:
                print(f"  - {c}")
            if g.get("blocker"):
                print(f"  BLOCKER: {g['blocker']}")


def cmd_start(root, args):
    data = must_load(root)
    g = get_gap(data, args.id)
    if g["status"] == "passed":
        raise GapsError(f"{args.id} already passed. Use reopen if it regressed.")
    g["status"] = "in_progress"
    save(root, data)
    print(f"{args.id}: in_progress")


def cmd_verify(root, args):
    data = must_load(root)
    ok = verify_gap(root, data, args.id)
    sys.exit(0 if ok else 1)


def cmd_verify_all(root, args):
    data = must_load(root)
    failed = []
    for g in sorted(items(data), key=lambda g: (g.get("priority", 99), g["id"])):
        if g["owner"] != "agent" or not g.get("verify_command") or g["status"] == "blocked":
            continue
        if not verify_gap(root, data, g["id"]):
            failed.append(g["id"])
        data = must_load(root)
    print(f"verify-all: {len(failed)} failed" + (f": {', '.join(failed)}" if failed else ""))
    sys.exit(1 if failed else 0)


def check_blocker(text):
    t = (text or "").strip()
    low = re.sub(r"[^a-z0-9' /]+", " ", t.lower()).strip()
    if len(t) < MIN_BLOCKER_LEN:
        return (f"Blocker is too short ({len(t)} chars, need {MIN_BLOCKER_LEN}+). Say what you tried, "
                "the exact error, and what is needed to unblock.")
    if low in VAGUE_BLOCKERS or any(low == v or low.startswith(v + " ") and len(low) < len(v) + 15 for v in VAGUE_BLOCKERS):
        return "Blocker is too vague. Say what you tried, the exact error, and what is needed to unblock."
    words = len(low.split())
    # A real blocker names something concrete: a quoted error, a number or exit code,
    # a path, a file or host name, a command flag, or an UPPER_CASE setting. Vague
    # words ("failing", "issue") are fine next to such evidence and fatal without it.
    concrete = re.search(r"`[^`]+`|(^|[\s(:])'[^']{3,}'|\"[^\"]{3,}\"|\d|/|\w\.\w|(^|\s)--?\w|\b[A-Z][A-Z0-9]*_[A-Z0-9_]+\b", t)
    if words < 8 or not concrete:
        return ("Blocker is too vague. Include the evidence: the exact error text or exit code, the "
                "command or file involved, and what is needed to unblock.")
    return None


def cmd_block(root, args):
    data = must_load(root)
    g = get_gap(data, args.id)
    problem = check_blocker(args.blocker)
    if problem:
        raise GapsError(problem)
    g["status"] = "blocked"
    g["blocker"] = args.blocker.strip()
    save(root, data)
    append_progress(root, f"- {now_iso()} {args.id} BLOCKED: {g['blocker']}")
    print(f"{args.id}: blocked. Move on to the next open gap.")


def cmd_confirm(root, args):
    """Human marks a human-owned item done (e.g. store listing live). Human checkpoint."""
    data = must_load(root)
    g = get_gap(data, args.id)
    if g["owner"] != "human":
        raise GapsError(f"{args.id} is agent-owned; it can only pass through `verify`.")
    if not args.yes:
        if not sys.stdin.isatty():
            raise GapsError("confirm is the human's checkpoint. Run it in a terminal, or pass --yes only "
                            "if the human explicitly told you to confirm this item.")
        if input(f"Confirm {args.id} '{g['title']}' is done? [y/N] ").strip().lower() not in ("y", "yes"):
            print("Not confirmed.")
            return
    (Path(root) / STATE_DIR / "evidence").mkdir(parents=True, exist_ok=True)
    (Path(root) / evidence_rel(args.id)).write_text(
        f"# finish-gaps evidence\ngap: {args.id}\ncommand: (human confirmation)\n"
        f"commit: {head_sha(root) or 'none'}\nfinished: {now_iso()}\nexit_code: 0\n"
        f"confirmed_by: human\n--- output ---\n{args.note or ''}\n")
    g["status"] = "passed"
    g["evidence"] = evidence_rel(args.id)
    save(root, data)
    append_progress(root, f"- {now_iso()} {args.id} confirmed by the human" + (f": {args.note}" if args.note else ""))
    print(f"{args.id}: confirmed")


def cmd_reopen(root, args):
    data = must_load(root)
    g = get_gap(data, args.id)
    g["status"] = "todo"
    g["blocker"] = None
    save(root, data)
    append_progress(root, f"- {now_iso()} {args.id} reopened" + (f": {args.reason}" if args.reason else ""))
    print(f"{args.id}: todo")


def cmd_approve(root, args):
    require_git(root)
    data = must_load(root)
    problems = []
    for g in items(data):
        if not g["acceptance_criteria"]:
            problems.append(f"{g['id']} has no acceptance criteria")
        if g["owner"] == "agent" and not g.get("verify_command"):
            problems.append(f"{g['id']} is owned by the agent but has no verify_command")
    if is_vision(data):
        if not data.get("requirements"):
            problems.append("there are no requirements in the ledger")
        if len([r for r in data.get("requirements") or [] if r["owner"] == "agent"]) == 0:
            problems.append("no requirement is owned by the agent")
    elif not data["gaps"]:
        problems.append("there are no gaps")
    if problems:
        raise GapsError("Cannot approve:\n  - " + "\n  - ".join(problems))
    cmd_status(root, argparse.Namespace(json=False, verbose=True))
    if not args.yes:
        if not sys.stdin.isatty():
            raise GapsError("approve is the human's checkpoint. Run it in a terminal, or pass --yes "
                            "only if the human explicitly told you to approve.")
        what = ("requirements ledger? It defines 100%. The agent will not be able to stop until "
                "every agent requirement is verified and a fresh audit finds nothing left"
                if is_vision(data) else
                "gap list? The agent will not be able to stop until every agent gap passes or is blocked")
        ans = input(f"\nApprove this {what}. [y/N] ")
        if ans.strip().lower() not in ("y", "yes"):
            print("Not approved.")
            return
    data["approved"] = True
    data["approved_commit"] = head_sha(root)
    data["approved_at"] = now_iso()
    data["hash_version"] = 2
    if is_vision(data):
        data["vision_digest"] = vision_digest(root, data)
    data["approved_hash"] = compute_hash(data)
    save(root, data)
    snap = snapshot_path(root)
    snap.parent.mkdir(parents=True, exist_ok=True)
    snap.write_text(json.dumps(canonical(data), indent=2, ensure_ascii=False) + "\n")
    write_ledger(root, data)
    append_progress(root, f"- {now_iso()} gap list approved at {(data['approved_commit'] or 'no-commit')[:10]} "
                          f"hash {data['approved_hash'][:12]}")
    print(f"Approved. Hash {data['approved_hash'][:12]}. The Stop gate is now active.")
    if is_vision(data):
        print(progress_line(data, root))


def review_path(root):
    return Path(root) / STATE_DIR / "review.md"


def audit_path(root):
    return Path(root) / STATE_DIR / "audit.md"


def stamp(root, kind):
    return f"<!-- finish-gaps-{kind} head={head_sha(root) or 'none'} tree={tree_fingerprint(root)} -->"


def cmd_review_stamp(root, args):
    """Print the header the reviewer must put on line 1 of .gaps/review.md."""
    print(stamp(root, "review"))


def cmd_audit_stamp(root, args):
    """Print the header the vision auditor must put on line 1 of .gaps/audit.md."""
    print(stamp(root, "audit"))


def stamp_tree(text, kind):
    """Tree from the stamp, which must be line 1 exactly."""
    first = text.splitlines()[0] if text else ""
    m = re.fullmatch(rf"<!-- finish-gaps-{kind} head=(\S+) tree=([0-9a-f]+) -->", first.strip())
    return m.group(2) if m else None


def _stamped_current(path, kind, root):
    if not path.exists():
        return False, ""
    text = path.read_text(errors="replace")
    tree = stamp_tree(text, kind)
    return tree is not None and tree == tree_fingerprint(root), text


def parse_verdict(text):
    """Exactly one `Verdict:` line whose value is exactly CLEAN or GAPS FOUND; else INVALID."""
    vals = [m.group(1).strip() for m in re.finditer(r"^\s*Verdict:\s*(.*?)\s*$", text, re.M | re.I)]
    if len(vals) != 1:
        return "INVALID" if vals else None
    v = vals[0].upper().replace("_", " ").strip("*` ")
    return {"CLEAN": "CLEAN", "GAPS FOUND": "GAPS"}.get(v, "INVALID")


def review_is_current(root):
    return _stamped_current(review_path(root), "review", root)[0]


def audit_status(root):
    """(current_for_this_tree, verdict) where verdict is CLEAN, GAPS or None."""
    current, text = _stamped_current(audit_path(root), "audit", root)
    return current, parse_verdict(text)


def cmd_progress(root, args):
    data = must_load(root)
    if not is_vision(data):
        agent = [g for g in data["gaps"] if g["owner"] == "agent"]
        done = sum(1 for g in agent if g["status"] == "passed")
        print(f"List mode: {done}/{len(agent)} agent gaps passed.")
        return
    p = progress(data, root)
    print(progress_line(data, root))
    areas = {}
    for r in data.get("requirements") or []:
        a = areas.setdefault(r.get("area") or "General", [0, 0])
        a[1] += 1
        a[0] += r["id"] in p["done"]
    for a, (d, t) in sorted(areas.items()):
        print(f"  {a:<24} {d}/{t}  {round(100.0 * d / t)}%")
    if p["open"]:
        print(f"Open (agent): {', '.join(p['open'])}")
    if p["blocked"]:
        print(f"Blocked: {', '.join(p['blocked'])}")
    if p["human"]:
        print(f"Owned by the human: {', '.join(p['human'])}")
    current, verdict = audit_status(root)
    print(f"Audit: {'current' if current else 'stale or missing'}" + (f", verdict {verdict}" if verdict else ""))


def human_next_step(g):
    if g["owner"] == "human":
        return g.get("blocker") or (g.get("description") or "").strip() or "; ".join(g["acceptance_criteria"])
    return g.get("blocker") or "-"


def cmd_report(root, args):
    data = must_load(root)
    lines = [f"# finish-gaps report: {data.get('project')}", "",
             f"Generated {now_iso()} at commit `{(head_sha(root) or 'none')[:10]}`.", ""]
    if is_vision(data):
        p = progress(data, root)
        current, verdict = audit_status(root)
        done = (data.get("approved") and p["agent_passed"] == p["agent_total"] and not p["blocked"]
                and current and verdict == "CLEAN")
        lines += [f"## Vision completion: {p['passed']}/{p['total']} requirements verified ({p['pct']}%)", ""]
        if done and not p["human"]:
            lines.append("**Complete: every requirement is verified and the latest audit of this code is CLEAN.**")
        elif done:
            lines.append(f"**Everything the agent can do is verified and the audit is CLEAN. "
                         f"{len(p['human'])} requirement(s) need you (below).**")
        else:
            why = []
            if p["open"]:
                why.append(f"{len(p['open'])} agent requirement(s) not verified ({', '.join(p['open'][:10])})")
            if p["blocked"]:
                why.append(f"{len(p['blocked'])} blocked ({', '.join(p['blocked'][:10])})")
            if not (current and verdict == "CLEAN"):
                why.append("no CLEAN audit for the current code")
            lines.append("**NOT complete: " + "; ".join(why) + ".**")
        lines += ["", "| REQ | Area | Title | Owner | Status | Verify command | Evidence (last 3 lines) |",
                  "|---|---|---|---|---|---|---|"]
        for r in sorted(data.get("requirements") or [], key=lambda r: (r.get("area", ""), r["id"])):
            ev = read_evidence(root, r["id"]) or {}
            ev_tail = tail(ev.get("output", ""), 3).replace("|", "\\|").replace("\n", "<br>") or "-"
            cmd = (r.get("verify_command") or "-").replace("|", "\\|")
            lines.append(f"| {r['id']} | {r.get('area', '')} | {r['title']} | {r['owner']} | {r['status']} | "
                         f"`{cmd}` | {ev_tail} |")
        lines += ["", "## Work items (gaps)", ""]
    lines += ["| ID | Title | Owner | Status | Verify command | Evidence (last 5 lines) | Commit |",
              "|---|---|---|---|---|---|---|"]
    for g in sorted(data["gaps"], key=lambda g: (g.get("priority", 99), g["id"])):
        ev = read_evidence(root, g["id"]) or {}
        ev_tail = tail(ev.get("output", ""), 5).replace("|", "\\|").replace("\n", "<br>") or "-"
        cmd = (g.get("verify_command") or "-").replace("|", "\\|")
        lines.append(f"| {g['id']} | {g['title']} | {g['owner']} | {g['status']} | `{cmd}` | {ev_tail} | "
                     f"{(ev.get('commit') or '-')[:10]} |")
    agent_gaps = [g for g in data["gaps"] if g["owner"] == "agent"]
    not_passed = [g for g in agent_gaps if g["status"] != "passed"]
    lines.append("")
    if not data.get("approved"):
        lines.append("**Status: gap list not approved yet.**")
    elif not not_passed:
        lines.append(f"**All {len(agent_gaps)} agent gaps passed.**")
    else:
        lines.append(f"**NOT complete: {len(not_passed)} of {len(agent_gaps)} agent gaps are not passed "
                     f"({', '.join(g['id'] + '=' + g['status'] for g in not_passed)}).**")
    human = [g for g in items(data) if g["owner"] == "human" or g["status"] == "blocked"]
    lines += ["", "## Human actions required", ""]
    if human:
        for g in human:
            lines.append(f"- **{g['id']} {g['title']}** ({g['owner']}, {g['status']}): {human_next_step(g)}")
    else:
        lines.append("- None.")
    lines += ["", "## Review", ""]
    if is_vision(data):
        current, verdict = audit_status(root)
        lines.append(f"- `.gaps/audit.md` is {'current' if current else 'missing or stale'} for this code"
                     + (f", verdict **{verdict}**." if verdict else "."))
    else:
        lines.append(f"- `.gaps/review.md` {'is current for this tree' if review_is_current(root) else 'is missing or stale'}.")
    if (Path(root) / STATE_DIR / "PAUSE").exists() or "PAUSED:" in (
            (Path(root) / PROGRESS_FILE).read_text(errors="replace") if (Path(root) / PROGRESS_FILE).exists() else ""):
        lines += ["", "## Gate pauses", "",
                  "- **The Stop gate was paused at least once** (`.gaps/PAUSE`; see PAUSED lines in "
                  "PROGRESS.md). Make sure a human did that."]
    out = "\n".join(lines) + "\n"
    if args.output:
        Path(root, args.output).write_text(out)
    print(out)


# -------------------------------------------------------------------- main

def build_parser():
    p = argparse.ArgumentParser(prog="gaps.py", description=__doc__.splitlines()[0])
    p.add_argument("--root", help="repo root (default: git toplevel or $FINISH_GAPS_ROOT)")
    sub = p.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("init"); s.add_argument("--project"); s.add_argument("--preset")
    s.add_argument("--vision", action="append", help="vision/spec doc (repeatable): enables vision mode")
    s.add_argument("--from", dest="from_file"); s.add_argument("--force", action="store_true")
    s = sub.add_parser("add"); s.add_argument("--id"); s.add_argument("--title", required=True)
    s.add_argument("--description"); s.add_argument("--criteria", action="append")
    s.add_argument("--verify"); s.add_argument("--owner", choices=VALID_OWNER, default="agent")
    s.add_argument("--priority", type=int); s.add_argument("--review", action="store_true",
                                                         help="number as a review finding (G-R01...)")
    s.add_argument("--requirement", help="vision mode: the REQ this gap serves")
    s = sub.add_parser("add-req"); s.add_argument("--id"); s.add_argument("--title", required=True)
    s.add_argument("--area"); s.add_argument("--description"); s.add_argument("--criteria", action="append")
    s.add_argument("--verify"); s.add_argument("--owner", choices=VALID_OWNER, default="agent")
    s = sub.add_parser("status"); s.add_argument("--json", action="store_true"); s.add_argument("-v", "--verbose", action="store_true")
    s = sub.add_parser("start"); s.add_argument("id")
    s = sub.add_parser("verify"); s.add_argument("id")
    sub.add_parser("verify-all")
    s = sub.add_parser("block"); s.add_argument("id"); s.add_argument("blocker")
    s = sub.add_parser("reopen"); s.add_argument("id"); s.add_argument("--reason")
    s = sub.add_parser("confirm"); s.add_argument("id"); s.add_argument("--note"); s.add_argument("--yes", action="store_true")
    s = sub.add_parser("approve"); s.add_argument("--yes", action="store_true")
    sub.add_parser("review-stamp")
    sub.add_parser("audit-stamp")
    sub.add_parser("progress")
    s = sub.add_parser("report"); s.add_argument("--output")
    return p


def main(argv=None):
    args = build_parser().parse_args(argv)
    root = Path(args.root).resolve() if args.root else find_root()
    handlers = {
        "init": cmd_init, "add": cmd_add, "status": cmd_status, "start": cmd_start,
        "verify": cmd_verify, "verify-all": cmd_verify_all, "block": cmd_block,
        "reopen": cmd_reopen, "approve": cmd_approve, "review-stamp": cmd_review_stamp,
        "add-req": cmd_add_req, "confirm": cmd_confirm, "audit-stamp": cmd_audit_stamp, "progress": cmd_progress,
        "report": cmd_report,
    }
    try:
        handlers[args.cmd](root, args)
    except GapsError as e:
        print(f"finish-gaps: {e}", file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    if sys.version_info < (3, 8):
        sys.stderr.write("finish-gaps needs Python 3.8+\n")
        sys.exit(2)
    main()
