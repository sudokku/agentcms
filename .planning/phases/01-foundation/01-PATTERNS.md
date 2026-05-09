# Phase 1: Foundation - Pattern Map

**Mapped:** 2026-05-09
**Files analyzed:** 27 (all new — greenfield)
**Analogs found:** 0 / 27 in-repo; canonical external references provided per file

> **Greenfield notice.** The repo at the time of mapping contains only `CLAUDE.md`, `PROJECT.md`, and the `.planning/` artifacts. There is no Go source, no migrations, no templ components, no tooling config. **Every file in this phase has no in-repo analog.** Each entry below points to the canonical external reference (URL or RESEARCH.md pattern section) the executor must mirror, plus the locked-decision constraints from CONTEXT.md.
>
> Phase 1's outputs become the analogs for Phase 2+. Wherever a Phase 2+ generator or component will need to follow a Phase 1 file, the file is flagged "**establishes pattern for downstream phases**".

## File Classification

### Tooling & Orchestration

| New File | Role | Data Flow | Closest Analog | Match Quality |
|----------|------|-----------|----------------|---------------|
| `Taskfile.yml` | task runner config | batch | none in-repo | GREENFIELD — taskfile.dev docs + RESEARCH §Standard Stack |
| `Procfile` | process orchestrator manifest | event-driven (process supervision) | none | GREENFIELD — RESEARCH Pattern 1 + CONTEXT D-02 |
| `.air.toml` | hot-reload watcher config | file-I/O (FS watch) | none | GREENFIELD — RESEARCH Pattern 1 + a-h/templ#596 |
| `.mcp.json` | MCP server registry | config | none | GREENFIELD — RESEARCH Pattern 5 + CONTEXT D-16 |
| `.golangci.yml` | linter config | config | none | GREENFIELD — golangci-lint v2 docs + CONTEXT D-13 |
| `sqlc.yaml` | code generator config | config | none | GREENFIELD — RESEARCH Pattern 2 |
| `docker-compose.yml` | dev infra orchestration | config | none | GREENFIELD — RESEARCH §Architectural Map + CONTEXT D-05/D-06 |
| `.env.example` | secret/config template | config | none | GREENFIELD — CONTEXT Discretion + CLAUDE.md hard rule #1 |
| `.gitignore` | VCS config | config | none | GREENFIELD — standard Go + this project's tmp/, .env, generated |
| `go.mod` / `go.sum` | Go module manifest | config | none | GREENFIELD — `go mod init` |

### Application Code (Go)

