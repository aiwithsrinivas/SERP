import { z } from 'zod';
import { dashboardRpc } from './dashboard';
import { chcRpc } from './chc';
import { ifcRpc } from './ifc';
import { projectsRpc } from './projects';
import { schemesRpc } from './schemes';
import { marketRpc } from './market';
import { usersRpc } from './users';
import { settingsRpc } from './settings';
import { fieldappRpc } from './fieldapp';
import { productsRpc } from './products';
import { fieldRpc } from './field';
import { workRpc } from './work';
import { platformRpc } from './platform';
import { auditRpc } from './audit';
import { formBuilderRpc } from './form-builder';
import { dashboardDesignRpc } from './dashboard-design';

/**
 * The portal's data contract (ADR-22): the SQL functions in schema `portal` (migration
 * 20261126100400_portal_rpc.sql). Production calls them with supabase-js `.schema('portal').rpc(name, args)`;
 * the local stand-in calls the same functions in PGlite with the same JWT claims. Only the transport differs,
 * so both use this one catalogue (names, argument names, result shape) and the same Zod result schemas.
 */
export const PORTAL_SCHEMA = 'portal';

export const portalRpc = {
  my_context: { returns: 'json', args: [], service: false },
  district_geo: { returns: 'rows', args: ['p_district_code', 'p_parent_id'], service: false },
  geo_unit: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  district_staff: { returns: 'rows', args: ['p_district_code'], service: false },
  district_invitations: { returns: 'rows', args: ['p_district_code'], service: false },
  invite_roles: { returns: 'rows', args: ['p_district_code'], service: false },
  create_invitation: {
    returns: 'rows',
    args: ['p_district_code', 'p_email', 'p_full_name', 'p_role_id', 'p_scope_geo_unit_id', 'p_token_hash'],
    service: false,
  },
  revoke_invitation: { returns: 'scalar', args: ['p_invitation_id'], service: false },
  set_my_preferences: { returns: 'void', args: ['p_sidebar_state'], service: false },
  set_my_locale: { returns: 'void', args: ['p_locale'], service: false },
  // Website Manager slice 1 (migration 20261126300100_portal_website_rpc.sql; DATABASE_DESIGN §10.2).
  website_overview: { returns: 'json', args: ['p_district_code'], service: false },
  website_offices: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  website_people: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  website_posts: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  website_pages: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  website_save_office: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_kind', 'p_geo_unit_id', 'p_name_en', 'p_name_te', 'p_address_en',
      'p_address_te', 'p_phone', 'p_email', 'p_hours_en', 'p_hours_te', 'p_services_en', 'p_services_te', 'p_sort_order', 'p_submit'],
    service: false,
  },
  website_save_person: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_kind', 'p_designation_en', 'p_designation_te', 'p_name_en', 'p_name_te',
      'p_organisation_en', 'p_organisation_te', 'p_office_phone', 'p_sort_order', 'p_submit'],
    service: false,
  },
  website_save_post: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_kind', 'p_geo_unit_id', 'p_title_en', 'p_title_te', 'p_summary_en',
      'p_summary_te', 'p_body_en', 'p_body_te', 'p_issued_on', 'p_last_date', 'p_event_starts_at', 'p_event_ends_at', 'p_place_en',
      'p_place_te', 'p_reference_no', 'p_consent_recorded_on', 'p_submit'],
    service: false,
  },
  website_save_page: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_kind', 'p_slug', 'p_category', 'p_sort_order', 'p_title_en', 'p_summary_en',
      'p_body_en', 'p_title_te', 'p_summary_te', 'p_body_te', 'p_submit'],
    service: false,
  },
  website_transition: { returns: 'scalar', args: ['p_district_code', 'p_item_type', 'p_id', 'p_action', 'p_note'], service: false },
  website_queue: { returns: 'rows', args: ['p_district_code'], service: false },
  website_history: { returns: 'rows', args: ['p_district_code', 'p_item_type', 'p_id'], service: false },
  website_figures: { returns: 'rows', args: ['p_district_code'], service: false },
  website_publish_figure: {
    returns: 'scalar',
    args: ['p_district_code', 'p_indicator_code', 'p_value', 'p_unit', 'p_as_of', 'p_period_label', 'p_source_note_en', 'p_source_note_te'],
    service: false,
  },
  website_withdraw_figure: { returns: 'scalar', args: ['p_district_code', 'p_id', 'p_reason'], service: false },
  website_save_site_name: { returns: 'scalar', args: ['p_district_code', 'p_name_te'], service: false },
  website_save_setting: { returns: 'scalar', args: ['p_district_code', 'p_key', 'p_value'], service: false },
  // Institution Registry slice 1 (migration 20261127100300_portal_institutions_rpc.sql; DATABASE_DESIGN §4.5).
  inst_types: { returns: 'rows', args: [], service: false },
  inst_overview: { returns: 'json', args: ['p_district_code'], service: false },
  inst_list: {
    returns: 'rows',
    args: ['p_district_code', 'p_type_code', 'p_mandal_id', 'p_status', 'p_completeness', 'p_trust', 'p_search', 'p_limit', 'p_offset'],
    service: false,
  },
  inst_get: { returns: 'json', args: ['p_district_code', 'p_id'], service: false },
  inst_links: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  inst_registrations: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  inst_parent_options: { returns: 'rows', args: ['p_district_code', 'p_type_code', 'p_geo_unit_id', 'p_search'], service: false },
  // Wave 1 links (migration 20261127400100_portal_register_links_rpc.sql; DATABASE_DESIGN §4.5.1).
  inst_link_options: { returns: 'rows', args: ['p_district_code', 'p_link_role', 'p_search', 'p_limit'], service: false },
  inst_history: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  inst_save: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_type_code', 'p_geo_unit_id', 'p_official_code', 'p_name_en', 'p_name_te',
      'p_formed_on', 'p_status', 'p_parent_id', 'p_details'],
    service: false,
  },
  inst_save_registration: {
    returns: 'scalar',
    args: ['p_district_code', 'p_institution_id', 'p_id', 'p_row_version', 'p_registration_type', 'p_authority', 'p_number',
      'p_registered_on', 'p_valid_until', 'p_compliance_status', 'p_note', 'p_remove'],
    service: false,
  },
  inst_verify: { returns: 'scalar', args: ['p_district_code', 'p_item', 'p_id', 'p_action'], service: false },
  // Data Exchange slice 1 (migration 20261127100400_portal_exchange_rpc.sql; DATABASE_DESIGN §9.1).
  exchange_overview: { returns: 'json', args: ['p_district_code'], service: false },
  exchange_templates: { returns: 'rows', args: ['p_district_code'], service: false },
  exchange_sources: { returns: 'rows', args: [], service: false },
  exchange_batches: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  exchange_rows: { returns: 'rows', args: ['p_district_code', 'p_batch_id', 'p_action', 'p_limit', 'p_offset'], service: false },
  exchange_upload: {
    returns: 'scalar',
    args: ['p_district_code', 'p_template_code', 'p_external_system', 'p_file_name', 'p_file_kind', 'p_file_sha256', 'p_file_bytes',
      'p_sheet_name', 'p_headers', 'p_rows'],
    service: false,
  },
  exchange_map: { returns: 'json', args: ['p_district_code', 'p_batch_id', 'p_mapping'], service: false },
  exchange_decide: { returns: 'scalar', args: ['p_district_code', 'p_batch_id', 'p_row_id', 'p_decision'], service: false },
  exchange_commit: { returns: 'json', args: ['p_district_code', 'p_batch_id'], service: false },
  exchange_rollback: { returns: 'json', args: ['p_district_code', 'p_batch_id', 'p_reason'], service: false },
  exchange_discard: { returns: 'scalar', args: ['p_district_code', 'p_batch_id'], service: false },
  // PD dashboard slice 1 (migration 20261127300100_portal_dashboard_rpc.sql; DATABASE_DESIGN §14.1.1).
  ...dashboardRpc,
  invitation_preview: { returns: 'rows', args: ['p_token_hash'], service: true },
  accept_invitation: { returns: 'scalar', args: ['p_token_hash', 'p_user_id', 'p_full_name'], service: true },
  // CHC and IFC slice 1 (migration 20261127200100_portal_chc_ifc_rpc.sql; DATABASE_DESIGN §14.4.1, §14.5.1).
  ...chcRpc,
  ...ifcRpc,
  // Project spine slice 1 (migration 20261128100200_portal_projects_rpc.sql; DATABASE_DESIGN §14.1.2).
  ...projectsRpc,
  // Scheme catalogue and targets slice 1 (migration 20261128200100_portal_schemes_rpc.sql; DATABASE_DESIGN §14.1.3).
  ...schemesRpc,
  // Buyer hub slice 1 (migration 20261128300100_portal_market_rpc.sql; DATABASE_DESIGN §14.6.1).
  ...marketRpc,
  // Demo data banner (migration 20261129200000_portal_demo_status.sql; tools/demo-data).
  demo_status: { returns: 'scalar', args: ['p_district_code'], service: false },
  // Admin Add user, password reset, deactivation (migration 20261129300100_portal_users_rpc.sql; DATABASE_DESIGN §3.4).
  ...usersRpc,
  // Settings, designations and delegation (migration 20261130500100_portal_settings_rpc.sql; DATABASE_DESIGN §7.1-§7.3).
  ...settingsRpc,
  // Field app slice 1: capabilities, sync log, sync monitor (migration 20261130300100_portal_fieldapp_rpc.sql; DATABASE_DESIGN §8).
  ...fieldappRpc,
  // SHG product catalogue slice 1 (migration 20261130600100_portal_products_rpc.sql; DATABASE_DESIGN §10.3).
  ...productsRpc,
  // Field visits, reports and evidence (migration 20261130200100_portal_field_rpc.sql; DATABASE_DESIGN §8.2).
  ...fieldRpc,
  // Tasks slice 1 (migration 20261130100200_portal_work_rpc.sql; DATABASE_DESIGN §8.1.1).
  ...workRpc,
  // Platform Control: districts, modules, feature flags, maintenance (migration 20261201200100_portal_platform_rpc.sql; DATABASE_DESIGN §3.5).
  ...platformRpc,
  // Audit explorer and recycle bin (migrations 20261201300000, 20261201300100; DATABASE_DESIGN §11.1, §11.2).
  ...auditRpc,
  // Form builder (migration 20261201100100_portal_form_builder_rpc.sql; DATABASE_DESIGN §7.4.1).
  ...formBuilderRpc,
  // Dashboard designer (migration 20261201400100_portal_dashboard_design_rpc.sql; DATABASE_DESIGN §14.1.5).
  ...dashboardDesignRpc,
} as const;

