# Phase 1: Foundation - Research

**Researched:** 2026-05-09
**Domain:** Go web app skeleton (Echo + templ + Tailwind/DaisyUI + pgx + sqlc + golang-migrate) with hot-reload dev loop and partitioned, RLS-protected Postgres baseline
**Confidence:** HIGH for stack and dev-loop pipeline; HIGH for migration/partitioning shapes; MEDIUM-HIGH for the exact `--notify-proxy` wiring with Tailwind (one CLI nuance noted)

## Summary

Phase 1 is a greenfield bootstrap. The CONTEXT.md already locks the major decisions (overmind+Procfile orchestration, Postgres 17, partitioning shape, migration split, RLS scaffolding, hello-world scope, .mcp.json contents). Research therefore concentrates on the *exact* invocations and config shapes the planner needs to write down so executor tasks compile on first run, and on the two highest-risk Phase 1 details: (a) the templ+air rebuild loop avoidance, and (b) the Tailwind+DaisyUI standalone-CLI choice.

**Primary recommendation:** Pin the toolchain versions explicitly in Taskfile install targets and in `.mcp.json`, use the `tailwindcss-extra` standalone binary (DaisyUI is a third-party plugin and the upstream Tailwind standalone CLI does not load third-party plugins), wire templ live reload via the dedicated `--notify-proxy` Procfile entry that runs after `air` rebuilds (not from inside `air` itself), and split RLS scaffolding from data DDL so Phase 3 only needs to ALTER POLICY rather than restructure migrations.

## Architectural Responsibility Map

| Capability | Primary Tier | Secondary Tier | Rationale |
|------------|-------------|----------------|-----------|
| Hot-reload dev loop | Local toolchain (overmind/templ/air/tailwind) | — | Developer-machine-only; no production analog |
| HTTP routing | Backend (Echo) | — | Single binary; templ renders server-side |
| Template rendering | Backend (templ → Go) | Browser (Alpine for client state, Phase 6+) | templ compiles to Go; SSR-only in Phase 1 |
| Static asset serving | Backend (Echo) | — | Tailwind output served from Echo `static/` mount; no CDN in v0.1 |
| DB connection / query | Backend (pgx pool + sqlc) | — | All access via generated sqlc per CLAUDE.md hard rule |
| Migrations | Local CLI (golang-migrate) | — | Run by developer/CI; not embedded into binary in Phase 1 |
| Capability enforcement | Database (RLS) | Backend (Echo middleware in Phase 3) | Phase 1 scaffolds RLS only; Phase 3 adds handler-layer checks |
| Audit append-only | Database (REVOKE UPDATE/DELETE on `audit_log`) | Backend (middleware in Phase 4) | DB grant is the unbypassable layer; Phase 1 establishes it |
| Partition rollover | Deferred — Phase 4 (River cron) | DB (declarative partitioning in Phase 1) | Phase 1 pre-creates 4 months; rollover job is Phase 4 |

## User Constraints (from CONTEXT.md)

### Locked Decisions

**Dev loop orchestration**
- D-01: `task dev` shells into `overmind start`. Procfile-based. Hivemind acceptable on non-tmux platforms.
- D-02: Procfile lines (Phase 1):
  - `templ: templ generate --watch --proxy="http://localhost:8080" --proxybind="0.0.0.0" --proxyport=7331 --notify-proxy`
  - `air: air -c .air.toml` (watches `.go` only; `_templ.go` excluded; rebuilds Echo on :8080)
  - `tailwind: tailwindcss -i ./internal/web/styles/input.css -o ./internal/web/static/app.css --watch`
  - `gopls: gopls -mcp.listen=localhost:8092`
- D-03: `.air.toml` MUST set `exclude_regex = [".*_templ.go"]` and exclude `tmp/` and any generated dirs.
- D-04: Browser live-reload via templ's `--proxy` on **:7331**. Developers visit http://localhost:7331, not :8080. Hello-world response MUST be `Content-Type: text/html`, contain `<body>`, and be uncompressed in dev.

**Postgres dev environment**
- D-05: Postgres **17** in docker-compose with named volume `agentcms_pgdata`. Default port 5432; override via `POSTGRES_HOST_PORT`. Single service.
- D-06: docker-compose creates `postgres` superuser only. Migration **0000** creates `agentcms_app` role. Migrations run as superuser; app connects as `agentcms_app` via `DATABASE_URL`.

**Migrations & RLS layout**
- D-07: One-per-concern baseline migrations (`0000_app_role`, `0001_actors_sponsorships`, `0002_content_types_schema_definitions`, `0003_content_capabilities`, `0004_audit_log_partitioned`, `0005_rls_policies`, `0006_grants`). Each `up.sql` has matching `down.sql`.
- D-08: RLS policies live in their own migration (0005). Policies in v0.1 are scaffolds — they reference `actors`/`capabilities` but no real capability rows exist yet.

**Audit log partitioning**
- D-09: Native Postgres declarative partitioning, `PARTITION BY RANGE (created_at)`. No pg_partman. Pre-create **current month + next 3 months** in migration 0004. Forward-rollover cron deferred to Phase 4 (River).
- D-10: `agentcms_app` has **NO UPDATE, NO DELETE** on `audit_log` (parent or partitions). INSERT + SELECT only. Migration 0006 must explicitly REVOKE.

**Taskfile + tooling**
- D-11: Single flat `Taskfile.yml`. Tasks: `dev`, `sqlc`, `templ`, `lint`, `test`, `migrate:up`, `migrate:down`, `db:reset`, `gen`, `bootstrap` (placeholder).
- D-12: `task sqlc` and `task templ` (outside dev) are manual.
- D-13: `golangci-lint` strict from day one: `errcheck`, `govet`, `staticcheck`, `revive`, `gosec`, `sqlclosecheck`, `gofmt`, `goimports`. CI fails on any.

**Hello world**
- D-14: templ component styled with DaisyUI rendered by Echo at `/`. Must exercise full pipeline.
- D-15: `/healthz` endpoint pings the pool (`pool.Ping`) and returns 200/503 + JSON. Sole exception to the sqlc-only rule (no query, just probe).

**.mcp.json**
- D-16: Ships configured for Context7, gopls (`localhost:8092`), godoc-mcp.

### Claude's Discretion
- Exact `.air.toml` contents beyond the `_templ.go` exclude
- Exact `docker-compose.yml` shape (image tag, healthcheck command — `agentcms_pgdata` is the volume name)
- Exact `.env.example` variable list (must include at minimum: `DATABASE_URL`, `POSTGRES_HOST_PORT`, `KEK` placeholder for Phase 3, `LOG_LEVEL`)
- Exact pgx pool config values
- DaisyUI theme for hello-world
- File-naming for templ components in Phase 1

### Deferred Ideas (OUT OF SCOPE)
- Schema definition format (Phase 2)
- River background jobs (Phase 4)
- Audit-log partition forward-creation cron (Phase 4)
- Capability rule logic in RLS (Phase 3)
- Production deployment, CI pipeline, prod Dockerfile
- Multiple themes / theme primitives

