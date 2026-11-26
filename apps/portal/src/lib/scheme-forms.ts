import { districtCodeSchema, uuidSchema } from '@serp/auth';
import { BENEFICIARY_TYPES, isFinancialYear, type DistrictStatus } from '@serp/db/schemes';
import type { IndicatorUnit } from '@serp/db/dashboard';
import { z } from 'zod';
import { parseAmount, type FormFields } from './figure-forms';

/**
 * Forms and URL parameters of the scheme screens (DATABASE_DESIGN §14.1.3). Server actions validate with these, against
 * the registry and the district's places as the SERVER resolved them (never what the browser says); the database
 * validates again (portal.scheme_* / portal.target_* and the guards). Messages are i18n keys (`schemes.validation.*`).
 * Pure: unit-tested in test/schemes-view.test.ts.
 */
const V = (key: string) => `schemes.validation.${key}`;
const clean = (v: string | undefined) => (v ?? '').trim();
const optional = (v: string | undefined) => clean(v) || null;

/** A programme code in a URL segment (lower-case words joined by dots). */
export const SCHEME_CODE = /^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/;
export const isSchemeCode = (v: string) => SCHEME_CODE.test(v) && v.length <= 80;

type Result<T> = { ok: true; data: T } | { ok: false; fields: Record<string, string> };

const rowVersion = (v: string | undefined): number | null | 'bad' => {
  const x = clean(v);
  if (!x) return null;
  return /^\d{1,9}$/.test(x) && Number(x) > 0 ? Number(x) : 'bad';
};

// ---------------------------------------------------------------------------------------------
// Enable / disable a scheme for the district
// ---------------------------------------------------------------------------------------------
export interface DistrictSettingForm {
  district: string;
  code: string;
  status: DistrictStatus;
  localNameEn: string | null;
  localNameTe: string | null;
  noteEn: string | null;
  rowVersion: number | null;
}

export function parseDistrictSetting(fields: FormFields): Result<DistrictSettingForm> {
  const errors: Record<string, string> = {};
  const district = districtCodeSchema.safeParse(fields.district);
  const code = clean(fields.code);
  const status = clean(fields.status);
  if (!district.success || !isSchemeCode(code)) errors.form = V('invalid');
  if (status !== 'enabled' && status !== 'disabled') errors.status = V('required');
  const localNameEn = optional(fields.localNameEn);
  const localNameTe = optional(fields.localNameTe);
  const noteEn = optional(fields.noteEn);
  if (localNameEn && localNameEn.length > 160) errors.localNameEn = V('tooLong');
  if (localNameTe && localNameTe.length > 200) errors.localNameTe = V('tooLong');
  if (!noteEn) errors.noteEn = V('required');
  else if (noteEn.length > 1000) errors.noteEn = V('tooLong');
  const rv = rowVersion(fields.rowVersion);
  if (rv === 'bad') errors.form = V('invalid');
  if (Object.keys(errors).length > 0 || !district.success || rv === 'bad') return { ok: false, fields: errors };
  return { ok: true, data: { district: district.data, code, status: status as DistrictStatus, localNameEn, localNameTe, noteEn, rowVersion: rv } };
}

// ---------------------------------------------------------------------------------------------
// Set or change a target
// ---------------------------------------------------------------------------------------------
export interface TargetForm {
  district: string;
  code: string | null;
  geoUnitId: string | null;
  financialYear: string | null;
  quarter: number | null;
  value: number;
  sourceNoteEn: string;
  sourceNoteTe: string | null;
  id: string | null;
  rowVersion: number | null;
}

/** Period and place of a new target, from the step-1 URL (unknown values are refused, never guessed). */
export interface TargetKey {
  financialYear: string;
  quarter: number | null;
  /** 'district' or a mandal id. */
  place: string;
}

export function parseTargetKey(params: { fy?: string; quarter?: string; place?: string }, opts: {
  years: readonly string[]; places: ReadonlySet<string>;
}): TargetKey | null {
  const fy = clean(params.fy);
  const q = clean(params.quarter);
  const place = clean(params.place);
  if (!opts.years.includes(fy) || !isFinancialYear(fy)) return null;
  if (q !== '' && !/^[1-4]$/.test(q)) return null;
  if (place !== 'district' && !(uuidSchema.safeParse(place).success && opts.places.has(place))) return null;
  return { financialYear: fy, quarter: q === '' ? null : Number(q), place };
}

