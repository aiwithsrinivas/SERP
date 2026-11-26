import { describe, expect, it } from 'vitest';
import {
  CENTRE_STATUSES, CHARGE_UNITS, EQUIPMENT_TYPES, NOT_WORKING_REASONS, chcRpc,
} from '@serp/db/chc';
import { LSC_SERVICES, LSC_STATUSES, PLAN_CATEGORIES, TARGET_UNITS, ifcRpc, quarterEnd, quarterMonths, quarterStart, shiftQuarter } from '@serp/db/ifc';
import { portalRpc } from '@serp/db';
import en from '../../../packages/i18n/messages/en.json';
import te from '../../../packages/i18n/messages/te.json';
import {
  achievementFormSchema, agriErrorKey, agriErrorParam, agriFieldErrors, centreFormSchema, clusterFormSchema, equipmentFormSchema,
  hireFormSchema, lscFormSchema, maintenanceFormSchema, planLineFormSchema, rateFormSchema, safeAgriPath, todayIST,
} from '@/lib/agri-forms';
import { canVerifyRow, matches, percent, quarterParam, rupees, trustTone } from '@/lib/agri-view';

/** CHC and IFC forms (Zod), view rules and vocabulary (pure). The database validates again (pgTAP 150 / 151). */
const D = 'test-district';
const U1 = '11111111-1111-4111-8111-111111111111';
const U2 = '22222222-2222-4222-8222-222222222222';
const day = (offset: number) => new Date(Date.parse(`${todayIST()}T00:00:00Z`) + offset * 86_400_000).toISOString().slice(0, 10);
const get = (o: unknown, path: string) => path.split('.').reduce<unknown>((x, k) => (x as Record<string, unknown> | undefined)?.[k], o);

describe('CHC forms', () => {
  it('a centre needs a name and a place; the village wins over the mandal', () => {
    const bad = centreFormSchema.safeParse({ district: D, nameEn: '', status: 'operational' });
    expect(bad.success).toBe(false);
    if (!bad.success) expect(agriFieldErrors(bad.error)).toMatchObject({ nameEn: 'chc.validation.required', mandalId: 'chc.validation.placeRequired' });
    const ok = centreFormSchema.parse({ district: D, nameEn: ' Centre ', mandalId: U1, villageId: U2, status: 'operational', committeeSize: '7' });
    expect(ok).toMatchObject({ nameEn: 'Centre', geoUnitId: U2, committeeSize: 7, managedByKind: null });
    expect(centreFormSchema.parse({ district: D, nameEn: 'C', mandalId: U1, villageId: '', status: 'proposed' }).geoUnitId).toBe(U1);
  });
  it('opening dates cannot be in the future', () => {
    const r = centreFormSchema.safeParse({ district: D, nameEn: 'C', mandalId: U1, status: 'operational', openedOn: day(2) });
    expect(r.success).toBe(false);
  });
  it('equipment not working needs a reason; working drops it', () => {
    const r = equipmentFormSchema.safeParse({ district: D, centreId: U1, equipmentType: 'tractor', label: 'T1', working: 'no' });
    expect(r.success).toBe(false);
    if (!r.success) expect(agriFieldErrors(r.error).notWorkingReason).toBe('chc.validation.reasonRequired');
    const ok = equipmentFormSchema.parse({
      district: D, centreId: U1, equipmentType: 'tractor', label: 'T1', working: 'yes', notWorkingReason: 'repair_pending',
      notWorkingNote: 'x', purchaseValue: '6,50,000',
    });
    expect(ok).toMatchObject({ working: true, notWorkingReason: null, notWorkingNote: null, purchaseValue: 650000 });
  });
  it('money accepts Indian grouping and at most two decimals', () => {
    const base = { district: D, centreId: U1, equipmentType: 'tractor', chargeUnit: 'hour', effectiveFrom: day(-1) };
    expect(rateFormSchema.parse({ ...base, rate: '1,250.50' }).rate).toBe(1250.5);
    expect(rateFormSchema.safeParse({ ...base, rate: '12.345' }).success).toBe(false);
    expect(rateFormSchema.safeParse({ ...base, rate: '0' }).success).toBe(false);
    expect(rateFormSchema.safeParse({ ...base, rate: 'abc' }).success).toBe(false);
    expect(rateFormSchema.safeParse({ ...base, rate: '900', effectiveTo: day(-5) }).success).toBe(false);
  });
  it('a hire needs a date not in the future, a quantity and the amount received; the village is the hirer village', () => {
    const base = { district: D, centreId: U1, equipmentId: U2, chargeUnit: 'hour', status: 'completed', quantity: '2.5', amountReceived: '2000' };
    expect(hireFormSchema.safeParse({ ...base, hireDate: day(1) }).success).toBe(false);
    expect(hireFormSchema.safeParse({ ...base, hireDate: day(0), amountReceived: '' }).success).toBe(false);
    const ok = hireFormSchema.parse({ ...base, hireDate: day(0), villageId: U1, charges: '' });
    expect(ok).toMatchObject({ quantity: 2.5, charges: null, rate: null, amountReceived: 2000, requesterVillageId: U1 });
  });
  it('maintenance cannot end before it starts', () => {
    const base = { district: D, centreId: U1, equipmentId: U2, kind: 'repair', description: 'Clutch' };
    expect(maintenanceFormSchema.safeParse({ ...base, startedOn: day(-2), completedOn: day(-5) }).success).toBe(false);
    expect(maintenanceFormSchema.parse({ ...base, startedOn: day(-5), completedOn: day(-2), downtimeDays: '2.5' }).downtimeDays).toBe(2.5);
  });
});

