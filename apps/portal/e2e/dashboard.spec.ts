import { ORIGIN } from './port';
import { mkdirSync } from 'node:fs';
import { join, resolve } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Browser, type Page } from '@playwright/test';
import te from '../../../packages/i18n/messages/te.json' with { type: 'json' };
import reference from '../../../supabase/seed/data/reference_serp.json' with { type: 'json' };
import { en, signIn, users } from './helpers';

/**
 * PD dashboard slice 1 end to end on the local stand-in (ADR-22), per role: the PD of the pilot that has SERP reference
 * figures gets the District overview with trust badges, the strategic-targets board and drill-through to the source row;
 * the PD of the pilot without reference figures gets the designed "awaiting DRDA data" state (nothing borrowed); a DPM
 * records a reported figure, cannot verify it, and the PD verifies it; other roles and districts see only what they may.
 * axe on every screen; screenshots desktop + phone, en + te. Expected numbers come from the reference data file, never
 * typed here. Pilots by configuration order: pd1 = first pilot (no reference data), pd2 = second pilot (reference data).
 */
test.describe.configure({ mode: 'serial' });
test.setTimeout(300_000);

const D = en.dashboard;
const P = en.programmes;
const SHOTS = process.env.E2E_SHOTS_DIR ?? resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'pd-dashboard');
const VIEWPORTS = [['desktop', { width: 1366, height: 900 }], ['phone', { width: 390, height: 844 }]] as const;
const LOCALES = ['en', 'te'] as const;

/** The reference value of an indicator for the district column of the data file (the one scope with an LGD code). */
const districtScope = Object.entries(reference.scopes).find(([, lgd]) => lgd !== null)![0];
function refValue(indicator: string): number {
  // The dashboard capture first (it is what the tile shows when two SERP sources disagree), then any capture.
  const sections = [...reference.sections].sort((x, y) => Number(y.capture === 'pd_dashboard') - Number(x.capture === 'pd_dashboard'));
  for (const section of sections) {
    for (const row of section.rows as Record<string, unknown>[]) {
      if ((row.indicator ?? (section as { indicator?: string }).indicator) === indicator && typeof row[districtScope] === 'number') return row[districtScope] as number;
    }
  }
  throw new Error(`no reference value for ${indicator}`);
}
const num = (n: number) => new Intl.NumberFormat('en-IN').format(n);
const day = (iso: string) => new Intl.DateTimeFormat('en-IN', { dateStyle: 'medium', timeZone: 'Asia/Kolkata' }).format(new Date(`${iso}T00:00:00Z`));
const REF_BADGE = `${D.trust.reference} · ${D.sources.serp_pd_dashboard} · ${day(reference.captured_on)}`;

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

test('PD with SERP reference figures: District overview, trust badges, board, drill-through to the source row', async ({ browser }) => {
  const pd = await as(browser, 'pd2');
  await go(pd.page, pd.d);
  await expect(pd.page.getByRole('heading', { level: 1, name: 'District overview' })).toBeVisible();
  await expect(pd.page.getByTestId('awaiting')).toHaveCount(0);
  // Five KPI tiles from configuration; the SHG tile shows the reference value with its badge and a state line.
  await expect(pd.page.getByTestId('kpi')).toHaveCount(5);
  const shg = pd.page.locator('[data-testid="kpi"][data-indicator="cbo.shg_count"]');
  await expect(shg.locator('.kpi-value')).toHaveText(num(refValue('cbo.shg_count')));
  await expect(shg.locator('.trust')).toHaveText(REF_BADGE);
  await expect(shg).toContainText(D.overview.state.replace(' {value}', ''));
  await expect(shg).toContainText(D.overview.sourcesDisagree);
  // Entrepreneurs tile: grounded of identified.
  const ent = pd.page.locator('[data-testid="kpi"][data-indicator="ent.grounded"]');
  await expect(ent.locator('.kpi-value')).toHaveText(num(refValue('ent.grounded')));
  await expect(ent).toContainText(num(refValue('ent.identified')));

  // Strategic-targets board: 8 rows on the dashboard, "View all", tabs and sort as links (no script needed).
  const board = pd.page.getByTestId('targets-board');
  await expect(board.getByTestId('targets-table').locator('tbody tr')).toHaveCount(8);
  await expect(board.getByRole('link', { name: D.board.viewAll.replace('{n}', '34') })).toBeVisible();
  await board.getByRole('link', { exact: true, name: D.board.sort.name }).click();
  await expect(pd.page).toHaveURL(/sort=name/);
  const names = await board.getByTestId('targets-table').locator('tbody th').evaluateAll((ths) => ths.map((t) => (t.firstChild?.textContent ?? '').trim()));
  expect(names).toEqual([...names].sort((a, b) => a.localeCompare(b, 'en')));
  await board.getByRole('link', { name: /^Non-farm \(17\)$/ }).click();
  await expect(pd.page).toHaveURL(/tab=strategic_target\.nonfarm/);
  await expect(board.getByTestId('targets-table').locator('tbody tr')).toHaveCount(8);
  await expect(pd.page.getByTestId('credit-table')).toContainText('Bank Linkage');
  await expect(pd.page.getByTestId('fnhw')).toContainText(num(refValue('fnhw.total_registered')));
  await expect(pd.page.getByTestId('sector-table').locator('tbody tr')).toHaveCount(8);

  // Drill-through: the tile's source row, read-only.
  await shg.getByRole('link', { name: D.overview.viewSource }).click();
  await expect(pd.page).toHaveURL(/\/figures\/[0-9a-f-]{36}$/);
  await expect(pd.page.getByTestId('figure-trust')).toHaveText(D.trust.reference);
  await expect(pd.page.getByTestId('figure-source')).toContainText('SERP dashboard (serp.ap.gov.in)');
  await expect(pd.page.getByTestId('reference-readonly')).toBeVisible();
  await expect(pd.page.getByRole('button', { name: P.figures.detail.verify })).toHaveCount(0);

  // Full board and the figures list (district and state); the PD may not record figures.
  await go(pd.page, `${pd.d}/targets`);
  await expect(pd.page.getByTestId('targets-table').locator('tbody tr')).toHaveCount(34);
  await go(pd.page, `${pd.d}/figures`);
  await expect(pd.page.getByTestId('figure-table').locator('tbody tr').first()).toBeVisible();
  await expect(pd.page.getByRole('link', { name: P.figures.record })).toHaveCount(0);
  await go(pd.page, `${pd.d}/figures?scope=state`);
  await expect(pd.page.getByTestId('figure-table')).toContainText(P.figures.quality.sources_disagree);
  expect((await go(pd.page, `${pd.d}/figures/new`))?.status()).toBe(403);
});

