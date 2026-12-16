#!/usr/bin/env bash
# Spielt alle Migrationen in eine frische lokale Postgres-DB und führt die SQL-Tests aus.
# Voraussetzung: lokales Postgres (psql/createdb). Mit Supabase-CLI geht auch: supabase db reset.
set -euo pipefail
cd "$(dirname "$0")/.."
DB=${DB:-pokerhome_test}
dropdb --if-exists "$DB"; createdb "$DB"
psql -q -v ON_ERROR_STOP=1 -d "$DB" -f tests/local_stub.sql
for f in migrations/*.sql; do psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f"; done
for t in tests/*_test.sql; do psql -q -d "$DB" -f "$t" | tail -1; done
