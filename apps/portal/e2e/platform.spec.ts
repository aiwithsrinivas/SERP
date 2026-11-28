import AxeBuilder from '@axe-core/playwright';
import { mkdirSync } from 'node:fs';
import { isAbsolute, join, resolve } from 'node:path';
import { expect, test, type Page } from '@playwright/test';
import { en, signIn, users } from './helpers';
import { ORIGIN } from './port';

/**
 * Platform Control end to end (DATABASE_DESIGN §3.5; ADR-26) on the local stand-in: the Super Admin onboards a planned
 * district from the LGD list (it stays planned), disables the buyer hub in a pilot district (its nav item disappears and its
 * route shows the "not enabled in this district" notice, HTTP 403) and enables it again, and toggles a feature flag off and
 * on with a reason; a District Admin without delegation has no Platform entry and is refused the Platform pages. axe on every
 * screen; screenshots desktop + phone, en + te (E2E_SHOTS_DIR, default .local/portal-shots/platform). Every change is undone
 * except the onboarding (a planned district stays invisible to the public site).
 */
const P = en.platform;
const SHOTS_ENV = process.env.E2E_SHOTS_DIR;
const SHOTS = SHOTS_ENV ? (isAbsolute(SHOTS_ENV) ? SHOTS_ENV : resolve(SHOTS_ENV)) : resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'platform');
const pilot = () => users().da1!.districtCode!;

