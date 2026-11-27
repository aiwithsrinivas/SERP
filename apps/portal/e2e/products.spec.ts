import { ORIGIN } from './port';
import { mkdirSync, writeFileSync } from 'node:fs';
import { isAbsolute, join, resolve } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Browser, type Page } from '@playwright/test';
import te from '../../../packages/i18n/messages/te.json' with { type: 'json' };
import { dataDir, en, signIn, users } from './helpers';

/**
 * Product catalogue (DATABASE_DESIGN §10.3) end to end on the local stand-in, per role: the DPM adds a product (price and
 * minimum order start empty), cannot send it for review without the producer type and the consent date, then sends it; the
 * PD approves it from the Approval queue (no publish step); the District Admin publishes it; the preview links to the public
 * product page. The product's district and slug are written to <e2e data dir>/products-handoff.json so that the public
 * site, started afterwards on the SAME local database (apps/public-web/playwright.handoff.config.ts), can prove that the
 * published product appears there. axe on every screen; screenshots (desktop + phone, en + te).
 */
test.describe.configure({ mode: 'serial' });
test.setTimeout(300_000);

const W = en.website;
const PR = W.products;
const stamp = Date.now();
const NAME = `E2E Mango Pickle ${stamp}`;
const SHOTS_ENV = process.env.E2E_SHOTS_DIR;
const SHOTS = SHOTS_ENV ? (isAbsolute(SHOTS_ENV) ? SHOTS_ENV : resolve(SHOTS_ENV)) : resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'products');
const today = () => new Date(Date.now() + 5.5 * 3_600_000).toISOString().slice(0, 10);

