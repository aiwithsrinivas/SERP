import { expect, test } from '@playwright/test';
import { en, english, outbox, signIn, signInPassword } from './helpers';

test('invite -> accept -> sign in as the new user', async ({ page, browser }) => {
  const da = await signIn(page, 'da1');
  await page.goto(`/d/${da.districtCode}/staff`);
  await page.getByRole('main').getByRole('link', { name: en.users.inviteInstead }).click();
  const email = `invitee.${Date.now()}@example.invalid`;
  await page.getByLabel(en.invite.email, { exact: true }).fill(email);
  await page.getByLabel(en.invite.fullName, { exact: true }).fill('Demo Invitee E2E');
  const roleSelect = page.getByLabel(en.invite.role, { exact: true });
  const options = await roleSelect.locator('option').allTextContents();
  const nonMfa = options.filter((o) => o !== '—' && !o.includes(en.invite.mfaRole)).at(-1)!;
  await roleSelect.selectOption({ label: nonMfa });
  await page.getByRole('button', { name: en.invite.submit }).click();
  await expect(page.getByRole('status').filter({ hasText: email })).toBeVisible();

  await page.goto(`/d/${da.districtCode}/staff`);
  await expect(page.getByTestId('invitation-table')).toContainText(email);

  const link = outbox().filter((m) => m.kind === 'invitation' && m.to === email).at(-1)!.link;
  const path = link.replace(/^https?:\/\/[^/]+/, '');
  const invitee = await (await browser.newContext()).newPage();
  await english(invitee.context());
  await invitee.goto(path);
  await expect(invitee.getByRole('heading', { name: en.auth.invite.title })).toBeVisible();
  await expect(invitee.getByText(email)).toBeVisible();
  await invitee.getByLabel(en.auth.invite.password, { exact: true }).fill('Invitee-pass-2026');
  await invitee.getByLabel(en.auth.invite.confirm, { exact: true }).fill('Invitee-pass-2026');
  await invitee.getByRole('button', { name: en.auth.invite.submit }).click();
  await expect(invitee.getByRole('status').filter({ hasText: en.auth.notices.invite_accepted })).toBeVisible();

  await signInPassword(invitee, email, 'Invitee-pass-2026');
  await expect(invitee).toHaveURL(new RegExp(`/d/${da.districtCode}$`));

  // The link works once.
  await invitee.goto(path);
  await expect(invitee.getByRole('alert').filter({ hasText: en.auth.invite.used })).toBeVisible();

  await page.reload();
  await expect(page.getByTestId('staff-table')).toContainText(email);
});
