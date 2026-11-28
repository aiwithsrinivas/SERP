import { ORIGIN } from './port';
import { mkdirSync } from 'node:fs';
import { join, resolve } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect as baseExpect, test, type Browser, type Locator, type Page } from '@playwright/test';
import te from '../../../packages/i18n/messages/te.json' with { type: 'json' };
import dashboards from '../../../supabase/seed/data/dashboards.json' with { type: 'json' };
import indicatorsFile from '../../../supabase/seed/data/indicators.json' with { type: 'json' };
import { en, signIn, users } from './helpers';

/**
 * Dashboard designer end to end (DATABASE_DESIGN §14.1.5) on the local stand-in: the District Admin creates the district
 * variant (version 1 = a copy of the state template), adds a KPI tile and a te + en note, moves a widget, checks the live
 * preview at desktop and phone width, and publishes; the PD of that district sees the new layout at once; restoring
 * version 1 brings back the original page; a DPM cannot open or change the designer. axe on every screen; screenshots
 * desktop + phone, en + te. Indicator codes come from the seed files (data), never typed here.
 */
test.describe.configure({ mode: 'serial' });
// The machine is shared and `next dev` compiles each route on first use: generous waits after every step.
const expect = baseExpect.configure({ timeout: 120_000 });
test.setTimeout(1_500_000);

const D = en.dashboardDesigner;
const SHOTS = process.env.E2E_SHOTS_DIR ?? resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'dashboards');
const VIEWPORTS = [['desktop', { width: 1366, height: 900 }], ['phone', { width: 390, height: 844 }]] as const;
const LOCALES = ['en', 'te'] as const;

// A value indicator without breakdown that today's District overview does not show as a tile (seed data).
const overview = dashboards.dashboards.find((d) => d.template === 'district_overview')!;
const tileCodes = new Set(overview.widgets.filter((w) => w.kind === 'kpi').map((w) => w.indicator));
const NEW_KPI = (indicatorsFile.indicators as { code: string; shape?: string; dimension?: string }[])
  .find((i) => (i.shape ?? 'value') === 'value' && (i.dimension ?? 'none') === 'none' && !tileCodes.has(i.code))!.code;
const NOTE = { title: 'E2E review note', en: 'District review meeting on the 5th of every month.', te: 'ప్రతి నెల 5వ తేదీన జిల్లా సమీక్ష సమావేశం.' };