describe('IFC forms', () => {
  it('a covered-households count needs its date and source', () => {
    const base = { district: D, clusterCode: 'IFC-01', nameEn: 'Cluster', phase: 'I', geoUnitId: U1 };
    const r = clusterFormSchema.safeParse({ ...base, coveredHouseholds: '120' });
    expect(r.success).toBe(false);
    if (!r.success) expect(agriFieldErrors(r.error)).toMatchObject({ coveredAsOf: 'chc.validation.coveredDate', coveredSource: 'chc.validation.coveredSource' });
    expect(clusterFormSchema.parse({ ...base, coveredHouseholds: '120', coveredAsOf: day(-1), coveredSource: 'Register' }).coveredHouseholds).toBe(120);
    expect(clusterFormSchema.safeParse({ ...base, clusterCode: 'IFC 01' }).success).toBe(false);
    expect(clusterFormSchema.safeParse({ ...base, targetHouseholds: '12.5' }).success).toBe(false);
  });
  it('a plan line month is stored as its first day', () => {
    const ok = planLineFormSchema.parse({ district: D, clusterId: U1, activityEn: 'Kitchen gardens', category: 'agri', periodMonth: '2026-11', targetValue: '40', targetUnit: 'households' });
    expect(ok.periodMonth).toBe('2026-11-01');
    expect(planLineFormSchema.safeParse({ district: D, clusterId: U1, activityEn: 'x', category: 'agri', periodMonth: '2026-13', targetValue: '1', targetUnit: 'households' }).success).toBe(false);
  });
  it('an achievement needs a source, a positive value and a date not in the future', () => {
    const base = { district: D, planLineId: U1, achievedOn: day(0), value: '5', sourceNote: 'CRP report' };
    expect(achievementFormSchema.safeParse(base).success).toBe(true);
    expect(achievementFormSchema.safeParse({ ...base, sourceNote: ' ' }).success).toBe(false);
    expect(achievementFormSchema.safeParse({ ...base, value: '0' }).success).toBe(false);
    expect(achievementFormSchema.safeParse({ ...base, achievedOn: day(1) }).success).toBe(false);
  });
  it('LSC services are known keys; operational needs the opening date', () => {
    const base = { district: D, clusterId: U1, nameEn: 'LSC', status: 'premises_identified' };
    expect(lscFormSchema.parse({ ...base, services: 'inputs,advisory,inputs' }).services).toEqual(['advisory', 'inputs']);
    expect(lscFormSchema.safeParse({ ...base, services: 'inputs,unknown' }).success).toBe(false);
    expect(lscFormSchema.safeParse({ ...base, status: 'operational' }).success).toBe(false);
    expect(lscFormSchema.parse({ ...base, mandalId: U1, villageId: U2 }).locationUnitId).toBe(U2);
  });
});

