import { z } from 'zod';
import { isoDateTime, opt, text } from './agri-common';
import { REPORT_KINDS } from './field';
import {
  FIELD_TYPES, formDefinitionSchema, formFields, type Condition, type FieldType, type FormDefinition, type FormField, type FormSection,
} from './forms';

/**
 * The form builder (Forms screens; migration 20261201100100_portal_form_builder_rpc.sql; DATABASE_DESIGN §7.4.1). Catalogue
 * entries for the portal.form_* functions, their Zod result schemas and the pure editing helpers of the builder (add, move,
 * remove fields and sections, the diff between two versions, the impact of removing an answered field). Client-safe (zod
 * only). Who may change a form is never decided here: every row carries the database's answer (authz.can_manage_forms), and
 * the definition rules are those of @serp/db/forms (the same as config.form_definition_problem).
 */
export const formBuilderRpc = {
  form_list: { returns: 'rows', args: ['p_district_code'], service: false },
  form_get: { returns: 'json', args: ['p_district_code', 'p_key'], service: false },
  form_options: { returns: 'json', args: ['p_district_code'], service: false },
  form_save: {
    returns: 'scalar',
    args: ['p_district_code', 'p_key', 'p_row_version', 'p_scope', 'p_name', 'p_purpose', 'p_title_en', 'p_title_te', 'p_description_en',
      'p_description_te', 'p_read_permission', 'p_submit_permission', 'p_definition'],
    service: false,
  },
  form_new_version: { returns: 'scalar', args: ['p_district_code', 'p_key', 'p_change_note'], service: false },
  form_save_draft: { returns: 'scalar', args: ['p_district_code', 'p_version_id', 'p_row_version', 'p_definition', 'p_change_note'], service: false },
  form_check: { returns: 'json', args: ['p_district_code', 'p_definition', 'p_answers', 'p_complete'], service: false },
  form_publish: { returns: 'json', args: ['p_district_code', 'p_version_id', 'p_row_version', 'p_confirm_removed'], service: false },
  form_retire: { returns: 'scalar', args: ['p_district_code', 'p_version_id', 'p_row_version'], service: false },
  form_discard_draft: { returns: 'void', args: ['p_district_code', 'p_version_id', 'p_row_version'], service: false },
  form_set_active: { returns: 'scalar', args: ['p_district_code', 'p_key', 'p_row_version', 'p_active'], service: false },
} as const;

/** Purposes of config.forms.purpose (its check constraint; field.reports.kind). */
export const FORM_PURPOSES = REPORT_KINDS;
export type FormPurpose = (typeof FORM_PURPOSES)[number];
export const FORM_SCOPES = ['district', 'state'] as const;
export type FormScope = (typeof FORM_SCOPES)[number];
export const VERSION_STATUSES = ['draft', 'published', 'retired'] as const;
export type VersionStatus = (typeof VERSION_STATUSES)[number];

/** Short name of a new form (the last part of its key). */
export const FORM_NAME = /^[a-z][a-z0-9_]{1,29}$/;
/** A field, section or option key (config.form_definition_problem). */
export const DEF_KEY = /^[a-z][a-z0-9_]{0,39}$/;

const int = z.union([z.number(), z.string(), z.bigint()]).transform((v) => Number(v));
const bool = z.boolean().nullable().optional().transform((v) => v === true);

export const formListRowSchema = z.object({
  key: z.string(),
  scope: z.enum(FORM_SCOPES),
  module_key: z.string(),
  purpose: z.enum(FORM_PURPOSES),
  title_en: z.string(),
  title_te: text,
  description_en: text,
  description_te: text,
  is_sample: bool,
  active: bool,
  sort_order: int,
  latest_version: opt(int),
  latest_status: opt(z.enum(VERSION_STATUSES)),
  published_version: opt(int),
  published_at: opt(isoDateTime),
  draft_version: opt(int),
  versions: int,
  task_templates: int,
  submissions: int,
  can_manage: bool,
  updated_at: isoDateTime,
});
export type FormListRow = z.infer<typeof formListRowSchema>;

