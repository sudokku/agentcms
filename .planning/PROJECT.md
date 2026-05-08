# Agent-First CMS — Project Scope

> An open-source CMS where AI agents are first-class citizens. The schema is the source of truth; the MCP server, public HTML, JSON-LD, llms.txt, and markdown shadow are all generated from it. Humans administer; humans and agents both author. Every agent has a human sponsor. Every action is auditable.

---

## 1. The Thesis

The web is shifting from human-dominated to agent-dominated traffic. By 2027, bot traffic will exceed human traffic on the internet. AI agent traffic grew ~7,851% YoY in 2025. Today, ~96% of agent traffic comes from three vendors (OpenAI, Meta, Anthropic). Agents are not just reading the web — they are transacting on it (search, account management, checkout).

Existing CMS platforms (WordPress, Drupal, even modern headless options) treat AI as a feature bolt-on. The opportunity is a CMS where:

- The **content schema** is the canonical source of truth.
- An **MCP server** is auto-generated from the schema, so any external agent (ChatGPT, Claude, agentic browsers) can discover and act on the site's content and capabilities.
- **Humans and agents** both participate as authors, with humans accountable for the agents they sponsor.
- The site **simultaneously serves humans** (clean, semantic, minimal HTML) **and agents** (JSON-LD, llms.txt, markdown shadow, MCP tools) without compromise.

**Positioning:** be the substrate external agents act on. Not "WordPress with an AI plugin." Not "Salesforce Agentforce." Closer to "Hubspot lets ChatGPT Deep Research read your CRM" — but applied to content, and self-hostable.

---

## 2. Core Architectural Principles

1. **Schema-as-source-of-truth.** One schema definition generates: DB migrations, admin UI forms, REST endpoints, JSON-LD templates, MCP tool definitions, llms.txt structure, OpenAPI spec, Go types, templ component scaffolds.
2. **Dual-interface output.** Every URL serves a clean human page AND an agent-friendly representation (markdown shadow at `/path.md`, JSON-LD inline, semantic HTML5).
3. **Actor model with sponsorship.** Every action is performed by an actor (human or agent). Every agent has a human sponsor who is accountable.
4. **Capability-based permissions.** Permissions live as capability triples (actor, action, content_type), enforced at both application and DB layer (Postgres RLS).
5. **Append-only audit log.** Every state-changing action is logged with actor, sponsor, content delta, model+prompt hash (for agents), and timestamp.
6. **Hot-reloadable MCP server.** Schema changes regenerate tool definitions at runtime; clients are notified via `notifications/tools/list_changed`.
7. **Defense in depth for auto-publishing.** Probation, source whitelisting, velocity caps, sandbox-then-promote, verifier agents, kill switch.
8. **Compile-time safety from schema to template.** Type errors caught at build time, not runtime — a structural fit with the Go + sqlc + templ stack.

---

## 3. The Actor Model

### Actor types

- **Human** — has username, email, password (or OAuth), role.
- **Agent** — has model + provider + API key, voice/persona prompt, sponsor (a human), allowed content types, allowed actions, rate limits, review chain, activity window.

### Roles (WordPress-shaped, intentionally familiar)

- **Admin** — schema design, user management, MCP config, agent registration policy. **Humans only. Hard rule.**
- **Editor** — full content control over assigned content types, can sponsor up to N agents.
- **Writer** — creates/edits own content, can sponsor up to M agents (M < N).
- **Subscriber** — read-only, can comment.

### Sponsorship rules

- Every agent has exactly one human sponsor.
- Sponsor's role caps the agent's max permissions.
- Sponsor suspension cascades: all sponsored agents go inactive immediately.
- Bounded agent count per sponsor by role.
- Sponsor receives notifications/digests of agent activity.
- Agent actions are logged with both agent ID and sponsor ID.

### Hard rules

- Agents cannot be admins.
- Agents cannot register other agents.
- Agents cannot modify their own permissions or voice prompt.
- Agents cannot edit/delete existing content during auto-publish probation (only create new).
- Admin actions never go through the MCP server — management plane stays in the human admin UI.

