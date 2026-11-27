import { mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { expect, test, type Page } from '@playwright/test';
import { en, english, signIn, signInPassword, users } from './helpers';
import { ORIGIN } from './port';

/**
 * Screenshots of the Add user screens (desktop and phone, English and Telugu) for review. Runs only when
 * E2E_SHOTS_DIR is set, e.g. E2E_SHOTS_DIR=../../.local/portal-shots/add-user pnpm e2e users-shots.
 */
const dir = process.env.E2E_SHOTS_DIR;
test.skip(!dir, 'E2E_SHOTS_DIR not set');

const VIEWPORTS = { desktop: { width: 1280, height: 860 }, phone: { width: 390, height: 844 } } as const;

async function locale(page: Page, value: 'en' | 'te') {
  await page.context().addCookies([{ name: 'NEXT_LOCALE', value, url: ORIGIN }]);
}

test('Add user screens: desktop and phone, en and te', async ({ page, browser }) => {
  test.setTimeout(600_000);
  mkdirSync(dir!, { recursive: true });
  const shot = (name: string) => page.screenshot({ path: join(dir!, `${name}.png`), fullPage: true });
  const da = await signIn(page, 'da1');
  const d = `/d/${da.districtCode}`;
  const roleName = users().dpm1!.roleName;
  let roleValue: string | null = null;

  for (const lang of ['en', 'te'] as const) {
    for (const [vp, size] of Object.entries(VIEWPORTS)) {
      const tag = `${vp}-${lang}`;
      await locale(page, lang);
      await page.setViewportSize(size);
      await page.goto(`${d}/staff`);
      await page.waitForLoadState('networkidle');
      await shot(`${tag}-1-staff-list`);

      await page.goto(`${d}/staff/new`);
      await page.waitForLoadState('networkidle');
      await shot(`${tag}-2-add-user-form`);
      const email = `shot.${tag}.${Date.now()}@example.invalid`;
      await page.locator('#fullName').fill(`Demo Shot ${tag}`);
      await page.locator('#email').fill(email);
      await page.locator('#officePhone').fill('08922 123456');
      const role = page.locator('#roleId');
      roleValue ??= await role.locator('option', { hasText: roleName }).first().getAttribute('value');
      await role.selectOption(roleValue ?? '');
      await page.locator('form:has(#fullName) button[type=submit]').click();
      await expect(page.getByTestId('user-created')).toBeVisible({ timeout: 60_000 });
      const temp = (await page.getByTestId('temporary-password').textContent())!.trim();
      await shot(`${tag}-3-temporary-password`);

      await page.locator('[data-testid=user-created] a').first().click();
      await expect(page.getByTestId('account-status')).toBeVisible();
      await page.waitForLoadState('networkidle');
      await shot(`${tag}-4-account`);

      const other = await (await browser.newContext({ viewport: size })).newPage();
      await english(other.context());
      await signInPassword(other, email, temp);
      await expect(other).toHaveURL(/\/password$/);
      await locale(other, lang);
      await other.reload();
      await other.waitForLoadState('networkidle');
      await other.screenshot({ path: join(dir!, `${tag}-5-change-password.png`), fullPage: true });
      await other.context().close();
    }
  }
  expect(en.users.addUser).toBeTruthy();
});
