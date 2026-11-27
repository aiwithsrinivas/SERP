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
