---
phase: 1
slug: foundation
status: approved
shadcn_initialized: false
preset: none
created: 2026-05-09
reviewed_at: 2026-05-09
---

# Phase 1 — UI Design Contract

> Foundation phase. The only UI artifact in scope is a single "hello world" templ page plus a JSON `/healthz` endpoint that together exercise the full render pipeline (templ → Tailwind/DaisyUI → Echo → browser). This contract locks the design system primitives that all future phases (admin UI in Phase 6, public renderer in Phase 7) will inherit. No speculative product surfaces are designed here.

---

## Design System

| Property | Value |
|----------|-------|
| Tool | none (shadcn is React-only; this stack is Go + templ + Tailwind + DaisyUI per CLAUDE.md and PROJECT.md §7) |
| Preset | not applicable |
| Component library | DaisyUI (Tailwind component plugin) |
| Icon library | none in Phase 1 (deferred — admin/public phases may add Heroicons or Lucide-static) |
| Font | system stack (`ui-sans-serif, system-ui, -apple-system, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif`) — no Google Fonts in Phase 1 to keep dev offline-friendly; downstream phases may override |

### Tailwind & DaisyUI configuration (locked in Phase 1)

| Property | Value |
|----------|-------|
| Tailwind config path | `tailwind.config.js` at repo root (per PROJECT.md §12) |
| Tailwind input CSS | `internal/web/styles/input.css` (per CONTEXT.md D-02) |
| Tailwind output CSS | `internal/web/static/app.css` (per CONTEXT.md D-02) |
| Content globs | `["./internal/**/*.templ", "./internal/**/*.go", "./cmd/**/*.go"]` — covers all templ-emitted markup and any Go-string-built class names |
| DaisyUI plugin | enabled via `plugins: [require("daisyui")]` |
| DaisyUI themes | `["light", "dark"]` (DaisyUI built-ins) |
| DaisyUI default theme | `light` (set via `data-theme="light"` on `<html>` in the base layout) |
| Custom palette | none — Phase 1 uses DaisyUI semantic tokens exclusively (`primary`, `secondary`, `accent`, `base-100`, `base-200`, `base-content`, `neutral`, `info`, `success`, `warning`, `error`) |
| Custom Tailwind theme extensions | none in Phase 1 — defaults are sufficient |

Rationale: DaisyUI's two built-in themes give us light/dark for free without the v0.1 cost of designing a custom palette. Multi-theme primitives are an open question (PROJECT.md §11) deferred to Phase 7.

### templ component file layout (locked in Phase 1)

| Path | Purpose |
|------|---------|
| `internal/web/layouts/*.templ` | Top-level page layouts (`base.templ` ships in Phase 1) |
| `internal/web/pages/*.templ` | Whole-page templ components (`hello.templ` ships in Phase 1) |
| `internal/web/components/*.templ` | Reusable UI primitives (none in Phase 1; populated by Phase 6) |
| `internal/web/styles/input.css` | Tailwind entry point (`@tailwind base; @tailwind components; @tailwind utilities;`) |
| `internal/web/static/` | Tailwind-compiled CSS output and any static assets |

Note: PROJECT.md §12 proposes top-level `views/` and `static/`. Phase 1 places these under `internal/web/` instead, matching CONTEXT.md D-02's `internal/web/static/app.css` decision and Go's preference for unexported package boundaries. Update PROJECT.md §12 to reflect this when the planner runs.

Phase 2's schema-driven generators may impose additional naming conventions for generated components; the conventions above apply only to hand-written Phase 1 files.

---

## Spacing Scale

Declared values (Tailwind defaults, all multiples of 4):

| Token | Tailwind class | Value | Usage |
|-------|----------------|-------|-------|
| xs | `p-1` / `gap-1` | 4px | Icon gaps, tight inline padding |
| sm | `p-2` / `gap-2` | 8px | Compact element spacing |
| md | `p-4` / `gap-4` | 16px | Default element spacing, body padding |
| lg | `p-6` / `gap-6` | 24px | Section padding |
| xl | `p-8` / `gap-8` | 32px | Layout gaps |
| 2xl | `p-12` / `gap-12` | 48px | Major section breaks |
| 3xl | `p-16` / `gap-16` | 64px | Page-level spacing |

Exceptions: none. No custom spacing scale is added in Phase 1; the Tailwind default 4px rhythm covers everything.

---

