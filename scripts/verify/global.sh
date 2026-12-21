#!/usr/bin/env bash
# Global check, chosen by machine (owner decision, 2026-12-21):
#  - With Xcode (the owner's Mac): the full iOS Simulator build.
#  - Without Xcode (cloud/Linux): deno check every edge function, and apply
#    every migration to a throwaway Postgres 16 (backend/tests/sql/migrations_apply.sql).
# Neither branch is weaker than what the machine can run; iOS requirements
# still need their own xcodebuild checks on a Mac to pass.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
if command -v xcodebuild >/dev/null; then
  exec bash scripts/verify/build.sh
fi
echo "no xcodebuild: running the backend global check (deno check + migrations apply)"
DENO=(deno); command -v deno >/dev/null || DENO=(npx -y deno)
for f in backend/functions/*/index.ts; do "${DENO[@]}" check "$f" >/dev/null || { echo "deno check failed: $f"; exit 1; }; done
bash scripts/verify/sql.sh backend/tests/sql/migrations_apply.sql
