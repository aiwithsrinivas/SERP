import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Locator, type Page } from '@playwright/test';
import { en, signIn, users } from './helpers';

/**
 * Settings, designations and delegation end to end (DATABASE_DESIGN §7.1-§7.3; ADR-11) on the local stand-in: the District
 * Admin changes a delegated district setting (typed editor validation, then reset to default) and is refused a
 * platform-wide one even when the form is tampered with; the Super Admin changes a platform default, a district value,
 * confirms a designation and adds / removes a delegation exception. Every change is undone so later specs see the seeds.
 */
const S = en.settings;

async function audit(page: Page, label: string) {
  const result = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const bad = result.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical');
  expect(bad.map((v) => `${label}: ${v.id} (${v.impact}) ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)).toEqual([]);
}

const card = (page: Page, key: string): Locator => page.locator(`[data-testid="setting-card"][data-key="${key}"]`);
const district = () => users().da1!.districtCode!;

test.describe.configure({ mode: 'serial', timeout: 300_000 });

test('District Admin: changes a delegated setting, sees validation, resets to default; platform-wide settings are refused', async ({ page }) => {
  await signIn(page, 'da1');
  await page.goto(`/d/${district()}/settings`);
  await expect(page.getByRole('heading', { name: S.title, level: 1 })).toBeVisible({ timeout: 90_000 });
  await expect(page.getByRole('navigation', { name: S.tabsLabel }).getByRole('link', { name: S.tabs.platform })).toHaveCount(0);
  await audit(page, 'settings (DA)');

  const threshold = card(page, 'inst.completeness.low_threshold');
  await expect(threshold.getByTestId('setting-source')).toHaveText(S.source.platform);
  await expect(threshold.getByTestId('setting-who')).toContainText(S.who.you);

  // The typed editor refuses a value outside the definition's range before anything is saved.
  const input = threshold.getByLabel(S.editor.label);
  await input.fill('150');
  await threshold.getByRole('button', { name: S.editor.save, exact: true }).click();
  await expect(threshold.getByText(S.validation.range)).toBeVisible();

  await input.fill('80');
  await threshold.getByRole('button', { name: S.editor.save, exact: true }).click();
  await expect(threshold.getByText(S.saved)).toBeVisible();
  await expect(threshold.getByTestId('setting-source')).toHaveText(S.source.district);
  await expect(threshold.getByTestId('setting-effective')).toContainText('80');
  await expect(threshold.getByTestId('setting-platform')).toContainText('70');

  // A platform-wide setting has no editor for the District Admin ...
  const maxRows = card(page, 'exchange.import.max_rows');
  await expect(maxRows.getByTestId('setting-who')).toContainText(S.who.platformWide);
  await expect(maxRows.getByTestId('setting-form')).toHaveCount(0);
  // ... and the database refuses it even if a form is tampered with to send that key.
  await threshold.locator('input[name="key"]').first().evaluate((el) => { (el as HTMLInputElement).value = 'exchange.import.max_rows'; });
  await input.fill('100');
  await threshold.getByRole('button', { name: S.editor.save, exact: true }).click();
  await expect(threshold.getByText(S.errors.platform_only)).toBeVisible();
  // A setting the Super Admin has not delegated reads "Set by Super Admin".
  await expect(card(page, 'public_site.enabled').getByTestId('setting-who')).toContainText(S.who.superAdmin);

  // Platform defaults are not open to the District Admin.
  const denied = await page.goto(`/d/${district()}/settings/platform`);
  expect(denied?.status()).toBe(403);

  // Reset to default; the history lists the changes.
  await page.goto(`/d/${district()}/settings`);
  const again = card(page, 'inst.completeness.low_threshold');
  await again.getByRole('button', { name: S.editor.reset }).click();
  await expect(again.getByText(S.resetDone)).toBeVisible();
  await expect(again.getByTestId('setting-source')).toHaveText(S.source.platform);
  await again.getByRole('link', { name: new RegExp(`^${S.history}`) }).click();
  await expect(page.getByTestId('setting-history')).toContainText(S.historyEvent.reset);
  await expect(page.getByTestId('setting-history')).toContainText(S.historyEvent.set);
  await audit(page, 'setting history');

  // Designations and delegation: read-only for the District Admin.
  await page.goto(`/d/${district()}/settings/designations`);
  await expect(page.getByRole('heading', { name: S.designations.title, level: 1 })).toBeVisible({ timeout: 60_000 });
  await expect(page.getByTestId('designation-form')).toHaveCount(0);
  await expect(page.getByTestId('designation-row').first()).toBeVisible();
  await audit(page, 'designations (DA)');
  await page.goto(`/d/${district()}/settings/delegation`);
  await expect(page.getByRole('heading', { name: S.delegation.title, level: 1 })).toBeVisible({ timeout: 60_000 });
  await expect(page.getByTestId('delegation-read-only')).toBeVisible();
  await expect(page.getByTestId('delegation-matrix')).toBeVisible();
  await expect(page.getByTestId('delegation-add')).toHaveCount(0);
  await audit(page, 'delegation (DA)');
});

test('Super Admin: platform default, a district value, a designation and a delegation exception', async ({ page }) => {
  await signIn(page, 'super');
  await page.goto(`/d/${district()}/settings/platform`);
  await expect(page.getByRole('heading', { name: S.platformTitle, level: 1 })).toBeVisible({ timeout: 90_000 });
  await audit(page, 'platform defaults');

  // A platform default: change, then restore.
  const selfMax = card(page, 'exchange.commit.self_max_rows');
  const field = selfMax.getByLabel(S.editor.label);
  const original = await field.inputValue();
  await field.fill('250');
  await selfMax.getByRole('button', { name: S.editor.saveDefault }).click();
  await expect(selfMax.getByText(S.saved)).toBeVisible();
  await expect(selfMax.getByTestId('setting-platform')).toContainText('250');
  await page.reload();
  const reloaded = card(page, 'exchange.commit.self_max_rows');
  await reloaded.getByLabel(S.editor.label).fill(original);
  await reloaded.getByRole('button', { name: S.editor.saveDefault }).click();
  await expect(reloaded.getByText(S.saved)).toBeVisible();
  // demo.data.present is shown, never editable.
  await expect(card(page, 'demo.data.present').getByTestId('setting-form')).toHaveCount(0);

  // A district value of a listed-value setting, then reset.
  await page.goto(`/d/${district()}/settings`);
  const reveal = card(page, 'mkt.buyer.reveal_level');
  await reveal.getByLabel(S.editor.label).selectOption({ label: S.values.mkt_buyer_reveal_level.state });
  await reveal.getByRole('button', { name: S.editor.save, exact: true }).click();
  await expect(reveal.getByText(S.saved)).toBeVisible();
  await expect(reveal.getByTestId('setting-source')).toHaveText(S.source.district);
  await reveal.getByRole('button', { name: S.editor.reset }).click();
  await expect(reveal.getByText(S.resetDone)).toBeVisible();
  await expect(reveal.getByTestId('setting-source')).toHaveText(S.source.platform);

  // Confirm the first designation's suggestion.
  await page.goto(`/d/${district()}/settings/designations`);
  const first = page.getByTestId('designation-row').first();
  await expect(first.getByTestId('designation-status')).toContainText(S.designations.statusLabel.to_confirm, { timeout: 60_000 });
  await first.getByRole('button', { name: new RegExp(`^${S.designations.confirm}`) }).click();
  await expect(first.getByText(S.designations.confirmed)).toBeVisible();
  await page.reload();
  await expect(page.getByTestId('designation-row').first().getByTestId('designation-status'))
    .toContainText(S.designations.statusLabel.confirmed);
  await expect(page.getByTestId('designation-row').first().getByTestId('designation-status')).toContainText(users().super!.name);
  await audit(page, 'designations (Super Admin)');

  // A district exception: the District Admin may not change the threshold here; then remove it again.
  await page.goto(`/d/${district()}/settings/delegation`);
  const add = page.getByTestId('delegation-add');
  await expect(add).toBeVisible({ timeout: 60_000 });
  await audit(page, 'delegation (Super Admin)');
  await add.getByLabel(S.delegation.add.capability).selectOption('settings.write:inst.completeness.low_threshold');
  await add.getByLabel(S.delegation.add.role).selectOption({ label: users().da1!.roleName });
  await add.getByLabel(S.delegation.add.scope).selectOption('district');
  await add.getByLabel(S.delegation.add.effect).selectOption('deny');
  await add.getByRole('button', { name: S.delegation.add.submit }).click();
  await expect(add.getByText(S.validation.reason)).toBeVisible();
  await add.getByLabel(S.delegation.reason).fill('e2e: the State sets this here');
  await add.getByRole('button', { name: S.delegation.add.submit }).click();
  await expect(add.getByText(S.delegation.added)).toBeVisible();

  const exception = page.locator('[data-testid="delegation-row"][data-capability="settings.write:inst.completeness.low_threshold"][data-scope="district"]');
  await expect(exception).toBeVisible();
  await expect(exception).toContainText(S.delegation.effect.deny);
  await exception.getByPlaceholder(S.delegation.removeReason).fill('e2e: back to the rule for all districts');
  await exception.getByRole('button', { name: new RegExp(`^${S.delegation.remove}`) }).click();
  await expect(exception).toHaveCount(0);
});
