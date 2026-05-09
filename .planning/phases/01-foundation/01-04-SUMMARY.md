---
phase: 01-foundation
plan: 04
subsystem: app/skeleton
tags: [go, echo, templ, tailwind, daisyui, sqlc, pgx, slog, hello-world]
requires:
  - 01-01 (go.mod radulin4a/agentcms; Taskfile; .mcp.json; .air.toml; Procfile; .golangci.yml; .env.example)
  - 01-02 (docker-compose Postgres 17 + baseline migrations 0000-0003)
  - 01-03 (audit_log partitioned + RLS + grants — DSN connectable)
provides:
  - sqlc.yaml v2 targeting pgx/v5 with package dbgen
  - sqlc-generated dbgen package (db.go, models.go, querier.go, healthcheck.sql.go)
  - internal/db/pool.go NewPool wrapper (MaxConns=20, statement_timeout=10s, documented Phase-3 SET LOCAL pattern)
  - internal/config/env.go stdlib Config + Load (DATABASE_URL, POSTGRES_HOST_PORT, KEK, LOG_LEVEL)
  - internal/web/styles/input.css Tailwind 4 + DaisyUI 5 entry CSS
  - internal/web/static/app.css compiled DaisyUI stylesheet
  - internal/web/layouts/base.templ + pages/hello.templ + generated _templ.go
  - internal/web/static/htmx.min.js + alpine.min.js vendored
  - cmd/agentcms/main.go Echo bootstrap with GET / and GET /healthz
affects:
  - Phase 2 (schema generators): sqlc.yaml shape, queries dir layout, dbgen package import path locked
  - Phase 3 (capabilities + actor identity): MUST use SET LOCAL app.actor_id pattern documented in pool.go
  - Phase 4 (audit middleware): /healthz pattern (Ping + 2s timeout) is the template for liveness checks; River cron must re-issue grants per new audit_log partition
  - Phase 6 (admin UI): base.templ layout shape and DaisyUI semantic-token discipline (UI-SPEC) inherited
  - Phase 7 (public renderer): same templ + DaisyUI baseline
