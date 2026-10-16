#!/usr/bin/env bash
# Applies schema.sql twice (idempotency) to a scratch DB and runs RLS tests.
# Usage: PGHOST=127.0.0.1 PGPORT=5432 PGUSER=postgres supabase/tests/run.sh
set -euo pipefail
cd "$(dirname "$0")/.."
DB=ym_test_$$
psql -q -c "create database $DB" >/dev/null
trap 'psql -q -c "drop database if exists $DB" >/dev/null' EXIT
P="psql -q -v ON_ERROR_STOP=1 -d $DB"
$P -f tests/supabase_stub.sql >/dev/null
# pg_net is provided by the stub on plain Postgres.
sed 's/^create extension if not exists pg_net;/-- pg_net: stubbed/' schema.sql > /tmp/ym_schema_$$.sql
$P -f /tmp/ym_schema_$$.sql >/dev/null 2>/tmp/ym_err_$$ || { cat /tmp/ym_err_$$; exit 1; }
$P -f /tmp/ym_schema_$$.sql >/dev/null 2>/tmp/ym_err_$$ || { echo "re-run failed:"; cat /tmp/ym_err_$$; exit 1; }
rm -f /tmp/ym_schema_$$.sql /tmp/ym_err_$$
$P -f tests/rls_test.sql >/dev/null
echo "schema + RLS tests passed"
