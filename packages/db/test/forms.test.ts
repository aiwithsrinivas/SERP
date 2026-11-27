import { describe, expect, it } from 'vitest';
import { answerErrors, answersSchema, answerText, cleanAnswers, formDefinitionSchema, parseAnswerRefusal, visibleKeys, type FormDefinition } from '../src/forms';
import { monthBounds, evidenceExtension, EVIDENCE_PATH } from '../src/field';

// The same compact definition as supabase/tests/database/260_forms_registry.test.sql, so both implementations are held
// to the same cases (codes of config.form_answer_errors).
const def: FormDefinition = formDefinitionSchema.parse({
  sections: [{ key: 'a', title_en: 'A', fields: [
    { key: 'held', type: 'yes_no', required: true, label_en: 'Held?' },
    { key: 'people', type: 'count', required: true, min: 0, max: 100, label_en: 'People', show_if: { field: 'held', equals: true } },
    { key: 'amount', type: 'number', min: 0, max: 1000, decimals: 2, unit_en: '₹', label_en: 'Amount' },
    { key: 'on', type: 'date', not_future: true, label_en: 'On' },
    { key: 'kind', type: 'select', label_en: 'Kind', options: [{ value: 'x', label_en: 'X' }, { value: 'y', label_en: 'Y' }] },
    { key: 'tags', type: 'multi_select', min_choices: 1, max_choices: 2, label_en: 'Tags',
      options: [{ value: 'p', label_en: 'P' }, { value: 'q', label_en: 'Q' }, { value: 'r', label_en: 'R' }] },
    { key: 'note', type: 'text', max_length: 5, label_en: 'Note' },
  ] }],
});
const today = '2026-11-27';

describe('form definitions (config.form_definition_problem)', () => {
  it('accepts the test definition', () => expect(def.sections[0]!.fields).toHaveLength(7));
  const bad = (d: unknown) => formDefinitionSchema.safeParse(d).success;
  it('refuses what the database refuses', () => {
    expect(bad({})).toBe(false);
    expect(bad({ sections: [], x: 1 })).toBe(false);
    expect(bad({ sections: [{ key: 'a', title_en: 'A', fields: [{ key: 'f', type: 'photo', label_en: 'F' }] }] })).toBe(false);
    expect(bad({ sections: [{ key: 'a', title_en: 'A', fields: [{ key: 'f', type: 'text', label_en: 'F' }, { key: 'f', type: 'text', label_en: 'G' }] }] })).toBe(false);
    expect(bad({ sections: [{ key: 'a', title_en: 'A', fields: [
      { key: 'f', type: 'text', label_en: 'F', show_if: { field: 'g', equals: true } }, { key: 'g', type: 'yes_no', label_en: 'G' }] }] })).toBe(false);
    expect(bad({ sections: [{ key: 'a', title_en: 'A', fields: [
      { key: 'f', type: 'select', label_en: 'F', options: [{ value: 'a', label_en: 'A' }, { value: 'a', label_en: 'B' }] }] }] })).toBe(false);
    expect(bad({ sections: [{ key: 'a', title_en: 'A', fields: [{ key: 'f', type: 'text', label_en: 'F', min: 1 }] }] })).toBe(false);
    expect(bad({ sections: [{ key: 'a', title_en: 'A', fields: [{ key: 'f', type: 'count', label_en: 'F', min: 5, max: 1 }] }] })).toBe(false);
    expect(bad({ sections: [{ key: 'a', title_en: 'A', fields: [{ key: 'f', type: 'text' }] }] })).toBe(false);
  });
});

describe('answers (config.form_answer_errors)', () => {
  const e = (a: Record<string, unknown>, complete = false) => answerErrors(def, a, complete, today);
  it('valid and skipped answers', () => {
    expect(e({ held: true, people: 12, amount: 10.5, on: '2026-01-02', kind: 'x', tags: ['p', 'q'], note: 'ok' }, true)).toEqual({});
    expect(e({ held: false }, true)).toEqual({});
  });
  it('required only when sent, and only when shown', () => {
    expect(e({}, true)).toEqual({ held: 'required' });
    expect(e({}, false)).toEqual({});
    expect(e({ held: true }, true)).toEqual({ people: 'required' });
  });
  it('every error code', () => {
    expect(e({ held: false, people: 3 }).people).toBe('not_shown');
    expect(e({ held: 'yes' }).held).toBe('type');
    expect(e({ held: true, people: 2.5 }).people).toBe('whole_number');
    expect(e({ held: true, people: 101 }).people).toBe('max');
    expect(e({ amount: -1 }).amount).toBe('min');
    expect(e({ amount: 1.234 }).amount).toBe('decimals');
    expect(e({ amount: '10' }).amount).toBe('type');
    expect(e({ on: '2026-02-30' }).on).toBe('date');
    expect(e({ on: '2999-01-01' }).on).toBe('future');
    expect(e({ kind: 'z' }).kind).toBe('not_option');
    expect(e({ tags: ['p', 'p'] }).tags).toBe('duplicate');
    expect(e({ tags: ['p', 'q', 'r'] }).tags).toBe('too_many');
    expect(e({ tags: ['s'] }).tags).toBe('not_option');
    expect(e({ note: 'toolong' }).note).toBe('too_long');
    expect(e({ note: '   ' }).note).toBe('empty');
    expect(e({ surname: 'x' }).surname).toBe('unknown_field');
  });
  it('a Zod schema built from the definition reports the codes per field', () => {
    const r = answersSchema(def, { complete: true, today }).safeParse({ held: true, people: 200 });
    expect(r.success).toBe(false);
    expect(r.error!.issues.map((i) => [i.path.join('.'), i.message])).toEqual([['people', 'max']]);
  });
  it('visibility follows show_if', () => {
    expect(visibleKeys(def, { held: true }).has('people')).toBe(true);
    expect(visibleKeys(def, { held: false }).has('people')).toBe(false);
  });
  it('cleanAnswers drops hidden, empty and unknown answers', () => {
    expect(cleanAnswers(def, { held: false, people: 3, note: ' ', tags: [], other: 1, kind: 'x' })).toEqual({ held: false, kind: 'x' });
  });
  it('answer text and the database refusal', () => {
    const amount = def.sections[0]!.fields[2]!;
    expect(answerText(amount, 1500, 'en', { yes: 'Yes', no: 'No' })).toBe('₹1,500');
    expect(answerText(def.sections[0]!.fields[0]!, true, 'en', { yes: 'Yes', no: 'No' })).toBe('Yes');
    expect(parseAnswerRefusal('forms: answer people: required')).toEqual({ key: 'people', code: 'required' });
    expect(parseAnswerRefusal('field: something else')).toBeNull();
  });
});

describe('field helpers', () => {
  it('month bounds', () => {
    expect(monthBounds('2026-02')).toEqual({ start: '2026-02-01', end: '2026-02-28' });
    expect(monthBounds('2026-13')).toBeNull();
  });
  it('evidence paths and extensions', () => {
    expect(evidenceExtension('image/jpeg')).toBe('jpg');
    expect(evidenceExtension('image/gif')).toBeNull();
    expect(EVIDENCE_PATH.test('district/abc/field/2026/11/0b3c6a4e-1111-4222-8333-444455556666.jpg')).toBe(true);
    expect(EVIDENCE_PATH.test('district/abc/field/2026/11/../x.jpg')).toBe(false);
  });
});
