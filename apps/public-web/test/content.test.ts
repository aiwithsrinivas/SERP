import { describe, expect, it } from 'vitest';
import type { FigureRow, PageListRow, PersonRow, PostRow, Site } from '@serp/db';
import {
  daysBetween, fileSize, glanceFacts, groupPosts, leaderCards, paragraphs, pick, schemeCounts, storageUrl, todayIST,
} from '@/lib/content';

const site = (over: Partial<Site> = {}): Site => ({
  code: 'd', name_en: 'District', name_te: null, lgd_code: '1', status: 'pilot', default_locale: 'te', primary_hostname: null,
  helpline: '1902', grievance_url: null, last_updated: null,
  lgd: { snapshot: { source: 'LGD', official_site: null, extracted_at: '2026-11-24T08:03:43.174Z' }, mandals: 28, villages: 983 },
  ...over,
});

const figure = (indicator_code: string, value: number): FigureRow => ({
  indicator_code, value, unit: 'count', as_of: '2026-10-31', period_label: null, source_note_en: 'DRDA register', source_note_te: null,
  published_at: '2026-11-01T00:00:00.000Z',
});

const post = (over: Partial<PostRow>): PostRow => ({
  id: crypto.randomUUID(), kind: 'announcement', title_en: 'T', title_te: null, summary_en: null, summary_te: null, body_en: null, body_te: null,
  issued_on: '2026-11-01', last_date: null, event_starts_at: null, event_ends_at: null, place_en: null, place_te: null, reference_no: null,
  is_open: true, document_title_en: null, document_bucket: null, document_path: null, document_bytes: null, published_at: null,
  updated_at: '2026-11-01T00:00:00.000Z', ...over,
});

describe('language fallback', () => {
  it('uses the page language and falls back to the other language', () => {
    expect(pick('te', 'English', 'తెలుగు')).toBe('తెలుగు');
    expect(pick('te', 'English', null)).toBe('English');
    expect(pick('en', null, 'తెలుగు')).toBe('తెలుగు');
    expect(pick('en', '  ', null)).toBe('');
  });
  it('splits plain-text bodies into paragraphs (no HTML)', () => {
    expect(paragraphs('One\nline.\n\nTwo.\r\n\r\n\r\nThree')).toEqual(['One line.', 'Two.', 'Three']);
    expect(paragraphs(null)).toEqual([]);
  });
});

describe('District at a glance: placeholders driven by the absence of published rows', () => {
  it('LGD facts always; SHG figures "pending" until a figure is published', () => {
    const facts = glanceFacts(site(), [], 'en');
    expect(facts.map((f) => [f.key, f.source, f.value])).toEqual([
      ['mandals', 'lgd', 28], ['villages', 'lgd', 983], ['shg', 'pending', null], ['members', 'pending', null], ['vo', 'pending', null],
    ]);
  });
  it('a published figure replaces its placeholder, with its source and date', () => {
    const facts = glanceFacts(site(), [figure('cbo.shg_count', 41000)], 'en');
    expect(facts.find((f) => f.key === 'shg')).toEqual({ key: 'shg', value: 41000, source: 'published', note: 'DRDA register', asOf: '2026-10-31' });
    expect(facts.find((f) => f.key === 'vo')?.source).toBe('pending');
  });
  it('without LGD units the LGD facts are pending too (never zero)', () => {
    const facts = glanceFacts(site({ lgd: { snapshot: null, mandals: 0, villages: 0 } }), [], 'te');
    expect(facts.slice(0, 2).every((f) => f.source === 'pending' && f.value === null)).toBe(true);
  });
});

describe("Who's who", () => {
  const person = (kind: 'leader' | 'team'): PersonRow => ({
    id: crypto.randomUUID(), kind, designation_en: 'Project Director', designation_te: null, name_en: null, name_te: null,
    organisation_en: null, organisation_te: null, office_phone: null, photo_bucket: null, photo_path: null, photo_width: null,
    photo_height: null, photo_alt_en: null, photo_alt_te: null,
  });
  it('designation-only placeholders until a leader is published (no invented names)', () => {
    expect(leaderCards([])).toEqual({ kind: 'placeholder', slots: ['cm', 'minister', 'ceo', 'collector', 'pd'] });
    expect(leaderCards([person('team')]).kind).toBe('placeholder');
  });
  it('published leaders replace the placeholders', () => {
    const cards = leaderCards([person('leader'), person('team')]);
    expect(cards.kind).toBe('published');
    expect(cards.kind === 'published' && cards.people).toHaveLength(1);
  });
});

describe('notices', () => {
  it('splits open items by kind, the archive and what closes soon (IST dates)', () => {
    const g = groupPosts([
      post({ kind: 'tender', last_date: '2026-11-30' }),
      post({ kind: 'tender', last_date: '2026-11-20' }),
      post({ kind: 'news' }),
      post({ kind: 'announcement', last_date: '2027-03-01' }),
      post({ kind: 'story' }),
    ], '2026-11-26');
    expect(g.byKind.tender).toHaveLength(1);
    expect(g.closed).toHaveLength(1);
    expect(g.closed[0]?.last_date).toBe('2026-11-20');
    expect(g.closingSoon.map((p) => p.last_date)).toEqual(['2026-11-30']);
    expect(g.stories).toHaveLength(1);
  });
  it('counts days and today in India', () => {
    expect(daysBetween('2026-11-26', '2026-11-30')).toBe(4);
    expect(todayIST(new Date('2026-11-25T20:00:00Z'))).toBe('2026-11-26');
  });
});

describe('schemes and media', () => {
  const scheme = (category: string | null, audiences: string[]): PageListRow => ({
    id: crypto.randomUUID(), kind: 'scheme', slug: 's', category, audiences, sort_order: 1, title_en: 'S', title_te: null,
    summary_en: null, summary_te: null, published_at: null, updated_at: '2026-11-01T00:00:00.000Z',
  });
  it('a scheme without audiences is for everyone', () => {
    const c = schemeCounts([scheme('loan', []), scheme('skill', ['youth'])]);
    expect(c.byAudience).toEqual({ women: 1, farmers: 1, youth: 2, entrepreneurs: 1 });
    expect(c.byCategory.loan).toBe(1);
    expect(c.byCategory.farm).toBe(0);
  });
  it('builds public storage URLs only from safe parts', () => {
    expect(storageUrl('https://x.supabase.co/', 'public-media', 'd/a/b c.jpg')).toBeNull();
    expect(storageUrl('https://x.supabase.co/', 'public-media', 'd/a/b.jpg')).toBe('https://x.supabase.co/storage/v1/object/public/public-media/d/a/b.jpg');
    expect(storageUrl('https://x.supabase.co', 'public-media', '../secret')).toBeNull();
    expect(storageUrl(null, 'public-media', 'd/a/b.jpg')).toBeNull();
  });
  it('formats file sizes for PDF links', () => {
    expect(fileSize(2_621_440, 'en')).toBe('2.5 MB');
    expect(fileSize(500, 'en')).toBe('1 KB');
    expect(fileSize(null, 'en')).toBeNull();
  });
});
