import { z } from 'zod';

/**
 * Minimal form registry (DATABASE_DESIGN §7.4): the form definition format of config.form_versions.definition and the
 * answer rules, implemented exactly like the database (config.form_definition_problem, config.form_answer_errors) so the
 * forms UI can tell the user what is wrong before the database refuses. The database stays the authority: it checks
 * every submission again. Client-safe subpath `@serp/db/forms` (zod only). No form, scheme or district literal here:
 * forms are configuration.
 *
 * Definition:
 *   { note_en?, note_te?, sections: [{ key, title_en, title_te?, description_en?, description_te?, fields: [Field] }] }
 * Field (common): key, type, label_en, label_te?, help_en?, help_te?, required?,
 *   show_if?: { field: <earlier key>, equals: scalar } | { field, not_equals: scalar } | { field, in: [1-50 scalars] }
 *   (not_equals / in hold only when the controlling question is shown and answered; DATABASE_DESIGN §7.4.1)
 *   text: max_length (1-2000, default 300)            number: min, max, decimals (0-4, default 2), unit_en, unit_te
 *   count: min (default 0), max, unit_en, unit_te      date: not_future
 *   select: options [{ value, label_en, label_te? }]   multi_select: options, min_choices, max_choices
 *   yes_no: (no extra properties)
 * Answers: text = string, number / count = number, date = "YYYY-MM-DD", select = option value, yes_no = boolean,
 *   multi_select = array of option values; absent (or null) = not answered.
 */
export const FIELD_TYPES = ['text', 'number', 'count', 'date', 'select', 'yes_no', 'multi_select'] as const;
export type FieldType = (typeof FIELD_TYPES)[number];

/** Error codes shared with config.form_answer_errors (i18n keys `forms.errors.<code>`). */
export const ANSWER_ERRORS = ['required', 'unknown_field', 'not_shown', 'type', 'empty', 'too_long', 'min', 'max', 'decimals', 'whole_number',
  'date', 'future', 'not_option', 'duplicate', 'too_few', 'too_many'] as const;
export type AnswerError = (typeof ANSWER_ERRORS)[number];

const KEY = /^[a-z][a-z0-9_]{0,39}$/;
const str = (max: number) => z.string().refine((v) => v.trim().length >= 1 && v.trim().length <= max, `1-${max} characters`);
const optStr = (max: number) => str(max).nullable().optional();
const scalar = z.union([z.string(), z.number(), z.boolean()]);
const option = z.object({ value: z.string().regex(KEY), label_en: str(200), label_te: optStr(200) }).strict();
/** A show_if condition (config.form_condition_ok): equals, not_equals or in, on an earlier field. */
export const conditionSchema = z.union([
  z.object({ field: z.string().regex(KEY), equals: scalar }).strict(),
  z.object({ field: z.string().regex(KEY), not_equals: scalar }).strict(),
  z.object({ field: z.string().regex(KEY), in: z.array(scalar).min(1).max(50) }).strict(),
]);
export type Condition = z.infer<typeof conditionSchema>;
export const CONDITION_OPS = ['equals', 'not_equals', 'in'] as const;
export type ConditionOp = (typeof CONDITION_OPS)[number];
const common = {
  key: z.string().regex(KEY),
  label_en: str(300),
  label_te: optStr(300),
  help_en: optStr(500),
  help_te: optStr(500),
  required: z.boolean().optional(),
  show_if: conditionSchema.optional(),
};
const int = z.number().int();

export const fieldSchema = z.discriminatedUnion('type', [
  z.object({ ...common, type: z.literal('text'), max_length: int.min(1).max(2000).optional() }).strict(),
  z.object({ ...common, type: z.literal('number'), min: z.number().optional(), max: z.number().optional(), decimals: int.min(0).max(4).optional(),
    unit_en: optStr(30), unit_te: optStr(30) }).strict(),
  z.object({ ...common, type: z.literal('count'), min: int.min(0).optional(), max: int.optional(), unit_en: optStr(30), unit_te: optStr(30) }).strict(),
  z.object({ ...common, type: z.literal('date'), not_future: z.boolean().optional() }).strict(),
  z.object({ ...common, type: z.literal('select'), options: z.array(option).min(1).max(50) }).strict(),
  z.object({ ...common, type: z.literal('yes_no') }).strict(),
  z.object({ ...common, type: z.literal('multi_select'), options: z.array(option).min(1).max(50), min_choices: int.min(0).optional(),
    max_choices: int.min(1).optional() }).strict(),
]);
export type FormField = z.infer<typeof fieldSchema>;

