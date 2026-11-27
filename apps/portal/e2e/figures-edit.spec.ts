import { ORIGIN } from './port';
import { mkdirSync } from 'node:fs';
import { join, resolve } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Browser, type Page } from '@playwright/test';
import te from '../../../packages/i18n/messages/te.json' with { type: 'json' };
import { en, signIn } from './helpers';

/**
 * Editable figures and the collection pattern (owner request 29-Nov-2026; OPEN_DECISIONS #160-#166), on the local
 * stand-in. The District Admin (proj.aggregate.create; District overview since #161) updates a figure from a KPI tile and
 * from a strategic-target card: the form is pointed at the indicator / programme, pre-filled with the value shown now,
 * saving adds a NEW reported row that the dashboard shows at once, and the figure's history lists both rows. A reported
 * row is corrected in place and withdrawn with a reason. The targets board has collapsible groups, "Show all" in place
 * and a remembered cards / table toggle. axe on every redesigned screen; screenshots desktop + phone, en + te into
 * .local/portal-shots/redesign. Users: da1 (District Admin of the first pilot); never pd2 (auth.spec turns on two-step).
 */
test.describe.configure({ mode: 'serial' });
test.setTimeout(600_000);

const D = en.dashboard;
const P = en.programmes;
const C = en.collection;
const SHOTS = process.env.E2E_REDESIGN_SHOTS_DIR ?? resolve(__dirname, '..', '..', '..', '..', '..', 'SERP', '.local', 'portal-shots', 'redesign');
const VIEWPORTS = [['desktop', { width: 1366, height: 900 }], ['phone', { width: 390, height: 844 }]] as const;
const LOCALES = ['en', 'te'] as const;
const today = new Date(Date.now() + 5.5 * 3_600_000).toISOString().slice(0, 10);
const num = (n: number) => new Intl.NumberFormat('en-IN').format(n);
const SOURCE = `${P.figures.new.source} (${en.website.form.english})`;

