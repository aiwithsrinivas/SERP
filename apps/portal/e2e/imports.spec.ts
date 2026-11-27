import { ORIGIN } from './port';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Browser, type Page } from '@playwright/test';
import { en, signIn, users } from './helpers';

/**
 * Import templates for CHC, IFC, women-entrepreneur units, targets and figures (DATABASE_DESIGN §9.1.1). The District Admin
 * imports the DRDA's mandal-wise "target & achievement" sheet as it is (indicators, programme, as-of date and source given
 * once as fixed values, amounts in ₹ lakh) — map -> validate -> commit -> rollback; the DPM uploads and validates one
 * synthetic file per other new template; the sample files carry one marked example row; axe on the new pages.
 * Fixtures are synthetic (e2e/fixtures/imports), with the place filled in from the demo users at run time.
 */
const X = en.exchange;
const K = X.importKit;
const stamp = Date.now().toString(36).toUpperCase();
const FIXTURES = resolve(__dirname, 'fixtures', 'imports');

async function audit(page: Page, label: string) {
  const result = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const bad = result.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical');
  expect(bad.map((v) => `${label}: ${v.id} (${v.impact}) ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)).toEqual([]);
}

async function as(browser: Browser, key: string): Promise<{ page: Page; d: string }> {
  const page = await (await browser.newContext()).newPage();
  const u = await signIn(page, key);
  return { page, d: `/d/${u.districtCode}` };
}

function fixture(name: string, mandal: string): Buffer {
  const asOf = fixtureDate();
  const text = readFileSync(resolve(FIXTURES, name), 'utf8')
    .replaceAll('{{MANDAL}}', mandal).replaceAll('{{STAMP}}', stamp).replaceAll('{{STAMPNUM}}', String(Date.now() % 1000)).replaceAll('{{ASOF}}', asOf);
  return Buffer.from(`﻿${text}`);
}

async function upload(page: Page, d: string, template: string, file: string, mandal: string): Promise<string> {
  await page.goto(`${d}/exchange/new`);
  await page.getByLabel(X.new.template, { exact: true }).selectOption(template);
  await page.getByRole('radio', { name: 'District register' }).check();
  await page.locator('#f-file').setInputFiles({ name: file, mimeType: 'text/csv', buffer: fixture(file, mandal) });
  await page.getByRole('button', { exact: true, name: X.new.upload }).click();
  await expect(page.getByRole('heading', { level: 2, name: X.map.title })).toBeVisible({ timeout: 90_000 });
  return page.url().split('/').at(-1)!.split('?')[0]!;
}

/** Gives a template column one value for every row in the Map step. */
async function fix(page: Page, key: string, value: string) {
  await page.locator(`#map-${key}`).selectOption('__fixed__');
  await page.locator(`#map-${key}-fixed`).fill(value);
}

async function validate(page: Page) {
  await page.getByRole('button', { exact: true, name: X.map.submit }).click();
  await expect(page.getByRole('status').filter({ hasText: X.done.validated })).toBeVisible({ timeout: 90_000 });
}

test('District Admin imports the DRDA mandal-wise target & achievement sheet as it is, commits and rolls it back', async ({ browser }) => {
  test.setTimeout(300_000);
  const mandal = users().apm1!.scopeName!;
  const da = await as(browser, 'da1');

  // The template matches the sheet; its sample has one marked example row.
  await da.page.goto(`${da.d}/exchange/templates/proj.figure_pair`);
  await expect(da.page.getByTestId('column-table')).toContainText('Target members');
  await audit(da.page, 'template proj.figure_pair');
  const csv = await da.page.request.get(`${ORIGIN}${da.d}/exchange/templates/proj.figure_pair/file?format=csv`);
  expect(csv.status()).toBe(200);
  const lines = (await csv.text()).trim().split(/\r\n/);
  expect(lines).toHaveLength(2);
  expect(lines[0]).toContain('Target members');
  expect(lines[1]).toContain('EXAMPLE');

  const batch = await upload(da.page, da.d, 'proj.figure_pair', 'drda-target-achievement.csv', mandal);
  // The sheet's own columns are suggested; the rest is given once for the file.
  await expect(da.page.locator('#map-target_members')).toHaveValue('Target members');
  await expect(da.page.locator('#map-mandal')).toHaveValue('Mandal');
  await fix(da.page, 'members_indicator', 'credit.linkage_members');
  await fix(da.page, 'amount_indicator', 'credit.linkage_amount');
  await fix(da.page, 'programme', 'fund.bank_linkage');
  await fix(da.page, 'unit', 'inr_lakh');
  await fix(da.page, 'as_of', fixtureDate());
  await fix(da.page, 'source_note', `E2E synthetic target and achievement sheet ${stamp}`);
  await expect(da.page.getByLabel(K.map.fixedLabel.replace('{column}', 'As of'))).toBeVisible();
  await audit(da.page, 'map step with fixed values');
  await validate(da.page);
  await expect(da.page.locator('[data-action="insert"] dd')).toHaveText('2');
  await audit(da.page, 'review step');

  await da.page.getByRole('button', { exact: true, name: 'Commit 2 rows' }).click();
  await expect(da.page.getByRole('status').filter({ hasText: X.done.committed })).toBeVisible({ timeout: 90_000 });
  await expect(da.page.getByTestId('result-counts')).toContainText('2');
  // The written figures link to their records.
  await expect(da.page.getByTestId('result-table').getByRole('link')).toHaveCount(2);

  await da.page.getByLabel(X.rollback.reason, { exact: true }).fill('E2E: synthetic sheet');
  await da.page.getByRole('button', { exact: true, name: X.rollback.submit }).click();
  await expect(da.page.getByRole('status').filter({ hasText: X.done.rolled_back })).toBeVisible({ timeout: 90_000 });
  await expect(da.page.locator('h1 + [data-batch-status]')).toHaveText(X.status.rolled_back);
  await expect(da.page.getByText(/exchange:|55000|42501/)).toHaveCount(0);
  expect(batch).toMatch(/^[0-9a-f-]{36}$/);
});

function fixtureDate(): string {
  const day = new Date(Date.now() - 2 * 86_400_000);
  return `${String(day.getDate()).padStart(2, '0')}/${String(day.getMonth() + 1).padStart(2, '0')}/${day.getFullYear()}`;
}

test('DPM uploads and validates one synthetic file per new template; problems are reported, never guessed', async ({ browser }) => {
  test.setTimeout(420_000);
  const mandal = users().apm1!.scopeName!;
  const dpm = await as(browser, 'dpm1');

  await dpm.page.goto(`${dpm.d}/exchange/templates`);
  for (const name of ['Custom Hiring Centres (register import)', 'IFC cluster areas (villages and mandals)', 'Women entrepreneurs (enterprise units)',
    'Scheme targets (district and mandal)', 'Mandal-wise target & achievement (DRDA sheet)']) {
    await expect(dpm.page.getByRole('main')).toContainText(name);
  }
  await audit(dpm.page, 'templates');
  await dpm.page.goto(`${dpm.d}/exchange/templates/chc.centre`);
  await audit(dpm.page, 'template chc.centre');
  const xlsx = await dpm.page.request.get(`${ORIGIN}${dpm.d}/exchange/templates/chc.centre/file?format=xlsx`);
  expect(xlsx.status()).toBe(200);
  expect(xlsx.headers()['content-type']).toContain('spreadsheetml');

  const runs: { template: string; file: string; fixed?: Record<string, string>; expect: 'insert' | 'error' | 'valid' }[] = [
    { template: 'chc.centre', file: 'chc-centres.csv', expect: 'insert' },
    { template: 'chc.equipment', file: 'chc-equipment.csv', expect: 'error' }, // the centre is not committed: not found
    { template: 'ifc.cluster', file: 'ifc-clusters.csv', expect: 'insert' },
    { template: 'ifc.cluster_area', file: 'ifc-areas.csv', expect: 'error' }, // no such cluster / village: reported
    { template: 'proj.women_entrepreneur', file: 'entrepreneurs.csv', expect: 'error' }, // unknown SHG code
    { template: 'proj.target', file: 'targets.csv', expect: 'insert' },
    { template: 'proj.figure', file: 'figures.csv', expect: 'valid' }, // insert, or unchanged / conflict next to demo figures
  ];
  for (const run of runs) {
    await upload(dpm.page, dpm.d, run.template, run.file, mandal);
    for (const [k, v] of Object.entries(run.fixed ?? {})) await fix(dpm.page, k, v);
    await validate(dpm.page);
    await expect(dpm.page.locator('[data-batch-status]').first(), run.template).toHaveAttribute('data-batch-status', 'validated');
    if (run.expect === 'valid') {
      await expect(dpm.page.locator('[data-action="error"] dd'), run.template).toHaveText('0');
    } else if (run.expect === 'insert' && run.template !== 'proj.target') {
      await expect(dpm.page.locator('[data-action="insert"] dd'), run.template).toHaveText('1');
    } else if (run.expect === 'error') {
      await expect(dpm.page.locator('[data-action="error"] dd'), run.template).toHaveText('1');
      await expect(dpm.page.getByTestId('review-table'), run.template).toBeVisible();
    }
  }
  // The DPM may commit imports (owner decision, OPEN_DECISIONS #281): no "cannot commit" note.
  await expect(dpm.page.getByText(X.review.noCommit)).toHaveCount(0);
  await audit(dpm.page, 'review step (DPM)');
});
