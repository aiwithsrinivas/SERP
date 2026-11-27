import { describe, expect, it } from 'vitest';
import {
  BUYER_TYPES, ENQUIRY_CHANNELS, ENQUIRY_STAGES, LOT_KINDS, LOT_STAGES, QTY_PERIODS, REVEAL_LEVELS, canChangeMatches, marketRpc, nextStages,
} from '@serp/db/market';
import { portalRpc, publicSiteRpc } from '@serp/db';
import en from '../../../packages/i18n/messages/en.json';
import te from '../../../packages/i18n/messages/te.json';
import siteEn from '../../../packages/i18n/messages/site.en.json';
import siteTe from '../../../packages/i18n/messages/site.te.json';
import {
  buyerFormSchema, commodityFormSchema, enquiryFormSchema, lotFormSchema, lotStepSchema, marketDoneParam, marketErrorKey, marketErrorParam,
  marketFieldErrors, marketFormObject, matchFormSchema, safeMarketPath, stageStepSchema,
} from '@/lib/market-forms';
import { todayIST } from '@/lib/website-forms';
import {
  canCheckLot, canEditLot, canPublishLot, lotState, monthNames, MKT_PERMISSIONS, quantityParts, stageTone, tonnes,
} from '@/lib/market-view';

/** Buyer-hub forms (Zod), view rules and vocabulary (pure). The database validates again (pgTAP 200-203). */
const D = 'test-district';
const U1 = '11111111-1111-4111-8111-111111111111';
const U2 = '22222222-2222-4222-8222-222222222222';
const get = (o: unknown, path: string) => path.split('.').reduce<unknown>((x, k) => (x as Record<string, unknown> | undefined)?.[k], o);
const keys = (o: unknown, pre = ''): string[] => Object.entries(o as Record<string, unknown>)
  .flatMap(([k, v]) => (typeof v === 'object' && v !== null ? keys(v, `${pre}${k}.`) : [`${pre}${k}`]));

const lot = (over: Record<string, unknown> = {}) => ({
  district: D, kind: 'produce', commodityId: U1, mandalId: U2, stage: 'expected', qtyLow: '40', qtyHigh: '60', months: ['11', '10', '10'],
  seasonYear: '2026', certifications: 'Organic (PGS-India)\n\n  Organic (PGS-India) ', ...over,
});

describe('lot form: the quantity rule (ADR-19)', () => {
  it('an expected harvest is a range; exact tonnes are dropped', () => {
    const r = lotFormSchema.parse(lot({ qty: '12' }));
    expect([r.stage, r.qtyLow, r.qtyHigh, r.qty]).toEqual(['expected', 40, 60, null]);
    expect(r.months).toEqual([10, 11]);
    expect(r.certifications).toEqual(['Organic (PGS-India)']);
    expect(r.geoUnitId).toBe(U2);
  });
  it('stock in hand is the exact tonnes; a range is dropped', () => {
    const r = lotFormSchema.parse(lot({ stage: 'stock', qty: '1,250.5' }));
    expect([r.qtyLow, r.qtyHigh, r.qty]).toEqual([null, null, 1250.5]);
  });
  it('a service has a capacity and no stage or tonnes', () => {
    const r = lotFormSchema.parse(lot({ kind: 'service', capacityText: '8 hours a day' }));
    expect([r.stage, r.qtyLow, r.qtyHigh, r.qty, r.capacityText]).toEqual([null, null, null, null, '8 hours a day']);
  });
  it('refuses a missing or reversed range, missing stock tonnes, a service without capacity', () => {
    const fields = (v: Record<string, unknown>) => {
      const r = lotFormSchema.safeParse(lot(v));
      return r.success ? {} : marketFieldErrors(r.error);
    };
    expect(fields({ qtyHigh: '' }).qtyHigh).toBe('market.validation.rangeRequired');
    expect(fields({ qtyLow: '70' }).qtyHigh).toBe('market.validation.rangeOrder');
    expect(fields({ stage: 'stock' }).qty).toBe('market.validation.stockRequired');
    expect(fields({ kind: 'service' }).capacityText).toBe('market.validation.capacityRequired');
    expect(fields({ qtyLow: '0' }).qtyLow).toBe('market.validation.positive');
    expect(fields({ qtyLow: '1.234' }).qtyLow).toBe('market.validation.tonnes');
    expect(fields({ months: [] }).months).toBe('market.validation.months');
    expect(fields({ months: ['13'] }).months).toBe('market.validation.invalid');
    expect(fields({ mandalId: '' }).mandalId).toBe('market.validation.placeRequired');
    expect(fields({ seasonYear: '1999' }).seasonYear).toBe('market.validation.year');
    expect(fields({ linkPage: 'Not a key' }).linkPage).toBe('market.validation.pageKey');
    expect(fields({ certifications: Array.from({ length: 11 }, (_, i) => `C${i}`).join('\n') }).certifications).toBe('market.validation.certifications');
  });
  it('months come from a checkbox group (every value kept)', () => {
    const fd = new FormData();
    fd.append('months', '3');
    fd.append('months', '4');
    fd.append('kind', 'produce');
    fd.append('kind', 'service');
    expect(marketFormObject(fd, ['months'])).toEqual({ months: ['3', '4'], kind: 'produce' });
  });
});

