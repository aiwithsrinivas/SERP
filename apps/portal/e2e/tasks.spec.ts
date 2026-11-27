import { ORIGIN } from './port';
import { mkdirSync } from 'node:fs';
import { isAbsolute, join, resolve } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect as baseExpect, test, type Browser, type Page } from '@playwright/test';
import te from '../../../packages/i18n/messages/te.json' with { type: 'json' };
import { en, signIn, users } from './helpers';

/**
 * Tasks slice 1 end to end on the local stand-in (ADR-22), per role: the DPM creates a task for the APM in the APM's mandal
 * (a due date in the past is refused), reminds the owner and escalates it; the APM finds it on My tasks, starts it, blocks it
 * with a reason and marks it done; the escalation reaches the DPM's inbox and is acknowledged; the PD copies a configuration
 * example into a district template (it starts off), previews its next occurrences, switches it on and sets the district's
 * reminder days within the delegation; a DPM cannot open the reminder rules; another district is access denied; the job route
 * is switched off without its secret. axe on every screen; screenshots (desktop + phone, te + en). Test rows are labelled
 * E2E and live only in the disposable e2e database.
 */
test.describe.configure({ mode: 'serial' });
const expect = baseExpect.configure({ timeout: 60_000 });
test.setTimeout(900_000); // first visits compile each route in `next dev`; other worktrees build on the same machine

const T = en.tasks;
const W = en.website;
const stamp = Date.now();
const TASK = `E2E task ${stamp}`;
const OPEN_TASK = `E2E open task ${stamp}`;
const SHOTS_ENV = process.env.E2E_SHOTS_DIR;
const SHOTS = SHOTS_ENV ? (isAbsolute(SHOTS_ENV) ? SHOTS_ENV : resolve(SHOTS_ENV)) : resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'tasks');
const dayIST = (n: number) => new Date(Date.now() + 5.5 * 3_600_000 + n * 86_400_000).toISOString().slice(0, 10);
const fill = (template: string, values: Record<string, string | number>) =>
  Object.entries(values).reduce((s, [k, v]) => s.replace(`{${k}}`, String(v)), template);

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

const byLabel = (page: Page, label: string) => page.getByLabel(label, { exact: true });
const bi = (page: Page, label: string, lang: 'English' | 'Telugu') =>
  page.getByLabel(`${label} (${lang === 'English' ? W.form.english : W.form.telugu})`, { exact: true });
const go = async (page: Page, path: string) => page.goto(path).catch(() => page.goto(path));
const status = (page: Page, text: string) => page.getByRole('status').filter({ hasText: text });

let taskPath = '';

