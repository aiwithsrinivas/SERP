import { z } from 'zod';
import { isoDateTime, opt, text, uuid } from './agri-common';

/**
 * Platform Control screens (migration 20261201200100_portal_platform_rpc.sql; DATABASE_DESIGN §3.5; ADR-26): districts,
 * onboarding, modules per district, feature flags and maintenance mode. Catalogue entries for the portal.* functions and
 * their Zod result schemas. Client-safe (zod only). Who may change what is never decided here: rows carry the database's
 * answer (can_manage) and every write is checked again by RLS and the guards.
 */
export const platformRpc = {
  platform_overview: { returns: 'json', args: [], service: false },
  platform_districts: { returns: 'rows', args: [], service: false },
  platform_district: { returns: 'json', args: ['p_district_code'], service: false },
  platform_district_save: {
    returns: 'scalar',
    args: ['p_district_code', 'p_row_version', 'p_name_en', 'p_name_te', 'p_default_locale', 'p_branding', 'p_contact'],
    service: false,
  },
  platform_district_status: { returns: 'scalar', args: ['p_district_code', 'p_row_version', 'p_status', 'p_reason', 'p_confirm'], service: false },
  platform_domain_save: { returns: 'scalar', args: ['p_district_code', 'p_hostname', 'p_row_version', 'p_is_primary', 'p_status'], service: false },
  platform_onboard_options: { returns: 'rows', args: [], service: false },
  platform_onboard: { returns: 'scalar', args: ['p_district_code', 'p_name_te', 'p_default_locale', 'p_modules'], service: false },
  platform_modules: { returns: 'rows', args: [], service: false },
  district_modules: { returns: 'rows', args: ['p_district_code'], service: false },
  district_module_set: { returns: 'scalar', args: ['p_district_code', 'p_module_key', 'p_status', 'p_row_version', 'p_confirm'], service: false },
  module_states: { returns: 'rows', args: ['p_district_code'], service: false },
  platform_flags: { returns: 'rows', args: ['p_district_code'], service: false },
  platform_flag_set: { returns: 'scalar', args: ['p_district_code', 'p_key', 'p_scope', 'p_enabled', 'p_reason', 'p_row_version'], service: false },
  platform_flag_reset: { returns: 'scalar', args: ['p_district_code', 'p_key', 'p_reason', 'p_row_version'], service: false },
  feature_enabled: { returns: 'scalar', args: ['p_district_code', 'p_key'], service: false },
  maintenance_status: { returns: 'rows', args: ['p_district_code'], service: false },
  platform_maintenance: { returns: 'rows', args: [], service: false },
  platform_maintenance_set: { returns: 'scalar', args: ['p_district_code', 'p_scope', 'p_mode', 'p_message_en', 'p_message_te'], service: false },
  platform_maintenance_clear: { returns: 'scalar', args: ['p_district_code'], service: false },
} as const;

/** core.districts.status (DATABASE_DESIGN §3.2). The public site serves only pilot and live. */
export const DISTRICT_STATUSES = ['planned', 'onboarding', 'pilot', 'live', 'suspended'] as const;
export type DistrictStatus = (typeof DISTRICT_STATUSES)[number];
/** core.district_domains.status. */
export const DOMAIN_STATUSES = ['pending', 'active', 'disabled'] as const;
export type DomainStatus = (typeof DOMAIN_STATUSES)[number];
/** core.district_modules.status: enabled -> disabled (hidden, data kept) -> archived (read-only). */
export const MODULE_STATUSES = ['enabled', 'disabled', 'archived'] as const;
export type ModuleStatus = (typeof MODULE_STATUSES)[number];
/** core.modules.kind. */
export const MODULE_KINDS = ['platform', 'domain', 'operations', 'public'] as const;
/** platform.maintenance.mode values (config.setting_definitions). */
export const MAINTENANCE_MODES = ['off', 'banner', 'read_only'] as const;
export type MaintenanceMode = (typeof MAINTENANCE_MODES)[number];
/** Design-token accents a district's branding may name (core.district_profile_problem). */
export const BRANDING_ACCENTS = ['forest', 'mango', 'river', 'terra', 'plum'] as const;
/** The branding and contact keys the portal edits as form fields (other keys are kept and shown read-only). */
export const BRANDING_KEYS = ['accent', 'tagline_en', 'tagline_te'] as const;
export const CONTACT_KEYS = ['address_en', 'address_te', 'phone', 'email', 'hours_en', 'hours_te'] as const;
export type BrandingKey = (typeof BRANDING_KEYS)[number];
export type ContactKey = (typeof CONTACT_KEYS)[number];

const int = z.union([z.number(), z.string(), z.bigint()]).transform((v) => Number(v));
const optInt = opt(int);
const bool = z.boolean().nullable().optional().transform((v) => v === true);
const optBool = z.boolean().nullable().optional().transform((v) => (v === undefined ? null : v));
const strArray = z.array(z.string()).nullable().optional().transform((v) => v ?? []);
const jsonObject = z.record(z.string(), z.unknown()).nullable().optional().transform((v) => v ?? {});

