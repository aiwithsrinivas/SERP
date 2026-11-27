import { ORIGIN } from './port';
import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Page } from '@playwright/test';
import { en, english, signIn, users } from './helpers';

/** WCAG 2.1 AA rules via axe; the gate is: no serious or critical violation. */
async function audit(page: Page, label: string) {
  const result = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const bad = result.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical');
  expect(bad.map((v) => `${label}: ${v.id} (${v.impact}) ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)).toEqual([]);
}

test('axe: public auth pages (en and te)', async ({ page }) => {
  await english(page.context());
  await page.goto('/login');
  await audit(page, 'login');
  await page.goto('/reset');
  await audit(page, 'reset');
  await page.goto('/invite/not-a-real-token');
  await audit(page, 'invite (invalid)');
  await page.context().addCookies([{ name: 'NEXT_LOCALE', value: 'te', url: ORIGIN }]);
  await page.goto('/login');
  await audit(page, 'login (te)');
});

test('axe: two-step verification challenge', async ({ page }) => {
  const u = users().super!;
  await english(page.context());
  await page.goto('/login');
  await page.getByLabel(en.auth.login.email).fill(u.email);
  await page.getByLabel(en.auth.login.password, { exact: true }).fill(u.password);
  await page.getByRole('button', { name: en.auth.login.submit }).click();
  await expect(page).toHaveURL(/\/mfa/);
  await audit(page, 'mfa');
});

test('axe: portal screens (desktop and phone)', async ({ page }) => {
  // The District Admin's home is now the District overview (OPEN_DECISIONS #161): a heavier first compile in next dev.
  test.setTimeout(240_000);
  const u = await signIn(page, 'da1');
  const d = `/d/${u.districtCode}`;
  for (const path of [d, `${d}/geography`, `${d}/staff`, `${d}/staff/new`, `${d}/staff/invite`, '/me']) {
    await page.goto(path);
    await audit(page, path);
  }
  await page.goto(`${d}/geography`);
  const mandal = await page.getByTestId('mandal-table').getByRole('link').first().getAttribute('href');
  await page.goto(mandal!);
  await audit(page, 'villages');
  await page.setViewportSize({ width: 390, height: 780 });
  await page.goto(d);
  await audit(page, 'dashboard (phone)');
  await page.getByRole('navigation', { name: en.nav.tabs }).getByRole('button', { name: en.nav.menu }).click();
  await audit(page, 'drawer (phone)');
  await page.setViewportSize({ width: 1280, height: 800 });
  await page.goto(`/d/${users().pd2!.districtCode}`);
  await audit(page, 'access denied');
});

test('axe: district chooser', async ({ page }) => {
  await signIn(page, 'super');
  await audit(page, 'chooser');
});
