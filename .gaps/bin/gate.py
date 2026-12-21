#!/usr/bin/env python3
"""finish-gaps Stop gate. Tool-agnostic.

Reads the hook's stdin JSON (optional), decides whether the agent may end its
turn, and prints a decision object on stdout:

    {"decision": "allow" | "block", "reason": "...", "code": "...", "message": "..."}

Adapters (adapters/claude, adapters/codex) translate this into each tool's
hook protocol. Exit code is always 0 unless the gate itself crashed.
"""
from __future__ import annotations

import fnmatch
import json
import os
import re
import sys
import time
import traceback
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gaps as G  # noqa: E402

STATE_FILE = "state.json"


# ------------------------------------------------------------------ state

def state_path(root):
    return Path(root) / G.STATE_DIR / STATE_FILE


def load_state(root):
    try:
        return json.loads(state_path(root).read_text())
    except (FileNotFoundError, json.JSONDecodeError):
        return {}


def save_state(root, st):
    p = state_path(root)
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(json.dumps(st, indent=2) + "\n")


def allow(code, message=""):
    return {"decision": "allow", "code": code, "reason": "", "message": message}


def block(code, reason):
    return {"decision": "block", "code": code, "reason": reason.rstrip() + "\n", "message": ""}


class Deadline:
    def __init__(self, seconds):
        self.seconds = seconds
        self.end = time.monotonic() + seconds

    def remaining(self):
        return self.end - time.monotonic()


class GateTimeout(Exception):
    pass


def timed_cmd_timeout(deadline, cfg):
    rem = deadline.remaining()
    if rem <= 1:
        raise GateTimeout()
    return max(1, int(min(cfg["command_timeout_sec"], rem)))


# ------------------------------------------------------------- integrity

