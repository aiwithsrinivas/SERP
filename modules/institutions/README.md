# Module: institutions (Institution Registry)

Every community institution of a district (ZS, MS, CLF, VO, SHG, FPO, FPG) as one record with a configurable type,
time-bound federation links, registrations and type-specific **counts** (DATABASE_DESIGN §4, §4.5;
PORTAL_SCREEN_INVENTORY #4–9). Slice 1 is the pilot depth of OPEN_DECISIONS #10: SHG-level records and counts, **no
person records**.

| | |
|---|---|
| **Manifest** | `manifest.ts`: one sidebar item `institutions.registry` (group *Institutions*, permission `inst.institution.read`, phone tab priority 40, `helpKey: institutions.registry`). The per-type lists inside the section come from configuration, not from the manifest |
| **Tables** | `inst.institution_types` (configuration, seeded: zs, ms, clf, vo, shg, fpo, fpg), `inst.institutions`, `inst.institution_links`, `inst.registrations`, `inst.shg_details`, `inst.fpo_details` (migration `20261127100100_inst_registry.sql`) |
| **Rules in the database** | Type hierarchy and same district for links (rejected), geography mismatch (flagged), place level per type, dates not in the future, one current federation per institution, official code unique per district and type, computed profile completeness, trust ladder reported → verified (`inst.institution.verify`, never one's own last change; a change sends it back) |
| **Staff functions** | `portal.inst_*` (migration `20261127100300_portal_institutions_rpc.sql`), all security invoker: types, overview, list, get, links, registrations, parent options, history, save, save registration, verify; and `inst_link_options` (migration `20261127400100_portal_register_links_rpc.sql`) |
| **Import target** | `inst.exchange_stage`, `inst.exchange_commit`, `inst.exchange_rollback` and one template per type (migration `20261127100200_inst_exchange.sql`), used by the Data Exchange Centre (`modules/exchange`) |
| **Permissions** | `inst.institution.read/create/update/verify` (ROLE_PERMISSION_MATRIX §3) |
| **Links from other registers** (Wave 1 links) | `inst.institution_types.link_roles` says where a type may be linked (`chc_manager`: FPO, VO, MS; `ifc_fpo`: FPO; OPEN_DECISIONS #90). `inst.tg_institution_ref(column, role)` guards `chc.centres.managed_by_institution_id` and `ifc.clusters.linked_fpo_institution_id` (same district, live, a type with the role, not dissolved / merged, readable by the user). `portal.inst_link_options(code, role, search, limit)` is the picker (security invoker; at most 100). Migrations `20261127400000_inst_register_links.sql`, `20261127400100_portal_register_links_rpc.sql` |
| **Dashboard counts** | `inst.institution_types.count_indicator_code` / `members_indicator_code` map a type to the indicator that counts it (zs, ms, clf, vo, shg) or sums its members (shg → `cbo.member_count`), read by `proj.register_indicator_values` (see `modules/dashboard`) |
| **Settings** | `core.settings inst.completeness.low_threshold` (70) |
| **Portal screens** | `apps/portal/src/app/(app)/d/[district]/institutions/`: Overview (pyramid, producer organisations, record health, by mandal) · one list per type (filters: mandal, status, completeness, verification, search; paging) · Add (type choice, then the form with cascading geography and valid parents) · record page (Overview · Profile · Registrations · Federation · History) · Edit. Components in `apps/portal/src/components/institutions/`, Zod in `apps/portal/src/lib/institutions-forms.ts`, view rules in `apps/portal/src/lib/institutions-view.ts`, data access in `apps/portal/src/server/institutions.ts` |
| **Vocabulary** | `packages/db/src/institutions.ts` (client-safe subpath `@serp/db/institutions`): statuses, trust levels, legal forms, compliance, registration-type labels, completeness rules, record tabs, Zod result schemas |
| **Tests** | pgTAP `supabase/tests/database/140_inst_registry.test.sql` (structure, RLS matrix role × district × action, rules, trust ladder, lists, history); Vitest `apps/portal/test/institutions-forms.test.ts`; Playwright `apps/portal/e2e/institutions.spec.ts` (+ axe, desktop/phone, te/en) |
| **Help** | `docs/kb/institution-registry.{en,te}.md` (`helpKey: institutions.registry`) |
| **Not in slice 1** | persons and memberships (after the DPDP review), office bearers, documents and uploads, bank details (never account numbers), meetings, schemes and reports tabs, public FPO/MS/ZS profiles, list export, type editor screen, Storybook stories (OPEN_DECISIONS #69) |
