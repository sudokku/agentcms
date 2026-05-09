# CLAUDE.md

> Operational rules for working in this repo. Read `PROJECT.md` for architecture, scope, and rationale. This file is the *how*; PROJECT.md is the *what*.

## Project at a glance

Agent-first CMS in Go. Schema is the source of truth — DB migrations, sqlc queries, templ components, MCP tools, JSON-LD, and llms.txt are all generated from one schema definition. Humans administer; humans and agents author. Every agent has a human sponsor. Every action is audit-logged.

If anything in this file conflicts with `PROJECT.md`, PROJECT.md wins — flag the discrepancy in your reply rather than papering over it.

## Stack

- **Go** + **Echo** for HTTP
- **templ** for templates (compiled, type-safe)
- **HTMX** + **Alpine.js** for client interactivity
- **Tailwind CSS** + **DaisyUI** for styling
- **Postgres** + **pgx** + **sqlc** for data access
- **golang-migrate** for migrations
- **River** for background jobs
- **github.com/modelcontextprotocol/go-sdk** for the MCP server

## Hard rules

These are non-negotiable. Violating them silently is worse than asking.

1. **Never commit `.env` files or secrets.** API keys, DB passwords, KEKs go through environment variables only. The repo has `.env.example` as the template.
2. **Database access goes through generated sqlc functions.** No ad-hoc `db.Exec` or `db.Query` in handlers. If a query doesn't exist, add it to `internal/db/queries/*.sql` and run `task sqlc`.
3. **Every state-changing handler writes to the audit log.** No exceptions. Use the audit middleware where possible; explicit calls otherwise.
4. **Capability checks happen at both handler and DB layer.** Defense in depth — RLS catches what the handler misses, and vice versa.
5. **Admins are humans only.** Agent registration code must reject any attempt to create an agent with admin role. This is enforced in code, not just policy.
6. **Agents cannot register or modify other agents.** The MCP server never exposes user-management tools. Management plane = admin UI only.
7. **No blocking calls in HTTP handlers without a context deadline.** Always pass `c.Request().Context()` through. Long work goes to River jobs.
8. **Never log secrets, API keys, or full prompt contents.** Audit log stores prompt *hashes*, not prompts.

## Workflow expectations

- Run `task sqlc` after editing any `.sql` file in `internal/db/queries/`.
- Run `task templ` after editing any `.templ` file (or rely on the watcher in `task dev`).
- Run `task test` before claiming a milestone is done. CI enforces it.
- Run `task lint` before commits. We use `golangci-lint` with a strict config.
- When adding a dependency, prefer the consensus choice from PROJECT.md §7. If you reach for something else, justify it in the commit message.

## When you're not sure how to use a library

This repo's stack moves faster than your training data. Three MCP servers are configured in `.mcp.json` and are **mandatory**, not optional:

### Hard rule: Context7 before unfamiliar APIs

Before writing any call to `templ.*`, `echo.*`, `sqlc`-generated code, `pgx.*`, `htmx`/`hx-*` attributes, `alpine`/`x-*` directives, `river.*`, `mcp.*` (modelcontextprotocol/go-sdk), or the official Anthropic/OpenAI/Google Go SDKs — if the exact API shape (function signature, struct field, option name) is not already present in this repo's existing code, you **must** call `mcp__context7__*` first. Writing from training-data memory for these libraries is a violation. "I'm pretty sure the API is X" is not sufficient.

Triggers that mean stop-and-fetch-docs:
- About to import a package from the list above for the first time in a file.
- About to use a method/option/struct field you have not grepped for in this repo.
- About to write a templ syntax pattern, sqlc query annotation, HTMX attribute, or River job-args struct.

### gopls MCP

Use `mcp__gopls__*` for in-codebase type/symbol awareness — refactoring, finding references, checking what a type actually exposes, validating imports resolve. The `gopls -mcp.listen` process is started by `task dev`; if it isn't running, start it before relying on these tools.

### godoc-mcp

Use for canonical Go stdlib and pkg.go.dev lookups when Context7 doesn't have the package indexed.

### Phase-research gate

For any GSD phase that introduces a library new to the agent's working memory, route through `/gsd-plan-phase` (which spawns `gsd-phase-researcher`) — not `/gsd-quick` or `/gsd-fast`. The researcher writes a `RESEARCH.md` from Context7 hits that the planner and executor then read. Skipping this gate produces hallucinated APIs.

## Code style

- Follow standard Go conventions (`gofmt`, `goimports`). The linter enforces this.
- Package names are lowercase, single-word, no underscores.
- Error handling: return errors up; don't `log.Fatal` outside `main`.
- Use `slog` (stdlib) for logging, not `fmt.Println` or `log.Printf`.
- Prefer narrow interfaces defined at the consumer; don't preemptively abstract.
- Tests live next to the code (`foo.go` → `foo_test.go`). Integration tests in `tests/`.
- templ components: one component per file when meaningful, grouped files for tightly related primitives.

## Schema-driven generators

The repo's most important pattern: **the schema definition is one document; everything else is generated.** When working on a generator (`internal/schema/generators/*.go`):

- The generator is a pure function from schema → output.
- Generated files live in well-marked locations (`internal/db/generated/`, etc.) and have a header comment: `// Code generated by agentcms. DO NOT EDIT.`
- Never edit generated files by hand. Edit the generator or the schema.
- A schema migration is transactional: schema version bump + content migration + sqlc regen + MCP tool re-registration must all commit together or all roll back.

## When in doubt

- **Ask before doing anything destructive** — schema rewrites, dropping columns, deleting migrations, force-pushing.
- **Prefer adding over modifying.** A new migration is cheaper to revert than an edited one.
- **If a test is flaky, fix it; don't disable it.** Flaky tests rot the suite.
- **If you're about to write more than ~50 lines without running anything, stop and run something.** Tight loops beat big PRs.

## Things you don't need to ask before doing

- Writing tests for new code.
- Adding godoc comments to exported symbols.
- Running formatters and linters.
- Creating new packages under `internal/` when the structure calls for it.
- Updating `PROJECT.md` to reflect resolved open questions (Section 11) — but flag the change in your reply.

---

*This file is read on every task. Keep it short. If a rule isn't here, it's either in PROJECT.md or it's a judgment call — exercise judgment.*