test('DPM creates a task for the APM, reminds and escalates it; the APM works it; the escalation is acknowledged', async ({ browser }) => {
  const apm = users().apm1!;
  const dpm = await as(browser, 'dpm1');
  await go(dpm.page, `${dpm.d}/tasks`);
  await expect(dpm.page.getByRole('heading', { level: 1, name: T.title })).toBeVisible();
  const nav = dpm.page.getByRole('navigation', { name: en.nav.primary });
  await expect(nav.getByRole('link', { exact: true, name: T.navLabel })).toBeVisible();
  await expect(dpm.page.getByTestId('task-tabs').getByRole('link', { name: T.tabs.board })).toBeVisible();
  await expect(dpm.page.getByTestId('task-tabs').getByRole('link', { name: T.tabs.rules })).toHaveCount(0); // not delegated to a DPM

  await go(dpm.page, `${dpm.d}/tasks/new`);
  await dpm.page.waitForLoadState('networkidle'); // the form submits through React: wait for hydration (slow `next dev`)
  await bi(dpm.page, T.fields.title, 'English').fill(TASK);
  await bi(dpm.page, T.fields.title, 'Telugu').fill('పరీక్ష పని');
  await byLabel(dpm.page, T.fields.due).fill(dayIST(-1));
  await byLabel(dpm.page, T.fields.mandal).selectOption({ label: apm.scopeName! });
  await byLabel(dpm.page, T.fields.owner).selectOption({ label: `${apm.name} · ${apm.roleName}` });
  await dpm.page.getByRole('button', { exact: true, name: T.form.save }).click();
  await expect(dpm.page.getByText(T.validation.past)).toBeVisible(); // nothing due in the past
  await byLabel(dpm.page, T.fields.due).fill(dayIST(3));
  await dpm.page.getByRole('button', { exact: true, name: T.form.save }).click();
  await expect(dpm.page.getByRole('heading', { level: 1, name: TASK })).toBeVisible();
  await expect(status(dpm.page, T.done.saved)).toBeVisible();
  await expect(dpm.page.getByTestId('task-status')).toHaveText(T.vocab.status.open);
  await expect(dpm.page.getByTestId('task-owner')).toHaveText(apm.name);
  taskPath = new URL(dpm.page.url()).pathname;

  // Remind owner and Escalate now are logged in the history.
  await dpm.page.getByTestId('task-remind-open').click();
  await dpm.page.getByRole('button', { exact: true, name: T.actions.confirmRemind }).click();
  await expect(status(dpm.page, T.done.reminded)).toBeVisible();
  await expect(dpm.page.getByTestId('task-history')).toContainText(fill(T.history.reminded, { who: 'Demo DPM' }));
  await dpm.page.getByTestId('task-escalate-open').click();
  await dpm.page.getByRole('button', { exact: true, name: T.actions.confirmEscalate }).click();
  await expect(status(dpm.page, T.done.escalated)).toBeVisible();
  await expect(dpm.page.getByTestId('task-history')).toContainText('Escalated to level 1');

  // The APM finds it on My tasks (This week), starts it, blocks it with a reason and marks it done.
  const a = await as(browser, 'apm1');
  await go(a.page, `${a.d}/tasks`);
  const card = a.page.getByTestId('task-card').filter({ hasText: TASK });
  await expect(card).toBeVisible();
  await expect(card).toHaveAttribute('data-bucket', 'week');
  await card.getByRole('link', { name: TASK }).first().click();
  await expect(a.page.getByRole('heading', { level: 1, name: TASK })).toBeVisible();
  await expect(a.page.getByTestId('task-edit')).toBeVisible(); // the APM supervises their mandal
  await a.page.getByRole('button', { name: fill(T.actions.startOf, { title: TASK }) }).click();
  await expect(a.page.getByTestId('task-status')).toHaveText(T.vocab.status.in_progress);
  await a.page.locator('summary', { hasText: T.actions.block }).click();
  await a.page.getByRole('button', { exact: true, name: T.actions.confirmBlock }).click();
  await expect(a.page.getByText(T.validation.blockedReason)).toBeVisible();
  await byLabel(a.page, T.actions.blockedReason).fill('Group did not meet this week');
  await a.page.getByRole('button', { exact: true, name: T.actions.confirmBlock }).click();
  await expect(a.page.getByTestId('task-status')).toHaveText(T.vocab.status.blocked);
  await expect(a.page.getByTestId('task-details')).toContainText('Group did not meet this week');

  // The escalation went to the DPM (nearest holder of the receive permission above the owner): acknowledge it from My tasks.
  await go(dpm.page, `${dpm.d}/tasks`);
  const esc = dpm.page.getByTestId('escalated-to-me');
  await expect(esc).toContainText(TASK);
  await esc.locator('summary').first().click();
  await byLabel(dpm.page, T.actions.ackNote).fill('Will visit on Friday');
  await dpm.page.getByRole('button', { exact: true, name: T.actions.confirmAcknowledge }).click();
  await expect(status(dpm.page, T.done.acknowledged)).toBeVisible();

  await go(a.page, taskPath.replace(dpm.d, a.d));
  // The APM may not read the DPM's profile (OPEN_DECISIONS #230): the history says "a colleague", never "the system".
  await expect(a.page.getByTestId('task-history')).toContainText(fill(T.history.acknowledged, { who: T.owner.someone, at: '' }).trim());
  await expect(a.page.getByTestId('task-history')).toContainText(fill(T.history.created, { who: T.owner.someone }));
  await a.page.getByTestId('task-done-open').click();
  await byLabel(a.page, T.actions.note).fill('Met the group on Thursday');
  await a.page.getByRole('button', { exact: true, name: T.actions.confirmDone }).click();
  await expect(a.page.getByTestId('task-status')).toHaveText(T.vocab.status.done);
  await expect(a.page.getByTestId('task-history')).toContainText('Met the group on Thursday');

  // The team board shows it by owner; another district is access denied.
  await go(dpm.page, `${dpm.d}/tasks/board?by=owner`);
  await expect(dpm.page.getByTestId('team-board')).toContainText(apm.name);
  const other = users().pd2!.districtCode!;
  const denied = await dpm.page.goto(`/d/${other}/tasks`);
  expect(denied?.status()).toBe(403);
});

