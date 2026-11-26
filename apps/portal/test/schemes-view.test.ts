import { describe, expect, it } from 'vitest';
import {
  catalogueFilters, filterCatalogue, financialYearOf, isFinancialYear, placeRows, schemeLabel, shiftYear, targetYears,
  type AchievementRecord, type TargetRecord,
} from '@serp/db/schemes';
import {
  isSchemeCode, parseCatalogueForm, parseDistrictSetting, parseTargetForm, parseTargetKey, recordPeriod, schemeErrorKey,
  schemeErrorParam,
} from '@/lib/scheme-forms';
import { periodHref, periodLabel, placeName, runTone, schemeHref, vocab } from '@/lib/schemes-view';

/** Scheme catalogue slice 1: pure view logic and form validation (DATABASE_DESIGN §14.1.3). Codes here are test data. */
const M1 = '11111111-1111-4111-8111-111111111111';
const M2 = '22222222-2222-4222-8222-222222222222';
const ID = '33333333-3333-4333-8333-333333333333';

const target = (geo: string | null, value: number, quarter: number | null = null, extra: Partial<TargetRecord> = {}): TargetRecord => ({
  id: ID, programme_code: 'test.scheme', geo_unit_id: geo, geo_level: geo ? 'mandal' : null, geo_name_en: geo === M1 ? 'Beta' : geo === M2 ? 'Alpha' : null,
  geo_name_te: null, financial_year: '2026-27', quarter, target_value: value, unit: 'count', source_note_en: 'Letter', source_note_te: null,
  trust_level: 'reported', row_version: 1, created_at: '2026-11-01T00:00:00.000Z', created_by_name: null, created_by_me: false,
  updated_at: '2026-11-01T00:00:00.000Z', updated_by_name: null, last_changed_by_me: false, verified_at: null, verified_by_name: null, ...extra,
});
const achieved = (geo: string | null, value: number, unit: AchievementRecord['unit'] = 'count'): AchievementRecord => ({
  programme_code: 'test.scheme', geo_unit_id: geo, geo_name_en: geo === M1 ? 'Beta' : null, geo_name_te: null, achieved_value: value, unit,
  method: 'aggregate', trust_level: 'reference', source_system: 'serp_pd_dashboard', source_note_en: 'SERP', source_note_te: null,
  as_of: '2026-11-24', period_label: null, report_id: null, quality_flag: null,
});

describe('financial years and periods', () => {
  it('reads the financial year of a date (from 1 April)', () => {
    expect(financialYearOf('2026-11-28')).toBe('2026-27');
    expect(financialYearOf('2027-03-31')).toBe('2026-27');
    expect(financialYearOf('2027-04-01')).toBe('2027-28');
    expect(financialYearOf('2099-12-01')).toBe('2099-00');
  });
  it('checks YYYY-YY with consecutive years', () => {
    expect(isFinancialYear('2026-27')).toBe(true);
    expect(isFinancialYear('2026-28')).toBe(false);
    expect(isFinancialYear('26-27')).toBe(false);
  });
  it('offers last, this and next year for targets', () => {
    expect(shiftYear('2026-27', 1)).toBe('2027-28');
    expect(targetYears('2026-27')).toEqual(['2025-26', '2026-27', '2027-28']);
  });
  it('keeps the record period to the offered years', () => {
    const years = targetYears('2026-27');
    expect(recordPeriod({ fy: '2027-28', quarter: '3' }, '2026-27', years)).toEqual({ fy: '2027-28', quarter: 3 });
    expect(recordPeriod({ fy: '2001-02', quarter: '9' }, '2026-27', years)).toEqual({ fy: '2026-27', quarter: null });
  });
  it('labels periods and builds safe links', () => {
    const t = (k: string, v?: Record<string, string | number>) => `${k}${v ? JSON.stringify(v) : ''}`;
    expect(periodLabel(t, '2026-27', null)).toBe('schemes.period.year{"fy":"2026-27"}');
    expect(periodLabel(t, '2026-27', 2)).toContain('"q":2');
    expect(periodHref('/d/x/schemes/test.scheme', '2026-27', 4)).toBe('/d/x/schemes/test.scheme?fy=2026-27&quarter=4#targets');
    expect(schemeHref('x', 'test.scheme', '/edit')).toBe('/d/x/schemes/test.scheme/edit');
  });
});

