import { ORIGIN } from './port';
import { mkdirSync } from 'node:fs';
import { join, resolve } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Browser, type Page } from '@playwright/test';
import te from '../../../packages/i18n/messages/te.json' with { type: 'json' };
import { en, signIn, users } from './helpers';

/**
 * Institution Registry + Data Exchange slice 1 end to end on the local stand-in (ADR-22), per role: the DPM adds records
 * with cascading geography and imports a CSV (map -> validate -> review, conflicts decided explicitly); the PD commits,
 * verifies (never their own change), rolls back an untouched batch and is refused a touched one; the APM sees only their
 * mandal and has no Data Exchange; another district is access denied. axe on every screen; screenshots desktop + phone,
 * en + te. All rows are created by this test and labelled "E2E" (the real registers start empty).
 */
test.describe.configure({ mode: 'serial' });
test.setTimeout(300_000);

const I = en.institutions;
const X = en.exchange;
const stamp = Date.now().toString(36).toUpperCase();
const code = (s: string) => `E2E-${s}-${stamp}`;
const ZS = `E2E ZS ${stamp}`;
const MS = `E2E MS ${stamp}`;
const MS_OTHER = `E2E MS other ${stamp}`;
const VO1 = `E2E VO one ${stamp}`;
const VO2 = `E2E VO two ${stamp}`;
const SHOTS = process.env.E2E_SHOTS_DIR ?? resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'institutions');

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

const csv = (rows: string[][]) => Buffer.from(`﻿${rows.map((r) => r.map((c) => (/[",]/.test(c) ? `"${c.replace(/"/g, '""')}"` : c)).join(',')).join('\r\n')}\r\n`);

async function upload(page: Page, d: string, template: string, name: string, rows: string[][]) {
  await page.goto(`${d}/exchange/new`);
  await page.getByLabel(X.new.template, { exact: true }).selectOption(template);
  await page.getByRole('radio', { name: 'District register' }).check();
  await page.locator('#f-file').setInputFiles({ name, mimeType: 'text/csv', buffer: csv(rows) });
  await page.getByRole('button', { exact: true, name: X.new.upload }).click();
  // Parsing runs in a server action; the first call compiles it in `next dev`.
  await expect(page.getByRole('heading', { level: 2, name: X.map.title })).toBeVisible({ timeout: 90_000 });
  return page.url().split('/').at(-1)!.split('?')[0]!;
}

async function validate(page: Page) {
  await page.getByRole('button', { exact: true, name: X.map.submit }).click();
  await expect(page.getByRole('status').filter({ hasText: X.done.validated })).toBeVisible({ timeout: 90_000 });
}

async function addInstitution(page: Page, d: string, typeName: string, name: string, officialCode: string, opts: { otherThan?: string; parent?: string } = {}) {
  await page.goto(`${d}/institutions/new`);
  await page.getByTestId('type-choice').getByRole('link', { name: new RegExp(`^\\S+ ${typeName}`) }).click();
  await expect(page.getByRole('heading', { level: 1 })).toHaveText(I.form.newTitle.replace('{type}', typeName));
  await page.getByLabel(I.form.nameEn, { exact: true }).fill(name);
  await page.getByLabel(I.form.code, { exact: true }).fill(officialCode);
  if (opts.otherThan !== undefined) {
    const labels = await page.getByLabel(I.form.mandal).locator('option').allTextContents();
    await page.getByLabel(I.form.mandal).selectOption({ label: labels.find((l, i) => i > 0 && l !== opts.otherThan)! });
  }
  if (opts.parent) {
    const parent = page.getByLabel(I.form.parent, { exact: true });
    await expect(parent.locator('option', { hasText: opts.parent })).toHaveCount(1);
    await parent.selectOption({ label: (await parent.locator('option', { hasText: opts.parent }).textContent())! });
  }
  await page.getByRole('button', { name: /^Save / }).click();
  await expect(page.getByRole('heading', { level: 1, name })).toBeVisible();
  await expect(page.getByRole('status').filter({ hasText: I.record.saved })).toBeVisible();
}