/** A version's definition as stored (validated loosely: an old version is shown even if today's rules would refuse it). */
const storedDefinition = z.record(z.string(), z.unknown()).transform((v) => v as unknown as FormDefinition);

export const formVersionSchema = z.object({
  id: z.string().uuid(),
  version: int,
  status: z.enum(VERSION_STATUSES),
  definition: storedDefinition,
  change_note: text,
  published_at: opt(isoDateTime),
  retired_at: opt(isoDateTime),
  created_at: isoDateTime,
  updated_at: isoDateTime,
  row_version: int,
  updated_by_name: text,
  submissions: int,
});
export type FormVersion = z.infer<typeof formVersionSchema>;

export const formDetailSchema = z.object({
  key: z.string(),
  scope: z.enum(FORM_SCOPES),
  module_key: z.string(),
  purpose: z.enum(FORM_PURPOSES),
  title_en: z.string(),
  title_te: text,
  description_en: text,
  description_te: text,
  read_permission: z.string(),
  submit_permission: z.string(),
  is_sample: bool,
  active: bool,
  row_version: int,
  updated_at: isoDateTime,
  can_manage: bool,
  usage_known: bool,
  submissions: int,
  sent: int,
  answers: z.record(z.string(), int),
  task_templates: int,
  versions: z.array(formVersionSchema),
});
export type FormDetail = z.infer<typeof formDetailSchema>;

export const formOptionsSchema = z.object({
  can_manage_district: bool,
  can_manage_state: bool,
  segment: text,
  permissions: z.array(z.object({ code: z.string(), module_key: z.string(), action: z.string(), description: text })),
  defaults: z.record(z.string(), z.object({ read_permission: z.string(), submit_permission: z.string() })),
});
export type FormOptions = z.infer<typeof formOptionsSchema>;

export const formCheckSchema = z.object({
  problem: text,
  gaps: z.array(z.string()),
  errors: z.record(z.string(), z.string()),
});
export type FormCheck = z.infer<typeof formCheckSchema>;

export const formPublishSchema = z.object({ version: int, removed: z.array(z.string()) });

/** The database's refusals of the form functions as message keys of the formBuilder namespace. */
export function formBuilderErrorKey(code: string | undefined, message: string): string {
  if (code === '42501') return 'formBuilder.errors.not_allowed';
  if (code === '40001') return 'formBuilder.errors.conflict';
  if (code === 'P0002') return 'formBuilder.errors.not_found';
  if (code === '23505') return 'formBuilder.errors.name_taken';
  if (message.includes('forms: telugu missing')) return 'formBuilder.errors.telugu_missing';
  if (message.includes('forms: confirm removed fields')) return 'formBuilder.errors.confirm_removed';
  if (message.includes('forms: a draft is already open')) return 'formBuilder.errors.draft_open';
  if (code === '22023' || code === '23514') return 'formBuilder.errors.invalid';
  return 'formBuilder.errors.unavailable';
}

/** The fields named in a "forms: confirm removed fields: a, b" refusal. */
export function removedFromRefusal(message: string): string[] {
  const m = /forms: confirm removed fields: ([a-z0-9_, ]+)/.exec(message);
  return m ? m[1]!.split(',').map((x) => x.trim()).filter(Boolean) : [];
}

// ---------------------------------------------------------------------------------------------
// Editing helpers (pure: they return a new definition)
// ---------------------------------------------------------------------------------------------
type Def = FormDefinition;
const clone = <T>(v: T): T => JSON.parse(JSON.stringify(v)) as T;

/** Every key used in the definition (fields, sections). */
export function usedKeys(def: Def): Set<string> {
  return new Set([...def.sections.map((s) => s.key), ...formFields(def).map((f) => f.key)]);
}

