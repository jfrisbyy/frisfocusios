#!/usr/bin/env bash
# Regenerate backend/types.ts from the schema that backend/migrations produce.
#   bash scripts/types/regen.sh
# Run after adding a migration; REQ-288's check fails until you do.
set -euo pipefail
cd "$(dirname "$0")/../.."
D=$(mktemp -d); chmod 755 "$D"; trap 'rm -rf "$D"' EXIT
cp scripts/types/introspect.sql "$D/"; chmod 644 "$D/introspect.sql"
bash scripts/verify/sql.sh "$D/introspect.sql" 2>&1 | sed -n '/^== /,$p' | sed -n 2p > "$D/schema.json"
python3 scripts/types/gen_types.py "$D/schema.json" scripts/types/tail.ts > backend/types.ts
echo "backend/types.ts regenerated"
