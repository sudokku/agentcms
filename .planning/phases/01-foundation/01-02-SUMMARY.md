---
phase: 01-foundation
plan: 02
subsystem: db
tags: [docker-compose, postgres, migrations, golang-migrate, schema, rls-prep]

requires:
  - "01-01: .env.example documents POSTGRES_HOST_PORT, DATABASE_URL, DATABASE_URL_SUPERUSER"
  - "01-01: Taskfile.yml wires migrate:up / migrate:down / db:reset"
provides:
  - "docker-compose Postgres 17 dev service with named volume agentcms_pgdata"
  - "Migrations 0000-0003 (app role + 6 baseline tables) with matching down files"
  - "agentcms_app role created (LOGIN, NOSUPERUSER, NOINHERIT, NOCREATEDB, NOCREATEROLE) — no GRANTs yet (those land in 0006/Plan 03)"
  - "pgcrypto extension enabled for gen_random_uuid()"
  - "actors discriminator + CLAUDE rule #5 enforced in CHECK (agents cannot be admins)"
  - "Sponsorships unique-per-agent (one sponsor per agent) + self-sponsor prevention"
  - "Composite deferred FK from content_types(id, current_schema_version) → schema_definitions(content_type_id, version)"
  - "Capabilities partial UNIQUE indexes that respect NULL content_type_id semantics"
affects: [01-03, 01-04, 01-05, 02-schema, 03-actor, 04-app]

tech-stack:
  added: [postgres-17, pgcrypto]
  patterns:
    - "One-per-concern migration files (D-07): role, actors+sponsorships, content_types+schema_definitions, content+capabilities"
    - "Locked file naming NNNN_snake_case_description.{up,down}.sql"
    - "Deferred composite FKs to allow multi-row insert sequences in a single transaction"
    - "Partial UNIQUE indexes for nullable optional foreign keys (capabilities.content_type_id)"
    - "REASSIGN OWNED + DROP OWNED before DROP ROLE in down migration (defensive)"

key-files:
  created:
    - docker-compose.yml
    - internal/db/migrations/0000_app_role.up.sql
    - internal/db/migrations/0000_app_role.down.sql
    - internal/db/migrations/0001_actors_sponsorships.up.sql
    - internal/db/migrations/0001_actors_sponsorships.down.sql
    - internal/db/migrations/0002_content_types_schema_definitions.up.sql
    - internal/db/migrations/0002_content_types_schema_definitions.down.sql
    - internal/db/migrations/0003_content_capabilities.up.sql
    - internal/db/migrations/0003_content_capabilities.down.sql
  modified: []

key-decisions:
  - "docker-compose pins to image: postgres:17 (not 17.4) — accept upstream patch float"
  - "Healthcheck (pg_isready) interval 2s/timeout 3s/retries 15 — Plan 05 smoke scripts can wait deterministically"
  - "agentcms_app dev password is the literal 'changeme'; production overrides via ALTER ROLE outside migrations (T-1-09 accepted)"
  - "Composite FK on content_types declared DEFERRABLE INITIALLY DEFERRED so Phase 2 can INSERT a content_type and its first schema_definition in one transaction"
  - "actors CHECK constraint enforces agents-cannot-be-admins at SQL layer (T-1-08 mitigation, CLAUDE rule #5 enabling)"
  - "Sponsorship 'sponsor must be human' is NOT enforced in SQL — deferred to Phase 3 application code (T-1-10)"
  - "Capabilities UNIQUE split into two partial indexes (per-type vs global) rather than one ambiguous UNIQUE — handles NULL semantics correctly"

requirements-completed: [INFRA-02, INFRA-04, DB-01]

duration: ~2min
completed: 2026-05-09
---

# Phase 01 Plan 02: docker-compose Postgres + Baseline Migrations Summary

**Postgres 17 dev environment via docker-compose with named volume `agentcms_pgdata`, plus 4 migration pairs (0000–0003) creating the `agentcms_app` role and the 6 non-partitioned baseline tables (actors, sponsorships, content_types, schema_definitions, content, capabilities); audit_log + RLS + grants land in Plan 03.**

## Performance

- **Duration:** ~2 min
- **Started:** 2026-05-09T03:39:27Z
- **Completed:** 2026-05-09T03:40:49Z
- **Tasks:** 3
- **Files created:** 9

