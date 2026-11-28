import { describe, expect, it } from 'vitest';
import {
  addField, addSection, buildCondition, definitionDiff, definitionIssues, dependents, diffIsEmpty, earlierFields, formBuilderErrorKey, freeKey,
  issueTarget, moveField, moveSection, newField, removalImpact, removedFromRefusal, removeField, removeSection, starterDefinition,
} from '../src/form-builder';
import { conditionHolds, formDefinitionSchema, translationGaps, visibleKeys, type FormDefinition } from '../src/forms';

/** The builder's pure editing helpers (Forms screens; DATABASE_DESIGN §7.4.1) and the definition validator they feed. */
const label = { en: 'Question', te: 'ప్రశ్న' };
const opt = (n: number) => ({ en: `Option ${n}`, te: `ఎంపిక ${n}` });
const base: FormDefinition = formDefinitionSchema.parse({
  sections: [
    { key: 's1', title_en: 'One', title_te: 'ఒకటి', fields: [
      { key: 'held', type: 'yes_no', required: true, label_en: 'Held?', label_te: 'జరిగిందా?' },
      { key: 'people', type: 'count', min: 0, label_en: 'People', label_te: 'వ్యక్తులు', show_if: { field: 'held', equals: true } },
    ] },
    { key: 's2', title_en: 'Two', title_te: 'రెండు', fields: [{ key: 'note', type: 'text', label_en: 'Note', label_te: 'గమనిక' }] },
  ],
});

describe('starter and new fields', () => {
  it('the starter definition is valid and fully translated', () => {
    const d = starterDefinition({ section: { en: 'Section 1', te: 'విభాగం 1' }, question: label });
    expect(definitionIssues(d)).toEqual([]);
    expect(translationGaps(d)).toEqual([]);
  });
  it('every field type the builder offers is valid as created', () => {
    for (const type of ['text', 'number', 'count', 'date', 'select', 'yes_no', 'multi_select'] as const) {
      const d = addField(base, 1, newField(type, freeKey(base, type), label, opt));
      expect(definitionIssues(d), type).toEqual([]);
      expect(translationGaps(d), type).toEqual([]);
    }
  });
  it('freeKey avoids every used key and cleans the base', () => {
    expect(freeKey(base, 'held')).toBe('held_2');
    expect(freeKey(base, 'S1')).toBe('s1_2');
    expect(freeKey(base, '9 Village name!')).toBe('village_name');
    expect(freeKey(base, 'x', ['x'])).toBe('x_2');
  });
});

describe('moving (keyboard: up / down buttons)', () => {
  it('moves within a section', () => {
    const r = moveField(base, 0, 1, -1);
    expect(r.def.sections[0]!.fields.map((f) => f.key)).toEqual(['people', 'held']);
    expect(r.at).toEqual([0, 0]);
    // people now sits before the field its condition reads: the validator says so.
    expect(definitionIssues(r.def).map((i) => i.message)).toContain('show_if refers to an earlier field');
  });
  it('moves across sections at the edges and never empties a section', () => {
    const down = moveField(base, 0, 1, 1);
    expect(down.def.sections[1]!.fields.map((f) => f.key)).toEqual(['people', 'note']);
    expect(down.at).toEqual([1, 0]);
    const stuck = moveField(base, 1, 0, 1);
    expect(stuck.def).toBe(base);
    expect(moveField(base, 1, 0, -1).def.sections[0]!.fields.map((f) => f.key)).toEqual(['held', 'people']);
  });
  it('moves sections', () => {
    expect(moveSection(base, 1, -1).sections.map((s) => s.key)).toEqual(['s2', 's1']);
    expect(moveSection(base, 0, -1)).toBe(base);
  });
});

describe('removing', () => {
  it('removing a field clears the conditions that read it', () => {
    const r = removeField(base, 0, 0);
    expect(r.clearedConditions).toEqual(['people']);
    expect(definitionIssues(r.def)).toEqual([]);
  });
  it('a section goes with its fields, never the last one', () => {
    const r = removeSection(base, 0);
    expect(r.def.sections.map((s) => s.key)).toEqual(['s2']);
    expect(removeSection(r.def, 0).def).toBe(r.def);
    const added = addSection(base, { key: 's3', title_en: 'Three', title_te: 'మూడు', fields: [{ key: 'z', type: 'yes_no', label_en: 'Z', label_te: 'జ' }] });
    expect(added.sections).toHaveLength(3);
  });
  it('dependents and earlier fields', () => {
    expect(dependents(base, 'held')).toEqual(['people']);
    expect(earlierFields(base, 'note').map((f) => f.key)).toEqual(['held', 'people']);
    expect(earlierFields(base, 'held')).toEqual([]);
  });
});

