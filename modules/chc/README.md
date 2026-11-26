# Module: chc (Custom Hiring Centres)

Centres that hire out farm machinery, and the registers staff keep for them: equipment, rate card, hire log and
maintenance (DATABASE_DESIGN §14.4.1, PORTAL_SCREEN_INVENTORY #9c, slice 1). The portal (`apps/portal`,
`/d/{district}/chc/…`) reads and writes only through `portal.chc_*` functions; the schema `chc` is not exposed.

**Why a module of its own (not one combined "agri services" module):** CHC and IFC have separate schemas (ADR-18),
separate permission families and separate `core.modules` rows, so a district can run one without the other and each can
be enabled, versioned and retired on its own. Shared screen parts live in `apps/portal/src/components/agri/` and
`apps/portal/src/lib/agri-*.ts`; shared messages (trust, verify, history, errors) under the `chc.shared`,
`chc.validation` and `chc.errors` keys.

| | |
|---|---|
| **Manifest** | `manifest.ts`: one sidebar item `chc.centres` (group *FPO & agri*, icon `tractor`, permission `chc.centre.read`, `helpKey: chc.centres`) |
| **Tables** | `chc.centres`, `chc.equipment`, `chc.rate_cards`, `chc.bookings` (staff-entered hire log), `chc.maintenance` (migration `20261127200000_chc_ifc_registers.sql`) |
| **Trust** | reported → verified through `core.tg_trust_verify_guard` (verify needs `chc.centre.verify`, never your own last change; any edit puts the row back to reported). Child rows inherit district and geography from their centre (`chc.tg_inherit_centre`, `chc.tg_centre_cascade`) |
| **Staff functions** | `portal.chc_*` (migration `20261127200100_portal_chc_ifc_rpc.sql`), all security invoker: overview, centres, equipment, rates, hires, maintenance, five save functions, verify, remove (with a reason), history (from the audit log via `chc.centre_history`) |
| **Permissions** | `chc.centre.read`, `chc.centre.create`, `chc.centre.update` (the centre and all its registers), `chc.centre.verify` (ROLE_PERMISSION_MATRIX §3 "Custom Hiring Centres and IFCs") |
| **Vocabulary** | `packages/db/src/chc.ts` (`@serp/db/chc`, client-safe): centre statuses, managed-by kinds, equipment types, conditions, not-working reasons, charge units (hour · acre · day · trip). Platform vocabulary until the category registry (OPEN_DECISIONS #71) |
| **Portal screens** | `apps/portal/src/app/(app)/d/[district]/chc/`: Overview · Centres (filters) · Register a centre · centre record (Overview · Equipment · Rate card · Hire log · Maintenance · History) · add / edit forms per register. Forms in `apps/portal/src/components/agri/chc-forms.tsx`, validation in `apps/portal/src/lib/agri-forms.ts` (Zod) |
| **Personal data** | Hire log: the hirer's name and LGD village only (optional), `data_class = restricted`, name redacted in `audit.events`. No phone, Aadhaar or bank number anywhere |
| **Tests** | pgTAP `supabase/tests/database/150_chc.test.sql` (structure, RLS matrix role × district × action, APM scope, trust guard, rates, hires, removal, history, cascade); Vitest `apps/portal/test/agri-forms.test.ts`, `apps/portal/test/manifests-nav.test.ts`; Playwright `apps/portal/e2e/chc-ifc.spec.ts` (+ axe, desktop + phone, te + en) |
| **Help** | `docs/kb/chc-ifc.{en,te}.md` (`helpKey: chc.centres`) |
| **Waiting for other modules** | `chc.centres.managed_by_institution_id` → `inst.institutions` and `chc.equipment.unit_id` → `proj.units`: nullable uuids **without a foreign key** until those modules are merged (OPEN_DECISIONS #70); the portal shows "Not linked yet" |
| **Not in slice 1** | availability slots, public booking requests (OTP, retention), the cashbook, photos of implements, follow-up tasks for implements not working, Excel import (Data Exchange), seasons in the overview (OPEN_DECISIONS #75) |
