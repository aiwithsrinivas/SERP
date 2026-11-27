import { describe, expect, it } from 'vitest';
import { productItemSchema, publicProductSchema } from '@serp/db/products';
import en from '../../../packages/i18n/messages/en.json';
import te from '../../../packages/i18n/messages/te.json';
import settings from '../../../supabase/seed/data/settings.json';
import { parsePrice, productErrorKey, productFormSchema, slugFromName } from '@/lib/product-forms';
import { categoryLabel, formatPrice, istDate, missingForReview, productGroups } from '@/lib/product-view';
import { fieldErrors, websiteErrorKey } from '@/lib/website-forms';
import { publicPagePath, websiteTabs } from '@/lib/website-view';

/** Product catalogue (DATABASE_DESIGN §10.3): the portal's form rules and presentation helpers. */
const categories = (settings.settings.find((s) => s.key === 'public_site.product_categories')!.value as { key: string; name_en: string; name_te: string }[])
  .map((c, i) => ({ ...c, icon: null, tone: null, seq: i + 1 }));
const keys = categories.map((c) => c.key);
const base = { district: 'test-district', category: keys[0], nameEn: 'Mango Pickle (Avakaya)' };

describe('product form', () => {
  it('takes nothing that was not entered: no price, unit or minimum order by default', () => {
    const v = productFormSchema(keys).parse(base);
    expect(v).toMatchObject({ price: null, unitEn: null, minOrderEn: null, producerType: null, consentOn: null, intent: false, sortOrder: 100 });
  });
  it('parses a price as the group lists it, only above zero with two decimals at most', () => {
    expect(parsePrice('₹ 1,250.50')).toBe(1250.5);
    expect(parsePrice('')).toBeNull();
    expect(parsePrice('0')).toBe('invalid');
    expect(parsePrice('12.345')).toBe('invalid');
    expect(parsePrice('abc')).toBe('invalid');
  });
  it('needs a unit for a price, a configured category and a valid slug', () => {
    const r = productFormSchema(keys).safeParse({ ...base, price: '180', category: 'not_configured', slug: 'Bad Slug' });
    expect(r.success).toBe(false);
    const errors = fieldErrors(r.error!);
    expect(errors.unitEn).toBe('website.products.validation.unitForPrice');
    expect(errors.category).toBe('website.validation.required');
    expect(errors.slug).toBe('website.validation.slug');
  });
  it('sends for review only with the producer type and the consent date (not in the future)', () => {
    const early = productFormSchema(keys).safeParse({ ...base, intent: 'submit' });
    expect(fieldErrors(early.error!)).toMatchObject({
      producerType: 'website.products.validation.producerRequired', consentOn: 'website.products.validation.consentRequired',
    });
    const future = productFormSchema(keys).safeParse({ ...base, producerType: 'shg', consentOn: '2999-01-01', intent: 'submit' });
    expect(fieldErrors(future.error!).consentOn).toBe('website.validation.future');
    const ok = productFormSchema(keys).parse({ ...base, producerType: 'shg', consentOn: '2026-01-01', intent: 'submit', price: '180', unitEn: '500 g jar' });
    expect(ok).toMatchObject({ intent: true, price: 180, producerType: 'shg' });
  });
  it('keeps the working-translation flag only with a Telugu name', () => {
    expect(productFormSchema(keys).parse({ ...base, teWorking: 'on' }).teWorking).toBe(false);
    expect(productFormSchema(keys).parse({ ...base, teWorking: 'on', nameTe: 'ఆవకాయ' }).teWorking).toBe(true);
  });
  it('makes the slug the database would make', () => {
    expect(slugFromName("Children's Garments")).toBe('childrens-garments');
    expect(slugFromName('Mango Pickle (Avakaya)')).toBe('mango-pickle-avakaya');
    expect(productFormSchema(keys).safeParse({ ...base, nameEn: 'ఆవకాయ' }).success).toBe(false);
  });
  it('maps database refusals to plain messages', () => {
    expect(productErrorKey('22023', 'website: a product needs its producer type and the producer group\'s recorded consent first')).toBe('website.errors.producer');
    expect(websiteErrorKey('22023', 'website: a product needs its producer type')).toBe('website.errors.producer');
    expect(productErrorKey('23505', 'duplicate key value violates unique constraint "products_slug_idx"')).toBe('website.products.errors.slug');
    expect(productErrorKey('42501', 'x')).toBeNull();
  });
});

describe('product presentation', () => {
  it('labels categories from configuration in the interface language, unknown keys as themselves', () => {
    expect(categoryLabel('en', categories, keys[0]!)).toBe(categories[0]!.name_en);
    expect(categoryLabel('te', categories, keys[0]!)).toBe(categories[0]!.name_te);
    expect(categoryLabel('en', categories, 'retired_key')).toBe('retired_key');
  });
  it('groups in configuration order, then categories no longer configured', () => {
    expect(productGroups(categories, [{ category: 'retired_key' }, { category: keys[2]! }, { category: keys[0]! }])).toEqual([keys[0], keys[2], 'retired_key']);
  });
  it('formats a price in rupees, or nothing (the screen says price on request)', () => {
    expect(formatPrice('en', 180)).toBe('₹180');
    expect(formatPrice('en', 1250.5)).toBe('₹1,250.50');
    expect(formatPrice('en', null)).toBeNull();
  });
  it('says what still stops a review', () => {
    expect(missingForReview({ producer_type: null, producer_consent_recorded_at: null })).toEqual(['producer', 'consent']);
    expect(missingForReview({ producer_type: 'shg', producer_consent_recorded_at: '2026-11-01T00:00:00Z' })).toEqual([]);
    expect(istDate('2026-11-30T20:00:00Z')).toBe('2026-12-01');
  });
  it('links the products tab and the public product page', () => {
    const overview = { can: { site_name: false, site_settings: false } } as Parameters<typeof websiteTabs>[1];
    expect(websiteTabs(new Set(), overview)).toContain('products');
    expect(publicPagePath('product', 'product', 'mango-pickle')).toBe('products/mango-pickle');
  });
  it('has every product message in English and Telugu', () => {
    const shape = (o: unknown): string[] => (typeof o === 'object' && o !== null
      ? Object.entries(o).flatMap(([k, v]) => shape(v).map((x) => `${k}.${x}`).concat(typeof v === 'string' ? [k] : [])) : []);
    expect(shape(te.website.products).sort()).toEqual(shape(en.website.products).sort());
  });
  it('the public product contract has no producer link, consent or staff column (ADR-19)', () => {
    const publicKeys = Object.keys(publicProductSchema.shape);
    for (const hidden of ['producer_institution_id', 'producer_name_en', 'producer_official_code', 'producer_consent_recorded_at', 'updated_by_name', 'source_record_id']) {
      expect(publicKeys).not.toContain(hidden);
      expect(Object.keys(productItemSchema.shape)).toContain(hidden);
    }
  });
});