export const sectionSchema = z.object({
  key: z.string().regex(KEY),
  title_en: str(200),
  title_te: optStr(200),
  description_en: optStr(500),
  description_te: optStr(500),
  fields: z.array(fieldSchema).min(1).max(60),
}).strict();
export type FormSection = z.infer<typeof sectionSchema>;

/** A form definition, with the cross-field rules of config.form_definition_problem (unique keys, show_if on an earlier field, limits). */
export const formDefinitionSchema = z.object({
  note_en: optStr(500),
  note_te: optStr(500),
  sections: z.array(sectionSchema).min(1).max(30),
}).strict().superRefine((d, ctx) => {
  const sections = new Set<string>();
  const keys = new Set<string>();
  let n = 0;
  d.sections.forEach((s, si) => {
    if (sections.has(s.key)) ctx.addIssue({ code: 'custom', path: ['sections', si, 'key'], message: 'section keys are unique' });
    sections.add(s.key);
    s.fields.forEach((f, fi) => {
      n++;
      const path = ['sections', si, 'fields', fi];
      if (keys.has(f.key)) ctx.addIssue({ code: 'custom', path: [...path, 'key'], message: 'field keys are unique in the form' });
      if (f.show_if && !keys.has(f.show_if.field)) ctx.addIssue({ code: 'custom', path: [...path, 'show_if'], message: 'show_if refers to an earlier field' });
      if ((f.type === 'number' || f.type === 'count') && f.min !== undefined && f.max !== undefined && f.min > f.max) {
        ctx.addIssue({ code: 'custom', path, message: 'min is above max' });
      }
      if (f.type === 'count' && f.max !== undefined && !Number.isInteger(f.max)) ctx.addIssue({ code: 'custom', path, message: 'whole-number limits' });
      if (f.type === 'multi_select' && f.min_choices !== undefined && f.max_choices !== undefined && f.min_choices > f.max_choices) {
        ctx.addIssue({ code: 'custom', path, message: 'min_choices is above max_choices' });
      }
      if ((f.type === 'select' || f.type === 'multi_select') && new Set(f.options.map((o) => o.value)).size !== f.options.length) {
        ctx.addIssue({ code: 'custom', path, message: 'option values are unique' });
      }
      keys.add(f.key);
    });
  });
  if (n > 200) ctx.addIssue({ code: 'custom', path: ['sections'], message: 'at most 200 fields' });
});
export type FormDefinition = z.infer<typeof formDefinitionSchema>;

export type AnswerValue = string | number | boolean | string[];
export type Answers = Record<string, AnswerValue>;
export type AnswerErrors = Record<string, AnswerError>;

/** Every field in form order. */
export function formFields(def: FormDefinition): FormField[] {
  return def.sections.flatMap((s) => s.fields);
}

/** Today in India (YYYY-MM-DD), as the database compares dates. */
export function todayIst(now: Date = new Date()): string {
  return new Date(now.getTime() + 5.5 * 3_600_000).toISOString().slice(0, 10);
}

const present = (v: unknown): boolean => v !== undefined && v !== null;

/** The operator of a condition. */
export function conditionOp(c: Condition): ConditionOp {
  return 'equals' in c ? 'equals' : 'not_equals' in c ? 'not_equals' : 'in';
}

/**
 * Whether a show_if holds for the controlling field's answer (config.form_condition_holds): an unanswered question never
 * holds; equals / not_equals compare the JSON value (a list answer never equals a single value); in = one of the values.
 */
export function conditionHolds(c: Condition, answer: unknown): boolean {
  if (!present(answer)) return false;
  if ('equals' in c) return answer === c.equals;
  if ('not_equals' in c) return answer !== c.not_equals;
  return c.in.some((x) => x === answer);
}