## Typography

Phase 1 declares 4 sizes and 2 weights. All values map to Tailwind defaults — no `theme.extend.fontSize` overrides.

| Role | Tailwind class | Size | Weight | Line Height |
|------|----------------|------|--------|-------------|
| Body | `text-base font-normal leading-normal` | 16px | 400 | 1.5 |
| Label | `text-sm font-normal leading-normal` | 14px | 400 | 1.5 |
| Heading | `text-xl font-semibold leading-tight` | 20px | 600 | 1.2 (≈ `leading-tight`) |
| Display | `text-3xl font-semibold leading-tight` | 30px | 600 | 1.2 |

Weights used: 400 (regular) and 600 (semibold). No other weights permitted in Phase 1.

Font family is the system stack declared in the Design System table — set on `<body>` via Tailwind's default `font-sans`.

---

## Color

Phase 1 uses **DaisyUI semantic tokens only** — never raw hex values in templ files. This locks the abstraction so Phase 7's theme work can swap palettes without rewriting components.

| Role | DaisyUI token | Usage |
|------|---------------|-------|
| Dominant (60%) | `bg-base-100` / `text-base-content` | Page background and primary text — the canvas |
| Secondary (30%) | `bg-base-200` | Cards, panels, raised surfaces (the hello-world card uses this) |
| Accent (10%) | `bg-primary` / `text-primary-content` | Primary CTA button only (the single DaisyUI `btn btn-primary` on the hello page) |
| Destructive | `bg-error` / `text-error-content` | Reserved for future destructive actions (no usage in Phase 1) |

Accent reserved for: the primary action button on the hello-world page (`btn btn-primary`). No other element in Phase 1 may use `primary`, `secondary`, or `accent` color tokens. If downstream phases need additional accent surfaces, extend this contract — do not silently broaden the rule.

Concrete `light` theme values (DaisyUI defaults, for reference only — code references tokens, not hex):

| Token | Light value | Dark value |
|-------|-------------|-----------|
| `base-100` | `#ffffff` | `#1d232a` |
| `base-200` | `#f2f2f2` | `#191e24` |
| `base-content` | `#1f2937` | `#a6adba` |
| `primary` | `#491eff` | `#7582ff` |
| `error` | `#ff5861` | `#ff6b6b` |

---

## Copywriting Contract

Phase 1 ships exactly one user-facing surface (`/`) and one machine surface (`/healthz`). Copy is intentionally minimal and verifies the pipeline, not product narrative.

| Element | Copy |
|---------|------|
| Page `<title>` | `agentcms — hello` |
| Page heading (h1, Display) | `agentcms is up.` |
| Page body (Body) | `Phase 1 foundation: templ rendered this page, Tailwind compiled the styles, DaisyUI supplied the components, and Echo served it. The pipeline works.` |
| Primary CTA label | `Check health` (anchor styled as `btn btn-primary`, links to `/healthz`) |
| Empty state | not applicable in Phase 1 (no data surfaces) |
| Error state | not applicable in Phase 1 (no failable user actions; `/healthz` returns JSON, not HTML) |
| Destructive actions | none in Phase 1 |
| `/healthz` success body | `{"status":"ok","db":"ok"}` (HTTP 200, `Content-Type: application/json`) |
| `/healthz` failure body | `{"status":"degraded","db":"unreachable"}` (HTTP 503, `Content-Type: application/json`) |

Tone: terse, factual, developer-facing. No marketing voice in Phase 1 — this page exists to verify infrastructure.

---

## Hello-World Page Contract

Locked behavioural contract for `GET /` (templ + DaisyUI verification page):

| Property | Value | Source |
|----------|-------|--------|
| Route | `GET /` | Phase 1 success criterion #1 |
| Handler | `internal/web/pages/hello.templ` rendered by an Echo handler in `cmd/agentcms/main.go` (or `internal/api/`) | CONTEXT.md D-14 |
| `Content-Type` | `text/html; charset=utf-8` | CONTEXT.md D-04 (templ proxy requirement) |
| Compression in dev | none — uncompressed responses required by templ proxy | CONTEXT.md D-04 |
| Required markup | a real `<body>` tag (templ proxy injects its reload script before `</body>`) | CONTEXT.md D-04 |
| `<html>` attributes | `lang="en"` and `data-theme="light"` | this contract |
| Linked stylesheet | `<link rel="stylesheet" href="/static/app.css">` (served from `internal/web/static/`) | CONTEXT.md D-02 |
| DaisyUI verification element | one `<a class="btn btn-primary" href="/healthz">Check health</a>` — proves DaisyUI classes resolved to compiled CSS | CONTEXT.md D-14 |
| Layout structure | centered card on `bg-base-200`, card uses `bg-base-100`, padded `p-8`, max-width `max-w-md`, gap-`gap-4` between heading/body/CTA | this contract |
| Browser entry point in dev | `http://localhost:7331` (templ proxy port), NOT `:8080` | CONTEXT.md D-04 |