def integrity(root, data):
    """Return (problem_text | None, unapproved_ids)."""
    current = G.compute_hash(data)
    if current == data.get("approved_hash"):
        return None, set()
    snap_p = G.snapshot_path(root)
    cur = G.canonical(data)
    if snap_p.exists():
        try:
            snap = json.loads(snap_p.read_text())
        except json.JSONDecodeError:
            snap = None
        if snap is not None and G.hashlib.sha256(
                json.dumps(snap, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()
        ).hexdigest() == data.get("approved_hash"):
            if "gaps" not in snap:
                return "approval snapshot is not a gap list (mode changed?)", set()
            cur_by_id = {g["id"]: g for g in cur["gaps"]}
            changed, removed = [], []
            for g in snap["gaps"]:
                if g["id"] not in cur_by_id:
                    removed.append(g["id"])
                elif cur_by_id[g["id"]] != g:
                    fields = [k for k in G.HASH_FIELDS if cur_by_id[g["id"]].get(k) != g.get(k)]
                    changed.append(f"{g['id']} ({', '.join(fields)})")
            globals_changed = (snap.get("global_checks") != cur["global_checks"]
                               or snap.get("config") != cur.get("config"))
            if not changed and not removed and not globals_changed:
                added = {g["id"] for g in cur["gaps"]} - {g["id"] for g in snap["gaps"]}
                return None, added
            detail = []
            if removed:
                detail.append("removed: " + ", ".join(removed))
            if changed:
                detail.append("changed: " + ", ".join(changed))
            if globals_changed:
                detail.append("global_checks or config changed")
            return "; ".join(detail), set()
    return "approved_hash does not match the gap list", set()


def vision_integrity(root, data):
    """Vision mode: the requirements ledger is locked by hash; gaps are add-only.
    Returns a problem string or None. Records newly added gaps in the ledger."""
    if G.compute_hash(data) != data.get("approved_hash"):
        detail = "approved_hash does not match the requirements ledger"
        try:
            snap = json.loads(G.snapshot_path(root).read_text())
            cur = {r["id"]: r for r in G.canonical(data)["requirements"]}
            removed = [r["id"] for r in snap.get("requirements", []) if r["id"] not in cur]
            changed = [f"{r['id']} ({', '.join(k for k in G.REQ_HASH_FIELDS if cur[r['id']].get(k) != r.get(k))})"
                       for r in snap.get("requirements", []) if r["id"] in cur and cur[r["id"]] != r]
            added = sorted(set(cur) - {r["id"] for r in snap.get("requirements", [])})
            parts = ([f"removed: {', '.join(removed)}"] if removed else []) + \
                    ([f"changed: {', '.join(changed)}"] if changed else []) + \
                    ([f"added without approval: {', '.join(added)}"] if added else [])
            if snap.get("vision_sources") != data.get("vision_sources"):
                parts.append("vision_sources changed")
            if snap.get("global_checks") != list(data.get("global_checks") or []):
                parts.append("global_checks changed")
            if snap.get("config") != (data.get("config") or None):
                parts.append("config changed")
            detail = "; ".join(parts) or detail
        except (OSError, ValueError, KeyError):
            pass
        return (f"The approved requirements ledger changed ({detail}). Restore it "
                f"(`git diff {G.GAPS_FILE}`), keeping status fields. The ledger defines 100%: never "
                "remove, weaken or reassign requirements. If one is genuinely wrong, stop and ask the human "
                "to re-approve.")
    if int(data.get("hash_version") or 1) >= 2:
        now = G.vision_digest(root, data)
        changed_docs = [src for src, h in (data.get("vision_digest") or {}).items() if now.get(src) != h]
        if changed_docs:
            return (f"Vision source(s) changed since approval: {', '.join(changed_docs)}. The vision is the "
                    f"contract: restore them (`git checkout {data.get('approved_commit', '')[:10]} -- "
                    f"{' '.join(changed_docs)}`). If the vision really changed, the human re-approves.")
    lp = G.ledger_path(root)
    try:
        ledger = json.loads(lp.read_text())
    except (OSError, ValueError):
        return ("The gap ledger .gaps/ledger.json is missing or unreadable. Restore it "
                "(`git checkout .gaps/ledger.json`); gaps are add-only and the ledger is how that is checked.")
    cur = {g["id"]: G.gap_canonical(g) for g in data["gaps"]}
    removed = [gid for gid in ledger if gid not in cur]
    changed = [f"{gid} ({', '.join(k for k in cur[gid] if cur[gid].get(k) != ledger[gid].get(k))})"
               for gid in ledger if gid in cur and cur[gid] != ledger[gid]]
    orphans = [gid for gid, g in cur.items() if gid not in ledger and not g.get("requirement")]
    if removed or changed or orphans:
        parts = ([f"removed: {', '.join(removed)}"] if removed else []) + \
                ([f"changed: {', '.join(changed)}"] if changed else []) + \
                ([f"no requirement: {', '.join(orphans)}"] if orphans else [])
        return (f"Gaps are add-only in vision mode ({'; '.join(parts)}). Restore removed or edited gaps "
                "(`git diff GAPS.json`). If a gap is wrong, block it with evidence or add a corrected "
                "gap; every gap must cite --requirement REQ-...")
    if set(cur) - set(ledger):
        G.write_ledger(root, data)
    return None


# ------------------------------------------------------ test-deletion guard

def is_test_path(path, globs):
    name = path.rsplit("/", 1)[-1]
    return any(fnmatch.fnmatch(path, g) or fnmatch.fnmatch(name, g) for g in globs)


def excluded(path, globs):
    return any(fnmatch.fnmatch(path, g) for g in globs)


def test_guard(root, data, cfg):
    base = data.get("approved_commit")
    if not base:
        return None
    globs, excl = cfg["test_globs"], cfg["skip_guard_exclude"]
    # Deleted test files, plus renames that move a test file out of the test globs.
    code, out = G.git(root, "diff", "--name-status", "-M", "--diff-filter=DR", "--relative", base, "--", ".")
    deleted = []
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) < 2 or not is_test_path(parts[1], globs) or excluded(parts[1], excl):
            continue
        if parts[0] == "D":
            deleted.append(parts[1])
        elif parts[0].startswith("R") and len(parts) == 3 and not is_test_path(parts[2], globs):
            deleted.append(f"{parts[1]} (moved to {parts[2]}, outside the test globs)")
    skip_re = re.compile("|".join(G.SKIP_PATTERNS))
    skipped = []
    code, diff = G.git(root, "diff", "-U0", "--relative", "--no-color", base, "--", ".")
    current = None
    for line in diff.splitlines():
        if line.startswith("+++ "):
            current = line[6:] if line.startswith("+++ b/") else None
        elif line.startswith("+") and current and is_test_path(current, globs) and not excluded(current, excl):
            if skip_re.search(line):
                skipped.append(f"{current}: {line[1:].strip()[:120]}")
    code, untracked = G.git(root, "ls-files", "--others", "--exclude-standard")
    for p in untracked.splitlines():
        if p and is_test_path(p, globs) and not excluded(p, excl):
            try:
                for ln in (Path(root) / p).read_text(errors="replace").splitlines():
                    if skip_re.search(ln):
                        skipped.append(f"{p}: {ln.strip()[:120]}")
            except (OSError, UnicodeDecodeError):
                pass
    if not deleted and not skipped:
        return None
    msg = [f"Tests were deleted or disabled since the gap list was approved (commit {base[:10]})."]
    if deleted:
        msg.append("Deleted test files:\n" + "\n".join(f"  - {p}" for p in deleted))
    if skipped:
        msg.append("Added skips:\n" + "\n".join(f"  - {s}" for s in skipped[:30]))
    msg.append(f"Restore them (e.g. `git checkout {base[:10]} -- <file>`) and remove the skips. "
               "Fix the code, not the tests. If a test is genuinely wrong, stop and ask the human.")
    return "\n".join(msg)


