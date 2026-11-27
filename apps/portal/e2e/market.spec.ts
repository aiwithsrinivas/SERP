import { ORIGIN } from './port';
import { mkdirSync } from 'node:fs';
import { isAbsolute, join, resolve } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect as baseExpect, test, type Browser, type Page } from '@playwright/test';
import te from '../../../packages/i18n/messages/te.json' with { type: 'json' };
import { en, signIn, users } from './helpers';

/**
 * Buyer hub slice 1 end to end on the local stand-in (ADR-22; DATABASE_DESIGN §14.6.1; ADR-19), per role: the Super Admin
 * adds a commodity to the (empty) register; the DPM enters a lot with a hidden producer; the APM of the lot's mandal checks
 * it; the PD publishes it (never their own check) and later withdraws it with a reason; the DPM keeps the buyer registry and
 * enters an enquiry (masked contact, audited reveal), records the call-back check, matches the producer and introduces the
 * buyer; the APM has no enquiries; the District Admin reads lots only; another district is access denied. axe on every
 * screen; screenshots (desktop + phone, te + en). Test rows are labelled E2E and live only in the disposable e2e database.
 */
test.describe.configure({ mode: 'serial' });
const expect = baseExpect.configure({ timeout: 60_000 });
test.setTimeout(900_000);

const M = en.market;
const C = en.chc;
const stamp = Date.now();
const COMMODITY = `E2E rice ${stamp}`;
const CODE = `e2e_rice_${String(stamp).slice(-6)}`;
const FPO = `E2E market FPO ${stamp}`;
const BUYER = `E2E Coastal Foods ${stamp}`;
const ORG = `E2E Buyer Org ${stamp}`;
const SHOTS_ENV = process.env.E2E_SHOTS_DIR;
const SHOTS = SHOTS_ENV ? (isAbsolute(SHOTS_ENV) ? SHOTS_ENV : resolve(SHOTS_ENV)) : resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'buyers');
const today = () => new Date(Date.now() + 5.5 * 3_600_000).toISOString().slice(0, 10);

