# Release note: Project spine slice 1 and the women-entrepreneur pipeline (Wave 2)

- **Date:** 28-Nov-2026
- **Environment:** local only (PGlite stand-in, ADR-20/22). Not deployed; no remote migration has run. The project owner
  releases it after the Wave 2 merge (push → Vercel → `supabase db push` with the three new migrations and the regenerated
  seed).
- **Hosted step needed at release:** apply `20261128100000_proj_spine.sql`, `20261128100100_proj_templates.sql` and
  `20261128100200_portal_projects_rpc.sql`, then the regenerated `supabase/seed/00_platform_catalogue.sql` (module
  `projects`, 8 permission codes, role bundles). No exposed-schema change: `proj` stays unexposed; the functions are in the
  already exposed `portal` schema. The spine migration also adds `proj_*` link roles to the seeded institution types (only
  where a type has none yet).

## What is in this release

**For DRDA staff (what it means)**
- **Projects** (menu *Overview*): every project of the district on one tracking page. A project is created from a
  **project type** that brings its stages, legs, milestones with planned days and its document checklist; the project keeps
  that version. The record has Overview (details, milestone tracker planned against actual, legs, document checklist),
  Units, Milestones (planned, actual, days late, delay reason), Timeline, Team (owner, updaters, reviewers, watchers with
  dates) and Links (places, institutions, IFC clusters, CHCs, fund lines).
- **Stages move only by recorded updates**: the next stage only (no skipping), on hold or dropped with a reason, back with a
  reason; a milestone reached after its planned date needs a delay reason. Updates by APMs, District Coordinators, IFC
  Anchors and CRPs **wait for review**; the PD, a DPM or a Module Admin accepts or returns them in **Updates to review**
  (menu *Approvals*). Nobody reviews their own update.
- **Entrepreneurs** (menu *Livelihoods*): the women-entrepreneur pipeline in SERP's stages (Identified → Credit sanctioned →
  Grounded): units reached (cumulative, as SERP counts) and at each stage now, farm / non-farm and new / existing, by mandal
  and sector, and the list by code. **Add an entrepreneur** records her SHG (from the Institution Registry), place, sector,
  activity and amounts; **there is no name, phone, Aadhaar or bank field**.
- Counts come from the units recorded here. Nothing is pre-filled: a district starts with no projects.
- KB article: `docs/kb/projects.{en,te}.md` (`helpKey: projects.register`, `entrepreneurs.pipeline`).

**For administrators**
- New permission codes `proj.project.read/create/update`, `proj.unit.read/create/update`, `proj.event.create/review` in the
  role bundles (ROLE_PERMISSION_MATRIX §3 "Projects and the women-entrepreneur pipeline"): DPM and Module Admin all eight;
  PD read + review; APM and District Coordinator read, add and change units, record updates; IFC Anchor read and record;
  CRP read, add and change units, record; District Admin and State Admin read. New module `projects` in `core.modules`.
- Configuration seeded by migration (Super Admin owns it afterwards): the ten canonical statuses, four delay reasons, and two
  published state templates: **Women entrepreneurs pipeline** (`ent.women_entrepreneurs` v1; stages and definitions from
  SCHEME_CATALOGUE §2, sectors from §3; no SLA days because SERP states none, OPEN_DECISIONS #101) and **Facility or asset
  project** (`generic.facility_project` v1; the default stages of DISTRICT_PROJECTS_AND_SERVICES §2.2, the document
  checklist of CORE_FOUNDATION §14.8 and the example SLA offsets of CORE_FOUNDATION §5, labelled as examples). There is no
  template editor screen yet; a change is a new version published by the Super Admin.

**For developers**
- Migrations: `20261128100000_proj_spine.sql` (10 tables: configuration `canonical_statuses`, `delay_reasons`,
  `project_types`; district tables `projects`, `legs`, `units`, `events`, `milestones`, `assignments`, `links` with the
  standard columns, RLS select/insert/update through `authz.can` / `authz.can_reach`, no delete policy or grant, geo_path,
  guard, housekeeping and audit triggers, `COMMENT ON` everything; the template validator, the transition rule, the event
  guard and apply triggers, code generation, `proj.unit_achievement_values`), `20261128100100_proj_templates.sql` (the two
  templates), `20261128100200_portal_projects_rpc.sql` (20 security-invoker `portal.proj_*` functions).
- Design: DATABASE_DESIGN §14.1.2 (written before the migration). `proj.programmes` and `proj.aggregate_reports` are
  unchanged; no other module's table or function is altered (the only cross-module change is configuration data:
  `inst.institution_types.link_roles` gets `proj_*` roles, OPEN_DECISIONS #105).
- System writes (legs and milestones from a template, the read model from an accepted event, a moved parent's children) are
  recognised by `pg_trigger_depth() > 1`; a signed-in user cannot write those columns.
- `packages/db/src/projects.ts` (`@serp/db/projects`, client-safe): RPC catalogue, Zod schemas, template helpers
  (`stageOptions` mirrors `proj.check_transition`).
- Portal: `apps/portal/src/app/(app)/d/[district]/projects/**`, `…/entrepreneurs/**`, `src/components/projects/*`,
  `src/lib/projects-{forms,view}.ts`, `src/server/projects*.ts`, `src/app/actions/projects.ts`; new CSS classes are
  prefixed `proj-`; icons `folder` and `briefcase`.
- `proj.unit_achievement_values(district)` is ready for the dashboard but **not wired** into the tiles (OPEN_DECISIONS
  #104; another Wave 2 slice changes programmes and targets).

## Tests (actual results, this worktree, 28-Nov-2026)

- `pnpm db:test` (PGlite): **22 files, 1809 tests, all pass** (new: `180_projects` 138, `181_project_events` 122).
- `pnpm rls-lint`: PASS (0 violations; `proj.project_types` registered as district configuration). `pnpm db:seed:check`, `pnpm db:types:check`: up to date.
- Typecheck of every workspace package, ESLint + literal scan, Vitest (portal 147 incl. `projects-forms` 25 and `manifests-nav` 17; public-web 26; packages and tools all pass), `next build` of both apps, `pnpm bundle-scan` and the public JS budget: PASS. `turbo` itself could not start on this machine (Windows Application Control blocks `turbo.exe`), so `pnpm verify` was run step by step with `pnpm -r`.
- Playwright `e2e/projects.spec.ts` alone: **6 passed** (2 flows + axe and screenshots on 22 screens × desktop / phone × en / te; 88 screenshots). The first run of the file failed once in the Telugu desktop loop with a transient `Unexpected end of JSON input` before any screen loaded; the rerun passed.
- Existing portal suite: see the slice report (the full run on a loaded machine had timeouts; failing files were rerun alone).

## Known gaps (next slices)

- Documents (upload, verification, milestone gating), funding sources and fund events, visits, tasks and reminders, due
  diligence, programme targets and dashboard tiles from units, kanban board and map, the step-by-step wizard, partner logins
  and assignment-based access, SERP central view, template editor, Data Exchange import of entrepreneurs.
- `chc.equipment.unit_id` still has no foreign key to `proj.units` (OPEN_DECISIONS #111).
- Telugu strings and the Telugu KB are a working translation pending native-speaker review.