# --------------------------------------------------------------- re-verify

def reverify(root, data, cfg, deadline, tree, gaps_to_check):
    failures = []
    for g in gaps_to_check:
        if cfg["reverify"] != "always" and G.evidence_is_current(root, g, tree):
            continue
        ok, out, _ = G.run_verify(root, g, timed_cmd_timeout(deadline, cfg))
        g["evidence"] = G.evidence_rel(g["id"])
        if not ok and deadline.remaining() <= 1:
            raise GateTimeout()          # killed by the gate deadline, not a real failure
        if not ok:
            g["status"] = "todo"
            G.append_progress(root, f"- {G.now_iso()} {g['id']} REGRESSED on re-verify; flipped to todo")
            failures.append((g, out))
    G.save(root, data)
    if not failures:
        return None
    cli = G.tool_cmd(root)
    parts = ["A gap marked passed failed when the gate re-ran it, so it was flipped back to todo."]
    for g, out in failures:
        parts.append(f"\n{g['id']} {g['title']}\n$ {g['verify_command']}\n--- last 60 lines ---\n{G.tail(out)}")
    parts.append(f"\nFix the regression, then run `{cli} verify {failures[0][0]['id']}`.")
    return "\n".join(parts)


def run_global_checks(root, data, cfg, deadline, tree, st):
    checks = data.get("global_checks") or []
    if not checks or st.get("global_ok_tree") == tree:
        return None
    for cmd in checks:
        code, out, _ = G.run(cmd, root, timeout=timed_cmd_timeout(deadline, cfg), shell=True,
                              env=G.project_env(root))
        if code != 0 and deadline.remaining() <= 1:
            raise GateTimeout()
        if code != 0:
            st.pop("global_ok_tree", None)
            return (f"Global check failed (exit {code}):\n$ {cmd}\n--- last 60 lines ---\n{G.tail(out)}\n\n"
                    "Fix the build/check before anything else, then try again.")
    st["global_ok_tree"] = tree
    return None


# ------------------------------------------------------------------ decide