async function audit(page: Page, label: string) {
  const result = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const bad = result.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical');
  expect(bad.map((v) => `${label}: ${v.id} (${v.impact}) ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)).toEqual([]);
}

async function noSideScroll(page: Page, label: string) {
  const wide = await page.evaluate(() => [...document.querySelectorAll('body *')]
    .filter((e) => e.getBoundingClientRect().right > window.innerWidth + 1 && !e.parentElement?.closest('.table-wrap'))
    .slice(0, 4).map((e) => `${e.tagName.toLowerCase()}.${String(e.className).slice(0, 40)} w=${Math.round(e.getBoundingClientRect().width)}`).join(' | '));
  expect(await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth), `${label} scrolls sideways: ${wide}`).toBeLessThanOrEqual(1);
}

async function as(browser: Browser, key: string): Promise<{ page: Page; d: string }> {
  const page = await (await browser.newContext()).newPage();
  const u = await signIn(page, key);
  return { page, d: `/d/${u.districtCode}` };
}

async function go(page: Page, url: string) {
  // A dev-server recompile can abort a navigation once; retry it.
  return page.goto(url).catch(() => page.goto(url));
}

async function shoot(page: Page, name: string, viewport: string, locale: string) {
  await page.waitForLoadState('networkidle');
  await audit(page, `${name} ${viewport} ${locale}`);
  if (viewport === 'phone') await noSideScroll(page, `${name} ${viewport} ${locale}`);
  await page.screenshot({ path: join(SHOTS, `${name}-${viewport}-${locale}.png`), fullPage: true });
}

const items = (page: Page): Locator => page.getByTestId('dd-widget');
const kinds = (page: Page) => items(page).evaluateAll((els) => els.map((e) => e.getAttribute('data-kind')));

let designerUrl = '';

test('District Admin: creates the district variant, adds a KPI tile and a note, moves a widget, previews and publishes', async ({ browser }) => {
  mkdirSync(SHOTS, { recursive: true });
  const da = await as(browser, 'da1');
  await go(da.page, `${da.d}/dashboards`);
  await expect(da.page.getByRole('heading', { level: 1, name: D.title })).toBeVisible({ timeout: 120_000 });
  // The nav item comes from the dashboard module manifest (dashboard.layout.manage).
  await expect(da.page.getByRole('navigation', { name: en.nav.primary }).getByRole('link', { name: en.nav.items.dashboardDesigner })).toBeVisible();
  const cards = da.page.getByTestId('layout-card');
  await expect(cards).toHaveCount(2);
  const stateCard = da.page.locator('[data-testid="layout-card"][data-scope="state"]');
  await expect(stateCard).toContainText(D.status.inUse);
  await expect(stateCard).toContainText(D.list.readOnly);
  await expect(stateCard.getByTestId('open-layout')).toContainText(D.list.view);
  await shoot(da.page, '01-layouts', 'desktop', 'en');

  // The state template is read-only for the District Admin (no delegation at state level).
  await stateCard.getByTestId('open-layout').click();
  await expect(da.page.getByTestId('read-only')).toHaveText(D.designer.readOnlyState);
  await expect(da.page.getByTestId('move-up')).toHaveCount(0);
  await go(da.page, `${da.d}/dashboards`);

  // Create the variant: version 1 is a published copy, version 2 the draft.
  await da.page.getByTestId('create-variant').click();
  await expect(da.page).toHaveURL(/\/dashboards\/[0-9a-f-]{36}\?done=variant/, { timeout: 60_000 });
  designerUrl = da.page.url().replace(/\?.*$/, '');
  await expect(da.page.getByRole('status').filter({ hasText: D.done.variant })).toBeVisible();
  await expect(da.page.getByTestId('draft-chip')).toHaveText(D.status.draftNo.replace('{n}', '2'));
  await expect(da.page.getByTestId('version')).toHaveCount(2);
  await expect(da.page.locator('[data-testid="version"][data-version="1"]')).toHaveAttribute('data-status', 'published');
  await expect(items(da.page)).toHaveCount(10);

  // Palette search, then add a KPI tile over an indicator from the registry.
  await da.page.getByRole('textbox', { name: D.palette.search, exact: true }).fill('KPI');
  await da.page.getByRole('button', { name: D.palette.searchButton }).click();
  await expect(da.page.getByTestId('palette-list').locator('li')).toHaveCount(1);
  await da.page.getByTestId('palette-add').click();
  const form = da.page.getByTestId('widget-form');
  await expect(form).toHaveAttribute('data-kind', 'kpi');
  // Nothing chosen: the form says what is missing and saves nothing.
  await form.getByTestId('widget-save').click();
  await expect(form.getByText(D.problems.indicator_required)).toBeVisible();
  await form.locator('select[name="indicatorCode"]').selectOption(NEW_KPI);
  await form.getByTestId('widget-save').click();
  await expect(da.page.getByRole('status').filter({ hasText: D.done.added })).toBeVisible({ timeout: 60_000 });
  await expect(items(da.page)).toHaveCount(11);

  // Add a note in English and Telugu.
  await go(da.page, designerUrl);
  await da.page.getByTestId('palette').locator('[data-kind="text_note"]').getByTestId('palette-add').click();
  const note = da.page.getByTestId('widget-form');
  await expect(note).toHaveAttribute('data-kind', 'text_note');
  await note.locator('input[name="titleEn"]').fill(NOTE.title);
  await note.locator('textarea[name="bodyEn"]').fill(NOTE.en);
  await note.locator('textarea[name="bodyTe"]').fill(NOTE.te);
  await note.getByTestId('widget-save').click();
  await expect(da.page.getByRole('status').filter({ hasText: D.done.added })).toBeVisible({ timeout: 60_000 });
  await expect(items(da.page)).toHaveCount(12);
  expect((await kinds(da.page)).slice(-2)).toEqual(['kpi', 'text_note']);

  // Move the note up one place (a button, not drag-only).
  await items(da.page).last().getByTestId('move-up').click();
  await expect(da.page.getByRole('status').filter({ hasText: D.done.moved })).toBeVisible({ timeout: 60_000 });
  expect((await kinds(da.page)).slice(-2)).toEqual(['text_note', 'kpi']);
  // Size: the note at full width.
  await da.page.locator('[data-testid="dd-widget"][data-kind="text_note"]').getByTestId('size-large').click();
  await expect(da.page.getByRole('status').filter({ hasText: D.done.resized })).toBeVisible({ timeout: 60_000 });
  await expect(da.page.locator('[data-testid="dd-widget"][data-kind="text_note"]')).toContainText(D.size.large);

  // Live preview with the district's real data: the note and the new tile, at desktop and phone width.
  const frame = da.page.frameLocator('[data-testid="preview-frame"]');
  await expect(frame.getByTestId('text-note')).toContainText(NOTE.en, { timeout: 120_000 });
  await expect(frame.getByTestId('kpi')).toHaveCount(6);
  await expect(frame.locator(`[data-testid="kpi"][data-indicator="${NEW_KPI}"]`)).toContainText(en.dashboard.overview.awaitingTile);
  await expect(frame.getByTestId('update-figure')).toHaveCount(0);
  await da.page.getByTestId('preview-phone').click();
  await expect(da.page.getByTestId('preview-phone')).toHaveAttribute('aria-current', 'true');
  const width = await da.page.getByTestId('preview-frame').evaluate((e) => Math.round(e.getBoundingClientRect().width));
  expect(width).toBeLessThanOrEqual(390);
  await expect(frame.getByTestId('text-note')).toBeVisible({ timeout: 120_000 });

  for (const [viewport, size] of VIEWPORTS) {
    for (const locale of LOCALES) {
      await da.page.setViewportSize(size);
      await da.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      await go(da.page, `${designerUrl}?view=${viewport}`);
      await expect(da.page.locator('html')).toHaveAttribute('lang', locale);
      await expect(da.page.frameLocator('[data-testid="preview-frame"]').getByTestId('text-note'))
        .toContainText(locale === 'te' ? NOTE.te : NOTE.en, { timeout: 120_000 });
      await shoot(da.page, '02-designer', viewport, locale);
      await go(da.page, `${designerUrl}?w=${await items(da.page).last().getAttribute('id').then((id) => id!.replace('dd-widget-', ''))}#dd-settings`);
      await expect(da.page.getByTestId('settings-panel')).toBeVisible();
      await shoot(da.page, '03-widget-settings', viewport, locale);
      await go(da.page, `${da.d}/dashboards`);
      await expect(da.page.getByTestId('layout-card')).toHaveCount(2);
      await shoot(da.page, '04-layouts', viewport, locale);
    }
  }
  await da.page.setViewportSize({ width: 1366, height: 900 });
  await da.page.context().addCookies([{ name: 'NEXT_LOCALE', value: 'en', url: ORIGIN }]);

  // Publish with confirmation.
  await go(da.page, designerUrl);
  await da.page.getByTestId('publish').click();
  await expect(da.page.getByTestId('confirm-publish')).toBeVisible();
  await expect(da.page.getByTestId('confirm-publish')).toContainText(D.publish.replaces.replace('{n}', '1'));
  await shoot(da.page, '05-publish-confirm', 'desktop', 'en');
  await da.page.getByLabel(D.publish.note, { exact: true }).fill('Added a KPI tile and the review note');
  await da.page.getByTestId('publish-confirm').click();
  await expect(da.page.getByRole('status').filter({ hasText: D.done.published })).toBeVisible({ timeout: 60_000 });
  await expect(da.page.locator('[data-testid="version"][data-version="2"]')).toHaveAttribute('data-status', 'published');
  await expect(da.page.locator('[data-testid="version"][data-version="1"]')).toHaveAttribute('data-status', 'superseded');
  await expect(da.page.getByTestId('start-draft')).toBeVisible();
  await expect(da.page.getByTestId('move-up')).toHaveCount(0);
  await da.page.context().close();
});