export type PortalRpcName = keyof typeof portalRpc;
export type PortalUserRpcName = { [K in PortalRpcName]: (typeof portalRpc)[K]['service'] extends false ? K : never }[PortalRpcName];
export type PortalServiceRpcName = Exclude<PortalRpcName, PortalUserRpcName>;
export type PortalRpcArgs<N extends PortalRpcName> = { [A in (typeof portalRpc)[N]['args'][number]]: string | null };

export function isPortalRpcName(name: string): name is PortalRpcName {
  return Object.hasOwn(portalRpc, name);
}

/** Checks an argument object against the catalogue: exactly the declared names, string or null values. */
export function assertRpcArgs(name: PortalRpcName, args: Record<string, unknown>): void {
  const declared: readonly string[] = portalRpc[name].args;
  for (const key of Object.keys(args)) {
    if (!declared.includes(key)) throw new Error(`rpc ${name}: unknown argument ${key}`);
  }
  for (const key of declared) {
    if (!(key in args)) throw new Error(`rpc ${name}: missing argument ${key}`);
    const v = args[key];
    if (v !== null && typeof v !== 'string') throw new Error(`rpc ${name}: argument ${key} must be a string or null`);
  }
}

// ---------------------------------------------------------------------------------------------
// Result schemas. Dates arrive as strings from PostgREST and as Date objects from PGlite.
// ---------------------------------------------------------------------------------------------
const isoDateTime = z.union([z.string(), z.date()]).transform((v) => (typeof v === 'string' ? new Date(v).toISOString() : v.toISOString()));
const isoDate = z.union([z.string(), z.date()]).transform((v) => (typeof v === 'string' ? v.slice(0, 10) : v.toISOString().slice(0, 10)));
const nullable = <T extends z.ZodType>(t: T) => t.nullable().optional().transform((v) => v ?? null);

