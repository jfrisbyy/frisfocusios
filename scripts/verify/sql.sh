#!/usr/bin/env bash
# Verify database rules against a throwaway local Postgres 16.
#   bash scripts/verify/sql.sh backend/tests/sql/<name>.sql [more...]
# Applies backend/migrations/*.sql in filename order (the baseline schema
# dump sorts first), then runs each test file with ON_ERROR_STOP. Tests
# raise an exception (assert) on failure. A test file with no assert fails.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
[ "$#" -ge 1 ] || { echo "usage: sql.sh <test.sql>..."; exit 64; }
for t in "$@"; do
  [ -f "$t" ] || { echo "missing test: $t"; exit 1; }
  sed -e 's/--.*$//' "$t" | grep -qiE '\bassert\b' || { echo "$t has no assert outside comments"; exit 1; }
done
BIN="${PG_BIN:-$(pg_config --bindir 2>/dev/null || echo /usr/lib/postgresql/16/bin)}"
[ -x "$BIN/initdb" ] || BIN=/usr/lib/postgresql/16/bin
[ -x "$BIN/initdb" ] || { echo "Postgres server binaries not found (set PG_BIN)."; exit 2; }
work=$(mktemp -d); chmod 777 "$work"
as=(); [ "$(id -u)" = 0 ] && as=(runuser -u postgres --)
cleanup() { "${as[@]}" "$BIN/pg_ctl" -D "$work/db" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$work"; }
trap cleanup EXIT
"${as[@]}" "$BIN/initdb" -D "$work/db" -U postgres -A trust >/dev/null
"${as[@]}" "$BIN/pg_ctl" -D "$work/db" -o "-k $work -p 54329 -c listen_addresses=''" -w start >/dev/null
PSQL=("${as[@]}" "$BIN/psql" -h "$work" -p 54329 -U postgres -d postgres -v ON_ERROR_STOP=1 -q -X)
for m in backend/migrations/*.sql; do
  "${PSQL[@]}" -f "$m" >/dev/null || { echo "migration failed: $m"; exit 1; }
done
if [ -n "${SQL_SCHEMA_OUT:-}" ]; then
  "${PSQL[@]}" -At -F $'\t' -c "select table_name, column_name, data_type from information_schema.columns where table_schema='public' union all select 'rpc', routine_name, '' from information_schema.routines where routine_schema='public' order by 1,2" > "$SQL_SCHEMA_OUT"
fi
for t in "$@"; do echo "== $t"; "${PSQL[@]}" -f "$t"; done
echo "all SQL checks passed"