describe('target vs achievement by place', () => {
  it('puts the district first, then mandals by name, and computes progress only in the same unit', () => {
    const rows = placeRows([target(null, 200), target(M1, 40), target(M2, 30)], [achieved(null, 50), achieved(M1, 10, 'inr_crore')], null);
    expect(rows.map((r) => r.geoUnitId)).toEqual([null, M2, M1]);
    expect(rows[0]!.pct).toBe(25);
    expect(rows[2]!.sameUnit).toBe(false);
    expect(rows[2]!.pct).toBeNull();
    expect(rows[1]!.achievement).toBeNull();
  });
  it('keeps the district row even with nothing set, and filters targets by quarter', () => {
    const rows = placeRows([target(null, 35, 3)], [], null);
    expect(rows).toHaveLength(1);
    expect(rows[0]!.target).toBeNull();
    expect(placeRows([target(null, 35, 3)], [], 3)[0]!.target?.target_value).toBe(35);
  });
  it('names the place', () => {
    const t = (k: string, v?: Record<string, string | number>) => `${k}:${v?.district ?? ''}`;
    expect(placeName('en', t, 'D', { geoUnitId: null, nameEn: null, nameTe: null })).toBe('schemes.place.district:D');
    expect(placeName('te', t, 'D', { geoUnitId: M1, nameEn: 'Beta', nameTe: 'బీటా' })).toBe('బీటా');
  });
});

describe('catalogue filters', () => {
  const rows = [
    { code: 'a.one', category_code: 'cat.a', sector_code: 'livestock', beneficiary_type: 'household' as const, district_status: 'enabled' as const,
      name_en: 'Dairy', name_te: null, full_name_en: null, local_name_en: 'Local dairy', local_name_te: null },
    { code: 'b.two', category_code: 'cat.b', sector_code: null, beneficiary_type: null, district_status: null,
      name_en: 'Coffee', name_te: 'కాఫీ', full_name_en: null, local_name_en: null, local_name_te: null },
  ];
  it('parses known values only', () => {
    const f = catalogueFilters({ category: 'cat.x', sector: 'none', beneficiary: 'aliens', run: 'enabled', q: '  dairy ' }, ['cat.a', 'cat.b'], ['livestock']);
    expect(f).toEqual({ category: null, sector: 'none', beneficiary: null, run: 'enabled', q: 'dairy' });
  });
  it('filters by fact, "not supplied", district status and search', () => {
    const base = catalogueFilters({}, ['cat.a', 'cat.b'], ['livestock']);
    expect(filterCatalogue(rows, { ...base, sector: 'none' }).map((r) => r.code)).toEqual(['b.two']);
    expect(filterCatalogue(rows, { ...base, sector: 'livestock' }).map((r) => r.code)).toEqual(['a.one']);
    expect(filterCatalogue(rows, { ...base, run: 'not_enabled' }).map((r) => r.code)).toEqual(['b.two']);
    expect(filterCatalogue(rows, { ...base, q: 'local' }).map((r) => r.code)).toEqual(['a.one']);
    expect(filterCatalogue(rows, { ...base, q: 'కాఫీ' }).map((r) => r.code)).toEqual(['b.two']);
  });
  it('shows the local label first, Telugu when present', () => {
    expect(schemeLabel('en', rows[0]!)).toBe('Local dairy');
    expect(schemeLabel('te', rows[1]!)).toBe('కాఫీ');
    expect(schemeLabel('te', rows[0]!)).toBe('Local dairy');
  });
  it('labels vocabulary from i18n, else the code', () => {
    expect(vocab((k) => k, () => false, 'p', 'new_code')).toBe('new_code');
    expect(runTone('enabled')).toBe('ok');
    expect(runTone(null)).toBe('ref');
  });
});

