import { describe, expect, it } from 'vitest';
import { checkBodySchema, draftSchema, formBuilderFieldErrors, newFormSchema } from '@/lib/form-builder-forms';
import { statusOf } from '@/lib/form-builder-view';

/** Zod schemas of the Forms screens' server actions and the list status (form builder; DATABASE_DESIGN §7.4.1). */
const def = { sections: [{ key: 's', title_en: 'S', title_te: 'ఎస్', fields: [{ key: 'q', type: 'yes_no', label_en: 'Q?', label_te: 'ప్ర?' }] }] };
const district = 'test-district';

describe('new form', () => {
  const ok = { district, scope: 'district', name: 'Monthly_Visit', purpose: 'field_report', titleEn: ' Monthly ', titleTe: 'నెలవారీ',
    descriptionEn: '', readPermission: 'field.report.read', submitPermission: 'field.report.create' };
  it('accepts a valid form and lower-cases the short name', () => {
    const r = newFormSchema.parse(ok);
    expect(r.name).toBe('monthly_visit');
    expect(r.titleEn).toBe('Monthly');
    expect(r.descriptionEn).toBeNull();
  });
  it('refuses a bad name, a missing Telugu title and an unknown scope, with message keys', () => {
    const r = newFormSchema.safeParse({ ...ok, name: '1x', titleTe: ' ', scope: 'mandal' });
    expect(r.success).toBe(false);
    expect(formBuilderFieldErrors(r.error!)).toEqual({
      name: 'formBuilder.validation.name', titleTe: 'formBuilder.validation.required', scope: 'formBuilder.validation.required',
    });
  });
});

describe('draft save / publish', () => {
  const ok = { district, key: 'field.test_district.monthly', versionId: '0b3c2f6e-1c2d-4e5f-8a9b-0c1d2e3f4a5b', rowVersion: '3',
    definition: JSON.stringify(def), changeNote: '', intent: 'publish', confirmRemoved: 'yes' };
  it('parses the definition with the form rules', () => {
    const r = draftSchema.parse(ok);
    expect(r.rowVersion).toBe(3);
    expect(r.definition.sections[0]!.fields[0]!.key).toBe('q');
    expect(r.intent).toBe('publish');
    expect(r.confirmRemoved).toBe(true);
    expect(draftSchema.parse({ ...ok, intent: undefined, confirmRemoved: 'no' })).toMatchObject({ intent: 'save', confirmRemoved: false });
  });
  it('refuses a definition the database would refuse, and broken JSON', () => {
    const bad = draftSchema.safeParse({ ...ok, definition: JSON.stringify({ sections: [] }) });
    expect(formBuilderFieldErrors(bad.error!)).toEqual({ definition: 'formBuilder.validation.definition' });
    expect(formBuilderFieldErrors(draftSchema.safeParse({ ...ok, definition: '{' }).error!)).toEqual({ definition: 'formBuilder.validation.invalid' });
    expect(draftSchema.safeParse({ ...ok, rowVersion: '0' }).success).toBe(false);
  });
  it('the check body', () => {
    expect(checkBodySchema.safeParse({ definition: def, answers: { q: true }, complete: true }).success).toBe(true);
    expect(checkBodySchema.safeParse({ definition: def, answers: [], complete: true }).success).toBe(false);
  });
});

describe('list status', () => {
  it('off, published, draft, retired, none', () => {
    const r = { active: true, published_version: null, draft_version: null, latest_status: null };
    expect(statusOf({ ...r, active: false, published_version: 2 })).toBe('off');
    expect(statusOf({ ...r, published_version: 2, draft_version: 3 })).toBe('published');
    expect(statusOf({ ...r, draft_version: 1, latest_status: 'draft' })).toBe('draft');
    expect(statusOf({ ...r, latest_status: 'retired' })).toBe('retired');
    expect(statusOf(r)).toBe('none');
  });
});
