# SERP District Development & Livelihood Intelligence Platform

One platform for the DRDAs under SERP (Government of Andhra Pradesh): public district websites, a staff portal
and (later) a field app on one backend, for every district through configuration. Design source of truth:
[`docs/`](docs/README.md) (start with `docs/ARCHITECTURE.md`); rules for contributors and AI assistants:
[`CLAUDE.md`](CLAUDE.md).

**Status:** Phase 1 foundation slice + slice 2 (sign-in, two-step verification, invitations, protected portal shell) + public site slice 1 (the district public websites, ADR-24), built and tested **locally only** by this work (no deployment, no remote migration). The Supabase Auth path is built but **not verified** against Supabase (ADR-22).
What is done and what is not: [`docs/IMPLEMENTATION_ROADMAP.md` §2.1](docs/IMPLEMENTATION_ROADMAP.md).

## Repository layout

```
apps/
  portal/            Next.js staff portal (port 3001): sign-in, MFA, reset, invitations, /d/[district] shell, te/en, dark UI
  public-web/        Next.js public district sites (port 3000): district by host or /{locale}/{district}, approved design, te/en, publishable key only (README inside)
packages/
  config/            TypeScript presets
  db/                generated database types; Zod env validation (secret key only behind @serp/db/server)
  design-tokens/     colour/type/shape tokens as CSS variables + Tailwind v4 theme
  i18n/              te/en catalogues, locale config, Indian number/date formatting
  auth/              auth policy (Zod), tokens, idle/back-off logic, AuthProvider seam, thin Supabase Auth path (ADR-22)
  module-sdk/        defineModule + navigation from manifests, filtered by permission
  local-stack/       LOCAL DEV ONLY: PGlite + local auth stand-in + demo users (never in production builds)
modules/
  core/ geography/ identity/   module manifests (nav items + permissions) and module READMEs
supabase/
  config.toml        local Supabase CLI config (needs Docker)
  migrations/        17 migrations: foundation (core, audit, authz, geo, iam) + slice 2 (settings, MFA/aal2, invitations, preferences, portal RPC, MFA optional) + public site (content, analytics, public_site RPC)
  seed/              generated idempotent seeds + seed/data/*.json catalogue
  tests/database/    pgTAP: RLS matrix, authz, audit, geography triggers, seeds
tools/
  db-harness/        PGlite + test-only Supabase shim, pgTAP runner, type generator (ADR-20)
  rls-lint/          RLS/policy/trigger/comment lint over the migrated catalog
  seed-gen/          seed SQL generator (catalogue JSON + LGD CSVs)
  compliance-scan/   secret-key bundle scan, no-hard-coding literal scan
  lgd-import/ read-xlsx/ staff-template/   pre-existing standalone tools (not in the workspace)
data/  districts/  prototype/                read-only inputs and the design prototype (not platform code)
```

## Getting started (local)

Verified on Windows 11 with Node 24.18, without Docker. Every command runs from the repository root.

```sh
npm i -g pnpm@9          # once (installs to %APPDATA%\npm, no admin)
pnpm install

pnpm typecheck           # tsc (strict) in all 14 packages/apps; Next.js typegen first
pnpm lint                # ESLint + no-hard-coding literal scan
pnpm test                # Vitest in 10 packages (auth, local stand-in vs real RLS, nav, seeds, env, i18n, scans, rls-lint)
pnpm db:seed:check       # generated seeds match catalogue + LGD data
pnpm db:types:check      # generated DB types match the migrations
pnpm db:test             # pgTAP suite on PGlite (migrations + seeds + 12 test files)
pnpm rls-lint            # RLS / policy / audit / geo_path / comment lint
pnpm build               # next build for portal and public-web
pnpm bundle-scan         # no secret-key patterns in client bundles; no local stand-in in the portal build (after build)

pnpm verify              # all of the above in order (`pnpm ci` is a reserved pnpm command)
```

Regenerate after changing inputs:

```sh
pnpm db:seed:gen         # after editing supabase/seed/data/*.json or the LGD snapshot
pnpm db:types            # after adding a migration
```

