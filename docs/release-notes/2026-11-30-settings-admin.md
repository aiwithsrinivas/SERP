# Release note: Settings, designations and delegation screens

- **Date:** 30-Nov-2026
- **Environment:** local only (PGlite stand-in, ADR-20/22). Not deployed; no remote migration has run. The project owner
  releases it (push → Vercel → `supabase db push`).
- **Hosted steps needed at release:**
  1. Apply `20261130500000_config_settings_registry.sql` and `20261130500100_portal_settings_rpc.sql` (expand only: two new
     `config` tables, two new columns on `config.designations`, a validation trigger on `core.settings`, a replaced
     `authz.can_write_setting` with the same signature, a widened designations update policy; no drop).
  2. Re-run the platform catalogue seed (`supabase/seed/00_platform_catalogue.sql`): three new permission codes, the State
     Admin / PD / District Admin bundles, four `settings.write:*` delegation rows (insert-if-missing).

## What is in this release

**For District Admins, PDs and State Admins: Administration → Settings**
- Every setting of the district, grouped by module, with the value **in force**, whether it is the **district's own value**
  or the **platform default**, and **who may change it** ("Set by Super Admin" where nobody else may).
- A **typed editor** drawn from the setting's definition: On / Off, a list of allowed values, a number with its range, an
  https address or a phone number. Invalid values are refused before saving, and again by the database.
- **Reset to default** removes the district's own value. **Changes** shows the history (who, when, old → new) from the
  audit trail.
- Delegated by default: the **incomplete-record threshold** (District Admin, State Admin) and **where a lot is shown to
  buyers** (PD, District Admin; the matrix's `mkt.cfg`). Everything else stays with the Super Admin until delegated.

**For the Platform Super Admin**
- **Platform defaults** tab: the value every district uses. Some values are shown but never edited from a screen
  (`demo.data.present`, the sign-in back-off, the LGD snapshot).
- **Designations**: the 31 DRDA designations with their suggested role template; **Confirm** or change it (or "no portal
  role"); who confirmed and when is recorded (OPEN_DECISIONS #209). A State Admin may do it once `designation.confirm` is
  delegated.
- **Delegation** (also read-only for State and District Admins): a matrix of capability × role for the district and the
  rows behind it; add a row for all districts or a district exception, change its effect, remove it, always with a reason.
  The helpline / grievance link (#56) can now be delegated here without code.

**Rules (no role names in code)**
- A district value needs the definition's permission (`core.setting.update` for the seeded keys) in that district **and**
  an allow for `settings.write:<key>` in `core.delegation_policies`; platform defaults need the Super Admin; platform-wide
  settings take no district value. Checked in `authz.can_write_setting` (RLS) and `portal.settings_save`.
- Every change of a setting, a definition, a designation or a delegation row is in `audit.events`.

## Database

- `config.setting_definitions`, `config.delegable_capabilities`, `config.designations.suggestion_confirmed_by/_at`;
  `core.setting_value_problem` + trigger `settings_20_validate`; `authz.can_write_setting` (replaced),
  `authz.can_confirm_designations`, trigger `designations_30_guard`.
- Portal functions: `settings_list`, `settings_save`, `settings_reset`, `settings_history`, `designations_list`,
  `designation_role_options`, `designation_confirm`, `delegation_overview`, `delegation_options`, `delegation_save`,
  `delegation_remove`. DATABASE_DESIGN §7.1-§7.3.
- Permissions: `core.setting.read`, `core.setting.update`, `config.designation.manage`.

## Tests (results of this branch)

- pgTAP `290_settings_registry` (54), `291_settings_write` (80), `292_designation_confirm` (30), `293_delegation_screen` (42):
  all pass; full `pnpm db:test`: 35 files, 2736 tests, 0 failed. `203_mkt_public` now writes its "finer level reads as district" row with the validation trigger off and also checks that the trigger refuses it. `pnpm verify` exits 0 (typecheck, lint, test, seed check, types check, db:test, rls-lint 0 violations, build, bundle scan, budget).
- Vitest: `apps/portal/test/settings-forms.test.ts` (typed editor rules, forms, view helpers, effective delegation) and the
  updated `manifests-nav.test.ts`; portal suite 235 / 235.
- e2e (`apps/portal/e2e/settings.spec.ts`, with `access.spec.ts` and `shell.spec.ts`, port 3261): 10 / 10 passed. District
  Admin: range validation, save, district value shown, platform-wide setting has no editor and a tampered form is refused
  by the database, Platform defaults 403, reset to default, history, designations and delegation read-only. Super Admin:
  platform default changed and restored, district value set and reset, a designation confirmed, a delegation exception
  added (reason required) and removed. axe (WCAG 2.1 AA, serious / critical) on every screen.

## Not yet

District-less `/platform/...` area; editing delegation limits and validity windows; a JSON editor for structured settings;
approvals for `request` rows; a designation on staff profiles (next step with the invitation screen); the definition of
`field.sync.stale_hours` (added at merge with the field module, OPEN_DECISIONS #316).
