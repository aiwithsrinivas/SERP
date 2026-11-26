# Release note: Institution Registry and Data Exchange, slice 1 (0.5.0)

- **Date:** 27-Nov-2026
- **Environment:** local only (PGlite stand-in, ADR-20/22). Not deployed; no remote migration has run. The project owner
  releases it (push → Vercel → `supabase db push` with the five new migrations and the re-generated seed).
- **Hosted step needed at release:** apply `20261127100000_exchange_framework.sql`, `20261127100100_inst_registry.sql`,
  `20261127100200_inst_exchange.sql`, `20261127100300_portal_institutions_rpc.sql`, `20261127100400_portal_exchange_rpc.sql`
  and the seed `supabase/seed/00_platform_catalogue.sql` (2 modules, 7 permissions, role bundles, 4 settings). No
  exposed-schema change (`inst` and `exchange` stay unexposed; `portal` is already exposed). The portal's server-action
  body limit is raised to 6 MB for uploads (`apps/portal/next.config.ts`).

## What is in this release

**For DRDA staff (what it means)**
- An **Institutions** entry (group *Institutions*): an overview with the federation pyramid (Zilla Samakhya → Mandal
  Samakhyas → CLFs → VOs → SHGs, and the SHG member total *as reported* with its date), producer organisations (FPOs,
  FPGs), record health (completeness, missing codes and parents, unverified records, possible duplicates, records outside
  their parent's geography) and a table by mandal.
- **One list per institution type** with filters (mandal, status, completeness, verification, search) and pages.
- **One record page for every type**: Overview · Profile · Registrations · Federation · History. **Add / edit** with
  cascading mandal → village (only your area), only valid parents of your district, and counts with the date they
  refer to. **Counts only**: no member or shareholder names, no phone, Aadhaar or bank account numbers.
- **Verification**: records start *Reported*; a PD, DPM or APM verifies them, never their own last change; any later
  change sends a record back to *Reported*.
- A **Data Exchange** entry (group *Data & reports*): templates per register (`.xlsx`/`.csv` downloads with a column
  dictionary), **New import** (upload → map columns → validate and match → review → commit), batch history, and
  **rollback** of a committed batch while nothing it wrote has changed. Nothing is overwritten without a decision: rows
  that would replace a value are *conflicts* you decide one by one (or keep all records). Rows with errors are listed
  and downloadable as a CSV.
- The registers **start empty**; nothing is pre-filled. KB articles: `docs/kb/institution-registry.{en,te}.md`
  (`helpKey: institutions.registry`), `docs/kb/data-exchange.{en,te}.md` (`helpKey: exchange.centre`).

**For administrators**
- New permission codes (ROLE_PERMISSION_MATRIX §3): `inst.institution.read/create/update/verify`,
  `exchange.import.read/run/commit`, bundled into the role templates (APM and CRP limited to their area by geography).
- New settings (`core.settings`): `inst.completeness.low_threshold` (70), `exchange.import.max_rows` (5000),
  `exchange.import.max_bytes` (5 MiB), `exchange.commit.self_max_rows` (200: above it the uploader cannot commit).
- Institution types, templates and external systems are configuration rows (Super Admin), not code.

**For developers**
- Migrations (timestamps 20261127100000–100400): schemas `exchange` and `inst`, 10 tables, rule and trust triggers, RLS
  (select/insert/update, no delete), 22 security-invoker `portal.*` functions, the institution import target and seven
  templates. DATABASE_DESIGN §4.5 and §9.1; ADR-25 (generic template registry).
- `@serp/db`: `institutions.ts` and `exchange.ts` (client-safe subpaths `@serp/db/institutions`, `@serp/db/exchange`),
  22 catalogue entries in `portalRpc`; types regenerated.
- Modules `@serp/module-institutions` and `@serp/module-exchange` (icon `upload` added to the SDK).
- `apps/portal`: routes `src/app/(app)/d/[district]/institutions/**` and `exchange/**` (two route handlers for the
  template and problems downloads), actions `src/app/actions/{institutions,exchange}.ts`, data access
  `src/server/{institutions,exchange,exchange-upload}.ts`, logic `src/lib/{institutions-forms,institutions-view,exchange-file,exchange-forms,exchange-view}.ts`.
- New dependencies of `apps/portal`: `read-excel-file` 9.3.14 and `fflate` 0.8.3 (both MIT; `pnpm audit`: no known
  vulnerabilities). Not SheetJS.

## Results (this machine)

- `pnpm verify`: exit 0 (typecheck 17/17 tasks; lint + literal scan PASS; 237 unit tests, of which portal 66 (36 new) and
  local-stack 32 (1 new transport test); seed and types check ok; pgTAP Files=16, Tests=1097, Passed=1097 (new: 140 with
  147 assertions, 141 with 149); rls-lint 0 violations on 34 tables; both builds; bundle-scan PASS; public-web JS budget PASS).
- `playwright test e2e/institutions.spec.ts` (ports 3111/3112): 6 passed (two role flows; axe on 18 screens × desktop/phone
  × en/te).
- Whole portal suite (`playwright test`, ports 3111/3112, machine shared with two other builds): 35 tests; across the
  runs every test passed, but no single full run was clean: timing failures under load (a dev-server recompile aborting a
  navigation, TOTP sign-ins stalling on `/mfa`) hit `access.spec.ts` and the institutions APM test; the affected files
  then passed in isolation (`access.spec.ts` 4/4; `access` + `institutions` 9/10 then 4/4).
- Screenshots: `.local/portal-shots/institutions/` (18 screens × desktop/phone × en/te = 72 files, local only).

## Not verified / not built (next)

- **Next (OPEN_DECISIONS #69):** persons and memberships (after the DPDP review, #10), office bearers, documents and
  uploads, bank details (never account numbers), meetings, schemes and reports tabs, public FPO/MS/ZS profiles, list
  export, screens to edit types/templates/external systems, reconciliation across batches, scheduled re-import diffs.
- Real SERP export headers are unknown (#62); the Map step pairs any header by hand.
- The Supabase transport of the new functions is not verified against a running Supabase (as for every portal RPC,
  ADR-22); the local-stack test proves the string-argument transport (`inst_save`, `exchange_upload`, `exchange_map`,
  `exchange_commit`, `inst_verify`).
- Storybook stories and OpenAPI annotations: not started for the portal (existing gap).
- Telugu text of the new screens and KB articles is a working translation, flagged for native-speaker review (#60).
- New open decisions: #60–#69.