/** A key that is free in the definition: base, base_2, base_3 … (lower-case, at most 40 characters). */
export function freeKey(def: Def, base: string, extra: Iterable<string> = []): string {
  const clean = (base.toLowerCase().replace(/[^a-z0-9_]+/g, '_').replace(/^[^a-z]+/, '').replace(/_+$/, '') || 'q').slice(0, 34);
  const taken = new Set([...usedKeys(def), ...extra]);
  if (!taken.has(clean)) return clean;
  for (let n = 2; ; n++) if (!taken.has(`${clean}_${n}`)) return `${clean}_${n}`;
}

/** A new field of a type with the given English and Telugu label (type-specific defaults: an options list gets two options). */
export function newField(type: FieldType, key: string, label: { en: string; te: string }, option: (n: number) => { en: string; te: string }): FormField {
  const base = { key, label_en: label.en, label_te: label.te };
  switch (type) {
    case 'text': return { ...base, type, max_length: 300 };
    case 'number': return { ...base, type, min: 0, decimals: 2 };
    case 'count': return { ...base, type, min: 0 };
    case 'date': return { ...base, type, not_future: true };
    case 'yes_no': return { ...base, type };
    case 'select':
    case 'multi_select': {
      const options = [1, 2].map((n) => ({ value: `option_${n}`, label_en: option(n).en, label_te: option(n).te }));
      return { ...base, type, options };
    }
  }
}

/** Adds a field at the end of a section. */
export function addField(def: Def, sectionIndex: number, field: FormField): Def {
  const next = clone(def);
  next.sections[sectionIndex]!.fields.push(field);
  return next;
}

/** Replaces a field (same position). */
export function replaceField(def: Def, sectionIndex: number, fieldIndex: number, field: FormField): Def {
  const next = clone(def);
  next.sections[sectionIndex]!.fields[fieldIndex] = field;
  return next;
}

/**
 * Moves a field one place up or down; at the edge of a section it moves into the previous / next section (end / start).
 * Returns the definition unchanged when it cannot move.
 */
export function moveField(def: Def, sectionIndex: number, fieldIndex: number, dir: -1 | 1): { def: Def; at: [number, number] } {
  const next = clone(def);
  const fields = next.sections[sectionIndex]!.fields;
  const target = fieldIndex + dir;
  if (target >= 0 && target < fields.length) {
    [fields[fieldIndex], fields[target]] = [fields[target]!, fields[fieldIndex]!];
    return { def: next, at: [sectionIndex, target] };
  }
  const otherIndex = sectionIndex + dir;
  const other = next.sections[otherIndex];
  if (!other || fields.length === 1) return { def, at: [sectionIndex, fieldIndex] };
  const [f] = fields.splice(fieldIndex, 1);
  if (dir === -1) other.fields.push(f!); else other.fields.unshift(f!);
  return { def: next, at: [otherIndex, dir === -1 ? other.fields.length - 1 : 0] };
}

/** Removes a field; conditions that pointed at it are removed too (their questions are then always shown). */
export function removeField(def: Def, sectionIndex: number, fieldIndex: number): { def: Def; clearedConditions: string[] } {
  const next = clone(def);
  const [removed] = next.sections[sectionIndex]!.fields.splice(fieldIndex, 1);
  const cleared: string[] = [];
  for (const f of formFields(next)) {
    if (f.show_if && f.show_if.field === removed?.key) {
      delete f.show_if;
      cleared.push(f.key);
    }
  }
  return { def: next, clearedConditions: cleared };
}

export function addSection(def: Def, section: FormSection): Def {
  const next = clone(def);
  next.sections.push(section);
  return next;
}

export function replaceSection(def: Def, sectionIndex: number, patch: Partial<Omit<FormSection, 'fields'>>): Def {
  const next = clone(def);
  next.sections[sectionIndex] = { ...next.sections[sectionIndex]!, ...patch };
  return next;
}

export function moveSection(def: Def, sectionIndex: number, dir: -1 | 1): Def {
  const target = sectionIndex + dir;
  if (target < 0 || target >= def.sections.length) return def;
  const next = clone(def);
  [next.sections[sectionIndex], next.sections[target]] = [next.sections[target]!, next.sections[sectionIndex]!];
  return next;
}

