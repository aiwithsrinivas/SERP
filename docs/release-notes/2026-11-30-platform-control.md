# Release note: Platform Control (districts, modules, feature flags, maintenance)

- **Date:** 30-Nov-2026 (Wave 4)
- **Environment:** local only (PGlite stand-in, ADR-20/22). Not deployed; no remote migration has run. The project owner
  releases it (push → Vercel → `supabase db push`).
- **Hosted steps needed at release:**
  1. Apply `20261201200000_core_platform_control.sql` and `20261201200100_portal_platform_rpc.sql` (expand only: one new
     table `core.feature_flags`, five new columns on `core.districts`, two guard triggers, restrictive insert / update policies
     on 5 `mkt` and 5 `chc` tables, new functions; nothing dropped, renamed or narrowed in the schema).
  2. Re-run the platform catalogue seed (`supabase/seed/00_platform_catalogue.sql`): three new permission codes
     (`platform.district.manage`, `platform.feature_flag.manage`, `platform.maintenance.manage`) on the Super Admin bundle,
     four new `core.settings` platform defaults (`platform.maintenance.mode` = off, the two notice texts, the onboarding
     module list). Insert-if-missing.
  3. No DNS, domain or Vercel change: domain rows are configuration only.
- **Behaviour change to note:** a district's **status** (and onboarding) can now be changed only by the Platform Super
  Admin, always with a reason (before, any holder of `core.district.update`, e.g. the State or District Admin, could change
  it by RLS). Branding and contact keep their old rule (OPEN_DECISIONS #367).

## What is in this release

**For the Platform Super Admin: Administration → Platform control** (`/d/{district}/platform`, ADR-26)
- **Overview**: districts by status, modules, flags on, maintenance.
- **Districts**: every LGD district as a card grouped by status, with domains, modules on / off and maintenance. A district
  record with the LGD code (read-only), **status with a reason** (suspension asks for the district code typed), names,
  default language, branding (accent, tagline) and contact as **form fields** (the stored JSON is shown read-only), and
  **domain rows** marked "configuration only: no DNS or hosting change".
- **Onboard a district**: choose a planned LGD district that is not set up yet, add its Telugu name and language and keep the
  default modules or choose them (dependencies are added). It stays **Planned**: nothing is public until Pilot or Live.
- **Modules**: per district, every module with *Enabled · Disabled (hidden, data kept) · Archived (read-only)*, what it
  needs and what needs it here; archiving asks for the module key typed. Core modules are always on; a module cannot be
  switched off while another needs it (the message names it). The global registry from the manifests (read-only).
- **Feature flags**: global value and a district's own value, always with a reason. Seeded: *Install hint in the field app*
  (on), now read by the field app's Settings page.
- **Maintenance**: off · banner · read-only, for the platform or a district (the stronger applies), with an English and
  Telugu notice.

**For everyone in a district**
- A disabled module disappears from the menu; its pages answer **"Module not enabled in this district"** (HTTP 403).
- A maintenance **banner** on every page; in read-only maintenance every save is refused with a message (the Super Admin
  is exempt).

**For State Admins**: *Settings → Modules* opens the module list of any district; changes are allowed by the seeded
delegation `module.enable` = allow. District Admins see it read-only (`request`) unless the Super Admin adds a district
exception.

## Database

- `core.feature_flags` (+ `core.feature_enabled`); `core.districts.status_reason / status_changed_at / status_changed_by /
  onboarded_at / onboarded_by` + guard `districts_20_platform_guard`; `core.district_modules` guard
  `district_modules_20_guard` (dependencies, core modules); `core.module_status`, `authz.module_writable` (restrictive
  policies on `mkt.lots`, `mkt.lot_producers`, `mkt.buyers`, `mkt.enquiries`, `mkt.lot_matches`, `chc.centres`,
  `chc.equipment`, `chc.rate_cards`, `chc.bookings`, `chc.maintenance`), `core.maintenance_mode`,
  `authz.maintenance_blocks_writes`, `core.district_profile_problem`.
- Settings definitions `platform.maintenance.mode`, `platform.maintenance.message_en / _te`,
  `platform.onboarding.default_modules` (module `platform-control`).
- 20 portal functions (`portal.platform_*`, `district_modules`, `district_module_set`, `module_states`, `feature_enabled`,
  `maintenance_status`), all security invoker. DATABASE_DESIGN §3.5.

## Known limits (OPEN_DECISIONS #365–#379)

- The database refuses writes to a disabled or archived module, and during read-only maintenance, **on the buyer hub and
  CHC tables only** (the pattern); other modules rely on the portal's route and action guard until #370 / #371 are done.
- Flags are boolean (no percentage, role or user targeting, #373). The public site has no flag reader (#374).
- No district delete / archive, view-as-user, system health or global module install (#379). The District Admin's module
  "request" has no approvals inbox yet (#376).

## Tests (results of this branch)

- pgTAP `330_platform_districts` (75), `331_platform_modules` (53), `332_module_archived` (16), `333_feature_flags` (42),
  `334_maintenance` (32): all pass. Updated for the new rules: `010` (core tables), `030` (fixture uses a non-core module),
  `150` / `200` (count permissive policies). Full `pnpm db:test`: 61 files, 4125 tests, 0 failed, `Result: PASS`.
- Vitest: `apps/portal/test/platform-forms.test.ts` and the nav filtering in `manifests-nav.test.ts`; portal suite 19 files, all pass.
- e2e `apps/portal/e2e/platform.spec.ts` (port 3241): 6 / 6 passed (Super Admin onboarding, module off / notice / on, flag
  toggle; District Admin without delegation; axe + screenshots desktop / phone × en / te). `settings.spec.ts`, `shell.spec.ts`,
  `access.spec.ts`: 9 / 10 on the first run (shell Telugu toggle timed out while the machine was loaded: the server took 32 s
  on the locale action); `shell.spec.ts` rerun alone: 4 / 4.
- Public site (port 3242): `planned-districts.spec.ts` and `public-site.spec.ts`: 10 / 11 on the first run (the 404 test timed
  out on a cold `/en` compile); that test rerun alone: passed.
- `pnpm rls-lint`: 0 violations. `pnpm verify`: exit 0.
