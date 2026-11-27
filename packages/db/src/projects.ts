import { z } from 'zod';
import { districtHeadSchema, isoDate, isoDateTime, num, opt, optNum, text, uuid } from './agri-common';

/**
 * Project spine slice 1 and the women-entrepreneur pipeline (DATABASE_DESIGN §14.1.2; ADR-17): the spine's fixed
 * vocabulary (unit kinds, event kinds, review states, assignment roles, link types and roles), the portal.proj_* RPC
 * catalogue entries, the Zod result schemas and pure helpers over a project-type template. Client-safe subpath
 * `@serp/db/projects` (zod only, never the secret key). Stage names, sectors, milestones and documents come from the
 * TEMPLATE (configuration), never from this file: no scheme, district or stage literal here.
 */
export const UNIT_KINDS = ['site', 'facility', 'asset', 'household', 'group_unit', 'individual_enterprise'] as const;
/** The unit kind of the women-entrepreneur pipeline (CORE_FOUNDATION §14.5): a structural code of the spine, not a scheme. */
export const ENTERPRISE_UNIT_KIND = 'individual_enterprise';
/** Event kinds the portal records in slice 1 (visits, fund events and documents come later; the database already allows them). */
export const EVENT_KINDS = ['status_change', 'progress_update', 'issue', 'handover'] as const;
export const ALL_EVENT_KINDS = ['created', 'status_change', 'progress_update', 'visit', 'fund_event', 'document', 'issue', 'handover',
  'assignment_change', 'comment', 'system'] as const;
export const REVIEW_STATES = ['auto_accepted', 'pending', 'accepted', 'returned'] as const;
export const ASSIGNMENT_ROLES = ['owner', 'updater', 'reviewer', 'watcher'] as const;
export const LEG_STATUSES = ['planned', 'active', 'handed_over', 'closed'] as const;
export const MILESTONE_STATES = ['reached', 'reached_late', 'overdue', 'upcoming', 'no_plan'] as const;
export const LINK_OBJECT_TYPES = ['geo_unit', 'institution', 'ifc_cluster', 'chc_centre', 'programme'] as const;
/** Link roles per object type (checked again by proj.tg_link_guard). */
export const LINK_ROLES = {
  geo_unit: ['location', 'coverage'],
  institution: ['beneficiary', 'implementing_body', 'fund_recipient', 'enterprise_shg'],
  ifc_cluster: ['located_in', 'covers', 'action_plan'],
  chc_centre: ['created_by_project', 'delivery_point'],
  programme: ['funded_by', 'counts_towards'],
} as const satisfies Record<(typeof LINK_OBJECT_TYPES)[number], readonly string[]>;
/** The project link role of an enterprise's SHG. */
export const ENTERPRISE_SHG_ROLE = 'enterprise_shg';
/**
 * Institution-registry link role a type needs for a project link role (inst.institution_types.link_roles; which TYPES have
 * it is configuration). Used by the institution picker (GET /d/{district}/institution-options?role=…).
 */
export const institutionLinkRole = (role: string) => `proj_${role}`;
/** Record tabs of a project (route segments below the overview). */
export const PROJECT_TABS = ['units', 'milestones', 'timeline', 'team', 'links'] as const;
export const PROJECT_FIELD_KINDS = ['text', 'number', 'date', 'boolean'] as const;

export type UnitKind = (typeof UNIT_KINDS)[number];
export type EventKind = (typeof EVENT_KINDS)[number];
export type ReviewState = (typeof REVIEW_STATES)[number];
export type AssignmentRole = (typeof ASSIGNMENT_ROLES)[number];
export type LinkObjectType = (typeof LINK_OBJECT_TYPES)[number];
export type ProjectTab = (typeof PROJECT_TABS)[number];
export type MilestoneState = (typeof MILESTONE_STATES)[number];