describe('conditions', () => {
  const held = base.sections[0]!.fields[0]!;
  const people = base.sections[0]!.fields[1]!;
  it('builds equals, not_equals and in with the controlling field\'s value type', () => {
    expect(buildCondition(held, 'equals', ['true'])).toEqual({ field: 'held', equals: true });
    expect(buildCondition(people, 'not_equals', ['0'])).toEqual({ field: 'people', not_equals: 0 });
    expect(buildCondition(people, 'in', ['1', '2', '2', 'x'])).toEqual({ field: 'people', in: [1, 2] });
    expect(buildCondition(people, 'in', [''])).toBeNull();
  });
  it('holds like the database', () => {
    expect(conditionHolds({ field: 'k', not_equals: 'a' }, undefined)).toBe(false);
    expect(conditionHolds({ field: 'k', not_equals: 'a' }, 'b')).toBe(true);
    expect(conditionHolds({ field: 'k', in: [1, 2] }, 2)).toBe(true);
    expect(visibleKeys(base, { held: false }).has('people')).toBe(false);
  });
});

describe('versions', () => {
  it('diff: added, removed, changed aspects, sections', () => {
    const next = formDefinitionSchema.parse({
      note_en: 'New note', note_te: 'కొత్త గమనిక',
      sections: [
        { key: 's1', title_en: 'One!', title_te: 'ఒకటి', fields: [
          { key: 'held', type: 'yes_no', label_en: 'Held?', label_te: 'జరిగిందా?' },
          { key: 'people', type: 'number', min: 0, label_en: 'People present', label_te: 'వ్యక్తులు' },
        ] },
        { key: 's3', title_en: 'Three', title_te: 'మూడు', fields: [{ key: 'where', type: 'text', label_en: 'Where', label_te: 'ఎక్కడ' }] },
      ],
    });
    const d = definitionDiff(base, next);
    expect(d.added).toEqual(['where']);
    expect(d.removed).toEqual(['note']);
    expect(d.changed).toEqual([
      { key: 'held', aspects: ['required'] },
      { key: 'people', aspects: ['type', 'label', 'condition'] },
    ]);
    expect(d.sectionsAdded).toEqual(['s3']);
    expect(d.sectionsRemoved).toEqual(['s2']);
    expect(d.sectionsRenamed).toEqual(['s1']);
    expect(d.noteChanged).toBe(true);
    expect(diffIsEmpty(definitionDiff(base, base))).toBe(true);
    expect(definitionDiff(base, moveField(base, 0, 1, 1).def).changed).toEqual([{ key: 'people', aspects: ['section'] }]);
  });
  it('impact: an answered field removed or retyped (as portal.form_publish)', () => {
    const draft = removeField(base, 1, 0).def;
    expect(removalImpact(base, draft, { note: 4, held: 9 })).toEqual([{ key: 'note', answers: 4, kind: 'removed' }]);
    expect(removalImpact(base, draft, { held: 9 })).toEqual([]);
    expect(removalImpact(null, draft, { note: 4 })).toEqual([]);
    const retyped = formDefinitionSchema.parse(JSON.parse(JSON.stringify(base).replace('"type":"count"', '"type":"number"')));
    expect(removalImpact(base, retyped, { people: 2 })).toEqual([{ key: 'people', answers: 2, kind: 'type' }]);
  });
});

describe('database refusals', () => {
  it('map to formBuilder messages', () => {
    expect(formBuilderErrorKey('42501', 'x')).toBe('formBuilder.errors.not_allowed');
    expect(formBuilderErrorKey('40001', 'x')).toBe('formBuilder.errors.conflict');
    expect(formBuilderErrorKey('23505', 'x')).toBe('formBuilder.errors.name_taken');
    expect(formBuilderErrorKey('22023', 'forms: telugu missing: fields.a.label')).toBe('formBuilder.errors.telugu_missing');
    expect(formBuilderErrorKey('22023', 'forms: confirm removed fields: a, b')).toBe('formBuilder.errors.confirm_removed');
    expect(formBuilderErrorKey('22023', 'forms: a draft is already open')).toBe('formBuilder.errors.draft_open');
    expect(formBuilderErrorKey('22023', 'forms: sections: an array')).toBe('formBuilder.errors.invalid');
    expect(formBuilderErrorKey(undefined, 'boom')).toBe('formBuilder.errors.unavailable');
    expect(removedFromRefusal('forms: confirm removed fields: note, people')).toEqual(['note', 'people']);
    expect(issueTarget('sections.1.fields.3.key')).toEqual({ section: 1, field: 3 });
    expect(issueTarget('sections.0.title_en')).toEqual({ section: 0, field: null });
    expect(issueTarget('note_en')).toBeNull();
  });
});
