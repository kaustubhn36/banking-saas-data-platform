#!/usr/bin/env bash
# =============================================================================
# Module 4 (laptop route): build, load and verify the core-banking database on
# the PostgreSQL installed on your own computer. macOS / Linux / Git Bash.
#
#   bash scripts/local/setup_postgres.sh
#
# Settings (optional, defaults in brackets):
#   PGHOST [localhost]  PGPORT [5432]  PGUSER [postgres]
# The password is asked once (not shown), exported only for this script, and
# never printed or saved. If PGPASSWORD is already set, it is used instead.
# =============================================================================
set -euo pipefail
DB=corebanking
cd "$(dirname "$0")/../.."          # project root: run_all.psql's \copy paths are relative to it

command -v psql >/dev/null || { echo "psql not found. Install PostgreSQL (client tools) first."; exit 1; }
export PGHOST="${PGHOST:-localhost}" PGPORT="${PGPORT:-5432}" PGUSER="${PGUSER:-postgres}" PGCLIENTENCODING=UTF8
echo "Server: $PGHOST:$PGPORT  User: $PGUSER  Database: $DB"
if [ -z "${PGPASSWORD:-}" ]; then
  read -r -s -p "Password for $PGUSER (not shown, Enter if none): " PGPASSWORD; echo
  export PGPASSWORD
fi

printf '\n=== 0. Connection and database ===\n'
version=$(psql -X -A -t -d postgres -c "SHOW server_version") \
  || { echo "Can't connect. Check that PostgreSQL is running, and the user and password."; exit 1; }
echo "connected: PostgreSQL $version"
if [ "$(psql -X -A -t -d postgres -c "SELECT 1 FROM pg_database WHERE datname = '$DB'")" = "1" ]; then
  echo "exists : $DB"
else
  psql -X -q -d postgres -c "CREATE DATABASE $DB"
  echo "created: $DB"
fi

printf '\n=== 1-4. Schema, CSV load, summary (sql/postgres/run_all.psql) ===\n'
psql -X -d "$DB" -f sql/postgres/run_all.psql

printf '\n=== 5. Verification (sql/postgres/07_verify.sql) ===\n'
psql -X -d "$DB" -f sql/postgres/07_verify.sql

printf '\nNext: open psql with  psql -d %s  and follow the lab from Step 5.\n' "$DB"
