import 'server-only';
import { forbidden } from 'next/navigation';
import { cache } from 'react';
import {
  addedEvidenceSchema, evidenceRowSchema, fieldFormSchema, fieldOverviewSchema, linkCandidateSchema, reportDetailSchema, reportRowSchema,
  savedReportSchema, savedVisitSchema, subjectOptionSchema, visitRowSchema,
  type AddedEvidence, type EvidenceRow, type FieldForm, type FieldOverview, type LinkCandidate, type ReportDetail, type ReportRow,
  type SavedReport, type SubjectOption, type VisitRow,
} from '@serp/db';
import { FIELD_PERMISSIONS } from '@/lib/field-view';
import type { ReportForm, VisitForm } from '@/lib/field-forms';
import type { Backend } from './backend';
import { requireDistrict, type DistrictSession } from './session';
import { villageOptions } from './agri-places';
import { districtGeo } from './data';
import { localName } from '@/lib/names';

/**
 * Field visits, reports and evidence (DATABASE_DESIGN §8.2): typed calls of the portal.field_* functions. Every result is
 * validated with Zod; RLS and the field guards in the database decide every row and step.
 */
export interface FieldSession extends DistrictSession {
  overview: FieldOverview;
}

const s = (v: string | number | boolean | null | undefined): string | null => (v === null || v === undefined ? null : String(v));

export const fieldOverview = cache(async (be: Backend, district: string): Promise<FieldOverview | null> => {
  const raw = await be.rpc('field_overview', { p_district_code: district });
  return raw === null ? null : fieldOverviewSchema.parse(raw);
});

/**
 * `/d/[district]/field/…`: the district must be the user's and the user needs one of the field codes (a reader, a
 * reporter or a visitor), or the given permission. Pages check their own code again; the database decides every row.
 */
export async function requireField(district: string, permission: string | null = null): Promise<FieldSession> {
  const session = await requireDistrict(district);
  const ok = permission ? session.permissions.has(permission) : Object.values(FIELD_PERMISSIONS).some((p) => session.permissions.has(p));
  if (!ok) forbidden();
  const overview = await fieldOverview(session.be, district);
  if (!overview) forbidden();
  return { ...session, overview };
}

export const fieldForms = cache(async (be: Backend, district: string): Promise<FieldForm[]> =>
  fieldFormSchema.array().parse(await be.rpc('field_forms', { p_district_code: district })));
export const listVisits = cache(async (be: Backend, district: string, id: string | null = null): Promise<VisitRow[]> =>
  visitRowSchema.array().parse(await be.rpc('field_visits', { p_district_code: district, p_id: id })));
export const listReports = cache(async (be: Backend, district: string, scope: 'all' | 'mine' | 'review', id: string | null = null): Promise<ReportRow[]> =>
  reportRowSchema.array().parse(await be.rpc('field_reports', { p_district_code: district, p_id: id, p_scope: scope })));
export async function oneReport(be: Backend, district: string, id: string): Promise<ReportRow | null> {
  return (await listReports(be, district, 'all', id))[0] ?? null;
}
export const reportDetail = cache(async (be: Backend, district: string, id: string): Promise<ReportDetail | null> => {
  const raw = await be.rpc('field_report', { p_district_code: district, p_id: id });
  return raw === null ? null : reportDetailSchema.parse(raw);
});
export const linkCandidates = cache(async (be: Backend, district: string, reportId: string): Promise<LinkCandidate[]> =>
  linkCandidateSchema.array().parse(await be.rpc('field_link_candidates', { p_district_code: district, p_report_id: reportId })));
export const listEvidence = cache(async (be: Backend, district: string, visitId: string | null, reportId: string | null, id: string | null = null): Promise<EvidenceRow[]> =>
  evidenceRowSchema.array().parse(await be.rpc('field_evidence', { p_district_code: district, p_visit_id: visitId, p_report_id: reportId, p_id: id })));
export async function subjectOptions(be: Backend, district: string, type: string, search: string | null): Promise<SubjectOption[]> {
  return subjectOptionSchema.array().parse(await be.rpc('field_subject_options', { p_district_code: district, p_subject_type: type, p_search: search }));
}

