import { ORIGIN } from './port';
import { mkdirSync } from 'node:fs';
import { isAbsolute, join, resolve } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect as baseExpect, test, type Browser, type Page } from '@playwright/test';
import te from '../../../packages/i18n/messages/te.json' with { type: 'json' };
import { en, signIn, users } from './helpers';

/**
 * Project spine slice 1 and the women-entrepreneur pipeline end to end on the local stand-in (ADR-22), per role: the DPM
 * creates a project from a template (legs, stages and milestones come with it), the stage order and the delay reason of a
 * late milestone are enforced, units, the team and links are kept; the DPM sets up the entrepreneur pipeline, the APM adds an
 * entrepreneur of their mandal (no names anywhere) and records her stage move, which waits for review; the PD accepts it
 * (never the author); counts come from the units; another district is access denied. axe on every screen; screenshots
 * (desktop + phone, te + en). Test rows are labelled E2E and live only in the disposable e2e database.
 */
test.describe.configure({ mode: 'serial' });
const expect = baseExpect.configure({ timeout: 60_000 });
test.setTimeout(900_000); // first visits compile each route in `next dev`; other worktrees build on the same machine

const P = en.projects;
const E = en.entrepreneurs;
const W = en.website;
const stamp = Date.now();
const PROJECT = `E2E facility project ${stamp}`;
const PIPE = `E2E entrepreneur pipeline ${stamp}`;
const SHG = `E2E SHG ${stamp}`;
const SITE = `E2E site ${stamp}`;
const SHOTS_ENV = process.env.E2E_SHOTS_DIR;
const SHOTS = SHOTS_ENV ? (isAbsolute(SHOTS_ENV) ? SHOTS_ENV : resolve(SHOTS_ENV)) : resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'projects');
const daysAgo = (n: number) => new Date(Date.now() + 5.5 * 3_600_000 - n * 86_400_000).toISOString().slice(0, 10);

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
const fill = (template: string, values: Record<string, string | number>) =>
  Object.entries(values).reduce((s, [k, v]) => s.replace(`{${k}}`, String(v)), template);

