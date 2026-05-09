#!/usr/bin/env bash
set -euo pipefail

# Builds the binary, starts it against the docker-compose Postgres, asserts
# /healthz returns 200 + {"status":"ok","db":"ok"}, then shuts down.
# Verifies the live runtime path of Plan 01-04's /healthz handler.
: "${DATABASE_URL:?DATABASE_URL must be set}"
: "${KEK:=replace-me-phase3-32-byte-base64-key}"
: "${LOG_LEVEL:=info}"
export DATABASE_URL KEK LOG_LEVEL

bash "$(dirname "$0")/smoke-db.sh"

mkdir -p tmp
go build -o tmp/agentcms ./cmd/agentcms

tmp/agentcms &
PID=$!
trap "kill $PID 2>/dev/null || true; wait $PID 2>/dev/null || true" EXIT

# Wait for server to start (max 10s).
for i in $(seq 1 20); do
    if curl -fs http://localhost:8080/healthz >/dev/null 2>&1; then
        break
    fi
    sleep 0.5
done

body=$(curl -fsS http://localhost:8080/healthz)
echo "healthz: $body"
echo "$body" | grep -q '"status":"ok"'
echo "$body" | grep -q '"db":"ok"'

echo "smoke-healthz: OK"
