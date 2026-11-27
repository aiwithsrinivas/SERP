import type { PublicProductCategory } from '@serp/db';
import type { ArtName } from '@/components/art';
import { iconData, type IconName } from '@/art/icons.generated';

/**
 * How a configured product category is drawn on the public site (DATABASE_DESIGN §10.3): icon and card tone come from
 * configuration (core.settings public_site.product_categories) and are checked against the approved design kit; anything
 * unknown falls back to the default look. Pure: unit-tested in test/products.test.ts.
 */
export const PRODUCT_TONES = ['leaf', 'mango', 'plum', 'river', 'terra'] as const;
/** The market-stall drawing of the kit marks every product until an approved photo is published (never a stock image). */
const PRODUCT_ART: ArtName = 'st6';

export function productLook(c: Pick<PublicProductCategory, 'icon' | 'tone'> | undefined): { icon: IconName; tone: string; art: ArtName } {
  const icon = c?.icon && Object.hasOwn(iconData, c.icon) ? (c.icon as IconName) : 'store';
  const tone = c?.tone && (PRODUCT_TONES as readonly string[]).includes(c.tone) ? (c.tone as (typeof PRODUCT_TONES)[number]) : 'mango';
  return { icon, tone, art: PRODUCT_ART };
}

/** Products grouped in configuration order; products of a category no longer configured go to "other". */
export function groupProducts<T extends { category: string }>(categories: readonly { key: string }[], products: readonly T[]) {
  const configured = categories.filter((k) => products.some((p) => p.category === k.key))
    .map((k) => ({ key: k.key, items: products.filter((p) => p.category === k.key) }));
  const other = products.filter((p) => !categories.some((k) => k.key === p.category));
  return { configured, other };
}
