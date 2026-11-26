import { districtCodeSchema, uuidSchema } from '@serp/auth';
import { TARGET_SORTS, TRUST_LEVELS, type Indicator, type TargetSort, type TrustLevel } from '@serp/db/dashboard';
import { z } from 'zod';

/**
 * Forms and URL parameters of the aggregate figures screens (DATABASE_DESIGN §14.1.1). The server action validates with
 * these, against the indicator as the REGISTRY defines it (never what the browser says); the database validates again
 * (portal.aggregate_create + proj.tg_aggregate_guard). Messages are i18n keys (`programmes.validation.*`). Pure:
 * unit-tested in test/dashboard-view.test.ts.
 */
const V = (key: string) => `programmes.validation.${key}`;

export type FormFields = Record<string, string | undefined>;

export interface FigureForm {
  district: string;
  indicatorCode: string;
  programmeCode: string | null;
  sectorCode: string | null;
  value: number | null;
  targetValue: number | null;
  achievedValue: number | null;
  asOf: string;
  periodLabel: string | null;
  sourceNoteEn: string;
  sourceNoteTe: string | null;
}

const isDate = (v: string) => /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(`${v}T00:00:00Z`));
const clean = (v: string | undefined) => (v ?? '').trim();

/** "8,29,254" or "1 605.5" → number; null for empty; NaN for anything else. */
export function parseAmount(raw: string | undefined): number | null {
  const v = clean(raw).replace(/[,\s]/g, '');
  if (v === '') return null;
  return /^\d+(\.\d+)?$/.test(v) ? Number(v) : Number.NaN;
}

const CODE = /^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/;
const WORD = /^[a-z][a-z0-9_]*$/;

/**
 * Validates a "record a figure" submission against its indicator (shape, dimension, unit) and the allowed programmes and
 * sectors. Returns the typed form or field errors keyed by input name.
 */
export function parseFigureForm(fields: FormFields, indicator: Indicator | null, opts: {
  today: string; programmes: ReadonlySet<string>; sectors: ReadonlySet<string>;
}): { ok: true; data: FigureForm } | { ok: false; fields: Record<string, string> } {
  const errors: Record<string, string> = {};
  const district = districtCodeSchema.safeParse(fields.district);
  if (!district.success) errors.district = V('invalid');
  if (!indicator || !CODE.test(clean(fields.indicatorCode)) || clean(fields.indicatorCode) !== indicator.code) {
    errors.indicatorCode = V('required');
    return { ok: false, fields: errors };
  }

  let programmeCode: string | null = null;
  let sectorCode: string | null = null;
  if (indicator.dimension === 'programme') {
    programmeCode = clean(fields.programmeCode) || null;
    if (!programmeCode) errors.programmeCode = V('required');
    else if (!CODE.test(programmeCode) || !opts.programmes.has(programmeCode)) errors.programmeCode = V('invalid');
  }
  if (indicator.dimension === 'sector') {
    sectorCode = clean(fields.sectorCode) || null;
    if (!sectorCode) errors.sectorCode = V('required');
    else if (!WORD.test(sectorCode) || !opts.sectors.has(sectorCode)) errors.sectorCode = V('invalid');
  }

  const amount = (name: string): number | null => {
    const n = parseAmount(fields[name]);
    if (n === null) { errors[name] = V('required'); return null; }
    if (Number.isNaN(n) || n < 0) { errors[name] = V('number'); return null; }
    if (indicator.unit === 'count' && !Number.isInteger(n)) { errors[name] = V('whole'); return null; }
    if (indicator.unit === 'percent' && n > 100) { errors[name] = V('percent'); return null; }
    return n;
  };
  const value = indicator.shape === 'value' ? amount('value') : null;
  const targetValue = indicator.shape === 'pair' ? amount('targetValue') : null;
  const achievedValue = indicator.shape === 'pair' ? amount('achievedValue') : null;

  const asOf = clean(fields.asOf);
  if (!asOf) errors.asOf = V('required');
  else if (!isDate(asOf)) errors.asOf = V('date');
  else if (asOf > opts.today) errors.asOf = V('future');

  const periodLabel = clean(fields.periodLabel) || null;
  if (periodLabel && periodLabel.length > 120) errors.periodLabel = V('tooLong');
  const sourceNoteEn = clean(fields.sourceNoteEn);
  if (!sourceNoteEn) errors.sourceNoteEn = V('required');
  else if (sourceNoteEn.length > 1000) errors.sourceNoteEn = V('tooLong');
  const sourceNoteTe = clean(fields.sourceNoteTe) || null;
  if (sourceNoteTe && sourceNoteTe.length > 1500) errors.sourceNoteTe = V('tooLong');

  if (Object.keys(errors).length > 0 || !district.success) return { ok: false, fields: errors };
  return {
    ok: true,
    data: {
      district: district.data, indicatorCode: indicator.code, programmeCode, sectorCode, value, targetValue, achievedValue,
      asOf, periodLabel, sourceNoteEn, sourceNoteTe,
    },
  };
}

export const verifyFormSchema = z.object({
  district: districtCodeSchema,
  id: uuidSchema,
  rowVersion: z.coerce.number().int().positive(),
});

/** A database refusal reduced to a message key (never the raw SQL message). */
export function figureErrorKey(code: string | undefined, message = ''): string {
  switch (code) {
    case '42501': return /verify a figure you recorded/i.test(message) ? 'programmes.errors.ownFigure' : 'programmes.errors.forbidden';
    case '40001': return 'programmes.errors.stale';
    case '22023':
      if (/only a reported figure/i.test(message)) return 'programmes.errors.wrongState';
      return 'programmes.errors.invalid';
    case '23503': case '23514': case '23502': case '22P02': case '22007': case '22008': case '22003':
      return 'programmes.errors.invalid';
    default: return 'programmes.errors.unavailable';
  }
}

/** Message keys a page may show from `?error=` (anything else is ignored). */
export const FIGURE_ERROR_PARAMS = ['forbidden', 'ownFigure', 'stale', 'invalid', 'wrongState', 'unavailable'] as const;
export function errorParam(value: string | undefined): (typeof FIGURE_ERROR_PARAMS)[number] | null {
  return (FIGURE_ERROR_PARAMS as readonly string[]).includes(value ?? '') ? (value as (typeof FIGURE_ERROR_PARAMS)[number]) : null;
}

/** URL parameters of the figures list and the targets board (unknown values fall back to the default). */
export function figureFilters(params: { scope?: string; category?: string; trust?: string }, categories: readonly string[]) {
  const scope = params.scope === 'state' || params.scope === 'all' ? params.scope : 'district';
  const category = params.category && categories.includes(params.category) ? params.category : null;
  const trust = params.trust && (TRUST_LEVELS as readonly string[]).includes(params.trust) ? (params.trust as TrustLevel) : null;
  return { scope, category, trust } as const;
}

export function boardParams(params: { tab?: string; sort?: string }, tabs: readonly string[]): { tab: string | null; sort: TargetSort } {
  const tab = params.tab && tabs.includes(params.tab) ? params.tab : (tabs[0] ?? null);
  const sort = (TARGET_SORTS as readonly string[]).includes(params.sort ?? '') ? (params.sort as TargetSort) : 'lowest';
  return { tab, sort };
}

/** FormData → plain object of strings (files and repeated keys are ignored). */
export function formObject(fd: FormData): FormFields {
  const out: FormFields = {};
  for (const [k, v] of fd.entries()) if (typeof v === 'string' && !(k in out)) out[k] = v;
  return out;
}
