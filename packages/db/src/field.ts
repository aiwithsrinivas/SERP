import { z } from 'zod';
import { isoDate, isoDateTime, opt, optNum, text, uuid } from './agri-common';
import { formDefinitionSchema } from './forms';

/**
 * Field visits, field reports, IFC consolidation and evidence (DATABASE_DESIGN §8.2): the fixed vocabulary of the field
 * tables, the portal.field_* RPC catalogue entries and the Zod result schemas. Client-safe subpath `@serp/db/field`
 * (zod only, never the secret key). Forms are configuration (config.forms), never listed here.
 */
export const VISIT_PURPOSES = ['monitoring', 'verification', 'joint_inspection', 'handholding', 'fund_verification'] as const;
export const SUBJECT_TYPES = ['institution', 'ifc_cluster', 'chc_centre', 'project_unit'] as const;
export const REPORT_STATUSES = ['draft', 'submitted', 'accepted', 'returned'] as const;
export const REPORT_KINDS = ['field_report', 'ifc_consolidated'] as const;
export const REPORT_EVENT_KINDS = ['created', 'submitted', 'resubmitted', 'accepted', 'returned'] as const;
export const LOCATION_PRECISIONS = ['none', 'coarse', 'exact'] as const;
/** Evidence MIME allow-list (field.evidence check constraint; the bucket's allowed_mime_types). */
export const EVIDENCE_MIME_TYPES = ['image/jpeg', 'image/png', 'image/webp', 'application/pdf'] as const;
export const EVIDENCE_BUCKET = 'field-evidence';
/** Institution-registry link role a type needs to be a visit / report subject (inst.institution_types.link_roles). */
export const FIELD_SUBJECT_LINK_ROLE = 'field_subject';
/** Record tabs of the field section (route segments below /d/{district}/field). */
export const FIELD_SECTIONS = ['visits', 'reports', 'mine', 'review'] as const;

export type VisitPurpose = (typeof VISIT_PURPOSES)[number];
export type SubjectType = (typeof SUBJECT_TYPES)[number];
export type ReportStatus = (typeof REPORT_STATUSES)[number];
export type ReportKind = (typeof REPORT_KINDS)[number];
export type EvidenceMime = (typeof EVIDENCE_MIME_TYPES)[number];
export type LocationPrecision = (typeof LOCATION_PRECISIONS)[number];

/** portal.field_* functions (migration 20261130200100_portal_field_rpc.sql); merged into the portal catalogue. */
export const fieldRpc = {
  field_forms: { returns: 'rows', args: ['p_district_code'], service: false },
  field_overview: { returns: 'json', args: ['p_district_code'], service: false },
  field_visits: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  field_reports: { returns: 'rows', args: ['p_district_code', 'p_id', 'p_scope'], service: false },
  field_report: { returns: 'json', args: ['p_district_code', 'p_id'], service: false },
  field_link_candidates: { returns: 'rows', args: ['p_district_code', 'p_report_id'], service: false },
  field_evidence: { returns: 'rows', args: ['p_district_code', 'p_visit_id', 'p_report_id', 'p_id'], service: false },
  field_subject_options: { returns: 'rows', args: ['p_district_code', 'p_subject_type', 'p_search'], service: false },
  field_save_visit: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_geo_unit_id', 'p_subject_type', 'p_subject_id', 'p_visited_on', 'p_purpose', 'p_notes',
      'p_location_consent', 'p_location_precision', 'p_latitude', 'p_longitude', 'p_accuracy_m', 'p_task_id', 'p_source', 'p_client_uuid'],
    service: false,
  },
  field_save_report: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_form_version_id', 'p_geo_unit_id', 'p_subject_type', 'p_subject_id', 'p_period_start',
      'p_period_end', 'p_answers', 'p_submit', 'p_task_id', 'p_visit_id', 'p_source', 'p_client_uuid'],
    service: false,
  },
  field_review_report: { returns: 'scalar', args: ['p_district_code', 'p_id', 'p_decision', 'p_note'], service: false },
  field_set_links: { returns: 'scalar', args: ['p_district_code', 'p_report_id', 'p_linked'], service: false },
  field_add_evidence: {
    returns: 'rows',
    args: ['p_district_code', 'p_visit_id', 'p_report_id', 'p_mime_type', 'p_bytes', 'p_sha256', 'p_caption', 'p_captured_at', 'p_location_consent',
      'p_location_precision', 'p_latitude', 'p_longitude', 'p_accuracy_m', 'p_client_uuid'],
    service: false,
  },
  field_confirm_evidence: { returns: 'scalar', args: ['p_district_code', 'p_id'], service: false },
} as const;

