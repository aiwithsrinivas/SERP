import { describe, expect, it } from 'vitest';
import {
  ABOUT_PAGE_SLUGS, POLICY_PAGE_SLUGS, PUBLIC_FIGURE_INDICATORS, SCHEME_CATEGORIES, paragraphs, publicSiteUrl, websiteOverviewSchema,
} from '@serp/db';
import en from '../../../packages/i18n/messages/en.json';
import te from '../../../packages/i18n/messages/te.json';
import roles from '../../../supabase/seed/data/roles.json';
import { CATEGORIES, GLANCE_FIGURES } from '../../public-web/src/lib/content';
import { PAGE_SLUGS } from '../../public-web/src/lib/site-routing';
import {
  fieldErrors, figureFormSchema, formObject, indicatorKey, officeFormSchema, pageFormSchema, postFormSchema, safeWebsitePath,
  siteNameSchema, siteSettingSchema, todayIST, transitionFormSchema, websiteErrorKey,
} from '@/lib/website-forms';
import { canCreateDistrict, canEdit, openActions, publicPagePath, websiteTabs, workflowCan } from '@/lib/website-view';

const district = 'some-district';
const fd = (o: Record<string, string>) => { const f = new FormData(); for (const [k, v] of Object.entries(o)) f.set(k, v); return f; };
const lookup = (catalogue: unknown, key: string) => key.split('.').reduce<unknown>((o, k) => (o as Record<string, unknown> | undefined)?.[k], catalogue);
const bundle = (key: string) => new Set(roles.roles.find((r) => r.key === key)?.permissions ?? []);

describe('vocabulary stays in step with the public site', () => {
  it('scheme categories, indicators and policy pages are the ones the public site reads', () => {
    expect([...SCHEME_CATEGORIES]).toEqual([...CATEGORIES]);
    expect([...PUBLIC_FIGURE_INDICATORS]).toEqual(GLANCE_FIGURES.map((g) => g.indicator));
    for (const slug of POLICY_PAGE_SLUGS) expect(PAGE_SLUGS as readonly string[]).toContain(slug);
  });
  it('every vocabulary item has a te and en label', () => {
    const keys = [
      ...ABOUT_PAGE_SLUGS.map((s) => `website.pages.slugs.${s}`), ...POLICY_PAGE_SLUGS.map((s) => `website.pages.slugs.${s}`),
      ...SCHEME_CATEGORIES.map((c) => `website.pages.categories.${c}`),
      ...PUBLIC_FIGURE_INDICATORS.map((c) => `website.figures.indicators.${indicatorKey(c)}`),
    ];
    for (const key of keys) {
      expect(typeof lookup(en, key), key).toBe('string');
      expect(typeof lookup(te, key), key).toBe('string');
    }
  });
  it('builds the live address in path mode from configuration', () => {
    expect(publicSiteUrl('https://example.invalid/anything', 'te', district)).toBe(`https://example.invalid/te/${district}`);
    expect(publicSiteUrl('https://example.invalid', 'en', district, 'contact')).toBe(`https://example.invalid/en/${district}/contact`);
  });
  it('splits plain text into paragraphs like the public site', () => {
    expect(paragraphs('One\nline\n\nTwo')).toEqual(['One line', 'Two']);
    expect(paragraphs(null)).toEqual([]);
  });
});

