import { mkdirSync } from 'node:fs';
import { isAbsolute, join, resolve } from 'node:path';
import { expect, test, type Page } from '@playwright/test';
import {
  LOCAL_SAMPLE_PRODUCT_DRAFT, LOCAL_SAMPLE_PRODUCT_DRAFT_SLUG, LOCAL_SAMPLE_PRODUCT_ON_REQUEST, LOCAL_SAMPLE_PRODUCT_ON_REQUEST_SLUG,
  LOCAL_HOST_SUFFIX, LOCAL_SAMPLE_PRODUCT_PRICED, LOCAL_SAMPLE_PRODUCT_PRICED_SLUG, LOCAL_SAMPLE_PRODUCT_PRODUCER,
} from '@serp/local-stack/public-site-constants';
import { audit, en, PORT, sites, te } from './helpers';

/**
 * "Buy from SHGs" (DATABASE_DESIGN §10.3) on the local stand-in: the e2e run seeds LOCAL ONLY sample products
 * (SERP_LOCAL_SAMPLE_PRODUCTS=1) in the first pilot by LGD order: a published product with a price and a linked sample
 * producer group, a published product without a price and a draft. The other pilot keeps the designed "coming soon" state.
 * Checks: only published products; price or "Price on request"; producer type and district only (never the group's name);
 * no form, the DRDA contact; product page, 404s for drafts and other districts; JSON-LD Product without an offer; sitemap.xml
 * on a mapped host; no cookies, no other origins; axe; phone width; screenshots.
 */
const P = en.site.products;
// eslint-disable-next-line no-restricted-properties -- test-runner output folder only, never app config
const SHOTS_ENV = process.env.E2E_SHOTS_DIR;
const SHOTS = SHOTS_ENV ? (isAbsolute(SHOTS_ENV) ? SHOTS_ENV : resolve(SHOTS_ENV)) : resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'products');

async function withProducts(page: Page) {
  const out: { code: string; name: string; has: boolean }[] = [];
  for (const s of await sites(page)) {
    await page.goto(`/en/${s.code}/products`);
    out.push({ ...s, has: (await page.getByTestId('product-list').count()) > 0 });
  }
  return out;
}

test('only the district with published products lists them; the other keeps the designed coming-soon state', async ({ page }) => {
  const states = await withProducts(page);
  expect(states.filter((s) => s.has)).toHaveLength(1);
  const empty = states.find((s) => !s.has)!;
  await page.goto(`/en/${empty.code}/products`);
  await expect(page.locator('.pd-empty h3')).toContainText(P.emptyTitle.replace(' {district} yet', ''));
  await expect(page.getByTestId('product-contact')).toContainText(P.buyTitle);
  await audit(page, 'products empty en');
});

test('the list: published products only, category chips, price or price on request, producer type · district, no form', async ({ page }) => {
  const site = (await withProducts(page)).find((s) => s.has)!;
  await page.goto(`/en/${site.code}/products`);
  const list = page.getByTestId('product-list');
  await expect(list.locator('[data-product]')).toHaveCount(2);
  await expect(list).toContainText(LOCAL_SAMPLE_PRODUCT_PRICED);
  await expect(list).toContainText(LOCAL_SAMPLE_PRODUCT_ON_REQUEST);
  await expect(page.locator(`[data-product="${LOCAL_SAMPLE_PRODUCT_PRICED_SLUG}"] [data-testid="product-price"]`)).toHaveText('₹180 per 500 g jar');
  await expect(page.locator(`[data-product="${LOCAL_SAMPLE_PRODUCT_ON_REQUEST_SLUG}"] [data-testid="product-price"]`)).toHaveText(P.priceOnRequest);
  await expect(page.locator(`[data-product="${LOCAL_SAMPLE_PRODUCT_PRICED_SLUG}"] .sc-who`)).toContainText(`SHG · ${site.name.replace(/^DRDA /, '')}`);
  await expect(page.getByTestId('product-chips').locator('a.fchip')).toHaveCount(2);
  const body = page.locator('body');
  for (const hidden of [LOCAL_SAMPLE_PRODUCT_PRODUCER, LOCAL_SAMPLE_PRODUCT_DRAFT]) await expect(body).not.toContainText(hidden);
  await expect(page.locator('main').locator('form, input, textarea, select')).toHaveCount(0);
  await expect(page.getByTestId('product-contact')).toContainText(P.helpline);
  await audit(page, 'products list en');
  await page.goto(`/te/${site.code}/products`);
  await expect(page.locator('html')).toHaveAttribute('lang', 'te');
  await expect(page.locator(`[data-product="${LOCAL_SAMPLE_PRODUCT_ON_REQUEST_SLUG}"] [data-testid="product-price"]`)).toHaveText(te.site.products.priceOnRequest);
  await audit(page, 'products list te');
});

