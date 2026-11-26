import { mkdirSync } from 'node:fs';
import { isAbsolute, join, resolve } from 'node:path';
import { expect, test, type Page } from '@playwright/test';
import {
  LOCAL_SAMPLE_COMMODITY, LOCAL_SAMPLE_DRAFT_VARIETY, LOCAL_SAMPLE_INTERNAL_NOTE, LOCAL_SAMPLE_PRODUCER,
} from '@serp/local-stack/public-site-constants';
import { audit, en, PORT, sites, te } from './helpers';

/**
 * "For buyers" (ADR-19) on the local stand-in: the e2e run seeds LOCAL ONLY sample lots (SERP_LOCAL_SAMPLE_LOTS=1) in the
 * first pilot by LGD order: one published lot with a sample producer and one draft lot. The other pilot keeps the designed
 * "coming soon" state. Checks: only published lots, no producer name, internal note, mandal or village on any buyer page;
 * no enquiry form (CLAUDE.md principle 10) but the DRDA contact; the lot page and 404s; no cookies, no other origins; axe;
 * screenshots (desktop + phone, en + te).
 */
const B = en.site.buyers;
// eslint-disable-next-line no-restricted-properties -- test-runner output folder only, never app config
const SHOTS_ENV = process.env.E2E_SHOTS_DIR;
const SHOTS = SHOTS_ENV ? (isAbsolute(SHOTS_ENV) ? SHOTS_ENV : resolve(SHOTS_ENV)) : resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'buyers');

async function withLots(page: Page) {
  const all = await sites(page);
  const states: { code: string; name: string; hasLots: boolean }[] = [];
  for (const s of all) {
    await page.goto(`/en/${s.code}/for-buyers`);
    states.push({ ...s, hasLots: (await page.getByTestId('buyer-lots').count()) > 0 });
  }
  return states;
}

async function mandalNames(page: Page, code: string): Promise<string[]> {
  await page.goto(`/en/${code}/contact`);
  return (await page.locator('.mandal-list summary').allTextContents()).map((t) => t.trim()).filter(Boolean);
}

test('only the district with a published lot lists it; the other keeps the designed coming-soon state', async ({ page }) => {
  const states = await withLots(page);
  expect(states.filter((s) => s.hasLots)).toHaveLength(1);
  const empty = states.find((s) => !s.hasLots)!;
  await page.goto(`/en/${empty.code}/for-buyers`);
  await expect(page.locator('.pd-empty h3')).toContainText(B.emptyTitle.replace(' {district} yet', ''));
  await expect(page.getByTestId('buyer-contact')).toContainText(B.contactTitle);
  await audit(page, 'for buyers empty en');
});

test('the hub shows the published lot only: no producer, note, draft, mandal or village; no form; the DRDA contact', async ({ page }) => {
  const site = (await withLots(page)).find((s) => s.hasLots)!;
  const mandals = await mandalNames(page, site.code);
  await page.goto(`/en/${site.code}/for-buyers`);
  const lots = page.getByTestId('buyer-lots');
  await expect(lots.locator('.byr-lot')).toHaveCount(1);
  await expect(lots).toContainText(LOCAL_SAMPLE_COMMODITY);
  await expect(lots.locator('.byr-qty')).toHaveText('In stock now: 12 t');
  await expect(lots.locator('.byr-stage')).toHaveText(B.stageStock);
  await expect(page.locator('.byr-cal')).toBeVisible();
  const body = page.locator('body');
  for (const hidden of [LOCAL_SAMPLE_PRODUCER, LOCAL_SAMPLE_INTERNAL_NOTE, LOCAL_SAMPLE_DRAFT_VARIETY]) await expect(body).not.toContainText(hidden);
  const lotText = (await lots.textContent()) ?? '';
  const district = site.name.replace(/^DRDA /, '');
  for (const m of mandals) if (!district.includes(m)) expect(lotText, `mandal ${m} on the lot card`).not.toContain(m);
  await expect(page.locator('main').locator('form, input, textarea, select')).toHaveCount(0);
  await expect(page.getByTestId('buyer-contact')).toContainText(B.contactHelpline);
  await expect(page.getByTestId('buyer-contact').getByRole('link', { name: /^\d+$/ })).toHaveAttribute('href', /^tel:/);
  await audit(page, 'for buyers lots en');
  await page.goto(`/te/${site.code}/for-buyers`);
  await expect(page.getByTestId('buyer-lots').locator('.byr-qty')).toHaveText('ఇప్పుడు నిల్వ: 12 టన్నులు');
  await audit(page, 'for buyers lots te');
});