async function audit(page: Page, label: string) {
  const result = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const bad = result.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical');
  expect(bad.map((v) => `${label}: ${v.id} (${v.impact}) ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)).toEqual([]);
}

async function noSideScroll(page: Page, label: string) {
  expect(await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth), `${label} scrolls sideways`).toBeLessThanOrEqual(1);
}

async function go(page: Page, url: string) {
  return page.goto(url).catch(() => page.goto(url));
}

async function as(browser: Browser, key: string): Promise<{ page: Page; d: string }> {
  const page = await (await browser.newContext()).newPage();
  const u = await signIn(page, key);
  return { page, d: `/d/${u.districtCode}` };
}

let shgFirstUrl = '';
let shgLatestUrl = '';

test('District Admin updates a figure from a KPI tile: pre-filled form, new row shown at once, history of both rows', async ({ browser }) => {
  const da = await as(browser, 'da1');
  await go(da.page, da.d);
  await expect(da.page.getByRole('heading', { level: 1, name: 'District overview' })).toBeVisible();
  const tile = da.page.locator('[data-testid="kpi"][data-indicator="cbo.shg_count"]');
  await expect(tile.getByTestId('update-figure')).toBeVisible();

  // First update: nothing shown yet, so the form starts empty but already pointed at the indicator; as-of is today.
  await tile.getByTestId('update-figure').click();
  await da.page.waitForURL((url) => url.pathname.endsWith('/figures/new'), { timeout: 120_000 });
  await expect(da.page.getByRole('heading', { level: 1, name: P.figures.new.updateTitle })).toBeVisible();
  await expect(da.page.getByTestId('chosen-indicator')).toHaveText('Self Help Groups');
  const form = da.page.getByTestId('figure-form');
  await expect(form.locator('[name="asOf"]')).toHaveValue(today);
  if (await da.page.getByTestId('current-none').count() === 0) {
    // Another spec may have recorded this figure already: then the value starts pre-filled.
    await expect(form.locator('[name="value"]')).not.toHaveValue('');
  }
  await form.getByLabel(P.figures.new.value, { exact: true }).fill('1234');
  await form.getByLabel(SOURCE, { exact: true }).fill('E2E: DRDA SHG register, first update');
  await form.getByRole('button', { name: P.figures.new.save }).click();
  await expect(da.page.getByRole('status').filter({ hasText: P.figures.done.created })).toBeVisible();
  await expect(da.page.getByTestId('figure-trust')).toHaveText(D.trust.reported);
  await expect(da.page.getByTestId('figure-value')).toHaveText(num(1234));
  await expect(da.page.getByTestId('figure-shown')).toBeVisible();
  shgFirstUrl = da.page.url().split('?')[0]!;

  // Back to the dashboard: the tile shows the new value at once, with its Reported badge.
  await da.page.getByTestId('back-from').click();
  await expect(tile.locator('.kpi-value')).toHaveText(num(1234));
  await expect(tile.locator('.trust')).toContainText(D.trust.reported);

  // Second update from the tile: the form shows the current value and starts with it.
  await tile.getByTestId('update-figure').click();
  await da.page.waitForURL((url) => url.pathname.endsWith('/figures/new'), { timeout: 120_000 });
  await expect(da.page.getByTestId('current-value')).toHaveText(num(1234));
  await expect(form.locator('[name="value"]')).toHaveValue('1234');
  await form.getByLabel(P.figures.new.value, { exact: true }).fill('1250');
  await form.getByLabel(SOURCE, { exact: true }).fill('E2E: DRDA SHG register, second update');
  await form.getByRole('button', { name: P.figures.new.save }).click();
  await expect(da.page.getByRole('status').filter({ hasText: P.figures.done.created })).toBeVisible();
  shgLatestUrl = da.page.url().split('?')[0]!;

  // History: both rows, newest first; the newest is the one shown.
  const history = da.page.getByTestId('figure-history').getByTestId('history-row');
  await expect(history).toHaveCount(2);
  await expect(history.nth(0).getByTestId('history-value')).toHaveText(num(1250));
  await expect(history.nth(0)).toHaveAttribute('data-shown', 'true');
  await expect(history.nth(1).getByTestId('history-value')).toHaveText(num(1234));
  await go(da.page, da.d);
  await expect(tile.locator('.kpi-value')).toHaveText(num(1250));
});

test('District Admin updates a strategic-target card (pair: target + achieved), sees it on the card and in the history', async ({ browser }) => {
  const da = await as(browser, 'da1');
  const NAME = 'Mini Rice Mills';
  const board = () => da.page.getByTestId('targets-board');
  const card = () => board().getByTestId('target-card').filter({ hasText: NAME });
  await go(da.page, da.d);
  await board().getByTestId('targets-search').fill(NAME);
  await expect(card()).toHaveCount(1);
  await card().getByTestId('update-figure').click();
  await da.page.waitForURL((url) => url.pathname.endsWith('/figures/new'), { timeout: 120_000 });
  await expect(da.page.getByTestId('chosen-breakdown')).toContainText(NAME);
  const form = da.page.getByTestId('figure-form');
  await expect(form.getByLabel(P.figures.new.programme)).toHaveValue(/farm\./);
  await form.getByLabel('Identified', { exact: true }).fill('20');
  await form.getByLabel('Achieved', { exact: true }).fill('5');
  await form.getByLabel(SOURCE, { exact: true }).fill('E2E: DRDA livelihoods register');
  await form.getByRole('button', { name: P.figures.new.save }).click();
  await expect(da.page.getByRole('status').filter({ hasText: P.figures.done.created })).toBeVisible();

  await go(da.page, da.d);
  await board().getByTestId('targets-search').fill(NAME);
  await expect(card().locator('.col-card-value')).toContainText('5');
  await expect(card()).toContainText('25%');
  // Update again from the card: both fields start with the values shown now.
  await card().getByTestId('update-figure').click();
  await da.page.waitForURL((url) => url.pathname.endsWith('/figures/new'), { timeout: 120_000 });
  await expect(form.locator('[name="targetValue"]')).toHaveValue('20');
  await expect(form.locator('[name="achievedValue"]')).toHaveValue('5');
  await form.getByLabel('Achieved', { exact: true }).fill('8');
  await form.getByLabel(SOURCE, { exact: true }).fill('E2E: DRDA livelihoods register, later count');
  await form.getByRole('button', { name: P.figures.new.save }).click();
  await expect(da.page.getByTestId('figure-history').getByTestId('history-row')).toHaveCount(2);
  await go(da.page, da.d);
  await board().getByTestId('targets-search').fill(NAME);
  await expect(card()).toContainText('40%');
  await expect(card().locator('.trust')).toContainText(D.trust.reported);
});

test('a reported figure is corrected in place, then withdrawn with a reason; the dashboard falls back to the earlier row', async ({ browser }) => {
  const da = await as(browser, 'da1');
  await go(da.page, shgLatestUrl);
  await expect(da.page.getByTestId('own-figure')).toBeVisible();
  await da.page.getByTestId('correct-section').locator('summary').click();
  const correct = da.page.getByTestId('correct-form');
  await expect(correct.locator('[name="value"]')).toHaveValue('1250');
  await expect(correct.locator(`[name="sourceNoteEn"]`)).toHaveValue('E2E: DRDA SHG register, second update');
  await correct.getByLabel(P.figures.new.value, { exact: true }).fill('1260');
  await correct.getByRole('button', { name: P.figures.detail.correctSave }).click();
  await expect(da.page.getByRole('status').filter({ hasText: P.figures.done.corrected })).toBeVisible();
  await expect(da.page.getByTestId('figure-value')).toHaveText(num(1260));
  await expect(da.page.getByTestId('figure-trust')).toHaveText(D.trust.reported);

  await da.page.getByTestId('withdraw-section').locator('summary').click();
  const withdraw = da.page.getByTestId('withdraw-form');
  await withdraw.getByRole('button', { name: P.figures.detail.withdraw }).click();
  await expect(withdraw.locator('#f-reason-error')).toBeVisible();
  await withdraw.getByLabel(P.figures.detail.withdrawReason).fill('E2E: counted the same SHGs twice');
  await withdraw.getByRole('button', { name: P.figures.detail.withdraw }).click();
  await expect(da.page.getByRole('status').filter({ hasText: P.figures.done.withdrawn })).toBeVisible();
  await expect(da.page.getByTestId('figure-withdrawn')).toBeVisible();
  await expect(da.page.getByTestId('figure-history').locator('[data-status="inactive"]')).toHaveCount(1);
  await go(da.page, da.d);
  await expect(da.page.locator('[data-testid="kpi"][data-indicator="cbo.shg_count"] .kpi-value')).toHaveText(num(1234));
  await go(da.page, shgFirstUrl);
  await expect(da.page.getByTestId('figure-shown')).toBeVisible();
});

test('targets board: collapsible groups, "Show all" in place, remembered cards / table view', async ({ browser }) => {
  const da = await as(browser, 'da1');
  await go(da.page, `${da.d}/targets`);
  const groups = da.page.getByTestId('targets-group');
  await expect(groups).toHaveCount(2);
  const farm = groups.nth(0);
  const nonfarm = groups.nth(1);
  const toggle = nonfarm.getByTestId('targets-group-toggle');
  await expect(toggle).toHaveAttribute('aria-expanded', 'true');
  await toggle.click();
  await expect(toggle).toHaveAttribute('aria-expanded', 'false');
  await expect(nonfarm.getByTestId('target-card')).toHaveCount(0);
  await toggle.press('Enter');
  await expect(toggle).toHaveAttribute('aria-expanded', 'true');

  await expect(farm.getByTestId('target-card')).toHaveCount(12);
  await farm.getByRole('button', { name: C.showAll.replace('{n}', '34') }).click();
  await expect(farm.getByTestId('target-card')).toHaveCount(34);
  await farm.getByRole('button', { name: C.showFewer }).click();
  await expect(farm.getByTestId('target-card')).toHaveCount(12);

  // Filter chips and sort.
  await da.page.getByTestId('targets').locator('[data-facet="state"][data-value="none"]').click();
  await expect(da.page.getByTestId('targets-count')).not.toHaveText(C.showing.replace('{n}', '51').replace('{total}', '51'));
  await da.page.getByRole('button', { name: C.clear }).first().click();
  await da.page.getByTestId('targets-sort').selectOption('name');
  const names = await farm.locator('.col-card-title').evaluateAll((els) => els.map((e) => (e.firstChild?.textContent ?? '').trim()));
  expect(names).toEqual([...names].sort((a, b) => a.localeCompare(b, 'en', { numeric: true })));

  // Cards / table: the choice is remembered in this browser.
  await da.page.getByTestId('targets-view-table').click();
  await expect(farm.getByTestId('targets-table')).toBeVisible();
  await da.page.reload();
  await expect(da.page.getByTestId('targets-group').nth(0).getByTestId('targets-table')).toBeVisible();
  await da.page.getByTestId('targets-view-cards').click();
  await expect(da.page.getByTestId('targets-group').nth(0).getByTestId('target-card').first()).toBeVisible();
});

const SCREENS = [
  ['01-dashboard', ''], ['02-targets', '/targets'], ['03-figures', '/figures'], ['04-schemes', '/schemes'],
  ['05-institutions', '/institutions/list/shg'], ['06-chc-centres', '/chc/centres'], ['07-ifc-clusters', '/ifc/clusters'],
  ['08-projects', '/projects'], ['09-entrepreneurs', '/entrepreneurs'], ['10-market-lots', '/market/lots'],
  ['11-website-offices', '/website/offices'], ['12-website-updates', '/website/updates'], ['13-staff', '/staff'],
] as const;

for (const [viewport, size] of VIEWPORTS) {
  for (const locale of LOCALES) {
    test(`axe and screenshots: redesigned screens (${viewport}, ${locale})`, async ({ browser }) => {
      test.setTimeout(1_200_000);
      mkdirSync(SHOTS, { recursive: true });
      const da = await as(browser, 'da1');
      await da.page.setViewportSize(size);
      await da.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      const T = locale === 'te' ? te : en;
      for (const [name, path] of SCREENS) {
        const res = await go(da.page, `${da.d}${path}`);
        if (res?.status() !== 200) continue; // a section the District Admin may not open (403) is not part of this set
        await expect(da.page.locator('html')).toHaveAttribute('lang', locale);
        await da.page.waitForLoadState('networkidle');
        await audit(da.page, `${name} ${viewport} ${locale}`);
        if (viewport === 'phone') await noSideScroll(da.page, `${name} ${viewport} ${locale}`);
        await da.page.screenshot({ path: join(SHOTS, `${name}-${viewport}-${locale}.png`), fullPage: true });
      }
      // The figure page with its history, correct and withdraw sections, and the pre-filled update form.
      await go(da.page, shgFirstUrl || `${da.d}/figures`);
      await da.page.waitForLoadState('networkidle');
      await audit(da.page, `figure ${viewport} ${locale}`);
      await da.page.screenshot({ path: join(SHOTS, `14-figure-history-${viewport}-${locale}.png`), fullPage: true });
      await go(da.page, `${da.d}/figures/new?indicator=cbo.shg_count&from=${encodeURIComponent(da.d)}`);
      await expect(da.page.getByTestId('figure-form')).toBeVisible();
      await expect(da.page.getByRole('heading', { level: 1, name: T.programmes.figures.new.updateTitle })).toBeVisible();
      await audit(da.page, `update form ${viewport} ${locale}`);
      await da.page.screenshot({ path: join(SHOTS, `15-figure-update-${viewport}-${locale}.png`), fullPage: true });
      if (viewport === 'phone') {
        // The toolbar folds into a Filters panel on phones.
        await go(da.page, `${da.d}/targets`);
        const filters = da.page.getByRole('button', { name: T.collection.filters, exact: true });
        await expect(filters).toHaveAttribute('aria-expanded', 'false');
        await filters.click();
        await expect(filters).toHaveAttribute('aria-expanded', 'true');
        await audit(da.page, `targets filters open ${locale}`);
        await da.page.screenshot({ path: join(SHOTS, `16-targets-filters-${viewport}-${locale}.png`), fullPage: false });
      }
      await da.page.context().close();
    });
  }
}
