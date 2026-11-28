import { ORIGIN } from './port';
import { mkdirSync } from 'node:fs';
import { isAbsolute, join, resolve } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect as baseExpect, test, type Browser, type Page } from '@playwright/test';
import te from '../../../packages/i18n/messages/te.json' with { type: 'json' };
import { en, signIn } from './helpers';

/**
 * The form builder end to end on the local stand-in (DATABASE_DESIGN §7.4.1): the District Admin creates a district form,
 * builds it (adds questions, Telugu text, options, a condition, moves a question with the keyboard), tests it in the live
 * preview with test answers (the database gives the same errors as the browser), saves and publishes it with the
 * confirmation; the DPM cannot open or use the Forms screens; the CRP is offered the new form for a field report at once
 * (no deploy). axe on every screen; screenshots desktop + phone × en + te. Rows live only in the disposable e2e database.
 */
test.describe.configure({ mode: 'serial' });
const expect = baseExpect.configure({ timeout: 60_000 });
test.setTimeout(900_000); // first visits compile each route in `next dev`; other worktrees build on the same machine

const FB = en.formBuilder;
const B = FB.builder;
const stamp = String(Date.now()).slice(-6);
const NAME = `e2e_${stamp}`;
const TITLE = `E2E monthly group check ${stamp}`;
const SHOTS_ENV = process.env.E2E_SHOTS_DIR;
const SHOTS = SHOTS_ENV ? (isAbsolute(SHOTS_ENV) ? SHOTS_ENV : resolve(SHOTS_ENV)) : resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'forms');
const state: { key?: string } = {};

