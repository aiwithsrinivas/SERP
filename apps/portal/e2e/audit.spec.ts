import { ORIGIN } from './port';
import { mkdirSync, readFileSync } from 'node:fs';
import { isAbsolute, join, resolve } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Browser, type Page } from '@playwright/test';
import te from '../../../packages/i18n/messages/te.json' with { type: 'json' };
import { en, signIn } from './helpers';

/**
 * Audit explorer and recycle bin end to end (DATABASE_DESIGN §11.1-§11.2) on the local stand-in. The District Admin adds two
 * product drafts and deletes both (Website Manager → Delete, with a reason); finds them in the recycle bin and restores one;
 * filters the audit log down to that product's history, opens the field-level diff of the delete, opens the event detail
 * and exports the filtered CSV (header, the product's id, no cell a spreadsheet would run as a formula). A PD (who reads
 * the audit log) is refused the recycle bin with HTTP 403. axe on every screen; screenshots (desktop + phone, en + te).
 */
test.describe.configure({ mode: 'serial' });
test.setTimeout(600_000);

const A = en.audit;
const R = en.recycleBin;
const W = en.website;
const PR = W.products;
const stamp = Date.now();
const KEEP = `E2E Bin Jam ${stamp}`;
const BACK = `E2E Bin Pickle ${stamp}`;
const SHOTS_ENV = process.env.E2E_SHOTS_DIR;
const SHOTS = SHOTS_ENV ? (isAbsolute(SHOTS_ENV) ? SHOTS_ENV : resolve(SHOTS_ENV)) : resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'audit');

