/**
 * Placeholder and presentation logic of the public sites (pure, unit-tested). Every "coming soon" state is driven by
 * the ABSENCE of published rows, never by a flag in code: when the DRDA publishes a row, the real content replaces
 * the placeholder on the next revalidation (CLAUDE.md principle 7; PUBLIC_WEBSITE_SITEMAP §3).
 */
import type { FigureRow, PageListRow, PersonRow, PostKind, PostRow, Site } from '@serp/db';
import type { Locale } from '@serp/i18n';

/** Text in the page language, falling back to the other language (e.g. a district with no Telugu name yet). */
export function pick(locale: Locale, en: string | null | undefined, te: string | null | undefined): string {
  const first = locale === 'te' ? te : en;
  const second = locale === 'te' ? en : te;
  return (first && first.trim()) || (second && second.trim()) || '';
}

/** Plain-text body (DATABASE_DESIGN §10.1): blank lines separate paragraphs. */
export function paragraphs(text: string | null | undefined): string[] {
  if (!text) return [];
  return text.split(/\r?\n\s*\r?\n/).map((p) => p.replace(/\s*\r?\n\s*/g, ' ').trim()).filter(Boolean);
}

/** "District at a glance": LGD facts always; SHG figures only when published (indicator codes: SCHEME_CATALOGUE §1). */
export const GLANCE_FIGURES = [
  { key: 'shg', indicator: 'cbo.shg_count' },
  { key: 'members', indicator: 'cbo.member_count' },
  { key: 'vo', indicator: 'cbo.vo_count' },
] as const;

export type FactKey = 'mandals' | 'villages' | (typeof GLANCE_FIGURES)[number]['key'];

export interface Fact {
  key: FactKey;
  value: number | null;
  source: 'lgd' | 'published' | 'pending';
  note: string | null;
  asOf: string | null;
}

export function glanceFacts(site: Site, figures: readonly FigureRow[], locale: Locale): Fact[] {
  const lgd: Fact[] = site.lgd.mandals > 0
    ? [
        { key: 'mandals', value: site.lgd.mandals, source: 'lgd', note: null, asOf: null },
        { key: 'villages', value: site.lgd.villages, source: 'lgd', note: null, asOf: null },
      ]
    : [
        { key: 'mandals', value: null, source: 'pending', note: null, asOf: null },
        { key: 'villages', value: null, source: 'pending', note: null, asOf: null },
      ];
  const published = GLANCE_FIGURES.map(({ key, indicator }): Fact => {
    const f = figures.find((x) => x.indicator_code === indicator);
    return f
      ? { key, value: f.value, source: 'published', note: pick(locale, f.source_note_en, f.source_note_te), asOf: f.as_of }
      : { key, value: null, source: 'pending', note: null, asOf: null };
  });
  return [...lgd, ...published];
}

/** Who's who: the published leaders, or designation-only placeholders (no names or photos are ever invented). */
export const LEADER_SLOTS = ['cm', 'minister', 'ceo', 'collector', 'pd'] as const;
export type LeaderSlot = (typeof LEADER_SLOTS)[number];

export type LeaderCards = { kind: 'published'; people: PersonRow[] } | { kind: 'placeholder'; slots: readonly LeaderSlot[] };

export function leaderCards(people: readonly PersonRow[]): LeaderCards {
  const leaders = people.filter((p) => p.kind === 'leader');
  return leaders.length > 0 ? { kind: 'published', people: leaders } : { kind: 'placeholder', slots: LEADER_SLOTS };
}

/** The date in India (closing dates are calendar dates in IST). */
export function todayIST(now: Date = new Date()): string {
  return new Date(now.getTime() + 5.5 * 3_600_000).toISOString().slice(0, 10);
}

export function daysBetween(fromIsoDate: string, toIsoDate: string): number {
  return Math.round((Date.parse(`${toIsoDate}T00:00:00Z`) - Date.parse(`${fromIsoDate}T00:00:00Z`)) / 86_400_000);
}

export const NOTICE_KINDS = ['announcement', 'tender', 'news', 'event'] as const satisfies readonly PostKind[];

export interface PostGroups {
  open: PostRow[];
  closed: PostRow[];
  byKind: Record<PostKind, PostRow[]>;
  stories: PostRow[];
  closingSoon: PostRow[];
}

/** Open items by kind, the archive (closed notices) and what closes within `soonDays` (home "Closing soon"). */
export function groupPosts(posts: readonly PostRow[], today: string, soonDays = 30, soonMax = 5): PostGroups {
  const isOpen = (p: PostRow) => p.last_date === null || p.last_date >= today;
  const open = posts.filter(isOpen);
  const byKind = { announcement: [], tender: [], news: [], event: [], story: [] } as Record<PostKind, PostRow[]>;
  for (const p of open) byKind[p.kind].push(p);
  const closingSoon = open
    .filter((p): p is PostRow & { last_date: string } => p.last_date !== null && (p.kind === 'tender' || p.kind === 'announcement'))
    .filter((p) => daysBetween(today, p.last_date) <= soonDays)
    .sort((a, b) => a.last_date.localeCompare(b.last_date))
    .slice(0, soonMax);
  return {
    open,
    closed: posts.filter((p) => !isOpen(p) && p.kind !== 'story'),
    byKind,
    stories: posts.filter((p) => p.kind === 'story'),
    closingSoon,
  };
}

/** Audiences and categories of the scheme finder: platform configuration of the approved design (PD_AUD, PD_CAT). */
export const AUDIENCES = ['women', 'farmers', 'youth', 'entrepreneurs'] as const;
export const CATEGORIES = ['loan', 'business', 'skill', 'farm', 'machinery', 'benefit'] as const;
export type Audience = (typeof AUDIENCES)[number];
export type Category = (typeof CATEGORIES)[number];

/** A scheme with no audience listed is for everyone and counts under every audience (PUBLIC_WEBSITE_SITEMAP §1). */
export function schemeCounts(schemes: readonly PageListRow[]): { byAudience: Record<Audience, number>; byCategory: Record<Category, number> } {
  const byAudience = Object.fromEntries(AUDIENCES.map((a) => [a, schemes.filter((s) => s.audiences.length === 0 || s.audiences.includes(a)).length])) as Record<Audience, number>;
  const byCategory = Object.fromEntries(CATEGORIES.map((c) => [c, schemes.filter((s) => s.category === c).length])) as Record<Category, number>;
  return { byAudience, byCategory };
}

/** Public URL of a published storage object (Supabase Storage public bucket), or null without a storage origin. */
export function storageUrl(supabaseUrl: string | null, bucket: string | null, path: string | null): string | null {
  if (!supabaseUrl || !bucket || !path) return null;
  if (!/^[a-z0-9-]+$/.test(bucket) || !/^[A-Za-z0-9/_.-]+$/.test(path) || path.includes('..')) return null;
  return `${supabaseUrl.replace(/\/$/, '')}/storage/v1/object/public/${bucket}/${path.split('/').map(encodeURIComponent).join('/')}`;
}

/** File size for PDF links (GIGW asks for type and size). */
export function fileSize(bytes: number | null, locale: Locale): string | null {
  if (bytes === null || bytes <= 0) return null;
  const fmt = new Intl.NumberFormat(locale === 'te' ? 'te-IN' : 'en-IN', { maximumFractionDigits: 1 });
  return bytes >= 1_048_576 ? `${fmt.format(bytes / 1_048_576)} MB` : `${fmt.format(Math.max(1, Math.round(bytes / 1024)))} KB`;
}
