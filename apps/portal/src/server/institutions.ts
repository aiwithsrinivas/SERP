import 'server-only';
import { forbidden } from 'next/navigation';
import { cache } from 'react';
import {
  instHistorySchema, instLinkOptionSchema, instLinkSchema, instListRowSchema, instOverviewSchema, instParentOptionSchema, instRecordSchema,
  instRegistrationSchema, instTypeSchema, savedInstitutionSchema,
  type InstHistoryRow, type InstLink, type InstLinkOption, type InstListRow, type InstOverview, type InstParentOption, type InstRecord,
  type InstRegistration, type InstType, type SavedInstitution,
} from '@serp/db';
import { permissionOf } from '@/lib/nav';
import type { InstitutionForm, ListFilters, RegistrationForm } from '@/lib/institutions-forms';
import type { Backend } from './backend';
import { requireDistrict, type DistrictSession } from './session';

/**
 * Institution Registry data access (DATABASE_DESIGN §4.5): typed calls of the portal.inst_* functions. Every result is
 * validated with Zod; RLS and the rule triggers decide every row.
 */
export interface InstitutionsSession extends DistrictSession {
  overview: InstOverview;
  types: InstType[];
}

const s = (v: string | number | boolean | null | undefined): string | null => (v === null || v === undefined ? null : String(v));

export const instTypes = cache(async (be: Backend): Promise<InstType[]> => instTypeSchema.array().parse(await be.rpc('inst_types', {})));

export const instOverview = cache(async (be: Backend, district: string): Promise<InstOverview | null> => {
  const raw = await be.rpc('inst_overview', { p_district_code: district });
  return raw === null ? null : instOverviewSchema.parse(raw);
});

/** `/d/[district]/institutions/…`: the district must be the user's, and the user needs the section's permission. */
export async function requireInstitutions(district: string, permission = permissionOf('institutions.registry')): Promise<InstitutionsSession> {
  const session = await requireDistrict(district);
  if (!session.permissions.has(permission)) forbidden();
  const [overview, types] = await Promise.all([instOverview(session.be, district), instTypes(session.be)]);
  if (!overview) forbidden();
  return { ...session, overview, types };
}

export async function listInstitutions(be: Backend, district: string, type: string, f: ListFilters, limit: number, offset: number): Promise<InstListRow[]> {
  return instListRowSchema.array().parse(await be.rpc('inst_list', {
    p_district_code: district, p_type_code: type, p_mandal_id: f.mandal, p_status: f.status, p_completeness: f.completeness,
    p_trust: f.trust, p_search: f.q, p_limit: s(limit), p_offset: s(offset),
  }));
}

export async function getInstitution(be: Backend, district: string, id: string): Promise<InstRecord | null> {
  const raw = await be.rpc('inst_get', { p_district_code: district, p_id: id });
  return raw === null ? null : instRecordSchema.parse(raw);
}

export async function institutionLinks(be: Backend, district: string, id: string): Promise<InstLink[]> {
  return instLinkSchema.array().parse(await be.rpc('inst_links', { p_district_code: district, p_id: id }));
}

export async function institutionRegistrations(be: Backend, district: string, id: string): Promise<InstRegistration[]> {
  return instRegistrationSchema.array().parse(await be.rpc('inst_registrations', { p_district_code: district, p_id: id }));
}

export async function parentOptions(be: Backend, district: string, type: string, geoUnitId: string | null): Promise<InstParentOption[]> {
  return instParentOptionSchema.array().parse(await be.rpc('inst_parent_options', {
    p_district_code: district, p_type_code: type, p_geo_unit_id: geoUnitId, p_search: null,
  }));
}

/**
 * Institutions that may be linked in a role (CHC manager, IFC FPO): the types come from configuration
 * (inst.institution_types.link_roles); only institutions the caller can read (security invoker).
 */
export async function linkOptions(be: Backend, district: string, role: string, search: string | null, limit = 50): Promise<InstLinkOption[]> {
  return instLinkOptionSchema.array().parse(await be.rpc('inst_link_options', {
    p_district_code: district, p_link_role: role, p_search: search, p_limit: s(limit),
  }));
}

export async function institutionHistory(be: Backend, district: string, id: string): Promise<InstHistoryRow[]> {
  return instHistorySchema.array().parse(await be.rpc('inst_history', { p_district_code: district, p_id: id }));
}

export async function saveInstitution(be: Backend, f: InstitutionForm): Promise<SavedInstitution> {
  const rows = savedInstitutionSchema.array().length(1).parse(await be.rpc('inst_save', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_type_code: f.type, p_geo_unit_id: f.geoUnitId,
    p_official_code: f.officialCode, p_name_en: f.nameEn, p_name_te: f.nameTe, p_formed_on: f.formedOn, p_status: f.status,
    p_parent_id: f.parentId, p_details: f.details === null ? null : JSON.stringify(f.details),
  }));
  return rows[0]!;
}

export async function saveRegistration(be: Backend, f: RegistrationForm): Promise<string> {
  return String(await be.rpc('inst_save_registration', {
    p_district_code: f.district, p_institution_id: f.institutionId, p_id: f.id, p_row_version: s(f.rowVersion),
    p_registration_type: f.registrationType, p_authority: f.authority, p_number: f.number, p_registered_on: f.registeredOn,
    p_valid_until: f.validUntil, p_compliance_status: f.complianceStatus, p_note: f.note, p_remove: s(f.remove),
  }));
}

export async function verifyItem(be: Backend, district: string, item: 'institution' | 'registration', id: string, action: 'verify' | 'unverify'): Promise<string> {
  return String(await be.rpc('inst_verify', { p_district_code: district, p_item: item, p_id: id, p_action: action }));
}
