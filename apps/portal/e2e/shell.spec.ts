import { expect, test } from '@playwright/test';
import te from '../../../packages/i18n/messages/te.json' with { type: 'json' };
import { en, signIn } from './helpers';

test('phone viewport: bottom tabs (Home + permitted pages + Menu) and the drawer', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 780 });
  const u = await signIn(page, 'da1');
  await page.waitForLoadState('networkidle');
  const tabs = page.getByRole('navigation', { name: en.nav.tabs });
  await expect(tabs).toBeVisible();
  await expect(tabs.getByRole('link', { name: en.nav.home })).toHaveAttribute('aria-current', 'page');
  await expect(tabs.getByRole('link', { name: en.nav.items.addUser })).toBeVisible();
  await expect(tabs.getByRole('button', { name: en.nav.menu })).toBeVisible();
  await tabs.getByRole('link', { name: en.nav.items.geography }).click();
  await expect(page).toHaveURL(new RegExp(`/d/${u.districtCode}/geography$`));
  await expect(tabs.getByRole('link', { name: en.nav.items.geography })).toHaveAttribute('aria-current', 'page');
  const primary = page.getByRole('navigation', { name: en.nav.primary });
  await expect(primary).toBeHidden();
  await tabs.getByRole('button', { name: en.nav.menu }).click();
  await expect(primary.getByRole('link', { name: en.nav.items.staff })).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(primary).toBeHidden();
});

test('phone tabs differ by permission (DPM has no Add user tab)', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 780 });
  await signIn(page, 'dpm1');
  const tabs = page.getByRole('navigation', { name: en.nav.tabs });
  await expect(tabs.getByRole('link', { name: en.nav.items.geography })).toBeVisible();
  await expect(tabs.getByRole('link', { name: en.nav.items.addUser })).toHaveCount(0);
});

test('the collapsed rail is remembered per user (not per browser)', async ({ page, browser }) => {
  const u = await signIn(page, 'apm1');
  await page.goto(`/d/${u.districtCode}`);
  await page.getByRole('button', { name: en.nav.collapse }).click();
  await expect(page.locator('.app')).toHaveAttribute('data-rail', 'true');
  await page.waitForTimeout(1000);
  const other = await (await browser.newContext()).newPage();
  await signIn(other, 'apm1');
  await other.goto(`/d/${u.districtCode}`);
  await expect(other.locator('.app')).toHaveAttribute('data-rail', 'true');
  await other.getByRole('button', { name: en.nav.expand }).click();
  await expect(other.locator('.app')).toHaveAttribute('data-rail', 'false');
});

test('Telugu toggle switches the interface language', async ({ page }) => {
  const u = await signIn(page, 'dpm1');
  await page.goto(`/d/${u.districtCode}`);
  await expect(page.getByRole('heading', { level: 1, name: en.dashboard.title })).toBeVisible();
  await page.getByRole('button', { name: te.common.languageName }).first().click();
  await expect(page.locator('html')).toHaveAttribute('lang', 'te');
  await expect(page.getByRole('heading', { level: 1, name: te.dashboard.title })).toBeVisible();
  await expect(page.getByRole('navigation', { name: te.nav.primary }).getByRole('link', { name: te.nav.items.geography })).toBeVisible();
  await page.getByRole('button', { name: en.common.languageName }).first().click();
  await expect(page.locator('html')).toHaveAttribute('lang', 'en');
});