test('the lot page: details, producer introduced after a match, contact the DRDA; drafts and unknown codes are 404', async ({ page, context }) => {
  const site = (await withLots(page)).find((s) => s.hasLots)!;
  const foreign: string[] = [];
  page.on('request', (r) => { if (!r.url().startsWith(`http://localhost:${PORT}`) && !r.url().startsWith('data:')) foreign.push(r.url()); });
  await page.goto(`/en/${site.code}/for-buyers`);
  const code = (await page.locator('.byr-code').first().textContent())!.trim();
  await page.locator('.byr-t a').first().click();
  await expect(page).toHaveURL(new RegExp(`/en/${site.code}/for-buyers/${code}$`));
  await expect(page.getByRole('heading', { level: 1 })).toContainText(LOCAL_SAMPLE_COMMODITY);
  await expect(page.getByTestId('lot-details')).toContainText(code);
  await expect(page.getByTestId('lot-details')).toContainText('In stock now: 12 t');
  await expect(page.getByRole('heading', { name: B.producerCardTitle })).toBeVisible();
  await expect(page.getByTestId('buyer-contact')).toContainText(code);
  for (const hidden of [LOCAL_SAMPLE_PRODUCER, LOCAL_SAMPLE_INTERNAL_NOTE, LOCAL_SAMPLE_DRAFT_VARIETY]) await expect(page.locator('body')).not.toContainText(hidden);
  await expect(page.locator('main').locator('form, input, textarea, select')).toHaveCount(0);
  await audit(page, 'lot page en');
  await page.goto(`/te/${site.code}/for-buyers/${code}`);
  await expect(page.locator('html')).toHaveAttribute('lang', 'te');
  await expect(page.getByRole('heading', { name: te.site.buyers.producerCardTitle })).toBeVisible();
  await audit(page, 'lot page te');
  expect(await context.cookies()).toEqual([]);
  expect(foreign).toEqual([]);

  const draft = code.replace(/-\d{3}$/, '-002'); // the seeded draft lot of the same commodity and year
  for (const path of [`/en/${site.code}/for-buyers/${draft}`, `/en/${site.code}/for-buyers/no-such-lot`, `/en/${site.code}/for-buyers/BAD_CODE`]) {
    expect((await page.goto(path))?.status(), path).toBe(404);
  }
  const other = (await withLots(page)).find((s) => !s.hasLots)!;
  expect((await page.goto(`/en/${other.code}/for-buyers/${code}`))?.status(), 'a lot is served only under its own district').toBe(404);
});

for (const [viewport, size] of [['desktop', { width: 1366, height: 900 }], ['phone', { width: 390, height: 844 }]] as const) {
  test(`screenshots: For buyers hub, empty state and lot page (${viewport}, en + te)${viewport === 'phone' ? ' @phone' : ''}`, async ({ page }) => {
    test.setTimeout(600_000);
    mkdirSync(SHOTS, { recursive: true });
    await page.setViewportSize(size);
    const states = await withLots(page);
    const site = states.find((s) => s.hasLots)!;
    const empty = states.find((s) => !s.hasLots)!;
    await page.goto(`/en/${site.code}/for-buyers`);
    const code = (await page.locator('.byr-code').first().textContent())!.trim();
    for (const locale of ['en', 'te'] as const) {
      for (const [name, path] of [['public-for-buyers-lots', `/${locale}/${site.code}/for-buyers`], ['public-for-buyers-empty', `/${locale}/${empty.code}/for-buyers`],
        ['public-lot-page', `/${locale}/${site.code}/for-buyers/${code}`]] as const) {
        await page.goto(path);
        await page.waitForLoadState('networkidle');
        if (viewport === 'phone') {
          expect(await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth), `${name} scrolls sideways`).toBeLessThanOrEqual(1);
        }
        await audit(page, `${name} ${viewport} ${locale}`);
        await page.screenshot({ path: join(SHOTS, `${name}-${viewport}-${locale}.png`), fullPage: true });
      }
    }
  });
}
