#!/usr/bin/env bash
set -euo pipefail

# Brings up docker-compose Postgres, waits for healthy, lists tables.
# Requires: docker, docker-compose, the agentcms-postgres container name.
# Verifies INFRA-02 (Postgres runs locally via docker-compose with persistent volume).

docker-compose up -d postgres

# Wait for healthcheck (max 30s).
status="starting"
for i in $(seq 1 30); do
    status=$(docker inspect -f '{{.State.Health.Status}}' agentcms-postgres 2>/dev/null || echo "starting")
    if [ "$status" = "healthy" ]; then
        echo "Postgres healthy after ${i}s"
        break
    fi
    sleep 1
done

if [ "$status" != "healthy" ]; then
    echo "Postgres did not become healthy within 30s" >&2
    docker-compose logs postgres >&2
    exit 1
fi

docker exec agentcms-postgres psql -U postgres -d agentcms -c '\dt'
echo "smoke-db: OK"
