import { z } from 'zod';

/**
 * Institution Registry slice 1 (DATABASE_DESIGN §4.5): the vocabulary the portal screens share and the Zod result schemas
 * of the portal.inst_* functions. Client-safe (no secrets): client components import `@serp/db/institutions`, never the
 * package root. Institution TYPES are configuration (inst.institution_types, read through portal.inst_types); nothing here
 * names a district, mandal or scheme.
 */

export const INSTITUTION_STATUSES = ['active', 'dormant', 'dissolved', 'merged'] as const;
export type InstitutionStatus = (typeof INSTITUTION_STATUSES)[number];

/** Trust levels used by the registry in this slice (ADR-08): records move between these two only. */
export const REGISTRY_TRUST_LEVELS = ['reported', 'verified'] as const;
export type RegistryTrustLevel = (typeof REGISTRY_TRUST_LEVELS)[number];

export const COMPLETENESS_FILTERS = ['low', 'partial', 'complete'] as const;
export type CompletenessFilter = (typeof COMPLETENESS_FILTERS)[number];

export const COMPLIANCE_STATUSES = ['compliant', 'due', 'overdue', 'unknown'] as const;
export type ComplianceStatus = (typeof COMPLIANCE_STATUSES)[number];

export const MEETING_FREQUENCIES = ['weekly', 'fortnightly', 'monthly', 'irregular'] as const;
export const LEGAL_FORMS = ['producer_company', 'cooperative', 'society', 'other'] as const;

/** Registration type codes with a label in the i18n catalogue (institutions.registrationTypes.*). Which ones a type may
 *  hold is configuration (inst.institution_types.registration_types); unknown codes are shown as the code. */
export const REGISTRATION_TYPE_LABELS = [
  'societies', 'macs', 'companies_act_pc', 'cooperative', 'gst', 'fssai', 'seed_licence', 'fertiliser_licence', 'other',
] as const;

/** Completeness rule codes (inst.institution_types.completeness_rules), labelled in institutions.rules.*. */
export const COMPLETENESS_RULES = ['name_te', 'official_code', 'formed_on', 'geo_lowest', 'parent', 'registration', 'details'] as const;

/** Tabs of the shared record page that exist in this slice (DATABASE_DESIGN §4.4; the others wait for their tables). */
export const RECORD_TABS = ['overview', 'profile', 'registrations', 'federation', 'history'] as const;
export type RecordTab = (typeof RECORD_TABS)[number];

export const HISTORY_EVENTS = ['created', 'imported', 'edited', 'verified', 'unverified', 'closed', 'deleted'] as const;

// ---------------------------------------------------------------------------------------------
// Result schemas. Dates arrive as strings (PostgREST) or Date objects (PGlite).
// ---------------------------------------------------------------------------------------------
const isoDateTime = z.union([z.string(), z.date()]).transform((v) => (typeof v === 'string' ? new Date(v).toISOString() : v.toISOString()));
const isoDate = z.union([z.string(), z.date()]).transform((v) => (typeof v === 'string' ? v.slice(0, 10) : v.toISOString().slice(0, 10)));
const opt = <T extends z.ZodType>(t: T) => t.nullable().optional().transform((v) => v ?? null);
const text = opt(z.string());
const uuid = z.string().uuid();
const int = z.coerce.number().int();

export const parentTypeSchema = z.object({ type: z.string(), link_kind: z.enum(['member_of', 'promoted_by', 'supported_by']) });

export const instTypeSchema = z.object({
  code: z.string(),
  name_en: z.string(),
  name_te: text,
  plural_en: z.string(),
  plural_te: text,
  short_en: z.string(),
  short_te: text,
  sort_order: int,
  member_kinds: z.array(z.string()),
  parent_types: z.array(parentTypeSchema),
  geo_levels: z.array(z.string()).min(1),
  details_kind: opt(z.enum(['shg', 'fpo'])),
  registration_types: z.array(z.string()),
  completeness_rules: z.array(z.string()),
});
export type InstType = z.infer<typeof instTypeSchema>;

const countRecord = z.record(z.string(), int);

export const instOverviewSchema = z.object({
  district: z.object({ id: uuid, code: z.string(), name_en: z.string(), name_te: text, status: z.string() }),
  threshold: int,
  types: z.array(z.object({
    type_code: z.string(), total: int, active: int, verified: int, avg_completeness: opt(int), low: int, no_code: int, no_parent: int,
  })),
  members: z.object({
    shg_members: int, shg_with_count: int, shg_latest_as_of: opt(isoDate), fpo_shareholders: int, fpo_with_count: int,
  }),
  mandals: z.array(z.object({
    id: uuid, name_en: z.string(), name_te: text, counts: countRecord, total: int, avg_completeness: opt(int), low: int,
  })),
  district_level: z.object({ counts: countRecord }),
  flags: z.object({ geo_mismatch: int, no_parent: int, no_code: int, low_completeness: int, unverified: int, duplicates: int }),
  can: z.object({ create_district: z.boolean(), update_district: z.boolean(), verify_district: z.boolean(), import: z.boolean(), import_read: z.boolean() }),
});
export type InstOverview = z.infer<typeof instOverviewSchema>;

