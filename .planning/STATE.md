# Project State: agentcms

**Last updated:** 2026-05-09 (post Plan 01-05 — Phase 1 complete)

## Project Reference

**Core Value:** A self-hostable CMS where the schema is the source of truth — humans and AI agents both author content, every agent has a human sponsor, every action is auditable, and the same site simultaneously serves clean human pages and agent-friendly representations (MCP, JSON-LD, llms.txt, markdown shadow).

**Current Focus:** v0.1 — prove the schema → MCP → public-surface pipeline works end-to-end with one human admin and one agent.

**Key Documents:**
- `PROJECT.md` — full scope, architectural principles, build sequence (§13)
- `CLAUDE.md` — operational rules (hard rules, MCP usage, schema-driven pattern)
- `.planning/REQUIREMENTS.md` — 47 v1 requirements with traceability
- `.planning/ROADMAP.md` — 8-phase roadmap derived from §13

## Current Position

**Phase:** 2 — Schema Engine & Generators (next)
**Plan:** 02-01 (next) — TBD
**Status:** Phase 1 complete. Plan 01-05 landed the validation harness: 3 unit tests (env coverage, .mcp.json shape, pool defaults), 1 grep enforcement test (DB-04 sqlc-only), 1 build-tagged integration test (DB-01..DB-03 + audit_log REVOKE), 4 smoke scripts (db, migrate, healthz, dev). All Phase 1 requirements (INFRA-01..06, DB-01..05) now have verifying artifacts. `go test ./...` and `golangci-lint run` both clean.
**Progress:** 1/8 phases complete

```
[X-------] 1/8 phases
 1 2 3 4 5 6 7 8
 ■ □ □ □ □ □ □ □
```

## Performance Metrics

| Metric | Value |
|--------|-------|
| v1 requirements | 47 |
| Mapped to phases | 47 (100%) |
| Phases | 8 |
| Phases complete | 1 |
| Plans complete | 5 |
| Plan 01-03 duration | 88s (3 tasks, 6 files) |
| Plan 01-04 duration | 1500s (4 tasks, 19 files) |
| Plan 01-05 duration | 193s (3 tasks, 9 files) |

## Accumulated Context

### Key Decisions
- **Module path locked (Plan 01-01):** `github.com/radulin4a/agentcms`; Go 1.26.1 toolchain
- **godoc-mcp invocation (Plan 01-01):** `go run github.com/yikakia/godoc-mcp-server@latest` (no npx form upstream — Assumption A2 resolved)
- **Postgres dev image (Plan 01-02):** `postgres:17` with named volume `agentcms_pgdata` (explicit `name:` field for stability across `down -v`)
- **Composite FK pattern (Plan 01-02):** `content_types(id, current_schema_version) → schema_definitions(content_type_id, version)` declared `DEFERRABLE INITIALLY DEFERRED` — Phase 2 inserts content_type + first schema_definition in one transaction
- **Capabilities uniqueness (Plan 01-02):** TWO partial UNIQUE indexes (per-type vs global) instead of one ambiguous UNIQUE — handles NULL `content_type_id` semantics correctly
- **agentcms_app role (Plan 01-02):** created with NO GRANTs at all; all GRANTs deferred to Plan 03's migration 0006 per D-06/D-10
- **audit_log partitioning (Plan 01-03):** native Postgres declarative range partitioning on created_at; PK is composite (created_at, id); 4 monthly partitions pre-created in 0004; Phase 4 River cron owns ongoing rollover
- **No FK from audit_log.actor_id to actors.id (Plan 01-03):** application-layer validation only; avoids partitioned-table FK complications
- **RLS scaffolds (Plan 01-03):** ENABLE + FORCE on content + audit_log; 5 scaffold policies reference current_setting('app.actor_id', true); Phase 3 must replace USING/WITH CHECK with capability-table EXISTS lookups
- **audit_log append-only (Plan 01-03):** REVOKE UPDATE/DELETE/TRUNCATE on parent + all 4 partitions via DO loop; ALTER DEFAULT PRIVILEGES locks future tables (Pitfall 4 mitigation for Phase 4 partition rollover)
- **Phase 3 connection pattern (handoff from Plan 01-03):** MUST use SET LOCAL app.actor_id inside an explicit transaction; bare SET leaks across pgxpool checkouts (Pitfall 3)
- **sqlc config locked (Plan 01-04):** v2 with `sql_package: pgx/v5`, `package: dbgen`, `out: internal/db/generated`; emit_pointers_for_null_types + emit_interface
- **pgx pool defaults locked (Plan 01-04):** MaxConns=20, MinConns=2, MaxConnLifetime=30m, MaxConnIdleTime=5m, RuntimeParams.statement_timeout=10000ms; Phase-3 SET LOCAL pattern documented in `internal/db/pool.go` package doc comment
- **Echo middleware order locked (Plan 01-04):** `Recover -> RequestID -> Secure -> RequestLogger(slog JSON)`
- **/healthz contract locked (Plan 01-04):** `pool.Ping` wrapped in `context.WithTimeout(2s)`; 200 `{"status":"ok","db":"ok"}` or 503 `{"status":"degraded","db":"unreachable"}` (D-15 sole sqlc-bypass exception)
- **Hello page locked (Plan 01-04):** `internal/web/layouts/base.templ` + `internal/web/pages/hello.templ`; UI-SPEC copy + single accent (`btn btn-primary` on /healthz CTA); base.templ ships the `<body>` tag templ proxy needs
- **Tailwind 4 CSS-first (Plan 01-04):** `internal/web/styles/input.css` is two lines (`@import "tailwindcss"; @plugin "daisyui";`); built one-shot via `tailwindcss-extra` (DaisyUI bundled — Pitfall 2)
- **echo/v4 v4.15.2 only (Plan 01-04):** no `echo/v5` or `labstack/echox` anywhere in go.mod/go.sum/source (Pitfall 5)
- **DB-04 grep allow-list locked (Plan 01-05):** exactly `^internal/db/pool.go:` — Phase 3+ MUST add new DB access via sqlc, never by extending pool.go. Regex covers Exec|Query|QueryRow|SendBatch|CopyFrom (pgx/v5.9 surface)
- **Integration test gating (Plan 01-05):** `tests/migrations_test.go` uses build tag `integration`; runs only via `go test -tags integration ./tests/...` and only when DATABASE_URL_SUPERUSER + DATABASE_URL are set (T-1-25 destructive-action mitigation)
- **Taskfile test target chain locked (Plan 01-05):** unit -> integration -> smoke-db -> smoke-migrate -> smoke-healthz; smoke-dev is in `task test:dev` (manual mode)
- **Stack:** Go + Echo + templ + HTMX + Alpine.js + Tailwind/DaisyUI + Postgres + pgx + sqlc + golang-migrate + River + MCP Go SDK (per PROJECT.md §7)
- **MCP transport (v0.1):** stdio only; HTTP transport deferred to v0.2 (per PROJECT.md §11)
- **Schema definition format:** to be resolved during Phase 2 (PROJECT.md §11 open question — JSON Schema with extensions vs. Go-typed DSL)
- **Granularity:** standard; sequential execution (parallelization disabled)
- **Roadmap derived from PROJECT.md §13 build sequence:** 11 build steps grouped into 8 phases