async function audit(page: Page, label: string) {
  const result = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const bad = result.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical');
  expect(bad.map((v) => `${label}: ${v.id} (${v.impact}) ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)).toEqual([]);
}

const moduleCard = (page: Page, key: string) => page.locator(`[data-testid="pc-module-card"][data-module="${key}"]`);
const flagCard = (page: Page, key: string) => page.locator(`[data-testid="pc-flag-card"][data-key="${key}"]`);

test.describe.configure({ mode: 'serial', timeout: 400_000 });

test('Super Admin: onboards a planned district, disables and re-enables a module, toggles a flag', async ({ page }) => {
  await signIn(page, 'super');
  const root = `/d/${pilot()}/platform`;

  // Overview and the Platform entry in the navigation.
  await page.goto(root);
  await expect(page.getByRole('heading', { name: P.title, level: 1 })).toBeVisible({ timeout: 120_000 });
  await expect(page.getByRole('navigation', { name: en.nav.primary }).getByRole('link', { name: en.nav.items.platform })).toHaveCount(1);
  await audit(page, 'platform overview');

  // Districts list: cards, grouped by status.
  await page.goto(`${root}/districts`);
  await expect(page.getByRole('heading', { name: P.districts.title, level: 1 })).toBeVisible({ timeout: 90_000 });
  await expect(page.locator('[data-testid="pc-district-card"][data-status="pilot"]').first()).toBeVisible();
  await audit(page, 'districts');

  // ===== onboard a planned district from the LGD list ===========================================
  await page.goto(`${root}/districts/new`);
  await expect(page.getByRole('heading', { name: P.onboard.title, level: 1 })).toBeVisible({ timeout: 90_000 });
  await audit(page, 'onboard');
  const select = page.getByLabel(P.onboard.district);
  const code = await select.locator('option').nth(1).getAttribute('value');
  expect(code).toBeTruthy();
  await select.selectOption(code!);
  await page.getByLabel(P.onboard.nameTe).fill('పరీక్ష జిల్లా');
  await expect(page.getByLabel(P.onboard.useDefaults)).toBeChecked();
  await page.getByRole('button', { name: P.onboard.submit }).click();
  await page.waitForURL(new RegExp(`/platform/districts/${code}\\?onboarded=1`), { timeout: 90_000 });
  await expect(page.getByText(P.onboard.done)).toBeVisible();
  const record = page.getByTestId('pc-district-record');
  await expect(record).toHaveAttribute('data-status', 'planned');
  await expect(page.getByTestId('pc-district-onboarded')).toBeVisible();
  await expect(page.getByText(P.domains.configOnly)).toBeVisible();
  await audit(page, 'district record');
  // Suspending asks for the typed district code.
  await page.getByLabel(P.status.new).selectOption('suspended');
  await page.getByLabel(P.status.reason).fill('Typed confirmation check');
  await page.getByRole('button', { name: P.status.submit }).click();
  await expect(page.getByText(en.platform.validation.confirmDistrict).first()).toBeVisible();
  await expect(record).toHaveAttribute('data-status', 'planned');

  // ===== disable a module in a pilot district ========================================================
  await page.goto(`${root}/modules`);
  await expect(page.getByRole('heading', { name: P.modules.title, level: 1 })).toBeVisible({ timeout: 90_000 });
  await audit(page, 'modules');
  const market = moduleCard(page, 'market');
  await expect(market).toHaveAttribute('data-status', 'enabled');
  await market.getByRole('combobox').selectOption('disabled');
  await market.getByRole('button', { name: new RegExp(`^${P.modules.apply}`) }).click();
  await expect(market.getByText(P.modules.done.disabled)).toBeVisible({ timeout: 60_000 });
  await expect(moduleCard(page, 'market')).toHaveAttribute('data-status', 'disabled', { timeout: 60_000 });

  // A module others need cannot be disabled (the database refuses; plain message).
  const programmes = moduleCard(page, 'programmes');
  await programmes.getByRole('combobox').selectOption('disabled');
  await programmes.getByRole('button', { name: new RegExp(`^${P.modules.apply}`) }).click();
  await expect(programmes.getByRole('alert')).toBeVisible({ timeout: 60_000 });
  await expect(moduleCard(page, 'programmes')).toHaveAttribute('data-status', 'enabled');

  // The nav item disappears and the route shows the notice (403, not a crash).
  await page.goto(`/d/${pilot()}`);
  const primary = page.getByRole('navigation', { name: en.nav.primary });
  await expect(primary.getByRole('link', { name: en.nav.items.dashboard, exact: true })).toHaveCount(1, { timeout: 90_000 });
  await expect(primary.getByRole('link', { name: en.market.nav })).toHaveCount(0);
  const denied = await page.goto(`/d/${pilot()}/market`);
  expect(denied?.status()).toBe(403);
  await expect(page.getByTestId('denied-module')).toBeVisible();
  await expect(page.getByRole('heading', { name: P.denied.moduleTitle, level: 1 })).toBeVisible();
  await audit(page, 'module not enabled');

  // Enable it again.
  await page.goto(`${root}/modules`);
  const again = moduleCard(page, 'market');
  await expect(again).toHaveAttribute('data-status', 'disabled', { timeout: 90_000 });
  await again.getByRole('combobox').selectOption('enabled');
  await again.getByRole('button', { name: new RegExp(`^${P.modules.apply}`) }).click();
  await expect(moduleCard(page, 'market')).toHaveAttribute('data-status', 'enabled', { timeout: 60_000 });
  const open = await page.goto(`/d/${pilot()}/market`);
  expect(open?.status()).toBe(200);
  await expect(page.getByRole('navigation', { name: en.nav.primary }).getByRole('link', { name: en.market.nav })).toHaveCount(1, { timeout: 90_000 });

  // ===== toggle a feature flag (global) with a reason ================================================
  await page.goto(`${root}/flags`);
  await expect(page.getByRole('heading', { name: P.flags.title, level: 1 })).toBeVisible({ timeout: 90_000 });
  await audit(page, 'flags');
  const hint = flagCard(page, 'fieldapp.install_hint');
  await expect(hint.getByTestId('pc-flag-global')).toHaveText(P.flags.on);
  const globalForm = hint.locator('[data-testid="pc-flag-form"][data-scope="platform"]');
  await globalForm.getByRole('button', { name: new RegExp(`^${P.flags.turnOff}`) }).click();
  await expect(globalForm.getByText(P.validation.reason)).toBeVisible();
  await globalForm.getByRole('textbox').fill('e2e: phones set up centrally');
  await globalForm.getByRole('button', { name: new RegExp(`^${P.flags.turnOff}`) }).click();
  await expect(flagCard(page, 'fieldapp.install_hint').getByTestId('pc-flag-global')).toHaveText(P.flags.off, { timeout: 60_000 });
  await expect(flagCard(page, 'fieldapp.install_hint')).toHaveAttribute('data-effective', 'off');
  const back = flagCard(page, 'fieldapp.install_hint').locator('[data-testid="pc-flag-form"][data-scope="platform"]');
  await back.getByRole('textbox').fill('e2e: back to the default');
  await back.getByRole('button', { name: new RegExp(`^${P.flags.turnOn}`) }).click();
  await expect(flagCard(page, 'fieldapp.install_hint').getByTestId('pc-flag-global')).toHaveText(P.flags.on, { timeout: 60_000 });

  // Maintenance screen opens (nothing switched on here).
  await page.goto(`${root}/maintenance`);
  await expect(page.getByRole('heading', { name: P.maintenance.title, level: 1 })).toBeVisible({ timeout: 90_000 });
  await audit(page, 'maintenance');
});

test('District Admin without delegation: no Platform entry, Platform pages refused, modules read-only', async ({ page }) => {
  await signIn(page, 'da1');
  await page.goto(`/d/${pilot()}`);
  const primary = page.getByRole('navigation', { name: en.nav.primary });
  await expect(primary.getByRole('link', { name: en.nav.items.dashboard, exact: true })).toHaveCount(1, { timeout: 120_000 });
  await expect(primary.getByRole('link', { name: en.nav.items.platform })).toHaveCount(0);
  for (const path of ['/platform', '/platform/districts', '/platform/districts/new', '/platform/flags', '/platform/maintenance']) {
    const res = await page.goto(`/d/${pilot()}${path}`);
    expect(res?.status(), path).toBe(403);
  }
  // The module list opens read-only (core.module.enable without a delegation allow: request only).
  await page.goto(`/d/${pilot()}/platform/modules`);
  await expect(page.getByRole('heading', { name: P.modules.title, level: 1 })).toBeVisible({ timeout: 90_000 });
  await expect(page.getByTestId('pc-modules-read-only')).toBeVisible();
  await expect(page.getByTestId('pc-module-form')).toHaveCount(0);
  await audit(page, 'modules (DA read-only)');
});

for (const viewport of ['desktop', 'phone'] as const) {
  for (const locale of ['en', 'te'] as const) {
    test(`axe and screenshots: Platform Control screens (${viewport}, ${locale})`, async ({ page }) => {
      mkdirSync(SHOTS, { recursive: true });
      await signIn(page, 'super');
      await page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      await page.setViewportSize(viewport === 'phone' ? { width: 390, height: 844 } : { width: 1366, height: 900 });
      const root = `/d/${pilot()}/platform`;
      const screens: [string, string][] = [
        ['overview', root], ['districts', `${root}/districts`], ['onboard', `${root}/districts/new`],
        ['record', `${root}/districts/${pilot()}`], ['modules', `${root}/modules`], ['flags', `${root}/flags`],
        ['maintenance', `${root}/maintenance`],
      ];
      for (const [name, path] of screens) {
        const res = await page.goto(path);
        expect(res?.status(), path).toBe(200);
        await expect(page.locator('h1').first()).toBeVisible({ timeout: 120_000 });
        await page.waitForLoadState('networkidle');
        await audit(page, `${name} ${viewport} ${locale}`);
        await page.screenshot({ path: join(SHOTS, `${name}-${viewport}-${locale}.png`), fullPage: true });
      }
    });
  }
}
