#!/usr/bin/env bash
set -euo pipefail

# Verifies migrations apply and reverse cleanly — INFRA-04.
# Requires: golang-migrate CLI, docker-compose Postgres running.
# Reads DATABASE_URL_SUPERUSER from environment (or `set -a; source .env; set +a` first).

: "${DATABASE_URL_SUPERUSER:?DATABASE_URL_SUPERUSER must be set}"

bash "$(dirname "$0")/smoke-db.sh"

echo ">>> migrate down -all (clean state)"
migrate -database "$DATABASE_URL_SUPERUSER" -path internal/db/migrations down -all || true

echo ">>> migrate up"
migrate -database "$DATABASE_URL_SUPERUSER" -path internal/db/migrations up

echo ">>> assert 7 expected tables present"
count=$(docker exec agentcms-postgres psql -U postgres -d agentcms -At -c \
    "SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_name IN ('actors','sponsorships','content_types','schema_definitions','content','capabilities','audit_log')")
if [ "$count" != "7" ]; then
    echo "expected 7 tables, found $count" >&2
    exit 1
fi

echo ">>> migrate down -all"
migrate -database "$DATABASE_URL_SUPERUSER" -path internal/db/migrations down -all

echo ">>> assert 0 of the expected tables remain"
count=$(docker exec agentcms-postgres psql -U postgres -d agentcms -At -c \
    "SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_name IN ('actors','sponsorships','content_types','schema_definitions','content','capabilities','audit_log')")
if [ "$count" != "0" ]; then
    echo "expected 0 tables after down, found $count" >&2
    exit 1
fi

echo ">>> migrate up again (idempotency)"
migrate -database "$DATABASE_URL_SUPERUSER" -path internal/db/migrations up

echo "smoke-migrate: OK"