describe('steps, enquiries, buyers, commodities', () => {
  it('withdrawing needs a reason; checking does not', () => {
    expect(lotStepSchema.safeParse({ district: D, id: U1, step: 'withdraw' }).success).toBe(false);
    expect(lotStepSchema.safeParse({ district: D, id: U1, step: 'withdraw', note: 'Sold out' }).success).toBe(true);
    expect(lotStepSchema.safeParse({ district: D, id: U1, step: 'check' }).success).toBe(true);
    expect(stageStepSchema.safeParse({ district: D, id: U1, stage: 'closed' }).success).toBe(false);
    expect(stageStepSchema.safeParse({ district: D, id: U1, stage: 'sample' }).success).toBe(true);
  });
  it('a new enquiry needs a contact and the consent; a change does not retype them', () => {
    const base = { district: D, organisation: 'Coastal Foods', buyerType: 'trader', channel: 'phone', receivedOn: todayIST(), commodityId: U1 };
    const r = enquiryFormSchema.safeParse(base);
    expect(r.success ? {} : marketFieldErrors(r.error)).toEqual({ contactPhone: 'market.validation.contactRequired', consent: 'market.validation.consentRequired' });
    expect(enquiryFormSchema.parse({ ...base, contactEmail: 'Buy@Example.COM', consent: 'on' }).contactEmail).toBe('buy@example.com');
    expect(enquiryFormSchema.safeParse({ ...base, id: U2 }).success).toBe(true);
    expect(enquiryFormSchema.safeParse({ ...base, commodityId: '', consent: 'on', contactPhone: '9848012345' }).success).toBe(false);
    const future = new Date(Date.parse(`${todayIST()}T00:00:00Z`) + 2 * 86_400_000).toISOString().slice(0, 10);
    expect(enquiryFormSchema.safeParse({ ...base, receivedOn: future, consent: 'on', contactPhone: '9848012345' }).success).toBe(false);
    expect(enquiryFormSchema.safeParse({ ...base, consent: 'on', contactPhone: '12' }).success).toBe(false);
  });
  it('buyers: https website, valid contact; commodities: code and kind on creation only', () => {
    expect(buyerFormSchema.safeParse({ district: D, name: 'A', buyerType: 'processor', website: 'http://x.example' }).success).toBe(false);
    expect(buyerFormSchema.parse({ district: D, name: 'A', buyerType: 'processor', website: 'https://x.example' }).website).toBe('https://x.example');
    expect(commodityFormSchema.safeParse({ district: D, nameEn: 'Rice', code: 'Rice', kind: 'produce' }).success).toBe(false);
    expect(commodityFormSchema.safeParse({ district: D, nameEn: 'Rice', code: 'rice', kind: 'produce' }).success).toBe(true);
    expect(commodityFormSchema.safeParse({ district: D, id: U1, nameEn: 'Rice' }).success).toBe(true);
    expect(matchFormSchema.safeParse({ district: D, enquiryId: U1, institutionId: '' }).success).toBe(false);
  });
});

describe('database refusals and return paths', () => {
  it('maps SQLSTATE and message to a key, never the raw text', () => {
    expect(marketErrorKey('42501', 'mkt: you cannot check a lot you entered or last changed')).toBe('market.errors.own_entry');
    expect(marketErrorKey('42501', 'mkt: the person who checked a lot cannot also publish it')).toBe('market.errors.own_check');
    expect(marketErrorKey('22023', 'mkt: withdraw a published lot before changing it')).toBe('market.errors.published');
    expect(marketErrorKey('22023', 'mkt: a lot must be checked before it is published')).toBe('market.errors.unchecked');
    expect(marketErrorKey('22023', 'mkt: call the buyer back and record the check before matching')).toBe('market.errors.buyer_unchecked');
    expect(marketErrorKey('22023', 'mkt: an enquiry needs at least one matched producer before the introduction')).toBe('market.errors.no_match');
    expect(marketErrorKey('23514', 'institution link: this institution type cannot be linked as mkt_producer')).toBe('market.errors.link');
    expect(marketErrorKey('XX000')).toBe('market.errors.unavailable');
    expect(marketErrorParam('own_check')).toBe('market.errors.own_check');
    expect(marketErrorParam('<script>')).toBeNull();
    expect(marketDoneParam('publish')).toBe('market.done.publish');
    expect(marketDoneParam('nope')).toBeNull();
  });
  it('returns only inside the district\'s market section', () => {
    expect(safeMarketPath(D, `/d/${D}/market/lots/${U1}/producers`)).toBe(`/d/${D}/market/lots/${U1}/producers`);
    expect(safeMarketPath(D, '/d/other/market/lots')).toBe(`/d/${D}/market`);
    expect(safeMarketPath(D, 'https://evil.example')).toBe(`/d/${D}/market`);
  });
});