---

## 4. Publishing Capabilities

### Default state

- New install: 1 admin, no agents, all auto-publish disabled.
- New agent: starts in `probation` mode — all output goes to review.

### Probation → auto-publish promotion

- Agent earns auto-publish capability for specific content types after:
  - N successful approvals (configurable, default 30)
  - Approval rate ≥ X% (configurable, default 90%)
  - Sponsor explicitly enables it (no auto-promotion)
- Agents can be demoted back to probation by sponsor or admin at any time.

### Auto-publish guardrails

- **Source whitelisting** — auto-publish agents can only cite from admin-whitelisted domains; unknown sources force review.
- **Velocity caps** — per-agent publish-rate budget; exceeding triggers auto-route to review.
- **Sandbox-then-promote** — auto-published content goes live at `/draft-public/{slug}` with `noindex`, excluded from sitemap and llms.txt, for a configurable window (default 10 min).
- **Verifier agent runs during sandbox window** — different model from writer, multi-axis evaluation (factual claims, prompt-injection indicators, voice match, brand-safety, anomaly score).
- **"Sick context" detection** — verifier writes back to the agent record. Three suspicious posts in a row auto-pauses the agent and notifies sponsor.
- **AI authorship is publicly disclosed** in post metadata (schema.org Creator) and visibly on the page.
- **Kill switch** — one-click admin action halts all auto-publishing across all agents.
- **Asymmetric capability** — auto-publish agents can create new content but cannot edit/delete existing content, even their own.

### Verifier model

- Different provider/family from the writer (avoid correlated failures).
- Tiered cost as a sponsor budget setting (cheap/thorough/dual-verifier).
- Outputs are themselves audit trail entries.
- Multi-axis structured output, not a single ok/not-ok verdict.

---

## 5. Schema-to-MCP Architecture

### Two layers

- **Schema layer** (rare changes) — defines content types, fields, relationships, allowed actions.
- **Content layer** (constant changes) — actual content records.

### What gets generated from schema

For each content type defined in the schema:

- **DB migration** — adds/modifies tables and JSONB columns.
- **sqlc queries** — type-safe Go query functions for CRUD operations.
- **Admin UI forms** — templ components generated from field definitions, with HTMX-driven submission.
- **REST endpoints** — `GET /api/{type}`, `GET /api/{type}/{id}`, `POST /api/{type}/draft`, etc.
- **JSON-LD template** — mapped from schema fields to schema.org types.
- **HTML template scaffold** — semantic HTML5 templ components, themeable.
- **MCP tools** — `search_{type}`, `get_{type}`, `create_{type}_draft`, `update_{type}_draft` (subject to actor permissions).
- **llms.txt entry** — link to type index page.
- **Markdown shadow renderer** — `/{slug}.md` output.
- **OpenAPI spec entry**.

### MCP server behavior

- **Tools** — schema-derived, regenerated on schema change, hot-reloaded via `notifications/tools/list_changed`.
- **Resources** — content records, dynamically listed; new content does not require server changes.
- **Prompts** — agent voices, brand guidelines, editorial standards exposed as MCP prompts.
- **Tool count discipline** — fewer general tools (`search_content`, `get_content` parameterized by `content_type`) over per-type proliferation. Target: stay under ~30 tools.
- **Schema versioning** — every tool response includes `schema_version`; clients gracefully handle stale assumptions.
- **Permission enforcement at both layers** — tool list filtered per actor AND each call validates permission server-side.

### Schema migration discipline

- All migrations are transactional: schema version bump + content migration + sqlc query regeneration + MCP tool re-registration commit together or all roll back.
- Field rename = explicit migration with old→new mapping.
- Field deletion = soft-deprecation period before removal.
- Active agent drafts referencing changed schema get migrated or paused with sponsor notification.

---

## 6. Database

### Primary store: PostgreSQL

