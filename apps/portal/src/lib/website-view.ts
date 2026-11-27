import type { ContentStatus, WebsiteItemType, WebsiteOverview, WorkflowAction } from '@serp/db/website';
import type { WebsiteTab } from '@/components/website/website-nav';
import { localName } from './names';

/**
 * Presentation rules of the Website Manager (pure, unit-tested). Buttons and tabs follow PERMISSION CODES held in the
 * district (portal.my_context) and the district-wide flags of portal.website_overview — never role names. Hiding is
 * not security: every action is decided again in the database.
 */
export const WEBSITE_PERMISSIONS = {
  read: 'content.page.read',
  create: 'content.page.create',
  update: 'content.page.update',
  approve: 'content.page.approve',
  publish: 'content.publish',
  figureRead: 'analytics.figure.read',
  figurePublish: 'analytics.figure.publish',
} as const;

export function websiteTabs(permissions: ReadonlySet<string>, overview: WebsiteOverview): WebsiteTab[] {
  const tabs: WebsiteTab[] = ['overview', 'offices', 'people', 'pages', 'updates', 'products'];
  if (permissions.has(WEBSITE_PERMISSIONS.figureRead) || permissions.has(WEBSITE_PERMISSIONS.figurePublish)) tabs.push('figures');
  tabs.push('queue');
  if (overview.can.site_name || overview.can.site_settings) tabs.push('site');
  return tabs;
}

/** What the user may do, from permission codes held in this district (the database decides again on every click). */
export interface WorkflowCan {
  update: boolean;
  approve: boolean;
  publish: boolean;
}

/** Workflow steps open for a status, filtered by permission. */
export function openActions(status: ContentStatus, can: WorkflowCan): WorkflowAction[] {
  const out: WorkflowAction[] = [];
  if (status === 'draft' && can.update) out.push('submit');
  if (status === 'in_review' && can.approve) out.push('approve');
  if (status === 'approved' && can.publish) out.push('publish');
  if ((status === 'in_review' || status === 'approved') && (can.approve || can.publish)) out.push('send_back');
  if (status === 'published' && can.publish) out.push('withdraw');
  return out;
}

export function workflowCan(permissions: ReadonlySet<string>): WorkflowCan {
  return {
    update: permissions.has(WEBSITE_PERMISSIONS.update),
    approve: permissions.has(WEBSITE_PERMISSIONS.approve),
    publish: permissions.has(WEBSITE_PERMISSIONS.publish),
  };
}

/** May this user change an item in this status? (The guard trigger is the real rule, DATABASE_DESIGN §10.2.) */
export function canEdit(permissions: ReadonlySet<string>, status: ContentStatus): boolean {
  if (status === 'published' || status === 'withdrawn') return permissions.has(WEBSITE_PERMISSIONS.publish);
  return permissions.has(WEBSITE_PERMISSIONS.update);
}

/** May this user add district-level items (pages, who's who)? Area-scoped users (APM) add items of their mandal only. */
export function canCreateDistrict(permissions: ReadonlySet<string>, overview: WebsiteOverview): boolean {
  return permissions.has(WEBSITE_PERMISSIONS.create) && overview.can.create_district;
}

export const ITEM_SECTION: Record<WebsiteItemType, 'offices' | 'people' | 'updates' | 'pages' | 'products'> = {
  office: 'offices', person: 'people', post: 'updates', page: 'pages', product: 'products',
};

/** Title in the interface language, falling back to the other language. */
export function pickText(locale: string, en: string | null | undefined, te: string | null | undefined): string {
  const first = locale === 'te' ? te : en;
  const second = locale === 'te' ? en : te;
  return (first && first.trim()) || (second && second.trim()) || '';
}

export { localName };

/** i18n key of an indicator code (next-intl keys cannot contain dots). */
export const indicatorKey = (code: string) => code.replace(/\./g, '_');

/** The public page an item appears on (path below the district site), or null when it has none of its own. */
export function publicPagePath(type: WebsiteItemType, kind: string, slug: string | null): string {
  if (type === 'office') return 'contact';
  if (type === 'person') return 'about';
  if (type === 'post') return 'updates';
  if (type === 'product') return slug ? `products/${encodeURIComponent(slug)}` : 'products';
  if (kind === 'scheme') return `schemes/${slug ?? ''}`;
  if (kind === 'policy') return slug ?? '';
  return 'about';
}

/** Counts per status for one item type (and optional kinds) from the overview. */
export function countsFor(overview: WebsiteOverview, type: WebsiteItemType, kinds?: readonly string[]): Record<ContentStatus, number> {
  const out: Record<ContentStatus, number> = { draft: 0, in_review: 0, approved: 0, published: 0, withdrawn: 0 };
  for (const c of overview.counts) {
    if (c.item_type === type && (!kinds || kinds.includes(c.kind))) out[c.status] += c.n;
  }
  return out;
}