async function audit(page: Page, label: string) {
  const result = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const bad = result.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical');
  expect(bad.map((v) => `${label}: ${v.id} (${v.impact}) ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)).toEqual([]);
}

async function as(browser: Browser, key: string): Promise<{ page: Page; district: string }> {
  const page = await (await browser.newContext({ acceptDownloads: true })).newPage();
  const u = await signIn(page, key);
  return { page, district: u.districtCode! };
}

const field = (page: Page, label: string, lang: 'English' | 'Telugu') =>
  page.getByLabel(`${label} (${lang === 'English' ? W.form.english : W.form.telugu})`, { exact: true });

/** Adds a product draft as the signed-in user and returns its id. */
async function addDraft(page: Page, district: string, name: string): Promise<string> {
  await page.goto(`/d/${district}/website/products/new`);
  await expect(page.getByLabel(PR.fields.category, { exact: true })).toBeVisible({ timeout: 90_000 });
  await page.getByLabel(PR.fields.category, { exact: true }).selectOption({ index: 1 });
  await field(page, PR.fields.name, 'English').fill(name);
  await page.getByRole('button', { exact: true, name: W.form.saveDraft }).click();
  await expect(page.getByRole('heading', { level: 1, name })).toBeVisible({ timeout: 60_000 });
  return page.url().split('?')[0]!.split('/').at(-1)!;
}

let keptId = '';
let backId = '';

test('District Admin: deletes two product drafts, finds them in the recycle bin, restores one; a PD gets 403', async ({ browser }) => {
  const da = await as(browser, 'da1');
  keptId = await addDraft(da.page, da.district, KEEP);
  backId = await addDraft(da.page, da.district, BACK);

  // Delete needs a reason (the database refuses an empty one too); then the draft goes to the bin.
  for (const id of [keptId, backId]) {
    await da.page.goto(`/d/${da.district}/website/products/${id}`);
    const del = da.page.getByTestId('product-delete');
    await expect(del).toBeVisible({ timeout: 60_000 });
    await del.locator('summary').click();
    await del.getByLabel(R.productDelete.reason, { exact: true }).fill('e2e: entered by mistake');
    await del.getByRole('button', { name: R.productDelete.confirm }).click();
    await da.page.waitForURL(/\/website\/products\?deleted=1/, { timeout: 60_000 });
    await expect(da.page.getByRole('status').filter({ hasText: R.productDelete.done })).toBeVisible();
  }
  // The deleted draft is gone from the register (404 on its page).
  expect((await da.page.goto(`/d/${da.district}/website/products/${backId}`))?.status()).toBe(404);

  await da.page.goto(`/d/${da.district}/recycle-bin`);
  await expect(da.page.getByRole('heading', { level: 1, name: R.title })).toBeVisible({ timeout: 90_000 });
  await audit(da.page, 'recycle bin');
  const card = da.page.locator(`[data-testid="recycle-card"][data-id="${backId}"]`);
  await expect(card).toBeVisible();
  await expect(card).toContainText(BACK);
  await expect(da.page.locator(`[data-testid="recycle-card"][data-id="${keptId}"]`)).toBeVisible();
  // The District Admin restores; only the Super Admin may delete permanently.
  await expect(card.getByTestId('recycle-purge')).toHaveCount(0);
  await card.getByTestId('recycle-restore').locator('summary').click();
  await card.getByLabel(R.restore.reason, { exact: true }).fill('e2e: needed after all');
  await card.getByRole('button', { name: R.restore.confirm, exact: true }).click();
  await da.page.waitForURL(/\/recycle-bin\?restored=1/, { timeout: 60_000 });
  await expect(da.page.getByRole('status').filter({ hasText: R.restored })).toBeVisible();
  await expect(da.page.locator(`[data-testid="recycle-card"][data-id="${backId}"]`)).toHaveCount(0);
  await expect(da.page.locator(`[data-testid="recycle-card"][data-id="${keptId}"]`)).toBeVisible();

  // Back in the register, still a draft.
  await da.page.goto(`/d/${da.district}/website/products/${backId}`);
  await expect(da.page.getByRole('heading', { level: 1, name: BACK })).toBeVisible({ timeout: 60_000 });
  await expect(da.page.locator('h1 + [data-status]')).toHaveText(W.status.draft);

  // A PD reads the audit log but has no recycle bin (no core.recycle.restore): 403, and no menu entry.
  const pd = await as(browser, 'pd1');
  const denied = await pd.page.goto(`/d/${pd.district}/recycle-bin`);
  expect(denied?.status()).toBe(403);
  await pd.page.goto(`/d/${pd.district}/audit`);
  await expect(pd.page.getByRole('heading', { level: 1, name: A.title })).toBeVisible({ timeout: 90_000 });
  await expect(pd.page.getByRole('link', { name: en.nav.items.recycleBin, exact: true })).toHaveCount(0);
});

test('District Admin: filters the audit log to one record, opens the diff and the event, exports CSV', async ({ browser }) => {
  const da = await as(browser, 'da1');
  await da.page.goto(`/d/${da.district}/audit`);
  await expect(da.page.getByRole('heading', { level: 1, name: A.title })).toBeVisible({ timeout: 90_000 });
  await audit(da.page, 'audit log');

  // Filter: record type and record id (the restored product), through the form.
  const form = da.page.getByTestId('audit-filters');
  await form.getByLabel(A.filters.type, { exact: true }).selectOption('content.products');
  await form.getByLabel(A.filters.record, { exact: true }).fill(backId);
  await form.getByRole('button', { name: A.filters.apply }).click();
  await da.page.waitForURL(/record=/, { timeout: 60_000 });
  const cards = da.page.getByTestId('audit-card');
  await expect(cards.first()).toBeVisible({ timeout: 60_000 });
  for (const action of ['insert', 'update', 'content_deleted', 'recycle_restored']) {
    await expect(da.page.locator(`[data-testid="audit-card"][data-action="${action}"]`).first(), action).toBeVisible();
  }
  await expect(da.page.locator('[data-testid="audit-card"]:not([data-type="content.products"])')).toHaveCount(0);
  await expect(da.page.locator('[data-testid="audit-card"][data-action="recycle_restored"]').first()).toContainText(A.actions.recycle_restored);

  // The field-level diff of the soft delete shows deleted_at going from empty to a time.
  const deleted = da.page.locator('[data-testid="audit-card"][data-action="update"]').last();
  await deleted.getByTestId('audit-changes').locator('summary').click();
  await expect(deleted.locator('[data-testid="audit-diff"] tr[data-field="deleted_at"]')).toBeVisible();
  await audit(da.page, 'audit log with an open diff');

  // The event detail: who, roles, the diff, and a link back to the product.
  await da.page.locator('[data-testid="audit-card"][data-action="content_deleted"]').first().getByRole('link').first().click();
  await expect(da.page.getByTestId('audit-event')).toBeVisible({ timeout: 60_000 });
  await expect(da.page.getByTestId('audit-event')).toContainText('e2e: entered by mistake');
  await expect(da.page.getByTestId('audit-record-link')).toHaveAttribute('href', `/d/${da.district}/website/products/${backId}`);
  // After a client navigation Next streams the page metadata in after the content: wait for the title before axe.
  await expect(da.page).toHaveTitle(/\S/, { timeout: 30_000 });
  await audit(da.page, 'audit event');
  await da.page.goBack();

  // CSV export of the filtered set: header in the UI language, the record, every cell safe from formula injection.
  const [download] = await Promise.all([da.page.waitForEvent('download'), da.page.getByTestId('audit-export').click()]);
  expect(download.suggestedFilename()).toMatch(/^audit-.+\.csv$/);
  const csv = readFileSync((await download.path())!, 'utf8');
  const lines = csv.replace(/^﻿/, '').split('\r\n').filter(Boolean);
  expect(lines[0]).toContain(A.csv.at);
  expect(lines.length).toBeGreaterThanOrEqual(5);
  expect(lines.slice(1).every((l) => l.includes(backId))).toBe(true);
  expect(lines.some((l) => /(^|,)[=+@]/.test(l))).toBe(false);

  // The export itself is now in the audit log.
  await da.page.goto(`/d/${da.district}/audit?type=audit.events&action=export`);
  await expect(da.page.locator('[data-testid="audit-card"][data-action="export"]').first()).toBeVisible({ timeout: 60_000 });

  // A filter the database refuses is a plain message, not an error page.
  await da.page.goto(`/d/${da.district}/audit?from=2026-12-01&to=2026-11-01`);
  await expect(da.page.getByRole('alert').filter({ hasText: A.errors.invalid })).toBeVisible({ timeout: 60_000 });
});

const SCREENS = [['01-audit', '/audit'], ['02-audit-record', `/audit?type=content.products`], ['03-recycle-bin', '/recycle-bin']] as const;

for (const [viewport, size] of [['desktop', { width: 1366, height: 900 }], ['phone', { width: 390, height: 844 }]] as const) {
  for (const locale of ['en', 'te'] as const) {
    test(`axe and screenshots: audit log and recycle bin (${viewport}, ${locale})`, async ({ browser }) => {
      test.setTimeout(900_000);
      mkdirSync(SHOTS, { recursive: true });
      const da = await as(browser, 'da1');
      await da.page.setViewportSize(size);
      await da.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      const T = locale === 'te' ? te : en;
      for (const [name, path] of SCREENS) {
        await da.page.goto(`/d/${da.district}${path}`).catch(() => da.page.goto(`/d/${da.district}${path}`));
        await expect(da.page.locator('html')).toHaveAttribute('lang', locale);
        await expect(da.page.getByRole('heading', { level: 1, name: name.includes('recycle') ? T.recycleBin.title : T.audit.title }))
          .toBeVisible({ timeout: 90_000 });
        if (name === '02-audit-record') {
          await da.page.getByTestId('audit-changes').first().locator('summary').click();
        }
        await da.page.waitForLoadState('networkidle');
        await audit(da.page, `${name} ${viewport} ${locale}`);
        if (viewport === 'phone') {
          expect(await da.page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth), `${name} scrolls sideways`).toBeLessThanOrEqual(1);
        }
        await da.page.screenshot({ path: join(SHOTS, `portal-${name}-${viewport}-${locale}.png`), fullPage: true });
      }
    });
  }
}
