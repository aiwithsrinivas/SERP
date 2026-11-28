# Module: core (`@serp/module-core`)

The district home (ARCHITECTURE §6 row 1). Since PD dashboard slice 1 the home draws the role default dashboard chosen
by permission (`modules/dashboard`); roles without a template keep the honest empty state and no figures (CLAUDE.md
principle 7).

| | |
|---|---|
| **Manifest** | `manifest.ts`: nav `core.dashboard` (`''` = `/d/[district]`, permission `core.district.read`, `home: true`) |
| **RPC** | `portal.my_context()` (profile, assignments, districts and effective permissions for this session) |
| **helpKey** | `portal.dashboard` |

## Settings, designations and delegation (30-Nov-2026)

DATABASE_DESIGN §7.1-§7.3; ADR-11; OPEN_DECISIONS #300-#319. Which setting a role may change is data
(`config.setting_definitions` + `core.delegation_policies`), decided by `authz.can_write_setting` in the database.

| | |
|---|---|
| **Manifest** | nav `core.settings` (`/settings`, `core.setting.read`, Administration, order 90) and `core.delegation` (`/settings/delegation`, `core.delegation.read`, order 95) |
| **Screens** | `/d/[district]/settings` (this district), `/settings/platform` (only when the database says the user may write a platform default), `/settings/key/[key]` (history), `/settings/designations`, `/settings/delegation` |
| **RPC** | `portal.settings_list / settings_save / settings_reset / settings_history`, `designations_list / designation_role_options / designation_confirm`, `delegation_overview / delegation_options / delegation_save / delegation_remove` (migration `20261130500100_portal_settings_rpc.sql`) |
| **Tables** | `config.setting_definitions`, `config.delegable_capabilities`, `config.designations.suggestion_confirmed_by/_at` (migration `20261130500000_config_settings_registry.sql`) |
| **Adding a setting** | seed its `core.settings` platform row and, in the module's migration, its `config.setting_definitions` row (type, range or allowed values, te + en label and help, district override, district permission); delegate `settings.write:<key>` with a `delegation_policies.json` row if a role other than the Super Admin may write the district value |
| **Tests** | pgTAP `290`-`293`; Vitest `apps/portal/test/settings-forms.test.ts`; e2e `apps/portal/e2e/settings.spec.ts` |
| **helpKey** | `core.settings`, `core.delegation` (KB `docs/kb/settings.{en,te}.md`) |

## Platform Control: districts, modules, feature flags, maintenance (Wave 4)

DATABASE_DESIGN §3.5; PLATFORM_CONTROL_INTEGRATIONS_AI §1.1, §1.2, §6; ADR-26; OPEN_DECISIONS #365-#379. The Super Admin's
area under the district shell; module lifecycle and maintenance are data, enforced by the database.

| | |
|---|---|
| **Manifest** | nav `core.platform` (`/platform`, `platform.district.manage`, Administration, order 98); manifest version 0.4.0 declares `core.module.enable` and the `platform.*` codes the screens check |
| **Screens** | `/d/[district]/platform` (overview), `/platform/districts` (collection), `/platform/districts/new` (onboard), `/platform/districts/[code]` (record: status, names, branding, contact, domains, JSON view), `/platform/modules?d=` (per district + registry), `/platform/flags?d=`, `/platform/maintenance?d=`; Settings shows a *Modules* tab for `core.module.enable` holders |
| **Shell effects** | `apps/portal/src/lib/nav.ts` `enabledManifests` / `moduleOfPath`; the proxy forwards the path (`x-serp-path`); `requireDistrict` refuses a disabled module's pages and, during read-only maintenance, every server action (`server/platform.ts` `platformBlock`); `forbidden.tsx` explains; `MaintenanceBanner` in the district layout |
| **RPC** | `portal.platform_overview / platform_districts / platform_district / platform_district_save / platform_district_status / platform_domain_save / platform_onboard_options / platform_onboard / platform_modules / district_modules / district_module_set / module_states / platform_flags / platform_flag_set / platform_flag_reset / feature_enabled / maintenance_status / platform_maintenance / platform_maintenance_set / platform_maintenance_clear` (migration `20261201200100_portal_platform_rpc.sql`; catalogue `packages/db/src/platform.ts`) |
| **Tables and helpers** | `core.feature_flags`; `core.districts` status / onboarding columns and guard; `core.district_modules` lifecycle guard; `core.module_status`, `authz.module_writable` (restrictive policies on `mkt.*`, `chc.*`), `core.maintenance_mode`, `authz.maintenance_blocks_writes`, `core.feature_enabled` (migration `20261201200000_core_platform_control.sql`) |
| **Adding a flag** | insert its global row (key, module, name and description te + en, default, `district_override`, reason) insert-if-missing in the owning module's migration; read it with `featureEnabled(be, key, district)` (`apps/portal/src/server/platform.ts`) |
| **Guarding a module's tables** | add `<table>_module_ins` / `<table>_module_upd` restrictive policies with `authz.module_writable('<module>', district_id)` in the module's migration (OPEN_DECISIONS #370; pgTAP 332 is the template) |
| **Tests** | pgTAP `330`-`334`; Vitest `apps/portal/test/platform-forms.test.ts`, `manifests-nav.test.ts` (nav filtering); e2e `apps/portal/e2e/platform.spec.ts`, `apps/public-web/e2e/planned-districts.spec.ts` |
| **helpKey** | `core.platform` (KB `docs/kb/platform-control.{en,te}.md`) |