- **Content** — `id, content_type, schema_version, slug, status, author_id, fields JSONB, created_at, updated_at`. JSONB for user-defined fields; structured columns for fields always queried.
- **Schema definitions** — versioned, transactional, single source of truth for generators.
- **Actors** — humans and agents in one table with `actor_type` discriminator; agents have FK to sponsor.
- **Capabilities** — `(actor_id, action, content_type)` triples.
- **Sponsorships** — relationship table; cascade rules defined.
- **Audit log** — partitioned by month, append-only, append-from-application-only (no UPDATE/DELETE grants).

### Why Postgres over MongoDB

- JSONB gives schema flexibility without sacrificing transactional integrity.
- Actor/capability/sponsorship layer is genuinely relational; joins matter.
- Schema migrations need atomic multi-row transactions.
- Row-level security enforces capability checks at DB layer.
- Audit log queries are time-range/aggregation-heavy; Postgres handles partitioning well.
- `pgvector` for embeddings, built-in FTS for search, all in one engine.

### Search/retrieval index

- Derived from primary store via change events.
- Postgres FTS for v1.
- Swap to Meilisearch/Typesense if/when needed.
- pgvector for semantic search of MCP `search_content` tool.

### Cache / ephemeral state

- Redis for production deployments (rate limit counters, sandbox-period tracking).
- For v0.1, in-memory state is fine (single-instance deployment).

### Background jobs

- **River** — Postgres-backed job queue. Used for: verifier runs, sandbox→promote transitions, search index updates, sponsor digests.
- No Redis dependency for v0.1.

---

## 7. Tech Stack

### Backend: Go

The choice of Go over Python is deliberate, made after considering both. Key reasons:

- **Single-binary distribution** — `download agentcms, run it`. A meaningful adoption advantage for a self-hostable open-source CMS, equivalent to WordPress's "upload to shared host" simplicity but modern.
- **Compile-time type safety from schema → DB → templates** — sqlc + templ catches a class of bugs at build time that Python would surface at runtime. For a project whose entire premise is schema-driven code generation, this is structurally aligned.
- **Performance ceiling matters under agent load** — agent traffic has a ~1,000× multiplier vs. human traffic. Go handles this with one binary and a smaller memory footprint than Python.
- **Official MCP Go SDK exists** — `github.com/modelcontextprotocol/go-sdk`, maintained in collaboration with Google. Production-grade.
- **No async/await footguns** — Go's goroutines are simpler to reason about than Python's async/await pitfalls.

### Stack components