### Hard Rules (encoded across phases)
- Agents cannot be admins (ACTOR-03, Phase 3)
- Agents cannot register or modify other agents (Phase 3, Phase 5)
- Every state-changing handler writes to audit log (AUDIT-01, Phase 4)
- Capability checks at both handler and DB layer (ACTOR-07, Phase 3)
- Prompt contents NEVER stored — only SHA-256 hashes (AUDIT-03, Phase 4)
- MCP server NEVER exposes user-management tools (MCP-08, Phase 5)
- Generated files carry `// Code generated by agentcms. DO NOT EDIT.` header (SCHEMA-10, Phase 2)
- Secrets only via environment variables; never log secrets, API keys, or prompts

### Open Todos
- Phase 2 plan-set (schema engine + generators) — to be planned via `/gsd-plan-phase 2`

### Blockers
- (none)

### Open Questions (from PROJECT.md §11, to resolve during build)
- Schema definition format — JSON Schema with extensions vs. Go-typed DSL (resolves in Phase 2)
- Theme primitives — smallest set of templ component slots for v1 (resolves in Phase 7)
- Voice prompt exposure as MCP prompts — naming convention, parameterization (resolves in Phase 5)
- sqlc vs. hand-written queries for the dynamic JSONB `content.fields` column (resolves in Phase 2 / Phase 3)
- Author field semantics — confirmed: `SoftwareApplication` for agents with sponsor as `publisher` (PUBLIC-06, Phase 7)

## Session Continuity

**Last action:** Plan 01-05 executed — validation harness: 3 unit tests (env coverage, .mcp.json shape, pool defaults), 1 grep enforcement test for DB-04, 1 build-tagged integration test for DB-01..DB-03 + audit_log REVOKE, 4 smoke scripts (db/migrate/healthz/dev), Taskfile test target rewired to chain unit -> integration -> smoke. 4 commits: 168b85a, 8e8c7d5, 205adad, 7daf7de. `go test ./...` passes; `golangci-lint run` 0 issues; `go vet -tags integration ./tests/...` clean.
**Next action:** Begin Phase 2 — Schema Engine & Generators (run `/gsd-plan-phase 2`).

**Files of record:**
- `.planning/PROJECT.md`
- `.planning/REQUIREMENTS.md`
- `.planning/ROADMAP.md`
- `.planning/STATE.md` (this file)
- `.planning/config.json`

---
*State initialized: 2026-05-08 by gsd-roadmapper*
