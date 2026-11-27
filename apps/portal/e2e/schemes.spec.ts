import { ORIGIN } from './port';
import { mkdirSync } from 'node:fs';
import { isAbsolute, join, resolve } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect as baseExpect, test, type Browser, type Page } from '@playwright/test';
import te from '../../../packages/i18n/messages/te.json' with { type: 'json' };
import programmesFile from '../../../supabase/seed/data/programmes.json' with { type: 'json' };
import { en, signIn, users } from './helpers';

/**
 * Scheme catalogue, district programmes and targets slice 1 end to end on the local stand-in (ADR-22), per role: the
 * District Admin enables a scheme for the district (delegated programme.enable); the DPM sets a district and a mandal
 * target in two steps (nothing pre-filled) and records a figure that becomes the achievement (never typed); the DPM
 * cannot verify its own target, the PD verifies it, a change puts it back to Reported; the APM reads the district and
 * own-mandal targets only and cannot set; the strategic-targets board shows the district target next to the SERP
 * figures; the Super Admin edits the state master; other districts and missing rights are access denied. axe on every
 * screen; screenshots desktop + phone, en + te. The scheme comes from the registry data file, never typed here.
 */
test.describe.configure({ mode: 'serial' });
const expect = baseExpect.configure({ timeout: 60_000 });
test.setTimeout(900_000); // first visits compile each route in `next dev`; other worktrees build on the same machine

const S = en.schemes;
const P = en.programmes;
const D = en.dashboard;
const SHOTS_ENV = process.env.E2E_SHOTS_DIR;
const SHOTS = SHOTS_ENV ? (isAbsolute(SHOTS_ENV) ? SHOTS_ENV : resolve(SHOTS_ENV)) : resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'schemes');
const VIEWPORTS = [['desktop', { width: 1366, height: 900 }], ['phone', { width: 390, height: 844 }]] as const;
const LOCALES = ['en', 'te'] as const;
const stamp = Date.now();

// A farm strategic target whose name is confirmed and that no other spec records figures for (registry order).
const scheme = programmesFile.programmes.filter((p) => p.category === 'strategic_target.farm' && p.name_confirmed)[1]!;
const CODE = scheme.code;
const NAME = scheme.name_en;
const todayIST = () => new Date(Date.now() + 5.5 * 3_600_000).toISOString().slice(0, 10);
const fyOf = (iso: string) => {
  const y = Number(iso.slice(0, 4));
  const start = Number(iso.slice(5, 7)) >= 4 ? y : y - 1;
  return `${start}-${String((start + 1) % 100).padStart(2, '0')}`;
};
const FY = fyOf(todayIST());
const num = (n: number) => new Intl.NumberFormat('en-IN').format(n);