test('DPM builds the registry by hand and by import; PD commits, verifies and rolls back; nothing is overwritten silently', async ({ browser }) => {
  const dpm = await as(browser, 'dpm1');
  await dpm.page.goto(`${dpm.d}/institutions`);
  await expect(dpm.page.getByRole('heading', { level: 1, name: I.title })).toBeVisible();
  const nav = dpm.page.getByRole('navigation', { name: en.nav.primary });
  await expect(nav.getByRole('link', { exact: true, name: I.navLabel })).toBeVisible();
  await expect(nav.getByRole('link', { exact: true, name: X.navLabel })).toBeVisible();

  // By hand: a ZS (district level), an MS in the APM's mandal under it, and an MS in another mandal.
  await addInstitution(dpm.page, dpm.d, 'Zilla Samakhya', ZS, code('ZS'));
  await dpm.page.goto(`${dpm.d}/institutions/new?type=ms`);
  const mandal = users().apm1!.scopeName!;
  await dpm.page.getByLabel(I.form.nameEn, { exact: true }).fill(MS);
  await dpm.page.getByLabel(I.form.code, { exact: true }).fill(code('MS'));
  await dpm.page.getByLabel(I.form.mandal).selectOption({ label: mandal });
  const parent = dpm.page.getByLabel(I.form.parent, { exact: true });
  await expect(parent.locator('option', { hasText: ZS })).toHaveCount(1);
  await parent.selectOption({ label: (await parent.locator('option', { hasText: ZS }).textContent())! });
  await dpm.page.getByRole('button', { name: /^Save / }).click();
  await expect(dpm.page.getByRole('heading', { level: 1, name: MS })).toBeVisible();
  await expect(dpm.page.getByTestId('trust-line')).toHaveText(I.record.reportedNote);
  // The DPM made the last change: no Verify button, a plain note instead (separation of duties).
  await expect(dpm.page.getByRole('button', { exact: true, name: I.record.verify })).toHaveCount(0);
  await expect(dpm.page.getByText(I.record.ownChange)).toBeVisible();
  await addInstitution(dpm.page, dpm.d, 'Mandal Samakhya', MS_OTHER, code('MS2'), { otherThan: mandal, parent: ZS });

  // By import: VOs under the MS. One row has an unknown parent and a formula-like name.
  await dpm.page.goto(`${dpm.d}/exchange/templates/inst.vo`);
  await expect(dpm.page.getByTestId('column-table')).toContainText('Name (English)');
  const xlsx = await dpm.page.request.get(`${ORIGIN}${dpm.d}/exchange/templates/inst.vo/file?format=xlsx`);
  expect(xlsx.status()).toBe(200);
  expect(xlsx.headers()['content-type']).toContain('spreadsheetml');
  const b1 = await upload(dpm.page, dpm.d, 'inst.vo', 'e2e-vos.csv', [
    ['Official code', 'Name (English)', 'Mandal', 'MS code', 'Date of formation'],
    [code('VO1'), VO1, mandal, code('MS'), '05/04/2015'],
    [code('VO2'), VO2, mandal, code('MS'), ''],
    [code('VO3'), '=HYPERLINK("x")', mandal, 'NO-SUCH-MS', ''],
  ]);
  await expect(dpm.page.getByLabel('Name (English)', { exact: true })).toHaveValue('Name (English)');
  await expect(dpm.page.getByTestId('file-preview')).toContainText(VO1);
  await validate(dpm.page);
  await expect(dpm.page.locator('[data-action="insert"] dd')).toHaveText('2');
  await expect(dpm.page.locator('[data-action="error"] dd')).toHaveText('1');
  await dpm.page.getByRole('link', { name: new RegExp(`^${X.review.counts.error}`) }).click();
  await expect(dpm.page.getByTestId('review-table')).toContainText(X.rowErrors.parent_not_found);
  const problems = await dpm.page.request.get(`${ORIGIN}${dpm.d}/exchange/batches/${b1}/problems`);
  expect(problems.status()).toBe(200);
  const problemsCsv = await problems.text();
  expect(problemsCsv).toContain(X.rowErrors.parent_not_found);
  expect(problemsCsv).toContain(`"'=HYPERLINK(""x"")"`); // escaped against formula injection
  // The DPM may commit too (owner decision, OPEN_DECISIONS #281); here the PD does, so another person verifies.
  await expect(dpm.page.getByText(X.review.noCommit)).toHaveCount(0);
  await expect(dpm.page.getByRole('button', { name: /^Commit / })).toBeVisible();

  // PD: commits. The committer wrote the records, so someone else (the DPM) verifies one of them.
  const pd = await as(browser, 'pd1');
  await pd.page.goto(`${pd.d}/exchange/batches/${b1}`);
  await pd.page.getByRole('button', { exact: true, name: 'Commit 2 rows' }).click();
  await expect(pd.page.getByRole('status').filter({ hasText: X.done.committed })).toBeVisible();
  await expect(pd.page.getByTestId('result-counts')).toContainText('2');
  await pd.page.getByTestId('result-table').getByRole('link', { name: VO2 }).click();
  await expect(pd.page.getByRole('heading', { level: 1, name: VO2 })).toBeVisible();
  await expect(pd.page.getByText(I.record.ownChange)).toBeVisible();
  await expect(pd.page.getByRole('button', { exact: true, name: I.record.verify })).toHaveCount(0);
  // The PD cannot edit (no inst.institution.update).
  await expect(pd.page.getByRole('link', { exact: true, name: I.record.edit })).toHaveCount(0);
  const vo2 = pd.page.url().split('?')[0]!.replace(ORIGIN, '');
  await dpm.page.goto(vo2);
  await dpm.page.getByRole('button', { exact: true, name: I.record.verify }).click();
  await expect(dpm.page.getByRole('status').filter({ hasText: I.record.done.verify })).toBeVisible();
  await expect(dpm.page.getByTestId('trust-line')).toContainText(users().dpm1!.name);

  // DPM: a second file renames VO one. Replacing a value is a conflict: nothing changes until someone decides.
  const b2 = await upload(dpm.page, dpm.d, 'inst.vo', 'e2e-vo-rename.csv', [
    ['Official code', 'Name (English)', 'Mandal'],
    [code('VO1'), `${VO1} renamed`, mandal],
  ]);
  await validate(dpm.page);
  await expect(dpm.page.locator('[data-action="conflict"] dd')).toContainText('1');
  const row = dpm.page.getByTestId('review-table').locator('tr[data-row="1"]');
  await expect(row).toContainText(X.review.changeKind.replace);
  await row.getByRole('button', { name: X.review.decideRow.replace('{action}', X.review.decide.update).replace('{row}', '1') }).click();
  await expect(dpm.page.getByRole('status').filter({ hasText: X.done.decided })).toBeVisible();
  await dpm.page.goto(`${dpm.d}/institutions/list/vo`);
  await expect(dpm.page.getByTestId('inst-table')).toContainText(VO1);
  await expect(dpm.page.getByTestId('inst-table')).not.toContainText(`${VO1} renamed`);

  await pd.page.goto(`${pd.d}/exchange/batches/${b2}`);
  await pd.page.getByRole('button', { exact: true, name: 'Commit 1 row' }).click();
  await expect(pd.page.getByRole('status').filter({ hasText: X.done.committed })).toBeVisible();
  // Rollback of the untouched second batch restores the name.
  await pd.page.getByLabel(X.rollback.reason, { exact: true }).fill('E2E: wrong file');
  await pd.page.getByRole('button', { exact: true, name: X.rollback.submit }).click();
  await expect(pd.page.getByRole('status').filter({ hasText: X.done.rolled_back })).toBeVisible();
  await expect(pd.page.locator('h1 + [data-batch-status]')).toHaveText(X.status.rolled_back);
  await pd.page.goto(`${pd.d}/institutions/list/vo`);
  await expect(pd.page.getByTestId('inst-table')).not.toContainText(`${VO1} renamed`);
  // The first batch was touched since (a verification and an update): the database refuses its rollback.
  await pd.page.goto(`${pd.d}/exchange/batches/${b1}`);
  await pd.page.getByLabel(X.rollback.reason, { exact: true }).fill('E2E: too late');
  await pd.page.getByRole('button', { exact: true, name: X.rollback.submit }).click();
  await expect(pd.page.getByRole('alert').filter({ hasText: X.errors.touched })).toBeVisible();
  await expect(pd.page.getByText(/exchange:|55000|42501/)).toHaveCount(0);

  // History of the verified VO names who imported and who verified it.
  await pd.page.goto(`${pd.d}/institutions/list/vo`);
  await pd.page.getByTestId('inst-table').getByRole('link', { name: VO2 }).click();
  await pd.page.getByRole('link', { exact: true, name: I.record.tabs.history }).click();
  await expect(pd.page.getByTestId('history')).toContainText(I.history.events.verified);
  await expect(pd.page.getByTestId('history')).toContainText(I.history.events.imported);

  // Two batches left open for the screenshots: one validated (review), one uploaded (map).
  await upload(dpm.page, dpm.d, 'inst.vo', 'e2e-vo-review.csv', [
    ['Official code', 'Name (English)', 'Mandal', 'MS code'],
    [code('VO4'), `E2E VO four ${stamp}`, mandal, code('MS')],
    [code('VO1'), `${VO1} again`, mandal, code('MS')],
    [code('VO5'), '', mandal, ''],
  ]);
  await validate(dpm.page);
  await upload(dpm.page, dpm.d, 'inst.shg', 'e2e-shg-map.csv', [
    ['SHG code', 'SHG name', 'Mandal', 'Village', 'VO code', 'No of members', 'As on'],
    [code('SHG1'), `E2E SHG ${stamp}`, mandal, '', code('VO2'), '12', '01/10/2026'],
  ]);
});