| New File | Role | Data Flow | Closest Analog | Match Quality |
|----------|------|-----------|----------------|---------------|
| `cmd/agentcms/main.go` | HTTP server entrypoint | request-response | none | GREENFIELD — RESEARCH Pattern 6 (Echo + templ) |
| `internal/config/env.go` | env-var loader | config-load | none | GREENFIELD — stdlib `os.Getenv` only (RESEARCH §Don't Hand-Roll) |
| `internal/config/env_test.go` | unit test (env coverage) | test | none | GREENFIELD — RESEARCH §Validation Architecture |
| `internal/config/mcp_json_test.go` | unit test (.mcp.json shape) | test | none | GREENFIELD — RESEARCH §Validation Architecture |
| `internal/db/pool.go` | pgx pool wrapper | request-response (DB conn) | none | GREENFIELD — Context7 `/jackc/pgx` `pgxpool.NewWithConfig` |
| `internal/db/pool_test.go` | unit test (pool config defaults) | test | none | GREENFIELD — RESEARCH §Validation Architecture |
| `internal/web/views/index.templ` | templ component (hello-world) | request-response (SSR) | none | GREENFIELD — templ.guide + DaisyUI 5 docs |
| `internal/web/views/layout.templ` | templ layout primitive | request-response (SSR) | none | GREENFIELD — templ.guide composition pattern |
| `internal/web/styles/input.css` | Tailwind 4 entry CSS | build-input | none | GREENFIELD — daisyui.com/docs/install (`@import "tailwindcss"; @plugin "daisyui";`) |

### Database — Migrations (golang-migrate format)

| New File | Role | Data Flow | Closest Analog | Match Quality |
|----------|------|-----------|----------------|---------------|
| `internal/db/migrations/0000_app_role.{up,down}.sql` | migration (role) | DDL | none | GREENFIELD — postgresql.org docs + CONTEXT D-06 |
| `internal/db/migrations/0001_actors_sponsorships.{up,down}.sql` | migration (table DDL) | DDL | none | GREENFIELD — PROJECT.md §schema |
| `internal/db/migrations/0002_content_types_schema_definitions.{up,down}.sql` | migration (table DDL) | DDL | none | GREENFIELD — PROJECT.md §schema |
| `internal/db/migrations/0003_content_capabilities.{up,down}.sql` | migration (table DDL) | DDL | none | GREENFIELD — PROJECT.md §schema |
| `internal/db/migrations/0004_audit_log_partitioned.{up,down}.sql` | migration (partitioned table) | DDL | none | GREENFIELD — RESEARCH Pattern 3 |
| `internal/db/migrations/0005_rls_policies.{up,down}.sql` | migration (RLS policies) | DDL | none | GREENFIELD — RESEARCH Pattern 4 |
| `internal/db/migrations/0006_grants.{up,down}.sql` | migration (grants/revokes) | DDL | none | GREENFIELD — RESEARCH Pattern 3 §grants |

### Database — Queries (sqlc input)

| New File | Role | Data Flow | Closest Analog | Match Quality |
|----------|------|-----------|----------------|---------------|
| `internal/db/queries/healthcheck.sql` | sqlc query (trivial probe) | request-response | none | GREENFIELD — RESEARCH Pattern 2 §Phase 1 has no real queries |

### Tests / Smoke Scripts

| New File | Role | Data Flow | Closest Analog | Match Quality |
|----------|------|-----------|----------------|---------------|
| `tests/grep_sqlc_only_test.go` | static-analysis test (DB-04 enforcement) | test | none | GREENFIELD — RESEARCH §Wave 0 Gaps |
| `tests/migrations_test.go` (build tag `integration`) | integration test (table set + RLS + grants) | test | none | GREENFIELD — RESEARCH §Wave 0 Gaps |
| `scripts/smoke-dev.sh` | dev-loop smoke | test | none | GREENFIELD — RESEARCH §Validation Architecture |
| `scripts/smoke-db.sh` | DB lifecycle smoke | test | none | GREENFIELD — RESEARCH §Validation Architecture |
| `scripts/smoke-migrate.sh` | up/down/up smoke | test | none | GREENFIELD — RESEARCH §Validation Architecture |

## Pattern Assignments

### `cmd/agentcms/main.go` (HTTP server entrypoint, request-response)

**Analog:** GREENFIELD — no in-repo analog.
**Canonical reference:** RESEARCH.md §Pattern 6 (Echo + templ render); Context7 `/labstack/echo` v4.15.0; templ.guide.

**Imports pattern (mirror exactly):**
```go
import (
    "context"
    "log/slog"
    "net/http"
    "os"

    "github.com/labstack/echo/v4"
    "github.com/labstack/echo/v4/middleware"
    "<module>/internal/db"
    "<module>/internal/web/views"
)
```

**Bootstrap pattern:** see RESEARCH §Pattern 6 lines 463–512. Required elements:
- `slog` only for logging (CLAUDE.md style rule); no `fmt.Println` / `log.Printf`.
- `e.HideBanner = true` (RESEARCH §Security: V14 / banner version leak).
- Middleware order: `Recover()`, `RequestID()`, `Secure()`, `RequestLoggerWithConfig{... LogValuesFunc -> slog.Info}` (RESEARCH §Open Question 4 recommendation).
- `e.Static("/static", "internal/web/static")` — matches the Procfile-locked path (NOT PROJECT.md §12's repo-root `static/`).
- `GET /` — `Content-Type: text/html` header set explicitly (CONTEXT D-04 requires this for templ proxy injection).
- `GET /healthz` — uses `pool.Ping(c.Request().Context())`. **This is the sole sqlc-bypass exception** (CONTEXT D-15, CLAUDE rule #2).
- Hard import constraint: `github.com/labstack/echo/v4` — never `echo/v5` (RESEARCH Pitfall 5).

**Establishes pattern for downstream phases:** All later HTTP handlers copy this middleware stack and slog logger configuration.

---

### `internal/config/env.go` (env-var loader, config-load)

**Analog:** GREENFIELD.
**Canonical reference:** RESEARCH.md §Don't Hand-Roll — stdlib `os.Getenv` only. No viper/koanf.

**Pattern requirements:**
- One typed `Config` struct populated from `os.Getenv` calls.
- Required keys (CONTEXT Discretion, locked minimum): `DATABASE_URL`, `POSTGRES_HOST_PORT`, `KEK` (Phase 3 placeholder), `LOG_LEVEL`.
- Validate-on-load: missing required vars return error; do not `log.Fatal` outside `main` (CLAUDE style rule).
- Every `os.Getenv("X")` call must be discoverable by the `internal/config/env_example_test.go` test — keep them as string literals, not constructed names.

**Establishes pattern:** All later phases add env keys here (no second config package).

---

### `internal/db/pool.go` (pgx pool wrapper, request-response)

**Analog:** GREENFIELD.
**Canonical reference:** Context7 `/jackc/pgx` `pgxpool.ParseConfig` + `pgxpool.NewWithConfig`. RESEARCH §Pattern 6 + Pitfall 3.

**Pattern requirements:**
- Single exported `NewPool(ctx context.Context, dsn string) (*pgxpool.Pool, error)`.
- Use `pgxpool.ParseConfig(dsn)` then mutate `cfg.MaxConns`, `cfg.MaxConnLifetime`, and add `cfg.ConnConfig.RuntimeParams["statement_timeout"]` (Assumption A4 says pgxpool defaults are fine; document chosen value).
- File-level comment block MUST document:
  1. App connects as `agentcms_app`, never `postgres` (RESEARCH §Security threat patterns).
  2. **Phase 3 must use `SET LOCAL app.actor_id = ...` inside an explicit transaction** — never bare `SET` (RESEARCH Pitfall 3). Include the snippet from RESEARCH lines 424–433 as a doc comment for Phase 3 to find.
- Provide `Ping(ctx)` passthrough or rely on `*pgxpool.Pool.Ping` directly — handler in `main.go` calls it.
- This file's `pool.Exec/Query` is **forbidden** outside this file and `/healthz`'s `Ping` (CLAUDE rule #2 + DB-04 grep test).

**Establishes pattern:** Phase 3+ wraps this pool in transaction helpers that set `app.actor_id`.

---

### `internal/web/views/index.templ` + `layout.templ` (templ component, request-response)

**Analog:** GREENFIELD.
**Canonical reference:** templ.guide (https://templ.guide/syntax-and-usage/components); DaisyUI 5 `@plugin` docs (https://daisyui.com/docs/install/).

**Pattern requirements:**
- Component must produce `<html><body>...</body></html>` with a real `<body>` tag (CONTEXT D-04 — templ proxy injects reload script before `</body>`).
- Use at least one DaisyUI class string visibly (e.g., `class="btn btn-primary"`) so the smoke test (`scripts/smoke-dev.sh`) can grep for it and confirm the Tailwind→DaisyUI pipeline resolved.
- Reference `/static/app.css` via `<link rel="stylesheet" href="/static/app.css">` (matches Echo `e.Static("/static", "internal/web/static")` mount).
- File header comment: NOT a `// Code generated…` file (those are reserved for Phase 2 generators). Manually authored.

**Establishes pattern:** Phase 6 admin UI components copy this layout shape and DaisyUI usage.

---

### `internal/web/styles/input.css` (Tailwind 4 entry, build-input)

**Analog:** GREENFIELD.
**Canonical reference:** https://daisyui.com/docs/install/cli/ (CSS-first config, Tailwind 4 + DaisyUI 5).

**Required content (mirror exactly):**
```css
@import "tailwindcss";
@plugin "daisyui";
```

**Critical:** must be built by `tailwindcss-extra` (not upstream `tailwindcss`) — RESEARCH Pitfall 2. Output goes to `internal/web/static/app.css`.

---

### Migration files (`internal/db/migrations/*.sql`, DDL)

**Analog:** GREENFIELD.
**Canonical reference:** Context7 `/golang-migrate/migrate` (sequential file naming `NNNN_description.{up,down}.sql`); RESEARCH §Pattern 3 (partitioning); §Pattern 4 (RLS).

**Naming convention (locks for all future phases):** `NNNN_snake_case_description.up.sql` and `NNNN_snake_case_description.down.sql`. Phase 1 occupies 0000–0006.

**Per-file required content:**

- **`0000_app_role.up.sql`** — `CREATE ROLE agentcms_app LOGIN PASSWORD '...';` (password from env at migrate time, or use `NOINHERIT NOSUPERUSER`). `down.sql`: `DROP ROLE agentcms_app;`.
- **`0001_actors_sponsorships.up.sql`** — `actors` (`id uuid PK`, `actor_type` discriminator, `role` nullable for non-humans per CLAUDE rule #5 enabled), `sponsorships` (FK actor→actor). `down.sql`: `DROP TABLE` reverse order.
- **`0002_content_types_schema_definitions.up.sql`** — `content_types`, `schema_definitions` (Phase 2 will populate behavior; Phase 1 just creates tables matching PROJECT.md schema sketch).
- **`0003_content_capabilities.up.sql`** — `content`, `capabilities`. **No FK to `actors` for `audit_log` yet** — that table arrives in 0004.
- **`0004_audit_log_partitioned.up.sql`** — copy verbatim from RESEARCH §Pattern 3 lines 312–355. Critical: `PRIMARY KEY (created_at, id)` (partition key MUST be in PK); `prompt_hash text` (NEVER raw prompts, CLAUDE rule #8); pre-create current month + 3 forward via DO block; partition naming `audit_log_YYYY_MM`. `down.sql`: `DROP TABLE audit_log CASCADE;` (RESEARCH Pitfall 7).
- **`0005_rls_policies.up.sql`** — copy verbatim from RESEARCH §Pattern 4 lines 374–419. `ENABLE ROW LEVEL SECURITY` + `FORCE ROW LEVEL SECURITY` on `content` and `audit_log`. Scaffold policies referencing `current_setting('app.actor_id', true)`. `down.sql`: `DROP POLICY` + `DISABLE ROW LEVEL SECURITY`.
- **`0006_grants.up.sql`** — copy from RESEARCH §Pattern 3 lines 358–367. `GRANT SELECT, INSERT ON audit_log` + **explicit `REVOKE UPDATE, DELETE, TRUNCATE`** (CLAUDE rule, CONTEXT D-10). Add `ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE UPDATE, DELETE ON TABLES FROM agentcms_app` (RESEARCH Pitfall 4 mitigation). Standard SELECT/INSERT/UPDATE/DELETE on the other 6 tables.

**Establishes pattern:** Every future migration follows the `NNNN_description.{up,down}.sql` shape with a matching `down.sql`. Phase 4's River cron creates new partitions that **MUST re-issue GRANT/REVOKE** (RESEARCH Pitfall 4 — flagged in Phase 1 → Phase 4 handoff).

---

### `internal/db/queries/healthcheck.sql` (sqlc query, request-response)

**Analog:** GREENFIELD.
**Canonical reference:** docs.sqlc.dev query annotations; RESEARCH §Pattern 2.

**Required content:**
```sql
-- name: Ping :one
SELECT 1::int;
```

This satisfies `task sqlc` (must succeed even though Phase 1 has no real queries). Establishes the sqlc query-file convention for Phase 2+. Note: the actual `/healthz` handler still uses `pool.Ping`, not this query (D-15) — but sqlc must have something to generate.

---

### `Taskfile.yml` (task runner)

**Analog:** GREENFIELD.
**Canonical reference:** taskfile.dev v3 schema; CONTEXT D-11 (locked task list).

**Required tasks (locked names):** `dev`, `sqlc`, `templ`, `lint`, `test`, `migrate:up`, `migrate:down`, `db:reset`, `gen` (`sqlc` + `templ`), `bootstrap` (Phase 3 placeholder + Phase 1 tool installer per RESEARCH §Environment Availability).

**Required behavior:**
- `dev` → `overmind start` (CONTEXT D-01).
- `sqlc` and `templ` are manual one-shots (CONTEXT D-12); no watcher form outside `dev`.
- `migrate:up` / `migrate:down` invoke `migrate -database "$DATABASE_URL" -path internal/db/migrations up`/`down`.
- `lint` runs `golangci-lint run` against `.golangci.yml`.
- `test` runs `go test ./... -race -count=1` plus the smoke scripts (RESEARCH §Validation Architecture).

---

### `Procfile` (process orchestrator)

**Analog:** GREENFIELD.
**Canonical reference:** RESEARCH §Pattern 1; CONTEXT D-02.

**Required lines (locked):**
```
templ:    templ generate --watch --proxy="http://localhost:8080" --proxybind="0.0.0.0" --proxyport=7331 --open-browser=false
air:      air -c .air.toml
tailwind: tailwindcss-extra -i ./internal/web/styles/input.css -o ./internal/web/static/app.css --watch
gopls:    gopls -mcp.listen=localhost:8092
```

**Open recommendation from RESEARCH (planner's call):** drop `--notify-proxy` from `templ:` line (research lines 281); add a separate `sync:` line with a watcher for CSS-change notifications, OR accept the redundant `--notify-proxy` per CONTEXT D-02 verbatim. CONTEXT D-02 includes `--notify-proxy` — **prefer CONTEXT verbatim and document the redundancy in a comment.**

**Critical:** `gopls -mcp.listen` MUST be `localhost:8092`, never `0.0.0.0:*` or random port (RESEARCH Pitfalls 6 + RCE concern).

---

### `.air.toml` (hot-reload watcher)

**Analog:** GREENFIELD.
**Canonical reference:** RESEARCH §Pattern 1 lines 254–270; a-h/templ#596.

**Mandatory locked-by-CONTEXT D-03 content:**
```toml
[build]
  exclude_regex = [".*_templ\\.go$", ".*_test\\.go$"]
  exclude_dir = ["tmp", "internal/db/generated", "internal/web/static", "node_modules", "vendor", ".git"]
```

**Discretion (planner picks within RESEARCH defaults):** `cmd`, `bin`, `delay`, `include_ext`, `tmp_dir`, `clean_on_exit`. Use values from RESEARCH Pattern 1.

**Verification step:** Phase plan MUST include "touch a `.templ` file, observe exactly one rebuild" as a discrete check (RESEARCH Pitfall 1 — single highest risk).

---

### `.mcp.json` (MCP server registry)

**Analog:** GREENFIELD.
**Canonical reference:** RESEARCH §Pattern 5.

**Required keys (CONTEXT D-16):** `context7`, `gopls`, `godoc-mcp`. Mirror RESEARCH lines 440–457 verbatim, with the caveat from Assumption A2: verify `godoc-mcp` invocation (npx vs `go run github.com/yikakia/godoc-mcp-server@latest`) before committing. `gopls` entry MUST point to `http://localhost:8092/sse` to match the Procfile.

---

### `sqlc.yaml`

**Analog:** GREENFIELD.
**Canonical reference:** RESEARCH §Pattern 2 lines 285–302. Mirror verbatim. Key choices (locked): `sql_package: "pgx/v5"`, `out: "internal/db/generated"`, `package: "dbgen"`, `schema: "internal/db/migrations"` (sqlc reads `up.sql` for schema knowledge).

---

### `docker-compose.yml`

**Analog:** GREENFIELD.
**Canonical reference:** Postgres 17 official image docs; CONTEXT D-05/D-06.

**Required:**
- Single `postgres` service, image `postgres:17`.
- Named volume `agentcms_pgdata`.
- Port mapping: `${POSTGRES_HOST_PORT:-5432}:5432`.
- Superuser `postgres` only — `agentcms_app` is created by migration 0000.
- Healthcheck: `pg_isready -U postgres` so `task test` smoke scripts can wait on it.

**Discretion:** exact tag (`17` vs `17.4`), healthcheck interval/timeout/retries values.

---

### `.env.example`

**Analog:** GREENFIELD.
**Canonical reference:** CONTEXT Discretion + CLAUDE rule #1.

**Required keys (locked minimum):** `DATABASE_URL`, `POSTGRES_HOST_PORT`, `KEK`, `LOG_LEVEL`. Add `CONTEXT7_API_KEY` to match `.mcp.json` interpolation. Values are placeholders only (`KEK=replace-me-phase3`). **Never commit a real `.env`** (CLAUDE rule #1 + RESEARCH §Security).

---

### `.golangci.yml`

**Analog:** GREENFIELD.
**Canonical reference:** golangci-lint v2 docs; CONTEXT D-13.

**Required enabled linters (locked):** `errcheck`, `govet`, `staticcheck`, `revive`, `gosec`, `sqlclosecheck`, plus `gofmt` and `goimports` formatters. CI fails on any.

---

### `.gitignore`

**Analog:** GREENFIELD.
**Canonical reference:** standard Go `.gitignore` + project-specific.

**Must include:** `.env`, `tmp/`, `*.test`, `coverage.out`, `.DS_Store`. **Open question (RESEARCH §Open Q1):** whether to ignore `internal/db/generated/`. **Recommendation: do NOT ignore** — commit generated code so PRs surface sqlc behavior changes (RESEARCH §Open Q1 recommendation). Same for `internal/web/static/app.css` if planner wants reproducible CSS in PRs (planner's call).

---

### Test files

#### `internal/config/env_test.go` + `internal/config/mcp_json_test.go` + `internal/db/pool_test.go`

**Analog:** GREENFIELD.
**Canonical reference:** Go stdlib `testing`. RESEARCH §Validation Architecture.

**Patterns:**
- `env_test.go::TestEnvExampleCovers` — parses `.env.example`, scans `internal/` for `os.Getenv("...")` literals, asserts every key referenced is present in `.env.example`. Establishes the env-coverage convention for all later phases.
- `mcp_json_test.go::TestMcpJsonShape` — `json.Unmarshal` `.mcp.json`, assert top-level `mcpServers` map contains keys `context7`, `gopls`, `godoc-mcp`.
- `pool_test.go::TestPoolConfig` — calls `NewPool` with a fake DSN (or `pgxpool.ParseConfig` directly), asserts `MaxConns` and `RuntimeParams["statement_timeout"]` are non-default.

#### `tests/grep_sqlc_only_test.go`

**Analog:** GREENFIELD.
**Canonical reference:** RESEARCH §Wave 0 Gaps (DB-04 enforcement).

**Pattern:** `go test`-shaped wrapper that shells `git grep -nE 'pool\.(Exec|Query|QueryRow)' internal/ cmd/` and asserts only the allowed exception locations appear (`internal/db/pool.go` and the `/healthz` `pool.Ping` site). Establishes the static-analysis-as-test pattern.

#### `tests/migrations_test.go` (build tag `integration`)

**Analog:** GREENFIELD.
**Canonical reference:** RESEARCH §Validation Architecture; CONTEXT DB-01..DB-05.

**Pattern:** With `//go:build integration` tag. Connects to docker-compose Postgres on a known DSN (RESEARCH §Open Q5 — shared docker-compose, not testcontainers, in Phase 1). Applies all migrations. Asserts:
1. 7 expected tables exist (DB-01).
2. `audit_log` is partitioned via `pg_partitioned_table` (DB-02).
3. `pg_class.relrowsecurity = true` for `content` and `audit_log` (DB-03).
4. As `agentcms_app`, attempting `UPDATE audit_log SET action='x'` returns ERROR 42501 (DB-02).
5. Cycle: `down` → 0 expected tables → `up` again → 7 tables (RESEARCH Pitfall 7 verification).

#### `scripts/smoke-{dev,db,migrate}.sh`

**Analog:** GREENFIELD.
**Canonical reference:** RESEARCH §Validation Architecture lines 632–636.

**Patterns:** Bash scripts. `smoke-dev.sh` boots `overmind start -f Procfile` in background, sleeps for readiness (or polls `:7331`), curls `http://localhost:7331/`, greps response for a known DaisyUI class string, kills overmind. `smoke-db.sh` runs `docker-compose up -d postgres`, waits on healthcheck, `psql \dt`. `smoke-migrate.sh` does up/down/up cycle.

## Shared Patterns

### Logging
**Source:** stdlib `log/slog` (CLAUDE.md style rule).
**Apply to:** every Go file that logs. Forbid `fmt.Println`, `log.Printf`, `log.Fatal` outside `main`.
**Initialization site:** `cmd/agentcms/main.go` sets `slog.SetDefault(slog.New(slog.NewJSONHandler(os.Stderr, &slog.HandlerOptions{Level: levelFromEnv()})))` early in `main`.

### Error handling
**Source:** Go standard practice + CLAUDE.md style.
**Apply to:** every function that can fail.
**Pattern:** return `error` up the stack; wrap with `fmt.Errorf("context: %w", err)`. No panics outside `main`. No `log.Fatal` outside `main`.

### Secrets handling
**Source:** CLAUDE.md hard rule #1; RESEARCH §Security.
**Apply to:** `internal/config/env.go`, `.env.example`, `.gitignore`, `.mcp.json` (env interpolation only — never literal keys).
**Pattern:** read from env; never log; `.env` always in `.gitignore`; CI grep for `KEK=` outside `.env.example` (planner may add a CI step).

### DB access
**Source:** CLAUDE.md hard rule #2; CONTEXT D-15 (sole exception).
**Apply to:** every Go file that touches Postgres.
**Pattern:** call sqlc-generated functions only. The `/healthz` handler's `pool.Ping` is the **only** Phase 1 exception. Enforced by `tests/grep_sqlc_only_test.go`.

### Migration file naming
**Source:** golang-migrate file source convention.
**Apply to:** every future migration in this project.
**Pattern:** `NNNN_snake_case_description.up.sql` + matching `.down.sql`. Sequential, zero-padded to 4 digits.

### Tooling MCP usage (process discipline, not code)
**Source:** CLAUDE.md "Hard rule: Context7 before unfamiliar APIs."
**Apply to:** every plan that introduces a templ, echo, sqlc, pgx, htmx, alpine, river, mcp, or AI-SDK API call.
**Pattern:** `mcp__context7__*` lookup BEFORE writing the call. Phase 1 implementers must consult the canonical URLs in CONTEXT §canonical_refs before writing the relevant file.

## No Analog Found

All Phase 1 files are greenfield — see file table above. Each is keyed to a canonical external reference (RESEARCH.md pattern section or upstream URL). Phase 2+ planners should treat the Phase 1 outputs themselves as the in-repo analogs going forward.

## Metadata

**Analog search scope:** entire repo root and subdirectories.
**Files scanned:** 4 (`CLAUDE.md`, `PROJECT.md`, `.planning/phases/01-foundation/01-CONTEXT.md`, `01-RESEARCH.md`). No source files exist.
**Pattern extraction date:** 2026-05-09
**Greenfield handling:** per-file canonical-reference fallback, in lieu of in-repo excerpts.

## PATTERN MAPPING COMPLETE
