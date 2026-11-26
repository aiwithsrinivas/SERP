import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import {
  COMPLETENESS_RULES, COMPLIANCE_STATUSES, INSTITUTION_STATUSES, LEGAL_FORMS, MEETING_FREQUENCIES, REGISTRATION_TYPE_LABELS, instTypeSchema,
  type InstRecord, type InstType,
} from '@serp/db';
import en from '../../../packages/i18n/messages/en.json';
import te from '../../../packages/i18n/messages/te.json';
import {
  errorParam, institutionErrorKey, institutionFormSchema, listFilters, recordPath, recordTab, registrationFormSchema, todayIST,
} from '@/lib/institutions-forms';
import { averageCompleteness, completenessTone, federationChain, placeLevels, unmetRules, verifyOptions } from '@/lib/institutions-view';

/** Institution Registry forms, filters and presentation rules (the database validates again). */
const district = 'some-district';
const uuid = (n: number) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const fields = (o: Record<string, string>) => ({ district, type: 'shg', nameEn: 'A group', status: 'active', ...o });
const lookup = (catalogue: unknown, key: string) => key.split('.').reduce<unknown>((o, k) => (o as Record<string, unknown> | undefined)?.[k], catalogue);

/** The seeded type configuration, read from the migration (so the tests follow configuration, not a copy). */
function seededTypes(): InstType[] {
  const sql = readFileSync(resolve(__dirname, '..', '..', '..', 'supabase', 'migrations', '20261127100100_inst_registry.sql'), 'utf8');
  const block = sql.slice(sql.indexOf('insert into inst.institution_types'), sql.indexOf('on conflict (code) do nothing'));
  const sep = String.raw`,\s*`;
  const str = String.raw`'([^']*)'`;
  const arr = String.raw`'\{([^}]*)\}'`;
  const pattern = new RegExp([String.raw`\('([a-z]+)'`, str, str, str, str, str, 'null', String.raw`(\d+)`, arr,
    String.raw`'(\[[^']*\])'`, arr, String.raw`(null|'[a-z]+')`, arr, `${arr}\\)`].join(sep), 'g');
  const rows = [...block.matchAll(pattern)].map((m) => [m[0], m[1], m[2], m[4], m[6], m[7], m[8], m[9], m[10], m[11], m[12], m[13]]);
  return rows.map((m) => instTypeSchema.parse({
    code: m[1], name_en: m[2], name_te: null, plural_en: m[3], plural_te: null, short_en: m[4], short_te: null, sort_order: Number(m[5]),
    member_kinds: m[6]!.split(',').filter(Boolean), parent_types: JSON.parse(m[7]!), geo_levels: m[8]!.split(','),
    details_kind: m[9] === 'null' ? null : m[9]!.replace(/'/g, ''), registration_types: m[10]!.split(',').filter(Boolean),
    completeness_rules: m[11]!.split(',').filter(Boolean),
  }));
}

describe('type configuration drives the screens', () => {
  const types = seededTypes();
  it('the seeded configuration is read (seven types)', () => {
    expect(types.map((t) => t.code)).toEqual(['zs', 'ms', 'clf', 'vo', 'shg', 'fpo', 'fpg']);
  });
  it('the federation pyramid follows member_of links from the top; promoted and producer types are listed apart', () => {
    const { chain, others } = federationChain(types);
    expect(chain.map((t) => t.code)).toEqual(['zs', 'ms', 'clf', 'vo', 'shg']);
    expect(others.map((t) => t.code)).toEqual(['fpo', 'fpg']);
  });
  it('place levels a form offers come from geo_levels', () => {
    const by = (c: string) => types.find((t) => t.code === c)!;
    expect(placeLevels(by('zs'))).toEqual(['district']);
    expect(placeLevels(by('ms'))).toEqual(['mandal']);
    expect(placeLevels(by('shg'))).toEqual(['mandal', 'village']);
    expect(placeLevels(by('fpo'))).toEqual(['district', 'mandal', 'village']);
  });
  it('every vocabulary item has a te and en label', () => {
    const keys = [
      ...INSTITUTION_STATUSES.map((s) => `institutions.status.${s}`), ...LEGAL_FORMS.map((s) => `institutions.legalForm.${s}`),
      ...MEETING_FREQUENCIES.map((s) => `institutions.meeting.${s}`), ...COMPLIANCE_STATUSES.map((s) => `institutions.compliance.${s}`),
      ...REGISTRATION_TYPE_LABELS.map((s) => `institutions.registrationTypes.${s}`), ...COMPLETENESS_RULES.map((s) => `institutions.rules.${s}`),
      ...types.flatMap((t) => t.geo_levels).map((l) => `institutions.levels.${l}`),
      ...types.flatMap((t) => t.parent_types.map((p) => `institutions.federation.kind.${p.link_kind}`)),
      ...types.flatMap((t) => t.registration_types).map((r) => `institutions.registrationTypes.${r}`),
      ...types.flatMap((t) => t.completeness_rules).map((r) => `institutions.rules.${r}`),
    ];
    for (const key of keys) {
      expect(typeof lookup(en, key), key).toBe('string');
      expect(typeof lookup(te, key), key).toBe('string');
    }
  });
});

describe('institution form', () => {
  it('a village place wins over its mandal; the whole district needs the district unit', () => {
    const v = institutionFormSchema.parse(fields({ placeLevel: 'mandal', mandalId: uuid(1), villageId: uuid(2) }));
    expect(v.geoUnitId).toBe(uuid(2));
    const m = institutionFormSchema.parse(fields({ placeLevel: 'mandal', mandalId: uuid(1), villageId: '' }));
    expect(m.geoUnitId).toBe(uuid(1));
    const d = institutionFormSchema.parse(fields({ placeLevel: 'district', districtUnitId: uuid(9), mandalId: uuid(1) }));
    expect(d.geoUnitId).toBe(uuid(9));
    const none = institutionFormSchema.safeParse(fields({ placeLevel: 'mandal' }));
    expect(none.success).toBe(false);
  });
  it('requires the English name and a known status; trims and drops empty values', () => {
    expect(institutionFormSchema.safeParse(fields({ nameEn: '  ', mandalId: uuid(1) })).success).toBe(false);
    expect(institutionFormSchema.safeParse(fields({ status: 'closed', mandalId: uuid(1) })).success).toBe(false);
    const ok = institutionFormSchema.parse(fields({ mandalId: uuid(1), nameTe: '  ', officialCode: ' SHG-1 ', parentId: '' }));
    expect(ok.nameTe).toBeNull();
    expect(ok.officialCode).toBe('SHG-1');
    expect(ok.parentId).toBeNull();
    expect(ok.details).toBeNull();
  });
  it('refuses future dates and impossible dates', () => {
    const tomorrow = new Date(Date.now() + 2 * 86_400_000).toISOString().slice(0, 10);
    expect(institutionFormSchema.safeParse(fields({ mandalId: uuid(1), formedOn: tomorrow })).success).toBe(false);
    expect(institutionFormSchema.safeParse(fields({ mandalId: uuid(1), formedOn: '2020-02-30' })).success).toBe(false);
    expect(institutionFormSchema.safeParse(fields({ mandalId: uuid(1), formedOn: todayIST() })).success).toBe(true);
  });
  it('SHG details: counts only, a count needs its as-of date', () => {
    const bad = institutionFormSchema.safeParse(fields({ mandalId: uuid(1), detailsKind: 'shg', membersCount: '12' }));
    expect(bad.success).toBe(false);
    if (!bad.success) expect(bad.error.issues[0]!.message).toBe('institutions.validation.asOfRequired');
    const ok = institutionFormSchema.parse(fields({ mandalId: uuid(1), detailsKind: 'shg', membersCount: '1,2', membersAsOf: '2026-01-01', bankLinked: 'yes' }));
    expect(ok.details).toEqual({ members_count: 12, members_as_of: '2026-01-01', grade: null, meeting_frequency: null, bank_linked: true });
  });
  it('FPO details: women shareholders not above all; commodities split; turnover needs its year', () => {
    const women = institutionFormSchema.safeParse(fields({ type: 'fpo', mandalId: uuid(1), detailsKind: 'fpo', shareholdersCount: '10',
      womenShareholdersCount: '11', shareholdersAsOf: '2026-01-01' }));
    expect(women.success).toBe(false);
    const turnover = institutionFormSchema.safeParse(fields({ type: 'fpo', mandalId: uuid(1), detailsKind: 'fpo', turnover: '1000' }));
    expect(turnover.success).toBe(false);
    const ok = institutionFormSchema.parse(fields({ type: 'fpo', mandalId: uuid(1), detailsKind: 'fpo', commodities: ' millets, , cashew ',
      shareCapital: '6,40,000.50', turnover: '100', turnoverFy: '2025-26', ceoInPlace: 'no' }));
    expect(ok.details).toMatchObject({ commodities: ['millets', 'cashew'], share_capital_inr: 640000.5, ceo_in_place: false, turnover_fy: '2025-26' });
  });
  it('registration form: known compliance status, validity not before registration, remove flag', () => {
    const base = { district, institutionId: uuid(3), registrationType: 'gst', complianceStatus: 'due' };
    expect(registrationFormSchema.parse({ ...base, remove: 'yes', id: uuid(4) }).remove).toBe(true);
    expect(registrationFormSchema.safeParse({ ...base, registeredOn: '2020-01-02', validUntil: '2020-01-01' }).success).toBe(false);
    expect(registrationFormSchema.safeParse({ ...base, complianceStatus: 'fine' }).success).toBe(false);
    expect(registrationFormSchema.safeParse({ ...base, registrationType: 'GST; drop' }).success).toBe(false);
  });
});

describe('lists and records', () => {
  it('keeps only known filter values from the query string', () => {
    expect(listFilters({ q: ' Sri ', mandal: 'x', status: 'active', completeness: 'low', trust: 'verified', page: '3' }))
      .toEqual({ q: 'Sri', mandal: null, status: 'active', completeness: 'low', trust: 'verified', page: 3 });
    expect(listFilters({ status: 'nope', completeness: 'all', trust: 'published', page: '-1' }))
      .toEqual({ q: null, mandal: null, status: null, completeness: null, trust: null, page: 1 });
    expect(listFilters({ mandal: uuid(5) }).mandal).toBe(uuid(5));
  });
  it('record tabs and paths', () => {
    expect(recordTab('registrations')).toBe('registrations');
    expect(recordTab('members')).toBe('overview');
    expect(recordPath(district, uuid(1))).toBe(`/d/${district}/institutions/${uuid(1)}`);
    expect(recordPath(district, uuid(1), 'history')).toBe(`/d/${district}/institutions/${uuid(1)}?tab=history`);
  });
  it('maps database refusals to messages, never SQL text', () => {
    expect(institutionErrorKey('42501', 'institutions: you cannot verify your own change')).toBe('institutions.errors.own_change');
    expect(institutionErrorKey('42501', 'new row violates row-level security policy')).toBe('institutions.errors.forbidden');
    expect(institutionErrorKey('23505', 'duplicate key value violates unique constraint "institutions_code_idx"')).toBe('institutions.errors.duplicate_code');
    expect(institutionErrorKey('23514', 'institutions: links across districts are not allowed')).toBe('institutions.errors.cross_district');
    expect(institutionErrorKey('22023', 'institutions: a Self Help Group is placed at village or mandal level')).toBe('institutions.errors.place');
    expect(institutionErrorKey('40001')).toBe('institutions.errors.stale');
    expect(institutionErrorKey(undefined)).toBe('institutions.errors.unavailable');
    expect(errorParam('own_change')).toBe('institutions.errors.own_change');
    expect(errorParam('anything')).toBeNull();
  });
  it('verify buttons: permission and state; never one\'s own last change', () => {
    const can = { update: false, verify: true };
    expect(verifyOptions({ trust_level: 'reported', own_last_change: false, can })).toEqual({ verify: true, unverify: false, ownChange: false });
    expect(verifyOptions({ trust_level: 'reported', own_last_change: true, can })).toEqual({ verify: false, unverify: false, ownChange: true });
    expect(verifyOptions({ trust_level: 'verified', own_last_change: true, can })).toEqual({ verify: false, unverify: true, ownChange: false });
    expect(verifyOptions({ trust_level: 'reported', own_last_change: false, can: { update: true, verify: false } }).verify).toBe(false);
  });
  it('unmet completeness rules of a record follow its type configuration', () => {
    const shg = seededTypes().find((t) => t.code === 'shg')!;
    const record = {
      name_te: null, official_code: 'SHG-1', formed_on: null, geo: { level: 'mandal' }, parents: [], registrations: 0,
      details: { members_count: 12 }, fpo: null,
    } as unknown as InstRecord;
    expect(unmetRules(shg, record)).toEqual(['name_te', 'formed_on', 'geo_lowest', 'parent']);
  });
  it('averages and tones', () => {
    const overview = { types: [{ total: 1, avg_completeness: 100 }, { total: 3, avg_completeness: 40 }, { total: 0, avg_completeness: null }] };
    expect(averageCompleteness(overview as never)).toBe(55);
    expect(averageCompleteness({ types: [] } as never)).toBeNull();
    expect(completenessTone(100, 70)).toBe('ok');
    expect(completenessTone(69, 70)).toBe('bad');
    expect(completenessTone(80, 70)).toBe('warn');
  });
});
