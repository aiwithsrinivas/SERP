# Module: programmes (programme registry, aggregate figures, strategic-targets board)

Schemes, strategic targets and fund lines are **data** (ADR-17, CLAUDE.md principle 5): `proj.programmes` rows. Count-level
figures per indicator × programme or sector × geography × period live in `proj.aggregate_reports` with their source and
trust level (ADR-08). Slice 1 (roadmap 7a, 27-Nov-2026) loads the SERP reference figures and lets the DRDA record and
verify its own.

| | |
|---|---|
| **Manifest** | `manifest.ts`: nav `programmes.targets` (*Strategic targets*, group Livelihoods, `/targets`) and `programmes.figures` (*Aggregate figures*, group Data & reports, `/figures`), both `proj.aggregate.read`; declares `proj.aggregate.create` and `proj.aggregate.verify` |
| **Tables** | `config.indicators` (indicator registry: names te/en, definition, unit, shape value/pair, dimension, method), `proj.programmes` (34 farm + 17 non-farm strategic targets, 13 fund lines), `proj.aggregate_reports` (district or state figures; standard columns; guard `proj.tg_aggregate_guard`) — DATABASE_DESIGN §14.1.1 |
| **Reference load** | `supabase/seed/data/reference_serp.json` → `supabase/seed/30_programmes_reference.sql` (`pnpm db:seed:gen`): REFERENCE_DATA_SERP §1–8, **State (145 rows) and Parvathipuram Manyam (98 rows) only**, `trust_level = reference`, `source_system` `serp_pd_dashboard` / `serp_public_site`, `captured_on 2026-11-24`, stable `source_record_id`. Dist-X and the Vizianagaram FNHW row are not loaded (OPEN_DECISIONS #17, #81). Where SERP sources disagree both rows are kept and flagged |
| **Trust ladder** | reference (read-only, even for the Super Admin) · reported (recorded in the portal, `proj.aggregate.create`) → verified (`proj.aggregate.verify`, by a different person). A correction is a new row. Approve / publish are not in this slice |
| **Functions** | `portal.aggregate_reports(code, scope, id)`, `portal.aggregate_create(…)`, `portal.aggregate_verify(code, id, row_version)` (+ the dashboard functions of `modules/dashboard`). Security invoker; RLS decides |
| **Screens** | `/d/{d}/targets` (full board, configured page `targets_page`), `/d/{d}/figures` (list, filters: district/state, indicator group, trust level), `/d/{d}/figures/new` (two steps: indicator, then its fields; nothing pre-filled), `/d/{d}/figures/{id}` (the source row: value, dates, source, quality flag, definition, who recorded / verified, verify button) |
| **Portal code** | `apps/portal/src/app/(app)/d/[district]/{targets,figures}/`, `app/actions/figures.ts`, `components/dashboard/figure-forms.tsx`, `lib/figure-forms.ts` (Zod-free pure validation against the registry), `server/dashboard.ts` |
| **Register counts** | Indicators carry `method`; `proj.register_indicator_values(district)` returns no rows in this slice. After the Institution Registry / CHC / IFC merge it is replaced and the tiles read live counts first (OPEN_DECISIONS #82) |
| **Tests** | pgTAP `160_programmes_dashboard.test.sql` (structure, reference load, RLS matrix role × district × action, guard, precedence); seed idempotence `tools/db-harness/test/seeds-and-geography.test.ts`; Vitest `apps/portal/test/dashboard-view.test.ts`; Playwright `apps/portal/e2e/dashboard.spec.ts` |
| **Help** | `docs/kb/aggregate-figures.{en,te}.md` (`helpKey: programmes.figures`, also `programmes.targets`) |
| **Not in slice 1** | `proj.programme_districts`, `proj.targets` (targets per geography and period), units / events, mandal-level figures, withdrawing a wrong reported figure, approve / publish, Excel import through the Data Exchange (OPEN_DECISIONS #83), programme registry screen |