describe('form schemas (server actions validate; the database validates again)', () => {
  it('office: English name required, phone and e-mail checked, a mandal office needs its mandal', () => {
    const bad = officeFormSchema.safeParse(formObject(fd({ district, kind: 'mandal', nameEn: ' ', phone: 'call me', email: 'x@' })));
    expect(bad.success).toBe(false);
    if (!bad.success) {
      expect(fieldErrors(bad.error)).toMatchObject({
        nameEn: 'website.validation.required', phone: 'website.validation.phone', email: 'website.validation.email',
        geoUnitId: 'website.validation.mandalRequired',
      });
    }
    const ok = officeFormSchema.parse(formObject(fd({ district, kind: 'drda', nameEn: 'Office', email: 'Office@Example.invalid', intent: 'submit', sortOrder: '' })));
    expect(ok).toMatchObject({ email: 'office@example.invalid', intent: true, sortOrder: 100, geoUnitId: null, id: null });
  });
  it('post: dates in order, a story needs its consent before review, event fields only for events', () => {
    const r = postFormSchema.safeParse(formObject(fd({ district, kind: 'tender', titleEn: 'T', issuedOn: '2026-11-20', lastDate: '2026-11-10' })));
    expect(r.success).toBe(false);
    const story = postFormSchema.safeParse(formObject(fd({ district, kind: 'story', titleEn: 'S', intent: 'submit' })));
    expect(story.success).toBe(false);
    if (!story.success) expect(fieldErrors(story.error).consentOn).toBe('website.validation.consentRequired');
    const future = postFormSchema.safeParse(formObject(fd({ district, kind: 'story', titleEn: 'S', consentOn: '2999-01-01' })));
    expect(future.success).toBe(false);
    const draftStory = postFormSchema.parse(formObject(fd({ district, kind: 'story', titleEn: 'S', intent: 'draft', consentOn: todayIST() })));
    expect(draftStory.consentOn).toBe(todayIST());
    const news = postFormSchema.parse(formObject(fd({ district, kind: 'news', titleEn: 'N', lastDate: '2026-12-01', eventStartsAt: '2026-12-01T10:00' })));
    expect(news).toMatchObject({ lastDate: null, eventStartsAt: null });
    const event = postFormSchema.parse(formObject(fd({ district, kind: 'event', titleEn: 'E', eventStartsAt: '2026-12-01T10:00' })));
    expect(event.eventStartsAt).toBe('2026-12-01T10:00:00+05:30');
  });
  it('page: About and policy pages use their fixed addresses; scheme pages a valid address; at least one title', () => {
    expect(pageFormSchema.parse(formObject(fd({ district, kind: 'page', slot: 'drda-profile', titleTe: 'శీర్షిక' }))).slug).toBe('drda-profile');
    expect(pageFormSchema.safeParse(formObject(fd({ district, kind: 'policy', slot: 'not-a-policy', titleEn: 'x' }))).success).toBe(false);
    expect(pageFormSchema.safeParse(formObject(fd({ district, kind: 'scheme', slug: 'Bad Slug', titleEn: 'x' }))).success).toBe(false);
    expect(pageFormSchema.parse(formObject(fd({ district, kind: 'scheme', slug: 'women-loans', category: 'loan', titleEn: 'x' })))).toMatchObject({ slug: 'women-loans', category: 'loan' });
    const none = pageFormSchema.safeParse(formObject(fd({ district, kind: 'page', slot: 'drda-profile', bodyTe: 'text' })));
    expect(none.success).toBe(false);
    if (!none.success) expect(fieldErrors(none.error)).toMatchObject({ titleEn: 'website.validation.titleRequired' });
  });
  it('figure: value required (never pre-filled), whole number for count, percent at most 100, as-of not in the future', () => {
    const base = { district, indicatorCode: PUBLIC_FIGURE_INDICATORS[0], unit: 'count', asOf: todayIST(), sourceNoteEn: 'Register' };
    expect(figureFormSchema.safeParse(formObject(fd({ ...base, value: '' }))).success).toBe(false);
    expect(figureFormSchema.safeParse(formObject(fd({ ...base, value: '10.5' }))).success).toBe(false);
    expect(figureFormSchema.safeParse(formObject(fd({ ...base, unit: 'percent', value: '101' }))).success).toBe(false);
    expect(figureFormSchema.safeParse(formObject(fd({ ...base, value: '5', asOf: '2999-01-01' }))).success).toBe(false);
    expect(figureFormSchema.parse(formObject(fd({ ...base, value: '12,34,567' }))).value).toBe(1234567);
  });
  it('transition: a send-back or withdrawal needs a note', () => {
    const id = '00000000-0000-4000-8000-000000000000';
    expect(transitionFormSchema.safeParse({ district, itemType: 'post', id, action: 'send_back' }).success).toBe(false);
    expect(transitionFormSchema.safeParse({ district, itemType: 'post', id, action: 'approve' }).success).toBe(true);
  });
  it('site: Telugu name in Telugu script; helpline digits; grievance link https', () => {
    expect(siteNameSchema.safeParse({ district, nameTe: 'Latin' }).success).toBe(false);
    expect(siteNameSchema.safeParse({ district, nameTe: 'పరీక్ష' }).success).toBe(true);
    expect(siteSettingSchema.safeParse({ district, key: 'public_site.grievance_url', value: 'http://x.invalid' }).success).toBe(false);
    expect(siteSettingSchema.safeParse({ district, key: 'public_site.helpline', value: '1800 000 000' }).success).toBe(true);
    expect(siteSettingSchema.safeParse({ district, key: 'public_site.enabled', value: 'true' }).success).toBe(false);
  });
  it('never redirects outside the district Website section', () => {
    expect(safeWebsitePath(district, `/d/${district}/website/queue`)).toBe(`/d/${district}/website/queue`);
    expect(safeWebsitePath(district, 'https://evil.invalid')).toBe(`/d/${district}/website`);
    expect(safeWebsitePath(district, '/d/other/website/queue')).toBe(`/d/${district}/website`);
  });
  it('database refusals become plain message keys (never the SQL text)', () => {
    expect(websiteErrorKey('42501', 'content: publishing needs content.publish')).toBe('website.errors.forbidden');
    expect(websiteErrorKey('22023', 'website: the item is draft, so it cannot be moved to published')).toBe('website.errors.wrong_status');
    expect(websiteErrorKey('22023', 'website: a story needs its recorded consent first')).toBe('website.errors.consent');
    expect(websiteErrorKey('40001')).toBe('website.errors.stale');
    expect(websiteErrorKey('XX000')).toBe('website.errors.unavailable');
    for (const k of ['forbidden', 'stale', 'conflict', 'invalid', 'not_found', 'wrong_status', 'consent', 'unavailable']) {
      expect(typeof lookup(en, `website.errors.${k}`)).toBe('string');
      expect(typeof lookup(te, `website.errors.${k}`)).toBe('string');
    }
  });
});