async function audit(page: Page, label: string) {
  const result = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const bad = result.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical');
  expect(bad.map((v) => `${label}: ${v.id} (${v.impact}) ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)).toEqual([]);
}

async function as(browser: Browser, key: string): Promise<{ page: Page; d: string }> {
  const page = await (await browser.newContext()).newPage();
  await signIn(page, key);
  return { page, d: `/d/${users().dpm1!.districtCode}` };
}

const byLabel = (page: Page, label: string) => page.getByLabel(label, { exact: true });
const go = async (page: Page, path: string) => page.goto(path).catch(() => page.goto(path));
const saved = (page: Page) => page.getByRole('status').filter({ hasText: M.shared.saved });
const done = (page: Page, text: string) => page.getByRole('status').filter({ hasText: text });

test('the register starts empty; the Super Admin adds a commodity (state level)', async ({ browser }) => {
  const dpm = await as(browser, 'dpm1');
  await go(dpm.page, `${dpm.d}/market`);
  await expect(dpm.page.getByRole('heading', { level: 1, name: M.title })).toBeVisible();
  await expect(dpm.page.getByRole('navigation', { name: en.nav.primary }).getByRole('link', { exact: true, name: M.nav })).toBeVisible();
  await go(dpm.page, `${dpm.d}/market/commodities`);
  await expect(dpm.page.getByRole('link', { name: M.commodities.new })).toHaveCount(0); // DPM reads the register only
  expect((await dpm.page.goto(`${dpm.d}/market/commodities/new`))?.status()).toBe(403);

  const sup = await as(browser, 'super');
  await go(sup.page, `${sup.d}/market/commodities/new`);
  await byLabel(sup.page, M.commodities.fields.code).fill(CODE);
  await byLabel(sup.page, M.commodities.fields.kind).selectOption('produce');
  await sup.page.getByLabel(`${M.commodities.fields.name} (${en.website.form.english})`, { exact: true }).fill(COMMODITY);
  await sup.page.getByLabel(`${M.commodities.fields.name} (${en.website.form.telugu})`, { exact: true }).fill('పరీక్ష బియ్యం');
  await byLabel(sup.page, M.commodities.fields.source).fill('E2E test entry (not real)');
  await audit(sup.page, 'commodity new');
  await sup.page.getByRole('button', { exact: true, name: M.shared.save }).click();
  await expect(saved(sup.page)).toBeVisible();
  await expect(sup.page.getByTestId('commodity-table')).toContainText(COMMODITY);
});

test('DPM enters a lot with a hidden producer; the APM checks it; the PD publishes (not their own check)', async ({ browser }) => {
  const mandal = users().apm1!.scopeName!;
  const dpm = await as(browser, 'dpm1');
  // The producer record (type rules from configuration; labelled E2E, disposable database).
  await go(dpm.page, `${dpm.d}/institutions/new`);
  await dpm.page.getByTestId('type-choice').getByRole('link', { name: /^\S+ Farmer Producer Organisation/ }).click();
  await dpm.page.getByLabel(en.institutions.form.nameEn, { exact: true }).fill(FPO);
  await dpm.page.getByLabel(en.institutions.form.code, { exact: true }).fill(`E2E-MKT-${stamp}`);
  await dpm.page.getByRole('combobox', { name: new RegExp(`^${en.institutions.form.mandal}`) }).selectOption({ label: mandal });
  await dpm.page.getByRole('button', { name: /^Save / }).click();
  await expect(dpm.page.getByRole('heading', { level: 1, name: FPO })).toBeVisible();

  // The lot: an expected harvest is a range (the quantity rule); the place is internal.
  await go(dpm.page, `${dpm.d}/market/lots/new`);
  await expect(dpm.page.getByText(M.lot.form.quantityRule)).toBeVisible();
  await byLabel(dpm.page, M.lot.fields.commodity).selectOption({ label: COMMODITY });
  await byLabel(dpm.page, M.lot.fields.variety).fill('E2E bold grain');
  await byLabel(dpm.page, M.lot.fields.qtyLow).fill('60');
  await byLabel(dpm.page, M.lot.fields.qtyHigh).fill('40');
  await dpm.page.getByRole('checkbox', { name: 'October', exact: true }).check();
  await dpm.page.getByRole('checkbox', { name: 'November', exact: true }).check();
  await byLabel(dpm.page, M.lot.fields.grade).fill('FAQ');
  await byLabel(dpm.page, M.lot.fields.packing).fill('50 kg bags');
  await byLabel(dpm.page, M.lot.fields.mandal).selectOption({ label: mandal });
  await expect(dpm.page.getByText(C.shared.place.loading)).toHaveCount(0);
  await byLabel(dpm.page, M.lot.fields.notes).fill('E2E internal note');
  await dpm.page.getByRole('button', { exact: true, name: M.shared.save }).click();
  await expect(dpm.page.getByText(M.validation.rangeOrder)).toBeVisible(); // refused inline: high below low
  await byLabel(dpm.page, M.lot.fields.qtyLow).fill('40');
  await byLabel(dpm.page, M.lot.fields.qtyHigh).fill('60');
  await dpm.page.getByRole('button', { exact: true, name: M.shared.save }).click();
  await expect(saved(dpm.page)).toBeVisible();
  const lotUrl = new URL(dpm.page.url()).pathname;
  await expect(dpm.page.getByRole('heading', { level: 1 })).toContainText(`-${CODE.replace(/_/g, '-')}-`);
  await expect(dpm.page.getByTestId('lot-quantity')).toHaveText('40–60 t expected');
  await expect(dpm.page.getByTestId('check-status')).toHaveText(M.lot.notChecked);
  await expect(dpm.page.getByTestId('check-form')).toHaveCount(0); // the DPM does not hold mkt.lot.check
  await expect(dpm.page.getByTestId('publish-form')).toHaveCount(0);

  // A hidden producer from the Institution Registry.
  await go(dpm.page, `${lotUrl}/producers`);
  await expect(dpm.page.getByText(M.producers.hiddenNote)).toBeVisible();
  await dpm.page.getByLabel(C.shared.link.search, { exact: true }).fill(FPO);
  const select = byLabel(dpm.page, M.producers.institution);
  await expect(select.locator('option', { hasText: FPO })).toHaveCount(1);
  await select.selectOption({ label: (await select.locator('option', { hasText: FPO }).textContent())! });
  await byLabel(dpm.page, M.producers.share).fill('25');
  await dpm.page.getByRole('button', { exact: true, name: M.producers.save }).click();
  await expect(done(dpm.page, M.done.producer)).toBeVisible();
  await expect(dpm.page.getByTestId('producer-table')).toContainText(FPO);
  await expect(dpm.page.getByTestId('producer-table')).toContainText('25 t');

  // The public preview: what buyers see. No producer, mandal or note.
  await go(dpm.page, `${lotUrl}/preview`);
  const preview = dpm.page.getByTestId('public-preview');
  await expect(preview).toContainText(COMMODITY);
  await expect(preview).toContainText('40–60 t expected');
  await expect(preview).not.toContainText(FPO);
  await expect(preview).not.toContainText(mandal);
  await expect(preview).not.toContainText('E2E internal note');

  // The APM of that mandal checks it.
  const apm = await as(browser, 'apm1');
  await go(apm.page, lotUrl);
  await expect(apm.page.getByTestId('publish-form')).toHaveCount(0);
  await byLabel(apm.page, M.lot.checkNoteLabel).fill('E2E: FPO business plan seen');
  await apm.page.getByRole('button', { exact: true, name: M.lot.check }).click();
  await expect(done(apm.page, M.done.check)).toBeVisible();
  await expect(apm.page.getByTestId('check-status')).toContainText('Checked by');
  await expect(apm.page.getByRole('link', { name: M.lot.edit })).toHaveCount(0); // the APM cannot change lots
  expect((await apm.page.goto(`${apm.d}/market/lots/new`))?.status()).toBe(403);

  // The PD publishes; a published lot has no edit link.
  const pd = await as(browser, 'pd1');
  await go(pd.page, lotUrl);
  await pd.page.getByRole('button', { exact: true, name: M.lot.publish }).click();
  await expect(done(pd.page, M.done.publish)).toBeVisible();
  await expect(pd.page.getByTestId('publish-status')).toContainText('Published by');
  await expect(pd.page.getByRole('link', { name: M.lot.edit })).toHaveCount(0);
  await expect(pd.page.getByTestId('withdraw-form')).toBeVisible();
  await go(pd.page, `${pd.d}/market`);
  await expect(pd.page.getByTestId('kpi-published')).toContainText('1');
});

test('DPM keeps the buyer registry and works an enquiry: masked contact, call-back check, match, introduce', async ({ browser }) => {
  const dpm = await as(browser, 'dpm1');
  await go(dpm.page, `${dpm.d}/market/buyers/new`);
  await byLabel(dpm.page, M.buyers.fields.name).fill(BUYER);
  await byLabel(dpm.page, M.buyers.fields.type).selectOption('processor');
  await byLabel(dpm.page, M.buyers.fields.place).fill('Visakhapatnam');
  await byLabel(dpm.page, M.shared.phone).fill('+91 98480 12345');
  await byLabel(dpm.page, M.shared.email).fill('Buying@Coastal.example');
  await dpm.page.getByRole('button', { exact: true, name: M.shared.save }).click();
  await expect(saved(dpm.page)).toBeVisible();
  await expect(dpm.page.getByTestId('contact')).toContainText('••••••••2345');
  await expect(dpm.page.getByTestId('contact')).not.toContainText('98480');
  await dpm.page.getByRole('button', { name: M.shared.reveal }).click();
  await expect(dpm.page.getByTestId('contact')).toContainText('+91 98480 12345');
  await expect(dpm.page.getByTestId('contact')).toContainText(M.shared.revealed);
  await go(dpm.page, `${dpm.d}/market/buyers`);
  await expect(dpm.page.getByTestId('buyer-table')).toContainText('b•••@coastal.example');
  await expect(dpm.page.getByTestId('buyer-table')).not.toContainText('98480');

  // The enquiry the DRDA received by phone (staff entry; no public form).
  await go(dpm.page, `${dpm.d}/market/lots`);
  const lotCode = (await dpm.page.getByTestId('lot-table').getByRole('link').first().textContent())!.trim();
  await go(dpm.page, `${dpm.d}/market/enquiries/new`);
  const lotSelect = byLabel(dpm.page, M.enquiry.fields.lot);
  await lotSelect.selectOption((await lotSelect.locator('option', { hasText: lotCode }).first().getAttribute('value'))!);
  await byLabel(dpm.page, M.enquiry.fields.quantity).fill('20');
  await byLabel(dpm.page, M.enquiry.fields.organisation).fill(ORG);
  await byLabel(dpm.page, M.enquiry.fields.buyer).selectOption({ label: BUYER });
  await byLabel(dpm.page, M.enquiry.fields.contactName).fill('E2E Ravi');
  await byLabel(dpm.page, M.shared.phone).fill('9848012345');
  await byLabel(dpm.page, M.enquiry.fields.received).fill(today());
  await dpm.page.getByRole('button', { exact: true, name: M.shared.save }).click();
  await expect(dpm.page.getByText(M.validation.consentRequired)).toBeVisible(); // consent must be recorded
  await dpm.page.getByRole('checkbox', { name: M.enquiry.fields.consent }).check();
  await dpm.page.getByRole('button', { exact: true, name: M.shared.save }).click();
  await expect(saved(dpm.page)).toBeVisible();
  const enquiryUrl = new URL(dpm.page.url()).pathname;
  await expect(dpm.page.getByTestId('enquiry-stage')).toHaveText(M.vocab.stage.enquiry);
  await expect(dpm.page.getByTestId('contact')).toContainText('••••••2345');
  await expect(dpm.page.getByTestId('contact')).not.toContainText('9848012345');
  await expect(dpm.page.getByTestId('match-form')).toHaveCount(0); // no matching before the call-back check
  await expect(dpm.page.getByText(M.matches.checkFirst).first()).toBeVisible();

  await dpm.page.getByTestId('check-buyer-form').getByLabel(M.enquiry.checkNote, { exact: true }).fill('E2E: called back, GST seen');
  await dpm.page.getByRole('button', { exact: true, name: M.enquiry.recordCheck }).click();
  await expect(done(dpm.page, M.done.buyer_checked)).toBeVisible();

  const match = dpm.page.getByTestId('match-form');
  await match.getByLabel(C.shared.link.search, { exact: true }).fill(FPO);
  const pick = match.getByLabel(M.matches.producer, { exact: true });
  await expect(pick.locator('option', { hasText: FPO })).toHaveCount(1);
  await pick.selectOption({ label: (await pick.locator('option', { hasText: FPO }).textContent())! });
  await match.getByLabel(M.matches.qty, { exact: true }).fill('20');
  await match.getByRole('button', { exact: true, name: M.matches.save }).click();
  await expect(done(dpm.page, M.done.matched)).toBeVisible();
  await expect(dpm.page.getByTestId('enquiry-stage')).toHaveText(M.vocab.stage.matched);
  await expect(dpm.page.getByTestId('match-table')).toContainText(FPO);

  await dpm.page.getByTestId('introduce-form').getByRole('button', { exact: true, name: M.enquiry.introduce }).click();
  await expect(done(dpm.page, M.done.introduced)).toBeVisible();
  await expect(dpm.page.getByTestId('enquiry-stage')).toHaveText(M.vocab.stage.introduced);
  await expect(dpm.page.getByTestId('match-form')).toHaveCount(0); // matches are fixed after the introduction

  const stage = dpm.page.getByTestId('stage-form');
  await stage.getByLabel(M.enquiry.nextStage, { exact: true }).selectOption('sample');
  await stage.getByRole('button', { exact: true, name: M.enquiry.moveStage }).click();
  await expect(done(dpm.page, M.done.stage)).toBeVisible();
  await expect(dpm.page.getByTestId('enquiry-stage')).toHaveText(M.vocab.stage.sample);
  await expect(dpm.page.getByTestId('history')).toContainText(M.history.buyer_checked);

  await go(dpm.page, `${dpm.d}/market/enquiries`);
  await expect(dpm.page.getByTestId('enquiry-table')).toContainText(ORG);
  await expect(dpm.page.getByTestId('enquiry-table')).not.toContainText('9848012345');

  // The APM has no enquiries (district level); the District Admin reads lots only.
  const apm = await as(browser, 'apm1');
  expect((await apm.page.goto(enquiryUrl))?.status()).toBe(403);
  await go(apm.page, `${apm.d}/market`);
  await expect(apm.page.getByRole('navigation', { name: M.tabsLabel }).getByRole('link', { name: M.tabs.enquiries })).toHaveCount(0);
  const da = await as(browser, 'da1');
  await go(da.page, `${da.d}/market/lots`);
  await expect(da.page.getByTestId('lot-table')).toContainText(lotCode);
  await expect(da.page.getByRole('link', { name: M.lots.new })).toHaveCount(0);
  expect((await da.page.goto(`${da.d}/market/enquiries`))?.status()).toBe(403);
  expect((await da.page.goto(`${da.d}/market/buyers`))?.status()).toBe(403);
  // Another district: access denied.
  const other = users().pd2!.districtCode!;
  expect((await dpm.page.goto(`/d/${other}/market`))?.status()).toBe(403);
  await expect(dpm.page.getByRole('heading', { name: en.common.accessDeniedTitle })).toBeVisible();
});

test('the PD withdraws the published lot with a reason; the DPM can change it again (a new check is needed)', async ({ browser }) => {
  const pd = await as(browser, 'pd1');
  await go(pd.page, `${pd.d}/market/lots?state=published`);
  await pd.page.getByTestId('lot-table').getByRole('link').first().click();
  // The reason is required (the browser refuses an empty one; the server and the database check again).
  await expect(pd.page.getByTestId('withdraw-form').getByLabel(M.lot.withdrawReason, { exact: true })).toHaveAttribute('required', '');
  await pd.page.getByTestId('withdraw-form').getByLabel(M.lot.withdrawReason, { exact: true }).fill('E2E: harvest delayed');
  await pd.page.getByTestId('withdraw-form').getByRole('button', { exact: true, name: M.lot.withdraw }).click();
  await expect(done(pd.page, M.done.withdraw)).toBeVisible();
  await expect(pd.page.getByTestId('publish-status')).toContainText('E2E: harvest delayed');
  // Still checked (by the APM), so the PD may publish it again; a change by the DPM makes it an unchecked draft.
  await expect(pd.page.getByTestId('publish-form').getByRole('button', { exact: true, name: M.lot.republish })).toBeVisible();
  const lotUrl = new URL(pd.page.url()).pathname;
  const dpm = await as(browser, 'dpm1');
  await go(dpm.page, `${lotUrl}/edit`);
  await expect(dpm.page.getByText(M.lot.editResets)).toBeVisible();
  await byLabel(dpm.page, M.lot.fields.qtyHigh).fill('70');
  await dpm.page.getByRole('button', { exact: true, name: M.shared.save }).click();
  await expect(saved(dpm.page)).toBeVisible();
  await expect(dpm.page.getByTestId('lot-quantity')).toHaveText('40–70 t expected');
  await expect(dpm.page.getByTestId('check-status')).toHaveText(M.lot.notChecked);
  await go(dpm.page, `${lotUrl}/history`);
  for (const ev of [M.history.created, M.history.checked, M.history.published, M.history.withdrawn, M.history.producer_added]) {
    await expect(dpm.page.getByTestId('history')).toContainText(ev);
  }
});

const SCREENS = (lot: string, enquiry: string, buyer: string) => [
  ['01-market-overview', '/market'], ['02-market-lots', '/market/lots'], ['03-market-lot-new', '/market/lots/new'],
  ['04-market-lot', lot], ['05-market-lot-edit', `${lot}/edit`], ['06-market-lot-producers', `${lot}/producers`],
  ['07-market-lot-preview', `${lot}/preview`], ['08-market-lot-history', `${lot}/history`],
  ['09-market-enquiries', '/market/enquiries'], ['10-market-enquiry-new', '/market/enquiries/new'], ['11-market-enquiry', enquiry],
  ['12-market-enquiry-edit', `${enquiry}/edit`], ['13-market-buyers', '/market/buyers'], ['14-market-buyer-new', '/market/buyers/new'],
  ['15-market-buyer', buyer], ['16-market-buyer-edit', `${buyer}/edit`], ['17-market-commodities', '/market/commodities'],
] as const;

for (const [viewport, size] of [['desktop', { width: 1366, height: 900 }], ['phone', { width: 390, height: 844 }]] as const) {
  for (const locale of ['en', 'te'] as const) {
    test(`axe and screenshots: every buyer-hub screen (${viewport}, ${locale})`, async ({ browser }) => {
      test.setTimeout(1_200_000);
      mkdirSync(SHOTS, { recursive: true });
      const T = locale === 'te' ? te : en;
      const shoot = async (page: Page, name: string, path: string) => {
        await go(page, path);
        await expect(page.locator('html')).toHaveAttribute('lang', locale);
        await expect(page.getByRole('navigation', { name: T.market.tabsLabel })).toBeVisible();
        await page.waitForLoadState('networkidle');
        await audit(page, `${name} ${viewport} ${locale}`);
        if (viewport === 'phone') {
          const wide = await page.evaluate(() => [...document.querySelectorAll('body *')]
            .filter((e) => e.getBoundingClientRect().right > window.innerWidth + 1 && !e.parentElement?.closest('.table-wrap'))
            .slice(0, 4).map((e) => `${e.tagName.toLowerCase()}.${String(e.className).slice(0, 40)} w=${Math.round(e.getBoundingClientRect().width)}`).join(' | '));
          expect(await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth), `${name} scrolls sideways: ${wide}`).toBeLessThanOrEqual(1);
        }
        await page.screenshot({ path: join(SHOTS, `${name}-${viewport}-${locale}.png`), fullPage: true });
      };
      const dpm = await as(browser, 'dpm1');
      await dpm.page.setViewportSize(size);
      await dpm.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      await go(dpm.page, `${dpm.d}/market/lots`);
      const lot = (await dpm.page.getByTestId('lot-table').getByRole('link').first().getAttribute('href'))!.replace(dpm.d, '');
      await go(dpm.page, `${dpm.d}/market/enquiries`);
      const enquiry = (await dpm.page.getByTestId('enquiry-table').getByRole('link').first().getAttribute('href'))!.replace(dpm.d, '');
      await go(dpm.page, `${dpm.d}/market/buyers`);
      const buyer = (await dpm.page.getByTestId('buyer-table').getByRole('link').first().getAttribute('href'))!.replace(dpm.d, '');
      for (const [name, path] of SCREENS(lot, enquiry, buyer)) await shoot(dpm.page, name, `${dpm.d}${path}`);
      // The commodity form is the Super Admin's (state level).
      const sup = await as(browser, 'super');
      await sup.page.setViewportSize(size);
      await sup.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      await shoot(sup.page, '18-market-commodity-new', `${sup.d}/market/commodities/new`);
      await go(sup.page, `${sup.d}/market/commodities`);
      const edit = (await sup.page.getByTestId('commodity-table').getByRole('link').first().getAttribute('href'))!;
      await shoot(sup.page, '19-market-commodity-edit', edit);
    });
  }
}
