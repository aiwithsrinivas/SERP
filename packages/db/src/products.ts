import { z } from 'zod';
import { CONTENT_STATUSES } from './website';

/**
 * SHG product catalogue slice 1 (migration 20261130600100_portal_products_rpc.sql; DATABASE_DESIGN §10.3): the
 * portal.product_* catalogue entries (merged into portalRpc), the vocabulary and the Zod result schemas. Client-safe (zod
 * only). Categories are configuration (core.settings public_site.product_categories), never a list in code.
 */
export const productsRpc = {
  product_categories: { returns: 'rows', args: ['p_district_code'], service: false },
  product_counts: { returns: 'rows', args: ['p_district_code'], service: false },
  products: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  product_save: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_slug', 'p_category', 'p_name_en', 'p_name_te', 'p_te_working',
      'p_description_en', 'p_description_te', 'p_unit_en', 'p_unit_te', 'p_price_inr', 'p_min_order_en', 'p_min_order_te',
      'p_availability_en', 'p_availability_te', 'p_producer_type', 'p_producer_institution_id', 'p_consent_recorded_on',
      'p_note_en', 'p_note_te', 'p_sort_order', 'p_submit'],
    service: false,
  },
  product_transition: { returns: 'scalar', args: ['p_district_code', 'p_id', 'p_action', 'p_note'], service: false },
  product_queue: { returns: 'rows', args: ['p_district_code'], service: false },
  product_history: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
} as const;

/** Producer types a product may name publicly (content.products.producer_type; inst.institution_types codes). */
export const PRODUCER_TYPES = ['shg', 'fpo', 'vo'] as const;
export type ProducerType = (typeof PRODUCER_TYPES)[number];

/** Link role of the Institution Registry types that may be a product's producer (inst.institution_types.link_roles). */
export const PRODUCT_PRODUCER_LINK_ROLE = 'product_producer';

const isoDateTime = z.union([z.string(), z.date()]).transform((v) => (typeof v === 'string' ? new Date(v).toISOString() : v.toISOString()));
const opt = <T extends z.ZodType>(t: T) => t.nullable().optional().transform((v) => v ?? null);
const text = opt(z.string());
const uuid = z.string().uuid();
const money = opt(z.union([z.number(), z.string()]).transform((v, ctx) => {
  const n = Number(v);
  if (!Number.isFinite(n)) {
    ctx.addIssue({ code: 'custom', message: 'not a number' });
    return z.NEVER;
  }
  return n;
}));

export const productCategorySchema = z.object({
  key: z.string().regex(/^[a-z][a-z0-9_]{0,39}$/),
  name_en: z.string(),
  name_te: text,
  icon: text,
  tone: text,
  seq: z.coerce.number().int(),
});
export type ProductCategory = z.infer<typeof productCategorySchema>;

export const productCountSchema = z.object({
  item_type: z.literal('product'),
  kind: z.string(),
  status: z.enum(CONTENT_STATUSES),
  n: z.coerce.number().int().nonnegative(),
});

export const productItemSchema = z.object({
  id: uuid,
  slug: z.string(),
  category: z.string(),
  name_en: z.string(),
  name_te: text,
  te_working_translation: z.boolean(),
  description_en: text,
  description_te: text,
  unit_en: text,
  unit_te: text,
  price_inr: money,
  min_order_en: text,
  min_order_te: text,
  availability_en: text,
  availability_te: text,
  producer_type: opt(z.enum(PRODUCER_TYPES)),
  producer_institution_id: opt(uuid),
  producer_name_en: text,
  producer_name_te: text,
  producer_official_code: text,
  producer_consent_recorded_at: opt(isoDateTime),
  note_en: text,
  note_te: text,
  image_media_id: opt(uuid),
  sort_order: z.coerce.number().int(),
  source_system: z.string(),
  source_record_id: text,
  status: z.enum(CONTENT_STATUSES),
  row_version: z.coerce.number().int(),
  created_at: isoDateTime,
  updated_at: isoDateTime,
  updated_by_name: text,
  approved_at: opt(isoDateTime),
  published_at: opt(isoDateTime),
});
export type ProductItem = z.infer<typeof productItemSchema>;

/** Public product row (public_site.products / product): no producer link, consent, staff or source column. */
export const publicProductSchema = z.object({
  id: uuid,
  slug: z.string(),
  category: z.string(),
  name_en: z.string(),
  name_te: text,
  description_en: text,
  description_te: text,
  unit_en: text,
  unit_te: text,
  price_inr: money,
  min_order_en: text,
  min_order_te: text,
  availability_en: text,
  availability_te: text,
  producer_type: opt(z.enum(PRODUCER_TYPES)),
  note_en: text,
  note_te: text,
  image_bucket: text,
  image_path: text,
  image_width: opt(z.coerce.number().int()),
  image_height: opt(z.coerce.number().int()),
  image_alt_en: text,
  image_alt_te: text,
  sort_order: z.coerce.number().int(),
  published_at: opt(isoDateTime),
  updated_at: isoDateTime,
}).strict();
export type PublicProduct = z.infer<typeof publicProductSchema>;

export const publicProductCategorySchema = productCategorySchema.extend({ n: z.coerce.number().int().nonnegative() });
export type PublicProductCategory = z.infer<typeof publicProductCategorySchema>;

/** The public page of a product below the district site (ADR-24 path or host mode adds the prefix). */
export const productPage = (slug: string) => `products/${encodeURIComponent(slug)}`;
