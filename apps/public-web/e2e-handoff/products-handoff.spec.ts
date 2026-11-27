import { existsSync, readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { expect, test } from '@playwright/test';
import en from '../../../packages/i18n/messages/site.en.json';

/**
 * The product the portal e2e published (apps/portal/e2e/products.spec.ts: DPM sends for review, PD approves, District Admin
 * publishes) appears on the public site served from the same local database (playwright.handoff.config.ts), with its price
 * and producer type, and without any staff-only text. Skipped when the portal spec has not written its hand-off file.
 */
const file = resolve(__dirname, '..', '..', '..', '.local', 'e2e', 'products-handoff.json');

test('a product published in the portal is on the public site (list and product page)', async ({ page }) => {
  test.skip(!existsSync(file), 'run apps/portal e2e/products.spec.ts first');
  const h = JSON.parse(readFileSync(file, 'utf8')) as { district: string; slug: string; name: string };
  await page.goto(`/en/${h.district}/products`);
  const card = page.locator(`[data-product="${h.slug}"]`);
  await expect(card).toContainText(h.name);
  await expect(card.getByTestId('product-price')).toHaveText('₹180 per 500 g jar');
  await expect(card.locator('.sc-who')).toContainText('SHG ·');
  const res = await page.goto(`/en/${h.district}/products/${h.slug}`);
  expect(res?.status()).toBe(200);
  await expect(page.getByRole('heading', { level: 1 })).toHaveText(h.name);
  await expect(page.getByTestId('product-contact')).toContainText(en.site.products.buyTitle);
  await expect(page.locator('main').locator('form, input, textarea, select')).toHaveCount(0);
});
