import { z } from 'zod';

/**
 * The public district sites' data contract (ADR-24): the SECURITY INVOKER functions of schema `public_site`
 * (migration 20261126200100_public_site_rpc.sql), executable by `anon` only. Production calls them with supabase-js
 * and the PUBLISHABLE key (`.schema('public_site').rpc(name, args)`, no session); local development and e2e call the
 * same functions in PGlite as role anon (packages/local-stack). Only the transport differs, so both use this one
 * catalogue and the same Zod result schemas. Results are plain JSON (dates as ISO strings) so they can be cached.
 */
export const PUBLIC_SITE_SCHEMA = 'public_site';

export const publicSiteRpc = {
  sites: { returns: 'rows', args: [] },
  resolve_host: { returns: 'rows', args: ['p_hostname'] },
  site: { returns: 'json', args: ['p_code'] },
  mandals: { returns: 'rows', args: ['p_code'] },
  offices: { returns: 'rows', args: ['p_code'] },
  people: { returns: 'rows', args: ['p_code'] },
  pages: { returns: 'rows', args: ['p_code', 'p_kind'] },
  page: { returns: 'rows', args: ['p_code', 'p_kind', 'p_slug'] },
  posts: { returns: 'rows', args: ['p_code', 'p_kind'] },
  documents: { returns: 'rows', args: ['p_code'] },
  media: { returns: 'rows', args: ['p_code', 'p_usage'] },
  figures: { returns: 'rows', args: ['p_code'] },
  // Buyer hub slice 1 (migration 20261128300200_public_site_buyer_lots.sql; ADR-19): published lots, no producer columns.
  buyer_lots: { returns: 'rows', args: ['p_code'] },
  buyer_lot: { returns: 'rows', args: ['p_code', 'p_lot_code'] },
  // SHG product catalogue slice 1 (migration 20261130600200_public_site_products.sql; DATABASE_DESIGN §10.3): no producer columns.
  product_categories: { returns: 'rows', args: ['p_code'] },
  products: { returns: 'rows', args: ['p_code'] },
  product: { returns: 'rows', args: ['p_code', 'p_slug'] },
} as const;

export type PublicSiteRpcName = keyof typeof publicSiteRpc;
export type PublicSiteRpcArgs<N extends PublicSiteRpcName> = { [A in (typeof publicSiteRpc)[N]['args'][number]]: string | null };

export function isPublicSiteRpcName(name: string): name is PublicSiteRpcName {
  return Object.hasOwn(publicSiteRpc, name);
}

/** Exactly the declared argument names, each a string or null. */
export function assertPublicSiteRpcArgs(name: PublicSiteRpcName, args: Record<string, unknown>): void {
  const declared: readonly string[] = publicSiteRpc[name].args;
  for (const key of Object.keys(args)) {
    if (!declared.includes(key)) throw new Error(`public_site.${name}: unknown argument ${key}`);
  }
  for (const key of declared) {
    if (!(key in args)) throw new Error(`public_site.${name}: missing argument ${key}`);
    const v = args[key];
    if (v !== null && typeof v !== 'string') throw new Error(`public_site.${name}: argument ${key} must be a string or null`);
  }
}

// Dates arrive as strings from PostgREST and as Date objects from PGlite; numerics as numbers or strings.
const isoDateTime = z.union([z.string(), z.date()]).transform((v) => (typeof v === 'string' ? new Date(v).toISOString() : v.toISOString()));
const isoDate = z.union([z.string(), z.date()]).transform((v) => (typeof v === 'string' ? v.slice(0, 10) : v.toISOString().slice(0, 10)));
const opt = <T extends z.ZodType>(t: T) => t.nullable().optional().transform((v) => v ?? null);
const text = opt(z.string());
const num = opt(z.coerce.number());
const locale = z.enum(['te', 'en']);

export const siteListRowSchema = z.object({
  code: z.string(),
  name_en: z.string(),
  name_te: text,
  default_locale: locale,
  primary_hostname: text,
});
export type SiteListRow = z.infer<typeof siteListRowSchema>;

export const resolvedHostSchema = z.object({ code: z.string() });

export const siteSchema = z.object({
  code: z.string(),
  name_en: z.string(),
  name_te: text,
  lgd_code: z.string(),
  status: z.enum(['planned', 'onboarding', 'pilot', 'live', 'suspended']),
  default_locale: locale,
  primary_hostname: text,
  helpline: opt(z.string()),
  grievance_url: opt(z.string().url().refine((u) => u.startsWith('https://'), 'https only')),
  lgd: z.object({
    snapshot: opt(z.object({ source: z.string(), official_site: opt(z.string()), extracted_at: z.string() })),
    mandals: z.coerce.number().int().nonnegative(),
    villages: z.coerce.number().int().nonnegative(),
  }),
  last_updated: opt(isoDateTime),
});
export type Site = z.infer<typeof siteSchema>;

