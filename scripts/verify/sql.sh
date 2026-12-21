#!/usr/bin/env bash
# Verify database rules against a throwaway local Postgres 16.
#   bash scripts/verify/sql.sh backend/tests/sql/<name>.sql [more...]
# Loads the Supabase test shim (backend/tests/sql/shim), applies backend/migrations/*.sql in filename order (the baseline schema
# dump sorts first), then runs each test file with ON_ERROR_STOP. Tests
# raise an exception (assert) on failure. A test file with no assert fails.
set -euo pipefail
cd "$(dirname "$0")/../.."
[ "$#" -ge 1 ] || { echo "usage: sql.sh <test.sql>..."; exit 64; }
for t in "$@"; do
  [ -f "$t" ] || { echo "missing test: $t"; exit 1; }
  sed -e 's/--.*$//' "$t" | grep -qiE '\bassert\b' || { echo "$t has no assert outside comments"; exit 1; }
done
BIN="${PG_BIN:-$(pg_config --bindir 2>/dev/null || echo /usr/lib/postgresql/16/bin)}"
[ -x "$BIN/initdb" ] || BIN=/usr/lib/postgresql/16/bin
[ -x "$BIN/initdb" ] || { echo "Postgres server binaries not found (set PG_BIN)."; exit 2; }
# Stub pg_cron/pg_net (test only) unless the real extensions are installed.
ext="$("$BIN/pg_config" --sharedir 2>/dev/null || echo /usr/share/postgresql/16)/extension"
for e in pg_cron pg_net; do
  if [ ! -f "$ext/$e.control" ] || grep -q 'stub .* for FrisFocus SQL tests' "$ext/$e.control"; then
    cp backend/tests/sql/shim/ext/$e.control backend/tests/sql/shim/ext/$e--1.0.sql "$ext/" 2>/dev/null \
      || { echo "cannot install the $e test stub into $ext (run as root or with sudo)"; exit 2; }
  fi
done
work=$(mktemp -d); chmod 777 "$work"
as=(); [ "$(id -u)" = 0 ] && as=(runuser -u postgres --)
cleanup() { ${as[@]+"${as[@]}"} "$BIN/pg_ctl" -D "$work/db" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$work"; }
trap cleanup EXIT
${as[@]+"${as[@]}"} "$BIN/initdb" -D "$work/db" -U postgres -A trust >/dev/null
${as[@]+"${as[@]}"} "$BIN/pg_ctl" -D "$work/db" -o "-k $work -p 54329 -c listen_addresses='' -c wal_level=logical" -w start >/dev/null
export PGOPTIONS="-c client_min_messages=warning"
PSQL=(${as[@]+"${as[@]}"} "$BIN/psql" -h "$work" -p 54329 -U postgres -d postgres -v ON_ERROR_STOP=1 -q -X)
"${PSQL[@]}" -f backend/tests/sql/shim/shim.sql >/dev/null || { echo "test shim failed to load"; exit 1; }
for m in backend/migrations/*.sql; do
  "${PSQL[@]}" -f "$m" >/dev/null || { echo "migration failed: $m"; exit 1; }
done
if [ -n "${SQL_SCHEMA_OUT:-}" ]; then
  "${PSQL[@]}" -At -F $'\t' -c "select table_name, column_name, data_type from information_schema.columns where table_schema='public' union all select 'rpc', routine_name, '' from information_schema.routines where routine_schema='public' order by 1,2" > "$SQL_SCHEMA_OUT"
fi
for t in "$@"; do echo "== $t"; "${PSQL[@]}" -f "$t"; done
echo "all SQL checks passed"
