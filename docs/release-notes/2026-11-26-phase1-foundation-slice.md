# Release note: Phase 1 foundation slice (0.1.0, local only)

- **Date:** 26-Nov-2026
- **Environment:** developer machine only. No hosted Supabase or Vercel project, no deployment, no remote migration, no secrets.

## What is in this release

**For administrators and SERP (what it means)**
- One database model for all 28 districts. Each district is a row in the district registry; Vizianagaram and Parvathipuram Manyam are marked as pilots in configuration, not in code.
- The official LGD geography of the state is loaded: 28 districts, 688 mandals and 17,957 villages (Vizianagaram 28 mandals / 983 villages; Parvathipuram Manyam 15 / 967), marked as *reference* data until checked against an official LGD download.
- The 13 role templates from the role–permission matrix, with levels, and the first 20 permission codes (district registry, geography, users and roles, audit, platform control).
- Who can see what is enforced by the database: a district user sees only their district; an APM sees only their mandal (plus the district and mandal above it for navigation); a CRP only their village. Users can grant only roles below their own level, in their own scope. Only the Platform Super Admin changes delegation policies, permission codes and system role templates.
- Every change to these tables is written to an append-only audit log with who, when, the district and what changed.

**For developers**
- pnpm + Turborepo monorepo: `apps/portal`, `apps/public-web` (Next.js 16, Tailwind 4, next-intl te/en, Inter + Anek Telugu), `packages/{db,i18n,design-tokens,config}`, `tools/{db-harness,rls-lint,seed-gen,compliance-scan}`.
- Nine migrations (`core`, `audit`, `authz`, `geo`, `iam`), generated idempotent seeds, 9 pgTAP files (309 assertions) on PGlite, RLS lint, secret-key bundle scan, no-hard-coding literal scan, generated DB types.
- Decisions: ADR-20 (PGlite for local DB tests), ADR-21 (authorisation semantics); OPEN_DECISIONS #34–#38 and assumption 23.

## Not in this release

Sign-in, invitations and MFA; portal shell and district workspaces; host-to-district resolution on the public site;
`core.settings` and the other tables listed as "not yet migrated" in DATABASE_DESIGN §3.2; Playwright/axe tests;
Storybook and the docs site; SAST, SBOM, licence, secret-scan and DAST gates in a CI service; Knowledge Base articles
(no user-facing screen exists yet).

## Telugu text

The few interface strings are a working translation pending native-speaker review.