export const mandalRowSchema = z.object({
  id: z.string().uuid(),
  code: z.string(),
  lgd_code: text,
  name_en: z.string(),
  name_te: text,
  office_name_en: text,
  office_name_te: text,
  office_address_en: text,
  office_address_te: text,
  office_phone: text,
  office_email: text,
  office_hours_en: text,
  office_hours_te: text,
  office_services_en: text,
  office_services_te: text,
});
export type MandalRow = z.infer<typeof mandalRowSchema>;

export const officeRowSchema = z.object({
  id: z.string().uuid(),
  kind: z.enum(['drda', 'other']),
  name_en: z.string(),
  name_te: text,
  address_en: text,
  address_te: text,
  phone: text,
  email: text,
  hours_en: text,
  hours_te: text,
  services_en: text,
  services_te: text,
});
export type OfficeRow = z.infer<typeof officeRowSchema>;

export const personRowSchema = z.object({
  id: z.string().uuid(),
  kind: z.enum(['leader', 'team']),
  designation_en: z.string(),
  designation_te: text,
  name_en: text,
  name_te: text,
  organisation_en: text,
  organisation_te: text,
  office_phone: text,
  photo_bucket: text,
  photo_path: text,
  photo_width: num,
  photo_height: num,
  photo_alt_en: text,
  photo_alt_te: text,
});
export type PersonRow = z.infer<typeof personRowSchema>;

export const pageKindSchema = z.enum(['page', 'scheme', 'policy']);
export type PageKind = z.infer<typeof pageKindSchema>;

export const pageListRowSchema = z.object({
  id: z.string().uuid(),
  kind: pageKindSchema,
  slug: z.string(),
  category: text,
  audiences: z.array(z.string()).nullable().transform((v) => v ?? []),
  sort_order: z.coerce.number().int(),
  title_en: text,
  title_te: text,
  summary_en: text,
  summary_te: text,
  published_at: opt(isoDateTime),
  updated_at: isoDateTime,
});
export type PageListRow = z.infer<typeof pageListRowSchema>;

export const pageRowSchema = z.object({
  id: z.string().uuid(),
  kind: pageKindSchema,
  slug: z.string(),
  category: text,
  audiences: z.array(z.string()).nullable().transform((v) => v ?? []),
  title_en: text,
  title_te: text,
  summary_en: text,
  summary_te: text,
  body_en: text,
  body_te: text,
  published_at: opt(isoDateTime),
  updated_at: isoDateTime,
});
export type PageRow = z.infer<typeof pageRowSchema>;

export const postKindSchema = z.enum(['announcement', 'tender', 'news', 'event', 'story']);
export type PostKind = z.infer<typeof postKindSchema>;

export const postRowSchema = z.object({
  id: z.string().uuid(),
  kind: postKindSchema,
  title_en: z.string(),
  title_te: text,
  summary_en: text,
  summary_te: text,
  body_en: text,
  body_te: text,
  issued_on: opt(isoDate),
  last_date: opt(isoDate),
  event_starts_at: opt(isoDateTime),
  event_ends_at: opt(isoDateTime),
  place_en: text,
  place_te: text,
  reference_no: text,
  is_open: z.boolean(),
  document_title_en: text,
  document_bucket: text,
  document_path: text,
  document_bytes: num,
  published_at: opt(isoDateTime),
  updated_at: isoDateTime,
});
export type PostRow = z.infer<typeof postRowSchema>;

export const documentRowSchema = z.object({
  id: z.string().uuid(),
  kind: z.string(),
  title_en: z.string(),
  title_te: text,
  description_en: text,
  description_te: text,
  issued_on: opt(isoDate),
  language: z.enum(['te', 'en', 'both']),
  file_bucket: text,
  file_path: text,
  file_bytes: num,
  file_mime: text,
  published_at: opt(isoDateTime),
});
export type DocumentRow = z.infer<typeof documentRowSchema>;

export const mediaRowSchema = z.object({
  id: z.string().uuid(),
  kind: z.enum(['image', 'pdf', 'video']),
  usage: z.string(),
  storage_bucket: z.string(),
  storage_path: z.string(),
  mime_type: z.string(),
  width: num,
  height: num,
  alt_en: text,
  alt_te: text,
  caption_en: text,
  caption_te: text,
  credit: text,
  sort_order: z.coerce.number().int(),
});
export type MediaRow = z.infer<typeof mediaRowSchema>;

export const figureRowSchema = z.object({
  indicator_code: z.string(),
  value: z.coerce.number(),
  unit: z.enum(['count', 'percent', 'inr']),
  as_of: isoDate,
  period_label: text,
  source_note_en: z.string(),
  source_note_te: text,
  published_at: isoDateTime,
});
export type FigureRow = z.infer<typeof figureRowSchema>;