describe('view rules (permission codes, never role names)', () => {
  const all = new Set(Object.values(MKT_PERMISSIONS));
  const draft = { status: 'draft' as const, verified_at: null, last_changed_by_me: false, checked_by_me: false };
  it('check: an unchecked draft someone else changed last', () => {
    expect(canCheckLot(all, draft)).toBe(true);
    expect(canCheckLot(all, { ...draft, last_changed_by_me: true })).toBe(false);
    expect(canCheckLot(new Set([MKT_PERMISSIONS.lotRead]), draft)).toBe(false);
    expect(canCheckLot(all, { ...draft, verified_at: '2026-11-01T00:00:00Z' })).toBe(false);
  });
  it('publish: checked, not by me, not already published; edit: never while published', () => {
    const checked = { ...draft, verified_at: '2026-11-01T00:00:00Z' };
    expect(canPublishLot(all, draft)).toBe(false);
    expect(canPublishLot(all, checked)).toBe(true);
    expect(canPublishLot(all, { ...checked, checked_by_me: true })).toBe(false);
    expect(canPublishLot(all, { ...checked, status: 'published' })).toBe(false);
    expect(canPublishLot(all, { ...checked, status: 'withdrawn' })).toBe(true);
    expect(canEditLot(all, { status: 'published' })).toBe(false);
    expect(canEditLot(all, { status: 'withdrawn' })).toBe(true);
    expect(lotState('draft', true)).toBe('checked');
    expect(lotState('draft', false)).toBe('to_check');
  });
  it('quantity as buyers read it; months in calendar order', () => {
    expect(quantityParts('en', { kind: 'produce', stage: 'expected', qty_low_t: 40, qty_high_t: 1250, qty_t: null, capacity_text: null }))
      .toEqual({ kind: 'range', low: '40', high: '1,250' });
    expect(quantityParts('en', { kind: 'produce', stage: 'stock', qty_low_t: null, qty_high_t: null, qty_t: 12.5, capacity_text: null }))
      .toEqual({ kind: 'exact', qty: '12.5' });
    expect(quantityParts('en', { kind: 'service', stage: null, qty_low_t: null, qty_high_t: null, qty_t: null, capacity_text: '8 h/day' }))
      .toEqual({ kind: 'capacity', text: '8 h/day' });
    expect(tonnes('en', null)).toBe('—');
    expect(monthNames('en', [12, 1])).toEqual(['Jan', 'Dec']);
  });
  it('the stage pipeline mirrors the database guard', () => {
    expect(nextStages('introduced')).toEqual(['sample', 'order', 'closed']);
    expect(nextStages('order')).toEqual(['delivered', 'closed']);
    expect(nextStages('delivered')).toEqual([]);
    expect(canChangeMatches('matched')).toBe(true);
    expect(canChangeMatches('introduced')).toBe(false);
    expect(stageTone('closed')).toBe('bad');
  });
});

describe('catalogue and vocabulary', () => {
  it('every market function is in the portal RPC catalogue, none service-only, district first (except the platform register)', () => {
    for (const [name, spec] of Object.entries(marketRpc)) {
      expect(Object.hasOwn(portalRpc, name), name).toBe(true);
      expect(spec.service, name).toBe(false);
      if (!['mkt_commodities', 'mkt_save_commodity'].includes(name)) expect(spec.args[0], name).toBe('p_district_code');
    }
    expect(Object.keys(marketRpc)).toHaveLength(23);
    expect(Object.hasOwn(publicSiteRpc, 'buyer_lots')).toBe(true);
    expect(Object.hasOwn(publicSiteRpc, 'buyer_lot')).toBe(true);
  });
  it('the public site has no enquiry function (CLAUDE.md principle 10)', () => {
    expect(Object.keys(publicSiteRpc).filter((n) => /enquir|submit/.test(n))).toEqual([]);
  });
  it('no catalogue argument asks for Aadhaar, bank or personal identity numbers', () => {
    const args = Object.values(marketRpc).flatMap((s) => [...s.args]);
    expect(args.filter((a) => /aadhaar|aadhar|bank|account|pan_/.test(a))).toEqual([]);
  });
  it('every vocabulary key has a te and en label', () => {
    const paths = [
      ...LOT_KINDS.map((v) => `market.vocab.kind.${v}`), ...LOT_STAGES.map((v) => `market.vocab.stage.${v}`),
      ...ENQUIRY_STAGES.map((v) => `market.vocab.stage.${v}`), ...QTY_PERIODS.map((v) => `market.vocab.qtyPer.${v}`),
      ...BUYER_TYPES.map((v) => `market.vocab.buyerType.${v}`), ...ENQUIRY_CHANNELS.map((v) => `market.vocab.channel.${v}`),
      ...REVEAL_LEVELS.map((v) => `market.vocab.reveal.${v}`),
    ];
    for (const path of paths) {
      expect(typeof get(en, path), path).toBe('string');
      expect(get(te, path), path).toMatch(/[ఀ-౿]/);
    }
  });
  it('the market namespace and the new site keys exist in both languages', () => {
    expect(keys(en.market).sort()).toEqual(keys(te.market).sort());
    expect(keys(siteEn.site.buyers).sort()).toEqual(keys(siteTe.site.buyers).sort());
  });
});