/** portal.proj_* functions (migration 20261128100200_portal_projects_rpc.sql); merged into the portal catalogue. */
export const projectsRpc = {
  proj_vocab: { returns: 'json', args: [], service: false },
  proj_types: { returns: 'rows', args: ['p_district_code'], service: false },
  proj_overview: { returns: 'json', args: ['p_district_code'], service: false },
  proj_projects: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  proj_legs: { returns: 'rows', args: ['p_district_code', 'p_project_id'], service: false },
  proj_milestones: { returns: 'rows', args: ['p_district_code', 'p_project_id', 'p_unit_id'], service: false },
  proj_events: { returns: 'rows', args: ['p_district_code', 'p_project_id', 'p_unit_id'], service: false },
  proj_assignments: { returns: 'rows', args: ['p_district_code', 'p_project_id'], service: false },
  proj_links: { returns: 'rows', args: ['p_district_code', 'p_project_id', 'p_unit_id'], service: false },
  proj_units: { returns: 'rows', args: ['p_district_code', 'p_project_id', 'p_id', 'p_type_code'], service: false },
  proj_review_queue: { returns: 'rows', args: ['p_district_code'], service: false },
  proj_pipeline: { returns: 'json', args: ['p_district_code', 'p_type_code', 'p_mandal_id'], service: false },
  proj_save_project: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_project_type_id', 'p_programme_id', 'p_name_en', 'p_name_te', 'p_geo_unit_id',
      'p_description', 'p_source_reference', 'p_sanctioned_on', 'p_start_date', 'p_sanctioned_amount', 'p_details', 'p_owner_user_id'],
    service: false,
  },
  proj_save_unit: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_project_id', 'p_unit_kind', 'p_label', 'p_geo_unit_id', 'p_sector_code',
      'p_activity_en', 'p_activity_te', 'p_is_new_enterprise', 'p_investment_amount', 'p_credit_amount', 'p_credit_programme_id',
      'p_start_date', 'p_shg_institution_id'],
    service: false,
  },
  proj_record_event: {
    returns: 'rows',
    args: ['p_district_code', 'p_project_id', 'p_unit_id', 'p_leg_id', 'p_kind', 'p_to_stage', 'p_occurred_on', 'p_note', 'p_reason_code',
      'p_quantities', 'p_to_leg_id', 'p_client_uuid'],
    service: false,
  },
  proj_review_event: { returns: 'scalar', args: ['p_district_code', 'p_id', 'p_decision', 'p_note'], service: false },
  proj_set_delay_reason: { returns: 'scalar', args: ['p_district_code', 'p_milestone_id', 'p_reason_code', 'p_note'], service: false },
  proj_save_assignment: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_project_id', 'p_leg_id', 'p_unit_id', 'p_assignee_user_id', 'p_role',
      'p_valid_from', 'p_valid_to', 'p_note'],
    service: false,
  },
  proj_add_link: {
    returns: 'rows',
    args: ['p_district_code', 'p_project_id', 'p_unit_id', 'p_object_type', 'p_object_id', 'p_role', 'p_members_covered', 'p_note'],
    service: false,
  },
  proj_end_link: { returns: 'scalar', args: ['p_district_code', 'p_id'], service: false },
} as const;

// ---------------------------------------------------------------------------------------------
// Template (configuration) schema and helpers
// ---------------------------------------------------------------------------------------------
const stageSchema = z.object({
  code: z.string(),
  name_en: z.string(),
  name_te: text,
  canonical: z.string(),
  counts_as_achievement: z.boolean().optional().transform((v) => v === true),
  description_en: text,
});
export type TemplateStage = z.infer<typeof stageSchema>;

const sectorSchema = z.object({ code: z.string(), group: z.enum(['farm', 'non_farm']), name_en: z.string(), name_te: text });
export type TemplateSector = z.infer<typeof sectorSchema>;

export const templateSchema = z.object({
  sources_en: text,
  legs: z.array(z.object({ key: z.string(), name_en: z.string(), name_te: text, category_code: text, lead: z.boolean().optional() })),
  project_stages: z.array(stageSchema),
  unit_stages: z.array(stageSchema).optional(),
  milestones: z.array(z.object({
    code: z.string(), name_en: z.string(), name_te: text, applies_to: z.enum(['project', 'unit']), stage: z.string(),
    sla_days: z.number().nullable().optional().transform((v) => v ?? null), leg: text,
  })).optional().transform((v) => v ?? []),
  documents: z.array(z.object({ code: z.string(), name_en: z.string(), name_te: text, gates_stage: text })).optional().transform((v) => v ?? []),
  project_fields: z.array(z.object({
    key: z.string(), name_en: z.string(), name_te: text, kind: z.enum(['text', 'number', 'date', 'boolean']),
    required: z.boolean().optional().transform((v) => v === true),
  })).optional().transform((v) => v ?? []),
  unit: z.object({
    kinds: z.array(z.enum(UNIT_KINDS)),
    label: z.enum(['none', 'optional', 'required']).optional().transform((v) => v ?? 'optional'),
    sector_required: z.boolean().optional().transform((v) => v === true),
    sectors: z.array(sectorSchema).optional().transform((v) => v ?? []),
  }).optional(),
});
export type Template = z.infer<typeof templateSchema>;
export type StageLevel = 'project' | 'unit';

