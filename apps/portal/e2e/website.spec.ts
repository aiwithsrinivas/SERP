import { ORIGIN } from './port';
import { mkdirSync } from 'node:fs';
import { join, resolve } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Browser, type Page } from '@playwright/test';
import te from '../../../packages/i18n/messages/te.json' with { type: 'json' };
import { en, signIn, users } from './helpers';

/**
 * Website Manager slice 1 end to end on the local stand-in (ADR-22), per role: DPM drafts and sends for review, PD
 * approves or sends back, District Admin publishes and withdraws; APM limited to their mandal; another district is
 * access denied; a refused step shows a plain message; axe on every screen; screenshots (desktop + phone, te + en).
 * The portal and public-web stand-ins use separate PGlite data directories, so "published -> visible on the public
 * site" is proven in pgTAP (130_portal_website) and the local-stack test, not here.
 */
test.describe.configure({ mode: 'serial' });
test.setTimeout(240_000);

const W = en.website;
const stamp = Date.now();
const OFFICE = `E2E DRDA office ${stamp}`;
const POST = `E2E district news ${stamp}`;
const RACE = `E2E race office ${stamp}`;
const SHOTS = resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'website-manager');

async function audit(page: Page, label: string) {
  const result = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const bad = result.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical');
  expect(bad.map((v) => `${label}: ${v.id} (${v.impact}) ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)).toEqual([]);
}

async function as(browser: Browser, key: string): Promise<{ page: Page; d: string }> {
  const page = await (await browser.newContext()).newPage();
  const u = await signIn(page, key);
  return { page, d: `/d/${u.districtCode}/website` };
}

const field = (page: Page, label: string, lang?: 'English' | 'Telugu') =>
  page.getByLabel(lang ? `${label} (${lang === 'English' ? W.form.english : W.form.telugu})` : label, { exact: true });

async function createOffice(page: Page, d: string, name: string) {
  await page.goto(`${d}/offices/new`);
  await page.getByLabel(W.offices.fields.kind, { exact: true }).selectOption('drda');
  await field(page, W.offices.fields.name, 'English').fill(name);
  await field(page, W.offices.fields.name, 'Telugu').fill('డీఆర్‌డీఏ కార్యాలయం (పరీక్ష)');
  await field(page, W.offices.fields.address, 'English').fill('Test address line');
  await page.getByLabel(W.offices.fields.phone, { exact: true }).fill('0800 000 000');
  await page.getByLabel(W.offices.fields.email, { exact: true }).fill('Office@Example.invalid');
  await page.getByRole('button', { exact: true, name: W.form.saveDraft }).click();
  await expect(page.getByRole('status').filter({ hasText: W.form.saved.draft })).toBeVisible();
  await expect(page.getByRole('heading', { level: 1, name: name })).toBeVisible();
}

const queueRow = (page: Page, status: 'in_review' | 'approved', title: string) =>
  page.getByTestId(`queue-${status}`).getByRole('row').filter({ hasText: title });

test('DPM drafts and sends for review; PD approves and sends back; District Admin publishes and withdraws', async ({ browser }) => {
  // DPM: an office as a draft, then sent for review; a news post sent for review on save.
  const dpm = await as(browser, 'dpm1');
  await dpm.page.goto(dpm.d);
  await expect(dpm.page.getByRole('heading', { level: 1, name: W.title })).toBeVisible();
  await expect(dpm.page.getByRole('navigation', { name: en.nav.primary }).getByRole('link', { exact: true, name: en.nav.items.website })).toBeVisible();
  await createOffice(dpm.page, dpm.d, OFFICE);
  await expect(dpm.page.locator('[data-status]').first()).toHaveText(W.status.draft);
  await dpm.page.getByRole('button', { exact: true, name: W.workflow.submit }).click();
  await expect(dpm.page.getByRole('status').filter({ hasText: W.workflow.done.submit })).toBeVisible();
  await expect(dpm.page.locator('h1 + [data-status]')).toHaveText(W.status.in_review);
  // DPM has no approve or publish step.
  await expect(dpm.page.getByRole('button', { exact: true, name: W.workflow.approve })).toHaveCount(0);
  await expect(dpm.page.getByRole('button', { exact: true, name: W.workflow.publish })).toHaveCount(0);

  await dpm.page.goto(`${dpm.d}/updates/new`);
  await dpm.page.getByLabel(W.updates.fields.kind, { exact: true }).selectOption('news');
  await field(dpm.page, W.updates.fields.title, 'English').fill(POST);
  await field(dpm.page, W.updates.fields.title, 'Telugu').fill('జిల్లా వార్త (పరీక్ష)');
  await field(dpm.page, W.updates.fields.body, 'English').fill('First paragraph.\n\nSecond paragraph.');
  await dpm.page.getByRole('button', { exact: true, name: W.form.saveSubmit }).click();
  await expect(dpm.page.getByRole('status').filter({ hasText: W.form.saved.in_review })).toBeVisible();

  // PD: both wait for approval; approve the office, send the post back with a note.
  const pd = await as(browser, 'pd1');
  await pd.page.goto(`${pd.d}/queue`);
  await expect(queueRow(pd.page, 'in_review', OFFICE)).toBeVisible();
  await expect(queueRow(pd.page, 'in_review', POST)).toContainText(users().dpm1!.name);
  await queueRow(pd.page, 'in_review', OFFICE).getByRole('button', { exact: true, name: W.workflow.approve }).click();
  await expect(pd.page.getByRole('status').filter({ hasText: W.workflow.done.approve })).toBeVisible();
  await expect(queueRow(pd.page, 'approved', OFFICE)).toContainText(users().pd1!.name);
  await expect(queueRow(pd.page, 'approved', OFFICE).getByRole('button', { exact: true, name: W.workflow.publish })).toHaveCount(0);
  const postRow = queueRow(pd.page, 'in_review', POST);
  await postRow.locator('summary').filter({ hasText: W.workflow.sendBack }).click();
  await postRow.getByLabel(W.workflow.note, { exact: true }).fill('Please add the date and place.');
  await postRow.getByRole('button', { exact: true, name: W.workflow.confirmSendBack }).click();
  await expect(pd.page.getByRole('status').filter({ hasText: W.workflow.done.send_back })).toBeVisible();
  await expect(queueRow(pd.page, 'in_review', POST)).toHaveCount(0);
  // PD cannot add content (no content.page.create): 403.
  expect((await pd.page.goto(`${pd.d}/offices/new`))?.status()).toBe(403);

  // DPM sees the note in the history of the post.
  await dpm.page.goto(`${dpm.d}/updates`);
  await dpm.page.getByTestId('post-table').getByRole('link', { exact: true, name: POST }).click();
  await expect(dpm.page.locator('h1 + [data-status]')).toHaveText(W.status.draft);
  await expect(dpm.page.getByTestId('history')).toContainText('Please add the date and place.');

  // District Admin: publish the approved office; the preview links to the public page; then withdraw it.
  const da = await as(browser, 'da1');
  await da.page.goto(`${da.d}/queue`);
  await queueRow(da.page, 'approved', OFFICE).getByRole('button', { exact: true, name: W.workflow.publish }).click();
  await expect(da.page.getByRole('status').filter({ hasText: W.workflow.done.publish })).toBeVisible();
  await da.page.goto(`${da.d}/offices`);
  const officeLink = da.page.getByTestId('office-table').getByRole('link', { exact: true, name: OFFICE });
  await expect(da.page.getByTestId('office-table').getByTestId('item-card').filter({ hasText: OFFICE })).toContainText(W.status.published);
  await officeLink.click();
  await expect(da.page.getByTestId('history')).toContainText(users().pd1!.name);
  await da.page.getByRole('link', { exact: true, name: W.preview.title }).click();
  await expect(da.page.getByText(W.preview.live)).toBeVisible();
  await expect(da.page.getByTestId('preview-en')).toContainText(OFFICE);
  await expect(da.page.getByTestId('preview-te')).toContainText('డీఆర్‌డీఏ కార్యాలయం (పరీక్ష)');
  await da.page.goBack();
  await da.page.locator('summary').filter({ hasText: W.workflow.withdraw }).click();
  await da.page.getByLabel(W.workflow.reason, { exact: true }).fill('Office address changed');
  await da.page.getByRole('button', { exact: true, name: W.workflow.confirmWithdraw }).click();
  await expect(da.page.getByRole('status').filter({ hasText: W.workflow.done.withdraw })).toBeVisible();
  await expect(da.page.locator('h1 + [data-status]')).toHaveText(W.status.withdrawn);
  await expect(da.page.getByTestId('history')).toContainText('Office address changed');
});

test('a step the database refuses is shown as a plain message (approval withdrawn in the meantime)', async ({ browser }) => {
  const dpm = await as(browser, 'dpm1');
  await createOffice(dpm.page, dpm.d, RACE);
  await dpm.page.getByRole('button', { exact: true, name: W.workflow.submit }).click();
  await expect(dpm.page.getByRole('status').filter({ hasText: W.workflow.done.submit })).toBeVisible();
  const pd = await as(browser, 'pd1');
  await pd.page.goto(`${pd.d}/queue`);
  await queueRow(pd.page, 'in_review', RACE).getByRole('button', { exact: true, name: W.workflow.approve }).click();
  await expect(pd.page.getByRole('status').filter({ hasText: W.workflow.done.approve })).toBeVisible();

  // The District Admin has the queue open with a Publish button...
  const da = await as(browser, 'da1');
  await da.page.goto(`${da.d}/queue`);
  const publish = queueRow(da.page, 'approved', RACE).getByRole('button', { exact: true, name: W.workflow.publish });
  await expect(publish).toBeVisible();
  // ...while the PD sends the item back.
  const row = queueRow(pd.page, 'approved', RACE);
  await row.locator('summary').filter({ hasText: W.workflow.sendBack }).click();
  await row.getByLabel(W.workflow.note, { exact: true }).fill('Wrong phone number');
  await row.getByRole('button', { exact: true, name: W.workflow.confirmSendBack }).click();
  await expect(pd.page.getByRole('status').filter({ hasText: W.workflow.done.send_back })).toBeVisible();
  // The database refuses the stale step; the user sees a plain message, no SQL, nothing changed.
  await publish.click();
  const alert = da.page.getByRole('alert').filter({ hasText: W.errors.wrong_status });
  await expect(alert).toBeVisible();
  await expect(da.page.getByText(/website:|content:|42501|22023/)).toHaveCount(0);
});

test('APM works only in their own mandal; other roles and districts see only what they may', async ({ browser }) => {
  const apm = await as(browser, 'apm1');
  const mandal = users().apm1!.scopeName!;
  await apm.page.goto(`${apm.d}/offices`);
  await expect(apm.page.getByText(OFFICE)).toHaveCount(0); // district-level office: not in the APM's area
  await apm.page.getByRole('link', { exact: true, name: W.offices.new }).click();
  const kind = apm.page.getByLabel(W.offices.fields.kind, { exact: true });
  await expect(kind.locator('option')).toHaveText([W.offices.kind.mandal]);
  const mandals = apm.page.getByLabel(W.offices.fields.mandal, { exact: true });
  await expect(mandals.locator('option')).toHaveText(['—', mandal]);
  await mandals.selectOption({ label: mandal });
  const name = `E2E mandal office ${stamp}`;
  await field(apm.page, W.offices.fields.name, 'English').fill(name);
  await apm.page.getByRole('button', { exact: true, name: W.form.saveSubmit }).click();
  await expect(apm.page.getByRole('status').filter({ hasText: W.form.saved.in_review })).toBeVisible();
  // No step for the APM after creating (no content.page.update), and the form is read-only.
  await expect(apm.page.getByText(W.workflow.none)).toBeVisible();
  await expect(apm.page.getByText(W.form.readOnly)).toBeVisible();
  // A district-level item by URL is not found for the APM (RLS).
  const dpm = await as(browser, 'dpm1');
  await dpm.page.goto(`${dpm.d}/offices`);
  const href = await dpm.page.getByTestId('office-table').getByRole('link', { exact: true, name: OFFICE }).getAttribute('href');
  expect((await apm.page.goto(href!))?.status()).toBe(404);
  // The APM's queue shows only their mandal's item; site details are not theirs.
  await apm.page.goto(`${apm.d}/queue`);
  await expect(apm.page.getByTestId('queue-in_review').locator('tbody tr')).toHaveCount(1);
  expect((await apm.page.goto(`${apm.d}/site`))?.status()).toBe(403);
  // People and pages are district level: the APM gets no form.
  await apm.page.goto(`${apm.d}/people/new`);
  await expect(apm.page.getByText(W.people.districtOnly)).toBeVisible();

  // DPM: no site details (no core.district.update), figures read-only.
  expect((await dpm.page.goto(`${dpm.d}/site`))?.status()).toBe(403);
  await dpm.page.goto(`${dpm.d}/figures`);
  await expect(dpm.page.getByText(W.figures.readOnly)).toBeVisible();

  // A user of one pilot opening the other pilot's Website section: access denied (and the reverse is the same rule).
  expect((await dpm.page.goto(`/d/${users().pd2!.districtCode}/website`))?.status()).toBe(403);
  await expect(dpm.page.getByRole('heading', { name: en.common.accessDeniedTitle })).toBeVisible();
  expect((await apm.page.goto(`/d/${users().pd2!.districtCode}/website/queue`))?.status()).toBe(403);
});

test('District Admin publishes and withdraws a figure (never pre-filled) and sets the Telugu district name', async ({ browser }) => {
  const da = await as(browser, 'da1');
  await da.page.goto(`${da.d}/figures`);
  await expect(da.page.getByLabel(W.figures.value, { exact: true })).toHaveValue('');
  await da.page.getByLabel(W.figures.indicator, { exact: true }).selectOption('cbo.shg_count');
  await da.page.getByLabel(W.figures.value, { exact: true }).fill('1234');
  const today = new Date(Date.now() + 5.5 * 3_600_000).toISOString().slice(0, 10);
  await da.page.getByLabel(W.figures.asOf, { exact: true }).fill(today);
  await field(da.page, W.figures.source, 'English').fill('E2E test register');
  await da.page.getByRole('button', { exact: true, name: W.figures.publish }).click();
  await expect(da.page.getByRole('status').filter({ hasText: W.figures.done.published })).toBeVisible();
  const row = da.page.getByTestId('figure-table').getByRole('row').filter({ hasText: 'E2E test register' });
  await expect(row).toContainText('1,234');
  await row.locator('summary').click();
  await row.getByLabel(W.figures.reason, { exact: true }).fill('E2E clean-up');
  await row.getByRole('button', { exact: true, name: W.workflow.confirmWithdraw }).click();
  await expect(da.page.getByRole('status').filter({ hasText: W.figures.done.withdrawn })).toBeVisible();
  await expect(da.page.getByTestId('figure-table').getByRole('row').filter({ hasText: 'E2E test register' })).toContainText(W.figures.withdrawn);

  await da.page.goto(`${da.d}/site`);
  await da.page.getByRole('textbox', { name: W.site.nameTe, exact: true }).fill('Latin only');
  await da.page.getByRole('button', { exact: true, name: W.site.saveName }).click();
  await expect(da.page.getByText(W.validation.telugu)).toBeVisible();
  await da.page.getByRole('textbox', { name: W.site.nameTe, exact: true }).fill('పరీక్ష జిల్లా');
  await da.page.getByRole('button', { exact: true, name: W.site.saveName }).click();
  await expect(da.page.getByRole('status').filter({ hasText: W.site.saved })).toBeVisible();
  await expect(da.page.getByText(W.site.settingsReadOnly)).toBeVisible();
});

const SCREENS = [
  ['01-overview', ''], ['02-offices', '/offices'], ['03-office-new', '/offices/new'], ['05-people', '/people'],
  ['06-person-new', '/people/new'], ['07-pages', '/pages'], ['08-page-new', '/pages/new'], ['09-updates', '/updates'],
  ['10-update-new', '/updates/new'], ['11-figures', '/figures'], ['12-queue', '/queue'], ['13-site', '/site'],
] as const;

for (const [viewport, size] of [['desktop', { width: 1366, height: 900 }], ['phone', { width: 390, height: 844 }]] as const) {
  for (const locale of ['en', 'te'] as const) {
    test(`axe and screenshots: every Website Manager screen (${viewport}, ${locale})`, async ({ browser }) => {
      test.setTimeout(900_000); // first visits compile each route in `next dev`
      mkdirSync(SHOTS, { recursive: true });
      const da = await as(browser, 'da1');
      await da.page.setViewportSize(size);
      await da.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      const T = locale === 'te' ? te.website : W;
      await da.page.goto(`${da.d}/offices`);
      if ((await da.page.getByTestId('office-table').count()) === 0) {
        await createOffice(da.page, da.d, `E2E screenshot office ${stamp}`);
        await da.page.goto(`${da.d}/offices`);
      }
      const officeHref = await da.page.getByTestId('office-table').getByRole('link').first().getAttribute('href');
      const officeId = officeHref!.split('/').at(-1)!;
      const shots: [string, string][] = [...SCREENS, ['04-office-item', `/offices/${officeId}`], ['14-preview', `/preview/office/${officeId}`]];
      for (const [name, path] of shots) {
        // A dev-server recompile can abort a navigation once; retry it.
        await da.page.goto(`${da.d}${path}`).catch(() => da.page.goto(`${da.d}${path}`));
        await expect(da.page.locator('html')).toHaveAttribute('lang', locale);
        await expect(da.page.getByRole('navigation', { name: T.tabsLabel })).toBeVisible();
        await da.page.waitForLoadState('networkidle');
        await audit(da.page, `${name} ${viewport} ${locale}`);
        if (viewport === 'phone') {
          // No horizontal page scroll at phone width (wide tables scroll inside their card).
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
