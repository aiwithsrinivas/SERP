import { expect, test, type Page } from '@playwright/test';
import { en, signIn, users } from './helpers';

const primaryNav = (p: Page) => p.getByRole('navigation', { name: en.nav.primary });

test.describe('district and geography scope (RLS end to end)', () => {
  test('PD sees own district only; another district by URL is access denied (403)', async ({ page }) => {
    const all = users();
    const u = await signIn(page, 'pd1');
    await expect(page).toHaveURL(new RegExp(`/d/${u.districtCode}$`));
    await expect(page.getByTestId('current-district')).toBeVisible();
    const response = await page.goto(`/d/${all.pd2!.districtCode}`);
    expect(response?.status()).toBe(403);
    await expect(page.getByRole('heading', { name: en.common.accessDeniedTitle })).toBeVisible();
    const geo = await page.goto(`/d/${all.pd2!.districtCode}/geography`);
    expect(geo?.status()).toBe(403);
  });

  test('APM sees only the villages of its own mandal; other mandals by URL are denied', async ({ page, browser }) => {
    const pdPage = await (await browser.newContext()).newPage();
    const pd = await signIn(pdPage, 'pd1');
    await pdPage.goto(`/d/${pd.districtCode}/geography`);
    await expect(pdPage.getByTestId('mandal-table').locator('tbody tr').nth(1)).toBeVisible();
    const mandalLinks = await pdPage.getByTestId('mandal-table').getByRole('link')
      .evaluateAll((els) => els.map((e) => [e.textContent ?? '', (e as HTMLAnchorElement).getAttribute('href') ?? '']));
    expect(mandalLinks.length).toBeGreaterThan(1);

    const u = await signIn(page, 'apm1');
    await page.goto(`/d/${u.districtCode}/geography`);
    const rows = page.getByTestId('mandal-table').locator('tbody tr');
    await expect(rows).toHaveCount(1);
    await expect(rows.first()).toContainText(u.scopeName!);
    await rows.first().getByRole('link').click();
    await expect(page.getByTestId('village-table').locator('tbody tr').first()).toBeVisible();

    const other = mandalLinks.find(([name]) => name !== u.scopeName)!;
    const denied = await page.goto(other[1]!);
    expect(denied?.status()).toBe(403);
  });

  test('navigation differs by permission', async ({ page, browser }) => {
    const u = await signIn(page, 'da1');
    await page.goto(`/d/${u.districtCode}`);
    await expect(primaryNav(page).getByRole('link', { name: en.nav.items.addUser })).toBeVisible();
    await expect(primaryNav(page).getByRole('link', { name: en.nav.items.staff })).toBeVisible();

    const pdPage = await (await browser.newContext()).newPage();
    const pd = await signIn(pdPage, 'pd1');
    await pdPage.goto(`/d/${pd.districtCode}`);
    await expect(primaryNav(pdPage).getByRole('link', { name: en.nav.items.staff })).toBeVisible();
    await expect(primaryNav(pdPage).getByRole('link', { name: en.nav.items.addUser })).toHaveCount(0);
    const direct = await pdPage.goto(`/d/${pd.districtCode}/staff/invite`);
    expect(direct?.status()).toBe(403);
    const add = await pdPage.goto(`/d/${pd.districtCode}/staff/new`);
    expect(add?.status()).toBe(403);

    const apmPage = await (await browser.newContext()).newPage();
    const apm = await signIn(apmPage, 'apm1');
    await apmPage.goto(`/d/${apm.districtCode}/staff`);
    // The APM's mandal holds the APM and the demo CRP and IFC Anchor of that mandal (field slice); district staff stay out of scope.
    const cards = apmPage.getByTestId('staff-table').getByTestId('staff-card');
    await expect(cards).toHaveCount(3);
    await expect(cards.filter({ hasText: 'Demo APM' })).toHaveCount(1);
    await expect(cards.filter({ hasText: 'Demo DPM' })).toHaveCount(0);
  });

  test('Super Admin chooses among all districts', async ({ page }) => {
    await signIn(page, 'super');
    await expect(page.getByRole('heading', { name: en.chooser.title })).toBeVisible();
    expect(await page.getByRole('list', { name: en.chooser.title }).getByRole('listitem').count()).toBeGreaterThan(2);
  });
});