def open_work_reason(root, g, remaining, data=None):
    cli = G.tool_cmd(root)
    crit = "\n".join(f"  - {c}" for c in g["acceptance_criteria"])
    others = ", ".join(x["id"] for x in remaining[1:6])
    vision = ""
    if data is not None and G.is_vision(data):
        vision = G.progress_line(data, root) + "\n"
        if g.get("requirement"):
            vision += f"This gap serves {g['requirement']}.\n"
    return (
        vision +
        f"{len(remaining)} agent gap(s) still open. Next: {g['id']} {g['title']} (priority {g.get('priority')}, "
        f"status {g['status']}).\nAcceptance criteria:\n{crit}\nVerify: {g.get('verify_command')}\n"
        + (f"Also open: {others}\n" if others else "")
        + f"\nDo not stop. Write a failing test for this gap, implement, run `{cli} verify {g['id']}`, commit "
          f"as \"{g['id']}: {g['title']}\". If genuinely stuck after two attempts: "
          f"`{cli} block {g['id']} \"<what you tried, exact error, what is needed>\"`."
    )


def _decide(root, hook, st, deadline):
    if (Path(root) / G.STATE_DIR / "PAUSE").exists():
        # Allowed, but never silently: PAUSE is not gitignored (it shows in `git status`), every
        # paused stop is written to PROGRESS.md, and `report` flags it. The human pauses; an agent
        # that pauses itself is caught in review.
        G.append_progress(root, f"- {G.now_iso()} PAUSED: a stop was allowed because .gaps/PAUSE exists")
        return allow("paused", "finish-gaps is paused (.gaps/PAUSE exists). This stop was logged to "
                               "PROGRESS.md. If you (the agent) created that file, delete it and continue.")
    if os.environ.get("FINISH_GAPS_OFF") == "1":
        return allow("off", "finish-gaps is off (FINISH_GAPS_OFF=1).")
    approval_removed = (
        "An approved gap list or ledger exists (.gaps/approved.json) but {what}. Restore it "
        f"(`git checkout {G.GAPS_FILE}` or `git log -- {G.GAPS_FILE}`). Only the human may end an "
        "approved run.")
    if not G.gaps_path(root).exists():
        if G.snapshot_path(root).exists():
            return block("approval-removed", approval_removed.format(what=f"{G.GAPS_FILE} is missing"))
        return allow("no-gaps")
    try:
        data = G.load(root)
    except G.GapsError as e:
        return block("invalid", f"{e}\nRepair {G.GAPS_FILE} (`git diff {G.GAPS_FILE}` shows what changed).")
    if not data.get("approved"):
        if G.snapshot_path(root).exists():
            return block("approval-removed", approval_removed.format(what="GAPS.json says not approved"))
        return allow("unapproved")   # planning: silent, the gate is inactive
    cfg = G.config(data)
    cli = G.tool_cmd(root)

    try:
        snap_mode = json.loads(G.snapshot_path(root).read_text()).get("mode", "list")
    except (OSError, ValueError, AttributeError):
        snap_mode = None
    if snap_mode is not None and snap_mode != data.get("mode", "list"):
        return block("integrity", f"mode changed from {snap_mode} to {data.get('mode', 'list')} after "
                                  "approval. Restore it; only the human may re-approve a different mode.")

    bad = [(g["id"], G.check_blocker(g.get("blocker"))) for g in G.items(data)
           if g["owner"] == "agent" and g["status"] == "blocked"]
    bad = [(i, why) for i, why in bad if why]
    if bad:
        return block("bad-blocker",
                     "Blocked items must carry concrete evidence, set with `gaps.py block`:\n" +
                     "\n".join(f"  - {i}: {why}" for i, why in bad) +
                     f"\nEither work them, or `{cli} block <id> \"<exact error; command; what the human must do>\"`.")

    if G.is_vision(data):
        problem = vision_integrity(root, data)
        if problem:
            return block("integrity", problem)
        guard = test_guard(root, data, cfg)
        if guard:
            return block("tests-removed", guard)
        return decide_vision(root, data, cfg, st, deadline)

    problem, unapproved = integrity(root, data)
    if problem:
        return block("integrity",
                     f"Gap list changed after approval ({problem}). Restore it with "
                     f"`git diff {G.GAPS_FILE}` / `git checkout {G.GAPS_FILE}` (keep status fields), "
                     "or stop and ask the human to re-approve. Never weaken criteria, delete gaps, "
                     "or reassign agent gaps to human.")

    guard = test_guard(root, data, cfg)
    if guard:
        return block("tests-removed", guard)

    tree = G.tree_fingerprint(root)
    gated = [g for g in data["gaps"] if g["id"] not in unapproved]
    agent = [g for g in gated if g["owner"] == "agent"]

    if cfg["reverify"] in ("changed", "always"):
        r = reverify(root, data, cfg, deadline, tree, [g for g in agent if g["status"] == "passed"])
        if r:
            return block("regressed", r)

    r = run_global_checks(root, data, cfg, deadline, tree, st)
    if r:
        return block("global-check", r)

    remaining = G.sorted_open({"gaps": agent})
    if remaining:
        return block("open-work", open_work_reason(root, remaining[0], remaining))

    if cfg["reverify"] == "final-only":
        r = reverify(root, data, cfg, deadline, tree, [g for g in agent if g["status"] == "passed"])
        if r:
            return block("regressed", r)

    notes = []
    if not G.review_is_current(root):
        if st.get("review_block_tree") != tree:
            st["review_block_tree"] = tree
            return block("review",
                         "All agent gaps are passed or blocked. Run the gap-reviewer now with fresh context "
                         "(Claude: the gap-reviewer subagent; Codex: see .gaps/bin/adapters/codex/reviewer-prompt.md). "
                         f"It must start .gaps/review.md with the line printed by `{cli} review-stamp`. "
                         f"Real findings: `{cli} reopen <id>` for an unmet existing criterion, or "
                         f"`{cli} add --review ...` for a new gap (needs human re-approval).")
        notes.append("WARNING: the independent review was requested but not written; the work is unreviewed.")
    if unapproved:
        notes.append(f"New gaps await human approval: {', '.join(sorted(unapproved))}. "
                     f"Human: review them and run `{cli} approve`.")
    blocked = [g["id"] for g in agent if g["status"] == "blocked"]
    if blocked:
        notes.append(f"Blocked gaps need the human: {', '.join(blocked)}.")
    notes.append(f"Produce the final report now: `{cli} report`.")
    return allow("complete", " ".join(notes))