/** Keys of the fields shown for these answers (a field is shown when its show_if holds and its controlling field is shown). */
export function visibleKeys(def: FormDefinition, answers: Record<string, unknown>): Set<string> {
  const shown = new Set<string>();
  for (const f of formFields(def)) {
    if (!f.show_if || (shown.has(f.show_if.field) && conditionHolds(f.show_if, answers[f.show_if.field]))) shown.add(f.key);
  }
  return shown;
}

function isIsoDate(s: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) return false;
  const d = new Date(`${s}T00:00:00Z`);
  return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === s;
}

function roundTo(n: number, decimals: number): number {
  const f = 10 ** decimals;
  return Math.round(n * f) / f;
}

/** One field's answer against its definition (shown fields only). Null = fine. */
export function fieldError(f: FormField, v: unknown, complete: boolean, today: string = todayIst()): AnswerError | null {
  if (!present(v) || (f.type === 'multi_select' && Array.isArray(v) && v.length === 0)) {
    return complete && f.required ? 'required' : null;
  }
  switch (f.type) {
    case 'text':
      if (typeof v !== 'string') return 'type';
      if (v.trim() === '') return 'empty';
      return [...v].length > (f.max_length ?? 300) ? 'too_long' : null;
    case 'number':
    case 'count': {
      if (typeof v !== 'number' || !Number.isFinite(v)) return 'type';
      if (f.type === 'count' && !Number.isInteger(v)) return 'whole_number';
      const min = f.min ?? (f.type === 'count' ? 0 : undefined);
      if (min !== undefined && v < min) return 'min';
      if (f.max !== undefined && v > f.max) return 'max';
      if (f.type === 'number' && roundTo(v, f.decimals ?? 2) !== v) return 'decimals';
      return null;
    }
    case 'date':
      if (typeof v !== 'string' || !isIsoDate(v)) return 'date';
      return f.not_future && v > today ? 'future' : null;
    case 'yes_no':
      return typeof v === 'boolean' ? null : 'type';
    case 'select':
      if (typeof v !== 'string') return 'type';
      return f.options.some((o) => o.value === v) ? null : 'not_option';
    case 'multi_select': {
      if (!Array.isArray(v) || v.some((x) => typeof x !== 'string')) return 'type';
      const items = v as string[];
      if (items.some((x) => !f.options.some((o) => o.value === x))) return 'not_option';
      if (new Set(items).size !== items.length) return 'duplicate';
      if (f.min_choices !== undefined && items.length < f.min_choices) return 'too_few';
      if (f.max_choices !== undefined && items.length > f.max_choices) return 'too_many';
      return null;
    }
  }
}

/**
 * Answers against a definition, the same rules and codes as config.form_answer_errors: complete = a sent submission
 * (required answers needed); a draft is checked for types and limits only. {} = valid.
 */
export function answerErrors(def: FormDefinition, answers: Record<string, unknown>, complete: boolean, today: string = todayIst()): AnswerErrors {
  const errors: AnswerErrors = {};
  const shown = visibleKeys(def, answers);
  const known = new Set<string>();
  for (const f of formFields(def)) {
    known.add(f.key);
    const v = answers[f.key];
    if (!shown.has(f.key)) {
      if (present(v)) errors[f.key] = 'not_shown';
      continue;
    }
    const e = fieldError(f, v, complete, today);
    if (e) errors[f.key] = e;
  }
  for (const k of Object.keys(answers)) if (!known.has(k)) errors[k] = 'unknown_field';
  return errors;
}

/** Drops answers of hidden fields, empty strings and empty choices, so a draft never carries answers the form does not show. */
export function cleanAnswers(def: FormDefinition, answers: Record<string, unknown>): Answers {
  const out: Answers = {};
  let current: Record<string, unknown> = { ...answers };
  // Hiding a field can hide fields that depend on it: repeat until stable (at most once per field).
  for (let i = 0; i <= formFields(def).length; i++) {
    const shown = visibleKeys(def, current);
    const next: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(current)) if (shown.has(k)) next[k] = v;
    if (Object.keys(next).length === Object.keys(current).length) break;
    current = next;
  }
  const keys = new Set(formFields(def).map((f) => f.key));
  for (const [k, v] of Object.entries(current)) {
    if (!keys.has(k) || !present(v)) continue;
    if (typeof v === 'string' && v.trim() === '') continue;
    if (Array.isArray(v) && v.length === 0) continue;
    if (typeof v === 'string' || typeof v === 'number' || typeof v === 'boolean' || (Array.isArray(v) && v.every((x) => typeof x === 'string'))) {
      out[k] = v as AnswerValue;
    }
  }
  return out;
}