/** Stages of a level: unit_stages when the template has them, else project_stages (as proj.stage_list). */
export function stagesOf(t: Template, level: StageLevel): TemplateStage[] {
  return level === 'unit' && t.unit_stages ? t.unit_stages : t.project_stages;
}

/** Unit kinds a template allows (default: every kind but individual enterprises). */
export function unitKindsOf(t: Template): UnitKind[] {
  return t.unit?.kinds ?? ['site', 'facility', 'asset', 'household', 'group_unit'];
}

/** True when the template's units are individual enterprises (the pipeline view; from configuration, not a code). */
export function isEnterpriseTemplate(t: Template): boolean {
  return unitKindsOf(t).includes(ENTERPRISE_UNIT_KIND);
}

export interface StageOption {
  code: string;
  /** A reason (proj.delay_reasons) is required for this move. */
  needsReason: boolean;
  kind: 'next' | 'resume' | 'back' | 'exception';
}

/**
 * The stages a status change may move to (the same rule as proj.check_transition): the next non-exception stage, an
 * exception stage (reason), back to an earlier stage (reason), and from an exception the stage it stopped at.
 * `exceptionCanonicals` = canonical codes with reason_required (from portal.proj_vocab), so nothing is hard-coded.
 */
export function stageOptions(t: Template, level: StageLevel, current: string, progress: string,
  exceptionCanonicals: ReadonlySet<string>): StageOption[] {
  const stages = stagesOf(t, level);
  const normal = stages.filter((s) => !exceptionCanonicals.has(s.canonical));
  const seq = (code: string) => normal.findIndex((s) => s.code === code);
  const p = seq(progress);
  const curIsException = stages.some((s) => s.code === current && exceptionCanonicals.has(s.canonical));
  const out: StageOption[] = [];
  normal.forEach((s, i) => {
    if (s.code === current) return;
    if (i === p + 1) out.push({ code: s.code, needsReason: false, kind: 'next' });
    else if (i === p && curIsException) out.push({ code: s.code, needsReason: false, kind: 'resume' });
    else if (i < p) out.push({ code: s.code, needsReason: true, kind: 'back' });
  });
  for (const s of stages) {
    if (exceptionCanonicals.has(s.canonical) && s.code !== current) out.push({ code: s.code, needsReason: true, kind: 'exception' });
  }
  const order = { next: 0, resume: 1, exception: 2, back: 3 } as const;
  return out.sort((a, b) => order[a.kind] - order[b.kind]);
}

/** A stage's name in the interface language (falls back to English, then the code). */
export function stageName(t: Template, level: StageLevel, code: string | null, locale: string): string {
  if (!code) return '—';
  const s = stagesOf(t, level).find((x) => x.code === code);
  if (!s) return code;
  return locale === 'te' && s.name_te ? s.name_te : s.name_en;
}

// ---------------------------------------------------------------------------------------------
// Result schemas
// ---------------------------------------------------------------------------------------------
const bool = z.boolean().nullable().optional().transform((v) => v === true);
const json = z.unknown();

export const vocabSchema = z.object({
  canonical: z.array(z.object({ code: z.string(), name_en: z.string(), name_te: text, description_en: text, reason_required: z.boolean() })),
  reasons: z.array(z.object({ code: z.string(), name_en: z.string(), name_te: text, note_required: z.boolean() })),
  programmes: z.array(z.object({ id: uuid, code: z.string(), category_code: z.string(), name_en: z.string(), name_te: text })),
});
export type ProjVocab = z.infer<typeof vocabSchema>;

export const projectTypeSchema = z.object({
  id: uuid, code: z.string(), version: z.coerce.number().int(), is_state: z.boolean(), name_en: z.string(), name_te: text,
  description_en: text, description_te: text, category_code: text, programme_id: opt(uuid), programme_code: text,
  template: templateSchema, published_at: opt(isoDateTime), enterprise_pipeline: z.boolean(),
});
export type ProjectType = z.infer<typeof projectTypeSchema>;