async function audit(page: Page, label: string) {
  const result = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const bad = result.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical');
  expect(bad.map((v) => `${label}: ${v.id} (${v.impact}) ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)).toEqual([]);
}

async function noSideScroll(page: Page, label: string) {
  expect(await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth), `${label} scrolls sideways`).toBeLessThanOrEqual(1);
}

async function as(browser: Browser, key: string): Promise<{ page: Page; d: string }> {
  const page = await (await browser.newContext()).newPage();
  const u = await signIn(page, key);
  return { page, d: `/d/${u.districtCode ?? users().dpm1!.districtCode}` };
}

const go = async (page: Page, path: string) => page.goto(path).catch(() => page.goto(path));
const bi = (page: Page, label: string, lang: 'English' | 'Telugu') =>
  page.getByLabel(`${label} (${lang === 'English' ? en.website.form.english : en.website.form.telugu})`, { exact: true });
const ok = (page: Page, text: string) => expect(page.getByRole('status').filter({ hasText: text })).toBeVisible();

let targetUrl = '';

test('catalogue: every scheme as data, filters, "Not supplied by SERP yet"; District Admin enables a scheme', async ({ browser }) => {
  const da = await as(browser, 'da1');
  await go(da.page, `${da.d}/schemes`);
  await expect(da.page.getByRole('heading', { level: 1, name: S.catalogue.title })).toBeVisible();
  await expect(da.page.getByRole('navigation', { name: en.nav.primary }).getByRole('link', { exact: true, name: S.nav.catalogue })).toBeVisible();
  await expect(da.page.getByTestId('scheme-count')).toHaveText(`${programmesFile.programmes.length} schemes`);
  // No sector is seeded (SCHEME_CATALOGUE does not state it): "Not supplied" matches every scheme, a sector none.
  await go(da.page, `${da.d}/schemes?sector=none`);
  await expect(da.page.getByTestId('scheme-count')).toHaveText(`${programmesFile.programmes.length} schemes`);
  await go(da.page, `${da.d}/schemes?sector=livestock`);
  await expect(da.page.getByRole('status').filter({ hasText: S.catalogue.empty })).toBeVisible();
  await go(da.page, `${da.d}/schemes?q=${encodeURIComponent(NAME)}`);
  const row = da.page.locator(`[data-testid="scheme-card"][data-scheme="${CODE}"]`);
  await expect(row).toContainText(S.run.none);
  await expect(row).toContainText(S.notSupplied);
  await row.getByRole('link', { exact: true, name: NAME }).click();
  await expect(da.page.getByRole('heading', { level: 1, name: NAME })).toBeVisible();
  await expect(da.page.getByTestId('scheme-stages').locator('li')).toHaveCount(2);
  await expect(da.page.getByTestId('scheme-facts')).toContainText(S.notSupplied);
  // DA does not set targets (no "Set a target") until the scheme runs; enabling needs a reason.
  const form = da.page.getByTestId('district-form');
  await form.getByLabel(S.district.statusOption.enabled).check();
  await form.getByRole('button', { name: S.district.save }).click();
  await expect(form.locator('#f-noteEn-error')).toHaveText(S.validation.required);
  await form.getByLabel(S.district.note, { exact: true }).fill(`E2E ${stamp}: DRDA order to run the scheme`);
  await form.getByRole('button', { name: S.district.save }).click();
  await ok(da.page, S.done.enabled);
  await expect(da.page.getByTestId('run-status')).toHaveText(S.run.enabled);
  // The District Admin reads the state master view? No: it needs proj.programme.manage.
  expect((await go(da.page, `${da.d}/schemes/catalogue`))?.status()).toBe(403);
  await expect(da.page.getByRole('heading', { name: en.common.accessDeniedTitle })).toBeVisible();
  await da.page.context().close();
});

test('DPM sets a district and a mandal target in two steps; achievement comes from a recorded figure, never typed', async ({ browser }) => {
  const mandal = users().apm1!.scopeName!;
  const dpm = await as(browser, 'dpm1');
  const base = `${dpm.d}/schemes/${CODE}`;
  await go(dpm.page, base);
  await expect(dpm.page.getByText(S.district.readOnly)).toBeVisible(); // DPM does not enable schemes
  await dpm.page.getByRole('link', { name: S.targets.set }).click();
  await expect(dpm.page.getByRole('heading', { level: 1, name: S.targets.new.title })).toBeVisible();
  await dpm.page.getByLabel(S.targets.new.place, { exact: true }).selectOption('district');
  await dpm.page.getByRole('button', { name: S.targets.new.continue }).click();
  const form = dpm.page.getByTestId('target-form');
  // Nothing is pre-filled; an empty submit saves nothing.
  for (const name of ['value', 'sourceNoteEn', 'sourceNoteTe']) await expect(form.locator(`[name="${name}"]`)).toHaveValue('');
  await form.getByRole('button', { name: S.targets.form.save }).click();
  await expect(form.getByRole('alert')).toContainText(S.errors.invalid);
  await form.getByLabel(S.targets.form.value, { exact: true }).fill('12.5');
  await bi(dpm.page, S.targets.form.source, 'English').fill(`E2E ${stamp}: action plan letter`);
  await form.getByRole('button', { name: S.targets.form.save }).click();
  await expect(form.locator('#f-value-error')).toHaveText(S.validation.whole); // a count target is whole
  await form.getByLabel(S.targets.form.value, { exact: true }).fill('120');
  await form.getByRole('button', { name: S.targets.form.save }).click();
  await ok(dpm.page, S.done.set);
  await expect(dpm.page.getByTestId('target-trust')).toHaveText(D.trust.reported);
  await expect(dpm.page.getByTestId('own-target')).toBeVisible();
  await expect(dpm.page.getByRole('button', { name: S.targets.detail.verify })).toHaveCount(0);
  targetUrl = new URL(dpm.page.url()).pathname;

  // A second target for the same place and period is refused: the form points to the existing one.
  await go(dpm.page, `${base}/targets/new?fy=${FY}&quarter=&place=district`);
  await expect(dpm.page.getByText(S.targets.new.exists)).toBeVisible();
  // A mandal target.
  await go(dpm.page, `${base}/targets/new`);
  await dpm.page.getByLabel(S.targets.new.year, { exact: true }).selectOption(FY);
  await dpm.page.getByLabel(S.targets.new.place, { exact: true }).selectOption({ label: mandal });
  await dpm.page.getByRole('button', { name: S.targets.new.continue }).click();
  await dpm.page.getByTestId('target-form').getByLabel(S.targets.form.value, { exact: true }).fill('40');
  await bi(dpm.page, S.targets.form.source, 'English').fill(`E2E ${stamp}: mandal split`);
  await dpm.page.getByTestId('target-form').getByRole('button', { name: S.targets.form.save }).click();
  await ok(dpm.page, S.done.set);

  // Achievement: a figure of the scheme's measure recorded on /figures (the aggregate figures screen).
  await go(dpm.page, `${dpm.d}/figures/new`);
  await dpm.page.getByLabel(P.figures.new.indicator, { exact: true }).selectOption({ label: 'Strategic target' });
  await dpm.page.getByRole('button', { name: P.figures.new.continue }).click();
  const fig = dpm.page.getByTestId('figure-form');
  await fig.getByLabel(P.figures.new.programme).selectOption({ label: NAME });
  await fig.getByLabel('Identified', { exact: true }).fill('150');
  await fig.getByLabel('Achieved', { exact: true }).fill('30');
  await fig.getByLabel(P.figures.new.asOf, { exact: true }).fill(todayIST());
  await fig.getByLabel(`${P.figures.new.source} (${en.website.form.english})`, { exact: true }).fill(`E2E ${stamp}: DRDA register`);
  await fig.getByRole('button', { name: P.figures.new.save }).click();
  await ok(dpm.page, P.figures.done.created);

  await go(dpm.page, base);
  const district = dpm.page.getByTestId('place-table').locator('tr[data-place="district"]');
  await expect(district).toContainText(num(120));
  await expect(district).toContainText(num(30));
  await expect(district).toContainText('25%');
  await expect(district.locator('.trust').first()).toHaveText(D.trust.reported);
  await expect(dpm.page.getByTestId('place-table').locator('tbody tr')).toHaveCount(2);
  await expect(dpm.page.getByTestId('place-table')).toContainText(mandal);
  // The strategic-targets board shows the district target next to the SERP / district figures.
  await go(dpm.page, `${dpm.d}/targets`);
  // Each programme is a card; its district target links to the target record (Change).
  const card = dpm.page.locator(`[data-testid="target-card"][data-programme="${CODE}"]`);
  await expect(card.getByTestId('target-link')).toContainText(S.board.target.replace('{fy}', FY));
  await expect(card.getByTestId('target-link')).toContainText(num(120));
  await dpm.page.context().close();
});

test('the PD verifies (never the setter); a change puts the target back to Reported', async ({ browser }) => {
  const pd = await as(browser, 'pd1');
  await go(pd.page, targetUrl);
  await expect(pd.page.getByTestId('target-achieved')).toContainText(num(30));
  await pd.page.getByRole('button', { name: S.targets.detail.verify }).click();
  await ok(pd.page, S.done.verified);
  await expect(pd.page.getByTestId('target-trust')).toHaveText(D.trust.verified);
  await expect(pd.page.getByTestId('target-form')).toHaveCount(0); // the PD does not set targets
  await pd.page.context().close();

  const dpm = await as(browser, 'dpm1');
  await go(dpm.page, targetUrl);
  const form = dpm.page.getByTestId('target-form');
  await expect(form.locator('[name="value"]')).toHaveValue('');
  await form.getByLabel(S.targets.form.value, { exact: true }).fill('125');
  await bi(dpm.page, S.targets.form.source, 'English').fill(`E2E ${stamp}: revised letter`);
  await form.getByRole('button', { name: S.targets.form.change }).click();
  await ok(dpm.page, S.done.changed);
  await expect(dpm.page.getByTestId('target-trust')).toHaveText(D.trust.reported);
  await expect(dpm.page.getByTestId('target-value')).toHaveText(num(125));
  await dpm.page.context().close();
});

test('APM reads the district and own-mandal targets only; access denied elsewhere', async ({ browser }) => {
  const apm = await as(browser, 'apm1');
  const base = `${apm.d}/schemes/${CODE}`;
  await go(apm.page, base);
  await expect(apm.page.getByRole('heading', { level: 1, name: NAME })).toBeVisible();
  await expect(apm.page.getByRole('link', { name: S.targets.set })).toHaveCount(0);
  await expect(apm.page.getByText(S.targets.noFigureAccess)).toBeVisible();
  await expect(apm.page.getByTestId('place-table').locator('tbody tr')).toHaveCount(2);
  expect((await go(apm.page, `${base}/targets/new`))?.status()).toBe(403);
  expect((await go(apm.page, `${base}/edit`))?.status()).toBe(403);
  expect((await go(apm.page, `${apm.d}/schemes/not-a-code`))?.status()).toBe(404);
  expect((await go(apm.page, `${apm.d}/schemes/zz.not_in_catalogue`))?.status()).toBe(404);
  const other = users().pd2!.districtCode!;
  expect((await go(apm.page, `/d/${other}/schemes`))?.status()).toBe(403);
  await apm.page.context().close();
  const dpm = await as(browser, 'dpm1');
  expect((await go(dpm.page, `/d/${other}/schemes/${CODE}`))?.status()).toBe(403);
  expect((await go(dpm.page, `${dpm.d}/schemes/catalogue/new`))?.status()).toBe(403);
  await dpm.page.context().close();
});

test('Super Admin edits the state master; facts need a source; a new scheme is a catalogue row', async ({ browser }) => {
  const sa = await as(browser, 'super');
  await go(sa.page, `${sa.d}/schemes/catalogue`);
  await expect(sa.page.getByRole('heading', { level: 1, name: S.state.title })).toBeVisible();
  await expect(sa.page.getByRole('status').filter({ hasText: S.state.statewide })).toBeVisible();
  await go(sa.page, `${sa.d}/schemes/${CODE}/edit`);
  const form = sa.page.getByTestId('catalogue-form');
  await form.getByLabel(S.catalogue.form.sector, { exact: true }).selectOption('livestock');
  await form.getByRole('button', { name: S.catalogue.form.save }).click();
  await expect(form.locator('#f-factsSourceEn-error')).toHaveText(S.validation.factsSource);
  await form.getByLabel(S.catalogue.form.factsSource, { exact: true }).fill(`E2E ${stamp}: test letter (disposable database)`);
  await form.getByRole('button', { name: S.catalogue.form.save }).click();
  await ok(sa.page, S.done.saved);
  await expect(sa.page.getByTestId('scheme-facts')).toContainText(P.sectors.livestock);

  const newCode = `e2e.scheme_${String(stamp).slice(-6)}`;
  await go(sa.page, `${sa.d}/schemes/catalogue/new`);
  const add = sa.page.getByTestId('catalogue-form');
  await add.getByLabel(S.catalogue.form.code, { exact: true }).fill(newCode);
  await add.getByLabel(S.catalogue.form.category, { exact: true }).selectOption({ index: 1 });
  await bi(sa.page, S.catalogue.form.name, 'English').fill(`E2E scheme ${stamp}`);
  await add.getByRole('button', { name: S.catalogue.form.add }).click();
  await ok(sa.page, S.done.added);
  await expect(sa.page.getByRole('heading', { level: 1, name: `E2E scheme ${stamp}` })).toBeVisible();
  await expect(sa.page.getByTestId('scheme-facts')).toContainText(S.record.noMeasure);
  await sa.page.context().close();
});

for (const [viewport, size] of VIEWPORTS) {
  for (const locale of LOCALES) {
    test(`axe and screenshots: every scheme screen (${viewport}, ${locale})`, async ({ browser }) => {
      mkdirSync(SHOTS, { recursive: true });
      const T = locale === 'te' ? te : en;
      const shoot = async (page: Page, name: string) => {
        await expect(page.locator('html')).toHaveAttribute('lang', locale);
        await expect(page.getByRole('heading', { level: 1 })).toBeVisible();
        await audit(page, `${name} ${viewport} ${locale}`);
        if (viewport === 'phone') await noSideScroll(page, `${name} ${locale}`);
        await page.screenshot({ path: join(SHOTS, `${name}-${viewport}-${locale}.png`), fullPage: true });
      };
      const dpm = await as(browser, 'dpm1');
      await dpm.page.setViewportSize(size);
      await dpm.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      const base = `${dpm.d}/schemes/${CODE}`;
      for (const [name, path] of [['01-catalogue', `${dpm.d}/schemes`], ['02-scheme-record', base], ['03-target-new-step1', `${base}/targets/new`],
        ['04-target-new-step2', `${base}/targets/new?fy=${FY}&quarter=3&place=district`], ['05-target', targetUrl], ['06-targets-board', `${dpm.d}/targets`]] as const) {
        await go(dpm.page, path);
        await shoot(dpm.page, name);
      }
      await dpm.page.context().close();
      const da = await as(browser, 'da1');
      await da.page.setViewportSize(size);
      await da.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      await go(da.page, `${da.d}/schemes/${CODE}`);
      await expect(da.page.getByTestId('district-form')).toBeVisible();
      await shoot(da.page, '07-scheme-record-district-admin');
      await da.page.context().close();
      const sa = await as(browser, 'super');
      await sa.page.setViewportSize(size);
      await sa.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      for (const [name, path] of [['08-state-catalogue', `${sa.d}/schemes/catalogue`], ['09-state-edit', `${sa.d}/schemes/${CODE}/edit`],
        ['10-state-new', `${sa.d}/schemes/catalogue/new`]] as const) {
        await go(sa.page, path);
        await shoot(sa.page, name);
      }
      await expect(sa.page.getByRole('button', { name: T.schemes.catalogue.form.add })).toBeVisible();
      await sa.page.context().close();
    });
  }
}