async function audit(page: Page, label: string) {
  const result = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const bad = result.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical');
  expect(bad.map((v) => `${label}: ${v.id} (${v.impact}) ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)).toEqual([]);
}

async function as(browser: Browser, key: string): Promise<{ page: Page; d: string; district: string }> {
  const page = await (await browser.newContext()).newPage();
  const u = await signIn(page, key);
  return { page, d: `/d/${u.districtCode}/website`, district: u.districtCode! };
}

const field = (page: Page, label: string, lang?: 'English' | 'Telugu') =>
  page.getByLabel(lang ? `${label} (${lang === 'English' ? W.form.english : W.form.telugu})` : label, { exact: true });
const queueRow = (page: Page, status: 'in_review' | 'approved', title: string) =>
  page.getByTestId(`queue-${status}`).getByRole('row').filter({ hasText: title });

test('DPM adds a product and sends it for review; PD approves; District Admin publishes; the preview links to the public page', async ({ browser }) => {
  const dpm = await as(browser, 'dpm1');
  await dpm.page.goto(`${dpm.d}/products`);
  await expect(dpm.page.getByRole('heading', { level: 1, name: PR.title })).toBeVisible();
  await expect(dpm.page.getByRole('navigation', { name: W.tabsLabel }).getByRole('link', { name: W.tabs.products })).toHaveAttribute('aria-current', 'page');
  await dpm.page.getByRole('link', { exact: true, name: PR.new }).click();
  // Nothing is pre-filled.
  await expect(dpm.page.getByLabel(PR.fields.price, { exact: true })).toHaveValue('');
  await expect(field(dpm.page, PR.fields.minOrder, 'English')).toHaveValue('');
  const category = dpm.page.getByLabel(PR.fields.category, { exact: true });
  await category.selectOption({ index: 1 });
  await field(dpm.page, PR.fields.name, 'English').fill(NAME);
  await field(dpm.page, PR.fields.name, 'Telugu').fill('మామిడికాయ ఆవకాయ (పరీక్ష)');
  await dpm.page.getByLabel(PR.fields.price, { exact: true }).fill('180');
  // A price needs its unit; sending for review needs the producer type and the consent date.
  await dpm.page.getByRole('button', { exact: true, name: W.form.saveSubmit }).click();
  await expect(dpm.page.getByText(PR.validation.unitForPrice)).toBeVisible();
  await expect(dpm.page.getByText(PR.validation.producerRequired)).toBeVisible();
  await expect(dpm.page.getByText(PR.validation.consentRequired)).toBeVisible();
  await field(dpm.page, PR.fields.unit, 'English').fill('500 g jar');
  await dpm.page.getByRole('button', { exact: true, name: W.form.saveDraft }).click();
  await expect(dpm.page.getByRole('status').filter({ hasText: W.form.saved.draft })).toBeVisible();
  await expect(dpm.page.getByRole('heading', { level: 1, name: NAME })).toBeVisible();
  await expect(dpm.page.locator('h1 + [data-status]')).toHaveText(W.status.draft);
  // The database refuses the step too (plain message, no SQL).
  await dpm.page.getByRole('button', { exact: true, name: W.workflow.submit }).click();
  await expect(dpm.page.getByRole('alert').filter({ hasText: W.errors.producer })).toBeVisible();
  await expect(dpm.page.getByText(/website:|content:|22023/)).toHaveCount(0);
  await dpm.page.getByLabel(PR.fields.producerType, { exact: true }).selectOption('shg');
  await dpm.page.getByLabel(PR.fields.consent, { exact: true }).fill(today());
  await dpm.page.getByRole('button', { exact: true, name: W.form.saveSubmit }).click();
  await expect(dpm.page.getByRole('status').filter({ hasText: W.form.saved.in_review })).toBeVisible();
  await expect(dpm.page.locator('h1 + [data-status]')).toHaveText(W.status.in_review);
  await expect(dpm.page.getByRole('button', { exact: true, name: W.workflow.approve })).toHaveCount(0);

  // PD: approve from the queue; no publish step; cannot add products.
  const pd = await as(browser, 'pd1');
  await pd.page.goto(`${pd.d}/queue`);
  await expect(queueRow(pd.page, 'in_review', NAME)).toContainText(W.itemType.product);
  await queueRow(pd.page, 'in_review', NAME).getByRole('button', { exact: true, name: W.workflow.approve }).click();
  await expect(pd.page.getByRole('status').filter({ hasText: W.workflow.done.approve })).toBeVisible();
  await expect(queueRow(pd.page, 'approved', NAME).getByRole('button', { exact: true, name: W.workflow.publish })).toHaveCount(0);
  expect((await pd.page.goto(`${pd.d}/products/new`))?.status()).toBe(403);

  // District Admin: publish; the list shows it published with its price; the preview links to the public page.
  const da = await as(browser, 'da1');
  await da.page.goto(`${da.d}/queue`);
  await queueRow(da.page, 'approved', NAME).getByRole('button', { exact: true, name: W.workflow.publish }).click();
  await expect(da.page.getByRole('status').filter({ hasText: W.workflow.done.publish })).toBeVisible();
  await da.page.goto(`${da.d}/products`);
  const card = da.page.getByTestId('product-table').getByTestId('item-card').filter({ hasText: NAME });
  await expect(card).toContainText(W.status.published);
  await expect(card).toContainText('₹180');
  await card.getByRole('link', { name: NAME }).first().click();
  await expect(da.page.getByTestId('history')).toContainText(W.status.published);
  await da.page.getByRole('link', { exact: true, name: W.preview.title }).click();
  await expect(da.page.getByText(W.preview.live)).toBeVisible();
  await expect(da.page.getByTestId('preview-en')).toContainText(NAME);
  await expect(da.page.getByTestId('preview-en')).toContainText(PR.previewHidden);
  const live = await da.page.getByRole('link', { name: new RegExp(W.preview.openLive) }).getAttribute('href');
  const slug = live!.split('/products/')[1]!;
  expect(slug).toMatch(/^e2e-mango-pickle-\d+$/);
  writeFileSync(join(dataDir, 'products-handoff.json'), JSON.stringify({ district: da.district, slug, name: NAME }));
});

test('another district is access denied; an APM sees no district-level product form', async ({ browser }) => {
  const dpm = await as(browser, 'dpm1');
  // The other pilot (read from the demo-user file; nobody signs in as its users here).
  expect((await dpm.page.goto(`/d/${users().pd2!.districtCode}/website/products`))?.status()).toBe(403);
  const apm = await as(browser, 'apm1');
  await apm.page.goto(`${apm.d}/products/new`);
  await expect(apm.page.getByText(PR.districtOnly)).toBeVisible();
  await apm.page.goto(`${apm.d}/products`);
  await expect(apm.page.getByText(NAME)).toHaveCount(0);
});

const SCREENS = [['01-products', '/products'], ['02-product-new', '/products/new']] as const;

for (const [viewport, size] of [['desktop', { width: 1366, height: 900 }], ['phone', { width: 390, height: 844 }]] as const) {
  for (const locale of ['en', 'te'] as const) {
    test(`axe and screenshots: Products screens (${viewport}, ${locale})`, async ({ browser }) => {
      test.setTimeout(900_000);
      mkdirSync(SHOTS, { recursive: true });
      const da = await as(browser, 'da1');
      await da.page.setViewportSize(size);
      await da.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      const T = locale === 'te' ? te.website : W;
      await da.page.goto(`${da.d}/products`);
      const href = await da.page.getByTestId('product-table').getByRole('link').first().getAttribute('href');
      const id = href!.split('/').at(-1)!;
      for (const [name, path] of [...SCREENS, ['03-product-item', `/products/${id}`], ['04-product-preview', `/preview/product/${id}`]] as const) {
        await da.page.goto(`${da.d}${path}`).catch(() => da.page.goto(`${da.d}${path}`));
        await expect(da.page.locator('html')).toHaveAttribute('lang', locale);
        await expect(da.page.getByRole('navigation', { name: T.tabsLabel })).toBeVisible();
        await da.page.waitForLoadState('networkidle');
        await audit(da.page, `${name} ${viewport} ${locale}`);
        if (viewport === 'phone') {
          expect(await da.page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth), `${name} scrolls sideways`).toBeLessThanOrEqual(1);
        }
        await da.page.screenshot({ path: join(SHOTS, `portal-${name}-${viewport}-${locale}.png`), fullPage: true });
      }
    });
  }
}