tech-stack:
  added:
    - github.com/jackc/pgx/v5 v5.9.2 (pgxpool driver)
    - github.com/labstack/echo/v4 v4.15.2 (HTTP framework)
    - github.com/a-h/templ v0.3.960 (type-safe templating)
    - sqlc v1.31.1 (CLI; generates dbgen package)
    - tailwindcss-extra v4.2.2 / daisyUI 5.5.19 (CSS build)
  patterns:
    - sqlc-only DB access (CLAUDE rule #2) with pool.Ping as sole exception
    - log/slog JSON handler initialized at startup; level from LOG_LEVEL env
    - Echo middleware order Recover -> RequestID -> Secure -> RequestLogger
    - context.WithTimeout(2s) wrapping pool.Ping in /healthz (CLAUDE rule #7)
    - signal.NotifyContext + e.Shutdown for graceful shutdown
    - SET LOCAL app.actor_id transactional pattern (documented in pool.go for Phase 3)
    - Tailwind 4 CSS-first config (`@import "tailwindcss"; @plugin "daisyui";`)
    - DaisyUI semantic-token discipline (no raw hex; UI-SPEC color rules)
key-files:
  created:
    - sqlc.yaml
    - internal/db/queries/healthcheck.sql
    - internal/db/generated/.gitkeep
    - internal/db/generated/db.go
    - internal/db/generated/models.go
    - internal/db/generated/querier.go
    - internal/db/generated/healthcheck.sql.go
    - internal/db/pool.go
    - internal/config/env.go
    - internal/web/styles/input.css
    - internal/web/layouts/base.templ
    - internal/web/layouts/base_templ.go
    - internal/web/pages/hello.templ
    - internal/web/pages/hello_templ.go
    - internal/web/static/.gitkeep
    - internal/web/static/htmx.min.js
    - internal/web/static/alpine.min.js
    - internal/web/static/app.css
    - cmd/agentcms/main.go
  modified:
    - go.mod
    - go.sum
decisions:
  - "sqlc.yaml uses sql_package: pgx/v5 with emit_pointers_for_null_types and emit_interface; dbgen package at internal/db/generated"
  - "pool.go documents the SET LOCAL app.actor_id pattern as a multi-paragraph package doc comment Phase 3 will find"
  - "MaxConns=20, MinConns=2, statement_timeout=10s — modest dev defaults; production tuning deferred"
  - "config.Load uses string-literal os.Getenv calls so .env coverage tests can grep them; LOG_LEVEL parses to slog.Level"
  - "Tailwind 4 CSS-first config (no tailwind.config.js); content auto-detected by tailwindcss-extra"
  - "Echo middleware order locked: Recover -> RequestID -> Secure -> RequestLogger(slog)"
  - "/healthz wraps pool.Ping in context.WithTimeout(2s) per CLAUDE rule #7 + T-1-20 mitigation"
  - "Graceful shutdown via signal.NotifyContext(SIGINT, SIGTERM) + e.Shutdown(5s ctx)"
  - "echo/v4 v4.15.2 (Pitfall 5: no echo/v5 or labstack/echox anywhere)"
metrics:
  duration_seconds: 1500
  completed_date: 2026-05-09
  tasks_completed: 4
  files_created: 19
  files_modified: 2
---

# Phase 01 Plan 04: Go Application Skeleton Summary

Wire the Go application end-to-end: sqlc config + healthcheck query, pgx pool wrapper with the locked Phase-3 SET LOCAL doc comment, stdlib env loader, Tailwind/DaisyUI hello page, and the Echo `main.go` that ties it together. After this plan, `go build ./cmd/agentcms` produces a working binary that serves `GET /` (DaisyUI hello-world via templ) and `GET /healthz` (pool.Ping with 2s deadline).

## What Landed

### Task 4.1 — sqlc config + healthcheck query (commit `a981ee0`)

- `sqlc.yaml` v2 targeting `engine: postgresql`, `sql_package: pgx/v5`, `package: dbgen`, `out: internal/db/generated`. Schema sourced from `internal/db/migrations` (sqlc reads up.sql for type knowledge). Emits json tags, an interface, and pointers-for-null-types for ergonomic Go shapes.
- `internal/db/queries/healthcheck.sql` defines `-- name: Ping :one\nSELECT 1::int AS one;` so sqlc has something to generate (the actual `/healthz` handler still uses `pool.Ping`, not this query — D-15 sole sqlc-bypass exception).
- `sqlc generate` succeeded against the full migration set (0000-0006 from Plans 01-01..01-03) without warnings.
- Generated files emitted: `db.go`, `models.go`, `querier.go`, `healthcheck.sql.go` — committed under `internal/db/generated/` per RESEARCH §Open Q1 recommendation.

### Task 4.2 — pgx pool wrapper + env loader (commit `b251abf`)

- `internal/db/pool.go`:
  - `NewPool(ctx, dsn)` parses with `pgxpool.ParseConfig`, sets `MaxConns=20`, `MinConns=2`, `MaxConnLifetime=30m`, `MaxConnIdleTime=5m`, `HealthCheckPeriod=1m`, `RuntimeParams["statement_timeout"]="10000"` (ms), and constructs the pool via `pgxpool.NewWithConfig`.
  - Package doc comment is multi-paragraph: locks the connection-identity rule (app connects as `agentcms_app`, never `postgres`), and embeds the **exact** `pgx.BeginFunc` + `SET LOCAL app.actor_id = $1` snippet for Phase 3 to mirror. This is the load-bearing handoff from Plan 01-03 (Pitfall 3).
  - Doc comment also restates CLAUDE rule #2: only this file and `/healthz`'s `pool.Ping` may bypass sqlc; everything else goes through `internal/db/generated`.
- `internal/config/env.go`:
  - `Config` struct with `DatabaseURL`, `PostgresHostPort`, `KEK`, `LogLevel` (typed `slog.Level`).
  - `Load()` reads via string-literal `os.Getenv` calls so the env-coverage test in Plan 01-05 can grep for them. Missing required keys (`DATABASE_URL`, `KEK`) return an error; `POSTGRES_HOST_PORT` defaults to `"5432"`; `LOG_LEVEL` parses to `slog.Level{Debug,Info,Warn,Error}` with a default of `info` and an explicit error for unknown values.
- `go get` added pgx/v5 v5.9.2, echo/v4 v4.15.0 (later upgraded to v4.15.2 by go mod tidy), templ v0.3.960. Verified `go.mod`/`go.sum` contain no `echo/v5` or `labstack/echox` (Pitfall 5).
- `go build ./internal/db ./internal/config` passes.

### Task 4.3 — Tailwind input CSS + base layout templ + hello page templ + static assets (commit `8bf0722`)

- `internal/web/styles/input.css`: literal two-line Tailwind 4 + DaisyUI 5 CSS-first config:
  ```
  @import "tailwindcss";
  @plugin "daisyui";
  ```
- `internal/web/layouts/base.templ`: `Base(title string)` component declaring `<!DOCTYPE html>`, `<html lang="en" data-theme="light">`, `<title>{ title }</title>`, `<link rel="stylesheet" href="/static/app.css"/>`, and `<body class="min-h-screen bg-base-200 flex items-center justify-center p-4">{ children... }</body>`. The `<body>` tag is required for templ's `--proxy` reload-script injection (CONTEXT D-04).
- `internal/web/pages/hello.templ`: `Hello()` component composes `@layouts.Base("agentcms — hello")` with a centered `card bg-base-100 shadow-md max-w-md w-full` containing the locked UI-SPEC copy (display heading "agentcms is up.", body "Phase 1 foundation: …", CTA `<a href="/healthz" class="btn btn-primary">Check health</a>`). Uses exactly one accent (`btn btn-primary`) per UI-SPEC color rules.
- `templ generate` (CLI v0.3.960) emits `base_templ.go` and `hello_templ.go`; both compile against `github.com/a-h/templ` (added to go.mod).
- `internal/web/static/app.css` built one-shot via `tailwindcss-extra` (v4.2.2 / DaisyUI 5.5.19) — 70KB stylesheet that resolves the `btn` and `btn-primary` DaisyUI classes used by the hello page. Committed for stable PR/CI baseline.
- HTMX 2.x (`htmx.min.js`, ~50KB) and Alpine 3.x (`alpine.min.js`, ~46KB) downloaded from unpkg and committed under `internal/web/static/` for Phase 6+ readiness.
- `internal/web/static/.gitkeep` keeps the directory tracked even if the regen output were wiped.

### Task 4.4 — Echo bootstrap (commit `5064d61`)

- `cmd/agentcms/main.go` (~125 lines):
  - `main()` calls `run()` and emits a single `slog.Error` + `os.Exit(1)` on failure (CLAUDE: no `log.Fatal` outside `main`).
  - `run()` loads config, sets `slog.SetDefault` to a JSON handler at `cfg.LogLevel`, opens a `db.NewPool` against `cfg.DatabaseURL`, builds an Echo instance with `HideBanner=true` (T-1-18), and registers the locked middleware stack `Recover -> RequestID -> Secure -> RequestLogger(slog)` (T-1-19 + RESEARCH §Open Q4).
  - `e.Static("/static", "internal/web/static")` matches the asset paths from Task 4.3.
  - `GET /` sets `Content-Type: text/html` (CONTEXT D-04) and renders `pages.Hello()` via `templ.Render(c.Request().Context(), c.Response().Writer)`.
  - `GET /healthz` wraps `pool.Ping` in `context.WithTimeout(c.Request().Context(), 2*time.Second)` (CLAUDE rule #7 + T-1-20). On Ping failure: 503 + `{"status":"degraded","db":"unreachable"}`. On success: 200 + `{"status":"ok","db":"ok"}` (UI-SPEC copy contract).
  - Server starts on `:8080` in a goroutine; `signal.NotifyContext(SIGINT, SIGTERM)` + `e.Shutdown(5s)` provides graceful shutdown.
  - One revive lint (unused-parameter on `LogValuesFunc`'s `c`) auto-fixed (Rule 1 trivially) by renaming to `_`. No other linter complaints.
- `go build -o /tmp/agentcms-build ./cmd/agentcms` passes; binary runs (verified via `--help` paths during plan execution).
- `golangci-lint run ./...` returns `0 issues` against the strict `.golangci.yml` (errcheck, govet, staticcheck, revive, gosec, sqlclosecheck, gofmt, goimports).

## Hard-Rule Enforcement

| Rule | How enforced |
| --- | --- |
| CLAUDE #1 secrets via env only | `internal/config/env.go` is the single env entry point; never logs secrets; `KEK` is read but unused in Phase 1 |
| CLAUDE #2 sqlc-only DB access | `pool.go` is the only `pgxpool.Pool` constructor; the only call on `*pgxpool.Pool` outside this file is `pool.Ping` in `/healthz` (D-15 exception). `grep -rE 'pool\.(Exec|Query|QueryRow)' internal/ cmd/` returns nothing in this plan's surface |
| CLAUDE #7 context deadlines on handlers | `c.Request().Context()` propagated everywhere; `/healthz` adds an explicit 2s timeout via `context.WithTimeout` |
| CLAUDE #8 never log secrets/prompts | slog request logger emits only method, uri, status, latency, request_id; `pool.go` errors wrap with `%w` and never include the DSN |
| CLAUDE style: slog only | `slog` is the only logger; no `fmt.Println` / `log.Printf` / `log.Fatal` outside `main` |
| CLAUDE style: gofmt/goimports | golangci-lint formatters pass clean |
| Pitfall 5 (echo/v5 drift) | `grep -rE 'echo/v5|labstack/echox' .` returns nothing across go.mod, go.sum, source |

## Threat Mitigations

- **T-1-18** Echo banner version leak — `e.HideBanner = true` in `cmd/agentcms/main.go`.
- **T-1-19** Default headers leak / clickjacking / no-nosniff — `middleware.Secure()` enabled (X-Frame-Options DENY, X-Content-Type-Options nosniff, X-XSS-Protection).
- **T-1-20** /healthz blocks indefinitely on wedged Postgres — `context.WithTimeout(2s)` on `pool.Ping`.
- **T-1-21** slog leaks DATABASE_URL/KEK in error contexts — request logger emits only allow-listed fields; `NewPool` wraps errors with `%w` without including the DSN.
- **T-1-22** Static asset path traversal — Echo `Static` mount delegates to clean-path file server; accepted control.
- **T-1-23** App connects as `postgres` superuser — `pool.go` doc comment locks the rule; Plan 01-05 will add the `current_user` integration check.
- **T-1-24** Direct `pool.Exec/Query` outside pool.go — Plan 01-05's `tests/grep_sqlc_only_test.go` is the regression guard; this plan ships nothing in violation.

## Critical Handoffs

### To Plan 01-05 (validation harness)

1. **Env-coverage test (`internal/config/env_test.go`)** — must scan `internal/` for `os.Getenv("…")` literals and assert every key is in `.env.example`. The 4 keys consumed by `internal/config/env.go` are `DATABASE_URL`, `POSTGRES_HOST_PORT`, `KEK`, `LOG_LEVEL`.
2. **Pool config test (`internal/db/pool_test.go`)** — assert `MaxConns=20`, `MinConns=2`, `RuntimeParams["statement_timeout"]="10000"` after `pgxpool.ParseConfig` plus the same overrides applied by `NewPool`.
3. **`tests/grep_sqlc_only_test.go`** — allow-list is exactly `internal/db/pool.go` (the only file holding `pgxpool.NewWithConfig` and ParseConfig); the only call site touching the pool externally is `cmd/agentcms/main.go`'s `pool.Ping` — which doesn't match the `Exec|Query|QueryRow` regex.
4. **Smoke test (`scripts/smoke-dev.sh`)** — boots `overmind start -f Procfile`, waits for :7331, curls `/`, greps response body for `btn btn-primary` (the locked UI-SPEC class string), kills overmind. The hello page contains the literal class string `btn btn-primary` in `internal/web/pages/hello.templ`.
5. **Healthz smoke** — curl `:8080/healthz`; expect 200 `{"status":"ok","db":"ok"}` when the docker-compose Postgres is reachable; 503 `{"status":"degraded","db":"unreachable"}` otherwise.
6. **Static mount path** — `e.Static("/static", "internal/web/static")` is rooted at the repo working directory; smoke scripts must `cd` to the repo root before launching the binary.

### To Phase 3 (capabilities + actor identity)

`internal/db/pool.go`'s package doc comment is the canonical reference: every Phase 3 handler that touches RLS-protected tables MUST wrap its work in `pgx.BeginFunc` and call `tx.Exec(ctx, "SET LOCAL app.actor_id = $1", actorID.String())` first. Bare `SET` leaks across pool checkouts (Pitfall 3). The 5 RLS scaffold policies from Plan 01-03 read this GUC.

### To Phase 6 (admin UI)

`internal/web/layouts/base.templ` and `internal/web/pages/hello.templ` are the canonical patterns: layouts in `internal/web/layouts/`, pages in `internal/web/pages/`, reusable primitives (none yet) in `internal/web/components/`. DaisyUI semantic tokens only — never raw hex (UI-SPEC color rules).

## Verification Status

Local automated checks performed:

- `go build ./cmd/agentcms` — passes; produces a working binary.
- `templ generate` — passes; emits `_templ.go` files for `base.templ` and `hello.templ`.
- `sqlc generate` — passes against the full migration set; emits db.go/models.go/querier.go/healthcheck.sql.go in `internal/db/generated/`.
- `golangci-lint run ./...` — passes (0 issues) under the strict `.golangci.yml`.
- `tailwindcss-extra -i internal/web/styles/input.css -o internal/web/static/app.css` — produces 70KB stylesheet with DaisyUI classes resolved.
- `grep -rE 'echo/v5|labstack/echox' .` — empty (Pitfall 5).
- `grep -rE 'pool\.(Exec|Query|QueryRow)' internal/ cmd/` — empty (only allow-listed `pool.Ping` is present, which doesn't match).

Live runtime verification (deferred to Plan 01-05's smoke + integration tests):

1. `task dev` boots overmind; `:7331` serves the rendered hello page with DaisyUI styles.
2. `:7331/healthz` returns 200 against the docker-compose Postgres.
3. Manual: edit `hello.templ`, observe a single rebuild via air (no `_templ.go` loop — RESEARCH Pitfall 1).

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] revive unused-parameter on `LogValuesFunc`**
- **Found during:** Task 4.4 verification (`golangci-lint run`)
- **Issue:** The `LogValuesFunc` callback declared a named `c echo.Context` parameter that the body did not reference, triggering revive's `unused-parameter` rule.
- **Fix:** Renamed the parameter to `_` (Go idiom for explicitly unused).
- **Files modified:** `cmd/agentcms/main.go`
- **Commit:** `5064d61` (folded into the same task commit since fix happened pre-commit)

No other deviations — the plan's locked code blocks were copied verbatim, dependencies pinned per RESEARCH, and the `tailwindcss-extra` workaround for DaisyUI (Pitfall 2) used as documented. `go mod tidy` upgraded `echo/v4` from the planned v4.15.0 to v4.15.2 (latest patch); minor patch-level resolution within the v4 line, no API impact.

## Tooling Installed During Plan Execution

These were prerequisites for the verification gates and were installed into `$HOME/go/bin` during plan execution (Plan 01-01 declared the `tools:install` Taskfile entry but the executor environment did not have them yet):

- `sqlc` v1.31.1 (`go install github.com/sqlc-dev/sqlc/cmd/sqlc@latest`)
- `templ` v0.3.960 CLI (`go install github.com/a-h/templ/cmd/templ@v0.3.960`)
- `golangci-lint` v2.12.2 (`go install github.com/golangci/golangci-lint/v2/cmd/golangci-lint@latest`)
- `tailwindcss-extra` v4.2.2 (one-shot binary at `/tmp/tw-extra` for app.css generation; `task tools:install` does not yet manage this — Plan 01-05 may want to extend `tools:install` to fetch the binary)

Documented here as a side-effect of the plan; not committed artifacts.

## Commits

- `a981ee0` feat(01-04): add sqlc config + healthcheck query + generated dbgen package
- `b251abf` feat(01-04): add pgx pool wrapper + stdlib env loader
- `8bf0722` feat(01-04): add Tailwind input CSS, base layout templ, hello page templ, static assets
- `5064d61` feat(01-04): wire Echo bootstrap with config, pgx pool, templ render, /healthz

## Self-Check: PASSED

Files verified to exist:
- FOUND: sqlc.yaml
- FOUND: internal/db/queries/healthcheck.sql
- FOUND: internal/db/generated/db.go
- FOUND: internal/db/generated/models.go
- FOUND: internal/db/generated/querier.go
- FOUND: internal/db/generated/healthcheck.sql.go
- FOUND: internal/db/pool.go
- FOUND: internal/config/env.go
- FOUND: internal/web/styles/input.css
- FOUND: internal/web/layouts/base.templ
- FOUND: internal/web/layouts/base_templ.go
- FOUND: internal/web/pages/hello.templ
- FOUND: internal/web/pages/hello_templ.go
- FOUND: internal/web/static/htmx.min.js
- FOUND: internal/web/static/alpine.min.js
- FOUND: internal/web/static/app.css
- FOUND: cmd/agentcms/main.go

Commits verified to exist: a981ee0, b251abf, 8bf0722, 5064d61.
