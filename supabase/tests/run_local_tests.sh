#!/usr/bin/env bash
# Runs the migrations and RLS tests against a throwaway database on a plain local Postgres.
# Usage: ./supabase/tests/run_local_tests.sh   (needs psql + a reachable Postgres; uses $PG* env vars)
set -euo pipefail
cd "$(dirname "$0")/.."

DB=cookbook_rls_test
dropdb --if-exists "$DB"
createdb "$DB"

psql -v ON_ERROR_STOP=1 -q -d "$DB" -f tests/local_stub.sql
for f in migrations/*.sql; do
  psql -v ON_ERROR_STOP=1 -q -d "$DB" -f "$f"
done
psql -v ON_ERROR_STOP=1 -q -o /dev/null -d "$DB" -f tests/rls_test.sql

dropdb "$DB"
