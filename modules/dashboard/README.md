# Module: dashboard (role default dashboards)

The district home of every portal user is the **role default dashboard** (ROLE_PERMISSION_MATRIX §5): the first active
`config.dashboards` row (placement `home`, lowest `priority`) whose `view_permission` the user holds in the district.
No role name is ever checked. Slice 1 (roadmap 7a, 27-Nov-2026) has one template, the **District overview** (PD
template), behind `dashboard.district.view` (PD, State Admin; Super Admin always). Every other role keeps the honest
empty state of the district home until its template is built.

| | |
|---|---|
| **Manifest** | `manifest.ts`: permission `dashboard.district.view`; no nav item of its own (the home is `core.dashboard`, href `''`) |
| **Tables** | `config.dashboards` (key, template, names, `view_permission`, `placement` home/page, `priority`) and `config.dashboard_widgets` (kind, indicator, denominator, sub-indicators, programme, settings) — migration `20261127300000_proj_config_aggregate_reports.sql`, DATABASE_DESIGN §14.1.1 |
| **Functions** | `portal.dashboard_home(code)` (the chosen dashboard + widgets + what the user may do with figures), `portal.dashboard_page(code, template)` (configured section pages, e.g. the full targets board), `portal.dashboard_values(code)` (the figure each tile shows, with trust level, source, date, quality flag, alternatives and the source row id), `portal.dashboard_indicators()`, `portal.dashboard_programmes()` — migration `20261127300100_portal_dashboard_rpc.sql`, all security invoker, `authenticated` only |
| **Widgets** (drawn by kind) | `kpi` · `targets_board` · `livelihood_sectors` · `entrepreneur_split` · `credit_linkages` · `fnhw`. Which indicator a widget shows is data (`supabase/seed/data/dashboards.json`), never app code |
| **Trust** | Every tile and row shows a badge "level · source · date" (e.g. *Reference · SERP dashboard · 24 Nov 2026*) and links to its source row (`/d/{d}/figures/{id}`). Sources that disagree are shown ("SERP website shows …"), never hidden |
| **Awaiting data** | A district with no figure of its own shows a designed *Awaiting DRDA data* state; figures of another district are never borrowed. State reference figures appear only as context lines |
| **Portal code** | `apps/portal/src/app/(app)/d/[district]/page.tsx`, `components/dashboard/widgets.tsx` (+ `dashboard.css`), `lib/dashboard-view.ts`, `server/dashboard.ts`; shared vocabulary, Zod schemas and view logic in `packages/db/src/dashboard.ts` (client-safe subpath `@serp/db/dashboard`) |
| **Tests** | pgTAP `supabase/tests/database/160_programmes_dashboard.test.sql`; Vitest `apps/portal/test/dashboard-view.test.ts`; Playwright `apps/portal/e2e/dashboard.spec.ts` (+ axe, desktop + phone, en + te) |
| **Help** | `docs/kb/pd-dashboard.{en,te}.md` (`helpKey: dashboard.district_overview`) |
| **Not in slice 1** | Other role templates (State, District Admin, DPM, APM, Module Admin, DC, IFC Anchor, CRP, partner), *Customise* and district overrides (`dashboard.role_default.manage`), period selector, mandal comparison map, alerts, pending approvals, register-backed live counts (OPEN_DECISIONS #82) |