export const platformOverviewSchema = z.object({
  districts: z.record(z.string(), int).nullable().transform((v) => v ?? {}),
  onboarded: int,
  modules: int,
  flags: int,
  flags_on: int,
  maintenance: z.enum(MAINTENANCE_MODES),
  maintenance_districts: int,
});
export type PlatformOverview = z.infer<typeof platformOverviewSchema>;

export const platformDistrictRowSchema = z.object({
  id: uuid,
  code: z.string(),
  name_en: z.string(),
  name_te: text,
  lgd_code: z.string(),
  status: z.enum(DISTRICT_STATUSES),
  default_locale: z.enum(['te', 'en']),
  onboarded: bool,
  onboarded_at: opt(isoDateTime),
  status_reason: text,
  status_changed_at: opt(isoDateTime),
  domains_total: int,
  domains_active: int,
  primary_hostname: text,
  modules_enabled: int,
  modules_off: int,
  maintenance: z.enum(MAINTENANCE_MODES),
  row_version: int,
});
export type PlatformDistrictRow = z.infer<typeof platformDistrictRowSchema>;

export const domainRowSchema = z.object({
  hostname: z.string(),
  is_primary: bool,
  status: z.enum(DOMAIN_STATUSES),
  row_version: int,
  updated_at: opt(isoDateTime),
});
export type DomainRow = z.infer<typeof domainRowSchema>;

export const platformDistrictSchema = z.object({
  id: uuid,
  code: z.string(),
  name_en: z.string(),
  name_te: text,
  lgd_code: z.string(),
  status: z.enum(DISTRICT_STATUSES),
  status_reason: text,
  status_changed_at: opt(isoDateTime),
  status_changed_by: text,
  onboarded_at: opt(isoDateTime),
  onboarded_by: text,
  branding: jsonObject,
  contact: jsonObject,
  default_locale: z.enum(['te', 'en']),
  source_system: text,
  row_version: int,
  updated_at: opt(isoDateTime),
  maintenance: z.enum(MAINTENANCE_MODES),
  domains: z.array(domainRowSchema),
  modules: z.object({ enabled: int, off: int }),
});
export type PlatformDistrict = z.infer<typeof platformDistrictSchema>;

export const onboardOptionSchema = z.object({
  id: uuid,
  code: z.string(),
  name_en: z.string(),
  name_te: text,
  lgd_code: z.string(),
  status: z.enum(DISTRICT_STATUSES),
  mandals: int,
  villages: int,
});
export type OnboardOption = z.infer<typeof onboardOptionSchema>;

export const registryModuleSchema = z.object({
  key: z.string(),
  name_en: z.string(),
  name_te: text,
  kind: z.enum(MODULE_KINDS),
  is_core: bool,
  depends_on: strArray,
  required_by: strArray,
  version: z.string(),
  record_status: z.string(),
  districts_enabled: int,
  districts_disabled: int,
  districts_archived: int,
});
export type RegistryModule = z.infer<typeof registryModuleSchema>;

export const districtModuleSchema = z.object({
  module_key: z.string(),
  name_en: z.string(),
  name_te: text,
  kind: z.enum(MODULE_KINDS),
  is_core: bool,
  depends_on: strArray,
  required_by: strArray,
  missing: strArray,
  status: z.enum(MODULE_STATUSES),
  has_row: bool,
  row_version: optInt,
  updated_at: opt(isoDateTime),
  updated_by_name: text,
  can_manage: bool,
});
export type DistrictModule = z.infer<typeof districtModuleSchema>;

export const moduleStateSchema = z.object({ module_key: z.string(), status: z.enum(MODULE_STATUSES).nullable() });
export type ModuleState = z.infer<typeof moduleStateSchema>;

export const flagRowSchema = z.object({
  key: z.string(),
  module_key: text,
  module_name_en: text,
  module_name_te: text,
  name_en: z.string(),
  name_te: text,
  description_en: text,
  description_te: text,
  record_status: z.string(),
  district_override: bool,
  global_enabled: bool,
  global_row_version: int,
  global_reason: text,
  global_updated_at: opt(isoDateTime),
  global_updated_by: text,
  district_enabled: optBool,
  district_row_version: optInt,
  district_reason: text,
  district_updated_at: opt(isoDateTime),
  district_updated_by: text,
  effective: bool,
});
export type FlagRow = z.infer<typeof flagRowSchema>;

export const maintenanceStatusSchema = z.object({
  mode: z.enum(MAINTENANCE_MODES),
  message_en: text,
  message_te: text,
  read_only_for_me: bool,
});
export type MaintenanceStatus = z.infer<typeof maintenanceStatusSchema>;

export const maintenanceRowSchema = z.object({
  scope: z.enum(['platform', 'district']),
  district_code: text,
  district_name_en: text,
  district_name_te: text,
  mode: z.enum(MAINTENANCE_MODES),
  message_en: text,
  message_te: text,
  updated_at: opt(isoDateTime),
  updated_by: text,
});
export type MaintenanceRow = z.infer<typeof maintenanceRowSchema>;

/**
 * Modules a district has switched off for the shell: `disabled` modules leave the navigation and their routes show the
 * "not enabled" notice; `archived` modules stay visible (read-only, enforced in the database). Unknown states count as on.
 */
export function disabledModules(states: readonly ModuleState[]): Set<string> {
  return new Set(states.filter((s) => s.status === 'disabled').map((s) => s.module_key));
}
