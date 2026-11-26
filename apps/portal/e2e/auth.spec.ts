import { ORIGIN } from './port';
import { expect, test } from '@playwright/test';
import { en, english, freshCode, outbox, rememberPassword, rememberTotp, signIn, signInPassword, users } from './helpers';

test.describe('sign-in, two-step verification, reset, off-boarding', () => {
  test('wrong password is refused with a generic message', async ({ page }) => {
    await english(page.context());
    await signInPassword(page, users().dpm1!.email, 'Not-the-password-1');
    await expect(page.getByRole('alert').filter({ hasText: en.auth.errors.invalid })).toBeVisible();
    await expect(page).toHaveURL(/\/login/);
  });

  test('PD with two-step turned on: password, then TOTP challenge, then own district', async ({ page }) => {
    const u = users().pd1!;
    await english(page.context());
    await signInPassword(page, u.email, u.password);
    await expect(page).toHaveURL(/\/mfa/);
    await page.goto(`/d/${u.districtCode}`);
    await expect(page).toHaveURL(/\/mfa/); // an aal1 session cannot reach the workspace
    await page.getByLabel(en.auth.mfa.code).fill('000000');
    await page.getByRole('button', { name: en.auth.mfa.verify }).click();
    await expect(page.getByText(en.auth.errors.code_invalid)).toBeVisible();
    await page.getByLabel(en.auth.mfa.code).fill(await freshCode(u.totpSecret!));
    await page.getByRole('button', { name: en.auth.mfa.verify }).click();
    await expect(page).toHaveURL(new RegExp(`/d/${u.districtCode}$`));
    // The PD's home is the role default dashboard chosen by permission (PD dashboard slice 1).
    await expect(page.locator('[data-dashboard="district_overview"]')).toBeVisible();
  });

  test('two-step is optional (OPEN_DECISIONS #45): PD2 signs in with a password, turns it on in My account, then is challenged', async ({ page }) => {
    const u = users().pd2!;
    await english(page.context());
    await signInPassword(page, u.email, u.password);
    await expect(page).toHaveURL(new RegExp(`/d/${u.districtCode}$`)); // no code asked: not set up, not required
    await page.goto('/me');
    await expect(page.getByTestId('two-step-status')).toHaveText(en.me.twoStepStatus.off);
    await page.getByRole('link', { name: en.me.setUpTwoStep }).click();
    await page.getByRole('button', { name: en.auth.mfa.enrolTitle }).click();
    await expect(page.getByRole('img', { name: en.auth.mfa.qrAlt })).toBeVisible();
    const secret = (await page.getByTestId('totp-secret').textContent())!.trim();
    await page.getByLabel(en.auth.mfa.code).fill(await freshCode(secret));
    await page.getByRole('button', { name: en.auth.mfa.verify }).click();
    await expect(page).not.toHaveURL(/\/mfa/);
    rememberTotp('pd2', secret); // later specs (dashboard.spec) sign pd2 in with this factor
    await page.goto('/me');
    await expect(page.getByTestId('two-step-status')).toHaveText(en.me.twoStepStatus.on);
    await page.getByRole('main').getByRole('button', { name: en.common.signOut }).click();
    await expect(page.getByRole('status').filter({ hasText: en.auth.notices.signed_out })).toBeVisible();
    await signInPassword(page, u.email, u.password);
    await expect(page.getByRole('heading', { name: en.auth.mfa.title })).toBeVisible(); // now asked every time
    await page.getByLabel(en.auth.mfa.code).fill(await freshCode(secret));
    await page.getByRole('button', { name: en.auth.mfa.verify }).click();
    await expect(page).toHaveURL(new RegExp(`/d/${u.districtCode}$`));
  });

  test('a stale session cookie (e.g. after a database reset) ends on the sign-in page, not in a redirect loop', async ({ page }) => {
    await english(page.context());
    await page.context().addCookies([{ name: 'serp_local_session', value: 'stale.from-an-old-database', url: ORIGIN }]);
    const response = await page.goto('/');
    expect(response?.ok()).toBe(true);
    await expect(page).toHaveURL(/\/login/);
    await expect(page.getByRole('heading', { name: en.auth.login.title })).toBeVisible();
    expect((await page.context().cookies()).map((c) => c.name)).not.toContain('serp_local_session');
  });

  test('password reset through the emailed link (local outbox)', async ({ page }) => {
    const u = users().dpm1!;
    await english(page.context());
    await page.goto('/login');
    await page.getByRole('link', { name: en.auth.login.forgot }).click();
    await expect(page.getByRole('heading', { name: en.auth.reset.title })).toBeVisible();
    await page.getByLabel(en.auth.login.email).fill(u.email);
    await page.getByRole('button', { name: en.auth.reset.submit }).click();
    await expect(page.getByRole('status').filter({ hasText: en.auth.reset.sent })).toBeVisible();
    const mail = outbox().filter((m) => m.kind === 'password_reset' && m.to === u.email).at(-1);
    expect(mail).toBeTruthy();
    await page.goto(mail!.link.replace(/^https?:\/\/[^/]+/, ''));
    await page.getByLabel(en.auth.reset.newPassword, { exact: true }).fill('short');
    await page.getByLabel(en.auth.reset.confirm, { exact: true }).fill('short');
    await page.getByRole('button', { name: en.auth.reset.save }).click();
    await expect(page.getByText(en.auth.errors.password_too_short)).toBeVisible();
    await page.getByLabel(en.auth.reset.newPassword, { exact: true }).fill('Reset-by-e2e-2026');
    await page.getByLabel(en.auth.reset.confirm, { exact: true }).fill('Reset-by-e2e-2026');
    await page.getByRole('button', { name: en.auth.reset.save }).click();
    await expect(page.getByRole('status').filter({ hasText: en.auth.notices.reset_done })).toBeVisible();
    rememberPassword(u.key, 'Reset-by-e2e-2026');
    await signInPassword(page, u.email, u.password);
    await expect(page.getByRole('alert').filter({ hasText: en.auth.errors.invalid })).toBeVisible();
    await signInPassword(page, u.email, 'Reset-by-e2e-2026');
    await expect(page).toHaveURL(new RegExp(`/d/${u.districtCode}$`));
  });

  test('an ended assignment signs in but gets "no access" and is signed out', async ({ page }) => {
    const u = users().ended1!;
    await english(page.context());
    await signInPassword(page, u.email, u.password);
    await expect(page).toHaveURL(/\/login\?notice=no_access/);
    await expect(page.getByRole('status').filter({ hasText: en.auth.notices.no_access })).toBeVisible();
    await page.goto(`/d/${u.districtCode}`);
    await expect(page).toHaveURL(/\/login/);
  });

  test('protected pages redirect to sign-in without a session', async ({ page }) => {
    await page.goto(`/d/${users().pd1!.districtCode}/geography`);
    await expect(page).toHaveURL(/\/login/);
    await page.goto('/me');
    await expect(page).toHaveURL(/\/login/);
  });

  test('a missing activity cookie ends the session (idle-timeout mechanism)', async ({ page }) => {
    const u = await signIn(page, 'apm1');
    await page.context().clearCookies({ name: 'serp_activity' });
    await page.goto(`/d/${u.districtCode}`);
    await expect(page).toHaveURL(/\/login\?notice=expired/);
    await page.goto(`/d/${u.districtCode}`);
    await expect(page).toHaveURL(/\/login/);
  });
});
