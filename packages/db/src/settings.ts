import { z } from 'zod';
import { isoDateTime, isoDate, opt, optNum, text, uuid } from './agri-common';

/**
 * Settings, designations and delegation screens (migration 20261130500100_portal_settings_rpc.sql; DATABASE_DESIGN §7.1-§7.3).
 * Catalogue entries for the portal.* functions and their Zod result schemas. Client-safe (zod only). Which setting a role
 * may write is never decided here: every row carries the database's answer (authz.can_write_setting).
 */
export const settingsRpc = {
  settings_list: { returns: 'rows', args: ['p_district_code'], service: false },
  settings_save: { returns: 'scalar', args: ['p_district_code', 'p_key', 'p_scope', 'p_value', 'p_row_version'], service: false },
  settings_reset: { returns: 'scalar', args: ['p_district_code', 'p_key', 'p_row_version'], service: false },
  settings_history: { returns: 'rows', args: ['p_district_code', 'p_key'], service: false },
  designations_list: { returns: 'rows', args: [], service: false },
  designation_role_options: { returns: 'rows', args: [], service: false },
  designation_confirm: { returns: 'scalar', args: ['p_code', 'p_role_key', 'p_row_version'], service: false },
  delegation_overview: { returns: 'rows', args: ['p_district_code'], service: false },
  delegation_options: { returns: 'rows', args: [], service: false },
  delegation_save: {
    returns: 'scalar',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_capability', 'p_role_id', 'p_scope', 'p_effect', 'p_reason'],
    service: false,
  },
  delegation_remove: { returns: 'scalar', args: ['p_district_code', 'p_id', 'p_row_version', 'p_reason'], service: false },
} as const;

/** Value types of config.setting_definitions.value_type (the typed editor draws one input per type). */
export const SETTING_TYPES = ['boolean', 'integer', 'number', 'text', 'enum', 'url', 'phone', 'json'] as const;
export type SettingType = (typeof SETTING_TYPES)[number];
export const SETTING_SCOPES = ['district', 'platform'] as const;
export type SettingScope = (typeof SETTING_SCOPES)[number];

/** A JSON value as stored in core.settings.value (jsonb). */
export type SettingValue = null | boolean | number | string | SettingValue[] | { [key: string]: SettingValue };
const jsonValue = z.unknown().transform((v) => (v === undefined ? null : (v as SettingValue)));
const int = z.union([z.number(), z.string()]).transform((v) => Number(v));
const optInt = opt(int);
const bool = z.boolean().nullable().optional().transform((v) => v === true);

const roleRef = z.object({ key: z.string(), name_en: z.string(), name_te: text, level: z.number().int() });

export const settingRowSchema = z.object({
  key: z.string(),
  module_key: z.string(),
  module_name_en: text,
  defined: bool,
  value_type: z.enum(SETTING_TYPES),
  allowed_values: opt(z.array(z.union([z.string(), z.number(), z.boolean()]))),
  min_value: optNum,
  max_value: optNum,
  max_length: optInt,
  nullable: bool,
  unit_en: text,
  unit_te: text,
  label_en: z.string(),
  label_te: text,
  help_en: text,
  help_te: text,
  district_override: bool,
  editable: bool,
  sort_order: int,
  district_permission: text,
  platform_value: jsonValue,
  platform_row_version: optInt,
  platform_updated_at: opt(isoDateTime),
  platform_updated_by: text,
  district_value: jsonValue,
  district_overridden: bool,
  district_row_version: optInt,
  district_updated_at: opt(isoDateTime),
  district_updated_by: text,
  effective_value: jsonValue,
  can_write_platform: bool,
  can_write_district: bool,
  delegated_roles: opt(z.array(roleRef)).transform((v) => v ?? []),
});
export type SettingRow = z.infer<typeof settingRowSchema>;

/** What the typed editor needs to know about a setting (a subset of the row; also used by the Vitest tests). */
export type SettingDefinition = Pick<SettingRow, 'key' | 'value_type' | 'allowed_values' | 'min_value' | 'max_value' | 'max_length' | 'nullable'>;

