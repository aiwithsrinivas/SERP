import { z } from 'zod';

/**
 * Website Manager slice 1 (DATABASE_DESIGN §10.2): the vocabulary of the district public sites shared by the portal
 * screens, and the Zod result schemas of the portal.website_* functions. Vocabulary is configuration of the PLATFORM
 * (route keys and kinds the public site understands), never district data: no district, mandal or scheme literal.
 */

/** Content statuses (content.* workflow, DATABASE_DESIGN §10.1). */
export const CONTENT_STATUSES = ['draft', 'in_review', 'approved', 'published', 'withdrawn'] as const;
export type ContentStatus = (typeof CONTENT_STATUSES)[number];

/** Item types the Website Manager edits (documents and media wait for file uploads); product since the catalogue slice (§10.3). */
export const WEBSITE_ITEM_TYPES = ['page', 'post', 'office', 'person', 'product'] as const;
export type WebsiteItemType = (typeof WEBSITE_ITEM_TYPES)[number];

export const WORKFLOW_ACTIONS = ['submit', 'approve', 'send_back', 'publish', 'withdraw'] as const;
export type WorkflowAction = (typeof WORKFLOW_ACTIONS)[number];

export const OFFICE_KINDS = ['drda', 'mandal', 'other'] as const;
export const PERSON_KINDS = ['leader', 'team'] as const;
export const POST_KINDS = ['announcement', 'tender', 'news', 'event', 'story'] as const;
export const PAGE_KINDS = ['page', 'policy', 'scheme'] as const;
export type OfficeKind = (typeof OFFICE_KINDS)[number];
export type PersonKind = (typeof PERSON_KINDS)[number];
export type WebsitePostKind = (typeof POST_KINDS)[number];
export type WebsitePageKind = (typeof PAGE_KINDS)[number];

/** Pages of kind `page` the public About page reads (apps/public-web about/page.tsx). */
export const ABOUT_PAGE_SLUGS = ['district-profile', 'drda-profile'] as const;
/** GIGW policy pages a district may override (kind `policy`; apps/public-web components/site/policy.tsx). */
export const POLICY_PAGE_SLUGS = ['accessibility', 'privacy', 'terms', 'hyperlink-policy', 'copyright', 'help', 'screen-reader-access'] as const;
/** Scheme categories the public Schemes page groups by (apps/public-web lib/content.ts CATEGORIES). */
export const SCHEME_CATEGORIES = ['loan', 'business', 'skill', 'farm', 'machinery', 'benefit'] as const;

/**
 * Indicators the public site shows today (apps/public-web lib/content.ts GLANCE_FIGURES; codes from SCHEME_CATALOGUE §1).
 * A fixed list until the indicator registry exists (OPEN_DECISIONS #55). Values are never pre-filled.
 */
export const PUBLIC_FIGURE_INDICATORS = ['cbo.shg_count', 'cbo.member_count', 'cbo.vo_count'] as const;
export const FIGURE_UNITS = ['count', 'percent', 'inr'] as const;

/** Sections of the public site and the rows that fill them ("Coming soon" = none published). */
export const SITE_SECTIONS = [
  { key: 'about', item: 'page', kinds: ['page'] },
  { key: 'policies', item: 'page', kinds: ['policy'] },
  { key: 'schemes', item: 'page', kinds: ['scheme'] },
  { key: 'notices', item: 'post', kinds: ['announcement', 'tender', 'news', 'event'] },
  { key: 'stories', item: 'post', kinds: ['story'] },
  { key: 'offices', item: 'office', kinds: ['drda', 'mandal', 'other'] },
  { key: 'people', item: 'person', kinds: ['leader', 'team'] },
  { key: 'products', item: 'product', kinds: ['product'] },
] as const satisfies readonly { key: string; item: WebsiteItemType; kinds: readonly string[] }[];
export type SiteSectionKey = (typeof SITE_SECTIONS)[number]['key'] | 'figures';

// ---------------------------------------------------------------------------------------------
// Result schemas. Dates arrive as strings (PostgREST) or Date objects (PGlite); numerics as numbers or strings.
// ---------------------------------------------------------------------------------------------
const isoDateTime = z.union([z.string(), z.date()]).transform((v) => (typeof v === 'string' ? new Date(v).toISOString() : v.toISOString()));
const isoDate = z.union([z.string(), z.date()]).transform((v) => (typeof v === 'string' ? v.slice(0, 10) : v.toISOString().slice(0, 10)));
const opt = <T extends z.ZodType>(t: T) => t.nullable().optional().transform((v) => v ?? null);
const text = opt(z.string());
const uuid = z.string().uuid();
const status = z.enum(CONTENT_STATUSES);

const workflowColumns = {
  status,
  row_version: z.coerce.number().int(),
  created_at: isoDateTime,
  updated_at: isoDateTime,
  updated_by_name: text,
  approved_at: opt(isoDateTime),
  published_at: opt(isoDateTime),
};