/**
 * Validates a target submission. A new target (no id) needs its scheme, an offered year, a quarter or none, and the
 * district or one of the district's mandals; a change (id + row version) only the value and the source. The value must
 * fit the unit of the scheme's measure (whole counts, % at most 100).
 */
export function parseTargetForm(fields: FormFields, opts: {
  unit: IndicatorUnit; years: readonly string[]; places: ReadonlySet<string>;
}): Result<TargetForm> {
  const errors: Record<string, string> = {};
  const district = districtCodeSchema.safeParse(fields.district);
  if (!district.success) errors.form = V('invalid');
  const idRaw = clean(fields.id);
  const id = idRaw ? (uuidSchema.safeParse(idRaw).success ? idRaw : null) : null;
  if (idRaw && !id) errors.form = V('invalid');
  const rv = rowVersion(fields.rowVersion);
  if (rv === 'bad' || (id !== null) !== (rv !== null)) errors.form = V('invalid');

  let code: string | null = null;
  let key: TargetKey | null = null;
  if (!idRaw) {
    code = clean(fields.code);
    if (!isSchemeCode(code)) errors.form = V('invalid');
    key = parseTargetKey({ fy: fields.financialYear, quarter: fields.quarter, place: fields.place }, opts);
    if (!key) errors.form = V('invalid');
  }

  const value = parseAmount(fields.value);
  if (value === null) errors.value = V('required');
  else if (Number.isNaN(value) || value < 0) errors.value = V('number');
  else if (opts.unit === 'count' && !Number.isInteger(value)) errors.value = V('whole');
  else if (opts.unit === 'percent' && value > 100) errors.value = V('percent');
  else if (value > 1e15) errors.value = V('number');

  const sourceNoteEn = clean(fields.sourceNoteEn);
  if (!sourceNoteEn) errors.sourceNoteEn = V('required');
  else if (sourceNoteEn.length > 1000) errors.sourceNoteEn = V('tooLong');
  const sourceNoteTe = optional(fields.sourceNoteTe);
  if (sourceNoteTe && sourceNoteTe.length > 1500) errors.sourceNoteTe = V('tooLong');

  if (Object.keys(errors).length > 0 || !district.success || value === null || rv === 'bad') return { ok: false, fields: errors };
  return {
    ok: true,
    data: {
      district: district.data, code, geoUnitId: key && key.place !== 'district' ? key.place : null,
      financialYear: key?.financialYear ?? null, quarter: key?.quarter ?? null, value, sourceNoteEn, sourceNoteTe, id, rowVersion: rv,
    },
  };
}

export const verifyTargetSchema = z.object({
  district: districtCodeSchema,
  code: z.string().regex(SCHEME_CODE).max(80),
  id: uuidSchema,
  rowVersion: z.coerce.number().int().positive(),
});

// ---------------------------------------------------------------------------------------------
// The state catalogue (Super Admin, or a delegated State Admin)
// ---------------------------------------------------------------------------------------------
export interface CatalogueForm {
  code: string;
  rowVersion: number | null;
  categoryCode: string | null;
  nameEn: string;
  nameTe: string | null;
  fullNameEn: string | null;
  nameConfirmed: boolean;
  sectorCode: string | null;
  beneficiaryType: string | null;
  fundingSourceEn: string | null;
  eligibilityEn: string | null;
  eligibilityTe: string | null;
  factsSourceEn: string | null;
  measureIndicatorCode: string | null;
}

