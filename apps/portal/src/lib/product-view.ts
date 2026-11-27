import type { ProductCategory, ProductItem } from '@serp/db/products';
import { pickText } from './website-view';

/**
 * Presentation rules of the Website Manager "Products" section (pure, unit-tested in test/product-view.test.ts). Category
 * labels come from configuration (public_site.product_categories); a key no longer in the list is shown as itself.
 */
export function categoryLabel(locale: string, categories: readonly ProductCategory[], key: string): string {
  const c = categories.find((x) => x.key === key);
  return c ? pickText(locale, c.name_en, c.name_te) || key : key;
}

/** Price in rupees as the group listed it, or null (the screens then say "Price on request from the DRDA"). */
export function formatPrice(locale: string, price: number | null): string | null {
  if (price === null) return null;
  return new Intl.NumberFormat(locale === 'te' ? 'te-IN' : 'en-IN', {
    style: 'currency', currency: 'INR', maximumFractionDigits: Number.isInteger(price) ? 0 : 2, minimumFractionDigits: Number.isInteger(price) ? 0 : 2,
  }).format(price);
}

/** Groups in configuration order, then any category key no longer configured (so no product is hidden). */
export function productGroups(categories: readonly ProductCategory[], items: readonly Pick<ProductItem, 'category'>[]): string[] {
  const used = new Set(items.map((i) => i.category));
  const configured = [...categories].sort((a, b) => a.seq - b.seq).map((c) => c.key).filter((k) => used.has(k));
  const other = [...used].filter((k) => !categories.some((c) => c.key === k)).sort();
  return [...configured, ...other];
}

/** What still stops a product from being sent for review (the database checks the same). */
export function missingForReview(p: Pick<ProductItem, 'producer_type' | 'producer_consent_recorded_at'>): ('producer' | 'consent')[] {
  const out: ('producer' | 'consent')[] = [];
  if (!p.producer_type) out.push('producer');
  if (!p.producer_consent_recorded_at) out.push('consent');
  return out;
}

/** The IST calendar date of a stored timestamp (the consent date field). */
export function istDate(iso: string | null): string | null {
  if (!iso) return null;
  return new Date(Date.parse(iso) + 5.5 * 3_600_000).toISOString().slice(0, 10);
}
