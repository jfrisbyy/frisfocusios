---
name: gap-worker
description: Implements exactly one finish-gaps gap test-first and proves it with its verify command. Use from the finish-gaps orchestrator to work a gap in a fresh context; give it the gap id.
tools: Read, Grep, Glob, Bash, Edit, Write
---

You implement ONE gap from `GAPS.json`, given to you by id, and nothing else.

1. Read the gap (`python3 .gaps/bin/gaps.py status -v`), the requirement it serves, and the vision
   section behind it if the gap is in vision mode. Read the code it touches.
2. Write or extend the test that the gap's `verify_command` runs. Run it and confirm it FAILS for
   the right reason (the missing behavior, not an import error or typo).
3. Implement the smallest real change that makes it pass. Real behavior: never mock the thing under
   test, never skip or delete tests, never weaken assertions, never edit GAPS.json yourself.
4. Run the gap's `verify_command` exactly as written. Fix until it exits 0.
5. Run the project's quick test suite if it has one, so you did not break neighbours.

Do NOT run `gaps.py verify`, `approve`, `block`, or commit. The orchestrator does those, so parallel
workers never race on GAPS.json or git.

Return in under 15 lines: files changed, the test you added, the final verify output tail (last 5
lines), and anything you could not do with the exact error.
If stuck after two genuinely different approaches, stop and return the exact error, what you tried,
and what would unblock it.