export function parseCatalogueForm(fields: FormFields, opts: {
  categories: readonly string[]; sectors: readonly string[]; measures: readonly string[]; existing: ReadonlySet<string>;
}): Result<CatalogueForm> {
  const errors: Record<string, string> = {};
  const rv = rowVersion(fields.rowVersion);
  if (rv === 'bad') errors.form = V('invalid');
  const isNew = rv === null;
  const code = clean(fields.code);
  if (!code) errors.code = V('required');
  else if (!isSchemeCode(code)) errors.code = V('code');
  else if (isNew && opts.existing.has(code)) errors.code = V('codeTaken');
  else if (!isNew && !opts.existing.has(code)) errors.form = V('invalid');
  const categoryCode = isNew ? clean(fields.categoryCode) || null : null;
  if (isNew && (!categoryCode || !opts.categories.includes(categoryCode))) errors.categoryCode = V('required');

  const text = (name: string, max: number, required = false): string | null => {
    const v = optional(fields[name]);
    if (!v) { if (required) errors[name] = V('required'); return null; }
    if (v.length > max) errors[name] = V('tooLong');
    return v;
  };
  const nameEn = text('nameEn', 160, true) ?? '';
  const nameTe = text('nameTe', 200);
  const fullNameEn = text('fullNameEn', 300);
  const fundingSourceEn = text('fundingSourceEn', 300);
  const eligibilityEn = text('eligibilityEn', 2000);
  const eligibilityTe = text('eligibilityTe', 3000);
  const factsSourceEn = text('factsSourceEn', 1000);
  const sectorCode = optional(fields.sectorCode);
  if (sectorCode && !opts.sectors.includes(sectorCode)) errors.sectorCode = V('invalid');
  const beneficiaryType = optional(fields.beneficiaryType);
  if (beneficiaryType && !(BENEFICIARY_TYPES as readonly string[]).includes(beneficiaryType)) errors.beneficiaryType = V('invalid');
  const measureIndicatorCode = optional(fields.measureIndicatorCode);
  if (measureIndicatorCode && !opts.measures.includes(measureIndicatorCode)) errors.measureIndicatorCode = V('invalid');
  if ((sectorCode || beneficiaryType || fundingSourceEn || eligibilityEn || eligibilityTe) && !factsSourceEn) errors.factsSourceEn = V('factsSource');
  const nameConfirmed = clean(fields.nameConfirmed) === 'true';

  if (Object.keys(errors).length > 0 || rv === 'bad') return { ok: false, fields: errors };
  return {
    ok: true,
    data: {
      code, rowVersion: rv, categoryCode, nameEn, nameTe, fullNameEn, nameConfirmed, sectorCode, beneficiaryType, fundingSourceEn,
      eligibilityEn, eligibilityTe, factsSourceEn, measureIndicatorCode,
    },
  };
}

// ---------------------------------------------------------------------------------------------
// Database refusals and page messages
// ---------------------------------------------------------------------------------------------
/** A database refusal reduced to a message key (never the raw SQL message). */
export function schemeErrorKey(code: string | undefined, message = ''): string {
  switch (code) {
    case '42501':
      if (/verify a target you set/i.test(message)) return 'schemes.errors.ownTarget';
      return 'schemes.errors.forbidden';
    case '40001': return 'schemes.errors.stale';
    case '23505': return /code exists/i.test(message) ? 'schemes.errors.codeTaken' : 'schemes.errors.exists';
    case '22023':
      if (/enable the scheme/i.test(message)) return 'schemes.errors.notEnabled';
      if (/no measure/i.test(message)) return 'schemes.errors.noMeasure';
      if (/only a reported target/i.test(message)) return 'schemes.errors.wrongState';
      if (/need their source/i.test(message)) return 'schemes.errors.factsSource';
      return 'schemes.errors.invalid';
    case '23503': case '23514': case '23502': case '22P02': case '22007': case '22008': case '22003':
      return 'schemes.errors.invalid';
    default: return 'schemes.errors.unavailable';
  }
}

export const SCHEME_ERROR_PARAMS = ['forbidden', 'ownTarget', 'stale', 'exists', 'codeTaken', 'notEnabled', 'noMeasure', 'wrongState',
  'factsSource', 'invalid', 'unavailable'] as const;
export type SchemeErrorParam = (typeof SCHEME_ERROR_PARAMS)[number];
export function schemeErrorParam(value: string | undefined): SchemeErrorParam | null {
  return (SCHEME_ERROR_PARAMS as readonly string[]).includes(value ?? '') ? (value as SchemeErrorParam) : null;
}
export const SCHEME_DONE_PARAMS = ['enabled', 'disabled', 'saved', 'set', 'changed', 'verified', 'added'] as const;
export function schemeDoneParam(value: string | undefined): (typeof SCHEME_DONE_PARAMS)[number] | null {
  return (SCHEME_DONE_PARAMS as readonly string[]).includes(value ?? '') ? (value as (typeof SCHEME_DONE_PARAMS)[number]) : null;
}

/** Year (and quarter) shown on the scheme record: an offered year from the URL, else the current one. */
export function recordPeriod(params: { fy?: string; quarter?: string }, currentFy: string, years: readonly string[]): { fy: string; quarter: number | null } {
  const fy = params.fy && years.includes(params.fy) && isFinancialYear(params.fy) ? params.fy : currentFy;
  const quarter = params.quarter && /^[1-4]$/.test(params.quarter) ? Number(params.quarter) : null;
  return { fy, quarter };
}