/** Removes a section and its fields (conditions on those fields are removed). Never the last section. */
export function removeSection(def: Def, sectionIndex: number): { def: Def; clearedConditions: string[] } {
  if (def.sections.length <= 1) return { def, clearedConditions: [] };
  const next = clone(def);
  const [gone] = next.sections.splice(sectionIndex, 1);
  const keys = new Set(gone!.fields.map((f) => f.key));
  const cleared: string[] = [];
  for (const f of formFields(next)) {
    if (f.show_if && keys.has(f.show_if.field)) {
      delete f.show_if;
      cleared.push(f.key);
    }
  }
  return { def: next, clearedConditions: cleared };
}

/** Fields before this one that a condition may point at (an earlier field; config.form_definition_problem). */
export function earlierFields(def: Def, key: string): FormField[] {
  const all = formFields(def);
  const i = all.findIndex((f) => f.key === key);
  return i < 0 ? all : all.slice(0, i);
}

/** Which fields depend on a field through show_if. */
export function dependents(def: Def, key: string): string[] {
  return formFields(def).filter((f) => f.show_if?.field === key).map((f) => f.key);
}

/** Problems of a definition with a path (sections.0.fields.2.key) for the builder, from formDefinitionSchema. */
export function definitionIssues(def: unknown): { path: string; message: string }[] {
  const r = formDefinitionSchema.safeParse(def);
  return r.success ? [] : r.error.issues.map((i) => ({ path: i.path.join('.'), message: i.message }));
}

/** The section / field index a definition issue points at (for "Go to the question"). */
export function issueTarget(path: string): { section: number; field: number | null } | null {
  const m = /^sections\.(\d+)(?:\.fields\.(\d+))?/.exec(path);
  return m ? { section: Number(m[1]), field: m[2] === undefined ? null : Number(m[2]) } : null;
}

// ---------------------------------------------------------------------------------------------
// Versions: diff and impact
// ---------------------------------------------------------------------------------------------
export const FIELD_ASPECTS = ['type', 'label', 'help', 'required', 'condition', 'limits', 'options', 'section', 'position'] as const;
export type FieldAspect = (typeof FIELD_ASPECTS)[number];

export interface DefinitionDiff {
  added: string[];
  removed: string[];
  changed: { key: string; aspects: FieldAspect[] }[];
  sectionsAdded: string[];
  sectionsRemoved: string[];
  sectionsRenamed: string[];
  noteChanged: boolean;
}

const LIMIT_KEYS = ['max_length', 'min', 'max', 'decimals', 'unit_en', 'unit_te', 'not_future', 'min_choices', 'max_choices'] as const;
const same = (a: unknown, b: unknown) => JSON.stringify(a ?? null) === JSON.stringify(b ?? null);