Reference templ structure (illustrative, not normative — the planner/executor writes the actual code):

```templ
package pages

templ Hello() {
    <!DOCTYPE html>
    <html lang="en" data-theme="light">
        <head>
            <meta charset="utf-8"/>
            <meta name="viewport" content="width=device-width, initial-scale=1"/>
            <title>agentcms — hello</title>
            <link rel="stylesheet" href="/static/app.css"/>
        </head>
        <body class="min-h-screen bg-base-200 flex items-center justify-center p-4">
            <main class="card bg-base-100 shadow-md max-w-md w-full">
                <div class="card-body gap-4">
                    <h1 class="text-3xl font-semibold leading-tight">agentcms is up.</h1>
                    <p class="text-base font-normal leading-normal">
                        Phase 1 foundation: templ rendered this page, Tailwind compiled the styles,
                        DaisyUI supplied the components, and Echo served it. The pipeline works.
                    </p>
                    <a href="/healthz" class="btn btn-primary">Check health</a>
                </div>
            </main>
        </body>
    </html>
}
```

---

## Interaction & Animation Contract

Phase 1 has zero interactive client behaviour:

- No HTMX attributes on the hello page.
- No Alpine.js directives on the hello page.
- No JavaScript (beyond templ's dev-only injected reload script on port 7331).
- No animations or transitions declared in Phase 1 — DaisyUI's default button hover/focus styles are inherited as-is.

Mobile-friendliness: the page uses Tailwind responsive defaults (`min-h-screen`, `max-w-md w-full`, `p-4`) and the `<meta viewport>` tag. No phase-1-specific breakpoints declared.

Accessibility baseline (locked for all future phases):

- All pages declare `<html lang>`.
- Single `<h1>` per page.
- Semantic landmarks (`<main>`, `<nav>`, `<header>`, `<footer>`) used appropriately.
- Color contrast inherits DaisyUI's WCAG AA-compliant theme defaults.
- All interactive elements reachable by keyboard (DaisyUI's `btn` class handles focus rings).

---

## Registry Safety

| Registry | Blocks Used | Safety Gate |
|----------|-------------|-------------|
| n/a (no shadcn / no third-party UI registries) | none | not applicable — Phase 1 stack is Go + templ + DaisyUI; the shadcn registry safety model does not apply |

DaisyUI is a vetted Tailwind plugin pulled via `npm install daisyui`. It is treated as a standard direct dependency, not a registry block. No third-party templ component libraries are introduced in Phase 1.

---

## Phase 1 Checker Scope

This is a foundation phase, not a product UI phase. The checker should validate:

- **Spacing** — declared scale uses multiples of 4 (yes — Tailwind defaults).
- **Typography** — 3–4 sizes, exactly 2 weights (yes — 4 sizes, 400 + 600).
- **Color** — 60/30/10 split with accent reserved-for list (yes — `base-100` / `base-200` / `primary` with accent reserved for the single CTA).
- **Copywriting** — CTA, empty, error, destructive declared or marked n/a (yes — CTA declared; empty/error/destructive marked n/a with rationale).
- **Registry safety** — n/a documented (yes).
- **Pipeline verification** — hello page exercises templ → Tailwind → DaisyUI → Echo (yes — D-14 enforced).

The checker should NOT flag missing speculative surfaces (no admin nav, no data tables, no forms) — those are out of scope for Phase 1 by explicit boundary in CONTEXT.md.

---

## Checker Sign-Off

- [ ] Dimension 1 Copywriting: PASS
- [ ] Dimension 2 Visuals: PASS
- [ ] Dimension 3 Color: PASS
- [ ] Dimension 4 Typography: PASS
- [ ] Dimension 5 Spacing: PASS
- [ ] Dimension 6 Registry Safety: PASS

**Approval:** pending
