import { districtCodeSchema, uuidSchema } from '@serp/auth';
import { PRODUCER_TYPES } from '@serp/db/products';
import { z } from 'zod';
import { todayIST } from './website-forms';

/**
 * Zod schema of the Website Manager product form (DATABASE_DESIGN §10.3). The server action validates with it; the
 * database validates again (portal.product_save + rule triggers). Messages are i18n keys (`website.validation.*` and
 * `website.products.validation.*`). Pure: unit-tested in test/product-forms.test.ts. The category list is configuration,
 * so it is checked against the list the page loaded, not a list in code.
 */
const V = (key: string) => `website.validation.${key}`;
const P = (key: string) => `website.products.validation.${key}`;

const optText = (max: number) => z.string().trim().max(max, V('tooLong')).optional().transform((v) => (v ? v : null));
const reqText = (max: number) => z.string({ error: V('required') }).trim().min(1, V('required')).max(max, V('tooLong'));
const optUuid = z.union([uuidSchema, z.literal('')]).optional().transform((v) => (v ? v : null));
const isDate = (v: string) => /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(`${v}T00:00:00Z`));
const SLUG = /^[a-z0-9]+(-[a-z0-9]+)*$/;

/** "1,250.50" / "₹ 180" → 180; empty → null (a price is never pre-filled). At most two decimals, more than zero. */
export function parsePrice(raw: string | undefined): number | null | 'invalid' {
  const v = (raw ?? '').replace(/[₹,\s]/g, '');
  if (v === '') return null;
  if (!/^\d{1,10}(\.\d{1,2})?$/.test(v)) return 'invalid';
  const n = Number(v);
  return n > 0 ? n : 'invalid';
}

/** The slug the database would make from an English name (content.slugify), shown as a hint before saving. */
export function slugFromName(name: string): string {
  return name.toLowerCase().replace(/[’']/g, '').replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 80).replace(/-+$/, '');
}

export function productFormSchema(categoryKeys: readonly string[]) {
  return z.object({
    district: districtCodeSchema,
    id: optUuid,
    rowVersion: z.string().trim().optional().transform((v) => (v && /^\d+$/.test(v) ? Number(v) : null)),
    slug: z.string().trim().toLowerCase().optional().transform((v) => (v ? v : null)),
    category: z.string({ error: V('required') }).trim().min(1, V('required')),
    nameEn: reqText(200),
    nameTe: optText(200),
    teWorking: z.string().optional().transform((v) => v === 'on' || v === 'true'),
    descriptionEn: optText(300),
    descriptionTe: optText(300),
    unitEn: optText(60),
    unitTe: optText(60),
    price: z.string().optional(),
    minOrderEn: optText(120),
    minOrderTe: optText(120),
    availabilityEn: optText(200),
    availabilityTe: optText(200),
    producerType: z.union([z.enum(PRODUCER_TYPES), z.literal('')]).optional().transform((v) => (v ? v : null)),
    producerInstitutionId: optUuid,
    consentOn: z.string().trim().optional().transform((v) => (v ? v : null)),
    noteEn: optText(200),
    noteTe: optText(200),
    sortOrder: z.string().trim().optional().transform((v, ctx) => {
      if (!v) return 100;
      const n = Number(v);
      if (!Number.isInteger(n) || n < 0 || n > 9999) {
        ctx.addIssue({ code: 'custom', message: V('number') });
        return z.NEVER;
      }
      return n;
    }),
    intent: z.enum(['draft', 'submit']).optional().transform((v) => v === 'submit'),
  }).superRefine((v, ctx) => {
    if (!categoryKeys.includes(v.category)) ctx.addIssue({ code: 'custom', path: ['category'], message: V('required') });
    if (v.slug && (!SLUG.test(v.slug) || v.slug.length > 80)) ctx.addIssue({ code: 'custom', path: ['slug'], message: V('slug') });
    if (!v.slug && !slugFromName(v.nameEn)) ctx.addIssue({ code: 'custom', path: ['slug'], message: P('slugNeeded') });
    const price = parsePrice(v.price);
    if (price === 'invalid') ctx.addIssue({ code: 'custom', path: ['price'], message: P('price') });
    if (typeof price === 'number' && !v.unitEn) ctx.addIssue({ code: 'custom', path: ['unitEn'], message: P('unitForPrice') });
    if (v.consentOn && !isDate(v.consentOn)) ctx.addIssue({ code: 'custom', path: ['consentOn'], message: V('date') });
    if (v.consentOn && isDate(v.consentOn) && v.consentOn > todayIST()) ctx.addIssue({ code: 'custom', path: ['consentOn'], message: V('future') });
    if (v.intent && !v.producerType && !v.producerInstitutionId) ctx.addIssue({ code: 'custom', path: ['producerType'], message: P('producerRequired') });
    if (v.intent && !v.consentOn) ctx.addIssue({ code: 'custom', path: ['consentOn'], message: P('consentRequired') });
  }).transform((v) => {
    const price = parsePrice(v.price);
    return { ...v, price: typeof price === 'number' ? price : null, teWorking: v.teWorking && v.nameTe !== null };
  });
}
export type ProductForm = z.infer<ReturnType<typeof productFormSchema>>;

/** A refusal of the product functions reduced to a message key; product-specific rules first, then the Website Manager map. */
export function productErrorKey(code: string | undefined, message = ''): string | null {
  if (code === '22023' && /producer/i.test(message)) return 'website.errors.producer';
  if (code === '22023' && /category/i.test(message)) return 'website.products.errors.category';
  if (code === '23505') return 'website.products.errors.slug'; // the only unique rule a product save can break
  return null;
}