test('the product page: details, how to buy, JSON-LD without an offer; drafts, unknown slugs and other districts are 404', async ({ page, context }) => {
  const states = await withProducts(page);
  const site = states.find((s) => s.has)!;
  const foreign: string[] = [];
  page.on('request', (r) => { if (!r.url().startsWith(`http://localhost:${PORT}`) && !r.url().startsWith('data:')) foreign.push(r.url()); });
  await page.goto(`/en/${site.code}/products`);
  await page.locator(`[data-product="${LOCAL_SAMPLE_PRODUCT_PRICED_SLUG}"] .sc-title a`).click();
  await expect(page).toHaveURL(new RegExp(`/en/${site.code}/products/${LOCAL_SAMPLE_PRODUCT_PRICED_SLUG}$`));
  await expect(page.getByRole('heading', { level: 1 })).toHaveText(LOCAL_SAMPLE_PRODUCT_PRICED);
  const details = page.getByTestId('product-details');
  await expect(details).toContainText('₹180 per 500 g jar');
  await expect(details).toContainText('10 jars');
  await expect(details).toContainText('SHG ·');
  await expect(page.getByRole('heading', { name: P.groupTitle })).toBeVisible();
  await expect(page.getByTestId('product-contact')).toContainText(LOCAL_SAMPLE_PRODUCT_PRICED);
  await expect(page.locator('body')).not.toContainText(LOCAL_SAMPLE_PRODUCT_PRODUCER);
  await expect(page.locator('main').locator('form, input, textarea, select')).toHaveCount(0);
  const ld = (await page.locator('script[type="application/ld+json"]').allTextContents()).map((t) => JSON.parse(t) as Record<string, unknown>);
  const product = ld.find((x) => x['@type'] === 'Product');
  expect(product?.name).toBe(LOCAL_SAMPLE_PRODUCT_PRICED);
  expect(product).not.toHaveProperty('offers');
  expect(JSON.stringify(ld)).not.toContain(LOCAL_SAMPLE_PRODUCT_PRODUCER);
  await audit(page, 'product page en');
  await page.goto(`/te/${site.code}/products/${LOCAL_SAMPLE_PRODUCT_ON_REQUEST_SLUG}`);
  await expect(page.getByTestId('product-details')).toContainText(te.site.products.priceOnRequest);
  await audit(page, 'product page te');
  expect(await context.cookies()).toEqual([]);
  expect(foreign).toEqual([]);

  const other = states.find((s) => !s.has)!;
  for (const path of [`/en/${site.code}/products/${LOCAL_SAMPLE_PRODUCT_DRAFT_SLUG}`, `/en/${site.code}/products/no-such-product`,
    `/en/${site.code}/products/BAD_SLUG`, `/en/${other.code}/products/${LOCAL_SAMPLE_PRODUCT_PRICED_SLUG}`]) {
    expect((await page.goto(path))?.status(), path).toBe(404);
  }
});

test('sitemap.xml of a mapped host lists the published product pages only', async ({ page }) => {
  const site = (await withProducts(page)).find((s) => s.has)!;
  // Through the browser: Node's resolver does not map *.localhost, Chromium does.
  const xml = (await (await page.goto(`http://${site.code}${LOCAL_HOST_SUFFIX}:${PORT}/sitemap.xml`))?.text()) ?? '';
  expect(xml).toContain(`/en/products/${LOCAL_SAMPLE_PRODUCT_PRICED_SLUG}`);
  expect(xml).toContain(`/te/products/${LOCAL_SAMPLE_PRODUCT_ON_REQUEST_SLUG}`);
  expect(xml).not.toContain(LOCAL_SAMPLE_PRODUCT_DRAFT_SLUG);
});

for (const [viewport, size] of [['desktop', { width: 1366, height: 900 }], ['phone', { width: 390, height: 844 }]] as const) {
  test(`screenshots: products list, empty state and product page (${viewport}, en + te)${viewport === 'phone' ? ' @phone' : ''}`, async ({ page }) => {
    test.setTimeout(600_000);
    mkdirSync(SHOTS, { recursive: true });
    await page.setViewportSize(size);
    const states = await withProducts(page);
    const site = states.find((s) => s.has)!;
    const empty = states.find((s) => !s.has)!;
    for (const locale of ['en', 'te'] as const) {
      for (const [name, path] of [['public-products', `/${locale}/${site.code}/products`], ['public-products-empty', `/${locale}/${empty.code}/products`],
        ['public-product-page', `/${locale}/${site.code}/products/${LOCAL_SAMPLE_PRODUCT_PRICED_SLUG}`]] as const) {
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
