#!/usr/bin/env bash
# Levanta un Postgres temporal, aplica el stub de Supabase + migraciones y ejecuta las pruebas SQL.
# Uso: supabase/tests/run_local.sh   (requiere binarios de PostgreSQL 15+ en PATH o PG_BIN)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PG_BIN="${PG_BIN:-$(dirname "$(command -v initdb 2>/dev/null || ls /usr/lib/postgresql/*/bin/initdb | tail -1)")}"
DATA="$(mktemp -d)"
PORT="${PORT:-54329}"
RUN_AS=()
if [ "$(id -u)" = "0" ]; then
  id finova_pg >/dev/null 2>&1 || useradd -r -M finova_pg
  chown -R finova_pg "$DATA"; chmod 755 "$ROOT" "$ROOT/supabase" "$ROOT/supabase/migrations" "$ROOT/supabase/tests" 2>/dev/null || true
  RUN_AS=(su finova_pg -s /bin/bash -c)
fi
run() { if [ ${#RUN_AS[@]} -gt 0 ]; then "${RUN_AS[@]}" "$*"; else bash -c "$*"; fi; }

cleanup() { run "$PG_BIN/pg_ctl -D $DATA -m immediate stop" >/dev/null 2>&1 || true; rm -rf "$DATA"; }
trap cleanup EXIT

run "$PG_BIN/initdb -D $DATA -U postgres -A trust" >/dev/null
run "$PG_BIN/pg_ctl -D $DATA -o '-p $PORT -k /tmp' -l $DATA/log -w start" >/dev/null
PSQL="$PG_BIN/psql -h /tmp -p $PORT -U postgres -d postgres -v ON_ERROR_STOP=1 -q"

run "$PSQL -f $ROOT/supabase/tests/00_supabase_stub.sql"
for f in "$ROOT"/supabase/migrations/*.sql; do
  echo "→ migración $(basename "$f")"
  run "$PSQL -f $f"
done
run "$PSQL -f $ROOT/supabase/tests/10_rls_two_users.sql" 2>&1 | sed 's/^psql:[^:]*:[0-9]*: //'
