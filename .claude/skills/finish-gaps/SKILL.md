---
name: finish-gaps
description: Finish a project completely, end to end, with a pass/fail check per item and a Stop gate that will not let the turn end early. Vision mode builds a whole product vision to 100% (requirements ledger, computed completion %, repeated fresh audits until nothing is left). List mode closes an agreed list of gaps. Use when the user says "finish this", "make it 100% done", "build the vision", "complete everything", "finish the gaps", "close out the remaining work", "make this build complete end to end", "don't stop until it's done", or when GAPS.json exists and is approved. Not for open-ended exploration or one-off fixes.
---

# finish-gaps

You finish the work and prove it with command output. A Stop hook (the gate) sends you back if you
try to end your turn early. Don't fight it, and don't end turns with "here's what's left".

## 0. Setup (first use in a repo)

If `.gaps/bin/gaps.py` is not in the repo root, install the toolkit before anything else:

1. Find the bundled installer. Try, in order: `${CLAUDE_SKILL_DIR}/toolkit/install.sh`, then
   `ls ~/.claude/skills/finish-gaps/toolkit/install.sh /mnt/skills/*/finish-gaps/toolkit/install.sh`, then
   `find / -path '*finish-gaps/toolkit/install.sh' -not -path '/proc/*' 2>/dev/null | head -1`.
   If none exists, tell the user the bundled toolkit was not found and stop.
2. Run it from the repo root: `bash <installer> . --claude` (add `--codex` if the user uses Codex;
   add `--preset django|node|ios-swiftui|python` if auto-detection picks wrong build/test commands).
3. Check the build and test commands it wrote into CLAUDE.md match this project. Commit the install
   (and push in a cloud session) so later sessions have it.
4. Tell the user once: the Stop gate is enforced from the next session onward (hooks load at session
   start). Building the ledger in this session is fine; start a new session for the build phase.

CLI (run from the repo root): `python3 .gaps/bin/gaps.py <command>`. Below, `gaps` means that.

| Command | Use |
|---|---|
| `gaps init --vision PRODUCT.md [--vision audits/x.md]` | **vision mode**: requirements ledger is the contract |
| `gaps init [--preset ios-swiftui\|node\|python]` | list mode: the gap list is the contract |
| `gaps add-req --area A --title T --criteria "GIVEN..." --verify "CMD" [--owner human]` | add a requirement (before approval) |
| `gaps add --requirement REQ-001 --title T --criteria ... --verify "CMD"` | add a gap (work item) |
| `gaps status [-v]` / `gaps progress` | tables / computed completion % by area |
| `gaps start <id>` | mark in_progress |
| `gaps verify <id>` | the ONLY way to `passed` (exit 0 required); writes `.gaps/evidence/<id>.log` |
| `gaps block <id> "<evidence>"` | blocked; needs concrete evidence (exact error, command, what the human must do) |
| `gaps reopen <id>` | back to todo |
| `gaps audit-stamp` / `gaps review-stamp` | line 1 of `.gaps/audit.md` / `.gaps/review.md` |
| `gaps report` | final evidence report |
| `gaps approve` / `gaps confirm <REQ>` | **human only** (approve the ledger / mark a human item done) |

## Choose the mode

- **Vision mode** whenever the user wants a product, feature set or architecture *finished*:
  "get this to 100%", "build what the vision describes", "it's 40% done, finish it". Find the vision
  sources: product docs, specs, audit write-ups, the conversation. If the vision only lives in the
  conversation, write it to `VISION.md` first and use that file.
- **List mode** only for a short, explicit list of fixes the user already enumerated.

When unsure, use vision mode. It is the one that stops the "finished at 45%" loop.

# Vision mode

The **requirements ledger** defines 100%. The human approves it once. After that you may add as
many gaps (work items) as you need without asking, but you can never remove, weaken or reassign a
requirement, or remove or edit a gap. Completion % is computed: verified requirements / total.

## V1. Build the ledger (no product code)

1. `gaps init --vision <each source>` (add `--preset ...` for global checks).
2. Read every vision source completely. Read the codebase enough to know what exists.
3. Decompose the vision into requirements with `gaps add-req`. One requirement = one user-visible
   capability or rule that a person could check. Group by `--area` (Onboarding, Billing, Sync...).
   Cover every screen, flow, state (empty, error, loading, offline), integration, data rule,
   permission and "should feel/act like" statement. Turn vague lines into checkable ones.
   See `references/vision-mode.md`. Expect dozens of requirements for a real product, not five.
4. Every agent requirement needs a `--verify` command that exits 0 only when the requirement is met
   end to end (prefer an integration/UI/e2e test over a unit test). Requirements you truly cannot
   do (accounts, keys, payments, signing, real devices, product decisions) are `--owner human`, with
   the exact next step in `--description`.
