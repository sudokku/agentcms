---
phase: 1
slug: foundation
status: draft
nyquist_compliant: false
wave_0_complete: false
created: 2026-05-09
---

# Phase 1 — Validation Strategy

> Per-phase validation contract for feedback sampling during execution.
> Per-task verification map will be filled in by the planner once PLAN.md task IDs exist.

---

## Test Infrastructure

| Property | Value |
|----------|-------|
| **Framework** | go test (stdlib) + golangci-lint |
| **Config file** | `Taskfile.yml`, `.golangci.yml` (Wave 0 creates) |
| **Quick run command** | `task test:short` (or `go test -short ./...`) |
| **Full suite command** | `task test && task lint` |
| **Estimated runtime** | ~30s quick / ~90s full |

---

## Sampling Rate

- **After every task commit:** Run `task test:short`
- **After every plan wave:** Run `task test && task lint`
- **Before `/gsd-verify-work`:** Full suite must be green AND `task dev` must boot to a hello-world page
- **Max feedback latency:** 30 seconds

---

## Per-Task Verification Map

*To be filled by planner after PLAN.md task IDs are assigned. Each row maps a task to a verifiable command from RESEARCH.md "Validation Architecture".*

| Task ID | Plan | Wave | Requirement | Threat Ref | Secure Behavior | Test Type | Automated Command | File Exists | Status |
|---------|------|------|-------------|------------|-----------------|-----------|-------------------|-------------|--------|
| 1-XX-XX | XX | N | REQ-XX | — / T-1-XX | (fill) | unit/integration/cli | `{command}` | ❌ W0 | ⬜ pending |

*Status: ⬜ pending · ✅ green · ❌ red · ⚠️ flaky*

---

## Wave 0 Requirements

Foundation phase has no preexisting test suite. Wave 0 must establish the infrastructure other waves verify against:

- [ ] `Taskfile.yml` with `test`, `test:short`, `lint`, `sqlc`, `templ`, `migrate`, `dev`, `bootstrap` targets
- [ ] `.golangci.yml` strict config (per CLAUDE.md)
- [ ] `go.mod` initialized with module path
- [ ] `tests/integration/` directory placeholder for later phases
- [ ] `docker-compose.yml` for Postgres (test commands assume `localhost:5432` is reachable)
- [ ] `.env.example` documenting every secret referenced by code or compose

---

## Manual-Only Verifications

| Behavior | Requirement | Why Manual | Test Instructions |
|----------|-------------|------------|-------------------|
| `task dev` hot-reloads on `.go`, `.templ`, and `.css` edit | INFRA-02 | Browser-driven; no headless harness in Phase 1 | Run `task dev`, edit a `.templ` file, confirm browser refreshes within 2s |
| MCP servers (Context7, gopls, godoc-mcp) load in Claude Code | INFRA-06 | Requires Claude Code runtime | Open project, run `/mcp`, confirm 3 servers report `connected` |

---

## Validation Sign-Off

- [ ] All tasks have `<automated>` verify or Wave 0 dependencies
- [ ] Sampling continuity: no 3 consecutive tasks without automated verify
- [ ] Wave 0 covers all MISSING references
- [ ] No watch-mode flags
- [ ] Feedback latency < 30s
- [ ] `nyquist_compliant: true` set in frontmatter

**Approval:** pending
