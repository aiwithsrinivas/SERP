import { describe, expect, it } from 'vitest';
import { publicProductSchema } from '@serp/db';
import settings from '../../../supabase/seed/data/settings.json';
import { groupProducts, productLook } from '@/lib/products';
import { isPageSlug, sitePath } from '@/lib/site-routing';

/** Product catalogue on the public site (DATABASE_DESIGN §10.3): looks from configuration, grouping, routes, contract. */
const seeded = settings.settings.find((s) => s.key === 'public_site.product_categories')!.value as { key: string; icon: string; tone: string }[];

describe('public products', () => {
  it('draws every seeded category with a known icon and tone', () => {
    for (const c of seeded) {
      const look = productLook(c);
      expect(look.icon, c.key).toBe(c.icon);
      expect(look.tone, c.key).toBe(c.tone);
    }
  });
  it('falls back to the default look for unknown configuration', () => {
    expect(productLook({ icon: 'no-such-icon', tone: 'neon' })).toEqual({ icon: 'store', tone: 'mango', art: 'st6' });
    expect(productLook(undefined).icon).toBe('store');
  });
  it('groups in configuration order and keeps products of retired categories', () => {
    const g = groupProducts([{ key: 'a' }, { key: 'b' }, { key: 'c' }], [{ category: 'c' }, { category: 'x' }, { category: 'a' }]);
    expect(g.configured.map((k) => k.key)).toEqual(['a', 'c']);
    expect(g.other).toEqual([{ category: 'x' }]);
  });
  it('serves /products as a page of the district site (never a district code)', () => {
    expect(isPageSlug('products')).toBe(true);
    expect(sitePath({ mode: 'path', code: 'd' }, 'en', 'products/mango-pickle')).toBe('/en/d/products/mango-pickle');
  });
  it('refuses a public row that carries a producer column (strict contract, ADR-19)', () => {
    const row = {
      id: crypto.randomUUID(), slug: 's', category: 'pickles', name_en: 'N', name_te: null, description_en: null, description_te: null, unit_en: null,
      unit_te: null, price_inr: null, min_order_en: null, min_order_te: null, availability_en: null, availability_te: null, producer_type: 'shg',
      note_en: null, note_te: null, image_bucket: null, image_path: null, image_width: null, image_height: null, image_alt_en: null,
      image_alt_te: null, sort_order: 10, published_at: null, updated_at: new Date().toISOString(),
    };
    expect(publicProductSchema.safeParse(row).success).toBe(true);
    expect(publicProductSchema.safeParse({ ...row, producer_institution_id: crypto.randomUUID() }).success).toBe(false);
  });
});
