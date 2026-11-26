# Release note: PD dashboard and strategic-targets board, slice 1 (roadmap 7a)

- **Date:** 27-Nov-2026
- **Environment:** local only (PGlite stand-in, ADR-20/22). Not deployed; no remote migration has run. The project owner
  releases it (push → Vercel → `supabase db push` with the two new migrations, then the seed).
- **Hosted step needed at release:** apply `20261127300000_proj_config_aggregate_reports.sql` and
  `20261127300100_portal_dashboard_rpc.sql`, then run the new seed `supabase/seed/30_programmes_reference.sql` (idempotent)
  after the catalogue seed (it adds 2 modules, 4 permissions and role-bundle entries). No exposed-schema change: `config`
  and `proj` stay unexposed; the portal uses `portal.*` functions only.

## What is in this release

**For DRDA staff (what it means)**
- The district home is now the **dashboard of your role**. For the PD (and the State Admin) it is the **District
  overview**: key figures (SHGs with VOs and members, women entrepreneurs grounded of identified, Bank Linkage and Stree
  Nidhi achieved of target with recovery, FNHW total), the **strategic-targets board** (34 farm and 17 non-farm
  programmes: identified, achieved, progress; farm / non-farm tabs; sort by lowest progress, largest or A–Z; *View all*),
  livelihood activities by sector, women entrepreneurs, credit linkages and FNHW.
- **Every figure shows how far it can be trusted:** a badge *level · source · date* (e.g. *Reference · SERP dashboard ·
  24 Nov 2026*) and a **Source row** link to the record it comes from. Where SERP's own sources disagree, both values are
  shown.
- **Parvathipuram Manyam** shows the SERP figures captured on 24-Nov-2026 (State and Manyam columns only), marked
  *Reference*. **Vizianagaram** shows a designed **Awaiting DRDA data** state: no SERP district figures were captured for
  it, and another district's numbers are never borrowed.
- New sidebar entries: **Strategic targets** (Livelihoods) and **Aggregate figures** (Data & reports): list and filter
  figures, **record** a reported figure with its source (nothing pre-filled), and **verify** someone else's figure.
- Other roles keep the "What you can do now" page until their own dashboards are built.
- KB articles: `docs/kb/pd-dashboard.{en,te}.md` (`helpKey: dashboard.district_overview`) and
  `docs/kb/aggregate-figures.{en,te}.md` (`helpKey: programmes.figures`).

**For administrators**
- New permissions (ROLE_PERMISSION_MATRIX §3): `dashboard.district.view` (PD, State Admin), `proj.aggregate.read`
  (State Admin, District Admin, PD, DPM, Module Admin, APM, District Coordinator), `proj.aggregate.create` (State Admin,
  District Admin, DPM, Module Admin), `proj.aggregate.verify` (State Admin, PD, DPM, Module Admin). New modules
  `dashboard` and `programmes` in `core.modules`.
- Which dashboard a user gets, and which indicator each tile shows, is **configuration** (`config.dashboards`,
  `config.dashboard_widgets`), never a role name or a code literal. Programmes and fund lines are `proj.programmes` rows.
- SERP reference figures are read-only for everyone; a figure recorded by one person must be verified by another.

**For developers**
- Migrations: `20261127300000_proj_config_aggregate_reports.sql` (schemas `config`, `proj`; tables `config.indicators`,
  `config.dashboards`, `config.dashboard_widgets`, `proj.programmes`, `proj.aggregate_reports`; guard
  `proj.tg_aggregate_guard`; stub `proj.register_indicator_values`) and `20261127300100_portal_dashboard_rpc.sql`
  (`portal.dashboard_home`, `dashboard_page`, `dashboard_values`, `dashboard_indicators`, `dashboard_programmes`,
  `aggregate_reports`, `aggregate_create`, `aggregate_verify`; all security invoker, `authenticated` only; helpers
  `proj.district_for`, `proj.trust_rank`). DATABASE_DESIGN §14.1.1. Additive only.
- Seed data: `supabase/seed/data/{indicators,programmes,dashboards,reference_serp}.json` → `30_programmes_reference.sql`
  via `tools/seed-gen/src/programmes.ts` (42 indicators, 64 programmes, 2 dashboards, 243 reference figures: State 145,
  Parvathipuram Manyam 98).
- `@serp/db/dashboard` (client-safe): RPC catalogue entries (spread into `portalRpc`), Zod schemas, view logic.
  `@serp/module-dashboard`, `@serp/module-programmes` manifests; icons `target` and `chart` added to the SDK.
- `tools/rls-lint`: schemas `config`, `proj` linted; new exception kind `nullableDistrict` (district tables whose
  `district_id` may be null; every other rule still applies) used by `proj.aggregate_reports` only.
- Tests: pgTAP `160_programmes_dashboard.test.sql`, seed idempotence extended, Vitest `apps/portal/test/dashboard-view.test.ts`,
  Playwright `apps/portal/e2e/dashboard.spec.ts` (+ axe; desktop + phone, en + te; screenshots).

## Not in this release
Data Exchange template import of the reference data (#83), live counts from the registers (#82), other role templates
and *Customise*, period selector and mandal views, withdrawing a wrong reported figure, approve / publish of aggregate
figures (#88), the Vizianagaram FNHW row (#81). Telugu programme names are not supplied (#86).
