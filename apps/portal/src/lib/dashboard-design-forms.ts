import { districtCodeSchema, uuidSchema } from '@serp/auth';
import { WIDGET_KINDS, WIDGET_SIZES, type WidgetKind, type WidgetSize } from '@serp/db/dashboard';
import { SETTING_KEYS, problemOf, type WidgetDraft, type WidgetKindDef, type WidgetProblem } from '@serp/db/dashboard-design';
import { z } from 'zod';

/**
 * Forms of the dashboard designer (DATABASE_DESIGN §14.1.5): Zod schemas of every action, the widget settings form read
 * from FormData (multi-value fields for sub-indicators and programme categories), the field a widget problem belongs to,
 * and the i18n key of a database refusal. The widget rules themselves are data (config.dashboard_widget_kinds) checked by
 * widgetProblem (`@serp/db/dashboard-design`) and again by the database. Pure: unit-tested in test/dashboard-design.test.ts.
 */

const code = z.string().trim().regex(/^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/).max(120);
const optCode = z.string().trim().max(120).optional().transform((v) => (v ? v : null)).pipe(code.nullable());
const optText = (max: number) => z.string().max(max * 2).optional().transform((v) => {
  const t = (v ?? '').trim();
  return t === '' ? null : t;
}).pipe(z.string().max(max).nullable());
const rowVersion = z.coerce.number().int().min(1);

export const variantSchema = z.object({ district: districtCodeSchema, dashboardKey: z.string().regex(/^[a-z][a-z0-9_]*$/).max(60) });
export const draftSchema = z.object({ district: districtCodeSchema, layoutId: uuidSchema });
export const moveSchema = draftSchema.extend({ widgetId: uuidSchema, direction: z.enum(['up', 'down']) });
export const removeSchema = draftSchema.extend({ widgetId: uuidSchema });
export const sizeSchema = draftSchema.extend({ widgetId: uuidSchema, versionId: uuidSchema, size: z.enum(WIDGET_SIZES) });
export const publishSchema = draftSchema.extend({
  versionId: uuidSchema, rowVersion, note: optText(500), confirm: z.literal('yes'),
});
export const restoreSchema = draftSchema.extend({ versionId: uuidSchema, confirm: z.literal('yes') });
export const discardSchema = draftSchema.extend({ versionId: uuidSchema, rowVersion, confirm: z.literal('yes') });

/** The widget settings form as the server action reads it. */
export interface WidgetForm {
  district: string;
  layoutId: string;
  versionId: string;
  kind: WidgetKind;
  size: WidgetSize | null;
  indicatorCode: string | null;
  ofIndicatorCode: string | null;
  subIndicatorCodes: string[];
  programmeCode: string | null;
  settings: Record<string, unknown>;
  titleEn: string | null;
  titleTe: string | null;
  bodyEn: string | null;
  bodyTe: string | null;
}

const widgetBase = z.object({
  district: districtCodeSchema,
  layoutId: uuidSchema,
  versionId: uuidSchema,
  kind: z.enum(WIDGET_KINDS),
  size: z.string().optional().transform((v) => (v ? v : null)).pipe(z.enum(WIDGET_SIZES).nullable()),
  indicatorCode: optCode,
  ofIndicatorCode: optCode,
  programmeCode: optCode,
  titleEn: optText(120),
  titleTe: optText(240),
  bodyEn: optText(2000),
  bodyTe: optText(4000),
  limit: z.string().optional().transform((v) => ((v ?? '').trim() === '' ? null : v!.trim()))
    .pipe(z.string().regex(/^\d{1,2}$/).transform(Number).nullable()),
  sectorIndicator: optCode,
});
export const widgetEditSchema = z.object({ widgetId: uuidSchema, rowVersion });

export type WidgetParse =
  | { ok: true; form: WidgetForm; edit: { widgetId: string; rowVersion: number } | null }
  | { ok: false; fields: Record<string, string> };

const first = (fd: FormData, k: string) => {
  const v = fd.get(k);
  return typeof v === 'string' ? v : undefined;
};
const all = (fd: FormData, k: string) => fd.getAll(k).filter((v): v is string => typeof v === 'string').map((v) => v.trim()).filter(Boolean);

/**
 * Reads the widget settings form. Settings keys the kind does not take are never sent (only the kind's keys are read), so
 * a hand-made form cannot smuggle a key in; the database refuses unknown keys again.
 */