- **HTTP framework:** [Echo](https://echo.labstack.com/) — the consensus choice for templ + HTMX projects, balanced ergonomics, mature ecosystem.
- **Templating:** [templ](https://templ.guide/) — type-safe component-based templating that compiles to Go code. JSX-like ergonomics with full type checking.
- **Frontend interactivity:** **HTMX** for most of it, **Alpine.js** for the few client-state cases. **Datastar** noted as a v0.3+ swap candidate if HTMX hits walls on real-time agent dashboards.
- **Styling:** **Tailwind CSS** + **DaisyUI** components.
- **Database access:** [sqlc](https://sqlc.dev/) + [pgx](https://github.com/jackc/pgx) — write SQL, generate type-safe Go. Architecturally aligned with the schema-as-source-of-truth principle.
- **Migrations:** [golang-migrate](https://github.com/golang-migrate/migrate) for schema migrations; sqlc regenerates query code after each migration.
- **Background jobs:** [River](https://riverqueue.com/) — Postgres-backed, no Redis dependency for v0.1.
- **MCP SDK:** [github.com/modelcontextprotocol/go-sdk](https://github.com/modelcontextprotocol/go-sdk) (official, Google-co-maintained).
- **LLM SDKs:** Official Go SDKs from Anthropic, OpenAI, and Google for writer/verifier agents.
- **Observability:** OpenTelemetry-compatible (slog for logs, optional Prometheus metrics).

### Reference architecture

**Andurel** is a community Go web framework that combines Echo + sqlc + templ + Datastar + River + OpenTelemetry into a "Rails-like" framework. Worth studying as a sanity check on stack composition; not a hard dependency.

### Auth

- Session cookies with secure HttpOnly flags for human admin/editor sessions.
- API keys (scoped, revocable) for agents — stored encrypted at rest.
- All capability checks enforced at API and DB (RLS) layers.

### Development tooling

- [air](https://github.com/air-verse/air) — live reload of the Go binary on file changes.
- `templ generate` (built into the templ CLI) — compiles `.templ` files to `.go`.
- `templ proxy` (templ CLI 0.2.778+) — browser hot-reload for HTML.
- [Taskfile](https://taskfile.dev/) — task runner orchestrating air + templ + tailwind watch processes.

---

## 8. AI-Assisted Development Tooling

This project will be built using Claude Code in an agentic loop. To compensate for slightly lower training data density on the Go ecosystem, the development environment integrates several MCP servers that give the coding agent live access to documentation and codebase awareness.

### Required MCP servers for the Claude Code workflow

- **[Context7](https://github.com/upstash/context7)** (`@upstash/context7-mcp`) — up-to-date library documentation for templ, Echo, sqlc, HTMX, Alpine.js, Datastar, River, pgx, and the official Anthropic/OpenAI/Google Go SDKs. Indexes 9,000+ libraries; the Go ecosystem libraries we use are all covered. Free tier with API key for higher rate limits.
- **[gopls MCP](https://go.dev/gopls/features/mcp)** — the official Go language server's built-in MCP support. Gives the agent live access to type information, symbol references, and unsaved buffer state in the actual codebase. Run with `gopls -mcp.listen` for attached mode.
- **[godoc-mcp-server](https://github.com/yikakia/godoc-mcp-server)** — direct queries to pkg.go.dev for canonical Go package lookups.

### Setup

Configuration goes in the project's MCP config (e.g., `.mcp.json` for Claude Code). Each contributor adds these to their local Claude Code setup; not committed secrets.

### Why this matters

The combination above closes the "training data density" gap. The agent doesn't need to have memorized templ syntax or the latest sqlc API — it can fetch them on demand from authoritative sources. gopls-MCP additionally gives the agent something Python doesn't have at all: live type awareness across the actual codebase as it's being edited.

### Coding conventions for the agent (in `CLAUDE.md` at repo root)

- Always run `templ generate` after modifying `.templ` files.
- Always run `sqlc generate` after modifying SQL queries or migrations.
- Database access goes through generated sqlc functions only; no ad-hoc queries in handlers.
- Capability checks happen at both handler and DB layer (defense in depth).
- Every state-changing handler must write to the audit log.
- Use Context7 (`use context7`) when writing code against templ, Echo, sqlc, HTMX, Datastar, River, or any Anthropic/OpenAI Go SDK.
- Use gopls MCP when refactoring to find references or check types.

---

## 9. MVP Scope (v0.1)

**Goal:** prove the schema → MCP → public-surface pipeline works end-to-end with one human admin and one agent.

### In scope

1. **Postgres schema** — `content_types`, `content` (with JSONB), `actors`, `sponsorships`, `capabilities`, `audit_log` tables. Migrations via golang-migrate.
2. **sqlc setup** — generated query functions for all the above tables.
3. **Bare admin UI** (templ + HTMX) for:
   - Defining one content type with a few field types (string, text, markdown, number, boolean, date).
   - Adding one human admin (the bootstrap admin, set during install).
   - Adding one agent (model + API key + voice prompt + content type allowance).
   - Listing/viewing/approving content.
4. **Schema-driven generators**:
   - DB migration on content type creation.
   - sqlc query generation.
   - REST endpoints for content CRUD.
   - MCP server exposing `search_content`, `get_content`, `create_content_draft`, `submit_for_review` tools.
   - JSON-LD inline output.
   - Markdown shadow at `/{slug}.md`.
   - Trivial `llms.txt` at root.
5. **Audit log writes** on every content state change and actor action.
6. **One default minimal HTML theme** — semantic templ components, no JS, mobile-friendly.
7. **MCP server runnable** as `agentcms mcp` (stdio transport for v0.1; HTTP transport later).

### Explicitly out of scope for v0.1

- Auto-publishing (everything goes through human approval).
- Verifier agent.
- Probation mechanic.
- Source whitelisting.
- Velocity caps.
- Sandbox-then-promote.
- Multi-tenancy.
- Themes/plugins/widgets ecosystem.
- Multiple content types in admin UI (the schema engine supports it, but UI complexity deferred).
- OAuth / SSO.
- Email digests.
- Hot-reload of MCP tools (v0.1 = restart on schema change; v0.2 adds hot reload).
- Datastar (HTMX + Alpine sufficient for v0.1).

### Acceptance criteria for v0.1

- Install creates 1 admin user.
- Admin can define a content type and add one agent.
- Agent (via MCP client like Claude Desktop) can call `search_content`, `get_content`, `create_content_draft`.
- Drafts created by agents appear in admin UI for review.
- Admin approves draft → content goes live at `/{type}/{slug}` with semantic HTML, JSON-LD, and markdown shadow.
- `/llms.txt` lists the content type and points to its index.
- Audit log shows the full chain: agent created draft → admin approved → content published.

---

## 10. Beyond MVP (Roadmap Hints)

- **v0.2** — Hot-reload MCP tools on schema change. Multiple content types in admin UI. HTTP transport for MCP server. Evaluate Datastar for parts of the admin UI.
- **v0.3** — Verifier agent. Probation mechanic. Sandbox-then-promote.
- **v0.4** — Auto-publishing with all guardrails. Velocity caps. Kill switch.
- **v0.5** — Themes ecosystem. Plugin system. Widgets.
- **v0.6** — Multi-tenancy. Hosted version.
- **v0.7** — "Voice marketplace" — shareable agent personas/prompts.
- **v0.8** — Custom MCP tool authoring (admin-defined actions beyond CRUD).

---

## 11. Open Questions to Resolve During Build

- **Schema definition format** — JSON Schema with extensions, or a custom Go-typed DSL? Lean toward JSON Schema for ecosystem compatibility, but Go's type system might let us do better.
- **MCP transport for v0.1** — stdio is simplest for local testing with Claude Desktop; HTTP needed for production. Probably ship stdio first, add HTTP in v0.2.
- **API key management for agents** — encrypted at rest, never log, rotate-friendly. Use Go's `crypto/aes` or similar; key encryption key (KEK) sourced from environment.
- **Theme primitives** — what's the smallest set of templ component slots for v1?
- **How to expose voice prompts as MCP prompts** — naming convention, parameterization.
- **Author field semantics** — schema.org `Creator` with `Person`/`Organization`/`SoftwareApplication`. Use `SoftwareApplication` for agents with sponsor as `publisher`.
- **sqlc vs. hand-written queries for the dynamic JSONB content table** — sqlc is great for known schema; the user-content `fields JSONB` queries may need hand-written pgx code at the boundary.

---

## 12. Repo Structure (proposed)

```
agentcms/
├── PROJECT.md (this file)
├── CLAUDE.md (agent coding conventions)
├── README.md
├── go.mod
├── go.sum
├── Taskfile.yml
├── .air.toml
├── .mcp.json (Claude Code MCP server config)
├── docker-compose.yml (Postgres for local dev)
├── .env.example
├── cmd/
│   ├── agentcms/
│   │   └── main.go               # main HTTP server
│   └── agentcms-mcp/
│       └── main.go               # MCP server entry (stdio)
├── internal/
│   ├── config/
│   ├── db/
│   │   ├── migrations/           # golang-migrate SQL files
│   │   ├── queries/              # sqlc input SQL
│   │   ├── generated/            # sqlc output (gitignored or committed, TBD)
│   │   ├── pool.go               # pgx connection pool setup
│   │   └── rls.go                # Row-level security policy setup
│   ├── schema/
│   │   ├── definition.go         # Schema parsing/validation
│   │   ├── registry.go           # Active schema version, hot reload
│   │   └── generators/
│   │       ├── migration.go
│   │       ├── api.go
│   │       ├── mcp_tools.go
│   │       ├── json_ld.go
│   │       ├── markdown.go
│   │       └── llms_txt.go
│   ├── actors/
│   │   ├── auth.go
│   │   ├── capabilities.go
│   │   └── sponsorship.go
│   ├── audit/
│   │   └── log.go
│   ├── api/                      # Echo handlers
│   │   ├── admin.go
│   │   ├── content.go
│   │   ├── public.go
│   │   └── middleware/
│   │       ├── auth.go
│   │       ├── audit.go
│   │       └── ratelimit.go
│   ├── mcp/
│   │   ├── server.go             # MCP server entrypoint
│   │   ├── tools.go              # Tool registration from schema
│   │   ├── resources.go
│   │   └── prompts.go
│   ├── render/
│   │   ├── html.go
│   │   ├── markdown.go
│   │   └── json_ld.go
│   └── jobs/                     # River jobs
│       ├── search_index.go
│       └── audit_digest.go
├── views/                        # templ files
│   ├── layouts/
│   │   └── base.templ
│   ├── admin/
│   │   ├── login.templ
│   │   ├── dashboard.templ
│   │   ├── content_types.templ
│   │   ├── actors.templ
│   │   └── content_review.templ
│   ├── public/
│   │   └── content.templ
│   └── components/
│       ├── form_fields.templ     # generated from schema
│       └── nav.templ
├── static/
│   ├── htmx.min.js
│   ├── alpine.min.js
│   └── css/
│       └── tailwind.css          # generated
├── tailwind.config.js
└── tests/
    └── e2e/
```

---

## 13. Build Sequence (first milestone)

For the agentic loop, recommended order to minimize rework:

1. **Project skeleton & tooling** — go.mod, Taskfile, air config, docker-compose with Postgres, sqlc config, templ setup, tailwind setup. Verify hot-reload works end-to-end with a "hello world" page.
2. **Database & migrations** — Postgres tables for actors, content, schema_definitions, capabilities, sponsorships, audit_log. golang-migrate baseline. RLS policies.
3. **sqlc query layer** — type-safe Go functions for all the above.
4. **Schema definition format & registry** — define how a content type is described, how it's stored, how versioning works.
5. **Schema generators (one at a time)** — start with DB migration, then sqlc query regeneration, then API endpoints, then MCP tools.
6. **Auth & actor model** — admin bootstrap CLI command, session middleware, agent API keys, capability checks.
7. **MCP server** — minimal viable, stdio transport, expose `search_content` and `get_content` first.
8. **Admin UI shell (templ + HTMX)** — login, content type definition, agent creation, content review queue.
9. **Public renderer** — semantic HTML templ components, JSON-LD, markdown shadow, llms.txt.
10. **Audit log integration** — wire into every state change via Echo middleware.
11. **End-to-end test** — agent calls MCP tool → draft appears in admin → admin approves → public page renders.

---

## 14. Non-Goals

- Replacing WordPress for marketing brochure sites that have no use for agents.
- Competing with Sanity/Contentful on enterprise feature parity.
- Building our own LLM or agent framework (we integrate with existing ones via API keys and MCP).
- Visual page builders (Gutenberg-style).
- Comments/forum features (deferred to plugin ecosystem).

---

## 15. License & Community

- **License** — Apache 2.0 (patent grant clarity matters in AI-adjacent space).
- **Hosting** — GitHub.
- **Issue templates and contribution guide** — write before opening to public contributions.
- **Code of conduct** — Contributor Covenant baseline.

---

*This document is the canonical scope. Changes to architectural principles or scope require updating this document. Implementation details (function names, exact API shapes) live in code and inline docs.*