export const projOverviewSchema = z.object({
  district: districtHeadSchema,
  today: isoDate,
  projects: num,
  by_status: z.array(z.object({ code: z.string(), name_en: z.string(), name_te: text, n: num })),
  by_programme: z.array(z.object({ programme_id: opt(uuid), code: text, name_en: text, name_te: text, projects: num, units: num, achieved: num })),
  units: z.object({ total: num, achieved: num }),
  pending_reviews: num,
  pending_mine: num,
  delayed_milestones: num,
  can: z.object({ create_district: z.boolean(), update_district: z.boolean(), review_district: z.boolean() }),
});
export type ProjOverview = z.infer<typeof projOverviewSchema>;

export const projectRowSchema = z.object({
  id: uuid, code: z.string(), name_en: z.string(), name_te: text, description: text, source_reference: text, sanctioned_on: opt(isoDate),
  start_date: isoDate, sanctioned_amount: optNum, details: z.record(z.string(), json).nullable().transform((v) => v ?? {}),
  project_type_id: uuid, type_code: z.string(), type_version: z.coerce.number().int(), type_name_en: z.string(), type_name_te: text,
  template: templateSchema, programme_id: opt(uuid), programme_code: text, programme_name_en: text, programme_name_te: text,
  geo_unit_id: uuid, place_level: text, place_name_en: text, place_name_te: text, mandal_id: opt(uuid), mandal_name_en: text,
  mandal_name_te: text, stage_code: z.string(), canonical_status: z.string(), progress_stage_code: z.string(),
  stage_changed_at: isoDateTime, last_event_at: opt(isoDateTime), units_total: num, units_achieved: num, pending_events: num,
  milestones_total: num, milestones_reached: num, milestones_late: num, next_milestone_name_en: text, next_milestone_name_te: text,
  next_milestone_on: opt(isoDate), owner_name: text, trust_level: z.string(), row_version: z.coerce.number().int(),
  created_at: isoDateTime, updated_at: isoDateTime, updated_by_name: text,
});
export type ProjectRow = z.infer<typeof projectRowSchema>;

export const legRowSchema = z.object({
  id: uuid, seq: z.coerce.number().int(), key: z.string(), name_en: z.string(), name_te: text, category_code: text, is_lead: z.boolean(),
  status: z.enum(LEG_STATUSES), owner_name: text,
});
export type LegRow = z.infer<typeof legRowSchema>;

export const milestoneRowSchema = z.object({
  id: uuid, unit_id: opt(uuid), leg_id: opt(uuid), leg_name_en: text, leg_name_te: text, code: z.string(), name_en: z.string(), name_te: text,
  stage_code: z.string(), seq: z.coerce.number().int(), planned_on: opt(isoDate), actual_on: opt(isoDate), state: z.enum(MILESTONE_STATES),
  days_late: optNum, delay_reason_code: text, delay_reason_name_en: text, delay_reason_name_te: text, delay_note: text,
  reached_event_id: opt(uuid), row_version: z.coerce.number().int(),
});
export type MilestoneRow = z.infer<typeof milestoneRowSchema>;

export const eventRowSchema = z.object({
  id: uuid, unit_id: opt(uuid), unit_code: text, leg_id: opt(uuid), leg_name_en: text, leg_name_te: text, to_leg_id: opt(uuid),
  to_leg_name_en: text, to_leg_name_te: text, kind: z.enum(ALL_EVENT_KINDS), from_stage: text, to_stage: text, from_canonical: text,
  to_canonical: text, reason_code: text, reason_name_en: text, reason_name_te: text, note: text,
  quantities: z.record(z.string(), z.number()).nullable().transform((v) => v ?? {}), occurred_at: isoDateTime, recorded_at: isoDateTime,
  source: z.string(), review_state: z.enum(REVIEW_STATES), author_name: text, created_by_me: bool, reviewed_by_name: text,
  reviewed_at: opt(isoDateTime), review_note: text,
});
export type EventRow = z.infer<typeof eventRowSchema>;

export const assignmentRowSchema = z.object({
  id: uuid, leg_id: opt(uuid), leg_name_en: text, leg_name_te: text, unit_id: opt(uuid), unit_code: text, assignee_user_id: uuid,
  assignee_name: text, role: z.enum(ASSIGNMENT_ROLES), valid_from: isoDate, valid_to: opt(isoDate), is_current: z.boolean(), note: text,
  row_version: z.coerce.number().int(),
});
export type AssignmentRow = z.infer<typeof assignmentRowSchema>;

