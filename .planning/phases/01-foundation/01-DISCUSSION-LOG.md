# Phase 1: Foundation - Discussion Log

> **Audit trail only.** Do not use as input to planning, research, or execution agents.
> Decisions are captured in CONTEXT.md — this log preserves the alternatives considered.

**Date:** 2026-05-09
**Phase:** 01-foundation
**Areas discussed:** Hot-reload dev loop, Postgres + migrations + RLS, Audit log partitioning, Taskfile + 'hello world' baseline

---

## Hot-reload dev loop

Research delegated to a general-purpose agent (Context7 + web). Key findings:
- Modern templ pattern is **three independent watchers** (air for `.go`, templ for `.templ`, tailwind for CSS), not one big air task — eliminates the `_templ.go` rebuild loop.
- `air-verse/air` is the maintained fork (cosmtrek/air dormant).
- gopls `-mcp.listen` shipped in **gopls v0.20.0 (July 2025)**; designed long-lived; safe alongside editor's gopls.
- `templ generate --watch --proxy` listens on **:7331**, auto-injects reload script (no manual tag); requires text/html + body tag + uncompressed.

### Q: Which orchestrator runs the dev loop?

| Option | Description | Selected |
|--------|-------------|----------|
| overmind + Procfile | Per-process color logs, restart, requires `brew install overmind` | ✓ |
| Taskfile parallel `--parallel` | Pure Taskfile, no install; logs interleave; no per-proc restart | |
| templ self-supervises (`--cmd`) | One templ command runs Go; doesn't manage tailwind/gopls | |

**User's choice:** overmind + Procfile

### Q: Run gopls -mcp.listen as part of `task dev`?

| Option | Description | Selected |
|--------|-------------|----------|
| Yes, in the Procfile/Taskfile | Long-lived on :8092; satisfies CLAUDE.md | ✓ |
| Separate `task gopls` | Lighter dev; easy to forget | |

**User's choice:** Yes, in the Procfile/Taskfile

### Q: Browser live-reload via templ --proxy?

| Option | Description | Selected |
|--------|-------------|----------|
| Yes — templ --proxy on :7331 | Auto-injects, tailwind uses --notify-proxy | ✓ |
| Skip in v0.1 | Manual refresh | |

**User's choice:** Yes — templ --proxy on :7331

---

## Postgres + migrations + RLS

### Q: How should baseline migrations be split?

| Option | Description | Selected |
|--------|-------------|----------|
| One per concern | 0001_actors_sponsorships, 0002_content_types_schema, ... 0006_grants | ✓ |
| One big 0001_init | Single migration creates everything | |
| One per table + one for RLS/grants | Fine-grained, lots of files | |

**User's choice:** One per concern

### Q: Where do RLS policies and grants live?

| Option | Description | Selected |
|--------|-------------|----------|
| Separate migration after tables | Easier to scan policy surface | ✓ |
| Inline with each table | More cohesive per-table | |

**User's choice:** Separate migration after tables

### Q: Postgres version + how to provision the app role?

| Option | Description | Selected |
|--------|-------------|----------|
| PG 17 + app role in migration 0000 | Reproducible from fresh volume | ✓ |
| PG 17 + role in docker init script | Cleaner separation; role outside migration history | |
| PG 16 LTS instead of 17 | Older LTS, no hard reason | |

**User's choice:** PG 17 + app role in migration 0000

### Q: audit_log monthly partitioning strategy?

| Option | Description | Selected |
|--------|-------------|----------|
| Native PARTITION BY RANGE + pre-create N months | Plain Postgres, no extension | ✓ |
| pg_partman extension | Auto-creation, adds dependency | |
| Native, one-month-only for v0.1 | Risk of cross-month-boundary failures | |

**User's choice:** Native PARTITION BY RANGE + pre-create N months (current + 3 future)

---

## Audit log partitioning approach

(Resolved as part of Postgres + migrations + RLS area — see Q4 above.)

---

## Taskfile + 'hello world' baseline

### Q: Taskfile.yml organization?

| Option | Description | Selected |
|--------|-------------|----------|
| Flat tasks with grouped includes | Greppable; common Go project shape | ✓ |
| Namespaced via includes/ | Scales at 50+ tasks; overkill at v0.1 | |

**User's choice:** Flat tasks with grouped includes

### Q: How does `task sqlc` integrate with the dev loop?

| Option | Description | Selected |
|--------|-------------|----------|
| Manual: `task sqlc` after .sql edits | Per CLAUDE.md; no watcher noise | ✓ |
| sqlc watcher in Procfile | Auto-regen; risk of races | |

**User's choice:** Manual: `task sqlc` after .sql edits

### Q: How minimal is the Phase 1 'hello world' page?

| Option | Description | Selected |
|--------|-------------|----------|
| templ component + DaisyUI baseline | Exercises full pipeline | ✓ |
| Plain HTML, no DaisyUI yet | Doesn't prove full pipeline | |
| Static index + /healthz | Adds DB-connection check | |

**User's choice:** templ component + DaisyUI baseline (with `/healthz` added as a Claude's-discretion extra — captured in D-15)

### Q: golangci-lint config strictness?

| Option | Description | Selected |
|--------|-------------|----------|
| Strict default — errcheck, govet, staticcheck, revive, gosec, sqlclosecheck | Matches CLAUDE.md "strict config" | ✓ |
| Minimal — just govet + staticcheck | Less friction; conflicts with CLAUDE.md | |

**User's choice:** Strict default

---

## Claude's Discretion

- `.air.toml` contents beyond the mandatory `_templ.go` exclude
- `docker-compose.yml` shape (image tag, healthcheck, volume name)
- `.env.example` variable list (must include DATABASE_URL, POSTGRES_HOST_PORT, KEK placeholder, LOG_LEVEL)
- `pgx` pool config defaults (max conns, statement timeout)
- DaisyUI theme used for hello-world (default theme is fine)
- Phase 1 templ component file naming

## Deferred Ideas

- Schema definition format (Phase 2)
- River background jobs (first appears Phase 4)
- audit_log partition forward-creation cron (Phase 4, after River lands)
- Capability rule logic in RLS (Phase 3)
- Production deployment, multiple themes — out of v0.1
</content>
</invoke>
