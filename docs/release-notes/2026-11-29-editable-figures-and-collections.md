# Release note: editable figures, the collection pattern for long lists, faster pages

- **Date:** 29-Nov-2026
- **Environment:** local only (PGlite stand-in, ADR-20/22), branch `w25-ux`. Not deployed; no remote migration has run.
- **Hosted step needed at release:** apply `20261129100000_proj_aggregate_corrections.sql` (additive: 5 nullable
  columns, 1 helper, 1 extra UPDATE policy, `create or replace` of the guard, `portal.dashboard_values`,
  `portal.aggregate_reports` and `proj.programme_achievement` with **unchanged signatures**, 3 new `portal.aggregate_*`
  functions), then re-run `supabase/seed/00_platform_catalogue.sql` (adds `dashboard.district.view` to the District
  Admin template; insert-if-missing).

## What is in this release

**For DRDA staff (owner request: "all data should be editable … I can't see any edit option")**
- Every figure on the **District overview** (tiles and tables), every **strategic-target card**, the **figures list**
  and a scheme's record has an **Update** button for holders of `proj.aggregate.create` (District Admin, DPM, Module
  Admin, State Admin). It opens the figure form already set to that indicator / programme / sector, shows the value
  shown now with its trust badge and source, and **pre-fills** the value fields (target + achieved for pair
  indicators). The as-of date starts today (IST). Saving adds a **new Reported row** that the dashboard shows at once;
  earlier rows (including SERP reference figures) stay in the **History**.
- A **reported** figure can be **corrected in place** or **withdrawn with a reason**; the person who corrected it cannot
  verify it. Verified figures are corrected by a new row.
- The **District Admin** now gets the District overview as home (to update its figures).
- District targets are reachable from the board: each card links to its target (*Change*) or offers *Set target*.
- KB: `docs/kb/aggregate-figures.{en,te}.md` rewritten (`helpKey: programmes.figures`).

**For everyone (owner request: "instead of scrolling … design simple and professional like cards")**
- One shared **collection** pattern (`apps/portal/src/components/collection/*`): collapsible groups with a summary per
  group, a responsive card grid showing the first cards with **Show all N** in place, a sticky toolbar (search, filter
  chips, sort, quick stats) that folds into **Filters** on phones, and a **Cards / Table** toggle remembered per
  browser. Applied to: strategic targets (dashboard and `/targets`), figures, schemes catalogue, institution lists,
  CHC centres and registers, IFC clusters, overview and registers, projects (list, review queue, units), entrepreneurs,
  market lots / enquiries / buyers / commodities, Website Manager item lists, staff.
- Cards carry *Edit / Change* where the user holds the module's update permission (OPEN_DECISIONS #169, #171).

**Performance ("data also loading too slow")**
- Pages start their independent reads together (`Promise.all`; per-request `cache()`): the District overview reads the
  home, figures, registries and district targets in one round; `/targets`, a figure page and a scheme record in one
  round after the section check.
- The browser no longer receives the whole message catalogue on every page: the root sends the base namespaces and each
  section adds only what its client components use (OPEN_DECISIONS #166).
- Optional server log of RPC timings: `SERP_RPC_TIMING=1` (off by default; no argument values logged).

## Decisions
OPEN_DECISIONS #160–#175 (precedence by latest as-of; DA overview; pre-fill on update; correct / withdraw; register
counts; mandal figures; client messages; collection choices per module; staff profile editing left to the admin work).

## Tests
pgTAP `210_figure_corrections.test.sql` (+ `160` updated), Vitest `apps/portal/test/collection.test.ts`, Playwright
`apps/portal/e2e/figures-edit.spec.ts` (+ `dashboard`, `schemes`, `website`, `access`, `chc-ifc` specs updated).