5. **Ledger check:** run the auditor in ledger-check mode (Claude: "Use the vision-auditor agent
   for a ledger check"; Codex: a subagent or `codex exec` with
   `.gaps/bin/adapters/codex/auditor-prompt.md` plus "ledger check"). Add every omission it lists.
6. Show `gaps progress` and `gaps status -v`, then **stop**. Say: "This ledger defines 100%. Review it,
   then run `python3 .gaps/bin/gaps.py approve` in a terminal." Never approve it yourself.

## V2. Execute as an orchestrator

You are the orchestrator. Keep your own context light. State lives in files, not in your head.

Every session, start by reading `PROGRESS.md`, `git log --oneline -20`, `gaps progress`, and
running `global_checks`.

Then loop until the gate lets you stop:
1. Pick the next unverified requirement, by area and dependency order.
2. Break it into gaps: `gaps add --requirement REQ-... ...`. One gap = one testable change.
3. Work each gap:
   - **Claude:** delegate to the `gap-worker` subagent ("Use the gap-worker agent on G-012").
   - **Codex:** a subagent with `.gaps/bin/adapters/codex/worker-prompt.md`, or `codex exec`.
   - Or do it yourself for small gaps: failing test first, implement, pass.
   - Workers on gaps that touch **different files** may run in parallel. Otherwise run them in order.
4. After each worker returns: `gaps verify <gap>`, then commit as `<id>: <title>` (include `GAPS.json`,
   `PROGRESS.md`, `.gaps/evidence/`).
5. When a requirement's gaps are done: `gaps verify REQ-...`. If it fails, add more gaps; don't stop.
6. Append one line to `PROGRESS.md` per finished requirement.

Never pause to summarize between items. Never ask "should I continue?". Only stop to ask the human
when every remaining item is blocked on them.

## V3. Audit loop

When every agent requirement is verified or blocked, the gate requires a **fresh-context audit of
the current code**:
- **Claude:** "Use the vision-auditor agent to audit the build."
- **Codex:** a subagent or `codex exec "$(cat .gaps/bin/adapters/codex/auditor-prompt.md)"`.

The auditor checks real behavior against the vision, checks that blockers are genuine, adds gaps for
every shortfall, and writes `.gaps/audit.md` with `Verdict: CLEAN` or `Verdict: GAPS FOUND`.
Work everything it found, re-verify, and the gate asks for a new audit, since the code changed.
This repeats until an audit of the final code is CLEAN. Never write or edit `.gaps/audit.md`
yourself: only the fresh auditor writes it. Don't argue with findings in the file. Fix them, or block with evidence if only the human can.

## V4. Report

`gaps report`. Paste the completion line and the requirements table. Under **Human actions
required**, list every human-owned or blocked item with its exact next step, plus any "Ledger
omissions" from `.gaps/audit.md`. Never say "done" or "100%" unless the report says Complete.

# List mode

1. **Capture (no code):** `gaps init`, then one `gaps add` per agreed gap with GIVEN/WHEN/THEN
   criteria (edge, empty, error, loading) and a targeted `--verify`. Use `--owner human` only for what
   you cannot do. Show `gaps status -v` and **stop** for the human to run approve.
   See `references/writing-acceptance-criteria.md`.
2. **Execute:** start each session by reading `PROGRESS.md`, `git log -15` and `gaps status`, and
   running the global checks. Then, per gap in priority order: failing test → implement →
   `gaps verify <id>` → commit `<id>: <title>`.
3. **Review:** when all gaps are passed or blocked, the gate asks once for the `gap-reviewer` subagent
   (Codex: `reviewer-prompt.md`). An unmet criterion means `gaps reopen <id>`. A genuinely new gap
   means `gaps add --review ...`, which needs re-approval.
4. **Report:** `gaps report`, plus the human actions.

# Rules for both modes

- Never set `passed` by hand. Never mock the thing under test, delete or skip tests, weaken
  assertions, or edit approved items. The gate detects deleted or renamed-away tests, added skips
  (`XCTSkip`, `.skip(`, `@pytest.mark.skip` ...), ledger or gap edits, and loosened config.
- Stuck after two genuinely different attempts: `gaps block <id> "<exact error; command; what the
  human must do>"`, then move on. Vague blockers are rejected, and the auditor reopens fake ones.
- iOS: `references/ios-verification.md` (scheme detection, simulator, `-only-testing`, screenshots).
- Keep logs and scratch files outside the repo or gitignored. Files that keep changing make every
  stop re-run checks and make the audit stale.
- When the gate blocks you, its message says what failed, the output tail and the next command.
  Do that.

# If you are truly stuck

After many blocks with no progress (no commit, no code change, no status change), or after
`max_audit_rounds` audits that keep finding work, the gate lets you stop and writes a `STALLED`
section to `PROGRESS.md`. Never pause or disable the gate yourself; only the human does that.
