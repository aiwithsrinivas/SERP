# Release note: Dashboard designer (slice 1)

- **Date:** 30-Nov-2026
- **Environment:** local only (PGlite stand-in, ADR-20/22). Not deployed; no remote migration has run. The project owner
  releases it (push → Vercel → `supabase db push`).
- **Hosted steps needed at release:**
  1. Apply `20261201400000_config_dashboard_designer.sql` and `20261201400100_portal_dashboard_design_rpc.sql` (expand only:
     four new `config` tables, guards, policies, a delegable capability row; `portal.dashboard_home` replaced with the same
     signature; no drop). The first migration runs `config.dashboard_seed_layouts()`, which turns the hosted District
     overview widgets into version 1 of its state template, so the home looks exactly as before.
  2. Re-run the platform catalogue seed (`supabase/seed/00_platform_catalogue.sql`): permission `dashboard.layout.manage`,
     added to the State Admin and District Admin bundles, and two `dashboard.customise` delegation rows (insert-if-missing).
     `30_programmes_reference.sql` calls `config.dashboard_seed_layouts()` again (a no-op once version 1 exists).

## What is in this release

**For District Admins and State Admins: Administration → Dashboard designer**
- The layouts of the role dashboards: the **state template** every district uses and this district's **variant**, with
  their status and which one the district's users see now.
- **Create the district variant**: version 1 is an exact copy of the state template (nothing changes for anyone) and
  version 2 opens as a draft.
- In the draft: **add** widgets from a palette with search (KPI tile, strategic-targets board, livelihoods by sector,
  women entrepreneurs, credit linkages, FNHW, a table of any indicators, a text note in English and Telugu), **move** them
  up or down, choose **small / medium / full width**, open their **settings** (indicators from the registry, each showing
  what the district has now: trust · source · date or *Awaiting DRDA data*) and **remove** them. All with buttons, from the
  keyboard; no dragging needed.
- **Live preview** with the district's real figures, at desktop and phone width, exactly as readers see it.
- **Publish…** with confirmation and a note of what changed; **Discard draft…**; **Version history** with *Preview* and
  **Restore version N…** (copied into a new published version; nothing is ever overwritten).

**For everyone who gets the District overview**
- Nothing changes until a designer publishes: today's page is version 1. After a publish the district's users see the new
  layout at once. Figures, trust badges and source links are unchanged; a widget without data shows *Awaiting DRDA data*.

**Rules (no role names in code)**
- Opening the designer needs `dashboard.layout.manage`; changing a layout also needs an allow for `dashboard.customise`
  (Delegation screen): State Admin → state templates and every variant, District Admin → its own district's variant.
  Checked by `authz.can_design_dashboard` in RLS and in every function.
- The database checks every widget against the catalogue (`config.dashboard_widget_kinds`) and the live registries
  (allowed indicators only); a published version cannot change; every step is in `audit.events`.
- The designer is portal-only: the public site still reads only `analytics.published_figures`.

## Database

- `config.dashboard_widget_kinds`, `config.dashboard_layouts`, `config.dashboard_layout_versions`,
  `config.dashboard_layout_widgets`; `config.dashboard_widget_problem`, guards `tg_dashboard_layout_guard`,
  `tg_dashboard_version_guard`, `tg_dashboard_widget_guard`; `authz.can_design_dashboard`, `authz.dashboard_version_visible`;
  `config.dashboard_seed_layouts`, `config.dashboard_resolved`. DATABASE_DESIGN §14.1.5.
- Portal functions: `dashboard_design_catalogue`, `_overview`, `_layout`, `_widgets`, `_preview`, `_create_variant`,
  `_start_draft`, `_add_widget`, `_update_widget`, `_move_widget`, `_remove_widget`, `_publish`, `_restore`, `_discard`;
  `dashboard_home` replaced (same signature; adds `layout` and `can.design`).
- Permission `dashboard.layout.manage`; delegable capability `dashboard.customise`.

## Decisions

OPEN_DECISIONS #395–#409 (where layouts live, version 1, who designs, variants, rollback, catalogue, sizes, notes, preview,
indicator choice; not yet: other role templates, personal layouts, dropping a variant, section pages).

## Known gaps

- Only the District overview has a layout; templates for the DPM, APM, CRP and other roles need their own widget kinds
  (#405). Personal layouts, Required widgets and grid templates are not built (#406). A variant cannot be dropped from a
  screen yet; restoring version 1 gives the same page (#407).