test('the PD sees the new layout at once; restoring version 1 brings back the original page', async ({ browser }) => {
  expect(designerUrl, 'the first test created the variant').not.toBe('');
  const pd = await as(browser, 'pd1');
  expect(pd.d).toBe(`/d/${users().da1!.districtCode}`);
  await go(pd.page, pd.d);
  await expect(pd.page.getByRole('heading', { level: 1, name: overview.name_en })).toBeVisible({ timeout: 120_000 });
  await expect(pd.page.getByTestId('text-note')).toContainText(NOTE.en);
  await expect(pd.page.getByTestId('text-note')).toContainText(NOTE.title);
  await expect(pd.page.getByTestId('kpi')).toHaveCount(6);
  // The note sits between the FNHW table and the new tile, at full width; nothing else changed.
  const order = await pd.page.locator('[data-testid="fnhw"], [data-testid="text-note"], [data-testid="kpi"]').evaluateAll((els) =>
    els.map((e) => e.getAttribute('data-testid')));
  expect(order.slice(-3)).toEqual(['fnhw', 'text-note', 'kpi']);
  await expect(pd.page.getByTestId('awaiting')).toBeVisible();
  await expect(pd.page.getByTestId('targets-board')).toBeVisible();
  // The PD does not design: no nav item, and the designer is refused.
  await expect(pd.page.getByRole('navigation', { name: en.nav.primary }).getByRole('link', { name: en.nav.items.dashboardDesigner })).toHaveCount(0);
  expect((await go(pd.page, `${pd.d}/dashboards`))?.status()).toBe(403);
  for (const locale of LOCALES) {
    await pd.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
    await go(pd.page, pd.d);
    await expect(pd.page.getByTestId('text-note')).toContainText(locale === 'te' ? NOTE.te : NOTE.en);
    await shoot(pd.page, '06-pd-home-designed', 'desktop', locale);
  }
  await pd.page.context().addCookies([{ name: 'NEXT_LOCALE', value: 'en', url: ORIGIN }]);

  // Restore version 1 (with confirmation).
  const da = await as(browser, 'da1');
  await go(da.page, designerUrl);
  await da.page.locator('[data-testid="version"][data-version="1"]').getByTestId('restore').click();
  await expect(da.page.getByTestId('confirm-restore')).toBeVisible();
  await shoot(da.page, '07-restore-confirm', 'desktop', 'en');
  await da.page.getByTestId('restore-confirm').click();
  await expect(da.page.getByRole('status').filter({ hasText: D.done.restored })).toBeVisible({ timeout: 60_000 });
  await expect(da.page.locator('[data-testid="version"][data-version="3"]')).toHaveAttribute('data-status', 'published');
  await expect(da.page.getByTestId('version')).toHaveCount(3);
  await expect(items(da.page)).toHaveCount(10);
  await shoot(da.page, '08-history-restored', 'desktop', 'en');
  await da.page.context().close();

  await go(pd.page, pd.d);
  await expect(pd.page.getByTestId('text-note')).toHaveCount(0);
  await expect(pd.page.getByTestId('kpi')).toHaveCount(5);
  await expect(pd.page.getByTestId('awaiting')).toBeVisible();
  await expect(pd.page.getByTestId('kpi').locator('.kpi-value').first()).toHaveText('—');
  await pd.page.context().close();
});

test('a DPM cannot open or change the designer', async ({ browser }) => {
  const dpm = await as(browser, 'dpm1');
  await go(dpm.page, dpm.d);
  await expect(dpm.page.getByRole('navigation', { name: en.nav.primary }).getByRole('link', { name: en.nav.items.dashboardDesigner })).toHaveCount(0);
  expect((await go(dpm.page, `${dpm.d}/dashboards`))?.status()).toBe(403);
  expect((await go(dpm.page, designerUrl || `${dpm.d}/dashboards/00000000-0000-4000-8000-000000000000`))?.status()).toBe(403);
  await expect(dpm.page.getByText(/dashboards:|42501|22023/)).toHaveCount(0);
  await dpm.page.context().close();
});

// The Telugu catalogue is complete for the designer (the test above draws every screen in Telugu as well).
test('Telugu messages exist for every designer key used on screen', () => {
  expect(Object.keys(te.dashboardDesigner).sort()).toEqual(Object.keys(D).sort());
});