/**
 * A Zod schema for the answers of one definition (DATABASE_DESIGN §7.4: "Zod schemas are generated from the form JSON"):
 * a record whose issues carry the field key as path and the error code as message (`forms.errors.<code>` in the UI).
 */
export function answersSchema(def: FormDefinition, opts: { complete: boolean; today?: string }) {
  return z.record(z.string(), z.unknown()).superRefine((answers, ctx) => {
    for (const [key, code] of Object.entries(answerErrors(def, answers, opts.complete, opts.today))) {
      ctx.addIssue({ code: 'custom', path: [key], message: code });
    }
  }).transform((a) => a as Answers);
}

const hasText = (v: unknown): boolean => typeof v === 'string' && v.trim().length > 0;

/**
 * Telugu gaps of a definition in form order (config.form_translation_gaps): every section title, field label and option
 * label, and any description, help, unit or note that has English text, needs Telugu before a version is published.
 * Paths: note, sections.<key>.title | .description, fields.<key>.label | .help | .unit, fields.<key>.options.<value>.
 */
export function translationGaps(def: FormDefinition): string[] {
  const gaps: string[] = [];
  const miss = (o: Record<string, unknown>, base: string) => hasText(o[`${base}_en`]) && !hasText(o[`${base}_te`]);
  if (miss(def as Record<string, unknown>, 'note')) gaps.push('note');
  for (const s of def.sections) {
    if (miss(s as Record<string, unknown>, 'title')) gaps.push(`sections.${s.key}.title`);
    if (miss(s as Record<string, unknown>, 'description')) gaps.push(`sections.${s.key}.description`);
    for (const f of s.fields) {
      const o = f as Record<string, unknown>;
      if (miss(o, 'label')) gaps.push(`fields.${f.key}.label`);
      if (miss(o, 'help')) gaps.push(`fields.${f.key}.help`);
      if (miss(o, 'unit')) gaps.push(`fields.${f.key}.unit`);
      if (f.type === 'select' || f.type === 'multi_select') {
        for (const opt of f.options) if (miss(opt as Record<string, unknown>, 'label')) gaps.push(`fields.${f.key}.options.${opt.value}`);
      }
    }
  }
  return gaps;
}

/** Label in the interface language (Telugu falls back to English). */
export function formText(locale: string, en: string, te: string | null | undefined): string {
  return locale === 'te' && te ? te : en;
}

/** An answer as text for the record page and the check step. */
export function answerText(f: FormField, v: AnswerValue | undefined, locale: string, words: { yes: string; no: string }): string {
  if (v === undefined) return '—';
  switch (f.type) {
    case 'yes_no':
      return v === true ? words.yes : v === false ? words.no : '—';
    case 'select': {
      const o = f.options.find((x) => x.value === v);
      return o ? formText(locale, o.label_en, o.label_te) : String(v);
    }
    case 'multi_select':
      return (Array.isArray(v) ? v : []).map((x) => {
        const o = f.options.find((y) => y.value === x);
        return o ? formText(locale, o.label_en, o.label_te) : x;
      }).join(', ') || '—';
    case 'number':
    case 'count': {
      const unit = formText(locale, f.unit_en ?? '', f.unit_te);
      const n = typeof v === 'number' ? new Intl.NumberFormat(locale === 'te' ? 'te-IN' : 'en-IN').format(v) : String(v);
      return unit === '₹' ? `₹${n}` : unit ? `${n} ${unit}` : n;
    }
    default:
      return String(v);
  }
}

/** The database error for a refused answer ("forms: answer <key>: <code>") as field key + code, else null. */
export function parseAnswerRefusal(message: string): { key: string; code: AnswerError } | null {
  const m = /forms: answer ([a-z][a-z0-9_]*): ([a-z_]+)/.exec(message);
  if (!m || !(ANSWER_ERRORS as readonly string[]).includes(m[2]!)) return null;
  return { key: m[1]!, code: m[2] as AnswerError };
}