const bool = z.boolean().nullable().optional().transform((v) => v === true);
const int = z.coerce.number().int();

export const fieldFormSchema = z.object({
  form_key: z.string(),
  purpose: z.enum(REPORT_KINDS),
  title_en: z.string(),
  title_te: text,
  description_en: text,
  description_te: text,
  is_sample: z.boolean(),
  version_id: uuid,
  version: int,
  definition: formDefinitionSchema,
  published_at: isoDateTime,
  can_submit: bool,
});
export type FieldForm = z.infer<typeof fieldFormSchema>;

const counts = z.object({ draft: int, submitted: int, accepted: int, returned: int });
export const fieldOverviewSchema = z.object({
  district: z.object({ id: uuid, code: z.string() }),
  today: isoDate,
  month_start: isoDate,
  review_due_days: int,
  max_evidence_bytes: int,
  visits_month: int,
  my_visits_month: int,
  reports: counts,
  mine: counts,
  to_review: int,
  overdue_review: int,
});
export type FieldOverview = z.infer<typeof fieldOverviewSchema>;

const placeCols = {
  geo_unit_id: uuid,
  place_level: text,
  place_name_en: text,
  place_name_te: text,
  mandal_id: opt(uuid),
  mandal_name_en: text,
  mandal_name_te: text,
  subject_type: opt(z.enum(SUBJECT_TYPES)),
  subject_id: opt(uuid),
  subject_name_en: text,
  subject_name_te: text,
};

export const visitRowSchema = z.object({
  id: uuid,
  visited_on: isoDate,
  purpose: z.enum(VISIT_PURPOSES),
  ...placeCols,
  notes: text,
  location_consent: z.boolean(),
  location_precision: z.enum(LOCATION_PRECISIONS),
  latitude: optNum,
  longitude: optNum,
  accuracy_m: optNum,
  visitor_name: text,
  is_mine: bool,
  evidence_count: int,
  task_id: opt(uuid),
  source: z.string(),
  created_at: isoDateTime,
  row_version: int,
});
export type VisitRow = z.infer<typeof visitRowSchema>;

export const reportRowSchema = z.object({
  id: uuid,
  kind: z.enum(REPORT_KINDS),
  form_key: z.string(),
  form_title_en: z.string(),
  form_title_te: text,
  is_sample: z.boolean(),
  version: int,
  status: z.enum(REPORT_STATUSES),
  period_start: isoDate,
  period_end: isoDate,
  ...placeCols,
  reporter_name: text,
  is_mine: bool,
  can_review: bool,
  submitted_at: opt(isoDateTime),
  first_submitted_at: opt(isoDateTime),
  reviewed_at: opt(isoDateTime),
  reviewer_name: text,
  review_note: text,
  days_waiting: opt(int),
  overdue: bool,
  evidence_count: int,
  links_count: int,
  task_id: opt(uuid),
  visit_id: opt(uuid),
  source: z.string(),
  created_at: isoDateTime,
  updated_at: isoDateTime,
  row_version: int,
});
export type ReportRow = z.infer<typeof reportRowSchema>;

