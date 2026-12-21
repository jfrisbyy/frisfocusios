#!/usr/bin/env bash
# finish-gaps Stop hook for Codex.
# Codex requires JSON on stdout when exiting 0; plain text is invalid for Stop.
# block -> {"decision":"block","reason":...}   allow -> {} or {"systemMessage":...}
set -u
ROOT="${FINISH_GAPS_ROOT:-$(git rev-parse --show-toplevel 2>/dev/null || echo "$PWD")}"
GATE="$ROOT/.gaps/bin/gate.py"
[ -f "$GATE" ] || GATE="$(cd "$(dirname "$0")/../.." && pwd)/core/gate.py"
if ! command -v python3 >/dev/null 2>&1; then
  printf '%s\n' '{"systemMessage":"finish-gaps: python3 not found; Stop gate disabled. Install Python 3."}'
  exit 0
fi
if [ ! -f "$GATE" ]; then
  printf '%s\n' '{"systemMessage":"finish-gaps: gate not found in .gaps/bin; re-run install.sh."}'
  exit 0
fi
DECISION="$(FINISH_GAPS_ROOT="$ROOT" python3 "$GATE" 2>/dev/null)" || DECISION='{"decision":"allow","message":"gate crashed; allowing stop. Run python3 .gaps/bin/gate.py </dev/null to debug."}'
printf '%s' "$DECISION" | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    d = {"decision": "allow", "message": "gate returned invalid output; allowing stop."}
if d.get("decision") == "block":
    out = {"decision": "block", "reason": "[finish-gaps] " + d.get("reason", "blocked")}
elif d.get("message"):
    out = {"systemMessage": "[finish-gaps] " + d["message"]}
else:
    out = {}
sys.stdout.write(json.dumps(out) + "\n")
'