## Accomplishments

- `docker-compose.yml` ships a single `postgres:17` service; named volume `agentcms_pgdata` (with explicit `name:` to survive `docker-compose down -v` cycles); port mapping `${POSTGRES_HOST_PORT:-5432}:5432`; pg_isready healthcheck.
- Migration 0000 creates `agentcms_app` with the locked privilege bundle (LOGIN, NOSUPERUSER, NOINHERIT, NOCREATEDB, NOCREATEROLE) and enables `pgcrypto`. The role has **no GRANTs** at this point — that's intentional and Plan 03's job (migration 0006).
- Migration 0001 creates `actors` and `sponsorships`. The `actors` CHECK constraint enforces:
  - humans must have `email`, must NOT have `model`/`provider`/`voice_prompt`/`encrypted_api_key`
  - agents must have `model`+`provider`, must have `role IS NULL` (CLAUDE rule #5 — agents cannot be admins)
- `sponsorships.agent_id` is `UNIQUE NOT NULL` enforcing one-sponsor-per-agent; `agent_id <> sponsor_id` CHECK prevents self-sponsorship.
- Migration 0002 creates `content_types` and `schema_definitions`. The composite FK from `content_types(id, current_schema_version)` → `schema_definitions(content_type_id, version)` is `DEFERRABLE INITIALLY DEFERRED`, letting Phase 2 INSERT both rows in one transaction without ordering pain.
- Migration 0003 creates `content` (status CHECK with the 4-state lifecycle, author RESTRICT, default-empty `fields` jsonb) and `capabilities` (action CHECK over the 6 verbs, partial UNIQUE indexes split by NULL content_type_id).
- All four down migrations exist and reverse the up migrations (capabilities → content; content_types FK constraint dropped first; sponsorships → actors; REASSIGN/DROP OWNED before DROP ROLE).

## Task Commits

1. **Task 2.1: Author docker-compose.yml** — `b3d7db5` (chore)
2. **Task 2.2: Migrations 0000 + 0001 (app role, actors, sponsorships)** — `6607a25` (feat)
3. **Task 2.3: Migrations 0002 + 0003 (content_types, schema_definitions, content, capabilities)** — `940bd73` (feat)

**Plan metadata commit:** TBD (final commit after STATE/ROADMAP updates)

## Files Created/Modified

- `docker-compose.yml` — Postgres 17 service with healthcheck, named volume, env-driven port
- `internal/db/migrations/0000_app_role.up.sql` — CREATE ROLE agentcms_app + pgcrypto
- `internal/db/migrations/0000_app_role.down.sql` — REASSIGN/DROP OWNED + DROP ROLE
- `internal/db/migrations/0001_actors_sponsorships.up.sql` — actors + sponsorships + indexes
- `internal/db/migrations/0001_actors_sponsorships.down.sql` — DROP TABLE pair
- `internal/db/migrations/0002_content_types_schema_definitions.up.sql` — content_types + schema_definitions + deferred composite FK
- `internal/db/migrations/0002_content_types_schema_definitions.down.sql` — DROP CONSTRAINT + DROP TABLE pair
- `internal/db/migrations/0003_content_capabilities.up.sql` — content + capabilities + partial UNIQUE indexes
- `internal/db/migrations/0003_content_capabilities.down.sql` — DROP TABLE pair

## Decisions Made

- **Postgres image tag:** `postgres:17` (not `17.4`) per the plan's locked spec; the 17 series is stable and floats safely on patch versions.
- **Volume `name:` field:** explicitly set to `agentcms_pgdata` so the volume retains a stable host-side name even after `docker-compose down -v`. Matches CONTEXT D-05.
- **Sponsorship "sponsor must be human" NOT enforced in SQL:** Pure SQL CHECK cannot peek into a referenced row without a trigger. Deferred to Phase 3 application code per the plan's threat-model T-1-10 disposition. The schema permits the relationship; the app layer must enforce.
- **Capabilities double-UNIQUE pattern:** Standard UNIQUE constraints treat NULL as distinct, which would let a single actor accumulate multiple "global" rows for the same action. Two partial UNIQUE indexes (one for `WHERE content_type_id IS NOT NULL`, one for `WHERE content_type_id IS NULL`) close that gap.
- **agents CHECK requires `provider IS NOT NULL`:** the plan's column shape made `provider` `NOT NULL` for agents (in addition to `model`); kept that as written rather than relaxing.

## Deviations from Plan

None — plan executed exactly as written. Files match the verbatim SQL from the plan's `<action>` blocks; verification snippets all passed.

## Handoff Notes for Plan 03 (audit_log + RLS + grants)

Plan 03 will reference these columns from this plan's tables in its RLS policy migration (0005) and grants migration (0006):

**RLS-relevant columns (Plan 03 GUC lookup pattern):**
- `actors.id` — primary key; the GUC `app.current_actor` will hold this UUID and policies will compare `current_setting('app.current_actor')::uuid = actors.id` (or join through `capabilities.actor_id`).
- `actors.actor_type` — humans-vs-agents predicates may key off this.
- `actors.role` — admin-bypass policies will check `role = 'admin'` for the current actor.
- `content.author_id` — author-only-can-edit-draft policies use this.
- `content.status` — published rows are world-readable; non-published rows are gated.
- `content.content_type_id` — capability checks join on this against `capabilities.content_type_id` (with the NULL = global pattern).
- `capabilities.actor_id`, `capabilities.action`, `capabilities.content_type_id` — the join surface for any RLS policy checking "does this actor have this capability on this content type?"

**Grants-relevant facts (Plan 03 migration 0006):**
- All 6 tables created here are still **ungranted** to `agentcms_app`. Plan 03 must explicitly GRANT SELECT/INSERT/UPDATE/DELETE as appropriate per table.
- `audit_log` (created in 0004) must receive ONLY `INSERT` and `SELECT` — NO `UPDATE`, NO `DELETE` per CLAUDE rule + D-10. Plan 03 should also `REVOKE UPDATE, DELETE ON audit_log FROM agentcms_app` defensively.
- The `agentcms_app` role's NOINHERIT + NOSUPERUSER setup means Plan 03 cannot rely on default privileges; every grant must be explicit.

**Composite FK note for Plan 03:**
- The `content_types_current_schema_version_fk` constraint is DEFERRABLE INITIALLY DEFERRED. Plan 03's RLS policies that touch `content_types` should be aware that the constraint is checked at COMMIT, not row-INSERT.

## Issues Encountered

None.

## User Setup Required

To exercise these migrations end-to-end (Plan 05 will codify this):

```bash
docker-compose up -d postgres                   # boot Postgres
# As superuser:
migrate -database "$DATABASE_URL_SUPERUSER" -path internal/db/migrations up
# Verify:
psql "$DATABASE_URL_SUPERUSER" -c "\du agentcms_app"
psql "$DATABASE_URL_SUPERUSER" -c "\dt"          # 6 tables
```

## Next Phase Readiness

- Plan 01-03 (audit_log + RLS + grants) can proceed: all 6 referenced tables now exist with the column shapes its policies/grants need.
- Plan 01-04 (Go skeleton) can proceed: docker-compose + migrations give it a real DB to connect to via the `DATABASE_URL` (`agentcms_app`) — but it must wait for Plan 03's grants before queries succeed.
- Plan 01-05 (validation harness) gets a healthy Postgres + migrations to script `task migrate:up`/`down` smoke checks against.

## Self-Check: PASSED

File existence:
- `docker-compose.yml` — FOUND
- `internal/db/migrations/0000_app_role.up.sql` — FOUND
- `internal/db/migrations/0000_app_role.down.sql` — FOUND
- `internal/db/migrations/0001_actors_sponsorships.up.sql` — FOUND
- `internal/db/migrations/0001_actors_sponsorships.down.sql` — FOUND
- `internal/db/migrations/0002_content_types_schema_definitions.up.sql` — FOUND
- `internal/db/migrations/0002_content_types_schema_definitions.down.sql` — FOUND
- `internal/db/migrations/0003_content_capabilities.up.sql` — FOUND
- `internal/db/migrations/0003_content_capabilities.down.sql` — FOUND

Commits:
- `b3d7db5` — FOUND in `git log`
- `6607a25` — FOUND in `git log`
- `940bd73` — FOUND in `git log`

Verification snippets from plan:
- All three `<verify><automated>` snippets passed end-to-end (printed VERIFY-PASS).

---
*Phase: 01-foundation*
*Completed: 2026-05-09*
