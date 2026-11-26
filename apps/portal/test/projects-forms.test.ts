import { describe, expect, it } from 'vitest';
import { isEnterpriseTemplate, stageName, stageOptions, templateSchema } from '@serp/db/projects';
import {
  detailsFromForm, eventFormSchema, figureKey, linkFormSchema, projErrorKey, projErrorParam, projectFormSchema, safeProjPath, unitFormSchema,
  unitTemplateErrors,
} from '@/lib/projects-forms';
import { canReviewEvent, canonicalTone, share, unitTitle } from '@/lib/projects-view';

/**
 * Project-spine forms and helpers (DATABASE_DESIGN §14.1.2). The template here is a test fixture with neutral codes; the
 * database validates every rule again (pgTAP 180-181).
 */
const U = '00000000-0000-4000-8000-000000000001';
const U2 = '00000000-0000-4000-8000-000000000002';
const U3 = '00000000-0000-4000-8000-000000000003';
const EXC = new Set(['on_hold', 'cancelled']);

const template = templateSchema.parse({
  legs: [{ key: 'main', name_en: 'Main', lead: true }],
  project_stages: [{ code: 'open', name_en: 'Open', canonical: 'executing' }],
  unit_stages: [
    { code: 's1', name_en: 'Stage one', name_te: 'దశ ఒకటి', canonical: 'proposed' },
    { code: 's2', name_en: 'Stage two', canonical: 'funded' },
    { code: 's3', name_en: 'Stage three', canonical: 'grounded', counts_as_achievement: true },
    { code: 'hold', name_en: 'On hold', canonical: 'on_hold' },
    { code: 'drop', name_en: 'Dropped', canonical: 'cancelled' },
  ],
  project_fields: [
    { key: 'size', name_en: 'Size', kind: 'number', required: true },
    { key: 'ref', name_en: 'Reference', kind: 'text' },
    { key: 'ok', name_en: 'OK', kind: 'boolean' },
  ],
  unit: { kinds: ['individual_enterprise'], label: 'none', sector_required: true, sectors: [{ code: 'a', group: 'farm', name_en: 'A' }] },
});

describe('template helpers (@serp/db/projects)', () => {
  it('offers the next stage, exceptions with a reason, and backward moves with a reason', () => {
    const opts = stageOptions(template, 'unit', 's2', 's2', EXC);
    expect(opts.map((o) => [o.code, o.kind, o.needsReason])).toEqual([
      ['s3', 'next', false], ['hold', 'exception', true], ['drop', 'exception', true], ['s1', 'back', true],
    ]);
  });
  it('never offers a skip', () => {
    expect(stageOptions(template, 'unit', 's1', 's1', EXC).map((o) => o.code)).not.toContain('s3');
  });
  it('from on hold: resume where it stopped, or the next stage', () => {
    const opts = stageOptions(template, 'unit', 'hold', 's2', EXC);
    expect(opts.filter((o) => !o.needsReason).map((o) => [o.code, o.kind])).toEqual([['s3', 'next'], ['s2', 'resume']]);
  });
  it('names stages in the interface language from the template', () => {
    expect(stageName(template, 'unit', 's1', 'te')).toBe('దశ ఒకటి');
    expect(stageName(template, 'unit', 's2', 'te')).toBe('Stage two');
    expect(stageName(template, 'unit', 'zz', 'en')).toBe('zz');
  });
  it('detects an entrepreneur template from its unit kinds, not a code', () => {
    expect(isEnterpriseTemplate(template)).toBe(true);
    expect(isEnterpriseTemplate(templateSchema.parse({ ...template, unit: { kinds: ['site'] } }))).toBe(false);
  });
});

describe('project form', () => {
  const base = { district: 'test-district', nameEn: 'P', startDate: '2026-01-01', districtUnitId: U, projectTypeId: U2 };
  it('a project without mandal or village is district-wide', () => {
    expect(projectFormSchema.parse(base).geoUnitId).toBe(U);
    expect(projectFormSchema.parse({ ...base, mandalId: U2 }).geoUnitId).toBe(U2);
    expect(projectFormSchema.parse({ ...base, mandalId: U2, villageId: U3 }).geoUnitId).toBe(U3);
  });
  it('a new project needs a type', () => {
    expect(projectFormSchema.safeParse({ ...base, projectTypeId: '' }).success).toBe(false);
  });
  it('district fields follow the template', () => {
    expect(detailsFromForm(template, { field_size: '1,200', field_ref: 'GN-1', field_ok: 'yes' })).toEqual({
      details: { size: 1200, ref: 'GN-1', ok: true }, errors: {},
    });
    expect(detailsFromForm(template, {}).errors).toEqual({ field_size: 'projects.validation.required' });
    expect(detailsFromForm(template, { field_size: 'ten' }).errors).toEqual({ field_size: 'projects.validation.number' });
  });
});

describe('unit form', () => {
  const base = { district: 'test-district', projectId: U, unitKind: 'individual_enterprise', mandalId: U2, sectorCode: 'a', shgId: U3 };
  it('an enterprise keeps no label and needs its SHG', () => {
    expect(unitFormSchema.parse({ ...base, label: 'A name' }).label).toBeNull();
    expect(unitFormSchema.safeParse({ ...base, shgId: '' }).success).toBe(false);
  });
  it('needs a place', () => {
    expect(unitFormSchema.safeParse({ ...base, mandalId: '' }).success).toBe(false);
  });
  it('new / existing maps to a boolean', () => {
    expect(unitFormSchema.parse({ ...base, enterpriseStatus: 'new' }).enterpriseStatus).toBe(true);
    expect(unitFormSchema.parse({ ...base, enterpriseStatus: 'existing' }).enterpriseStatus).toBe(false);
    expect(unitFormSchema.parse(base).enterpriseStatus).toBeNull();
  });
  it('template rules: sector required and from the list', () => {
    expect(unitTemplateErrors(template, { unitKind: 'individual_enterprise', label: null, sectorCode: null })).toEqual({ sectorCode: 'projects.validation.required' });
    expect(unitTemplateErrors(template, { unitKind: 'individual_enterprise', label: null, sectorCode: 'x' })).toEqual({ sectorCode: 'projects.validation.invalid' });
  });
});

