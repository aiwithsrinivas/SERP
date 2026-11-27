import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Page } from '@playwright/test';
import { en, english, signIn, signInPassword, users } from './helpers';
import { ORIGIN } from './port';

/**
 * Admin "Add user" end to end (ROLE_PERMISSION_MATRIX §1.3) on the local stand-in: the District Admin adds a DPM and
 * copies the temporary password; the new user signs in, is forced to set their own password, then lands in the right
 * district with the right navigation; reset password and deactivate / reactivate; a PD sees no "Add user".
 */

const primaryNav = (p: Page) => p.getByRole('navigation', { name: en.nav.primary });

async function audit(page: Page, label: string) {
  const result = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const bad = result.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical');
  expect(bad.map((v) => `${label}: ${v.id} (${v.impact}) ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)).toEqual([]);
}

const email = `added.${Date.now()}@example.invalid`;
const fullName = 'Demo Added E2E';
const ownPassword = 'Own-pass-2026-e2e';
let temporaryPassword = '';

// Heavy flows on a cold dev server: generous per-test time (each test signs in one or more users).
test.describe.configure({ mode: 'serial', timeout: 300_000 });

test('DA adds a user and copies the temporary password (shown once)', async ({ page }) => {
  await page.context().grantPermissions(['clipboard-read', 'clipboard-write'], { origin: ORIGIN });
  const all = users();
  const da = await signIn(page, 'da1');
  await page.goto(`/d/${da.districtCode}/staff`);
  await expect(page.getByRole('main').getByRole('link', { name: en.users.inviteInstead })).toBeVisible();
  await page.getByRole('main').getByRole('link', { name: en.users.addUser }).click();
  await expect(page.getByRole('heading', { name: en.users.new.title, level: 1 })).toBeVisible({ timeout: 60_000 });
  await audit(page, 'add user (form)');

  // Validation happens before anything is created.
  await page.getByRole('button', { name: en.users.new.submit }).click();
  await expect(page.getByText(en.users.errors.name_required)).toBeVisible();

  await page.getByLabel(en.users.new.fullName, { exact: true }).fill(fullName);
  await page.getByLabel(en.users.new.email, { exact: true }).fill(email);
  await page.getByLabel(en.users.new.officePhone, { exact: true }).fill('08922 123456');
  const role = page.getByLabel(en.users.new.role, { exact: true });
  const labels = await role.locator('option').allTextContents();
  expect(labels).not.toContain(all.pd1!.roleName); // only grantable roles: nothing at or above the DA's level
  expect(labels).not.toContain(all.da1!.roleName);
  await role.selectOption({ label: all.dpm1!.roleName });
  await page.getByRole('button', { name: en.users.new.submit }).click();

  const created = page.getByTestId('user-created');
  await expect(created).toBeVisible({ timeout: 60_000 });
  await expect(created).toContainText(email);
  temporaryPassword = (await page.getByTestId('temporary-password').textContent())!.trim();
  expect(temporaryPassword).toMatch(/^[A-Za-z0-9]{4}(-[A-Za-z0-9]{4}){3}$/);
  await expect(page.getByText(en.users.created.warning)).toBeVisible();
  await page.getByRole('button', { name: en.users.created.copy }).click();
  await expect(page.getByText(en.users.created.copied)).toBeVisible();
  expect(await page.evaluate(() => navigator.clipboard.readText())).toBe(temporaryPassword);
  await audit(page, 'add user (created)');

  // Shown once: the staff list never shows it again; it marks the account instead.
  await page.goto(`/d/${da.districtCode}/staff`);
  const row = page.getByTestId('staff-table').locator('[data-testid="staff-card"], tr').filter({ hasText: email });
  await expect(row).toContainText(en.users.list.tempPassword);
  await expect(page.getByText(temporaryPassword)).toHaveCount(0);
  await expect(page.getByTestId('invitation-table').getByText(email)).toHaveCount(0);
});

test('the new user must set their own password first, then lands in the district with the right navigation', async ({ page }) => {
  const district = users().da1!.districtCode!;
  await english(page.context());
  await signInPassword(page, email, temporaryPassword);
  await expect(page).toHaveURL(/\/password$/);
  await expect(page.getByRole('heading', { name: en.users.change.title })).toBeVisible({ timeout: 60_000 });
  await audit(page, 'change password');

  // Nothing else is reachable until the password is changed.
  await page.goto(`/d/${district}`);
  await expect(page).toHaveURL(/\/password$/);

  await page.getByLabel(en.users.change.newPassword, { exact: true }).fill(temporaryPassword);
  await page.getByLabel(en.users.change.confirm, { exact: true }).fill(temporaryPassword);
  await page.getByRole('button', { name: en.users.change.save }).click();
  await expect(page.getByText(en.users.change.errors.same)).toBeVisible();

  await page.getByLabel(en.users.change.newPassword, { exact: true }).fill(ownPassword);
  await page.getByLabel(en.users.change.confirm, { exact: true }).fill(ownPassword);
  await page.getByRole('button', { name: en.users.change.save }).click();
  await expect(page).toHaveURL(new RegExp(`/d/${district}$`), { timeout: 60_000 });
  await expect(page.getByTestId('current-district')).toBeVisible();
  await expect(primaryNav(page).getByRole('link', { name: en.nav.items.staff })).toBeVisible();
  await expect(primaryNav(page).getByRole('link', { name: en.nav.items.addUser })).toHaveCount(0);

  // The temporary password no longer works; the own one does.
  const other = await (await page.context().browser()!.newContext()).newPage();
  await english(other.context());
  await signInPassword(other, email, temporaryPassword);
  await expect(other.getByRole('alert').filter({ hasText: en.auth.errors.invalid })).toBeVisible();
  await signInPassword(other, email, ownPassword);
  await expect(other).toHaveURL(new RegExp(`/d/${district}$`));
});

test('DA resets the password (forced change again) and deactivates / reactivates the account', async ({ page, browser }) => {
  const da = await signIn(page, 'da1');
  await page.goto(`/d/${da.districtCode}/staff`);
  await page.getByTestId('staff-table').getByRole('link', { name: fullName }).click();
  await expect(page.getByRole('heading', { name: fullName, level: 1 })).toBeVisible({ timeout: 60_000 });
  await expect(page.getByTestId('account-status')).toHaveText(en.users.user.statusLabel.active);
  await audit(page, 'account');

  await page.getByRole('button', { name: en.users.reset.submit }).click();
  await expect(page.getByTestId('password-reset-done')).toBeVisible({ timeout: 60_000 });
  const again = (await page.getByTestId('temporary-password').textContent())!.trim();
  expect(again).not.toBe(temporaryPassword);

  const user = await (await browser.newContext()).newPage();
  await english(user.context());
  await signInPassword(user, email, ownPassword);
  await expect(user.getByRole('alert').filter({ hasText: en.auth.errors.invalid })).toBeVisible();
  await signInPassword(user, email, again);
  await expect(user).toHaveURL(/\/password$/);

  await page.reload();
  await page.getByRole('button', { name: en.users.status.deactivate }).click();
  await expect(page.getByText(en.users.status.deactivated)).toBeVisible({ timeout: 60_000 });
  await expect(page.getByTestId('account-status')).toHaveText(en.users.user.statusLabel.suspended);
  // A deactivated account has no access, even mid-session.
  await user.goto('/password');
  await expect(user).toHaveURL(/\/(session\/end|login)/);

  await page.getByRole('button', { name: en.users.status.reactivate }).click();
  await expect(page.getByText(en.users.status.reactivated)).toBeVisible({ timeout: 60_000 });
  await expect(page.getByTestId('account-status')).toHaveText(en.users.user.statusLabel.active);
});

test('a PD sees no "Add user" and cannot open it or manage accounts', async ({ page }) => {
  const pd = await signIn(page, 'pd1');
  await page.goto(`/d/${pd.districtCode}/staff`);
  await expect(page.getByRole('heading', { name: en.staff.title })).toBeVisible();
  await expect(page.getByRole('main').getByRole('link', { name: en.users.addUser })).toHaveCount(0);
  await expect(primaryNav(page).getByRole('link', { name: en.nav.items.addUser })).toHaveCount(0);
  await expect(page.getByTestId('staff-table').getByRole('link', { name: fullName })).toHaveCount(0);
  const direct = await page.goto(`/d/${pd.districtCode}/staff/new`);
  expect(direct?.status()).toBe(403);
});