export const linkRowSchema = z.object({
  id: uuid, unit_id: opt(uuid), object_type: z.enum(LINK_OBJECT_TYPES), object_id: uuid, object_name_en: text, object_name_te: text,
  object_code: text, object_kind: text, role: z.string(), members_covered: optNum, valid_from: isoDate, valid_to: opt(isoDate),
  is_current: z.boolean(), note: text,
});
export type LinkRow = z.infer<typeof linkRowSchema>;

export const unitRowSchema = z.object({
  id: uuid, project_id: uuid, project_code: z.string(), project_name_en: z.string(), project_name_te: text, type_code: z.string(),
  leg_id: opt(uuid), code: z.string(), unit_kind: z.enum(UNIT_KINDS), label: text, sector_code: text, sector_name_en: text,
  sector_name_te: text, sector_group: opt(z.enum(['farm', 'non_farm'])), activity_en: text, activity_te: text,
  is_new_enterprise: z.boolean().nullable().optional().transform((v) => v ?? null), investment_amount: optNum, credit_amount: optNum,
  credit_programme_id: opt(uuid), credit_programme_code: text, credit_programme_name_en: text, credit_programme_name_te: text,
  start_date: isoDate, geo_unit_id: uuid, place_level: text, place_name_en: text, place_name_te: text, mandal_id: opt(uuid),
  mandal_name_en: text, mandal_name_te: text, stage_code: z.string(), stage_name_en: text, stage_name_te: text,
  canonical_status: z.string(), progress_stage_code: z.string(), achieved: z.boolean(), stage_changed_at: isoDateTime,
  last_event_at: opt(isoDateTime), shg_link_id: opt(uuid), shg_id: opt(uuid), shg_name_en: text, shg_name_te: text, shg_code: text,
  pending_events: num, milestones_late: num, trust_level: z.string(), row_version: z.coerce.number().int(), created_at: isoDateTime,
  updated_at: isoDateTime, updated_by_name: text,
});
export type UnitRow = z.infer<typeof unitRowSchema>;

export const reviewRowSchema = z.object({
  id: uuid, project_id: uuid, project_code: z.string(), project_name_en: z.string(), project_name_te: text, unit_id: opt(uuid),
  unit_code: text, kind: z.enum(ALL_EVENT_KINDS), from_stage: text, to_stage: text, from_name_en: text, from_name_te: text,
  to_name_en: text, to_name_te: text, reason_code: text, reason_name_en: text, reason_name_te: text, note: text,
  quantities: z.record(z.string(), z.number()).nullable().transform((v) => v ?? {}), occurred_at: isoDateTime, recorded_at: isoDateTime,
  leg_name_en: text, to_leg_name_en: text, author_name: text, place_name_en: text, place_name_te: text,
});
export type ReviewRow = z.infer<typeof reviewRowSchema>;

export const pipelineSchema = z.object({
  type: z.object({ id: uuid, code: z.string(), version: z.coerce.number().int(), name_en: z.string(), name_te: text, description_en: text,
    sources_en: text, sectors: z.array(sectorSchema) }),
  stages: z.array(z.object({ code: z.string(), name_en: z.string(), name_te: text, canonical: z.string(), exception: z.boolean(),
    achieves: z.boolean(), description_en: text, at: num, reached: optNum })),
  totals: z.object({ units: num, achieved: num, farm: num, non_farm: num, new: num, existing: num, farm_achieved: num, non_farm_achieved: num }),
  cancelled: num,
  by_sector: z.array(z.object({ code: text, n: num, achieved: num })),
  by_mandal: z.array(z.object({ mandal_id: uuid, name_en: z.string(), name_te: text, n: num, achieved: num })),
  projects: z.array(z.object({ id: uuid, code: z.string(), name_en: z.string(), name_te: text, geo_unit_id: uuid })),
});
export type Pipeline = z.infer<typeof pipelineSchema>;

export const recordedEventSchema = z.object({ event_id: uuid, review_state: z.enum(REVIEW_STATES), duplicate: z.boolean() });
export type RecordedEvent = z.infer<typeof recordedEventSchema>;
