import 'server-only';
import { forbidden } from 'next/navigation';
import { cache } from 'react';
import {
  assignmentRowSchema, eventRowSchema, legRowSchema, linkRowSchema, milestoneRowSchema, pipelineSchema, projOverviewSchema,
  projectRowSchema, projectTypeSchema, recordedEventSchema, reviewRowSchema, savedRowSchema, unitRowSchema, vocabSchema,
  type AssignmentRow, type EventRow, type LegRow, type LinkRow, type MilestoneRow, type Pipeline, type ProjOverview, type ProjVocab,
  type ProjectRow, type ProjectType, type RecordedEvent, type ReviewRow, type UnitRow,
} from '@serp/db';
import { permissionOf } from '@/lib/nav';
import type { AssignmentForm, EventForm, LinkForm, ProjectForm, UnitForm } from '@/lib/projects-forms';
import type { Backend } from './backend';
import { requireDistrict, type DistrictSession } from './session';

/**
 * Project-spine data access (DATABASE_DESIGN §14.1.2): typed calls of the portal.proj_* functions. Every result is validated
 * with Zod; RLS and the spine's guards in the database decide every row and step.
 */
export interface ProjSession extends DistrictSession {
  overview: ProjOverview;
}

const s = (v: string | number | boolean | null | undefined): string | null => (v === null || v === undefined ? null : String(v));

export const projOverview = cache(async (be: Backend, district: string): Promise<ProjOverview | null> => {
  const raw = await be.rpc('proj_overview', { p_district_code: district });
  return raw === null ? null : projOverviewSchema.parse(raw);
});

/** `/d/[district]/projects/…`: the district must be the user's and the user needs the permission (default: the menu entry's). */
export async function requireProjects(district: string, permission = permissionOf('projects.projects')): Promise<ProjSession> {
  const session = await requireDistrict(district);
  if (!session.permissions.has(permission)) forbidden();
  const overview = await projOverview(session.be, district);
  if (!overview) forbidden();
  return { ...session, overview };
}

/** `/d/[district]/entrepreneurs/…`: needs the pipeline entry's permission (proj.unit.read). */
export async function requireEntrepreneurs(district: string, permission = permissionOf('projects.entrepreneurs')): Promise<ProjSession> {
  return requireProjects(district, permission);
}

export const projVocab = cache(async (be: Backend): Promise<ProjVocab> => vocabSchema.parse(await be.rpc('proj_vocab', {})));
export const projTypes = cache(async (be: Backend, district: string): Promise<ProjectType[]> =>
  projectTypeSchema.array().parse(await be.rpc('proj_types', { p_district_code: district })));
export const listProjects = cache(async (be: Backend, district: string, id: string | null = null): Promise<ProjectRow[]> =>
  projectRowSchema.array().parse(await be.rpc('proj_projects', { p_district_code: district, p_id: id })));
export async function oneProject(be: Backend, district: string, id: string): Promise<ProjectRow | null> {
  return (await listProjects(be, district, id))[0] ?? null;
}
export const listLegs = cache(async (be: Backend, district: string, projectId: string): Promise<LegRow[]> =>
  legRowSchema.array().parse(await be.rpc('proj_legs', { p_district_code: district, p_project_id: projectId })));
export const listMilestones = cache(async (be: Backend, district: string, projectId: string, unitId: string | null): Promise<MilestoneRow[]> =>
  milestoneRowSchema.array().parse(await be.rpc('proj_milestones', { p_district_code: district, p_project_id: projectId, p_unit_id: unitId })));
export const listEvents = cache(async (be: Backend, district: string, projectId: string, unitId: string | null): Promise<EventRow[]> =>
  eventRowSchema.array().parse(await be.rpc('proj_events', { p_district_code: district, p_project_id: projectId, p_unit_id: unitId })));
export const listAssignments = cache(async (be: Backend, district: string, projectId: string): Promise<AssignmentRow[]> =>
  assignmentRowSchema.array().parse(await be.rpc('proj_assignments', { p_district_code: district, p_project_id: projectId })));
export const listLinks = cache(async (be: Backend, district: string, projectId: string, unitId: string | null): Promise<LinkRow[]> =>
  linkRowSchema.array().parse(await be.rpc('proj_links', { p_district_code: district, p_project_id: projectId, p_unit_id: unitId })));