/** What changed from version a to version b (field keys identify a question across versions). */
export function definitionDiff(a: Def, b: Def): DefinitionDiff {
  const place = (d: Def) => {
    const m = new Map<string, { f: FormField; section: string; index: number }>();
    let index = 0;
    for (const s of d.sections) for (const f of s.fields) m.set(f.key, { f, section: s.key, index: index++ });
    return m;
  };
  const pa = place(a);
  const pb = place(b);
  const orderA = [...pa.keys()].filter((k) => pb.has(k));
  const orderB = [...pb.keys()].filter((k) => pa.has(k));
  const diff: DefinitionDiff = {
    added: [...pb.keys()].filter((k) => !pa.has(k)),
    removed: [...pa.keys()].filter((k) => !pb.has(k)),
    changed: [],
    sectionsAdded: b.sections.filter((s) => !a.sections.some((x) => x.key === s.key)).map((s) => s.key),
    sectionsRemoved: a.sections.filter((s) => !b.sections.some((x) => x.key === s.key)).map((s) => s.key),
    sectionsRenamed: b.sections.filter((s) => {
      const o = a.sections.find((x) => x.key === s.key);
      return o && (o.title_en !== s.title_en || (o.title_te ?? null) !== (s.title_te ?? null)
        || (o.description_en ?? null) !== (s.description_en ?? null) || (o.description_te ?? null) !== (s.description_te ?? null));
    }).map((s) => s.key),
    noteChanged: !same(a.note_en, b.note_en) || !same(a.note_te, b.note_te),
  };
  for (const [key, nb] of pb) {
    const na = pa.get(key);
    if (!na) continue;
    const fa = na.f as Record<string, unknown>;
    const fb = nb.f as Record<string, unknown>;
    const aspects: FieldAspect[] = [];
    if (fa.type !== fb.type) aspects.push('type');
    if (!same(fa.label_en, fb.label_en) || !same(fa.label_te, fb.label_te)) aspects.push('label');
    if (!same(fa.help_en, fb.help_en) || !same(fa.help_te, fb.help_te)) aspects.push('help');
    if (Boolean(fa.required) !== Boolean(fb.required)) aspects.push('required');
    if (!same(fa.show_if, fb.show_if)) aspects.push('condition');
    if (LIMIT_KEYS.some((k) => !same(fa[k], fb[k]))) aspects.push('limits');
    if (!same(fa.options, fb.options)) aspects.push('options');
    if (na.section !== nb.section) aspects.push('section');
    else if (orderA.indexOf(key) !== orderB.indexOf(key)) aspects.push('position');
    if (aspects.length > 0) diff.changed.push({ key, aspects });
  }
  return diff;
}

/** True when nothing changed. */
export function diffIsEmpty(d: DefinitionDiff): boolean {
  return d.added.length + d.removed.length + d.changed.length + d.sectionsAdded.length + d.sectionsRemoved.length
    + d.sectionsRenamed.length === 0 && !d.noteChanged;
}

/**
 * Fields of the published version that the draft removes or whose type changes, and that have answers in submissions
 * (the same rule as portal.form_publish): publishing needs a confirmation; the answers stay with their version.
 */
export function removalImpact(published: Def | null, draft: Def, answers: Record<string, number>): { key: string; answers: number; kind: 'removed' | 'type' }[] {
  if (!published) return [];
  const now = new Map(formFields(draft).map((f) => [f.key, f.type]));
  return formFields(published)
    .filter((f) => (answers[f.key] ?? 0) > 0 && now.get(f.key) !== f.type)
    .map((f) => ({ key: f.key, answers: answers[f.key] ?? 0, kind: now.has(f.key) ? 'type' as const : 'removed' as const }))
    .sort((x, y) => x.key.localeCompare(y.key));
}

/** The definition a new form starts with: one section with one yes / no question (labels from the interface text). */
export function starterDefinition(words: { section: { en: string; te: string }; question: { en: string; te: string } }): Def {
  return {
    sections: [{ key: 'section_1', title_en: words.section.en, title_te: words.section.te, fields: [
      { key: 'question_1', type: 'yes_no', required: true, label_en: words.question.en, label_te: words.question.te },
    ] }],
  };
}

/** A condition from the condition editor's inputs (values as typed; numbers and yes / no follow the controlling field's type). */
export function buildCondition(field: FormField, op: 'equals' | 'not_equals' | 'in', values: string[]): Condition | null {
  const parse = (v: string): string | number | boolean | null => {
    if (field.type === 'yes_no') return v === 'true' ? true : v === 'false' ? false : null;
    if (field.type === 'number' || field.type === 'count') {
      const n = Number(v.trim());
      return v.trim() !== '' && Number.isFinite(n) ? n : null;
    }
    return v.trim() === '' ? null : v.trim();
  };
  const parsed = values.map(parse).filter((v): v is string | number | boolean => v !== null);
  if (parsed.length === 0) return null;
  if (op === 'in') return { field: field.key, in: [...new Set(parsed)].slice(0, 50) };
  return op === 'equals' ? { field: field.key, equals: parsed[0]! } : { field: field.key, not_equals: parsed[0]! };
}

/** Field types the builder offers: exactly those both validators and the renderer support. */
export const BUILDER_FIELD_TYPES: readonly FieldType[] = FIELD_TYPES;