describe('errors, paths and view rules', () => {
  it('database refusals become message keys, never SQL text', () => {
    expect(agriErrorKey('42501', 'trust: you cannot verify an entry you entered or last changed')).toBe('chc.errors.own_entry');
    expect(agriErrorKey('42501', 'new row violates row-level security policy')).toBe('chc.errors.forbidden');
    expect(agriErrorKey('22023', 'trust: only a reported entry can be verified')).toBe('chc.errors.already_verified');
    expect(agriErrorKey('22023', 'ifc: the plan line has achievements; remove them first')).toBe('chc.errors.in_use');
    expect(agriErrorKey('22023', 'chc: the rate period overlaps another rate')).toBe('chc.errors.rate_overlap');
    expect(agriErrorKey('40001')).toBe('chc.errors.stale');
    expect(agriErrorKey('23505')).toBe('chc.errors.duplicate');
    expect(agriErrorKey('P0002')).toBe('chc.errors.not_found');
    expect(agriErrorKey('XX000')).toBe('chc.errors.unavailable');
    expect(agriErrorParam('own_entry')).toBe('chc.errors.own_entry');
    expect(agriErrorParam('<script>')).toBeNull();
  });
  it('returns only to paths inside the same district section', () => {
    expect(safeAgriPath(D, 'chc', `/d/${D}/chc/centres/${U1}/hires`)).toBe(`/d/${D}/chc/centres/${U1}/hires`);
    expect(safeAgriPath(D, 'chc', 'https://evil.example/')).toBe(`/d/${D}/chc`);
    expect(safeAgriPath(D, 'chc', `/d/other/chc/centres`)).toBe(`/d/${D}/chc`);
    expect(safeAgriPath(D, 'ifc', `/d/${D}/chc/centres`)).toBe(`/d/${D}/ifc`);
  });
  it('Verify is offered only with the permission, on reported rows someone else changed last', () => {
    const p = new Set(['chc.centre.verify']);
    expect(canVerifyRow(p, 'chc.centre.verify', { trust_level: 'reported', last_changed_by_me: false })).toBe(true);
    expect(canVerifyRow(p, 'chc.centre.verify', { trust_level: 'reported', last_changed_by_me: true })).toBe(false);
    expect(canVerifyRow(p, 'chc.centre.verify', { trust_level: 'verified', last_changed_by_me: false })).toBe(false);
    expect(canVerifyRow(new Set(), 'chc.centre.verify', { trust_level: 'reported', last_changed_by_me: false })).toBe(false);
    expect(trustTone('verified')).toBe('ok');
    expect(trustTone('reported')).toBe('warn');
  });
  it('rupees use Indian grouping; percentages and search', () => {
    expect(rupees('en', 1234567)).toBe('₹12,34,567');
    expect(rupees('en', 2250.5)).toBe('₹2,250.50');
    expect(rupees('en', null)).toBe('—');
    expect(percent('en', 0.875)).toBe('88%');
    expect(percent('en', null)).toBe('—');
    expect(matches('trac', 'Tractor one', null)).toBe(true);
    expect(matches('', null)).toBe(true);
    expect(quarterParam('2026-10-01')).toBe('2026-10-01');
    expect(quarterParam('2026-11-01')).toBeNull();
  });
  it('quarters follow the financial year (Apr–Jun, Jul–Sep, Oct–Dec, Jan–Mar)', () => {
    expect(quarterStart('2026-11-26')).toBe('2026-10-01');
    expect(quarterStart('2027-02-10')).toBe('2027-01-01');
    expect(quarterMonths('2026-10-01')).toEqual(['2026-10-01', '2026-11-01', '2026-12-01']);
    expect(quarterEnd('2026-10-01')).toBe('2026-12-31');
    expect(quarterEnd('2027-01-01')).toBe('2027-03-31');
    expect(shiftQuarter('2026-10-01', 1)).toBe('2027-01-01');
    expect(shiftQuarter('2027-01-01', -1)).toBe('2026-10-01');
  });
});

describe('vocabulary and catalogue', () => {
  it('every vocabulary key has a te and en label', () => {
    const paths = [
      ...CENTRE_STATUSES.map((v) => `chc.vocab.status.${v}`), ...EQUIPMENT_TYPES.map((v) => `chc.vocab.equipmentType.${v}`),
      ...NOT_WORKING_REASONS.map((v) => `chc.vocab.reason.${v}`), ...CHARGE_UNITS.map((v) => `chc.vocab.unit.${v}`),
      ...CHARGE_UNITS.map((v) => `chc.vocab.qty.${v}`), ...PLAN_CATEGORIES.map((v) => `ifc.vocab.category.${v}`),
      ...TARGET_UNITS.map((v) => `ifc.vocab.unit.${v}`), ...LSC_STATUSES.map((v) => `ifc.vocab.lscStatus.${v}`),
      ...LSC_SERVICES.map((v) => `ifc.vocab.service.${v}`),
    ];
    for (const path of paths) {
      expect(typeof get(en, path), path).toBe('string');
      expect(get(te, path), path).toMatch(/[ఀ-౿]/);
    }
  });
  it('the CHC and IFC functions are in the portal RPC catalogue, none service-only', () => {
    for (const [name, spec] of Object.entries({ ...chcRpc, ...ifcRpc })) {
      expect(Object.hasOwn(portalRpc, name), name).toBe(true);
      expect(spec.service, name).toBe(false);
      expect(spec.args[0], name).toBe('p_district_code');
    }
    expect(Object.keys(chcRpc)).toHaveLength(14);
    expect(Object.keys(ifcRpc)).toHaveLength(16);
  });
  it('no catalogue argument asks for a phone, Aadhaar or bank number', () => {
    const args = Object.values({ ...chcRpc, ...ifcRpc }).flatMap((s) => [...s.args]);
    expect(args.filter((a) => /phone|mobile|aadhaar|aadhar|bank|account/.test(a))).toEqual([]);
  });
});