describe('buttons and tabs follow permission codes (role templates read as data)', () => {
  const overview = (can: Partial<Record<string, boolean>>) => websiteOverviewSchema.parse({
    district: { id: '00000000-0000-4000-8000-000000000001', code: district, name_en: 'X', name_te: null, status: 'pilot' },
    site: { enabled: true, helpline: '1902', helpline_overridden: false, grievance_url: null, grievance_url_overridden: false },
    counts: [], figures: { published: 0, withdrawn: 0, indicators: [] },
    can: { create_district: false, update: false, approve: false, publish: false, figure_read: false, figure_publish: false, site_name: false, site_settings: false, ...can },
  });
  it('DPM submits, PD approves or sends back, District Admin publishes or withdraws', () => {
    expect(openActions('draft', workflowCan(bundle('dpm')))).toEqual(['submit']);
    expect(openActions('in_review', workflowCan(bundle('dpm')))).toEqual([]);
    expect(openActions('in_review', workflowCan(bundle('project_director')))).toEqual(['approve', 'send_back']);
    expect(openActions('approved', workflowCan(bundle('project_director')))).toEqual(['send_back']);
    expect(openActions('approved', workflowCan(bundle('district_admin')))).toEqual(['publish', 'send_back']);
    expect(openActions('published', workflowCan(bundle('district_admin')))).toEqual(['withdraw']);
    expect(openActions('published', workflowCan(bundle('project_director')))).toEqual([]);
    expect(openActions('draft', workflowCan(bundle('apm')))).toEqual([]);
  });
  it('who may edit what', () => {
    expect(canEdit(bundle('dpm'), 'approved')).toBe(true);
    expect(canEdit(bundle('dpm'), 'published')).toBe(false);
    expect(canEdit(bundle('district_admin'), 'published')).toBe(true);
    expect(canEdit(bundle('project_director'), 'draft')).toBe(false);
    expect(canCreateDistrict(bundle('apm'), overview({ create_district: false }))).toBe(false);
    expect(canCreateDistrict(bundle('dpm'), overview({ create_district: true }))).toBe(true);
  });
  it('tabs: figures with a figure permission; site details with a site permission', () => {
    expect(websiteTabs(bundle('crp'), overview({}))).not.toContain('figures');
    expect(websiteTabs(bundle('dpm'), overview({}))).toContain('figures');
    expect(websiteTabs(bundle('dpm'), overview({}))).not.toContain('site');
    expect(websiteTabs(bundle('district_admin'), overview({ site_name: true }))).toContain('site');
  });
  it('public pages of each item type', () => {
    expect(publicPagePath('office', 'mandal', null)).toBe('contact');
    expect(publicPagePath('page', 'scheme', 'women-loans')).toBe('schemes/women-loans');
    expect(publicPagePath('page', 'policy', 'privacy')).toBe('privacy');
    expect(publicPagePath('page', 'page', 'drda-profile')).toBe('about');
  });
});