export const assignmentStateSchema = z.enum(['active', 'ended', 'future']);

export const myContextSchema = z.object({
  user: z.object({
    id: z.string().uuid(),
    email: nullable(z.string()),
    full_name: nullable(z.string()),
    preferred_locale: nullable(z.enum(['te', 'en'])),
    status: z.enum(['invited', 'active', 'suspended']),
    /** True while a temporary password from an administrator is in use (migration 20261129300100). */
    must_change_password: z.boolean().optional().transform((v) => v === true),
  }).nullable(),
  aal: z.enum(['aal1', 'aal2']),
  has_active_assignment: z.boolean(),
  mfa_required: z.boolean(),
  idle_timeout_minutes: z.number().int().positive().nullable(),
  preferences: z.object({ sidebar_state: z.enum(['expanded', 'rail']) }),
  assignments: z.array(z.object({
    id: z.string().uuid(),
    state: assignmentStateSchema,
    role_id: z.string().uuid(),
    role_key: z.string(),
    role_name_en: z.string(),
    role_name_te: nullable(z.string()),
    role_level: z.number().int(),
    mfa_required: z.boolean(),
    district_id: nullable(z.string().uuid()),
    district_code: nullable(z.string()),
    district_name_en: nullable(z.string()),
    district_name_te: nullable(z.string()),
    scope_geo_unit_id: nullable(z.string().uuid()),
    scope_level: nullable(z.string()),
    scope_name_en: nullable(z.string()),
    scope_name_te: nullable(z.string()),
    valid_from: isoDate,
    valid_to: nullable(isoDate),
  })),
  districts: z.array(z.object({
    id: z.string().uuid(),
    code: z.string(),
    name_en: z.string(),
    name_te: nullable(z.string()),
    status: z.string(),
    default_locale: z.enum(['te', 'en']),
    permissions: z.array(z.string()),
  })),
  state_permissions: z.array(z.string()),
});
export type MyContext = z.infer<typeof myContextSchema>;