test('PD without reference figures: designed "awaiting DRDA data" state, no borrowed numbers (screenshots)', async ({ browser }) => {
  mkdirSync(SHOTS, { recursive: true });
  const pd = await as(browser, 'pd1');
  await go(pd.page, pd.d);
  await expect(pd.page.getByTestId('awaiting')).toBeVisible();
  const tiles = pd.page.getByTestId('kpi');
  await expect(tiles).toHaveCount(5);
  await expect(tiles.locator('.kpi-value').first()).toHaveText('—');
  await expect(tiles.first()).toContainText(D.overview.awaitingTile);
  // The other pilot's numbers are never shown here.
  await expect(pd.page.locator('main')).not.toContainText(num(refValue('cbo.shg_count')));
  await expect(pd.page.locator('main')).not.toContainText(num(refValue('fnhw.total_registered')));
  await expect(pd.page.getByTestId('targets-board')).toContainText(D.board.noFigures);
  for (const [viewport, size] of VIEWPORTS) {
    for (const locale of LOCALES) {
      await pd.page.setViewportSize(size);
      await pd.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      await go(pd.page, pd.d);
      await expect(pd.page.locator('html')).toHaveAttribute('lang', locale);
      await expect(pd.page.getByTestId('awaiting')).toBeVisible();
      await shoot(pd.page, '09-dashboard-awaiting', viewport, locale);
    }
  }
});

test('DPM records a reported figure (never pre-filled) and cannot verify it; the PD verifies it', async ({ browser }) => {
  const dpm = await as(browser, 'dpm1');
  // No PD template for the DPM: the honest empty state, with the new sections in "What you can do now".
  await go(dpm.page, dpm.d);
  await expect(dpm.page.getByRole('heading', { level: 2, name: en.dashboard.emptyTitle })).toBeVisible();
  await expect(dpm.page.getByRole('navigation', { name: en.nav.primary }).getByRole('link', { exact: true, name: P.nav.figures })).toBeVisible();

  await go(dpm.page, `${dpm.d}/figures/new`);
  await dpm.page.getByLabel(P.figures.new.indicator, { exact: true }).selectOption({ label: 'Strategic target' });
  await dpm.page.getByRole('button', { name: P.figures.new.continue }).click();
  await expect(dpm.page.getByTestId('chosen-indicator')).toHaveText('Strategic target');
  const form = dpm.page.getByTestId('figure-form');
  // Nothing is pre-filled.
  for (const name of ['targetValue', 'achievedValue', 'asOf', 'sourceNoteEn']) await expect(form.locator(`[name="${name}"]`)).toHaveValue('');
  // Submitting empty shows field errors and saves nothing.
  await form.getByRole('button', { name: P.figures.new.save }).click();
  await expect(form.getByRole('alert')).toContainText(P.errors.invalid);
  await expect(form.locator('#f-sourceNoteEn-error')).toHaveText(P.validation.required);
  const today = new Date(Date.now() + 5.5 * 3_600_000).toISOString().slice(0, 10);
  await form.getByLabel(P.figures.new.programme).selectOption({ label: 'Mini Dairy Units' });
  await form.getByLabel('Identified', { exact: true }).fill('40');
  await form.getByLabel('Achieved', { exact: true }).fill('12');
  await form.getByLabel(P.figures.new.asOf, { exact: true }).fill(today);
  await form.getByLabel(`${P.figures.new.source} (${en.website.form.english})`, { exact: true }).fill('E2E test: DRDA livelihoods register');
  await form.getByRole('button', { name: P.figures.new.save }).click();
  await expect(dpm.page.getByRole('status').filter({ hasText: P.figures.done.created })).toBeVisible();
  await expect(dpm.page.getByTestId('figure-trust')).toHaveText(D.trust.reported);
  await expect(dpm.page.getByTestId('own-figure')).toBeVisible();
  await expect(dpm.page.getByRole('button', { name: P.figures.detail.verify })).toHaveCount(0);
  const figureUrl = dpm.page.url();
  await shoot(dpm.page, '10-figure-reported-own', 'desktop', 'en');

  const pd = await as(browser, 'pd1');
  await go(pd.page, figureUrl);
  await shoot(pd.page, '11-figure-verify', 'desktop', 'en');
  await pd.page.getByRole('button', { name: P.figures.detail.verify }).click();
  await expect(pd.page.getByRole('status').filter({ hasText: P.figures.done.verified })).toBeVisible();
  await expect(pd.page.getByTestId('figure-trust')).toHaveText(D.trust.verified);
  // The dashboard now shows the district's own verified figure in the board, with its badge.
  await go(pd.page, pd.d);
  await expect(pd.page.getByTestId('awaiting')).toHaveCount(0);
  const row = pd.page.getByTestId('targets-board').locator('tbody tr').filter({ hasText: 'Mini Dairy Units' });
  await expect(row.locator('.trust')).toHaveText(`${D.trust.verified} · ${D.sources.portal} · ${day(today)}`);
});

