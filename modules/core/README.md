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

## Audit log and recycle bin (1-Dec-2026)

DATABASE_DESIGN §11.1-§11.2; PLATFORM_CONTROL_INTEGRATIONS_AI §1.1 (safety nets); OPEN_DECISIONS #380-#394. Who reads which
event is `audit.reader_mode` in the database; who sees and restores which deleted row is each table's own RLS and guards,
plus `core.recycle.restore`, the delegated `recycle_bin.restore` and the registry's restore permission.

| | |
|---|---|
| **Manifest** | nav `core.audit` (`/audit`, `audit.event.read`, Administration, order 96) and `core.recycle_bin` (`/recycle-bin`, `core.recycle.restore`, order 97) |
| **Screens** | `/d/[district]/audit` (filters, cards by IST day with the field-level diff, keyset paging, *Export CSV*), `/audit/[id]` (event detail, link back to the record), `/audit/export` (GET, CSV), `/d/[district]/recycle-bin` (type chips, cards, *Restore*, Super Admin *Delete permanently* with a typed code); product page *Delete* (draft / withdrawn) |
| **RPC** | `portal.audit_scope / audit_events / audit_event / audit_export / audit_entity_types` (migration `20261201300000_audit_explorer.sql`); `portal.recycle_scope / recycle_tables / recycle_items / recycle_counts / recycle_restore / recycle_purge`, `portal.product_delete` (migration `20261201300100_core_recycle_bin.sql`); catalogue `packages/db/src/audit.ts` (`@serp/db/audit`) |
| **Tables** | `config.recycle_bin_tables` (registry). `audit.events` unchanged (still no user grant). No `core.recycle_bin` table (#387) |
| **Job** | `core.recycle_purge_due(p_now)`, pg_cron `recycle-bin-purge` daily 02:30 IST (`20261201300200_recycle_schedule.sql`; no-op without pg_cron) |
| **Settings** | `audit.masked_fields` (json), `audit.export.max_rows` (5000), `recycle_bin.retention_days` (30) |
| **Adding a table to the bin** | one `config.recycle_bin_tables` row (table, module, te + en name, restore permission, title / detail columns, purge order) in the module's migration; the trigger checks the table and columns. The table must have the standard columns and soft-delete through `deleted_at`; its own guards then apply to restores. Add a record route to `RECORD_ROUTES` in `apps/portal/src/lib/audit-view.ts` if it has a page |
| **Tests** | pgTAP `340`-`344`; Vitest `apps/portal/test/audit-view.test.ts` (diff, CSV escaping, cursor, filters, links, error keys) and `manifests-nav.test.ts`; e2e `apps/portal/e2e/audit.spec.ts` |
| **helpKey** | `core.audit`, `core.recycle_bin` (KB `docs/kb/audit-and-recycle-bin.{en,te}.md`) |