test('APM works in their own mandal only and has no Data Exchange; another district is access denied', async ({ browser }) => {
  const apm = await as(browser, 'apm1');
  await apm.page.goto(`${apm.d}/institutions/list/ms`);
  await expect(apm.page.getByTestId('inst-table')).toContainText(MS);
  await expect(apm.page.getByTestId('inst-table')).not.toContainText(MS_OTHER);
  await apm.page.goto(`${apm.d}/institutions/list/zs`);
  await expect(apm.page.getByTestId('inst-table')).toContainText(ZS); // the federation above them, read only
  await expect(apm.page.getByRole('navigation', { name: en.nav.primary }).getByRole('link', { exact: true, name: X.navLabel })).toHaveCount(0);
  expect((await apm.page.goto(`${apm.d}/exchange`))?.status()).toBe(403);
  // The type choice shows the ZS as district-level work only.
  await apm.page.goto(`${apm.d}/institutions/new`);
  await expect(apm.page.getByTestId('type-choice').locator('[aria-disabled="true"]')).toContainText('Zilla Samakhya');
  // The APM's mandal list offers only their mandal.
  await apm.page.goto(`${apm.d}/institutions/new?type=vo`);
  await expect(apm.page.getByLabel(I.form.mandal).locator('option')).toHaveText([I.form.chooseMandal, users().apm1!.scopeName!]);

  const dpm = await as(browser, 'dpm1');
  expect((await dpm.page.goto(`/d/${users().pd2!.districtCode}/institutions`))?.status()).toBe(403);
  await expect(dpm.page.getByRole('heading', { name: en.common.accessDeniedTitle })).toBeVisible();
  expect((await dpm.page.goto(`/d/${users().pd2!.districtCode}/exchange`))?.status()).toBe(403);
  // A record of district A opened under district B's code is not found either.
  await dpm.page.goto(`${dpm.d}/institutions/list/ms`);
  const href = await dpm.page.getByTestId('inst-table').getByRole('link', { name: MS }).getAttribute('href');
  const pd2 = await as(browser, 'pd2');
  expect((await pd2.page.goto(href!.replace(dpm.d, `/d/${users().pd2!.districtCode}`)))?.status()).toBe(404);
});

