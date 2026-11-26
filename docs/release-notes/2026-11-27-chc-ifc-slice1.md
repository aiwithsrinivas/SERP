# Release note: Custom Hiring Centres and Integrated Farming Clusters, slice 1 (0.5.0)

- **Date:** 27-Nov-2026
- **Environment:** local only (PGlite stand-in, ADR-20/22). Not deployed; no remote migration has run. The project owner
  releases it (push → Vercel → `supabase db push` with the two new migrations and the regenerated seed).
- **Hosted step needed at release:** apply `20261127200000_chc_ifc_registers.sql` and
  `20261127200100_portal_chc_ifc_rpc.sql`, then the regenerated `supabase/seed/00_platform_catalogue.sql` (2 modules,
  8 permission codes, role bundles). No exposed-schema change: `chc` and `ifc` stay unexposed; the functions are in
  the already exposed `portal` schema.

## What is in this release

**For DRDA staff (what it means)**
- Two new entries in the district workspace under *FPO & agri*: **CHCs** (shown with `chc.centre.read`) and **IFCs**
  (shown with `ifc.cluster.read`).
- **CHCs:** an overview (centres, equipment working and not working with the reasons, hires and revenue this month and
  this financial year, centres per mandal), a filtered list, and a record page per centre: Overview · Equipment · Rate
  card · Hire log · Maintenance · History, with add and edit forms. Money is shown in ₹ with Indian grouping; units
  (hour, acre, day, trip; days) are always written out. A hire can be priced from the rate in force.
- **IFCs:** an overview with a quarter picker (clusters by phase and mandal, households covered against target as
  counts, LSCs by status, plan vs achievement per cluster for all and for verified entries), a filtered list, and a
  record page per cluster: Overview (with the areas covered) · Action plan (activity × month grid) · Achievements (each
  with its source) · LSC (status, services, location and the service log) · History.
- **Reported → verified:** every entry is *Reported* when saved and *Verified* when someone else with the verify right
  checks it. You cannot verify your own entry; any later edit makes it *Reported* again. A wrong entry is removed with a
  reason that stays in the history.
- **Counts, not people:** no household or member records; a hire keeps only the hirer's name and village (optional), never
  a phone number.
- Who runs a centre and a cluster's FPO show **Not linked yet** until the Institution Registry is merged.
- KB article: `docs/kb/chc-ifc.{en,te}.md` (`helpKey: chc.centres`, `ifc.clusters`).

**For administrators**
- New permission codes `chc.centre.read/create/update/verify` and `ifc.cluster.read/create/update/verify` in the role
  bundles (ROLE_PERMISSION_MATRIX §3 "Custom Hiring Centres and IFCs"): DPM and Module Admin all four; PD read + verify;
  APM read + update + verify (own mandal); District Coordinator read + update; IFC Anchor read + create + update (own
  geography); District Admin, State Admin and CRP read. New modules `chc` and `ifc` in `core.modules`.
- Registers start empty on the real database. Nothing is seeded except configuration.

**For developers**
- Migrations: `20261127200000_chc_ifc_registers.sql` (schemas `chc` and `ifc`, 11 tables with the standard columns,
  RLS select/insert/update through `authz.can`, no delete policy, geo_path + trust + housekeeping + audit triggers,
  comments; the shared trust guard `core.tg_trust_verify_guard`; inherit and cascade triggers that keep child rows in
  their centre's or cluster's geography) and `20261127200100_portal_chc_ifc_rpc.sql` (14 `portal.chc_*` and 16
  `portal.ifc_*` functions, all security invoker, `authenticated` only; security-definer history readers
  `chc.centre_history` / `ifc.cluster_history`). DATABASE_DESIGN §14.4.1, §14.5.1.
- `@serp/db`: client-safe subpaths `@serp/db/chc` and `@serp/db/ifc` (vocabulary, `chcRpc` / `ifcRpc` merged into
  `portalRpc`, Zod result schemas, quarter helpers); types regenerated.
- New module packages `@serp/module-chc` and `@serp/module-ifc` (icons `tractor` and `sprout` added to the SDK and the
  portal icon set).
- `apps/portal`: routes `src/app/(app)/d/[district]/chc/**` and `ifc/**`, actions `src/app/actions/{chc,ifc}.ts`, the village lookup for the place pickers as a GET route handler `src/app/(app)/d/[district]/places/route.ts` (not a server action, so a slow lookup never queues with a save; geo RLS decides),
  data access `src/server/{chc,ifc,agri-places}.ts`, components `src/components/agri/*`, Zod `src/lib/agri-forms.ts`, view
  rules `src/lib/agri-view.ts`, CSS for KPI tiles and meters in `globals.css`.
- `tools/rls-lint`: `chc` and `ifc` added to the linted schemas.

## Results (this machine)

- `pnpm verify`: exit 0 (typecheck 17/17; lint + literal scan PASS; 218 unit tests in 11 packages, portal 48 of them; seed and
  types check ok; pgTAP Files=16, Tests=995, Passed=995, of which `150_chc` 114 and `151_ifc` 80; rls-lint 0 violations over 35
  tables incl. 11 new; both builds; bundle-scan PASS; public-web JS budget PASS).
- Portal e2e (`E2E_PORTAL_PORT=3121 E2E_PUBLIC_PORT=3122`, `apps/portal` `pnpm e2e`): 36 passed (7 new in
  `e2e/chc-ifc.spec.ts`: CHC registers + verify + reset, APM / District Admin / other-district scope, IFC plan +
  achievements + LSC, and axe on 27 screens × desktop/phone × en/te). The public-web e2e was not rerun (no public-web change).
- Screenshots: `.local/portal-shots/chc-ifc/` (27 screens × desktop/phone × en/te = 108 files, local only).

## Not verified / not built (next)

- **Next (after merge):** foreign keys and an institution picker for `chc.centres.managed_by_institution_id` and
  `ifc.clusters.linked_fpo_institution_id` (→ `inst.institutions`) and `chc.equipment.unit_id` (→ `proj.units`)
  (OPEN_DECISIONS #70); Anchor Person / IFC CRP / CHC manager assignments as `proj.assignments` and the IFC Anchor
  dashboard (#72); Excel import of the SERP CHC report and the IFC annexure through the Data Exchange framework (#72).
- **Next (CHC):** availability slots, public booking requests (OTP, rate limit, retention, DPDP review, #77), the
  cashbook, photos of implements, follow-up tasks for implements not working, a "this season" figure (#75).
- **Next (IFC):** household register (only after the DPDP review, #10), the quarterly compliance report with reminders,
  IFC CRP entries from the field app, projects counted automatically through `proj.links`, read access for APMs of
  further mandals (#73), funding sources as programmes (#74).
- The Supabase transport of the new functions is not verified against a running Supabase (as for every portal RPC,
  ADR-22).
- Storybook stories and OpenAPI annotations: not started for the portal (existing gap).
- Telugu text of the new screens and the KB article is a working translation, flagged for native-speaker review.
- New open decisions: #70–#77.