export const instListRowSchema = z.object({
  id: uuid,
  official_code: text,
  name_en: z.string(),
  name_te: text,
  status: z.enum(INSTITUTION_STATUSES),
  trust_level: z.string(),
  profile_completeness: int,
  geo_level: text,
  place_en: text,
  place_te: text,
  mandal_en: text,
  mandal_te: text,
  parent_id: opt(uuid),
  parent_name_en: text,
  parent_name_te: text,
  parent_code: text,
  parent_type: text,
  members_count: opt(int),
  members_as_of: opt(isoDate),
  child_count: int,
  geo_mismatch: z.boolean(),
  updated_at: isoDateTime,
  total_count: int,
});
export type InstListRow = z.infer<typeof instListRowSchema>;

const detailsCommon = {
  id: uuid, trust_level: z.string(), row_version: int, updated_at: isoDateTime,
};

export const instRecordSchema = z.object({
  id: uuid,
  type_code: z.string(),
  official_code: text,
  name_en: z.string(),
  name_te: text,
  formed_on: opt(isoDate),
  status: z.enum(INSTITUTION_STATUSES),
  profile_completeness: int,
  trust_level: z.string(),
  verified_at: opt(isoDateTime),
  verified_by_name: text,
  source_system: z.string(),
  import_batch_id: opt(uuid),
  row_version: int,
  created_at: isoDateTime,
  updated_at: isoDateTime,
  updated_by_name: text,
  own_last_change: z.boolean(),
  geo: z.object({
    id: opt(uuid), level: text, name_en: text, name_te: text, lgd_code: text, mandal_id: opt(uuid), mandal_en: text, mandal_te: text,
  }),
  parents: z.array(z.object({
    link_id: uuid, link_kind: z.string(), id: uuid, type_code: z.string(), name_en: z.string(), name_te: text, official_code: text,
    valid_from: isoDate, geo_mismatch: z.boolean(),
  })),
  children: countRecord,
  details: opt(z.object({
    ...detailsCommon,
    members_count: opt(int), members_as_of: opt(isoDate), grade: text, meeting_frequency: text, bank_linked: opt(z.boolean()),
  })),
  fpo: opt(z.object({
    ...detailsCommon,
    legal_form: text, shareholders_count: opt(int), women_shareholders_count: opt(int), shareholders_as_of: opt(isoDate),
    share_capital_inr: opt(z.coerce.number()), commodities: z.array(z.string()), ceo_in_place: opt(z.boolean()),
    turnover_inr: opt(z.coerce.number()), turnover_fy: text,
  })),
  registrations: int,
  can: z.object({ update: z.boolean(), verify: z.boolean() }),
});
export type InstRecord = z.infer<typeof instRecordSchema>;

export const instLinkSchema = z.object({
  link_id: uuid,
  direction: z.enum(['parent', 'child']),
  link_kind: z.string(),
  other_id: uuid,
  other_type: z.string(),
  other_name_en: z.string(),
  other_name_te: text,
  other_code: text,
  valid_from: isoDate,
  valid_to: opt(isoDate),
  geo_mismatch: z.boolean(),
  is_current: z.boolean(),
  note: text,
});
export type InstLink = z.infer<typeof instLinkSchema>;

export const instRegistrationSchema = z.object({
  id: uuid,
  registration_type: z.string(),
  authority: text,
  number: text,
  registered_on: opt(isoDate),
  valid_until: opt(isoDate),
  compliance_status: z.enum(COMPLIANCE_STATUSES),
  note: text,
  trust_level: z.string(),
  verified_at: opt(isoDateTime),
  verified_by_name: text,
  row_version: int,
  updated_at: isoDateTime,
  own_last_change: z.boolean(),
});
export type InstRegistration = z.infer<typeof instRegistrationSchema>;

export const instParentOptionSchema = z.object({
  id: uuid,
  type_code: z.string(),
  link_kind: z.string(),
  name_en: z.string(),
  name_te: text,
  official_code: text,
  place_en: text,
  place_te: text,
  contains_place: z.boolean(),
});
export type InstParentOption = z.infer<typeof instParentOptionSchema>;

/** portal.inst_link_options: institutions that may be linked in a role (CHC manager, IFC FPO; types by configuration). */
export const instLinkOptionSchema = z.object({
  id: uuid,
  type_code: z.string(),
  name_en: z.string(),
  name_te: text,
  official_code: text,
  status: z.string(),
  place_level: text,
  place_en: text,
  place_te: text,
  mandal_en: text,
  mandal_te: text,
});
export type InstLinkOption = z.infer<typeof instLinkOptionSchema>;
/** A link role code (inst.institution_types.link_roles). */
export const LINK_ROLE_PATTERN = /^[a-z][a-z0-9_]{0,39}$/;

export const instHistorySchema = z.object({
  at: isoDateTime,
  entity: z.enum(['institution', 'registration', 'details', 'link']),
  entity_id: z.string(),
  event: z.enum(HISTORY_EVENTS),
  fields: z.array(z.string()),
  actor_name: text,
});
export type InstHistoryRow = z.infer<typeof instHistorySchema>;

export const savedInstitutionSchema = z.object({ saved_id: uuid, saved_row_version: int });
export type SavedInstitution = z.infer<typeof savedInstitutionSchema>;

/** Display name of a type in the interface language (configuration names, English as fallback). */
export function typeLabel(t: Pick<InstType, 'name_en' | 'name_te'>, locale: string): string {
  return (locale === 'te' && t.name_te) || t.name_en;
}
export function typePlural(t: Pick<InstType, 'plural_en' | 'plural_te'>, locale: string): string {
  return (locale === 'te' && t.plural_te) || t.plural_en;
}
export function typeShort(t: Pick<InstType, 'short_en' | 'short_te'>, locale: string): string {
  return (locale === 'te' && t.short_te) || t.short_en;
}