const SCREENS: [string, string][] = [
  ['01-overview', '/institutions'], ['02-list-ms', '/institutions/list/ms'], ['03-list-vo', '/institutions/list/vo'],
  ['04-new-choose', '/institutions/new'], ['05-new-vo', '/institutions/new?type=vo'],
  ['11-exchange-batches', '/exchange'], ['12-exchange-new', '/exchange/new'], ['13-exchange-templates', '/exchange/templates'],
  ['14-exchange-template-shg', '/exchange/templates/inst.shg'],
];

for (const [viewport, size] of [['desktop', { width: 1366, height: 900 }], ['phone', { width: 390, height: 844 }]] as const) {
  for (const locale of ['en', 'te'] as const) {
    test(`axe and screenshots: every Institutions and Data Exchange screen (${viewport}, ${locale})`, async ({ browser }) => {
      test.setTimeout(900_000); // first visits compile each route in `next dev`
      mkdirSync(SHOTS, { recursive: true });
      const da = await as(browser, 'da1');
      await da.page.setViewportSize(size);
      await da.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      const T = locale === 'te' ? te : en;
      await da.page.goto(`${da.d}/institutions/list/vo`);
      const voHref = (await da.page.getByTestId('inst-table').getByRole('link').first().getAttribute('href'))!;
      const voId = voHref.split('/').at(-1)!;
      await da.page.goto(`${da.d}/exchange`);
      const batchLinks = da.page.getByTestId('batch-table').getByRole('link');
      const committed = (await da.page.getByTestId('batch-table').locator('tr', { has: da.page.locator('[data-batch-status="committed"]') }).first()
        .getByRole('link').getAttribute('href'))!;
      expect(await batchLinks.count()).toBeGreaterThan(0);
      const hrefs: Record<string, string> = {};
      for (const st of ['validated', 'uploaded']) {
        hrefs[st] = (await da.page.getByTestId('batch-table').locator('tr', { has: da.page.locator(`[data-batch-status="${st}"]`) }).first()
          .getByRole('link').getAttribute('href'))!.replace(da.d, '');
      }
      const statusHref = (st: string) => hrefs[st]!;
      const shots: [string, string][] = [
        ...SCREENS,
        ['06-record-overview', `/institutions/${voId}`], ['07-record-profile', `/institutions/${voId}?tab=profile`],
        ['08-record-registrations', `/institutions/${voId}?tab=registrations`], ['09-record-federation', `/institutions/${voId}?tab=federation`],
        ['10-record-history', `/institutions/${voId}?tab=history`], ['10b-record-edit', `/institutions/${voId}/edit`],
        ['15-batch-result', committed.replace(da.d, '')], ['16-batch-review', statusHref('validated')], ['17-batch-map', statusHref('uploaded')],
      ];
      for (const [name, path] of shots) {
        await da.page.goto(`${da.d}${path}`).catch(() => da.page.goto(`${da.d}${path}`));
        await expect(da.page.locator('html')).toHaveAttribute('lang', locale);
        const section = path.startsWith('/exchange') ? T.exchange.tabsLabel : T.institutions.tabsLabel;
        await expect(da.page.getByRole('navigation', { name: section })).toBeVisible();
        await da.page.waitForLoadState('networkidle');
        await audit(da.page, `${name} ${viewport} ${locale}`);
        if (viewport === 'phone') {
          const wide = await da.page.evaluate(() => [...document.querySelectorAll('body *')]
            .filter((e) => e.getBoundingClientRect().right > window.innerWidth + 1 && !e.parentElement?.closest('.table-wrap'))
            .slice(0, 4).map((e) => `${e.tagName.toLowerCase()}.${String(e.className).slice(0, 40)} w=${Math.round(e.getBoundingClientRect().width)}`).join(' | '));
          expect(await da.page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth), `${name} scrolls sideways: ${wide}`).toBeLessThanOrEqual(1);
        }
        await da.page.screenshot({ path: join(SHOTS, `${name}-${viewport}-${locale}.png`), fullPage: true });
      }
    });
  }
}