export const geoRowSchema = z.object({
  id: z.string().uuid(),
  level: z.string(),
  code: z.string(),
  lgd_code: nullable(z.string()),
  name_en: z.string(),
  name_te: nullable(z.string()),
  parent_id: nullable(z.string().uuid()),
  child_count: z.coerce.number().int().nonnegative(),
});
export type GeoRow = z.infer<typeof geoRowSchema>;

export const geoUnitSchema = geoRowSchema.omit({ child_count: true });
export type GeoUnit = z.infer<typeof geoUnitSchema>;

export const staffRowSchema = z.object({
  assignment_id: z.string().uuid(),
  user_id: z.string().uuid(),
  full_name: nullable(z.string()),
  email: nullable(z.string()),
  profile_status: nullable(z.string()),
  role_name_en: nullable(z.string()),
  role_name_te: nullable(z.string()),
  role_level: nullable(z.number().int()),
  scope_level: nullable(z.string()),
  scope_name_en: nullable(z.string()),
  scope_name_te: nullable(z.string()),
  valid_from: isoDate,
  valid_to: nullable(isoDate),
  state: assignmentStateSchema,
});
export type StaffRow = z.infer<typeof staffRowSchema>;

export const invitationStatusSchema = z.enum(['pending', 'accepted', 'revoked', 'expired']);

export const invitationRowSchema = z.object({
  id: z.string().uuid(),
  email: z.string(),
  full_name: nullable(z.string()),
  role_name_en: nullable(z.string()),
  role_name_te: nullable(z.string()),
  scope_name_en: nullable(z.string()),
  scope_name_te: nullable(z.string()),
  status: invitationStatusSchema,
  expires_at: isoDateTime,
  created_at: isoDateTime,
});
export type InvitationRow = z.infer<typeof invitationRowSchema>;

export const inviteRoleSchema = z.object({
  id: z.string().uuid(),
  key: z.string(),
  name_en: z.string(),
  name_te: nullable(z.string()),
  level: z.number().int(),
  mfa_required: z.boolean(),
});
export type InviteRole = z.infer<typeof inviteRoleSchema>;

export const createdInvitationSchema = z.object({ id: z.string().uuid(), expires_at: isoDateTime });

export const invitationPreviewSchema = z.object({
  status: invitationStatusSchema,
  email: z.string(),
  full_name: nullable(z.string()),
  district_code: z.string(),
  district_name_en: z.string(),
  district_name_te: nullable(z.string()),
  role_name_en: z.string(),
  role_name_te: nullable(z.string()),
  scope_name_en: nullable(z.string()),
  scope_name_te: nullable(z.string()),
  expires_at: isoDateTime,
});
export type InvitationPreview = z.infer<typeof invitationPreviewSchema>;

/** Database error from either transport, reduced to SQLSTATE + message (never shown raw to users). */
export class RpcError extends Error {
  constructor(public readonly code: string, message: string) {
    super(message);
    this.name = 'RpcError';
  }
}