describe('event form', () => {
  const base = { district: 'test-district', projectId: U };
  it('a stage move needs the stage', () => {
    expect(eventFormSchema.safeParse({ ...base, kind: 'status_change' }).success).toBe(false);
    expect(eventFormSchema.parse({ ...base, kind: 'status_change', toStage: 's2' }).toStage).toBe('s2');
  });
  it('a figure needs a name and a value and becomes a quantity', () => {
    expect(eventFormSchema.safeParse({ ...base, kind: 'progress_update', figureName: 'Farmers' }).success).toBe(false);
    expect(eventFormSchema.parse({ ...base, kind: 'progress_update', figureName: 'Farmers linked', figureValue: '28' }).quantities).toEqual({ farmers_linked: 28 });
  });
  it('an issue needs a note; a handover needs two different legs', () => {
    expect(eventFormSchema.safeParse({ ...base, kind: 'issue' }).success).toBe(false);
    expect(eventFormSchema.safeParse({ ...base, kind: 'handover', legId: U2, toLegId: U2 }).success).toBe(false);
    expect(eventFormSchema.safeParse({ ...base, kind: 'handover', legId: U2, toLegId: U3 }).success).toBe(true);
  });
  it('a stage is sent only with a stage move', () => {
    expect(eventFormSchema.parse({ ...base, kind: 'issue', note: 'x', toStage: 's2' }).toStage).toBeNull();
  });
  it('figure keys are short and safe', () => {
    expect(figureKey(' Acres covered (approx) ')).toBe('acres_covered_approx');
    expect(figureKey('2 rooms')).toBe('n_2_rooms');
  });
});

describe('link form', () => {
  const base = { district: 'test-district', projectId: U };
  it('reads the picker of the chosen type', () => {
    expect(linkFormSchema.parse({ ...base, objectType: 'institution', role: 'beneficiary', institutionId: U2, membersCovered: '10' })).toMatchObject({ objectId: U2, membersCovered: 10 });
    expect(linkFormSchema.parse({ ...base, objectType: 'geo_unit', role: 'coverage', mandalId: U2, villageId: U3 }).objectId).toBe(U3);
  });
  it('refuses a role of another type and a missing object', () => {
    expect(linkFormSchema.safeParse({ ...base, objectType: 'programme', role: 'beneficiary', programmeId: U2 }).success).toBe(false);
    expect(linkFormSchema.safeParse({ ...base, objectType: 'programme', role: 'funded_by' }).success).toBe(false);
  });
  it('members covered only for institutions', () => {
    expect(linkFormSchema.parse({ ...base, objectType: 'programme', role: 'funded_by', programmeId: U2, membersCovered: '5' }).membersCovered).toBeNull();
  });
});

describe('errors, paths and view helpers', () => {
  it('maps database refusals to messages, never SQL text', () => {
    expect(projErrorKey('22023', 'events: stages are recorded in order; the next stage is s2')).toBe('projects.errors.stage_order');
    expect(projErrorKey('22023', 'events: a milestone is reached after its planned date; give the delay reason')).toBe('projects.errors.delay_reason');
    expect(projErrorKey('42501', 'events: you cannot review your own update')).toBe('projects.errors.own_update');
    expect(projErrorKey('23505', 'duplicate key value violates unique constraint "events_one_pending_status_idx"')).toBe('projects.errors.pending_exists');
    expect(projErrorKey('23514', 'institution link: this institution type cannot be linked as x')).toBe('projects.errors.link');
    expect(projErrorKey(undefined)).toBe('projects.errors.unavailable');
  });
  it('shows only known error keys from the query string', () => {
    expect(projErrorParam('stale')).toBe('projects.errors.stale');
    expect(projErrorParam('<script>')).toBeNull();
  });
  it("returns only inside the district's projects or entrepreneurs", () => {
    expect(safeProjPath('d1', '/d/d1/projects/review')).toBe('/d/d1/projects/review');
    expect(safeProjPath('d1', '/d/d1/entrepreneurs/x')).toBe('/d/d1/entrepreneurs/x');
    expect(safeProjPath('d1', '/d/d2/projects')).toBe('/d/d1/projects');
    expect(safeProjPath('d1', 'https://example.org')).toBe('/d/d1/projects');
  });
  it("review buttons need the code, a pending event and someone else's", () => {
    const perms = new Set(['proj.event.review']);
    expect(canReviewEvent(perms, { review_state: 'pending', created_by_me: false })).toBe(true);
    expect(canReviewEvent(perms, { review_state: 'pending', created_by_me: true })).toBe(false);
    expect(canReviewEvent(new Set(), { review_state: 'pending', created_by_me: false })).toBe(false);
  });
  it('tones, titles and shares', () => {
    expect(canonicalTone('grounded')).toBe('ok');
    expect(canonicalTone('cancelled')).toBe('bad');
    expect(unitTitle({ code: 'UNT-1', label: null })).toBe('UNT-1');
    expect(unitTitle({ code: 'UNT-1', label: 'Site 1' })).toBe('Site 1 · UNT-1');
    expect(share(1, 4)).toBe(25);
    expect(share(1, 0)).toBeNull();
  });
});
