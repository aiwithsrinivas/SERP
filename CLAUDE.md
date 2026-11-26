# CLAUDE.md — SERP District Development & Livelihood Intelligence Platform

## Product context
A multi-district platform for DRDAs under SERP (Govt of Andhra Pradesh). Pilot: **Vizianagaram** (first), **Parvathipuram Manyam** (second); designed for all 28 districts via configuration. Three channels share one backend: public district websites (`<district>.[domain]`), staff portal (`portal.[domain]`), field app. Plus REST API / webhooks / MCP (`api.[domain]`) and AI Studio inside the portal. Source of truth for design: `docs/` (start with `docs/ARCHITECTURE.md`).

The official SERP site (serp.ap.gov.in, maintained by TCS) is a **data reference only**; never replicate its design. Its figures are `trust_level = reference` with source and capture date.

## Stack
Next.js (App Router) + TypeScript + Tailwind · Supabase (PostgreSQL, Auth, Storage, RLS) · Vercel · pnpm + Turborepo monorepo · Zod · React Hook Form · next-intl · Vitest · Playwright · pgTAP.

## Architecture principles (non-negotiable)
1. **Multi-district tenancy**: every district-owned row has `district_id` (+ `geo_path` ltree). Never build single-district logic.
2. **Security in the database**: RLS on every exposed table with select/insert/update policies via `authz.can(permission, district_id, geo_path)`. UI hiding is not security. Never bypass RLS; never use the secret key in browser code or in `apps/public-web`.
3. **Permissions, not role names**: check permission codes (`cbo.shg.update`), never `role === 'pd'`.
4. **No hard-coding**: districts, geography, roles, schemes, forms, workflows, menus, thresholds, UI text, integrations, AI agents are configuration (see `docs/GOVERNMENT_COMPLIANCE.md` §4). No district/mandal/scheme literals in app code.
5. **Schemes are data, modules are code** (ADR-17): new scheme, mission or fund line → `proj.programmes` row; new kind of project (stages, milestones, documents, tranches) → versioned `proj.project_types` template; only genuinely new behaviour → new module with `manifest.ts`. Counts come from `proj.units`, progress from `proj.events`.
6. **Trust ladder**: reference → reported → verified → approved → published. Public site reads only `analytics.published_figures` and `status = 'published'` content.
7. **Never invent official data**, statistics, logos or claims. Use clearly labelled placeholders or sourced reference data.
8. **Complement, don't duplicate** SERP/TCS/HRMS/accounting systems. No scraping; no assumed external APIs; adapters only with approved documentation.
9. **Platform Super Admin controls everything**; State/District admin rights come from `core.delegation_policies`.
10. **Public sites are content-only**: no login, AI, API, payments or trackers; only an optional contact widget.

## Coding standards
- TypeScript strict; no `any` without justification. Server actions/route handlers validate input with Zod.
- Server-only modules for anything touching secrets (`import 'server-only'`).
- Parameterised SQL only; no string-built queries. `dangerouslySetInnerHTML` only with server-side sanitised CMS HTML.
- All UI text through i18n (te + en). Fonts: Inter (Latin) + Anek Telugu. Portal follows the reference dark UI (`docs/DESIGN_DIRECTION.md` §4–5).
- Every screen handles loading, empty, error and access-denied states; accessible (WCAG 2.1 AA).
- Escape CSV/XLSX exports against formula injection.

## Database rules
- Migrations only (`supabase/migrations/<timestamp>_<module>_<change>.sql`); never edit a merged migration.
- `docs/DATABASE_DESIGN.md` is the single source of schemas and tables (ADR-18). Add a table there before migrating it; feature docs point to it rather than keeping their own table lists.
- New district table ⇒ standard columns, RLS + policies, audit trigger, geo_path trigger, `COMMENT ON` for table and columns, pgTAP tests.
- No destructive migration (drop/rename/narrow) without explicit approval; use expand → migrate → contract.
- Seeds are idempotent. Regenerate `packages/db` types after schema changes.

## Testing requirements
- pgTAP RLS matrix (role × district × action) for every migration touching district tables; `tools/rls-lint` must pass.
- Vitest for logic; Playwright e2e per relevant role; axe accessibility checks.
- Do not claim a feature works without running its tests; report actual results.

## Documentation (built with every feature)
Module README, OpenAPI annotations, event/tool descriptions, `COMMENT ON`, Storybook stories, KB article (te + en) with `helpKey`, release note, ADR for significant decisions. See `docs/DOCUMENTATION_STRATEGY.md`.

## Compliance
GIGW 3.0 · WCAG 2.1 AA · CERT-In (logs ≥180 days in India) · OWASP ASVS L2 · DPDP Act. CI gates: SAST, SCA, secrets scan, SBOM, licence check, DAST (staging), a11y, RLS lint. No Aadhaar or bank account numbers stored.

## Deployment restrictions
- Never deploy to production, run remote migrations, change DNS, create hosted projects or rotate production secrets without explicit authorisation.
- Never commit secrets; `.env.example` only. Previews use staging, never production data.

## Change management
- Before a module: impact analysis (architecture, migrations, components, dependencies, tables, RLS, permissions, dashboards; no duplication) → plan → implement → test → document → report what actually works.
- Update `docs/` and `docs/OPEN_DECISIONS.md` when a decision changes. Record ADRs in `docs/adr/`.
