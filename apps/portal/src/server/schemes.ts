import 'server-only';
import { forbidden } from 'next/navigation';
import { cache } from 'react';
import {
  achievementRowSchema, schemeOverviewSchema, schemeRowSchema, targetRowSchema,
  type AchievementRecord, type SchemeOverview, type SchemeRow, type TargetRecord,
} from '@serp/db/schemes';
import { permissionOf } from '@/lib/nav';
import type { CatalogueForm, DistrictSettingForm, TargetForm } from '@/lib/scheme-forms';
import type { Backend } from './backend';
import { requireDistrict, type DistrictSession } from './session';

/**
 * Scheme catalogue slice 1 data access (DATABASE_DESIGN §14.1.3): typed calls of portal.scheme_* / portal.target_*.
 * Every result is validated with Zod; RLS, the delegation checks and the guards in the database decide every row.
 */

const s = (v: string | number | boolean | null | undefined): string | null => (v === null || v === undefined ? null : String(v));

export const schemeOverview = cache(async (be: Backend, district: string): Promise<SchemeOverview | null> => {
  const raw = await be.rpc('scheme_overview', { p_district_code: district });
  return raw === null ? null : schemeOverviewSchema.parse(raw);
});

export const schemeCatalogue = cache(async (be: Backend, district: string, code: string | null = null): Promise<SchemeRow[]> =>
  schemeRowSchema.array().parse(await be.rpc('scheme_catalogue', { p_district_code: district, p_programme_code: code })));

export async function schemeTargets(be: Backend, district: string, opts: { code?: string | null; fy?: string | null; id?: string | null } = {}): Promise<TargetRecord[]> {
  return targetRowSchema.array().parse(await be.rpc('scheme_targets', {
    p_district_code: district, p_programme_code: opts.code ?? null, p_financial_year: opts.fy ?? null, p_id: opts.id ?? null,
  }));
}

export async function schemeAchievement(be: Backend, district: string, opts: { code?: string | null; fy?: string | null; quarter?: number | null } = {}): Promise<AchievementRecord[]> {
  return achievementRowSchema.array().parse(await be.rpc('scheme_achievement', {
    p_district_code: district, p_programme_code: opts.code ?? null, p_financial_year: opts.fy ?? null, p_quarter: s(opts.quarter),
  }));
}

export async function setDistrictScheme(be: Backend, f: DistrictSettingForm): Promise<string> {
  return String(await be.rpc('scheme_set_district', {
    p_district_code: f.district, p_programme_code: f.code, p_status: f.status, p_local_name_en: f.localNameEn,
    p_local_name_te: f.localNameTe, p_note_en: f.noteEn, p_row_version: s(f.rowVersion),
  }));
}

export async function saveTarget(be: Backend, f: TargetForm): Promise<string> {
  return String(await be.rpc('target_save', {
    p_district_code: f.district, p_programme_code: f.code, p_geo_unit_id: f.geoUnitId, p_financial_year: f.financialYear,
    p_quarter: s(f.quarter), p_target_value: s(f.value), p_source_note_en: f.sourceNoteEn, p_source_note_te: f.sourceNoteTe,
    p_id: f.id, p_row_version: s(f.rowVersion),
  }));
}

export async function verifyTarget(be: Backend, district: string, id: string, rowVersion: number): Promise<string> {
  return String(await be.rpc('target_verify', { p_district_code: district, p_id: id, p_row_version: s(rowVersion) }));
}

export async function saveCatalogue(be: Backend, f: CatalogueForm): Promise<string> {
  return String(await be.rpc('scheme_catalogue_save', {
    p_programme_code: f.code, p_row_version: s(f.rowVersion), p_category_code: f.categoryCode, p_name_en: f.nameEn,
    p_name_te: f.nameTe, p_full_name_en: f.fullNameEn, p_name_confirmed: s(f.nameConfirmed), p_sector_code: f.sectorCode,
    p_beneficiary_type: f.beneficiaryType, p_funding_source_en: f.fundingSourceEn, p_eligibility_summary_en: f.eligibilityEn,
    p_eligibility_summary_te: f.eligibilityTe, p_facts_source_en: f.factsSourceEn, p_measure_indicator_code: f.measureIndicatorCode,
  }));
}

export interface SchemesSession extends DistrictSession {
  overview: SchemeOverview;
}

/** `/d/[district]/schemes/…`: the district must be the user's, and the user needs the section's permission. */
export async function requireSchemes(district: string): Promise<SchemesSession> {
  const session = await requireDistrict(district);
  if (!session.permissions.has(permissionOf('schemes.catalogue'))) forbidden();
  const overview = await schemeOverview(session.be, district);
  if (!overview) forbidden();
  return { ...session, overview };
}