const answersObject = z.record(z.string(), z.unknown());
export const reportDetailSchema = z.object({
  id: uuid,
  form_version_id: uuid,
  definition: formDefinitionSchema,
  form_version: int,
  answers: answersObject,
  submission_state: z.enum(['draft', 'final']),
  last_return_note: text,
  versions: z.array(z.object({ submission_id: uuid, form_version: int, state: z.enum(['draft', 'final']), finalized_at: opt(isoDateTime),
    answers: answersObject })),
  events: z.array(z.object({ kind: z.enum(REPORT_EVENT_KINDS), version: int, note: text, occurred_at: isoDateTime, actor_name: text, by_me: bool })),
  links: z.array(z.object({ id: uuid, form_key: z.string(), period_start: isoDate, period_end: isoDate, place_name_en: text, place_name_te: text,
    reporter_name: text })),
  figures: z.array(z.object({ form_key: z.string(), key: z.string(), type: z.enum(['number', 'count', 'yes_no']), label_en: z.string(),
    label_te: text, unit_en: text, unit_te: text, total: optNum, answered: int, reports: int })),
});
export type ReportDetail = z.infer<typeof reportDetailSchema>;

export const linkCandidateSchema = z.object({
  id: uuid,
  form_key: z.string(),
  form_title_en: z.string(),
  form_title_te: text,
  period_start: isoDate,
  period_end: isoDate,
  place_name_en: text,
  place_name_te: text,
  subject_name_en: text,
  subject_name_te: text,
  reporter_name: text,
  accepted_at: opt(isoDateTime),
  linked: z.boolean(),
});
export type LinkCandidate = z.infer<typeof linkCandidateSchema>;

export const evidenceRowSchema = z.object({
  id: uuid,
  visit_id: opt(uuid),
  report_id: opt(uuid),
  mime_type: z.enum(EVIDENCE_MIME_TYPES),
  bytes: int,
  sha256: z.string(),
  caption: text,
  captured_at: opt(isoDateTime),
  location_consent: z.boolean(),
  location_precision: z.enum(LOCATION_PRECISIONS),
  latitude: optNum,
  longitude: optNum,
  storage_bucket: z.string(),
  storage_path: z.string(),
  stored_at: opt(isoDateTime),
  created_at: isoDateTime,
  is_mine: bool,
});
export type EvidenceRow = z.infer<typeof evidenceRowSchema>;

export const subjectOptionSchema = z.object({ id: uuid, name_en: z.string(), name_te: text, place_name_en: text, place_name_te: text });
export type SubjectOption = z.infer<typeof subjectOptionSchema>;

export const savedReportSchema = z.object({ report_id: uuid, status: z.enum(REPORT_STATUSES), version: int, duplicate: z.boolean() });
export type SavedReport = z.infer<typeof savedReportSchema>;
export const savedVisitSchema = z.object({ saved_id: uuid, duplicate: z.boolean() });
export const addedEvidenceSchema = z.object({ evidence_id: uuid, storage_bucket: z.string(), storage_path: z.string(), stored: z.boolean(),
  duplicate: z.boolean() });
export type AddedEvidence = z.infer<typeof addedEvidenceSchema>;

/** First and last day (YYYY-MM-DD) of a month given as YYYY-MM. */
export function monthBounds(month: string): { start: string; end: string } | null {
  const m = /^(\d{4})-(\d{2})$/.exec(month);
  if (!m) return null;
  const y = Number(m[1]);
  const mo = Number(m[2]);
  if (mo < 1 || mo > 12 || y < 2000 || y > 2100) return null;
  const last = new Date(Date.UTC(y, mo, 0)).getUTCDate();
  return { start: `${m[1]}-${m[2]}-01`, end: `${m[1]}-${m[2]}-${String(last).padStart(2, '0')}` };
}

/** File extension of an allowed evidence MIME type (as field.evidence_extension). */
export function evidenceExtension(mime: string): string | null {
  return ({ 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp', 'application/pdf': 'pdf' } as Record<string, string>)[mime] ?? null;
}

/** A storage path the database would set: district/<code>/field/<yyyy>/<mm>/<uuid>.<ext> (checked again by the file stores). */
export const EVIDENCE_PATH = /^district\/[A-Za-z0-9_-]+\/field\/[0-9]{4}\/[0-9]{2}\/[0-9a-f-]{36}\.(jpg|png|webp|pdf)$/;
