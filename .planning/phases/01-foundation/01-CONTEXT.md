# Phase 1: Foundation - Context

**Gathered:** 2026-05-09
**Status:** Ready for planning

<domain>
## Phase Boundary

Phase 1 delivers a bootable dev environment: `task dev` produces a hot-reloading Echo binary connected to a Postgres instance with all v0.1 baseline tables created, RLS policies in place on `content` and `audit_log`, and `audit_log` partitioned by month with no UPDATE/DELETE grants for the app role. A "hello world" templ page proves the full templ → Tailwind/DaisyUI → Echo → browser pipeline end-to-end.

In scope: project skeleton (go.mod, Taskfile, docker-compose, .env.example, .mcp.json), Postgres + golang-migrate baseline, sqlc wiring, hot-reload dev loop, hello-world page exercising the full render stack, lint/test scaffolding.

Out of scope: schema-driven generators (Phase 2), actor model and capability *checks* (Phase 3 — RLS policies are scaffolded in Phase 1 with no capabilities yet to exercise them), audit log middleware wiring (Phase 4), MCP server (Phase 5), admin UI (Phase 6), public renderer (Phase 7).

</domain>

<decisions>
## Implementation Decisions

### Dev loop orchestration

- **D-01:** Use **overmind + Procfile** as the `task dev` orchestrator. `task dev` shells into `overmind start`. Cost accepted: developers must `brew install overmind` (or hivemind on non-Mac). Rationale: per-process color-coded logs, per-process restart, and trivial extension when Phase 4+ add postgres/river to the dev stack.
- **D-02:** Procfile lines (Phase 1):
  - `templ: templ generate --watch --proxy="http://localhost:8080" --proxybind="0.0.0.0" --proxyport=7331 --notify-proxy`
  - `air: air -c .air.toml` (watches `.go` only; `_templ.go` excluded; rebuilds and runs the Echo binary on :8080)
  - `tailwind: tailwindcss -i ./internal/web/styles/input.css -o ./internal/web/static/app.css --watch` (use `--notify-proxy` via templ's CLI when CSS changes — wire as a post-build hook or a small wrapper)
  - `gopls: gopls -mcp.listen=localhost:8092` (long-lived, satisfies CLAUDE.md "gopls MCP must be running")
- **D-03:** `.air.toml` MUST set `exclude_regex = [".*_templ.go"]` and exclude `tmp/` and any generated dirs. Without this, air rebuilds infinitely on templ codegen. This is the single most common templ+air footgun — call it out in the planner's task spec.
- **D-04:** Browser live-reload is enabled via templ's native `--proxy` on **:7331** (auto-injects reload script before `</body>`; no manual `<script>` tag). Caveats baked into hello-world: response must be `Content-Type: text/html`, contain a real `<body>` tag, and be uncompressed in dev. **Developers visit http://localhost:7331, not :8080, in dev.**

### Postgres dev environment

- **D-05:** Postgres **17** in docker-compose with a named persistent volume (`agentcms_pgdata`). Default port **5432**; if conflict, override via `POSTGRES_HOST_PORT` env. Single service, no replicas in v0.1.
- **D-06:** docker-compose creates the `postgres` superuser only. Migration **0000** creates the `agentcms_app` role with limited grants. Migrations run as superuser; the application connects as `agentcms_app` via `DATABASE_URL` in `.env`. Rationale: role creation lives in migration history → reproducible from a fresh volume.

### Migrations & RLS layout

- **D-07:** Baseline migrations are split **one-per-concern**, not one giant 0001_init and not one-per-table:
  - `0000_app_role.up.sql` — create `agentcms_app` role
  - `0001_actors_sponsorships.up.sql` — `actors`, `sponsorships`
  - `0002_content_types_schema_definitions.up.sql` — `content_types`, `schema_definitions`
  - `0003_content_capabilities.up.sql` — `content`, `capabilities`
  - `0004_audit_log_partitioned.up.sql` — `audit_log` parent + initial partitions
  - `0005_rls_policies.up.sql` — RLS policies on `content` and `audit_log` (placeholders that compile against the empty capability set)
  - `0006_grants.up.sql` — grants for `agentcms_app` (no UPDATE/DELETE on `audit_log`; SELECT/INSERT/UPDATE/DELETE on others as appropriate)
  - Each `up.sql` has a corresponding `down.sql`.
- **D-08:** RLS policies live in their **own migration** (0005), not inline with each table. Easier to scan the policy surface; tables can be loaded in test fixtures before policies kick in if needed. Policies in v0.1 are scaffolded — they reference `actors` and `capabilities` but no actual capabilities exist yet. Phase 3 will populate the rules; Phase 1's job is to prove RLS is *on* and the structure is correct.

### Audit log partitioning

- **D-09:** Native Postgres declarative partitioning: `CREATE TABLE audit_log (...) PARTITION BY RANGE (created_at)`. No pg_partman. Pre-create the **current month plus next 3 months** of partitions in migration 0004. A future River cron job (added in Phase 4 when River lands) will roll partitions forward; Phase 1 does NOT create that job. Document this gap explicitly in the planner output so Phase 4 picks it up.
- **D-10:** App role (`agentcms_app`) has **NO UPDATE, NO DELETE** grants on `audit_log` (parent or partitions). INSERT + SELECT only. This is the append-only enforcement. Migration 0006 must explicitly REVOKE UPDATE/DELETE if any default privilege grants them.

### Taskfile + tooling

- **D-11:** Single flat `Taskfile.yml` at repo root. Tasks: `dev`, `sqlc`, `templ`, `lint`, `test`, `migrate:up`, `migrate:down`, `db:reset`, `gen` (runs `sqlc` + `templ` together), `bootstrap` (placeholder for Phase 3). Includes-based splitting deferred until task count gets unwieldy.
- **D-12:** `task sqlc` runs **manually** after `.sql` edits (per CLAUDE.md). No sqlc watcher in the Procfile — generated code is committed and noisy regen is wasteful. Same for `task templ` outside dev mode (in dev, the templ Procfile line handles it).
- **D-13:** `golangci-lint` config is **strict from day one**: `errcheck`, `govet`, `staticcheck`, `revive`, `gosec`, `sqlclosecheck`, plus standard `gofmt`/`goimports`. Fail CI on any. Matches CLAUDE.md's "strict config" expectation.

### "Hello world" page

- **D-14:** Phase 1's hello-world is a **templ component styled with DaisyUI** rendered by an Echo route at `/`. It must exercise the full pipeline: `.templ` → `_templ.go` (templ generate) → Echo handler → Tailwind-compiled CSS (DaisyUI classes resolved) → browser. Anything less doesn't actually verify Phase 1's success criterion.
- **D-15:** Add a `/healthz` endpoint that pings the Postgres pool and returns 200/503 + JSON. Used by `task test` smoke tests and CI to verify the binary actually connects to the DB. Does NOT use sqlc (it's a `pool.Ping`); this is the one allowed exception to "all DB access via sqlc" because there's no query, just a connection probe.

### .mcp.json contents (Phase 1 ships this)

- **D-16:** `.mcp.json` ships configured for **Context7**, **gopls** (pointing at the dev `localhost:8092`), and **godoc-mcp**. Per CLAUDE.md these are mandatory for downstream phases; shipping them in Phase 1 means Phase 2+ developers and agents have them by default.

### Claude's Discretion

- Exact `.air.toml` contents (beyond the `_templ.go` exclude — that's locked).
- Exact `docker-compose.yml` shape (image tag, healthcheck command, named-volume name beyond `agentcms_pgdata`).
- Exact `.env.example` variable list (must cover at minimum: `DATABASE_URL`, `POSTGRES_HOST_PORT`, `KEK` placeholder for Phase 3, `LOG_LEVEL`).
- Exact `pgx` pool config values (max conns, statement timeout) — pick sane defaults; document in CLAUDE.md if non-obvious.
- DaisyUI theme used for the hello-world page (default theme is fine).
- File-naming for templ components in Phase 1 (Phase 2's generators will impose their own conventions; Phase 1 just needs *something*).

</decisions>

<canonical_refs>
## Canonical References

**Downstream agents MUST read these before planning or implementing.**

### Project-level
- `PROJECT.md` §11 — Open Questions (schema format and other items remain open; not unblocked by Phase 1)
- `PROJECT.md` §12 — Repo Structure (proposed layout; Phase 1 establishes this)
- `PROJECT.md` §13 — Build Sequence (item 1: project skeleton & tooling — this phase)
- `CLAUDE.md` — hard rules (env-only secrets, sqlc-only DB access, audit_log no UPDATE/DELETE, RLS, slog only, Context7 mandatory before unfamiliar APIs)
- `.planning/REQUIREMENTS.md` — INFRA-01 through INFRA-06, DB-01 through DB-05
- `.planning/ROADMAP.md` — Phase 1 success criteria

### External docs (Phase 1 implementers must consult before writing code)
- https://templ.guide/developer-tools/live-reload/ — templ `--proxy` and `--notify-proxy` flags, port :7331, body-tag and Content-Type requirements
- https://templ.guide/developer-tools/live-reload-with-other-tools/ — splitting watchers (templ + air + tailwind) without rebuild loops
- https://github.com/a-h/templ/discussions/596 — recommended air + templ + tailwind setup; the `_templ.go` exclude pattern
- https://github.com/air-verse/air — current maintained air fork (cosmtrek/air is dormant; use air-verse/air v1.63+)
- https://go.dev/gopls/features/mcp — `gopls -mcp.listen` flag (gopls v0.20.0+, July 2025)
- https://github.com/DarthSim/overmind — Procfile orchestrator (or hivemind for non-tmux environments)
- Postgres 17 declarative partitioning docs (`PARTITION BY RANGE`) — for the audit_log structure

**Use Context7 (`mcp__context7__*`) before writing the first line of code that uses templ, echo, sqlc, pgx, or air APIs** — per CLAUDE.md hard rule. The phase researcher should pull current API docs into RESEARCH.md.

</canonical_refs>

<code_context>
## Existing Code Insights

The repo is greenfield. Only `CLAUDE.md` and `PROJECT.md` exist at the time of Phase 1.

### Reusable Assets

None — Phase 1 is establishing them.

### Established Patterns

None yet — Phase 1 *defines* the conventions that all later phases follow:
- Go module path (TBD by planner; default to `github.com/<owner>/agentcms` or whatever `go.mod` records)
- Directory layout per PROJECT.md §12
- Migration file naming `NNNN_description.{up,down}.sql`
- Generated-file header `// Code generated by agentcms. DO NOT EDIT.` (Phase 2 will use this; Phase 1 doesn't generate yet)

### Integration Points

- `task dev` is the developer entry point — every later phase adds capability behind this command, not a new command
- `Taskfile.yml`, `Procfile`, `.air.toml`, `docker-compose.yml`, `.env.example`, `.mcp.json` — all created in Phase 1, all extended in later phases (don't reinvent in Phase 2+)

</code_context>

<specifics>
## Specific Ideas

- The orchestrator preference (overmind + Procfile) is informed by the multi-process reality of the dev stack: as Phase 4+ adds River, MCP server, and possibly more watchers, a Procfile scales without rewriting `task dev`. Taskfile-only parallel deps would have been the "no-install" choice; the user chose the better-UX option explicitly.
- The "templ self-supervises" pattern was rejected because it doesn't manage Tailwind or gopls-mcp.
- `_templ.go` rebuild-loop avoidance is the single highest-risk Phase 1 detail — surface it in the plan as a discrete verification step.
- Phase 1 RLS policies are *scaffolds*, not *behavior*. Phase 3 fills in actor-aware policy logic. Don't let the planner overscope policy completeness in Phase 1.
- The audit_log partition forward-creation cron job is intentionally **deferred to Phase 4** (when River exists). Phase 1 pre-creates 4 months and notes the gap.

</specifics>

<deferred>
## Deferred Ideas

- **Schema definition format** (JSON Schema vs Go DSL) — PROJECT.md §11 open question; resolved in Phase 2 discuss/plan, not Phase 1.
- **River background jobs** — first appears in Phase 4. Phase 1 does NOT add the River dependency or migrations.
- **Audit-log partition forward-creation cron** — implemented in Phase 4 once River is present. Phase 1 only pre-creates current + 3 months.
- **Capability rule logic in RLS** — Phase 3 fills in. Phase 1 scaffolds the policies referencing `actors`/`capabilities`.
- **Production deployment** (Dockerfile for prod image, secrets management beyond `.env`, CI pipeline) — out of v0.1 scope per PROJECT.md.
- **Multiple themes / theme primitives** — PROJECT.md §11 open question; not a v0.1 concern.

</deferred>

---

*Phase: 01-foundation*
*Context gathered: 2026-05-09*
</content>
</invoke>