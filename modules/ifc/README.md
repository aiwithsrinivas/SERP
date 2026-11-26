# Module: ifc (Integrated Farming Clusters and LSCs)

Integrated Farming Clusters, the areas they cover, their quarterly action plan, achievements against it, and each
cluster's Livelihood Service Centre with its service log (DATABASE_DESIGN §14.5.1, PORTAL_SCREEN_INVENTORY #9c,
slice 1). The portal (`/d/{district}/ifc/…`) reads and writes only through `portal.ifc_*` functions; schema `ifc` is not
exposed. A separate module from `chc` (see `modules/chc/README.md` for why); both share the screen parts in
`apps/portal/src/components/agri/`.

| | |
|---|---|
| **Manifest** | `manifest.ts`: one sidebar item `ifc.clusters` (group *FPO & agri*, icon `sprout`, permission `ifc.cluster.read`, `helpKey: ifc.clusters`) |
| **Tables** | `ifc.clusters`, `ifc.cluster_areas`, `ifc.plan_lines`, `ifc.achievements`, `ifc.lscs`, `ifc.lsc_services` (migration `20261127200000_chc_ifc_registers.sql`) |
| **Counts, not people** | Households are a **covered count with its as-of date and source** on the cluster, and a households-served count per LSC service (OPEN_DECISIONS #10). There is no `ifc.households` table in slice 1 |
| **Geography** | The cluster's primary mandal drives RLS for the cluster and every row under it (`ifc.tg_inherit_cluster`, `ifc.tg_cluster_cascade`); further mandals and villages are `ifc.cluster_areas` rows (OPEN_DECISIONS #73) |
| **Trust** | reported → verified through `core.tg_trust_verify_guard` (`ifc.cluster.verify`; never your own last change; edits reset) |
| **Plan vs achievement** | Per plan line: achieved = sum of live achievements (all, and verified only). Per cluster and quarter: the average of achieved ÷ target over the quarter's lines, capped at 100% per line (`ifc.quarter_progress`). Quarters follow the financial year |
| **Staff functions** | `portal.ifc_*` (migration `20261127200100_portal_chc_ifc_rpc.sql`), all security invoker: overview (per quarter), clusters, areas, plan, achievements, LSC, LSC service log, six save / add functions, verify, remove (with a reason), history (`ifc.cluster_history`) |
| **Permissions** | `ifc.cluster.read`, `ifc.cluster.create`, `ifc.cluster.update` (the cluster and all its registers), `ifc.cluster.verify` |
| **Vocabulary** | `packages/db/src/ifc.ts` (`@serp/db/ifc`): phases, activity categories, target units, LSC statuses and services, quarter helpers. Funding sources are text as written in the plan until `proj.programmes` exists (OPEN_DECISIONS #74) |
| **Portal screens** | `apps/portal/src/app/(app)/d/[district]/ifc/`: Overview (quarter picker) · Clusters (filters) · Register a cluster · cluster record (Overview with areas · Action plan · Achievements · LSC · History) · add / edit forms. Forms in `apps/portal/src/components/agri/ifc-forms.tsx` |
| **Tests** | pgTAP `supabase/tests/database/151_ifc.test.sql` and `170_register_links.test.sql` (the FPO link); Vitest `apps/portal/test/agri-forms.test.ts`, `apps/portal/test/register-links.test.ts`; Playwright `apps/portal/e2e/chc-ifc.spec.ts` |
| **Help** | `docs/kb/chc-ifc.{en,te}.md` (`helpKey: ifc.clusters`) |
| **Linked FPO** (Wave 1 links, 27-Nov-2026) | `ifc.clusters.linked_fpo_institution_id` → `inst.institutions` (foreign key, migration `20261127400000_inst_register_links.sql`), checked by `inst.tg_institution_ref` with the link role `ifc_fpo` (configuration; seeded for FPO only, OPEN_DECISIONS #90): same district, live, not dissolved or merged, readable by the user. `portal.ifc_clusters` returns the FPO's name, type, code and status; `portal.ifc_save_cluster` takes the link as its last argument; the form has the Institution Registry picker and the cluster page and list show the FPO |
| **Waiting for other modules** | Anchor Person and IFC CRP assignments are `proj.assignments` rows (OPEN_DECISIONS #72). Projects counted automatically through `proj.links` |
| **Not in slice 1** | household register, the quarterly compliance report and its reminders, IFC CRP field-app entries, Excel import of the SERP annexure (Data Exchange) |
