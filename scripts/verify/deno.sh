#!/usr/bin/env bash
# Verify with Deno tests for one edge function.
#   bash scripts/verify/deno.sh <function-dir> [test-name-filter]
# Fails unless at least one matching test ran and every one passed.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
export NO_COLOR=1
fn="$1"; filter="${2:-}"
dir="backend/functions/$fn"
[ -d "$dir" ] || { echo "no such function dir: $dir"; exit 1; }
ls "$dir"/*_test.ts >/dev/null 2>&1 || { echo "no *_test.ts in $dir"; exit 1; }
DENO=(deno); command -v deno >/dev/null || DENO=(npx -y deno)
args=(test --allow-env --allow-read --allow-net "$dir")
[ -n "$filter" ] && args+=(--filter "$filter")
out=$("${DENO[@]}" "${args[@]}" 2>&1) && rc=0 || rc=$?
echo "$out"
[ $rc -eq 0 ] || exit $rc
echo "$out" | sed 's/\x1b\[[0-9;]*m//g' | grep -Eq 'ok \| [1-9][0-9]* passed' || { echo "No test matched '$filter'."; exit 1; }