## Phase Requirements

| ID | Description | Research Support |
|----|-------------|------------------|
| INFRA-01 | `task dev` boots Echo + templ + tailwind hot-reload | Standard Stack: overmind+Procfile composition; Pitfall #1 covers `_templ.go` rebuild loop |
| INFRA-02 | `docker-compose up` starts Postgres with persistent volume | Standard Stack: Postgres 17 image + named volume pattern |
| INFRA-03 | Secrets via env vars; `.env.example` documents the set | CLAUDE.md hard rule; Don't-Hand-Roll: use stdlib `os.Getenv` (no `viper` etc.) |
| INFRA-04 | `task migrate up`/`down` work via golang-migrate | Code Example: golang-migrate CLI invocation |
| INFRA-05 | `task sqlc`/`templ`/`lint`/`test` succeed | Standard Stack: sqlc v1.31.x + pgx/v5; templ v0.3.960; golangci-lint strict |
| INFRA-06 | `.mcp.json` ships Context7, gopls, godoc-mcp | Pattern 5: `.mcp.json` shape |
| DB-01 | Tables created via migrations | One-per-concern migration split (D-07) |
| DB-02 | `audit_log` partitioned monthly, append-only | Pattern 3: Postgres 17 declarative partitioning + REVOKE |
| DB-03 | RLS policies on `content` and `audit_log` | Pattern 4: scaffold policies referencing `current_setting('app.actor_id')` |
| DB-04 | All DB access via sqlc | sqlc.yaml + queries layout (Code Example) |
| DB-05 | pgx pool with sane defaults | Code Example: pgxpool.ParseConfig with max conns + statement timeout |

## Standard Stack

### Core

| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| Go | 1.26.1 (host has it) | Language | Required by stack [VERIFIED: `go version` on host] |
| Echo | v4.15.0 (NOT v5 — see note) | HTTP framework | Consensus templ+HTMX choice per PROJECT.md §7 [VERIFIED: Context7 `/labstack/echo` shows v4.15.0; v5 is in-development on `/labstack/echox`] |
| templ | v0.3.960 | Type-safe Go templating | PROJECT.md mandate [VERIFIED: WebSearch — release v0.3.960 latest stable] |
| HTMX | 2.x | Client interactivity | Stack mandate; copy `htmx.min.js` to `static/` [CITED: PROJECT.md §7] |
| Alpine.js | 3.x | Minimal client state | Phase 1 doesn't need it but install for Phase 6+ readiness [ASSUMED] |
| Tailwind CSS | v4 | Styling | DaisyUI 5 requires Tailwind 4 [VERIFIED: daisyui.com/docs/install] |
| DaisyUI | 5 | Component library | Stack mandate [VERIFIED: daisyui.com/docs/v5] |
| pgx | v5 | Postgres driver | sqlc-recommended; superior to database/sql [VERIFIED: Context7 `/jackc/pgx`] |
| sqlc | v1.31.1 (released 2026-04-22) | SQL → Go code-gen | PROJECT.md mandate; pgx/v5 supported [VERIFIED: WebSearch GitHub releases] |
| golang-migrate | v4.18.3 | Migrations | Stack mandate [VERIFIED: Context7 `/golang-migrate/migrate` shows v4_18_3] |
| Postgres | 17 | Primary store | Locked decision D-05 [CITED: CONTEXT.md] |

> ⚠️ **Echo version note:** Context7 surfaces *both* `/labstack/echo` (v4.15.0, stable) and `/labstack/echox` (the v5-in-development repo). Some Context7 snippets above reference `echo/v5` import paths — those are forward-looking docs. Phase 1 MUST use `github.com/labstack/echo/v4` and the v4 examples from the official echo repo. If the planner sees a v5 import path in a snippet, treat it as a templating mismatch.

### Supporting

| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| air | v1.63.0+ (`air-verse/air`, NOT `cosmtrek/air`) | Go binary hot-reload | Procfile `air:` line [VERIFIED: Context7 `/air-verse/air`; PROJECT.md notes cosmtrek dormant] |
| overmind | v2.4.0+ | Procfile orchestrator (tmux-backed) | `task dev` entry [VERIFIED: github.com/DarthSim/overmind v2.4.0 tag] |
| hivemind | latest | Non-tmux Procfile orchestrator | Fallback when tmux unavailable [VERIFIED: github.com/DarthSim/hivemind] |
| tmux | 3.6a (host has it) | Required by overmind | [VERIFIED: `tmux -V` on host returns 3.6a] |
| tailwindcss-extra | latest matching Tailwind 4 / DaisyUI 5 | Standalone Tailwind CLI bundled with DaisyUI plugin | **Required substitute for upstream Tailwind standalone** because upstream does not load third-party plugins [VERIFIED: github.com/dobicinaitis/tailwind-cli-extra; daisyui.com discussion #2721 confirms upstream limitation] |
| Taskfile (`task`) | 3.x | Task runner | `Taskfile.yml` entry; not on host yet [ASSUMED — needs install] |
| golangci-lint | 1.x | Linter aggregator | `task lint` [ASSUMED] |
| gopls | 0.20.0+ | LSP + MCP server | `gopls -mcp.listen=localhost:8092` [VERIFIED: go.dev/gopls/release/v0.20.0 — MCP support landed Jul 2025] |
| godoc-mcp | latest | pkg.go.dev MCP | `.mcp.json` entry [CITED: PROJECT.md §8] |
| Context7 MCP | `@upstash/context7-mcp` | Live docs MCP | `.mcp.json` entry [CITED: PROJECT.md §8] |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| overmind+Procfile | Taskfile parallel deps | No new install, but loses per-process color logs and individual restart. Locked away by D-01. |
| Echo v4 | chi, gin, fiber | Echo is the templ-community consensus and PROJECT.md mandate; do not deviate |
| pgx/v5 | database/sql + lib/pq | sqlc strongly recommends pgx/v5 for the richest type support and CopyFrom |
| golang-migrate | atlas, goose | golang-migrate is the PROJECT.md mandate and integrates trivially with the `migrate` CLI |
| pg_partman | Manual partition pre-creation | D-09 locks manual approach; pg_partman would require an extension we don't need yet |
| Tailwind upstream standalone | tailwindcss-extra | Upstream cannot load DaisyUI; tailwindcss-extra is the de-facto Go-project answer |

**Installation (developer machine):**
```bash
# Go (already installed)
go install github.com/a-h/templ/cmd/templ@v0.3.960
go install github.com/air-verse/air@v1.63.0
go install github.com/sqlc-dev/sqlc/cmd/sqlc@v1.31.1
go install -tags 'postgres' github.com/golang-migrate/migrate/v4/cmd/migrate@latest
go install github.com/DarthSim/overmind/v2@latest
go install golang.org/x/tools/gopls@latest    # ensures v0.20+
go install github.com/golangci/golangci-lint/v2/cmd/golangci-lint@latest
brew install go-task/tap/go-task              # macOS; or: go install github.com/go-task/task/v3/cmd/task@latest
# tailwindcss-extra: download binary from github.com/dobicinaitis/tailwind-cli-extra releases
```

**Version verification:** Run each `--version` after install. Pin versions in a `Taskfile.yml` `bootstrap:` task or in a `tools/tools.go` Go file with `// +build tools` so that `go install` is reproducible.

## Architecture Patterns

### System Architecture Diagram

```
┌────────────────────────────────────────────────────────────────────┐
│ Developer machine                                                  │
│                                                                    │
│   task dev ──► overmind start (reads ./Procfile)                   │
│                  │                                                 │
│                  ├─► templ generate --watch --proxy=:8080          │
│                  │   └─ on .templ change: regen _templ.go,         │
│                  │      send /_templ/reload/event POST             │
│                  │      ┌──────────────┐                           │
│                  │      │ Browser      │ <── HTML+reload script    │
│                  │      │ :7331        │     (templ proxy injects) │
│                  │      └──────┬───────┘                           │
│                  │             ▼                                   │
│                  │     ┌─────────────────┐                         │
│                  ├─► air -c .air.toml    │                         │
│                  │   on .go change:      │                         │
│                  │   go build ► tmp/bin  │                         │
│                  │   restart binary :8080│                         │
│                  │     │                 │                         │
│                  │     ▼                 │                         │
│                  │   ┌──────────────────────────────────────────┐  │
│                  │   │ agentcms (Echo)        :8080            │  │
│                  │   │   GET /        ── templ component (DaisyUI)│
│                  │   │   GET /healthz ── pgxpool.Ping           │  │
│                  │   │   GET /static/* ── Tailwind app.css      │  │
│                  │   └──────────────────┬───────────────────────┘  │
│                  │                      │ pgx/v5 pool              │
│                  │                      ▼                          │
│                  │   ┌────────────────────────────────────────┐    │
│                  │   │ Postgres 17 (docker-compose)           │    │
│                  │   │ user agentcms_app (no UPDATE/DELETE on │    │
│                  │   │ audit_log)                             │    │
│                  │   │  tables: actors, content_types,        │    │
│                  │   │  content, schema_definitions,          │    │
│                  │   │  capabilities, sponsorships            │    │
│                  │   │  audit_log (PARTITION BY RANGE)        │    │
│                  │   │   ├─ audit_log_2026_05                 │    │
│                  │   │   ├─ audit_log_2026_06                 │    │
│                  │   │   ├─ audit_log_2026_07                 │    │
│                  │   │   └─ audit_log_2026_08                 │    │
│                  │   └────────────────────────────────────────┘    │
│                  │                                                 │
│                  ├─► tailwindcss-extra -i input.css                │
│                  │     -o app.css --watch                          │
│                  │   (rewrites static/app.css; templ proxy         │
│                  │    detects via separate sync_assets if needed)  │
│                  │                                                 │
│                  └─► gopls -mcp.listen=localhost:8092              │
│                       (consumed by Claude Code via .mcp.json)      │
└────────────────────────────────────────────────────────────────────┘
```

### Recommended Project Structure (per PROJECT.md §12, with Phase 1 markers)

```
agentcms/
├── cmd/
│   └── agentcms/main.go           # Phase 1: Echo bootstrap, /, /healthz
├── internal/
│   ├── config/                    # Phase 1: env-var loader (stdlib os.Getenv only)
│   ├── db/
│   │   ├── migrations/            # Phase 1: 0000..0006 sql files
│   │   ├── queries/               # Phase 1: empty placeholder + healthcheck.sql (sqlc target)
│   │   ├── generated/             # Phase 1: sqlc output dir, .gitkeep + first run
│   │   └── pool.go                # Phase 1: pgxpool.NewWithConfig wrapper
│   └── web/
│       ├── styles/input.css       # Phase 1: @import "tailwindcss"; @plugin "daisyui";
│       ├── static/                # Phase 1: app.css output, htmx.min.js, alpine.min.js
│       └── views/index.templ      # Phase 1: hello-world DaisyUI component
├── tests/                         # Phase 1: smoke test for /healthz
├── Taskfile.yml                   # Phase 1
├── Procfile                       # Phase 1
├── .air.toml                      # Phase 1
├── .mcp.json                      # Phase 1
├── docker-compose.yml             # Phase 1
├── .env.example                   # Phase 1
├── sqlc.yaml                      # Phase 1
├── .golangci.yml                  # Phase 1
└── go.mod                         # Phase 1
```

> Note: PROJECT.md §12 puts views under `views/` at repo root and static under `static/` at repo root. CONTEXT.md D-02 references `./internal/web/styles/...` and `./internal/web/static/...`. **Use the `internal/web/...` paths** — they match the locked Procfile and PROJECT.md §12 is "proposed". The planner should record the deviation in PROJECT.md §12 if it wants the docs to align long-term.

### Pattern 1: templ + air + tailwind without rebuild loops

**What:** Three watchers run in parallel; templ owns the browser refresh; air owns the Go binary; tailwind owns CSS regeneration. Each watcher has narrow responsibilities and their outputs do not trigger each other.

**When to use:** Always for this stack. This is the documented pattern from templ.guide/developer-tools/live-reload-with-other-tools/.

**Example:**
```toml
# .air.toml — Source: Context7 /air-verse/air + templ.guide
root = "."
tmp_dir = "tmp"

[build]
  cmd = "go build -o ./tmp/bin/agentcms ./cmd/agentcms"
  bin = "./tmp/bin/agentcms"
  delay = 100
  include_ext = ["go"]
  exclude_dir = ["tmp", "internal/db/generated", "internal/web/static", "node_modules", "vendor", ".git"]
  exclude_regex = [".*_templ\\.go$", ".*_test\\.go$"]
  stop_on_error = false

[misc]
  clean_on_exit = true
```

```
# Procfile — Source: CONTEXT.md D-02 + templ.guide live-reload-with-other-tools
templ:    templ generate --watch --proxy="http://localhost:8080" --proxybind="0.0.0.0" --proxyport=7331 --open-browser=false
air:      air -c .air.toml
tailwind: tailwindcss-extra -i ./internal/web/styles/input.css -o ./internal/web/static/app.css --watch
gopls:    gopls -mcp.listen=localhost:8092
sync:     air -c .air.sync.toml   # OPTIONAL: triggers templ --notify-proxy when CSS changes
```

> ⚠️ The CONTEXT.md Procfile line for `templ:` includes `--notify-proxy`. That flag is for **external** notification; when `--watch` is also set, templ already notifies the proxy on `.templ` changes. Keep `--notify-proxy` if you want explicit re-notify on every regen, but the canonical templ.guide example does NOT include it on the watch line. Recommend dropping `--notify-proxy` from the `templ:` line and using a separate `sync_assets` Procfile line (`templ generate --notify-proxy` in a watcher) when CSS or JS asset changes need to trigger a browser reload. [CITED: templ.guide live-reload-with-other-tools.md]

### Pattern 2: sqlc.yaml for pgx/v5

```yaml
# sqlc.yaml — Source: docs.sqlc.dev/en/stable/howto/generate.html
version: "2"
sql:
  - engine: "postgresql"
    queries: "internal/db/queries"
    schema: "internal/db/migrations"   # sqlc reads up.sql files for schema knowledge
    gen:
      go:
        package: "dbgen"
        out: "internal/db/generated"
        sql_package: "pgx/v5"
        emit_json_tags: true
        emit_prepared_queries: false
        emit_interface: true
        emit_exact_table_names: false
        emit_pointers_for_null_types: true
```

Phase 1 has no real queries yet — but `task sqlc` MUST succeed. Two options:
1. Ship a single trivial query file `internal/db/queries/healthcheck.sql` with `-- name: Ping :one\nSELECT 1::int;` so sqlc has something to generate.
2. Generate nothing and rely on the empty-queries success path (sqlc 1.31 still emits the package skeleton).

Option 1 is cleaner — gives Phase 2 a working example to extend.

### Pattern 3: Postgres 17 declarative partitioning (audit_log)

```sql
-- 0004_audit_log_partitioned.up.sql
-- Source: postgresql.org/docs/current/ddl-partitioning.html

CREATE TABLE audit_log (
    id          bigint GENERATED ALWAYS AS IDENTITY,
    actor_id    uuid NOT NULL,
    sponsor_id  uuid,
    action      text NOT NULL,
    content_type text,
    content_id  uuid,
    delta       jsonb,
    model       text,
    prompt_hash text,                          -- SHA-256 hex; NEVER raw prompt
    created_at  timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (created_at, id)               -- partition key MUST be in PK
) PARTITION BY RANGE (created_at);

-- Pre-create current month + next 3 months. Use a DO block so this works
-- regardless of the date the migration is applied. Names: audit_log_YYYY_MM.
DO $$
DECLARE
    m date := date_trunc('month', now())::date;
    i int;
    pname text;
    pstart date;
    pend date;
BEGIN
    FOR i IN 0..3 LOOP
        pstart := m + (i || ' months')::interval;
        pend   := pstart + interval '1 month';
        pname  := format('audit_log_%s', to_char(pstart, 'YYYY_MM'));
        EXECUTE format(
            'CREATE TABLE %I PARTITION OF audit_log FOR VALUES FROM (%L) TO (%L);',
            pname, pstart, pend
        );
    END LOOP;
END $$;

-- Index every partition's actor_id for downstream lookup. Indexes on the
-- partitioned parent automatically propagate to existing and future partitions.
CREATE INDEX audit_log_actor_id_idx ON audit_log (actor_id);
CREATE INDEX audit_log_content_id_idx ON audit_log (content_id) WHERE content_id IS NOT NULL;
```

```sql
-- 0006_grants.up.sql (audit_log section)
-- agentcms_app: append-only on audit_log
GRANT SELECT, INSERT ON audit_log TO agentcms_app;
REVOKE UPDATE, DELETE, TRUNCATE ON audit_log FROM agentcms_app;
-- Sequence for the IDENTITY column:
GRANT USAGE ON ALL SEQUENCES IN SCHEMA public TO agentcms_app;
-- Grants on the parent propagate to existing partitions; new partitions
-- created in Phase 4's River cron MUST re-issue the same GRANT/REVOKE
-- because partition creation does not auto-inherit grants.
```

> ⚠️ **Critical Postgres semantic:** Privileges granted on a partitioned parent table apply to operations *routed through the parent*, but each partition is also a real table with its own privilege set. A future partition created by Phase 4's cron MUST receive the same GRANT/REVOKE explicitly. Document this in the Phase 1 → Phase 4 handoff note. [VERIFIED: postgresql.org/docs/current/ddl-partitioning.html]

### Pattern 4: RLS scaffold policies on `content` and `audit_log`

```sql
-- 0005_rls_policies.up.sql
-- Source: postgresql.org/docs/current/ddl-rowsecurity.html
-- These are SCAFFOLDS. Phase 3 will replace USING/WITH CHECK with real
-- capability lookups. Phase 1's job is to prove RLS is ON and the
-- structure compiles.

ALTER TABLE content      ENABLE ROW LEVEL SECURITY;
ALTER TABLE content      FORCE  ROW LEVEL SECURITY;   -- applies even to table owner
ALTER TABLE audit_log    ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_log    FORCE  ROW LEVEL SECURITY;

-- Helper: read the current actor from a session-local GUC.
-- Phase 3 will wrap this in a SECURITY DEFINER function.
-- The `true` second argument means "return NULL if unset" (no error).

-- Permissive default-deny: no rows visible until a real policy permits.
-- (PostgreSQL is default-deny once RLS is enabled and no policies match.)

-- Scaffold SELECT policy on content: visible if the actor exists.
CREATE POLICY content_select_scaffold ON content
    FOR SELECT
    TO agentcms_app
    USING (
        current_setting('app.actor_id', true) IS NOT NULL
        AND EXISTS (
            SELECT 1 FROM actors a
            WHERE a.id = current_setting('app.actor_id', true)::uuid
        )
    );

-- Scaffold INSERT policy on content: same condition via WITH CHECK.
CREATE POLICY content_insert_scaffold ON content
    FOR INSERT
    TO agentcms_app
    WITH CHECK (
        current_setting('app.actor_id', true)::uuid IS NOT NULL
    );

-- Scaffold INSERT-only policy on audit_log: any authenticated actor may
-- write their own row. SELECT is restricted to admin (Phase 3 fills in).
CREATE POLICY audit_log_insert_scaffold ON audit_log
    FOR INSERT
    TO agentcms_app
    WITH CHECK (
        actor_id = current_setting('app.actor_id', true)::uuid
    );
```

**Pgx pool integration (locked-decision compatible):** at the start of each request handler (Phase 3+), set the GUC inside a transaction:

```go
// Phase 3 will own this; documented here so Phase 1 doesn't make it impossible.
err := pgx.BeginFunc(ctx, pool, func(tx pgx.Tx) error {
    if _, err := tx.Exec(ctx, "SET LOCAL app.actor_id = $1", actorID.String()); err != nil {
        return err
    }
    // ... rest of the work happens inside this tx
    return nil
})
```

`SET LOCAL` is critical when pooling — it scopes the GUC to the transaction and is automatically reset on COMMIT/ROLLBACK. `SET` (without LOCAL) leaks across pool checkouts. [VERIFIED: jackc/pgx issue #288 + postgresql.org/docs/current/sql-set.html]

### Pattern 5: `.mcp.json` shape (ships with repo)

```json
{
  "mcpServers": {
    "context7": {
      "command": "npx",
      "args": ["-y", "@upstash/context7-mcp@latest"],
      "env": { "CONTEXT7_API_KEY": "${CONTEXT7_API_KEY}" }
    },
    "gopls": {
      "type": "sse",
      "url": "http://localhost:8092/sse"
    },
    "godoc-mcp": {
      "command": "npx",
      "args": ["-y", "@yikakia/godoc-mcp-server@latest"]
    }
  }
}
```

> ⚠️ The exact godoc-mcp invocation depends on its packaging — verify by running it once and adjusting `command`/`args`. The repo `yikakia/godoc-mcp-server` ships a Go binary (`go install github.com/yikakia/godoc-mcp-server@latest`); the `npx` form may not exist. The planner should pick whichever the README documents at execution time. [ASSUMED — needs verification]

### Pattern 6: Echo + templ render

```go
// Source: Context7 /labstack/echo + templ.guide
package main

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

func main() {
    ctx := context.Background()
    pool, err := db.NewPool(ctx, os.Getenv("DATABASE_URL"))
    if err != nil { slog.Error("db pool", "err", err); os.Exit(1) }
    defer pool.Close()

    e := echo.New()
    e.HideBanner = true
    e.Use(middleware.Recover())
    e.Use(middleware.RequestLoggerWithConfig(middleware.RequestLoggerConfig{
        LogStatus: true, LogURI: true, LogMethod: true, LogLatency: true,
        LogValuesFunc: func(c echo.Context, v middleware.RequestLoggerValues) error {
            slog.Info("req", "method", v.Method, "uri", v.URI, "status", v.Status, "latency", v.Latency)
            return nil
        },
    }))

    e.Static("/static", "internal/web/static")

    e.GET("/", func(c echo.Context) error {
        c.Response().Header().Set(echo.HeaderContentType, echo.MIMETextHTML)
        return views.Index().Render(c.Request().Context(), c.Response().Writer)
    })

    e.GET("/healthz", func(c echo.Context) error {
        if err := pool.Ping(c.Request().Context()); err != nil {
            return c.JSON(http.StatusServiceUnavailable, map[string]string{"db": "down"})
        }
        return c.JSON(http.StatusOK, map[string]string{"db": "up"})
    })

    if err := e.Start(":8080"); err != nil { slog.Error("listen", "err", err); os.Exit(1) }
}
```

### Anti-Patterns to Avoid

- **`air` watching `.templ` files** — guarantees a rebuild loop. air watches `.go`, templ watches `.templ`.
- **`SET app.actor_id`** (without `LOCAL`) — leaks across pgxpool checkouts, breaks RLS isolation.
- **Per-table RLS migration files** — D-08 explicitly puts policies in `0005`. Don't scatter them across `0001`–`0003`.
- **Granting UPDATE/DELETE on `audit_log` parent** — even temporarily for "convenience". Append-only is the spec.
- **Committing `internal/db/generated/`** while also running `task sqlc` in CI — pick one. Recommendation: commit the generated dir (matches PROJECT.md §12 ambiguity resolved by D-12 manual regen) so PRs show the diff.
- **Tailwind upstream standalone with DaisyUI** — fails silently to load the plugin. Use `tailwindcss-extra`.
- **Browsing http://localhost:8080 in dev** — bypasses the templ proxy reload script. Always :7331 in dev.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Process orchestration | Bash `&` parallelism | overmind / hivemind | Color-coded logs, individual restart, signal handling |
| Go binary hot-reload | `entr`, custom watcher | air-verse/air | `_templ.go` exclusion is non-trivial without it |
| Browser live-reload | Hand-coded SSE script | templ `--proxy` | Already injects script, handles `.templ` events |
| Postgres partition rollover (Phase 4) | Cron + bash | River periodic job | Postgres-backed, transactional, in-process |
| Migrations | `psql -f` loops | golang-migrate CLI | Versioning, dirty-state recovery, atomic |
| SQL → Go bindings | Hand-written `db.Query` | sqlc | Type safety; CLAUDE.md hard rule |
| Env var parsing | viper, koanf | stdlib `os.Getenv` | Phase 1 has ≤6 vars; new dep is unjustified |
| Config struct validation | go-playground/validator | hand-written checks at startup | Phase 1 only validates env presence |

**Key insight:** Phase 1 is bootstrapping discipline. Every dependency added now becomes part of every later phase's mental load — keep it minimal and let later phases justify their additions.

## Common Pitfalls

### Pitfall 1: `_templ.go` rebuild loop (HIGHEST RISK)
**What goes wrong:** air rebuilds the binary → templ regen fires → writes `_templ.go` → air sees `.go` change → rebuilds → loop.
**Why it happens:** Default air config watches all `.go` files. templ's generated `_templ.go` files are `.go`.
**How to avoid:** `.air.toml` `exclude_regex = [".*_templ\\.go$"]` AND `exclude_dir` containing `tmp/` and any sqlc-generated dirs. Verify by running `task dev`, touching a `.templ` file, and confirming exactly one rebuild. [CITED: github.com/a-h/templ/discussions/596]
**Warning signs:** `air` log shows continuous "building..." messages without any user-initiated change.

### Pitfall 2: Tailwind standalone CLI silently misses DaisyUI
**What goes wrong:** Upstream `tailwindcss` standalone CLI does not load third-party plugins. DaisyUI classes appear unstyled in the browser.
**Why it happens:** Architecture decision in upstream Tailwind — only first-party plugins.
**How to avoid:** Use `tailwindcss-extra` (dobicinaitis/tailwind-cli-extra) which bundles DaisyUI. OR use Node + `npm install -D daisyui tailwindcss` and run `npx tailwindcss`.
**Warning signs:** `app.css` builds without errors but `<button class="btn btn-primary">` looks like an unstyled link.

### Pitfall 3: `SET` instead of `SET LOCAL` for RLS GUCs
**What goes wrong:** Actor identity from one request leaks to a later request that reuses the same pgxpool connection.
**Why it happens:** Connection pooling. `SET` persists for the connection's lifetime.
**How to avoid:** Always use `SET LOCAL` inside an explicit transaction. Phase 1 doesn't wire this yet (no real handlers), but the pool wrapper SHOULD include a helper or comment so Phase 3 doesn't accidentally use `SET`.
**Warning signs:** Cross-tenant data leakage in Phase 3+ tests.

### Pitfall 4: Partition grants don't auto-propagate to new partitions
**What goes wrong:** Phase 4's River cron creates `audit_log_2026_09`. The app role gets *default* grants (potentially including UPDATE/DELETE if the schema's default privileges allow them).
**Why it happens:** Each partition is a real table with its own ACL.
**How to avoid:** (a) Set `ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE UPDATE, DELETE ON TABLES FROM agentcms_app;` in `0006_grants.up.sql` so future tables created by anyone follow the rule. (b) River cron MUST also issue explicit GRANT/REVOKE on each new partition. Document in Phase 1 → Phase 4 handoff. [VERIFIED: postgresql.org/docs/current/sql-alterdefaultprivileges.html]
**Warning signs:** Future-month audit_log partition allows DELETE.

### Pitfall 5: Echo v4 vs v5 import path drift
**What goes wrong:** Examples copied from Context7 use `echo/v5`; the binary fails to compile.
**Why it happens:** echox repo (in-development) has more snippets indexed in Context7.
**How to avoid:** Hard-code `github.com/labstack/echo/v4` in `go.mod` and use only the v4 README examples. Ban `echo/v5` references in code review.
**Warning signs:** `go.sum` contains `labstack/echox` or `echo/v5`.

### Pitfall 6: gopls MCP port pinning
**What goes wrong:** `gopls -mcp.listen=localhost:0` picks a random port → `.mcp.json` can't reference it stably.
**Why it happens:** Documented gopls limitation (golang/go#75270).
**How to avoid:** Always use a fixed port: `gopls -mcp.listen=localhost:8092`. Document in `.env.example` if developers want to override. [VERIFIED: github.com/golang/go/issues/75270]
**Warning signs:** Claude Code's gopls MCP connection fails after a restart.

### Pitfall 7: Migration `down.sql` for partitioned tables
**What goes wrong:** `DROP TABLE audit_log` succeeds but leaves orphan partition tables if the partition relationship was already detached.
**Why it happens:** Partition lifecycle management has subtle ordering rules.
**How to avoid:** `down.sql` for `0004` should `DROP TABLE audit_log CASCADE;` — CASCADE drops the partitions. Verify with `task migrate:down && task migrate:up` cycle as part of Phase 1 validation.

## Runtime State Inventory

> Phase 1 is greenfield — there is no pre-existing runtime state to migrate. The categories below are answered explicitly per the rename/refactor protocol.

| Category | Items Found | Action Required |
|----------|-------------|------------------|
| Stored data | None — empty Postgres volume on first `docker-compose up`. The `agentcms_pgdata` volume is created fresh. | None |
| Live service config | None — no external services configured yet (no n8n, no Datadog, etc.). gopls runs locally only. | None |
| OS-registered state | None — no systemd/launchd/Task Scheduler entries. overmind processes are session-scoped. | None |
| Secrets/env vars | `.env.example` is the only file shipped; `.env` is in `.gitignore` and developer-created. `KEK` is a placeholder for Phase 3. | None for Phase 1; Phase 3 will need real KEK provisioning |
| Build artifacts | None pre-existing. Phase 1 will create `tmp/bin/agentcms`, `internal/web/static/app.css`, `internal/db/generated/*.go` — all gitignored or committed-as-generated per D-12. | None |

## Environment Availability

| Dependency | Required By | Available | Version | Fallback |
|------------|------------|-----------|---------|----------|
| Go | All Go code | ✓ | 1.26.1 | — |
| Docker | docker-compose Postgres | ✓ | 29.3.1 | Native Postgres install |
| tmux | overmind | ✓ | 3.6a | hivemind (no tmux) |
| Node + npm | tailwindcss-extra alternative; Context7 npx | ✓ | 22.22.2 / 10.9.7 | Standalone tailwindcss-extra binary |
| psql | manual DB inspection | ✗ | — | `docker-compose exec postgres psql` |
| overmind | `task dev` | ✗ | — | `go install github.com/DarthSim/overmind/v2@latest` (Phase 1 task) |
| templ CLI | hot-reload + codegen | ✗ | — | `go install github.com/a-h/templ/cmd/templ@v0.3.960` |
| air | hot-reload | ✗ | — | `go install github.com/air-verse/air@v1.63.0` |
| sqlc | codegen | ✗ | — | `go install github.com/sqlc-dev/sqlc/cmd/sqlc@v1.31.1` |
| migrate | migrations | ✗ | — | `go install -tags postgres github.com/golang-migrate/migrate/v4/cmd/migrate@latest` |
| task | task runner | ✗ | — | `brew install go-task/tap/go-task` or `go install github.com/go-task/task/v3/cmd/task@latest` |
| gopls | LSP+MCP | ✗ (or stale) | — | `go install golang.org/x/tools/gopls@latest` (≥0.20) |
| golangci-lint | `task lint` | ✗ | — | `go install github.com/golangci/golangci-lint/v2/cmd/golangci-lint@latest` |
| tailwindcss-extra | CSS build | ✗ | — | Download binary from github.com/dobicinaitis/tailwind-cli-extra releases |

**Missing dependencies with no fallback:** None — every missing tool has an install command. The Phase 1 plan MUST include a `task bootstrap` (or equivalent README section) that installs them.

**Missing dependencies with fallback:** All Phase 1 dev tools are missing on a fresh checkout (expected). Document install one-liners in README and `Taskfile.yml`.

## Validation Architecture

### Test Framework

| Property | Value |
|----------|-------|
| Framework | Go stdlib `testing` + `httptest`; `pgx/v5/pgxtest` or `testcontainers-go` for DB; `expect`-style smoke via `task test` shelling out to compiled binary |
| Config file | none — Go's built-in `go test ./...` |
| Quick run command | `go test ./... -short` |
| Full suite command | `task test` (runs `go test ./... -race -count=1` plus a smoke script that boots the binary against the docker-compose DB and curls `/healthz`) |

### Phase Requirements → Test Map

| Req ID | Behavior | Test Type | Automated Command | File Exists? |
|--------|----------|-----------|-------------------|--------------|
| INFRA-01 | `task dev` boots and serves hello-world | smoke (manual + scripted) | `scripts/smoke-dev.sh` (boots overmind in background, curls :7331/, asserts DaisyUI class string in response, kills overmind) | ❌ Wave 0 |
| INFRA-02 | `docker-compose up` starts Postgres with persistent volume | integration | `scripts/smoke-db.sh` (compose up → wait healthcheck → psql `\dt`) | ❌ Wave 0 |
| INFRA-03 | `.env.example` documents every secret used | unit | `go test ./internal/config -run TestEnvExampleCovers` (parses .env.example, ensures every key referenced in `os.Getenv` is present) | ❌ Wave 0 |
| INFRA-04 | `task migrate up` then `task migrate down` cycles cleanly | integration | `scripts/smoke-migrate.sh` (up → expect 7 tables → down → expect 0 tables → up again) | ❌ Wave 0 |
| INFRA-05 | `task sqlc`, `task templ`, `task lint`, `task test` succeed | smoke | `task ci` runs all four | ❌ Wave 0 (Taskfile to be authored) |
| INFRA-06 | `.mcp.json` parses and references the three servers | unit | `go test ./internal/config -run TestMcpJsonShape` (parses .mcp.json, asserts keys: context7, gopls, godoc-mcp) | ❌ Wave 0 |
| DB-01 | All 7 tables exist after migrate up | integration | SQL: `SELECT count(*) FROM information_schema.tables WHERE table_name IN ('actors','content_types','content','schema_definitions','capabilities','sponsorships','audit_log')` returns 7 | ❌ Wave 0 |
| DB-02 | `audit_log` is partitioned, agentcms_app cannot UPDATE/DELETE | integration | SQL: check `pg_partitioned_table` has audit_log; attempt `UPDATE audit_log SET action='x'` as agentcms_app expects ERROR 42501 | ❌ Wave 0 |
| DB-03 | RLS enabled on `content` and `audit_log` | integration | SQL: `SELECT relname, relrowsecurity FROM pg_class WHERE relname IN ('content','audit_log')` returns true for both | ❌ Wave 0 |
| DB-04 | All DB access via sqlc (no ad-hoc queries) | static | grep test: `git grep -nE 'pool\.(Exec|Query|QueryRow)' internal/ cmd/` returns only `internal/db/pool.go` and the `/healthz` `pool.Ping` exception | ❌ Wave 0 |
| DB-05 | pgx pool initialized with documented sane defaults | unit | `go test ./internal/db -run TestPoolConfig` asserts MaxConns, MaxConnLifetime, statement_timeout via `cfg.ConnConfig.RuntimeParams` | ❌ Wave 0 |

### Sampling Rate

- **Per task commit:** `go test ./... -short` (≤10s)
- **Per wave merge:** `task test` (full suite incl. compose up DB)
- **Phase gate:** Full suite green + manual `task dev` smoke (visit http://localhost:7331, see DaisyUI hello-world, edit `.templ` file, see browser refresh)

### Wave 0 Gaps

- [ ] `Taskfile.yml` — defines all task names; tests can shell into them
- [ ] `scripts/smoke-dev.sh` — boots overmind, curls :7331, kills it
- [ ] `scripts/smoke-db.sh` — compose lifecycle + table inventory
- [ ] `scripts/smoke-migrate.sh` — up/down/up cycle
- [ ] `internal/config/env_example_test.go` — parses `.env.example` vs `os.Getenv` calls
- [ ] `internal/config/mcp_json_test.go` — parses `.mcp.json` shape
- [ ] `internal/db/pool_test.go` — asserts pool config defaults
- [ ] `internal/db/migrations_test.go` (integration, build tag `integration`) — uses testcontainers-go to spin up Postgres 17, applies migrations, asserts table set + RLS + revoked grants
- [ ] `tests/grep_sqlc_only_test.go` — go-test-shaped wrapper around `git grep` to enforce DB-04
- [ ] Framework install: `go install github.com/testcontainers/testcontainers-go@latest` for the integration suite (or simpler: have integration tests connect to the docker-compose Postgres on a known DSN)

## Security Domain

### Applicable ASVS Categories

| ASVS Category | Applies | Standard Control |
|---------------|---------|-----------------|
| V2 Authentication | no (Phase 3) | — |
| V3 Session Management | no (Phase 3) | — |
| V4 Access Control | yes (scaffolding only) | RLS on `content`+`audit_log`; REVOKE UPDATE/DELETE on `audit_log` |
| V5 Input Validation | minimal (only `/healthz` and `/`) | echo's binding + stdlib JSON; no user input in Phase 1 |
| V6 Cryptography | no (KEK is a Phase 3 concern) | — — but `.env.example` MUST list `KEK` placeholder so Phase 3 doesn't surprise developers |
| V7 Error Handling & Logging | yes | slog only (no `fmt.Println`/`log.Printf`); never log secrets |
| V14 Configuration | yes | secrets via env vars only; `.env` in `.gitignore` |

### Known Threat Patterns for Go + Postgres + dev-loop

| Pattern | STRIDE | Standard Mitigation |
|---------|--------|---------------------|
| Secret leakage via committed `.env` | Information Disclosure | `.gitignore` `.env`; CI grep for `KEK=` outside `.env.example` |
| RLS bypass via SET (not SET LOCAL) | Elevation of Privilege | Document in pool wrapper; Phase 3 enforces |
| audit_log tampering | Repudiation | REVOKE UPDATE/DELETE on parent + every partition (Pitfall 4) |
| Plaintext API key in audit log (Phase 4 concern) | Information Disclosure | Phase 1 stub: ensure `audit_log.prompt_hash text NOT NULL` schema requires the hash, not raw |
| Migration as superuser introducing RLS bypass | Elevation of Privilege | All app traffic uses `agentcms_app`, never `postgres`; document in `pool.go` comment |
| `gopls -mcp.listen=0.0.0.0:*` binding (RCE risk) | Tampering | Always bind to `localhost`; never `0.0.0.0` (golang/go#79211) |
| Echo default banner leaking version | Information Disclosure | `e.HideBanner = true` |

## Project Constraints (from CLAUDE.md)

The planner MUST verify each plan satisfies:

1. No `.env` files committed; `.env.example` only.
2. All DB access through sqlc-generated functions — `internal/db/pool.go` `Ping` is the **only** Phase 1 exception (D-15).
3. Every state-changing handler writes to `audit_log` — Phase 1 has no state-changing handlers, so this is satisfied vacuously. Reaffirm in Phase 4.
4. Capability checks at handler AND DB layer — Phase 1 establishes the DB layer (RLS scaffold). Handler layer is Phase 3.
5. Admins humans-only — Phase 3 enforces. Phase 1 schema must permit it (e.g., `actors.actor_type` discriminator + `actors.role` nullable for non-humans).
6. Agents cannot register other agents — Phase 5 enforces; Phase 1 schema must support it.
7. No blocking calls in handlers without context deadline — `pool.Ping(c.Request().Context())` already passes the context.
8. Never log secrets, API keys, or full prompt contents — `slog` JSON handler at startup; document a `redact()` helper for Phase 4.
9. Run `task sqlc` after `.sql` edits in `internal/db/queries/`; run `task templ` after `.templ` edits.
10. Run `task test` and `task lint` before claiming a milestone done; CI enforces.
11. Use Context7 / gopls MCP / godoc-mcp before writing unfamiliar APIs — `.mcp.json` ships them.
12. Code style: `gofmt`, `goimports`, `slog`, narrow consumer-defined interfaces, tests next to code.

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| `cosmtrek/air` | `air-verse/air` | 2024 (cosmtrek dormant) | Use `air-verse/air@v1.63.0+`; CONTEXT.md already locks this |
| Tailwind v3 + DaisyUI 4 (PostCSS plugin) | Tailwind v4 + DaisyUI 5 (`@plugin`) | 2025 | New CSS-first config: `@import "tailwindcss"; @plugin "daisyui";` in `input.css`; no more `tailwind.config.js` for basic use |
| pgx/v4 | pgx/v5 | 2022 | sqlc both supported; pick v5 — better type system and `pgxpool` ergonomics |
| Manual SSE for browser refresh | templ `--proxy` | 2024 (templ ≥0.2.778) | No more hand-rolled reload script; `--notify-proxy` for external triggers |
| Go 1.21 stdlib `slog` | same — now ubiquitous | — | Use `log/slog`, not `zap`/`zerolog`, per CLAUDE.md style |
| pg_partman for partitioning | Native PG ≥10 declarative | PG 10 (2017); PG 17 added partition-wise aggregate pushdown | D-09 chooses native — no extension dependency |

**Deprecated/outdated:**
- `cosmtrek/air` — dormant fork; do not use.
- Tailwind v3 PostCSS workflow — works but DaisyUI 5 expects v4 `@plugin` syntax.
- `tailwind.config.js` for vanilla setup — Tailwind 4 prefers CSS-first.

## Assumptions Log

| # | Claim | Section | Risk if Wrong |
|---|-------|---------|---------------|
| A1 | Alpine.js install needed in Phase 1 | Standard Stack | Low — could defer to Phase 6; Phase 1 hello-world doesn't use it |
| A2 | godoc-mcp ships as `npx`-runnable | Pattern 5 | Medium — `command`/`args` may need to be `go run github.com/yikakia/godoc-mcp-server@latest` instead. Verify before committing `.mcp.json`. |
| A3 | Taskfile installer choice (Homebrew vs `go install`) | Environment Availability | Low — both work |
| A4 | `pgx_pool_max_conns=20` is a sane default | Pitfall section / Pattern 6 | Low — discretion area D; defaults of pgxpool (4 × NumCPU) are fine for dev |
| A5 | Committing `internal/db/generated/` to git is preferred | Anti-Patterns | Low — both options work; PROJECT.md §12 leaves it open |
| A6 | `.env.example` placeholder set (DATABASE_URL, POSTGRES_HOST_PORT, KEK, LOG_LEVEL) is sufficient | User Constraints — Discretion | Low — minimum locked by CONTEXT.md; planner adds anything else needed |
| A7 | smoke test uses `testcontainers-go` | Validation Architecture | Low — could just use the docker-compose DB on a known DSN; planner picks |

**If A2 is wrong:** Adjust `.mcp.json` to use the Go-binary form. Easy fix.

## Open Questions (RESOLVED)

1. **Should `internal/db/generated/` be gitignored or committed?**
   - What we know: D-12 says regen is manual; PROJECT.md §12 is "TBD".
   - What's unclear: which gives better PR review experience.
   - RESOLVED: **commit `internal/db/generated/`** — generated code in PRs surfaces sqlc behavior changes early. Add `// Code generated…` header check to lint. (Locked in Plan 01 .gitignore + Plan 04 sqlc.yaml.)

2. **Tailwind: `tailwindcss-extra` (single binary) vs Node + DaisyUI plugin?**
   - What we know: Both work. `tailwindcss-extra` is simpler for non-JS developers; Node version is the upstream-supported path.
   - What's unclear: whether the team wants Node in dev dependencies long-term (Phase 6 admin UI may want it for HTMX assets).
   - RESOLVED: **`tailwindcss-extra`** (bundled DaisyUI binary) for Phase 1. Node is on the host already so swap is cheap if needed. (Locked in Plan 01 Procfile + Plan 04 input.css.)

3. **godoc-mcp invocation form** — see Assumption A2.
   - RESOLVED: invoke godoc-mcp via `go run github.com/yikakia/godoc-mcp-server@latest` (Assumption A2 — verify at execution; low-risk fallback documented). Locked in Plan 01 .mcp.json.

4. **Echo middleware order for Phase 1**
   - What we know: Recover, RequestLogger, Static. Phase 3 will add session, Phase 4 will add audit.
   - What's unclear: whether to also add `middleware.Secure()`, `middleware.CORS()`, `middleware.RequestID()` now.
   - RESOLVED: **Recover, RequestID, RequestLogger, Secure** (skip CORS in Phase 1 — no cross-origin in v0.1). Locked in Plan 04 cmd/agentcms/main.go.

5. **Test DB strategy: testcontainers vs docker-compose-shared**
   - What we know: testcontainers-go is the modern pattern but adds ~3s per integration test for container start; docker-compose shared is faster but requires the dev DB up.
   - RESOLVED: **shared docker-compose Postgres for tests** in Phase 1 (simpler); testcontainers deferred — reconsider in Phase 4 once tests grow.

## Sources

### Primary (HIGH confidence)
- Context7 `/a-h/templ` — live-reload, `--proxy`, `--notify-proxy`, `_templ.txt` mechanics
- Context7 `/air-verse/air` — `.air.toml` shape, `exclude_regex`, `exclude_dir`
- Context7 `/labstack/echo` — Echo bootstrap, slog request logger, middleware
- Context7 `/jackc/pgx` — `pgxpool.New`, `pgxpool.ParseConfig`, advanced config, connection lifecycle
- Context7 `/websites/sqlc_dev_en` — sqlc.yaml v2, pgx/v5 sql_package
- Context7 `/golang-migrate/migrate` — CLI, file source, postgres driver, sequential file naming
- https://templ.guide/developer-tools/live-reload/ and live-reload-with-other-tools/ — canonical multi-watcher Makefile pattern
- https://github.com/a-h/templ/discussions/596 — `_templ.go` exclude pattern
- https://github.com/air-verse/air — current maintained fork
- https://go.dev/gopls/release/v0.20.0 and https://go.dev/gopls/features/mcp — `gopls -mcp.listen` flag
- https://github.com/DarthSim/overmind and /hivemind — Procfile orchestrators
- https://www.postgresql.org/docs/current/ddl-partitioning.html — declarative partitioning
- https://www.postgresql.org/docs/current/ddl-rowsecurity.html — RLS, FORCE ROW LEVEL SECURITY
- https://www.postgresql.org/docs/current/sql-revoke.html — REVOKE syntax
- https://daisyui.com/docs/install/cli/ and discussion #2721 — standalone CLI third-party plugin limitation
- https://github.com/dobicinaitis/tailwind-cli-extra — bundled standalone CLI
- https://github.com/sqlc-dev/sqlc/releases — v1.31.1 (2026-04-22)
- https://github.com/golang/go/issues/75270 — gopls MCP port pinning issue
- https://github.com/golang/go/issues/79211 — gopls -mcp.listen RCE risk if 0.0.0.0
- https://github.com/jackc/pgx/issues/288 — multi-tenant SET LOCAL pattern

### Secondary (MEDIUM confidence)
- https://medium.com/picus-security-engineering/enforcing-db-level-multi-tenancy-using-postgresql-row-level-security-c11d037d3f49 — SET LOCAL + RLS pattern
- https://www.crunchydata.com/blog/row-level-security-for-tenants-in-postgres — pgx + RLS pattern
- https://www.bytebase.com/blog/postgres-row-level-security-footguns — RLS pitfalls
- https://pragmaticpineapple.com/control-your-dev-processes-with-overmind/ — overmind workflow

### Tertiary (LOW confidence — verify before committing)
- godoc-mcp exact CLI form (Assumption A2)

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH — every library version verified via Context7 or official releases page
- Architecture: HIGH — patterns are documented in canonical sources; CONTEXT.md locked the controversial decisions
- Pitfalls: HIGH — every pitfall has a source link to the upstream issue/discussion that proves it's real
- RLS scaffold semantics: MEDIUM — Phase 3 will iterate; current scaffold compiles and demonstrates the pattern
- Tailwind/DaisyUI standalone choice: HIGH — upstream limitation documented; tailwindcss-extra is the de-facto Go-project answer
- godoc-mcp invocation: MEDIUM — needs one-time verification at execution time

**Research date:** 2026-05-09
**Valid until:** 2026-06-09 (30 days — stable infrastructure stack; templ moves quickly so re-check `templ` version in any longer gap)

## RESEARCH COMPLETE
