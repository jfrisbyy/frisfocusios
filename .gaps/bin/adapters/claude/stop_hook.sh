#!/usr/bin/env bash
# finish-gaps Stop hook for Claude Code.
# block -> reason on stderr, exit 2.  allow -> exit 0 (optional systemMessage JSON on stdout).
# The gate failing open (allow) on internal errors is deliberate: a broken gate
# must never trap the agent forever. Errors are surfaced on stderr.
set -u
ROOT="${FINISH_GAPS_ROOT:-$(git rev-parse --show-toplevel 2>/dev/null || echo "${CLAUDE_PROJECT_DIR:-$PWD}")}"
GATE="$ROOT/.gaps/bin/gate.py"
[ -f "$GATE" ] || GATE="$(cd "$(dirname "$0")/../.." && pwd)/core/gate.py"   # running from the toolkit repo
if ! command -v python3 >/dev/null 2>&1; then
  echo "finish-gaps: python3 not found; Stop gate disabled. Install Python 3." >&2
  exit 1
fi
if [ ! -f "$GATE" ]; then
  echo "finish-gaps: gate not found at $ROOT/.gaps/bin/gate.py; re-run install.sh." >&2
  exit 1
fi
DECISION="$(FINISH_GAPS_ROOT="$ROOT" python3 "$GATE")" || {
  echo "finish-gaps: gate crashed; allowing stop. Run: python3 $GATE </dev/null" >&2
  exit 1
}
printf '%s' "$DECISION" | python3 -c '
import json, sys
d = json.load(sys.stdin)
if d.get("decision") == "block":
    sys.stderr.write("[finish-gaps] " + d.get("reason", "blocked") + "\n")
    sys.exit(2)
if d.get("message"):
    print(json.dumps({"systemMessage": "[finish-gaps] " + d["message"]}))
sys.exit(0)
'