async function audit(page: Page, label: string) {
  await page.waitForFunction(() => document.title.trim().length > 0); // metadata streams after a client navigation
  const result = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const bad = result.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical');
  expect(bad.map((v) => `${label}: ${v.id} (${v.impact}) ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)).toEqual([]);
}

async function as(browser: Browser, key: string): Promise<{ page: Page; d: string }> {
  const page = await (await browser.newContext()).newPage();
  const u = await signIn(page, key);
  return { page, d: `/d/${u.districtCode}` };
}

const go = async (page: Page, path: string) => page.goto(path).catch(() => page.goto(path));
const fill = (template: string, values: Record<string, string | number>) =>
  Object.entries(values).reduce((s, [k, v]) => s.replace(`{${k}}`, String(v)), template);
const field = (page: Page, key: string) => page.locator(`[data-testid="builder-field"][data-key="${key}"]`);

test('District Admin builds a district form, tests it with the database and publishes it', async ({ browser }) => {
  const da = await as(browser, 'da1');
  const nav = da.page.getByRole('navigation', { name: en.nav.primary });
  await go(da.page, `${da.d}/forms`);
  await expect(da.page.getByRole('heading', { level: 1, name: FB.title })).toBeVisible();
  await expect(nav.getByRole('link', { name: en.nav.items.forms, exact: true })).toBeVisible();
  // The two state sample forms are listed, read only for the District Admin.
  const samples = da.page.locator('[data-testid="form-card"][data-key$="_sample"]');
  await expect(samples).toHaveCount(2);
  await expect(samples.first()).toContainText(FB.card.readOnly);
  await audit(da.page, 'forms list (DA)');

  // New form: a district form with a te + en title.
  await da.page.getByTestId('new-form').click();
  await expect(da.page.getByRole('heading', { level: 1, name: FB.new.title })).toBeVisible();
  await audit(da.page, 'new form');
  await da.page.getByLabel(FB.new.name, { exact: true }).fill(NAME);
  await da.page.getByLabel(FB.new.titleEn, { exact: true }).fill(TITLE);
  await da.page.getByLabel(FB.new.titleTe, { exact: true }).fill(`E2E నెలవారీ సంఘ తనిఖీ ${stamp}`);
  await da.page.getByLabel(FB.new.descriptionEn).fill('A district form made by the e2e test.');
  await da.page.getByRole('button', { name: FB.new.create }).click();
  await da.page.waitForURL(/\/forms\/[^/]+\/build$/, { timeout: 120_000 });
  state.key = decodeURIComponent(new URL(da.page.url()).pathname.split('/').slice(-2)[0]!);
  expect(state.key).toMatch(new RegExp(`^field\\.[a-z0-9_]+\\.${NAME}$`));
  await expect(da.page.getByRole('heading', { level: 1, name: fill(B.title, { v: 1 }) })).toBeVisible();
  await expect(field(da.page, 'question_1')).toBeVisible();

  // Add a count question, required, shown only when the first question is answered Yes.
  await da.page.locator('#fb-type-0').selectOption('count');
  await da.page.getByTestId('add-question').click();
  await expect(field(da.page, 'count').getByTestId('field-editor')).toBeVisible();
  await da.page.locator('#fb-e-count-len').fill('Members who came');
  await expect(da.page.getByTestId('gap-list')).toContainText('Members who came');
  await da.page.locator('#fb-e-count-lte').fill('వచ్చిన సభ్యులు');
  await da.page.locator('#fb-e-count-max').fill('500');
  await field(da.page, 'count').getByTestId('field-required').check();
  await field(da.page, 'count').getByTestId('condition-on').check();
  await expect(field(da.page, 'count').locator('#fb-e-count-cf')).toHaveValue('question_1');
  await field(da.page, 'count').getByTestId('field-edit').click();

  // Add a single-choice question with two options in te + en.
  await da.page.locator('#fb-type-0').selectOption('select');
  await da.page.getByTestId('add-question').click();
  await da.page.locator('#fb-e-select-len').fill('How did the meeting go?');
  await da.page.locator('#fb-e-select-lte').fill('సమావేశం ఎలా జరిగింది?');
  await da.page.locator('#fb-e-select-o0-en').fill('Well');
  await da.page.locator('#fb-e-select-o0-te').fill('బాగా');
  await da.page.locator('#fb-e-select-o1-en').fill('Needs help');
  await da.page.locator('#fb-e-select-o1-te').fill('సహాయం కావాలి');
  await field(da.page, 'select').getByTestId('field-edit').click();
  await expect(da.page.getByTestId('builder-issues')).toContainText(B.noIssues);
  await audit(da.page, 'builder (DA)');

  // Keyboard: move the choice question up above the count question (buttons, no drag).
  await da.page.locator('#fb-f-select-up').focus();
  await da.page.keyboard.press('Enter');
  await expect(da.page.locator('[data-testid="builder-field"]').nth(1)).toHaveAttribute('data-key', 'select');
  await expect(da.page.locator('#fb-f-select-up')).toBeFocused();

  // Test answers in the live preview: Yes shows the count question, which is required; the database agrees.
  const preview = da.page.getByTestId('builder-preview');
  await preview.getByTestId('q-question_1').getByLabel(en.forms.yes, { exact: true }).check();
  await expect(preview.getByTestId('q-count')).toBeVisible();
  await preview.getByTestId('preview-check-local').click();
  await expect(preview.getByTestId('preview-error-count')).toHaveText('1 error found.');
  await expect(preview.getByTestId('q-count')).toContainText(en.forms.errors.required);
  await preview.getByTestId('preview-check-db').click();
  await expect(preview.getByTestId('preview-db-agrees')).toBeVisible();
  await expect(preview.getByTestId('preview-errors')).toContainText('Members who came');
  await preview.getByTestId('q-count').locator('input').fill('12');
  await preview.getByTestId('preview-check-db').click();
  await expect(preview.getByTestId('preview-db-agrees')).toBeVisible();
  await expect(preview.getByTestId('preview-errors')).toHaveCount(0);

  // Save the draft, then publish with the confirmation.
  await da.page.getByLabel(B.changeNote).fill('First version (e2e).');
  await da.page.getByTestId('save-draft').click();
  await expect(da.page.getByTestId('save-status')).toHaveText(B.saved);
  await expect(da.page.getByRole('status').filter({ hasText: FB.done.saved })).toBeVisible();
  await da.page.getByTestId('open-publish').click();
  const panel = da.page.getByTestId('publish-panel');
  await expect(panel).toContainText(FB.publish.first);
  await audit(da.page, 'publish confirmation');
  await panel.getByTestId('publish-confirm').click();
  await da.page.waitForURL(/done=published/, { timeout: 120_000 });
  await expect(da.page.getByRole('status').filter({ hasText: fill(FB.done.published, { v: 1 }) })).toBeVisible();
  await expect(da.page.locator('[data-testid="version-card"][data-version="1"]')).toHaveAttribute('data-status', 'published');
  await expect(da.page.getByTestId('form-key')).toHaveText(state.key!);
  await audit(da.page, 'form record');

  // The list shows it as a published district form the District Admin manages.
  await go(da.page, `${da.d}/forms`);
  const card = da.page.locator(`[data-testid="form-card"][data-key="${state.key}"]`);
  await expect(card).toHaveAttribute('data-status', 'published');
  await expect(card).not.toContainText(FB.card.readOnly);

  // A new version: open, compare and the published one stays immutable (the builder opens the draft only).
  await go(da.page, `${da.d}/forms/${encodeURIComponent(state.key!)}`);
  await da.page.getByTestId('new-version-form').getByRole('button', { name: FB.record.newVersion }).click();
  await da.page.waitForURL(/\/build$/, { timeout: 120_000 });
  await expect(da.page.getByRole('heading', { level: 1, name: fill(B.title, { v: 2 }) })).toBeVisible();
  await da.page.context().close();
});

test('the DPM cannot open or use the Forms screens', async ({ browser }) => {
  const dpm = await as(browser, 'dpm1');
  await expect(dpm.page.getByRole('navigation', { name: en.nav.primary }).getByRole('link', { name: en.nav.items.forms, exact: true })).toHaveCount(0);
  for (const path of ['/forms', '/forms/new', `/forms/${encodeURIComponent(state.key!)}`, `/forms/${encodeURIComponent(state.key!)}/build`]) {
    const res = await dpm.page.goto(`${dpm.d}${path}`);
    expect(res?.status(), path).toBe(403);
  }
  const check = await dpm.page.request.post(`${dpm.d}/forms/check`, {
    headers: { origin: ORIGIN, 'content-type': 'application/json' }, data: { definition: {}, answers: {}, complete: true },
  });
  expect(check.status()).toBe(403);
  await dpm.page.context().close();
});

test('the CRP is offered the newly published district form for a field report (no deploy)', async ({ browser }) => {
  const crp = await as(browser, 'crp1');
  await go(crp.page, `${crp.d}/field/reports/new`);
  const use = crp.page.getByRole('link', { name: fill(en.field.reports.useLabel, { name: TITLE }) });
  await expect(use).toBeVisible();
  await use.click();
  await expect(crp.page.getByTestId('form-renderer')).toBeVisible();
  await expect(crp.page.getByRole('heading', { level: 1, name: TITLE })).toBeVisible();
  await expect(crp.page.getByTestId('q-count')).toHaveCount(0);
  await crp.page.getByTestId('q-question_1').getByLabel(en.forms.yes, { exact: true }).check();
  await expect(crp.page.getByTestId('q-count')).toBeVisible();
  await expect(crp.page.getByTestId('q-select')).toContainText('Needs help');
  await crp.page.context().close();
});

for (const [viewport, size] of [['desktop', { width: 1366, height: 900 }], ['phone', { width: 390, height: 844 }]] as const) {
  for (const locale of ['en', 'te'] as const) {
    test(`axe and screenshots: forms screens (${viewport}, ${locale})`, async ({ browser }) => {
      test.setTimeout(1_200_000);
      mkdirSync(SHOTS, { recursive: true });
      const T = locale === 'te' ? te : en;
      const k = encodeURIComponent(state.key!);
      const screens = [['01-list', '/forms'], ['02-new', '/forms/new'], ['03-record', `/forms/${k}?a=1&b=2`], ['04-builder', `/forms/${k}/build`],
        ['05-preview', `/forms/${k}/v/1`]] as const;
      const da = await as(browser, 'da1');
      await da.page.setViewportSize(size);
      await da.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      for (const [name, path] of screens) {
        await go(da.page, `${da.d}${path}`);
        await expect(da.page.locator('html')).toHaveAttribute('lang', locale);
        await expect(da.page.getByRole('heading', { level: 1 })).toBeVisible();
        if (name === '01-list') await expect(da.page.getByRole('heading', { level: 1, name: T.formBuilder.title })).toBeVisible();
        await da.page.waitForLoadState('networkidle');
        await audit(da.page, `${name} ${viewport} ${locale}`);
        if (viewport === 'phone') {
          expect(await da.page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth), `${name} scrolls sideways`).toBeLessThanOrEqual(1);
        }
        await da.page.screenshot({ path: join(SHOTS, `${name}-${viewport}-${locale}.png`), fullPage: true });
      }
      await da.page.context().close();
    });
  }
}