test('DPM creates a project from a template; stage order and delay reasons are enforced; units, team and links', async ({ browser }) => {
  const mandal = users().apm1!.scopeName!;
  const dpm = await as(browser, 'dpm1');
  await go(dpm.page, `${dpm.d}/projects`);
  await expect(dpm.page.getByRole('heading', { level: 1, name: P.title })).toBeVisible();
  const nav = dpm.page.getByRole('navigation', { name: en.nav.primary });
  await expect(nav.getByRole('link', { exact: true, name: P.navLabel })).toBeVisible();
  await expect(nav.getByRole('link', { exact: true, name: E.navLabel })).toBeVisible();
  await expect(nav.getByRole('link', { exact: true, name: P.reviewNavLabel })).toBeVisible();

  // Pick the template, then fill in the project (nothing is pre-filled; the stage comes from the template).
  await go(dpm.page, `${dpm.d}/projects/new`);
  await dpm.page.getByRole('link', { name: fill(P.new.useLabel, { name: 'Facility or asset project' }) }).click();
  await bi(dpm.page, P.fields.name, 'English').fill(PROJECT);
  await bi(dpm.page, P.fields.name, 'Telugu').fill('పరీక్ష ప్రాజెక్టు');
  await byLabel(dpm.page, P.fields.startDate).fill(daysAgo(100));
  await byLabel(dpm.page, P.fields.sanctionedAmount).fill('40,00,000');
  await byLabel(dpm.page, 'Capacity (MT per day)').fill('ten');
  await dpm.page.getByRole('button', { exact: true, name: P.shared.save }).click();
  await expect(dpm.page.getByText(P.validation.number)).toBeVisible(); // a district field of the wrong kind: refused inline
  await byLabel(dpm.page, 'Capacity (MT per day)').fill('10');
  await dpm.page.getByRole('button', { exact: true, name: P.shared.save }).click();
  await expect(dpm.page.getByRole('heading', { level: 1, name: PROJECT })).toBeVisible();
  await expect(status(dpm.page, P.shared.saved)).toBeVisible();
  await expect(dpm.page.getByTestId('project-status')).toHaveText('Sanctioned');
  await expect(dpm.page.getByTestId('project-code')).toContainText(/PRJ-\d+-\d{4}-\d{4}/);
  await expect(dpm.page.getByTestId('milestone-track')).toContainText(P.vocab.milestone.overdue);
  await expect(dpm.page.getByTestId('project-details')).toContainText('₹40,00,000');
  const projectUrl = new URL(dpm.page.url()).pathname;

  // Stage move: only the next stage is offered; a late milestone needs a delay reason.
  await go(dpm.page, `${projectUrl}/timeline/new`);
  const toStage = byLabel(dpm.page, P.fields.toStage);
  await expect(toStage.locator('option').first()).toHaveText(fill(P.event.choice.next, { stage: 'Funds released to ZS' }));
  await expect(toStage.locator('option', { hasText: 'DPR approved' })).toHaveCount(0); // no skipping
  await dpm.page.getByRole('button', { exact: true, name: P.event.save }).click();
  await expect(dpm.page.getByText(P.errors.delay_reason)).toBeVisible();
  await byLabel(dpm.page, P.fields.reason).selectOption({ label: 'Fund lapse' });
  await dpm.page.getByRole('button', { exact: true, name: P.event.save }).click();
  await expect(status(dpm.page, P.shared.done.recorded)).toBeVisible();
  await expect(dpm.page.getByTestId('timeline')).toContainText('Sanctioned → Funds released to ZS');
  await expect(dpm.page.getByTestId('project-status')).toHaveText('Funded');
  await go(dpm.page, `${projectUrl}/milestones`);
  const late = dpm.page.getByTestId('milestone-table').getByRole('row').filter({ hasText: 'Funds released' });
  await expect(late).toContainText(P.vocab.milestone.reached_late);
  await expect(late).toContainText('Fund lapse');

  // A unit of the project (counted), the owner, and a fund-line link.
  await go(dpm.page, `${projectUrl}/units/new`);
  await byLabel(dpm.page, P.fields.unitKind).selectOption('facility');
  await byLabel(dpm.page, P.fields.label).fill(SITE);
  await byLabel(dpm.page, P.fields.mandal).selectOption({ label: mandal });
  await expect(dpm.page.getByText(en.chc.shared.place.loading)).toHaveCount(0);
  await dpm.page.getByRole('button', { exact: true, name: P.shared.save }).click();
  await expect(dpm.page.getByTestId('unit-title')).toContainText(SITE);
  await expect(dpm.page.getByTestId('unit-details')).toContainText(/UNT-\d+-\d{4}-\d{6}/);
  await go(dpm.page, `${projectUrl}/team/new`);
  const person = byLabel(dpm.page, P.fields.person);
  await person.selectOption({ label: (await person.locator('option', { hasText: 'Demo DPM' }).first().textContent())! });
  await byLabel(dpm.page, P.fields.role).selectOption('owner');
  await dpm.page.getByRole('button', { exact: true, name: P.shared.save }).click();
  await expect(dpm.page.getByTestId('team-table')).toContainText('Demo DPM');
  await expect(dpm.page.getByTestId('team-table')).toContainText(P.vocab.role.owner);
  await go(dpm.page, `${projectUrl}/links/new`);
  await byLabel(dpm.page, P.links.type).selectOption('programme');
  await byLabel(dpm.page, P.fields.role).selectOption('funded_by');
  await dpm.page.getByRole('button', { exact: true, name: P.links.continue }).click();
  const programme = byLabel(dpm.page, P.vocab.linkType.programme);
  await programme.selectOption({ index: 1 });
  await dpm.page.getByRole('button', { exact: true, name: P.shared.save }).click();
  await expect(dpm.page.getByTestId('link-table')).toContainText(P.vocab.linkRole.funded_by);
  await go(dpm.page, `${dpm.d}/projects?q=${encodeURIComponent(PROJECT)}`);
  await expect(dpm.page.getByTestId('project-table')).toContainText(fill(P.list.unitsOf, { achieved: 0, total: 1 }));
});