export function parseWidgetForm(fd: FormData, kind: Pick<WidgetKindDef, 'settings_keys'> | undefined, edit: boolean): WidgetParse {
  const raw = Object.fromEntries(['district', 'layoutId', 'versionId', 'kind', 'size', 'indicatorCode', 'ofIndicatorCode', 'programmeCode',
    'titleEn', 'titleTe', 'bodyEn', 'bodyTe', 'limit', 'sectorIndicator'].map((k) => [k, first(fd, k)]));
  const parsed = widgetBase.safeParse(raw);
  const editParsed = edit ? widgetEditSchema.safeParse({ widgetId: first(fd, 'widgetId'), rowVersion: first(fd, 'rowVersion') }) : null;
  const subs = all(fd, 'sub');
  const cats = all(fd, 'categories');
  const fields: Record<string, string> = {};
  if (!parsed.success) {
    for (const issue of parsed.error.issues) {
      const k = String(issue.path[0] ?? 'form');
      fields[k === 'limit' || k === 'sectorIndicator' ? 'settings' : k] ??= k.startsWith('title') || k.startsWith('body')
        ? 'dashboardDesigner.problems.text_length' : 'dashboardDesigner.validation.invalid';
    }
  }
  if (subs.length > 30 || subs.some((s) => !code.safeParse(s).success)) fields.sub = 'dashboardDesigner.problems.sub_unknown';
  if (cats.length > 10 || cats.some((s) => !code.safeParse(s).success)) fields.settings = 'dashboardDesigner.problems.setting_value';
  if (editParsed && !editParsed.success) fields.form = 'dashboardDesigner.validation.invalid';
  if (!parsed.success || Object.keys(fields).length > 0) return { ok: false, fields: Object.keys(fields).length ? fields : { form: 'dashboardDesigner.validation.invalid' } };
  const f = parsed.data;
  const keys = new Set<string>(kind?.settings_keys ?? []);
  const settings: Record<string, unknown> = {};
  if (keys.has('programme_categories') && cats.length > 0) settings.programme_categories = cats;
  if (keys.has('programme_category') && cats.length > 0) settings.programme_category = cats;
  if (keys.has('limit') && f.limit !== null) settings.limit = f.limit;
  if (keys.has('sector_indicator') && f.sectorIndicator) settings.sector_indicator = f.sectorIndicator;
  return {
    ok: true,
    edit: editParsed?.success ? editParsed.data : null,
    form: {
      district: f.district, layoutId: f.layoutId, versionId: f.versionId, kind: f.kind, size: f.size, indicatorCode: f.indicatorCode,
      ofIndicatorCode: f.ofIndicatorCode, subIndicatorCodes: subs, programmeCode: f.programmeCode, settings, titleEn: f.titleEn,
      titleTe: f.titleTe, bodyEn: f.bodyEn, bodyTe: f.bodyTe,
    },
  };
}

/** The form as the shared widget check sees it (default size filled in from the kind). */
export function draftOf(f: WidgetForm, kind: Pick<WidgetKindDef, 'default_size'> | undefined): WidgetDraft {
  return {
    kind: f.kind, size: f.size ?? kind?.default_size ?? null, indicator_code: f.indicatorCode, of_indicator_code: f.ofIndicatorCode,
    sub_indicator_codes: f.subIndicatorCodes, programme_code: f.programmeCode, settings: f.settings, title_en: f.titleEn,
    title_te: f.titleTe, body_en: f.bodyEn, body_te: f.bodyTe,
  };
}

/** The form field a widget problem is shown on. */
export function problemField(p: WidgetProblem): string {
  if (p.startsWith('indicator_')) return 'indicatorCode';
  if (p.startsWith('programme_')) return 'programmeCode';
  if (p.startsWith('of_')) return 'ofIndicatorCode';
  if (p.startsWith('sub_')) return 'sub';
  if (p.startsWith('setting_')) return 'settings';
  if (p.startsWith('title_') || p === 'text_length') return 'titleEn';
  if (p.startsWith('body_')) return 'bodyEn';
  if (p === 'size') return 'size';
  return 'form';
}

const REFUSALS = ['variant_exists', 'draft_open', 'not_draft', 'not_superseded', 'note_length'] as const;

/** i18n key for a database refusal (never the SQL text). */
export function designErrorKey(code: string | undefined, message = ''): string {
  switch (code) {
    case '42501':
      return /published version is fixed|change only in a draft/i.test(message) ? 'dashboardDesigner.errors.published_fixed' : 'dashboardDesigner.errors.forbidden';
    case '40001': return 'dashboardDesigner.errors.stale';
    case 'P0002': return 'dashboardDesigner.errors.not_found';
    case '23505': return 'dashboardDesigner.errors.stale';
    case '22023': case '23514': case '22P02': {
      const problem = problemOf(message);
      if (problem) return `dashboardDesigner.problems.${problem}`;
      const refusal = REFUSALS.find((r) => message.includes(`(${r})`));
      if (refusal) return `dashboardDesigner.errors.${refusal}`;
      if (/at least one widget/i.test(message)) return 'dashboardDesigner.errors.empty';
      return 'dashboardDesigner.errors.invalid';
    }
    default: return 'dashboardDesigner.errors.unavailable';
  }
}

export { SETTING_KEYS };
