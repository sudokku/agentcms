---
phase: 01-foundation
plan: 03
subsystem: db/migrations
tags: [postgres, partitioning, rls, grants, audit-log, append-only, security]
requires:
  - 01-02 (baseline tables: actors, sponsorships, content_types, schema_definitions, content, capabilities)
  - 01-01 (agentcms_app role with no grants)
provides:
  - audit_log table partitioned by month (4 monthly partitions pre-created)
  - Row Level Security ENABLED + FORCED on content and audit_log
  - 5 RLS scaffold policies referencing app.actor_id GUC
  - Locked grant matrix for agentcms_app
  - audit_log REVOKE UPDATE/DELETE/TRUNCATE (CLAUDE rule #3 enforced at DB layer)
  - ALTER DEFAULT PRIVILEGES guarding future tables (Phase 4 partition rollover)
affects:
  - Phase 3 (capability checks): must replace RLS scaffold policies with capability-table-driven logic
  - Phase 3 connection setup: must use SET LOCAL app.actor_id (NOT bare SET) — Pitfall 3
  - Phase 4 audit middleware: writes to audit_log via INSERT only; UPDATE/DELETE blocked
  - Phase 4 River cron: must extend partitions monthly AND re-issue GRANT/REVOKE per new partition
tech-stack:
  added: []
  patterns:
    - PostgreSQL declarative range partitioning (PARTITION BY RANGE)
    - DO $$ blocks for dynamic partition creation
    - FORCE ROW LEVEL SECURITY (subjects table owner to RLS)
    - current_setting('app.actor_id', true) GUC for actor identity
    - ALTER DEFAULT PRIVILEGES for future-table protection
key-files:
  created:
    - internal/db/migrations/0004_audit_log_partitioned.up.sql
    - internal/db/migrations/0004_audit_log_partitioned.down.sql
    - internal/db/migrations/0005_rls_policies.up.sql
    - internal/db/migrations/0005_rls_policies.down.sql
    - internal/db/migrations/0006_grants.up.sql
    - internal/db/migrations/0006_grants.down.sql
  modified: []
decisions:
  - "audit_log uses native declarative partitioning with PRIMARY KEY (created_at, id) — partition key must be in PK (D-09)"
  - "No FK from audit_log.actor_id to actors.id — kept at application layer; partitioned-table FK constraints add complexity for retroactive loads"
  - "FORCE ROW LEVEL SECURITY applied so even table owner is subject to RLS (T-1-14 mitigation)"
  - "Pre-create 4 monthly partitions in Phase 1; Phase 4 owns ongoing rollover"
  - "ALTER DEFAULT PRIVILEGES is the unbypassable belt-and-suspenders for Phase 4 partition rollover (Pitfall 4)"
metrics:
  duration_seconds: 88
  completed_date: 2026-05-09
  tasks_completed: 3
  files_created: 6
---

# Phase 01 Plan 03: Audit Log + RLS + Grants Summary

Add migration 0004 (audit_log monthly-partitioned), 0005 (RLS scaffold policies on content + audit_log), and 0006 (grant matrix with REVOKE making audit_log append-only at the DB layer).

## What Landed

### Migration 0004 — `audit_log` partitioned (commit `ba19ab2`)

- `audit_log` parent table with PARTITION BY RANGE (created_at)
- Column shape per PROJECT.md §6: id (IDENTITY), actor_id, sponsor_id, action, content_type, content_id, delta jsonb, model, prompt_hash, created_at
- PRIMARY KEY is composite (created_at, id) — partition key must be in PK
- DO block pre-creates 4 partitions: current month + 3 forward (audit_log_YYYY_MM)
- 3 indexes on parent (auto-propagate to partitions): actor_id; content_id partial WHERE NOT NULL; action
- `prompt_hash` column reserved for SHA-256 hex (CLAUDE rule #8 — prompts never persist)
- down.sql: `DROP TABLE IF EXISTS audit_log CASCADE` drops partitions atomically (Pitfall 7)

### Migration 0005 — RLS scaffold policies (commit `8713470`)

- ALTER TABLE ENABLE + FORCE ROW LEVEL SECURITY on `content` and `audit_log`
- 5 scaffold policies referencing `current_setting('app.actor_id', true)`:
  - `content_select_scaffold` — actor_id GUC set + actor exists in actors table
  - `content_insert_scaffold` — actor_id GUC set
  - `content_update_scaffold` — actor_id GUC set (USING + WITH CHECK)
  - `audit_log_insert_scaffold` — row's actor_id matches GUC
  - `audit_log_select_scaffold` — actor_id GUC set
- Policies bound TO `agentcms_app`
- down.sql drops policies and disables RLS in reverse order

### Migration 0006 — Grants + REVOKE + ALTER DEFAULT PRIVILEGES (commit `795b853`)

- `GRANT USAGE ON SCHEMA public TO agentcms_app`
- 6 baseline tables (actors, sponsorships, content_types, schema_definitions, content, capabilities): `GRANT SELECT, INSERT, UPDATE, DELETE`
- `audit_log` parent: `GRANT SELECT, INSERT` + `REVOKE UPDATE, DELETE, TRUNCATE` (CLAUDE rule #3, T-1-12 mitigation)
- DO loop applies same parent grants to all 4 existing partitions (Pitfall 4 — partition grants don't auto-inherit)
- `GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public`
- `ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public REVOKE UPDATE, DELETE, TRUNCATE ON TABLES FROM agentcms_app` — future tables auto-inherit no-UPDATE/DELETE rule
- `ALTER DEFAULT PRIVILEGES ... GRANT USAGE, SELECT ON SEQUENCES` for future sequences
- down.sql reverses default privileges, partition grants, table grants, schema usage

## Hard-Rule Enforcement

| Rule | How enforced |
| --- | --- |
| CLAUDE #3 audit-append-only | `REVOKE UPDATE, DELETE, TRUNCATE ON audit_log FROM agentcms_app` (parent + all partitions); `ALTER DEFAULT PRIVILEGES` covers future partitions |
| CLAUDE #4 capability checks at handler AND DB | RLS scaffold present; Phase 3 will tighten USING/WITH CHECK with capability-table EXISTS lookups |
| CLAUDE #8 never persist prompts | `prompt_hash text` column reserved; `delta jsonb` documented for before/after content delta only |

## Threat Mitigations

- **T-1-12** (audit tampering via UPDATE/DELETE) — REVOKE at GRANT layer covers parent + partitions; default privileges cover future partitions.
- **T-1-13** (Phase 4 partition rollover skips GRANT/REVOKE) — ALTER DEFAULT PRIVILEGES is the safety net.
- **T-1-14** (table owner bypasses RLS) — FORCE ROW LEVEL SECURITY applies even to owner.
- **T-1-15** (GUC leak across pool checkouts) — documented in 0005 leading comment; Phase 3 must use SET LOCAL.
- **T-1-16** (RLS too permissive in Phase 1) — accepted; scaffolds; no production data; Phase 3 hardens.
- **T-1-17** (raw prompts in `delta`) — `prompt_hash` column reserved; Phase 4 audit middleware MUST hash before insert.

## Critical Handoffs

### To Phase 3 (capabilities + actor identity)

1. **Use `SET LOCAL app.actor_id = '...'` inside an explicit transaction.** NEVER bare `SET` — that leaks across pgxpool checkouts (Pitfall 3). The 5 RLS policies all read this GUC.
2. **Replace the 5 scaffold policies** with capability-table-driven logic (`EXISTS (SELECT 1 FROM capabilities WHERE actor_id = ... AND verb = ... AND resource_type = ...)`). The current scaffolds are intentionally permissive (T-1-16, accepted).

### To Phase 4 (River background jobs + audit middleware)

1. **Audit middleware INSERTs only.** Code must hash prompt content (SHA-256 hex) into `prompt_hash`; never store the raw prompt anywhere — neither in `delta` nor in `prompt_hash`.
2. **Partition rollover River cron** must:
   - Create next month's partition with `CREATE TABLE audit_log_YYYY_MM PARTITION OF audit_log FOR VALUES FROM (...) TO (...)`
   - Explicitly issue `GRANT SELECT, INSERT ON audit_log_YYYY_MM TO agentcms_app`
   - Explicitly issue `REVOKE UPDATE, DELETE, TRUNCATE ON audit_log_YYYY_MM FROM agentcms_app`
   - The `ALTER DEFAULT PRIVILEGES` is a safety net but explicit GRANT/REVOKE keeps audits clean and intent visible.
3. **`prompt_hash` is hex-encoded SHA-256.** Document the hashing contract before storing anything.

## Verification Status

Static verification only in this plan (file existence + grep checks); per-task `<verify><automated>` blocks all returned VERIFY OK.

Live database verification (will run in Plan 01-05's integration test, build tag `integration`):
1. `task migrate:up` applies all 7 migrations cleanly
2. `\dt` shows 7 tables
3. `SELECT count(*) FROM pg_inherits WHERE inhparent = 'audit_log'::regclass` returns 4
4. `psql $DATABASE_URL -c "UPDATE audit_log SET action = 'x'"` fails with ERROR 42501 — **load-bearing assertion**
5. `pg_class.relrowsecurity` and `relforcerowsecurity` both `t` for content + audit_log
6. `task migrate:down` ×7 reverses cleanly

## Deviations from Plan

None — plan executed exactly as written. The plan provided verbatim SQL grounded in RESEARCH §Pattern 3 and §Pattern 4; no deviation rules triggered, no new APIs encountered (only Postgres DDL, already documented in PATTERNS.md).

## Commits

- `ba19ab2` feat(01-03): add migration 0004 audit_log partitioned by month
- `8713470` feat(01-03): add migration 0005 RLS scaffold policies on content and audit_log
- `795b853` feat(01-03): add migration 0006 grants matrix and audit_log REVOKE

## Self-Check: PASSED

Files verified to exist:
- FOUND: internal/db/migrations/0004_audit_log_partitioned.up.sql
- FOUND: internal/db/migrations/0004_audit_log_partitioned.down.sql
- FOUND: internal/db/migrations/0005_rls_policies.up.sql
- FOUND: internal/db/migrations/0005_rls_policies.down.sql
- FOUND: internal/db/migrations/0006_grants.up.sql
- FOUND: internal/db/migrations/0006_grants.down.sql

Commits verified to exist: ba19ab2, 8713470, 795b853.