def archive_audit(root, data):
    """Keep every audit that found work in .gaps/audits/ (committed). The number of those since
    approval is the audit-round count, so the cap needs real audits, not just code churn."""
    p = G.audit_path(root)
    arch = Path(root) / G.STATE_DIR / "audits"
    prefix = (data.get("approved_hash") or "none")[:8]
    if p.exists():
        text = p.read_text(errors="replace")
        tree = G.stamp_tree(text, "audit")
        if tree and G.parse_verdict(text) == "GAPS":
            arch.mkdir(parents=True, exist_ok=True)
            dest = arch / f"{prefix}-{tree[:12]}.md"
            if not dest.exists():
                dest.write_text(text)
    if not arch.exists():
        return 0
    # Count only archived files that are real stamped GAPS FOUND audits.
    return sum(1 for f in arch.glob(f"{prefix}-*.md")
               if G.stamp_tree(f.read_text(errors="replace"), "audit")
               and G.parse_verdict(f.read_text(errors="replace")) == "GAPS")


def decide_vision(root, data, cfg, st, deadline):
    cli = G.tool_cmd(root)
    tree = G.tree_fingerprint(root)
    gaps = [g for g in data["gaps"] if g["owner"] == "agent"]
    reqs = [r for r in data.get("requirements") or [] if r["owner"] == "agent"]

    if cfg["reverify"] in ("changed", "always"):
        r = reverify(root, data, cfg, deadline, tree, [g for g in gaps if g["status"] == "passed"])
        if r:
            return block("regressed", r)

    r = run_global_checks(root, data, cfg, deadline, tree, st)
    if r:
        return block("global-check", r)

    remaining = G.sorted_open({"gaps": gaps})
    if remaining:
        return block("open-work", open_work_reason(root, remaining[0], remaining, data))

    if cfg["reverify"] == "final-only":
        r = reverify(root, data, cfg, deadline, tree, [g for g in gaps if g["status"] == "passed"])
        if r:
            return block("regressed", r)

    # Requirements are the contract: re-check every verified one against the current code.
    r = reverify(root, data, cfg, deadline, tree, [x for x in reqs if x["status"] == "passed"])
    if r:
        return block("regressed", G.progress_line(data, root) + "\n" + r +
                     f"\nAdd gaps under the regressed requirement (`{cli} add --requirement <REQ> ...`) and fix it.")

    open_reqs = G.sorted_open({"gaps": reqs})
    if open_reqs:
        x = open_reqs[0]
        crit = "\n".join(f"  - {c}" for c in x["acceptance_criteria"])
        more = ", ".join(o["id"] for o in open_reqs[1:8])
        return block("requirement",
                     f"{G.progress_line(data, root)}\n{len(open_reqs)} agent requirement(s) not verified. "
                     f"Next: {x['id']} [{x.get('area', '')}] {x['title']}\nAcceptance criteria:\n{crit}\n"
                     f"Verify: {x.get('verify_command')}\n" + (f"Also open: {more}\n" if more else "") +
                     f"\nDo not stop. Break it into gaps (`{cli} add --requirement {x['id']} --title ... "
                     f"--criteria ... --verify ...`), work them test-first, then `{cli} verify {x['id']}`. "
                     f"If it truly cannot be met without the human (account, key, payment, product decision): "
                     f"`{cli} block {x['id']} \"<exact evidence and what the human must do>\"`.")

    rounds = archive_audit(root, data)
    limit = int(cfg["max_audit_rounds"])
    current, verdict = G.audit_status(root)
    if not current:
        if rounds > limit:
            G.append_progress(root, f"\n## STALLED ({G.now_iso()}): {limit} audit rounds kept finding work")
            G.append_progress(root, "Human: read .gaps/audit.md, re-scope the ledger or raise "
                                    "config.max_audit_rounds, then restart.")
            return allow("audit-cap", f"STALLED: {limit} audit rounds and the vision is still not met. "
                                      f"{G.progress_line(data, root)}. Tell the human exactly what remains.")
        return block("audit",
                     f"{G.progress_line(data, root)}\nEvery agent requirement is verified or blocked. Now run the "
                     f"vision auditor with FRESH context (audits that found work so far: {rounds} of {limit} allowed): "
                     "Claude: the vision-auditor subagent; Codex: a subagent or `codex exec` with "
                     ".gaps/bin/adapters/codex/auditor-prompt.md. It compares the vision sources against the "
                     "actual product, requirement by requirement, checks every blocker is genuine, adds a gap "
                     f"for each shortfall (`{cli} add --requirement REQ-... `) or reopens requirements, and "
                     f"writes .gaps/audit.md starting with `{cli} audit-stamp`, ending `Verdict: CLEAN` or "
                     "`Verdict: GAPS FOUND` (exactly one Verdict line). Then work whatever it found.")
    if verdict == "INVALID" or verdict is None:
        return block("audit-findings",
                     ".gaps/audit.md needs exactly one line `Verdict: CLEAN` or `Verdict: GAPS FOUND`. Have the "
                     "auditor rewrite it; don't edit the verdict yourself.")
    if verdict != "CLEAN":
        return block("audit-findings",
                     "The current audit says GAPS FOUND (or has no verdict) but nothing is open. Turn each "
                     f"finding in .gaps/audit.md into a gap (`{cli} add --requirement REQ-...`) or "
                     f"`{cli} reopen REQ-...`, then work them. Do not edit the verdict.")
    p = G.progress(data, root)
    notes = [G.progress_line(data, root) + ". Latest audit of this code: CLEAN."]
    if p["blocked"]:
        notes.append(f"Blocked (need the human): {', '.join(p['blocked'])}.")
    if p["human"]:
        notes.append(f"Owned by the human: {', '.join(p['human'])}.")
    notes.append(f"Produce the final report now: `{cli} report`.")
    return allow("complete", " ".join(notes))