export const listUnits = cache(async (be: Backend, district: string, projectId: string | null, id: string | null, typeCode: string | null): Promise<UnitRow[]> =>
  unitRowSchema.array().parse(await be.rpc('proj_units', { p_district_code: district, p_project_id: projectId, p_id: id, p_type_code: typeCode })));
export async function oneUnit(be: Backend, district: string, id: string): Promise<UnitRow | null> {
  return (await listUnits(be, district, null, id, null))[0] ?? null;
}
export const reviewQueue = cache(async (be: Backend, district: string): Promise<ReviewRow[]> =>
  reviewRowSchema.array().parse(await be.rpc('proj_review_queue', { p_district_code: district })));
export const pipeline = cache(async (be: Backend, district: string, typeCode: string, mandalId: string | null): Promise<Pipeline | null> => {
  const raw = await be.rpc('proj_pipeline', { p_district_code: district, p_type_code: typeCode, p_mandal_id: mandalId });
  return raw === null ? null : pipelineSchema.parse(raw);
});

const saved = (rows: unknown): string => savedRowSchema.array().length(1).parse(rows)[0]!.saved_id;

export async function saveProject(be: Backend, f: ProjectForm, details: Record<string, unknown>): Promise<string> {
  return saved(await be.rpc('proj_save_project', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_project_type_id: f.projectTypeId, p_programme_id: f.programmeId,
    p_name_en: f.nameEn, p_name_te: f.nameTe, p_geo_unit_id: f.geoUnitId, p_description: f.description, p_source_reference: f.sourceReference,
    p_sanctioned_on: f.sanctionedOn, p_start_date: f.startDate, p_sanctioned_amount: s(f.sanctionedAmount), p_details: JSON.stringify(details),
    p_owner_user_id: f.id ? null : f.ownerUserId,
  }));
}

export async function saveUnit(be: Backend, f: UnitForm): Promise<string> {
  return saved(await be.rpc('proj_save_unit', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_project_id: f.projectId, p_unit_kind: f.unitKind,
    p_label: f.label, p_geo_unit_id: f.geoUnitId, p_sector_code: f.sectorCode, p_activity_en: f.activityEn, p_activity_te: f.activityTe,
    p_is_new_enterprise: s(f.enterpriseStatus), p_investment_amount: s(f.investmentAmount), p_credit_amount: s(f.creditAmount),
    p_credit_programme_id: f.creditProgrammeId, p_start_date: f.startDate, p_shg_institution_id: f.shgId,
  }));
}

export async function recordEvent(be: Backend, f: EventForm): Promise<RecordedEvent> {
  const rows = await be.rpc('proj_record_event', {
    p_district_code: f.district, p_project_id: f.projectId, p_unit_id: f.unitId, p_leg_id: f.legId, p_kind: f.kind, p_to_stage: f.toStage,
    p_occurred_on: f.occurredOn, p_note: f.note, p_reason_code: f.reasonCode, p_quantities: JSON.stringify(f.quantities),
    p_to_leg_id: f.toLegId, p_client_uuid: f.clientUuid,
  });
  return recordedEventSchema.array().length(1).parse(rows)[0]!;
}

export async function reviewEvent(be: Backend, district: string, id: string, decision: 'accept' | 'return', note: string | null): Promise<void> {
  await be.rpc('proj_review_event', { p_district_code: district, p_id: id, p_decision: decision, p_note: note });
}

export async function setDelayReason(be: Backend, district: string, milestoneId: string, reason: string | null, note: string | null): Promise<void> {
  await be.rpc('proj_set_delay_reason', { p_district_code: district, p_milestone_id: milestoneId, p_reason_code: reason, p_note: note });
}

export async function saveAssignment(be: Backend, f: AssignmentForm): Promise<string> {
  return saved(await be.rpc('proj_save_assignment', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_project_id: f.projectId, p_leg_id: f.legId, p_unit_id: null,
    p_assignee_user_id: f.assigneeUserId, p_role: f.role, p_valid_from: f.validFrom, p_valid_to: f.validTo, p_note: f.note,
  }));
}

export async function addLink(be: Backend, f: LinkForm): Promise<string> {
  return saved(await be.rpc('proj_add_link', {
    p_district_code: f.district, p_project_id: f.projectId, p_unit_id: f.unitId, p_object_type: f.objectType, p_object_id: f.objectId,
    p_role: f.role, p_members_covered: s(f.membersCovered), p_note: f.note,
  }));
}

export async function endLink(be: Backend, district: string, id: string): Promise<void> {
  await be.rpc('proj_end_link', { p_district_code: district, p_id: id });
}
