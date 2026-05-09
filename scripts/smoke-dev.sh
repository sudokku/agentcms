#!/usr/bin/env bash
set -euo pipefail

# End-to-end dev-loop smoke. Boots `overmind start -f Procfile`, waits for the
# templ proxy on :7331, curls the hello page, asserts the DaisyUI button class
# string is present (proves the templ -> Tailwind -> DaisyUI -> Echo pipeline).
#
# Verifies INFRA-01 (single-binary builds and runs locally with task dev).
# Requires: overmind, all dev tools installed (`task tools:install`),
# tailwindcss-extra, templ, air on PATH.
: "${DATABASE_URL:?DATABASE_URL must be set}"
: "${KEK:=replace-me-phase3-32-byte-base64-key}"
: "${LOG_LEVEL:=info}"
export DATABASE_URL KEK LOG_LEVEL

bash "$(dirname "$0")/smoke-db.sh"

# One-shot CSS build so the hello page has resolved styles when overmind starts.
tailwindcss-extra -i internal/web/styles/input.css -o internal/web/static/app.css

# templ generate one-shot so air's first build succeeds.
templ generate

# Start overmind in background; tear down on exit.
overmind start -f Procfile &
OVERMIND_PID=$!
trap "overmind quit 2>/dev/null || kill $OVERMIND_PID 2>/dev/null || true; wait 2>/dev/null || true" EXIT

# Wait for the templ proxy on :7331 (max 30s).
for i in $(seq 1 30); do
    if curl -fs http://localhost:7331/ >/dev/null 2>&1; then
        break
    fi
    sleep 1
done

body=$(curl -fsS http://localhost:7331/)
if ! echo "$body" | grep -q "btn btn-primary"; then
    echo "hello page response missing 'btn btn-primary' DaisyUI class" >&2
    echo "--- response begin ---" >&2
    echo "$body" >&2
    echo "--- response end ---" >&2
    exit 1
fi

if ! echo "$body" | grep -q "agentcms is up."; then
    echo "hello page response missing the locked heading copy" >&2
    exit 1
fi

echo "smoke-dev: OK"