export const SETTING_HISTORY_EVENTS = ['set', 'changed', 'reset'] as const;
export const settingHistorySchema = z.object({
  at: isoDateTime,
  scope: z.enum(SETTING_SCOPES),
  event: z.enum(SETTING_HISTORY_EVENTS),
  before_value: jsonValue,
  after_value: jsonValue,
  actor_name: text,
});
export type SettingHistoryRow = z.infer<typeof settingHistorySchema>;

export const DESIGNATION_OFFICES = ['leadership', 'velugu_hq', 'drda_office', 'field'] as const;
export const DESIGNATION_LEVELS = ['district', 'cluster', 'mandal', 'village'] as const;
export const SUGGESTION_STATUSES = ['to_confirm', 'confirmed'] as const;

export const designationRowSchema = z.object({
  code: z.string(),
  name_en: z.string(),
  name_te: text,
  short_en: text,
  office: z.enum(DESIGNATION_OFFICES),
  work_level: z.enum(DESIGNATION_LEVELS),
  description_en: text,
  suggested_role_key: text,
  role_name_en: text,
  role_name_te: text,
  suggestion_status: z.enum(SUGGESTION_STATUSES),
  confirmed_at: opt(isoDateTime),
  confirmed_by: text,
  row_version: int,
  sort_order: int,
  can_confirm: bool,
});
export type DesignationRow = z.infer<typeof designationRowSchema>;

export const roleOptionSchema = z.object({ key: z.string(), name_en: z.string(), name_te: text, level: int });
export type RoleOption = z.infer<typeof roleOptionSchema>;

export const DELEGATION_EFFECTS = ['allow', 'request', 'deny'] as const;
export type DelegationEffect = (typeof DELEGATION_EFFECTS)[number];
export const DELEGATION_SCOPES = ['all', 'district'] as const;
export type DelegationScope = (typeof DELEGATION_SCOPES)[number];

export const delegationRowSchema = z.object({
  id: uuid,
  capability: z.string(),
  capability_name_en: text,
  capability_name_te: text,
  capability_kind: z.enum(['capability', 'setting', 'unknown']),
  module_key: text,
  grantee_role_id: uuid,
  role_key: z.string(),
  role_name_en: z.string(),
  role_name_te: text,
  role_level: int,
  scope: z.enum(DELEGATION_SCOPES),
  effect: z.enum(DELEGATION_EFFECTS),
  limits: z.record(z.string(), z.unknown()).nullable().optional().transform((v) => v ?? {}),
  valid_from: opt(isoDate),
  valid_to: opt(isoDate),
  in_force: bool,
  overridden: bool,
  reason: text,
  updated_at: isoDateTime,
  row_version: int,
  can_manage: bool,
});
export type DelegationRow = z.infer<typeof delegationRowSchema>;

export const delegationOptionSchema = z.object({
  kind: z.enum(['capability', 'role']),
  code: z.string(),
  id: opt(uuid),
  name_en: z.string(),
  name_te: text,
  level: int,
});
export type DelegationOption = z.infer<typeof delegationOptionSchema>;

/**
 * The effective effect per capability and role in a district: the district exception wins over the all-district row
 * (authz.delegated, DATABASE_DESIGN §7.2 rule 3). Rows out of their validity window count as absent.
 */
export function effectiveDelegation(rows: readonly DelegationRow[]): Map<string, Map<string, { effect: DelegationEffect; exception: boolean }>> {
  const out = new Map<string, Map<string, { effect: DelegationEffect; exception: boolean }>>();
  const ordered = [...rows].filter((r) => r.in_force).sort((a, b) => (a.scope === b.scope ? 0 : a.scope === 'all' ? -1 : 1));
  for (const r of ordered) {
    const byRole = out.get(r.capability) ?? new Map<string, { effect: DelegationEffect; exception: boolean }>();
    byRole.set(r.role_key, { effect: r.effect, exception: r.scope === 'district' });
    out.set(r.capability, byRole);
  }
  return out;
}