export async function saveVisit(be: Backend, f: VisitForm): Promise<string> {
  const rows = await be.rpc('field_save_visit', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_geo_unit_id: f.geoUnitId, p_subject_type: f.subjectType,
    p_subject_id: f.subjectId, p_visited_on: f.visitedOn, p_purpose: f.purpose, p_notes: f.notes, p_location_consent: s(f.locationConsent),
    p_location_precision: f.locationPrecision, p_latitude: s(f.latitude), p_longitude: s(f.longitude), p_accuracy_m: s(f.accuracyM),
    p_task_id: f.taskId, p_source: 'portal', p_client_uuid: f.clientUuid,
  });
  return savedVisitSchema.array().length(1).parse(rows)[0]!.saved_id;
}

export async function saveReport(be: Backend, f: ReportForm, answers: Record<string, unknown>, submit: boolean): Promise<SavedReport> {
  const rows = await be.rpc('field_save_report', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_form_version_id: f.formVersionId, p_geo_unit_id: f.geoUnitId,
    p_subject_type: f.subjectType, p_subject_id: f.subjectId, p_period_start: f.periodStart, p_period_end: f.periodEnd,
    p_answers: JSON.stringify(answers), p_submit: s(submit), p_task_id: f.taskId, p_visit_id: f.visitId, p_source: 'portal', p_client_uuid: f.clientUuid,
  });
  return savedReportSchema.array().length(1).parse(rows)[0]!;
}

export async function reviewReport(be: Backend, district: string, id: string, decision: 'accept' | 'return', note: string | null): Promise<void> {
  await be.rpc('field_review_report', { p_district_code: district, p_id: id, p_decision: decision, p_note: note });
}

export async function setLinks(be: Backend, district: string, reportId: string, ids: string[]): Promise<void> {
  await be.rpc('field_set_links', { p_district_code: district, p_report_id: reportId, p_linked: JSON.stringify(ids) });
}

export interface EvidenceInput {
  district: string;
  visitId: string | null;
  reportId: string | null;
  mime: string;
  bytes: number;
  sha256: string;
  caption: string | null;
  capturedAt: string | null;
  clientUuid: string | null;
}

export async function addEvidence(be: Backend, e: EvidenceInput): Promise<AddedEvidence> {
  const rows = await be.rpc('field_add_evidence', {
    p_district_code: e.district, p_visit_id: e.visitId, p_report_id: e.reportId, p_mime_type: e.mime, p_bytes: String(e.bytes), p_sha256: e.sha256,
    p_caption: e.caption, p_captured_at: e.capturedAt, p_location_consent: 'false', p_location_precision: 'none', p_latitude: null,
    p_longitude: null, p_accuracy_m: null, p_client_uuid: e.clientUuid,
  });
  return addedEvidenceSchema.array().length(1).parse(rows)[0]!;
}

export async function confirmEvidence(be: Backend, district: string, id: string): Promise<void> {
  await be.rpc('field_confirm_evidence', { p_district_code: district, p_id: id });
}

/** Place picker props: the mandals the caller reaches, the district unit (their parent) and the current mandal / village. */
export async function fieldPlaceProps(be: Backend, district: string, locale: string,
  current: { geo_unit_id: string; place_level: string | null; mandal_id: string | null } | null) {
  const rows = await districtGeo(be, district, null);
  const mandals = rows.filter((r) => r.level === 'mandal');
  const districtUnitId = mandals[0]?.parent_id ?? rows.find((r) => r.level === 'district')?.id ?? '';
  const mandalId = current?.place_level === 'mandal' ? current.geo_unit_id : current?.mandal_id ?? null;
  const villageId = current?.place_level === 'village' ? current.geo_unit_id : null;
  return {
    districtUnitId,
    mandals: mandals.map((m) => ({ id: m.id, name: localName(locale, m.name_en, m.name_te) })),
    mandalId,
    villageId,
    villages: await villageOptions(be, district, mandalId, locale),
  };
}