def progress_fingerprint(root):
    try:
        raw = G.gaps_path(root).read_text()
        d = json.loads(raw)
        statuses = sorted((g["id"], g["status"]) for g in d["gaps"] + (d.get("requirements") or []))
    except (OSError, ValueError, KeyError, TypeError):
        statuses = G.hashlib.sha256(raw.encode()).hexdigest() if "raw" in locals() else None
    return json.dumps([G.head_sha(root), G.tree_fingerprint(root), statuses])


def write_stalled(root, decision, count):
    G.append_progress(root, "")
    G.append_progress(root, f"## STALLED ({G.now_iso()})")
    G.append_progress(root, f"The finish-gaps gate blocked {count} times in a row with no new commits, "
                            "no code changes and no status changes, so it let the agent stop.")
    G.append_progress(root, "Human: read the last failure below, then fix, re-scope, or `touch .gaps/PAUSE`.")
    G.append_progress(root, "```")
    G.append_progress(root, G.tail(decision["reason"], 60))
    G.append_progress(root, "```")


def decide(root, hook=None):
    hook = hook or {}
    root = Path(root)
    st = load_state(root)
    if not hook.get("stop_hook_active"):
        st["no_progress"] = 0          # a fresh turn from the human resets the stall counter
    d = None
    data_cfg = G.DEFAULT_CONFIG
    try:
        if G.gaps_path(root).exists():
            data_cfg = G.config(json.loads(G.gaps_path(root).read_text()))
    except (json.JSONDecodeError, OSError):
        pass
    deadline = Deadline(int(data_cfg["gate_timeout_sec"]))
    try:
        d = _decide(root, hook, st, deadline)
    except GateTimeout:
        d = block("timeout",
                  f"The finish-gaps gate hit its {data_cfg['gate_timeout_sec']}s limit while re-running checks. "
                  "Make verify_commands faster (target one test, e.g. -only-testing / -k / a single file), "
                  "or ask the human to raise config.gate_timeout_sec. Then continue with the open gaps.")
    except G.GapsError as e:
        d = block("error", f"finish-gaps gate error: {e}")
    except Exception:  # noqa: BLE001 - a crash must not become an escape hatch
        d = block("error", "The finish-gaps gate hit an unexpected error, so it is refusing the stop "
                           "(a crash must not let work end early). If you caused it by editing GAPS.json or "
                           ".gaps/, restore those files. If not, tell the human; they can `touch .gaps/PAUSE`.\n"
                           + G.tail(traceback.format_exc(), 15))

    if d["decision"] == "block":
        fp = progress_fingerprint(root)
        if fp == st.get("last_block_fp"):
            st["no_progress"] = st.get("no_progress", 0) + 1
        else:
            st["no_progress"] = 1
        st["last_block_fp"] = fp
        limit = int(data_cfg["stall_limit"])
        if st["no_progress"] > limit:
            write_stalled(root, d, st["no_progress"] - 1)
            d = allow("stalled", f"STALLED: {st['no_progress'] - 1} blocks with no progress. "
                                 "Letting you stop; details written to PROGRESS.md. Tell the human what is stuck.")
            st["no_progress"] = 0
            st.pop("last_block_fp", None)
    else:
        st["no_progress"] = 0
        st.pop("last_block_fp", None)
    st["last_decision"] = {"decision": d["decision"], "code": d["code"], "at": G.now_iso()}
    if G.gaps_path(root).exists() or state_path(root).parent.exists():
        save_state(root, st)
        with (Path(root) / G.STATE_DIR / "gate.log").open("a") as f:
            first = (d["reason"] or d["message"]).strip().splitlines()[:1]
            f.write(f"{G.now_iso()} {d['decision']:5} {d['code']:13} "
                    f"active={bool(hook.get('stop_hook_active'))} {first[0][:120] if first else ''}\n")
    return d


def main():
    raw = "" if sys.stdin.isatty() else sys.stdin.read()
    try:
        hook = json.loads(raw) if raw.strip() else {}
    except json.JSONDecodeError:
        hook = {}
    root = Path(os.environ["FINISH_GAPS_ROOT"]) if os.environ.get("FINISH_GAPS_ROOT") else \
        G.find_root(hook.get("cwd") or os.environ.get("CLAUDE_PROJECT_DIR") or os.getcwd())
    print(json.dumps(decide(root, hook)))


if __name__ == "__main__":
    main()