test('Entrepreneur pipeline: APM adds an entrepreneur (no names) and moves her stage; the PD reviews; counts come from units', async ({ browser }) => {
  const mandal = users().apm1!.scopeName!;
  const dpm = await as(browser, 'dpm1');
  // The pipeline project is set up once from the configured template.
  await go(dpm.page, `${dpm.d}/entrepreneurs`);
  await expect(dpm.page.getByRole('heading', { level: 1, name: E.title })).toBeVisible();
  await expect(dpm.page.getByText(E.noProject)).toBeVisible();
  await dpm.page.getByRole('link', { name: E.createProject }).click();
  await bi(dpm.page, P.fields.name, 'English').fill(PIPE);
  await byLabel(dpm.page, P.fields.startDate).fill(daysAgo(0));
  await dpm.page.getByRole('button', { exact: true, name: P.shared.save }).click();
  await expect(dpm.page.getByRole('heading', { level: 1, name: PIPE })).toBeVisible();
  await expect(dpm.page.getByTestId('project-status')).toHaveText('Executing');
  // The SHG lives in the Institution Registry (type and rules from configuration).
  await go(dpm.page, `${dpm.d}/institutions/new?type=shg`);
  await dpm.page.getByLabel(en.institutions.form.nameEn, { exact: true }).fill(SHG);
  await dpm.page.getByLabel(en.institutions.form.code, { exact: true }).fill(`E2E-SHG-${stamp}`);
  await dpm.page.getByRole('combobox', { name: new RegExp(`^${en.institutions.form.mandal}`) }).selectOption({ label: mandal });
  await dpm.page.getByRole('button', { name: /^Save / }).click();
  await expect(dpm.page.getByRole('heading', { level: 1, name: SHG })).toBeVisible();

  // The APM adds an entrepreneur of their mandal: SHG, place, sector, amounts; there is no name field at all.
  const apm = await as(browser, 'apm1');
  await go(apm.page, `${apm.d}/entrepreneurs/new`);
  const form = apm.page.getByTestId('unit-form');
  await expect(form.getByLabel(/name/i)).toHaveCount(0);
  await expect(form.getByLabel(/phone|aadhaar|bank/i)).toHaveCount(0);
  await apm.page.getByLabel(en.chc.shared.link.search, { exact: true }).fill(SHG);
  const shg = byLabel(apm.page, P.fields.shg);
  await expect(shg.locator('option', { hasText: SHG })).toHaveCount(1);
  await shg.selectOption({ label: (await shg.locator('option', { hasText: SHG }).textContent())! });
  await byLabel(apm.page, P.fields.mandal).selectOption({ label: mandal });
  await expect(apm.page.getByText(en.chc.shared.place.loading)).toHaveCount(0);
  await byLabel(apm.page, P.fields.sector).selectOption({ label: `Livestock · ${P.vocab.sectorGroup.farm}` });
  await bi(apm.page, P.fields.activity, 'English').fill('Dairy, two milch animals');
  await byLabel(apm.page, P.fields.enterpriseStatus).selectOption('new');
  await byLabel(apm.page, P.fields.investmentAmount).fill('1,20,000');
  await apm.page.getByRole('button', { exact: true, name: P.shared.save }).click();
  await expect(apm.page.getByTestId('entrepreneur-code')).toHaveText(/^UNT-\d+-\d{4}-\d{6}$/);
  await expect(apm.page.getByTestId('unit-shg')).toContainText(SHG);
  await expect(apm.page.getByTestId('unit-status')).toHaveText('Proposed');
  const code = (await apm.page.getByTestId('entrepreneur-code').textContent())!;
  const entrepreneurUrl = new URL(apm.page.url()).pathname;

  // The APM records the stage move; it waits for review (the APM cannot review).
  await byLabel(apm.page, P.fields.toStage).selectOption({ label: fill(P.event.choice.next, { stage: 'Credit sanctioned' }) });
  await apm.page.getByRole('button', { exact: true, name: P.event.save }).click();
  await expect(status(apm.page, P.shared.done.pending)).toBeVisible();
  await expect(apm.page.getByTestId('unit-status')).toHaveText('Proposed');
  await expect(apm.page.getByText(fill(P.unit.pending, { n: 1 }))).toBeVisible();
  await expect(apm.page.getByRole('navigation', { name: en.nav.primary }).getByRole('link', { exact: true, name: P.reviewNavLabel })).toHaveCount(0);
  const denied = await apm.page.goto(`${apm.d}/projects/review`);
  expect(denied?.status()).toBe(403);

  // The PD accepts it from the review queue.
  const pd = await as(browser, 'pd1');
  await go(pd.page, `${pd.d}/projects/review`);
  const item = pd.page.getByTestId('review-queue').getByRole('listitem').filter({ hasText: code });
  await expect(item).toContainText('Identified → Credit sanctioned');
  await item.getByRole('button', { name: new RegExp(`^${P.review.accept}`) }).click();
  await expect(status(pd.page, P.shared.done.accepted)).toBeVisible();
  await expect(pd.page.getByTestId('review-queue').getByRole('listitem').filter({ hasText: code })).toHaveCount(0);

  // The unit moved; the pipeline counts it (from units, cumulative).
  await go(apm.page, entrepreneurUrl);
  await expect(apm.page.getByTestId('unit-status')).toHaveText('Funded');
  await expect(apm.page.getByTestId('unit-timeline')).toContainText(P.vocab.review.accepted);
  await go(dpm.page, `${dpm.d}/entrepreneurs`);
  await expect(dpm.page.getByTestId('reached-identified')).toHaveText('1');
  await expect(dpm.page.getByTestId('reached-credit_sanctioned')).toHaveText('1');
  await expect(dpm.page.getByTestId('reached-grounded')).toHaveText('0');
  await expect(dpm.page.getByTestId('entrepreneur-table')).toContainText(code);
  await expect(dpm.page.getByTestId('entrepreneur-table')).toContainText(SHG);

  // The District Admin reads (no add); another district is access denied.
  const da = await as(browser, 'da1');
  await go(da.page, `${da.d}/entrepreneurs`);
  await expect(da.page.getByTestId('entrepreneur-table')).toContainText(code);
  await expect(da.page.getByRole('link', { name: E.add })).toHaveCount(0);
  const other = users().pd2!.districtCode!;
  const otherDistrict = await pd.page.goto(`/d/${other}/projects`);
  expect(otherDistrict?.status()).toBe(403);
});

