#!/usr/bin/env python3
"""Render GAPS.json's requirements ledger as LEDGER_REVIEW.md for a human to read.
   python3 scripts/ledger_review.py            # writes LEDGER_REVIEW.md
Re-run it whenever the ledger changes; it is generated, never hand-edited."""
import json, re
from collections import OrderedDict
from pathlib import Path

root = Path(__file__).resolve().parent.parent
d = json.loads((root / "GAPS.json").read_text())
reqs = d.get("requirements") or []

def kind(v):
    if not v: return "owner"
    k = []
    if "ios.sh" in v:
        if "FrisFocusUITests/" in v: k.append("UI test")
        if "FrisFocusTests/" in v: k.append("unit test")
    if "deno.sh" in v: k.append("Deno test")
    if "sql.sh" in v: k.append("SQL test")
    if "build.sh" in v: k.append("build")
    if re.search(r"(^|&& )(!|grep|test|python3 scripts/verify/check)", v): k.append("code check")
    if "deno check" in v: k.append("type check")
    return " + ".join(dict.fromkeys(k)) or "command"

where = lambda v: "here" if v and "ios.sh" not in v and "build.sh" not in v else ("Mac" if v else "you")

areas = OrderedDict()
for r in reqs: areas.setdefault(r["area"], []).append(r)
agent = [r for r in reqs if r["owner"] == "agent"]
human = [r for r in reqs if r["owner"] == "human"]
mac = sum(1 for r in agent if "ios.sh" in (r["verify_command"] or "") or "build.sh" in (r["verify_command"] or ""))

out = []
w = out.append
w("# FrisFocus requirements ledger: review copy\n")
w("Generated from `GAPS.json` by `scripts/ledger_review.py`. Do not edit by hand; it is rebuilt when the ledger changes.\n")
w(f"**Status:** {'APPROVED' if d.get('approved') else 'NOT APPROVED (waiting for you)'} · "
  f"{len(reqs)} requirements · {len(agent)} for Claude · {len(human)} for you · "
  f"{mac} checked on your Mac (Xcode) · {len(agent) - mac} checked anywhere (Deno, Postgres, code checks)\n")
w("""## How to read this

- This ledger **is** the definition of 100%. When every requirement is verified and a fresh audit is CLEAN, FrisFocus is finished. Anything missing here will not get built, so look for gaps, not just errors.
- Each requirement is one thing a person could check, written GIVEN / WHEN / THEN.
- **Check** says how it is proven. Every iOS check runs named tests through `scripts/verify/ios.sh`, which fails unless each named test actually ran and passed; most of those tests don't exist yet, and writing them is part of the work.
- **Runs on** says where that check can run: *Mac* (Xcode 26 + a simulator), *here* (any machine with Deno and Postgres 16), or *you* (owner-only items).
- After you approve, the requirements are locked. Claude can add work items under them but can't remove or weaken any.

## Before you approve: where the build phase must run

The Stop gate is a hook. It runs on the machine that runs the Claude Code session. If the build phase runs as a **cloud** session with your Mac attached through Remote Control, the gate runs in the cloud Linux container, where `xcodebuild` doesn't exist, so every stop fails the build check. **Run the build phase as a Claude Code session on your Mac** (Claude Code in a terminal, or a local session in the desktop app, opened in this repo), with Xcode 26, Deno (`brew install deno`) and Postgres 16 (`brew install postgresql@16`, then put its `bin` on PATH or set `PG_BIN`).

## To approve

```bash
python3 .gaps/bin/gaps.py approve
```

## Answer before approving

Three questions from the ledger check (also in VISION.md, "Open owner questions"). Each changes requirements, so answer them first; the recommendation is in brackets.

1. **Points on milestone shares**: §11 lets a share show points; §0 and §22 say points are never shown. [Remove the points toggle.]
2. **Time-boxed circles**: what happens when the window ends? [Closing card like pacts, read-only in Our story, owner can extend or restart.]
3. **Tappable people in more places**: Golden Hour wall, grove trees, Discover/search rows, Recent activity, cheers, contact matches? [Yes, all.]

## Known limits of the checks

- **Account deletion of storage objects** (REQ-012) is tested against a stubbed storage client: it proves the function asks to delete every object, not that Supabase did. The real-device/live check is part of the release drift check (REQ-291).
- **"For everyone" outcomes** (requests, invitations, contributions, RSVPs, pacts, unsend, presence) are proven by a client test plus a database rule test, not by two simulators at once.
- **Several requirements bundle related outcomes** under one or a few named tests (e.g. push routing, the quick card, plan reminders). A failure names the test; the test's own assertions say which part.
- **Timing** (REQ-296) uses the median of 5 runs to keep the 500 ms bar from flaking.
- The ledger-check audit is in `.gaps/audit.md` (written by the fresh auditor, never by hand).

## Summary by area

| Area | Requirements | For you |
|---|---|---|""")
for a, rs in areas.items():
    w(f"| {a} | {len(rs)} | {sum(1 for r in rs if r['owner']=='human')} |")
w("")
if human:
    w("## Items only you can do\n")
    w("| ID | Area | Item | Exact next step |\n|---|---|---|---|")
    for r in human:
        w(f"| {r['id']} | {r['area']} | {r['title']} | {(r.get('description') or '').replace('|','/')} |")
    w("")
w("## Every requirement\n")
for a, rs in areas.items():
    w(f"### {a}\n")
    for r in rs:
        v = r.get("verify_command")
        w(f"**{r['id']} · {r['title']}**" + ("  _(you)_" if r["owner"] == "human" else ""))
        for c in r["acceptance_criteria"]:
            w(f"- {c}")
        if r.get("description") and r["owner"] == "human":
            w(f"- Next step: {r['description']}")
        w(f"- Check: {kind(v)} · runs on: {where(v)}")
        if v: w(f"  `{v}`")
        w("")
(root / "LEDGER_REVIEW.md").write_text("\n".join(out))
print(f"wrote LEDGER_REVIEW.md ({len(reqs)} requirements)")