test('PD copies an example into a district template, switches it on and sets the district reminder days; a DPM cannot', async ({ browser, request }) => {
  const pd = await as(browser, 'pd1');
  // The PD creates tasks (matrix R C): a district-wide one for themselves (kept open for the screenshots).
  await go(pd.page, `${pd.d}/tasks/new`);
  await pd.page.waitForLoadState('networkidle');
  await bi(pd.page, T.fields.title, 'English').fill(OPEN_TASK);
  await byLabel(pd.page, T.fields.due).fill(dayIST(10));
  await byLabel(pd.page, T.fields.priority).selectOption('high');
  await pd.page.getByRole('button', { exact: true, name: T.form.save }).click();
  await expect(pd.page.getByRole('heading', { level: 1, name: OPEN_TASK })).toBeVisible();
  await expect(pd.page.getByTestId('task-owner')).toHaveText(T.owner.you);
  await expect(pd.page.getByTestId('task-edit')).toHaveCount(0); // the PD does not edit (no work.task.update)

  await go(pd.page, `${pd.d}/tasks/templates`);
  await expect(pd.page.getByRole('heading', { level: 1, name: T.templates.title })).toBeVisible();
  const examples = pd.page.getByTestId('template-card').and(pd.page.locator('[data-example="true"]'));
  await expect(examples).toHaveCount(2);
  await examples.filter({ hasText: 'IFC monthly report' }).getByTestId('template-copy').click();
  await pd.page.waitForLoadState('networkidle');
  await expect(byLabel(pd.page, T.fields.code)).toHaveValue('district.ifc_monthly_report');
  await expect(byLabel(pd.page, T.fields.formKey)).toHaveValue('field.ifc_monthly_report');
  await byLabel(pd.page, T.fields.code).fill(`district.ifc_monthly_${stamp}`);
  await byLabel(pd.page, T.fields.ownerPermission).selectOption('work.escalation.receive');
  await pd.page.getByRole('button', { exact: true, name: T.form.save }).click();
  await expect(pd.page.getByTestId('template-state')).toHaveText(T.templates.off);
  await expect(pd.page.getByTestId('template-preview').locator('tbody tr')).toHaveCount(6);
  await pd.page.getByRole('button', { exact: true, name: T.templates.enable }).click();
  await expect(pd.page.getByTestId('template-state')).toHaveText(T.templates.on);
  await expect(status(pd.page, T.done.enabled)).toBeVisible();

  await go(pd.page, `${pd.d}/tasks/rules`);
  await expect(pd.page.getByTestId('rules-ladder')).toBeVisible();
  await expect(pd.page.getByTestId('rules-effective')).toContainText('2, 1, 0');
  await pd.page.getByLabel(T.rules.own).first().check();
  await byLabel(pd.page, T.rules.beforeDaysValue).fill('3, 1');
  await pd.page.getByRole('button', { exact: true, name: T.rules.save }).click();
  await expect(status(pd.page, T.done.saved)).toBeVisible();
  await expect(pd.page.getByTestId('rules-effective')).toContainText('3, 1');
  await expect(pd.page.getByTestId('rules-platform')).toContainText('2, 1, 0');

  const dpm = await as(browser, 'dpm1');
  const denied = await dpm.page.goto(`${dpm.d}/tasks/rules`);
  expect(denied?.status()).toBe(403);
  await go(dpm.page, `${dpm.d}/tasks/templates`);
  await expect(dpm.page.getByRole('link', { name: T.templates.new })).toHaveCount(0); // reads, does not manage

  // The job route is switched off without its server-only secret (no schedule is configured, OPEN_DECISIONS #225).
  const job = await request.post(`${ORIGIN}/api/jobs/work`, { headers: { authorization: 'Bearer nope' } });
  expect([401, 503]).toContain(job.status());
});

const SCREENS = (task: string, template: string) => [
  ['01-my-tasks', '/tasks'], ['02-board', '/tasks/board'], ['03-board-mandal', '/tasks/board?by=mandal'], ['04-new', '/tasks/new'],
  ['05-task', task], ['06-task-edit', `${task}/edit`], ['07-templates', '/tasks/templates'], ['08-template', template],
  ['09-template-new', '/tasks/templates/new'], ['10-rules', '/tasks/rules'],
] as const;

for (const [viewport, size] of [['desktop', { width: 1366, height: 900 }], ['phone', { width: 390, height: 844 }]] as const) {
  for (const locale of ['en', 'te'] as const) {
    test(`axe and screenshots: every task screen (${viewport}, ${locale})`, async ({ browser }) => {
      test.setTimeout(1_200_000); // first visits compile each route in `next dev`
      mkdirSync(SHOTS, { recursive: true });
      const da = await as(browser, 'da1');
      await go(da.page, `${da.d}/tasks/board?by=owner&q=${encodeURIComponent(OPEN_TASK)}`);
      const task = (await da.page.getByTestId('team-board').getByRole('link', { name: OPEN_TASK }).first().getAttribute('href'))!.replace(da.d, '');
      await go(da.page, `${da.d}/tasks/templates`);
      const template = (await da.page.getByTestId('template-card').and(da.page.locator('[data-example="false"]')).first()
        .getByRole('link').first().getAttribute('href'))!.replace(da.d, '');
      await da.page.setViewportSize(size);
      await da.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      const M = locale === 'te' ? te : en;
      for (const [name, path] of SCREENS(task, template)) {
        await go(da.page, `${da.d}${path}`);
        await expect(da.page.locator('html')).toHaveAttribute('lang', locale);
        await expect(da.page.getByRole('navigation', { name: M.tasks.tabsLabel })).toBeVisible();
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