const SCREENS = (project: string, unit: string, entrepreneur: string, typeId: string) => [
  ['01-projects', '/projects'], ['02-project-new', '/projects/new'], ['03-project-new-form', `/projects/new?type=${typeId}`],
  ['04-project', project], ['05-project-edit', `${project}/edit`], ['06-project-units', `${project}/units`],
  ['07-project-milestones', `${project}/milestones`], ['08-project-timeline', `${project}/timeline`], ['09-project-team', `${project}/team`],
  ['10-project-links', `${project}/links`], ['11-unit-new', `${project}/units/new`], ['12-unit', unit], ['13-unit-edit', `${unit}/edit`],
  ['14-event-new', `${project}/timeline/new`], ['15-team-new', `${project}/team/new`], ['16-link-new', `${project}/links/new`],
  ['17-link-new-form', `${project}/links/new?type=programme&role=funded_by`], ['18-review', '/projects/review'],
  ['19-entrepreneurs', '/entrepreneurs'], ['20-entrepreneur-new', '/entrepreneurs/new'], ['21-entrepreneur', entrepreneur],
  ['22-entrepreneur-edit', `${entrepreneur}/edit`],
] as const;

for (const [viewport, size] of [['desktop', { width: 1366, height: 900 }], ['phone', { width: 390, height: 844 }]] as const) {
  for (const locale of ['en', 'te'] as const) {
    test(`axe and screenshots: every project and entrepreneur screen (${viewport}, ${locale})`, async ({ browser }) => {
      test.setTimeout(1_200_000); // first visits compile each route in `next dev`
      mkdirSync(SHOTS, { recursive: true });
      const dpm = await as(browser, 'dpm1');
      await go(dpm.page, `${dpm.d}/projects?q=${encodeURIComponent(PROJECT)}`);
      const project = (await dpm.page.getByTestId('project-table').getByRole('link').first().getAttribute('href'))!.replace(dpm.d, '');
      await go(dpm.page, `${dpm.d}${project}/units`);
      const unit = (await dpm.page.getByTestId('unit-table').getByRole('link').first().getAttribute('href'))!.replace(dpm.d, '');
      await go(dpm.page, `${dpm.d}/entrepreneurs`);
      const entrepreneur = (await dpm.page.getByTestId('entrepreneur-table').getByRole('link').first().getAttribute('href'))!.replace(dpm.d, '');
      await go(dpm.page, `${dpm.d}/projects/new`);
      const typeId = new URL((await dpm.page.getByTestId('type-list').getByRole('link').first().getAttribute('href'))!, ORIGIN).searchParams.get('type')!;
      await dpm.page.setViewportSize(size);
      await dpm.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      const T = locale === 'te' ? te : en;
      for (const [name, path] of SCREENS(project, unit, entrepreneur, typeId)) {
        await go(dpm.page, `${dpm.d}${path}`);
        await expect(dpm.page.locator('html')).toHaveAttribute('lang', locale);
        await expect(dpm.page.getByRole('navigation', { name: path.startsWith('/entrepreneurs') ? T.entrepreneurs.tabsLabel : T.projects.tabsLabel })).toBeVisible();
        await dpm.page.waitForLoadState('networkidle');
        await audit(dpm.page, `${name} ${viewport} ${locale}`);
        if (viewport === 'phone') {
          const wide = await dpm.page.evaluate(() => [...document.querySelectorAll('body *')]
            .filter((e) => e.getBoundingClientRect().right > window.innerWidth + 1 && !e.parentElement?.closest('.table-wrap'))
            .slice(0, 4).map((e) => `${e.tagName.toLowerCase()}.${String(e.className).slice(0, 40)} w=${Math.round(e.getBoundingClientRect().width)}`).join(' | '));
          expect(await dpm.page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth), `${name} scrolls sideways: ${wide}`).toBeLessThanOrEqual(1);
        }
        await dpm.page.screenshot({ path: join(SHOTS, `${name}-${viewport}-${locale}.png`), fullPage: true });
      }
    });
  }
}