describe('forms', () => {
  const years = targetYears('2026-27');
  const places = new Set([M1]);
  it('accepts scheme codes only', () => {
    expect(isSchemeCode('farm.mini_dairy_units')).toBe(true);
    expect(isSchemeCode('../etc')).toBe(false);
    expect(isSchemeCode('nodot')).toBe(false);
  });
  it('reads the step-1 period and place, refusing anything not offered', () => {
    expect(parseTargetKey({ fy: '2026-27', quarter: '', place: 'district' }, { years, places })).toEqual({ financialYear: '2026-27', quarter: null, place: 'district' });
    expect(parseTargetKey({ fy: '2026-27', quarter: '2', place: M1 }, { years, places })?.quarter).toBe(2);
    expect(parseTargetKey({ fy: '2030-31', place: 'district' }, { years, places })).toBeNull();
    expect(parseTargetKey({ fy: '2026-27', place: M2 }, { years, places })).toBeNull();
    expect(parseTargetKey({ fy: '2026-27', quarter: '5', place: 'district' }, { years, places })).toBeNull();
  });
  it('validates a new target against the unit of the measure', () => {
    const base = { district: 'test-district', code: 'test.scheme', financialYear: '2026-27', quarter: '', place: M1, sourceNoteEn: 'Letter 12 of 2026' };
    const ok = parseTargetForm({ ...base, value: '1,200' }, { unit: 'count', years, places });
    expect(ok.ok && ok.data).toMatchObject({ value: 1200, geoUnitId: M1, financialYear: '2026-27', quarter: null, id: null });
    const whole = parseTargetForm({ ...base, value: '1.5' }, { unit: 'count', years, places });
    expect(!whole.ok && whole.fields.value).toBe('schemes.validation.whole');
    const crore = parseTargetForm({ ...base, value: '12.5' }, { unit: 'inr_crore', years, places });
    expect(crore.ok).toBe(true);
    const pct = parseTargetForm({ ...base, value: '101' }, { unit: 'percent', years, places });
    expect(!pct.ok && pct.fields.value).toBe('schemes.validation.percent');
    const empty = parseTargetForm({ ...base, value: '', sourceNoteEn: '' }, { unit: 'count', years, places });
    expect(!empty.ok && empty.fields).toEqual({ value: 'schemes.validation.required', sourceNoteEn: 'schemes.validation.required' });
    const badPlace = parseTargetForm({ ...base, place: M2, value: '5' }, { unit: 'count', years, places });
    expect(badPlace.ok).toBe(false);
  });
  it('validates a change (id + row version, no period)', () => {
    const ok = parseTargetForm({ district: 'test-district', id: ID, rowVersion: '3', value: '7', sourceNoteEn: 'Revised' }, { unit: 'count', years, places });
    expect(ok.ok && ok.data).toMatchObject({ id: ID, rowVersion: 3, code: null, financialYear: null });
    const noVersion = parseTargetForm({ district: 'test-district', id: ID, value: '7', sourceNoteEn: 'Revised' }, { unit: 'count', years, places });
    expect(noVersion.ok).toBe(false);
  });
  it('requires a reason to enable or disable', () => {
    expect(parseDistrictSetting({ district: 'test-district', code: 'test.scheme', status: 'enabled', noteEn: 'Letter' }).ok).toBe(true);
    const r = parseDistrictSetting({ district: 'test-district', code: 'test.scheme', status: 'maybe' });
    expect(!r.ok && r.fields).toMatchObject({ status: 'schemes.validation.required', noteEn: 'schemes.validation.required' });
  });
  it('validates the state catalogue: permanent code, category for new rows, a source for any fact', () => {
    const opts = { categories: ['cat.a'], sectors: ['livestock'], measures: ['m.one'], existing: new Set(['cat.old']) };
    const add = parseCatalogueForm({ code: 'cat.new', categoryCode: 'cat.a', nameEn: 'New' }, opts);
    expect(add.ok && add.data).toMatchObject({ code: 'cat.new', rowVersion: null, categoryCode: 'cat.a', nameConfirmed: false });
    const taken = parseCatalogueForm({ code: 'cat.old', categoryCode: 'cat.a', nameEn: 'New' }, opts);
    expect(!taken.ok && taken.fields.code).toBe('schemes.validation.codeTaken');
    const fact = parseCatalogueForm({ code: 'cat.old', rowVersion: '2', nameEn: 'Old', sectorCode: 'livestock' }, opts);
    expect(!fact.ok && fact.fields.factsSourceEn).toBe('schemes.validation.factsSource');
    const edit = parseCatalogueForm({ code: 'cat.old', rowVersion: '2', nameEn: 'Old', sectorCode: 'livestock', factsSourceEn: 'Letter', measureIndicatorCode: 'm.one', nameConfirmed: 'true' }, opts);
    expect(edit.ok && edit.data).toMatchObject({ rowVersion: 2, categoryCode: null, sectorCode: 'livestock', nameConfirmed: true });
    const badMeasure = parseCatalogueForm({ code: 'cat.old', rowVersion: '2', nameEn: 'Old', measureIndicatorCode: 'cbo.x' }, opts);
    expect(badMeasure.ok).toBe(false);
  });
  it('turns database refusals into messages, never SQL text', () => {
    expect(schemeErrorKey('42501', 'targets: you cannot verify a target you set or last changed')).toBe('schemes.errors.ownTarget');
    expect(schemeErrorKey('42501', 'anything')).toBe('schemes.errors.forbidden');
    expect(schemeErrorKey('23505', 'targets: a target for this place and period exists')).toBe('schemes.errors.exists');
    expect(schemeErrorKey('23505', 'schemes: a scheme with this code exists')).toBe('schemes.errors.codeTaken');
    expect(schemeErrorKey('22023', 'targets: enable the scheme for the district first')).toBe('schemes.errors.notEnabled');
    expect(schemeErrorKey('40001')).toBe('schemes.errors.stale');
    expect(schemeErrorKey('XX000')).toBe('schemes.errors.unavailable');
    expect(schemeErrorParam('stale')).toBe('stale');
    expect(schemeErrorParam('<script>')).toBeNull();
  });
});