### Run the public district sites locally (local stand-in, ADR-24)

```sh
pnpm dev:public:local    # http://localhost:3000/te  : list of switched-on district sites (PGlite read as role anon)
                         # http://localhost:3000/en/<district code>, e.g. /en/vizianagaram and /te/vizianagaram (path mode)
                         # http://vizianagaram.localhost:3000/te  (host mode: the stand-in maps <code>.localhost)
pnpm e2e:public          # Playwright + axe on port 3102 (fresh local database)
```
`pnpm --filter @serp/public-web start` (after `pnpm build`) uses the real path and needs `NEXT_PUBLIC_SUPABASE_URL` and
`NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`.

### Run the portal locally (local stand-in, ADR-22)

```sh
pnpm dev:local           # portal on http://localhost:3001 with the LOCAL stand-in: in-process PGlite (same migrations
                         # and seeds) + local auth + demo users. First start builds the database (~20 s).
pnpm local:totp pd1      # current two-step code of a pre-enrolled demo user
pnpm e2e                 # Playwright + axe against a fresh local stand-in on port 3101 (needs `pnpm exec playwright install chromium` once)
```

Demo users and their random passwords are written to `.local/portal-dev/demo-credentials.json` (git-ignored); details in
[`packages/local-stack/README.md`](packages/local-stack/README.md). Invitation and reset "emails" go to
`.local/portal-dev/mail-outbox.jsonl`. To rebuild the local database: PowerShell `$env:SERP_LOCAL_RESET='1'; pnpm dev:local`.
The stand-in refuses to start on Vercel, staging or production, and production builds cannot contain it (`pnpm bundle-scan`).
`pnpm --filter @serp/portal dev` / `start` use the real Supabase path (needs `.env.local` from `.env.example`, not available here).

### Results of the last local run (27-Nov-2026, Wave 2 merged: project spine + entrepreneurs, schemes + targets, buyer hub)

| Command | Result |
|---|---|
| `pnpm typecheck` | 24 of 24 tasks successful |
| `pnpm lint` | ESLint 0 problems; literal scan PASS (372 files × 716 LGD names) |
| `pnpm test` | 11 packages, 362 tests passed, 0 failed (portal 187, auth 44, local-stack 32, public-web 26, seed-gen 19, module-sdk 15, i18n 12, compliance-scan 8, db-harness 7, db 6, rls-lint 6) |
| `pnpm db:seed:check` / `db:types:check` | ok / ok |
| `pnpm db:test` | Files=27, Tests=2294, Passed=2294, Failed=0 |
| `pnpm rls-lint` | 68 tables, PASS (0 violations) |
| `pnpm build` | both apps built (Next.js 16.4.6) |
| `pnpm bundle-scan` | PASS (no secret-key patterns; local stand-in absent from both builds) |
| `pnpm --filter @serp/public-web budget` | home 142.6 KB gzip, about/contact 141.4 KB (budget 150 KB) |
| `pnpm verify` | exit 0 |
| `pnpm e2e:portal` | 74 passed, 0 failed (1.4 h; incl. projects, entrepreneurs, schemes, market, institutions, data exchange, CHC/IFC, dashboard and Website Manager specs with axe, desktop + phone, te + en) |
| `pnpm e2e:public` | 15 passed, 0 failed (4.3 min) on a rerun; the first run had 14 passed and 1 timeout (a 34 s cold compile of the 404 page in `public-site.spec` "unknown districts…") |

After the Wave 2 merge one fix followed (Data Exchange batch list message key): typecheck, lint and the portal (187) and i18n (12) unit tests passed again.

## Moving to real Supabase local

Needs Docker Desktop (WSL 2) and the Supabase CLI; then `supabase start`, `supabase db reset`,
`supabase test db` and `supabase gen types`. Steps: [`supabase/README.md`](supabase/README.md#moving-to-supabase-local).
Never point local work at a hosted project; never commit keys (CLAUDE.md "Deployment restrictions").