test('access: other district, record and verify rights, roles without a template', async ({ browser }) => {
  const other = users().pd2!.districtCode;
  const dpm = await as(browser, 'dpm1');
  expect((await go(dpm.page, `/d/${other}/figures`))?.status()).toBe(403);
  expect((await go(dpm.page, `/d/${other}/targets`))?.status()).toBe(403);
  const apm = await as(browser, 'apm1');
  expect((await go(apm.page, `${apm.d}/figures`))?.status()).toBe(200);
  expect((await go(apm.page, `${apm.d}/figures/new`))?.status()).toBe(403);
  const da = await as(browser, 'da1');
  await go(da.page, da.d);
  await expect(da.page.getByRole('heading', { level: 2, name: en.dashboard.emptyTitle })).toBeVisible();
  expect((await go(da.page, `${da.d}/figures/new`))?.status()).toBe(200);
  // A refused step shows a plain message, never the SQL text.
  await expect(da.page.getByText(/figures:|42501|22023/)).toHaveCount(0);
});

const SCREENS = [
  ['01-dashboard', ''], ['02-dashboard-nonfarm-az', '?tab=strategic_target.nonfarm&sort=name'], ['03-targets', '/targets'],
  ['04-figures', '/figures'], ['05-figures-state', '/figures?scope=state&category=cbo'],
] as const;

for (const [viewport, size] of VIEWPORTS) {
  for (const locale of LOCALES) {
    test(`axe and screenshots: every dashboard and figures screen (${viewport}, ${locale})`, async ({ browser }) => {
      test.setTimeout(900_000); // first visits compile each route in `next dev`
      mkdirSync(SHOTS, { recursive: true });
      const pd = await as(browser, 'pd2');
      await pd.page.setViewportSize(size);
      await pd.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      const T = locale === 'te' ? te : en;
      for (const [name, path] of SCREENS) {
        await go(pd.page, `${pd.d}${path}`);
        await expect(pd.page.locator('html')).toHaveAttribute('lang', locale);
        await expect(pd.page.getByRole('heading', { level: 1 })).toBeVisible();
        await shoot(pd.page, name, viewport, locale);
      }
      // The source row of the first KPI tile.
      await go(pd.page, pd.d);
      const href = await pd.page.getByTestId('kpi').first().getByRole('link', { name: T.dashboard.overview.viewSource }).getAttribute('href');
      await go(pd.page, href!);
      await expect(pd.page.getByTestId('figure-facts')).toBeVisible();
      await shoot(pd.page, '06-figure-reference', viewport, locale);

      // Recording screens (a role with proj.aggregate.create): step 1 and step 2.
      const dpm = await as(browser, 'dpm1');
      await dpm.page.setViewportSize(size);
      await dpm.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      await go(dpm.page, `${dpm.d}/figures/new`);
      await expect(dpm.page.locator('html')).toHaveAttribute('lang', locale);
      await shoot(dpm.page, '07-figure-new', viewport, locale);
      await dpm.page.getByLabel(T.programmes.figures.new.indicator, { exact: true }).selectOption({ index: 1 });
      await dpm.page.getByRole('button', { name: T.programmes.figures.new.continue }).click();
      await expect(dpm.page.getByTestId('figure-form')).toBeVisible();
      await shoot(dpm.page, '08-figure-new-step2', viewport, locale);
      await dpm.page.context().close();
      await pd.page.context().close();
    });
  }
}
