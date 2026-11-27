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

/** An in-place correction of a REPORTED figure: the values, as-of date, period and source (indicator and breakdown stay). */
export interface CorrectForm extends Omit<FigureForm, 'indicatorCode' | 'programmeCode' | 'sectorCode'> {
  id: string;
  rowVersion: number;
}

const rowRefSchema = z.object({ id: uuidSchema, rowVersion: z.coerce.number().int().positive() });

/**
 * Validates a correction against the row's indicator, with the row's own programme / sector (never from the browser).
 * Same value rules as recording (parseFigureForm); the database checks again (proj.tg_aggregate_guard).
 */
export function parseCorrectForm(fields: FormFields, indicator: Indicator | null, row: { programme_code: string | null; sector_code: string | null }, opts: {
  today: string;
}): { ok: true; data: CorrectForm } | { ok: false; fields: Record<string, string> } {
  const ref = rowRefSchema.safeParse(fields);
  const programmes = new Set(row.programme_code ? [row.programme_code] : []);
  const sectors = new Set(row.sector_code ? [row.sector_code] : []);
  const base = parseFigureForm({ ...fields, indicatorCode: indicator?.code ?? '', programmeCode: row.programme_code ?? '', sectorCode: row.sector_code ?? '' },
    indicator, { today: opts.today, programmes, sectors });
  if (!base.ok) return base;
  if (!ref.success) return { ok: false, fields: { id: V('invalid') } };
  const d = base.data;
  return {
    ok: true,
    data: {
      district: d.district, value: d.value, targetValue: d.targetValue, achievedValue: d.achievedValue, asOf: d.asOf,
      periodLabel: d.periodLabel, sourceNoteEn: d.sourceNoteEn, sourceNoteTe: d.sourceNoteTe, id: ref.data.id, rowVersion: ref.data.rowVersion,
    },
  };
}

export const withdrawFormSchema = z.object({
  district: districtCodeSchema,
  id: uuidSchema,
  rowVersion: z.coerce.number().int().positive(),
  reason: z.string().trim().min(3, V('reason')).max(500, V('tooLong')),
});

/** Where a figure form was opened from (to go back after saving): an in-district path only, never another site. */
export function safeFrom(district: string, from: string | undefined | null): string | null {
  const v = (from ?? '').trim();
  const root = `/d/${district}`;
  if (!v.startsWith(root) || v.startsWith('//') || /[\\\s]/.test(v) || v.length > 300) return null;
  const rest = v.slice(root.length);
  return rest === '' || /^[/?#]/.test(rest) ? v : null;
}

/**
 * The *Update* link of a figure: the record form already pointed at the indicator (and programme or sector). The form
 * shows the current value and pre-fills it (OPEN_DECISIONS #162); saving records a NEW reported row.
 */
export function updateHref(district: string, key: { indicator: string; programme?: string | null; sector?: string | null }, from?: string | null): string {
  const q = new URLSearchParams({ indicator: key.indicator });
  if (key.programme) q.set('programme', key.programme);
  if (key.sector) q.set('sector', key.sector);
  const back = safeFrom(district, from ?? null);
  if (back) q.set('from', back);
  return `/d/${district}/figures/new?${q.toString()}`;
}

/** A stored number as the form types it: plain digits, no grouping ("829254", "87.71"); empty for none. */
export function toFormValue(n: number | null | undefined): string {
  return n === null || n === undefined || !Number.isFinite(n) ? '' : String(n);
}

/** The value fields of a form, from a figure (the value shown now, or the row being corrected). */
export function valueFields(v: { value: number | null; target_value: number | null; achieved_value: number | null } | null) {
  if (!v) return {};
  return { value: toFormValue(v.value), targetValue: toFormValue(v.target_value), achievedValue: toFormValue(v.achieved_value) };
}

/** URL parameters of the record form: the chosen indicator and, for a breakdown, the programme or sector (codes only). */
export function newFigureParams(params: { indicator?: string; programme?: string; sector?: string; from?: string }, district: string) {
  const code = (v: string | undefined, re: RegExp) => (v && re.test(v) && v.length <= 80 ? v : null);
  return {
    indicator: code(params.indicator, CODE),
    programme: code(params.programme, CODE),
    sector: code(params.sector, WORD),
    from: safeFrom(district, params.from),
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
    case '42501':
      if (/verify a figure you recorded/i.test(message)) return 'programmes.errors.ownFigure';
      if (/verify a figure you corrected/i.test(message)) return 'programmes.errors.ownCorrection';
      return 'programmes.errors.forbidden';
    case '40001': return 'programmes.errors.stale';
    case '22023':
      if (/only a reported figure|only an active district figure/i.test(message)) return 'programmes.errors.wrongState';
      if (/needs a reason/i.test(message)) return 'programmes.errors.reason';
      return 'programmes.errors.invalid';
    case '23503': case '23514': case '23502': case '22P02': case '22007': case '22008': case '22003':
      return 'programmes.errors.invalid';
    default: return 'programmes.errors.unavailable';
  }
}

/** Message keys a page may show from `?error=` (anything else is ignored). */
export const FIGURE_ERROR_PARAMS = ['forbidden', 'ownFigure', 'ownCorrection', 'stale', 'invalid', 'wrongState', 'reason', 'unavailable'] as const;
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