export const websiteOverviewSchema = z.object({
  district: z.object({ id: uuid, code: z.string(), name_en: z.string(), name_te: text, status: z.string() }),
  site: z.object({
    enabled: z.boolean(),
    helpline: opt(z.string()),
    helpline_overridden: z.boolean(),
    grievance_url: opt(z.string()),
    grievance_url_overridden: z.boolean(),
  }),
  counts: z.array(z.object({
    item_type: z.enum(WEBSITE_ITEM_TYPES),
    kind: z.string(),
    status,
    n: z.coerce.number().int().nonnegative(),
  })),
  figures: z.object({
    published: z.coerce.number().int().nonnegative(),
    withdrawn: z.coerce.number().int().nonnegative(),
    indicators: z.array(z.string()),
  }),
  can: z.object({
    create_district: z.boolean(),
    update: z.boolean(),
    approve: z.boolean(),
    publish: z.boolean(),
    figure_read: z.boolean(),
    figure_publish: z.boolean(),
    site_name: z.boolean(),
    site_settings: z.boolean(),
  }),
});
export type WebsiteOverview = z.infer<typeof websiteOverviewSchema>;

export const officeItemSchema = z.object({
  id: uuid,
  kind: z.enum(OFFICE_KINDS),
  geo_unit_id: opt(uuid),
  geo_name_en: text,
  geo_name_te: text,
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
  sort_order: z.coerce.number().int(),
  ...workflowColumns,
});
export type OfficeItem = z.infer<typeof officeItemSchema>;

export const personItemSchema = z.object({
  id: uuid,
  kind: z.enum(PERSON_KINDS),
  designation_en: z.string(),
  designation_te: text,
  name_en: text,
  name_te: text,
  organisation_en: text,
  organisation_te: text,
  office_phone: text,
  sort_order: z.coerce.number().int(),
  ...workflowColumns,
});
export type PersonItem = z.infer<typeof personItemSchema>;

export const postItemSchema = z.object({
  id: uuid,
  kind: z.enum(POST_KINDS),
  geo_unit_id: opt(uuid),
  geo_name_en: text,
  geo_name_te: text,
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
  consent_recorded_at: opt(isoDateTime),
  ...workflowColumns,
});
export type PostItem = z.infer<typeof postItemSchema>;

export const pageItemSchema = z.object({
  id: uuid,
  kind: z.enum(PAGE_KINDS),
  slug: z.string(),
  category: text,
  sort_order: z.coerce.number().int(),
  title_en: text,
  summary_en: text,
  body_en: text,
  title_te: text,
  summary_te: text,
  body_te: text,
  ...workflowColumns,
});
export type PageItem = z.infer<typeof pageItemSchema>;

export const savedItemSchema = z.object({ saved_id: uuid, saved_status: status });
export type SavedItem = z.infer<typeof savedItemSchema>;

export const queueRowSchema = z.object({
  item_type: z.enum(WEBSITE_ITEM_TYPES),
  id: uuid,
  kind: z.string(),
  title_en: text,
  title_te: text,
  status,
  geo_name_en: text,
  geo_name_te: text,
  created_at: isoDateTime,
  created_by_name: text,
  updated_at: isoDateTime,
  updated_by_name: text,
  approved_at: opt(isoDateTime),
  approved_by_name: text,
});
export type QueueRow = z.infer<typeof queueRowSchema>;

export const historyRowSchema = z.object({
  item_type: z.enum(WEBSITE_ITEM_TYPES),
  item_id: uuid,
  at: isoDateTime,
  event: z.enum(['created', 'edited', 'status']),
  from_status: opt(status),
  to_status: opt(status),
  note: text,
  actor_name: text,
});
export type HistoryRow = z.infer<typeof historyRowSchema>;

export const figureItemSchema = z.object({
  id: uuid,
  indicator_code: z.string(),
  value: z.coerce.number(),
  unit: z.enum(FIGURE_UNITS),
  as_of: isoDate,
  period_label: text,
  source_note_en: z.string(),
  source_note_te: text,
  status: z.enum(['published', 'withdrawn']),
  published_at: isoDateTime,
  published_by_name: text,
  withdrawn_at: opt(isoDateTime),
  withdrawn_by_name: text,
  withdrawn_reason: text,
});
export type FigureItem = z.infer<typeof figureItemSchema>;

/** Public URL of a district site in path mode (ADR-24): `{base}/{locale}/{district code}`. The base is configuration. */
export function publicSiteUrl(base: string, locale: 'te' | 'en', districtCode: string, page = ''): string {
  const origin = new URL(base).origin;
  return `${origin}/${locale}/${encodeURIComponent(districtCode)}${page ? `/${page}` : ''}`;
}

/** Plain-text body (OPEN_DECISIONS #50): blank lines separate paragraphs, as the public site renders it. */
export function paragraphs(body: string | null | undefined): string[] {
  if (!body) return [];
  return body.split(/\r?\n\s*\r?\n/).map((p) => p.replace(/\s*\r?\n\s*/g, ' ').trim()).filter(Boolean);
}
