import { ORIGIN } from './port';
import { mkdirSync } from 'node:fs';
import { isAbsolute, join, resolve } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect as baseExpect, test, type Browser, type Page } from '@playwright/test';
import te from '../../../packages/i18n/messages/te.json' with { type: 'json' };
import { en, signIn, users } from './helpers';

/**
 * CHC and IFC slice 1 end to end on the local stand-in (ADR-22), per role: the DPM registers a centre and keeps its
 * registers (equipment, rate card, hire log, maintenance) and a cluster with its action plan, achievements and LSC;
 * the PD verifies (never their own entries; an edit puts an entry back to Reported); the APM works in their own mandal
 * only; the District Admin reads; another district is access denied. axe on every screen; screenshots (desktop +
 * phone, te + en). Test rows are clearly labelled E2E and live only in the disposable e2e database.
 */
test.describe.configure({ mode: 'serial' });
// Saves can take long on a cold `next dev` while other worktrees build on the same machine.
const expect = baseExpect.configure({ timeout: 60_000 });
test.setTimeout(900_000); // first visits compile each route in `next dev`; other worktrees build on the same machine

const C = en.chc;
const I = en.ifc;
const W = en.website;
const stamp = Date.now();
const CENTRE = `E2E centre ${stamp}`;
const OTHER = `E2E other-mandal centre ${stamp}`;
const T1 = `E2E tractor ${stamp}`;
const T2 = `E2E sprayer ${stamp}`;
const CODE = `E2E-IFC-${String(stamp).slice(-6)}`;
const CLUSTER = `E2E cluster ${stamp}`;
const SHOTS_ENV = process.env.E2E_SHOTS_DIR;
const SHOTS = SHOTS_ENV ? (isAbsolute(SHOTS_ENV) ? SHOTS_ENV : resolve(SHOTS_ENV)) : resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'chc-ifc');

const today = () => new Date(Date.now() + 5.5 * 3_600_000).toISOString().slice(0, 10);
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

const bi = (page: Page, label: string, lang: 'English' | 'Telugu') =>
  page.getByLabel(`${label} (${lang === 'English' ? W.form.english : W.form.telugu})`, { exact: true });
const byLabel = (page: Page, label: string) => page.getByLabel(label, { exact: true });
const save = (page: Page) => page.getByRole('button', { exact: true, name: C.shared.save }).click();
const savedNotice = (page: Page) => page.getByRole('status').filter({ hasText: C.shared.saved });
const go = async (page: Page, path: string) => page.goto(path).catch(() => page.goto(path));

async function registerCentre(page: Page, d: string, name: string, mandal: string) {
  await go(page, `${d}/chc/centres/new`);
  await bi(page, C.centre.fields.name, 'English').fill(name);
  await bi(page, C.centre.fields.name, 'Telugu').fill('పరీక్ష కేంద్రం');
  await byLabel(page, C.centre.fields.mandal).selectOption({ label: mandal });
  await expect(page.getByText(C.shared.place.loading)).toHaveCount(0); // villages of that mandal loaded
  await byLabel(page, C.centre.fields.managedBy).selectOption('fpo');
  await byLabel(page, C.centre.fields.openedOn).fill(daysAgo(300));
  await byLabel(page, C.centre.fields.committeeSize).fill('7');
  await save(page);
  await expect(savedNotice(page)).toBeVisible();
  await expect(page.getByRole('heading', { level: 1, name })).toBeVisible();
}

test('DPM keeps a centre\'s registers; PD verifies; an edit puts it back to Reported', async ({ browser }) => {
  const mandal = users().apm1!.scopeName!;
  const dpm = await as(browser, 'dpm1');
  await go(dpm.page, `${dpm.d}/chc`);
  await expect(dpm.page.getByRole('heading', { level: 1, name: C.title })).toBeVisible();
  await expect(dpm.page.getByRole('navigation', { name: en.nav.primary }).getByRole('link', { exact: true, name: C.nav })).toBeVisible();
  await expect(dpm.page.getByRole('navigation', { name: en.nav.primary }).getByRole('link', { exact: true, name: I.nav })).toBeVisible();
  await registerCentre(dpm.page, dpm.d, CENTRE, mandal);
  await expect(dpm.page.getByTestId('managed-by-link')).toHaveText(C.shared.notLinked);
  await expect(dpm.page.getByText(C.shared.ownEntry)).toBeVisible(); // DPM holds verify, but not for own entries
  const centreUrl = new URL(dpm.page.url()).pathname;

  // Equipment: one working, one not working with a reason.
  await go(dpm.page, `${centreUrl}/equipment/new`);
  await byLabel(dpm.page, C.equipment.fields.label).fill(T1);
  await byLabel(dpm.page, C.equipment.fields.purchaseValue).fill('6,50,000');
  await save(dpm.page);
  await expect(dpm.page.getByTestId('equipment-table')).toContainText(T1);
  await expect(dpm.page.getByTestId('equipment-table')).toContainText('₹6,50,000');
  await go(dpm.page, `${centreUrl}/equipment/new`);
  await byLabel(dpm.page, C.equipment.fields.type).selectOption('sprayer');
  await byLabel(dpm.page, C.equipment.fields.label).fill(T2);
  await dpm.page.getByRole('radio', { name: C.vocab.working.no }).check();
  await save(dpm.page); // no reason yet: refused inline
  await expect(dpm.page.getByText(C.validation.reasonRequired)).toBeVisible();
  await byLabel(dpm.page, C.equipment.fields.reason).selectOption('repair_pending');
  await save(dpm.page);
  await expect(dpm.page.getByTestId('equipment-table').getByRole('row').filter({ hasText: T2 })).toContainText(C.vocab.reason.repair_pending);

  // Rate card, then a hire priced from the rate in force.
  await go(dpm.page, `${centreUrl}/rates/new`);
  await byLabel(dpm.page, C.rates.fields.rate).fill('900');
  await byLabel(dpm.page, C.rates.fields.marketRate).fill('1000');
  await byLabel(dpm.page, C.rates.fields.from).fill(daysAgo(30));
  await byLabel(dpm.page, C.rates.fields.approvedNote).fill('E2E resolution 1');
  await save(dpm.page);
  await expect(dpm.page.getByTestId('rate-table')).toContainText('₹900');
  await expect(dpm.page.getByTestId('rate-table')).toContainText(C.rates.atOrBelow);
  await go(dpm.page, `${centreUrl}/hires/new`);
  await byLabel(dpm.page, C.hires.fields.equipment).selectOption({ label: T1 });
  await byLabel(dpm.page, C.hires.fields.date).fill(today());
  await byLabel(dpm.page, C.hires.fields.quantity).fill('2.5');
  await byLabel(dpm.page, C.hires.fields.received).fill('2000');
  await byLabel(dpm.page, C.hires.fields.hirerName).fill('E2E hirer');
  await save(dpm.page);
  const hire = dpm.page.getByTestId('hire-table').getByRole('row').filter({ hasText: T1 });
  await expect(hire).toContainText('₹2,250');
  await expect(hire).toContainText('₹2,000');
  expect((await dpm.page.getByTestId('hire-table').locator('th').allTextContents()).join(' ')).not.toMatch(/phone/i);

  // Maintenance with downtime from the dates.
  await go(dpm.page, `${centreUrl}/maintenance/new`);
  await byLabel(dpm.page, C.hires.fields.equipment).selectOption({ label: T2 });
  await byLabel(dpm.page, C.maintenance.fields.kind).selectOption('repair');
  await byLabel(dpm.page, C.maintenance.fields.startedOn).fill(daysAgo(10));
  await byLabel(dpm.page, C.maintenance.fields.completedOn).fill(daysAgo(4));
  await byLabel(dpm.page, C.maintenance.fields.cost).fill('3500');
  await byLabel(dpm.page, C.maintenance.fields.description).fill('E2E clutch plate replaced');
  await save(dpm.page);
  await expect(dpm.page.getByTestId('maintenance-table')).toContainText('6 days');

  // Overview figures come from these entries.
  await go(dpm.page, `${dpm.d}/chc`);
  await expect(dpm.page.getByTestId('kpi-equipment')).toContainText('1 / 2');
  await expect(dpm.page.getByTestId('kpi-month')).toContainText('₹2,000');

  // PD verifies the centre and the hire; never sees edit buttons.
  const pd = await as(browser, 'pd1');
  await go(pd.page, centreUrl);
  await expect(pd.page.getByRole('link', { name: C.record.edit })).toHaveCount(0);
  await pd.page.getByRole('button', { exact: true, name: C.shared.verify }).click();
  await expect(pd.page.getByRole('status').filter({ hasText: C.shared.done.verified })).toBeVisible();
  await expect(pd.page.locator('h1 ~ [data-trust]')).toHaveText(C.shared.trust.verified);
  await go(pd.page, `${centreUrl}/hires`);
  await expect(pd.page.getByRole('link', { name: C.hires.add })).toHaveCount(0);
  await pd.page.getByTestId('hire-table').getByRole('row').filter({ hasText: T1 }).getByRole('button', { name: /^Verify/ }).click();
  await expect(pd.page.getByRole('status').filter({ hasText: C.shared.done.verified })).toBeVisible();
  await expect(pd.page.getByTestId('hire-table').getByRole('row').filter({ hasText: T1 })).toContainText(C.shared.trust.verified);
  expect((await pd.page.goto(`${pd.d}/chc/centres/new`))?.status()).toBe(403);

  // DPM edits the verified centre: it is Reported again; the history shows who did what, never values.
  await go(dpm.page, `${centreUrl}/edit`);
  await expect(dpm.page.getByText(C.shared.editResets)).toBeVisible();
  await byLabel(dpm.page, C.centre.fields.notes).fill('E2E note');
  await save(dpm.page);
  await expect(dpm.page.locator('h1 ~ [data-trust]')).toHaveText(C.shared.trust.reported);
  // A wrong hire is removed with a reason.
  await go(dpm.page, `${centreUrl}/hires/new`);
  await byLabel(dpm.page, C.hires.fields.equipment).selectOption({ label: T1 });
  await byLabel(dpm.page, C.hires.fields.date).fill(daysAgo(1));
  await byLabel(dpm.page, C.hires.fields.quantity).fill('1');
  await byLabel(dpm.page, C.hires.fields.received).fill('0');
  await save(dpm.page);
  const dup = dpm.page.getByTestId('hire-table').getByRole('row').filter({ hasText: '₹0' });
  await dup.locator('summary').filter({ hasText: C.shared.remove }).click();
  await dup.getByLabel(C.shared.reason, { exact: true }).fill('E2E entered twice');
  await dup.getByRole('button', { exact: true, name: C.shared.confirmRemove }).click();
  await expect(dpm.page.getByRole('status').filter({ hasText: C.shared.done.removed })).toBeVisible();
  await go(dpm.page, `${centreUrl}/history`);
  const history = dpm.page.getByTestId('history');
  await expect(history).toContainText('E2E entered twice');
  await expect(history).toContainText(users().pd1!.name);
  await expect(history).not.toContainText('E2E hirer');
});

test('APM works in their own mandal only; District Admin reads; another district is denied', async ({ browser }) => {
  const apmMandal = users().apm1!.scopeName!;
  const dpm = await as(browser, 'dpm1');
  await go(dpm.page, `${dpm.d}/chc/centres/new`);
  const options = await byLabel(dpm.page, C.centre.fields.mandal).locator('option').allTextContents();
  const otherMandal = options.find((o) => o !== '—' && o !== apmMandal)!;
  await registerCentre(dpm.page, dpm.d, OTHER, otherMandal);
  const otherUrl = new URL(dpm.page.url()).pathname;

  const apm = await as(browser, 'apm1');
  await go(apm.page, `${apm.d}/chc/centres`);
  await expect(apm.page.getByTestId('centre-table')).toContainText(CENTRE);
  await expect(apm.page.getByTestId('centre-table')).not.toContainText(OTHER);
  await expect(apm.page.getByRole('link', { name: C.centres.new })).toHaveCount(0);
  expect((await apm.page.goto(`${apm.d}/chc/centres/new`))?.status()).toBe(403);
  expect((await apm.page.goto(otherUrl))?.status()).toBe(404);
  // The APM keeps the register of a centre in their mandal and may verify others' entries there.
  await go(apm.page, `${apm.d}/chc/centres`);
  await apm.page.getByTestId('centre-table').getByRole('link', { exact: true, name: CENTRE }).click();
  await apm.page.getByTestId('record-tabs').getByRole('link', { name: C.record.tabs.equipment }).click();
  await expect(apm.page.getByRole('link', { name: C.equipment.add })).toBeVisible();
  await apm.page.getByTestId('equipment-table').getByRole('row').filter({ hasText: T1 }).getByRole('button', { name: /^Verify/ }).click();
  await expect(apm.page.getByRole('status').filter({ hasText: C.shared.done.verified })).toBeVisible();

  const da = await as(browser, 'da1');
  await go(da.page, `${da.d}/chc/centres`);
  await expect(da.page.getByTestId('centre-table')).toContainText(OTHER);
  await expect(da.page.getByRole('link', { name: C.centres.new })).toHaveCount(0);
  await da.page.getByTestId('centre-table').getByRole('link', { exact: true, name: CENTRE }).click();
  await da.page.getByTestId('record-tabs').getByRole('link', { name: C.record.tabs.hires }).click();
  await expect(da.page.getByRole('link', { name: C.hires.add })).toHaveCount(0);
  await expect(da.page.getByRole('button', { name: /^Verify/ })).toHaveCount(0);
  expect((await da.page.goto(`${da.d}/chc/centres/new`))?.status()).toBe(403);

  // Users of one pilot opening the other pilot's CHC / IFC sections: access denied. (pd2 itself is not signed in here:
  // auth.spec may have turned on two-step verification for that demo user.)
  const other = users().pd2!.districtCode!;
  expect((await dpm.page.goto(`/d/${other}/chc`))?.status()).toBe(403);
  expect((await apm.page.goto(`/d/${other}/ifc/clusters`))?.status()).toBe(403);
  expect((await da.page.goto(`/d/${other}/chc/centres`))?.status()).toBe(403);
  await expect(da.page.getByRole('heading', { name: en.common.accessDeniedTitle })).toBeVisible();
});

test('DPM keeps a cluster\'s plan, achievements and LSC; the PD verifies; APM records in own mandal', async ({ browser }) => {
  const mandal = users().apm1!.scopeName!;
  const dpm = await as(browser, 'dpm1');
  await go(dpm.page, `${dpm.d}/ifc/clusters/new`);
  await byLabel(dpm.page, I.cluster.fields.code).fill(CODE);
  await bi(dpm.page, I.cluster.fields.name, 'English').fill(CLUSTER);
  await byLabel(dpm.page, I.cluster.fields.mandal).selectOption({ label: mandal });
  await byLabel(dpm.page, I.cluster.fields.target).fill('300');
  await byLabel(dpm.page, I.cluster.fields.covered).fill('120');
  await save(dpm.page); // covered count without date and source: refused inline
  await expect(dpm.page.getByText(C.validation.coveredDate)).toBeVisible();
  await byLabel(dpm.page, I.cluster.fields.coveredAsOf).fill(daysAgo(3));
  await byLabel(dpm.page, I.cluster.fields.coveredSource).fill('E2E cluster register');
  await save(dpm.page);
  await expect(savedNotice(dpm.page)).toBeVisible();
  await expect(dpm.page.getByRole('heading', { level: 1, name: CLUSTER })).toBeVisible();
  await expect(dpm.page.getByTestId('fpo-link')).toHaveText(C.shared.notLinked);
  const clusterUrl = new URL(dpm.page.url()).pathname;

  // An area: a village of the primary mandal (villages load for the chosen mandal).
  const area = dpm.page.getByTestId('area-form');
  await area.getByLabel(I.areas.mandal, { exact: true }).selectOption({ label: mandal });
  const village = area.getByLabel(I.areas.village, { exact: true });
  await expect(village.locator('option').nth(1)).toBeAttached();
  const villageName = (await village.locator('option').nth(1).textContent())!;
  await village.selectOption({ index: 1 });
  await area.getByRole('button', { name: I.areas.add }).click();
  await expect(dpm.page.getByTestId('area-list')).toContainText(villageName);

  // Plan line for this month, then achievements.
  await go(dpm.page, `${clusterUrl}/plan/new`);
  await bi(dpm.page, I.plan.fields.activity, 'English').fill('E2E kitchen gardens');
  await byLabel(dpm.page, I.plan.fields.funding).fill('E2E fund line');
  await byLabel(dpm.page, I.plan.fields.month).fill(today().slice(0, 7));
  await byLabel(dpm.page, I.plan.fields.target).fill('40');
  await save(dpm.page);
  await expect(dpm.page.getByTestId('plan-grid')).toContainText('E2E kitchen gardens');
  await dpm.page.getByTestId('plan-lines').getByRole('link', { name: /^Record achievement/ }).click();
  await byLabel(dpm.page, I.achievements.fields.date).fill(today());
  await byLabel(dpm.page, I.achievements.fields.value).fill('30');
  await byLabel(dpm.page, I.achievements.fields.source).fill('E2E CRP monthly report');
  await save(dpm.page);
  await expect(dpm.page.getByTestId('achievement-table')).toContainText('E2E CRP monthly report');

  // APM records an achievement in their mandal's cluster; the PD verifies the DPM's entry.
  const apm = await as(browser, 'apm1');
  await go(apm.page, `${apm.d}/ifc/clusters`);
  await apm.page.getByTestId('cluster-table').getByRole('link', { exact: true, name: CLUSTER }).click();
  await apm.page.waitForURL(/\/ifc\/clusters\/[0-9a-f-]{36}$/);
  await go(apm.page, `${new URL(apm.page.url()).pathname}/achievements/new`);
  await byLabel(apm.page, I.achievements.fields.line).selectOption({ index: 1 });
  await byLabel(apm.page, I.achievements.fields.date).fill(today());
  await byLabel(apm.page, I.achievements.fields.value).fill('5');
  await byLabel(apm.page, I.achievements.fields.source).fill('E2E APM visit');
  await save(apm.page);
  await expect(apm.page.getByTestId('achievement-table')).toContainText('E2E APM visit');
  expect((await apm.page.goto(`${apm.d}/ifc/clusters/new`))?.status()).toBe(403);

  const pd = await as(browser, 'pd1');
  await go(pd.page, `${clusterUrl}/achievements`);
  await pd.page.getByTestId('achievement-table').getByRole('row').filter({ hasText: 'E2E CRP monthly report' }).getByRole('button', { name: /^Verify/ }).click();
  await expect(pd.page.getByRole('status').filter({ hasText: C.shared.done.verified })).toBeVisible();
  await go(pd.page, `${pd.d}/ifc`);
  // Plan vs achievement is a collection of cluster cards now (owner request: no long tables).
  const row = pd.page.getByTestId('ifc-progress').getByTestId('progress-card').filter({ hasText: CLUSTER });
  await expect(row).toContainText('88%'); // (30 + 5) / 40
  await expect(row).toContainText('75%'); // verified only: 30 / 40

  // LSC: set up with status and services, then a service-log entry.
  await go(dpm.page, `${clusterUrl}/lsc`);
  await dpm.page.getByRole('link', { name: I.lsc.setup }).click();
  await bi(dpm.page, I.lsc.fields.name, 'English').fill('E2E LSC');
  await byLabel(dpm.page, I.lsc.fields.status).selectOption('premises_identified');
  await dpm.page.getByRole('checkbox', { name: I.vocab.service.advisory }).check();
  await dpm.page.getByRole('checkbox', { name: I.vocab.service.inputs }).check();
  await save(dpm.page);
  await expect(dpm.page.getByTestId('lsc-status')).toHaveText(I.vocab.lscStatus.premises_identified);
  await dpm.page.getByRole('link', { name: I.lsc.log.add }).click();
  await byLabel(dpm.page, I.lsc.log.date).fill(today());
  await byLabel(dpm.page, I.lsc.log.households).fill('25');
  await save(dpm.page);
  await expect(dpm.page.getByTestId('lsc-log')).toContainText('25');
  await go(dpm.page, `${dpm.d}/ifc`);
  await expect(dpm.page.getByTestId('kpi-lsc')).toContainText(I.overview.lscOperational);
});

test('DPM links an FPO of the Institution Registry to a centre and a cluster; the APM of that mandal opens it', async ({ browser }) => {
  const mandal = users().apm1!.scopeName!;
  const N = en.institutions;
  const fpoName = `E2E FPO ${stamp}`;
  const dpm = await as(browser, 'dpm1');
  // The FPO record (type and its rules come from configuration; labelled E2E, disposable e2e database).
  await go(dpm.page, `${dpm.d}/institutions/new`);
  await dpm.page.getByTestId('type-choice').getByRole('link', { name: /^\S+ Farmer Producer Organisation/ }).click();
  await dpm.page.getByLabel(N.form.nameEn, { exact: true }).fill(fpoName);
  await dpm.page.getByLabel(N.form.code, { exact: true }).fill(`E2E-FPO-${stamp}`);
  await dpm.page.getByRole('combobox', { name: new RegExp(`^${N.form.mandal}`) }).selectOption({ label: mandal });
  await dpm.page.getByRole('button', { name: /^Save / }).click();
  await expect(dpm.page.getByRole('heading', { level: 1, name: fpoName })).toBeVisible();

  // The centre: pick the FPO with the search box; the kind follows its type.
  await go(dpm.page, `${dpm.d}/chc/centres?q=${encodeURIComponent(CENTRE)}`);
  const centreUrl = (await dpm.page.getByTestId('centre-table').getByRole('link', { exact: true, name: CENTRE }).getAttribute('href'))!;
  await go(dpm.page, `${centreUrl}/edit`);
  const pick = async (page: Page, field: string) => {
    await page.getByLabel(C.shared.link.search, { exact: true }).fill(fpoName);
    const select = byLabel(page, field);
    await expect(select.locator('option', { hasText: fpoName })).toHaveCount(1);
    await select.selectOption({ label: (await select.locator('option', { hasText: fpoName }).textContent())! });
  };
  await pick(dpm.page, C.centre.fields.managedByInstitution);
  await audit(dpm.page, 'centre edit with the institution picker');
  await save(dpm.page);
  await expect(savedNotice(dpm.page)).toBeVisible();
  const managed = dpm.page.getByTestId('managed-by-link');
  await expect(managed).toContainText(fpoName);
  await expect(managed.getByRole('link')).toHaveAttribute('href', /\/institutions\/[0-9a-f-]{36}$/);
  await expect(dpm.page.getByTestId('centre-details')).toContainText(C.vocab.managedBy.fpo);
  await audit(dpm.page, 'centre with a linked FPO');

  // The cluster: the same picker for its FPO.
  await go(dpm.page, `${dpm.d}/ifc/clusters?q=${encodeURIComponent(CODE)}`);
  const clusterUrl = (await dpm.page.getByTestId('cluster-table').getByRole('link', { exact: true, name: CLUSTER }).getAttribute('href'))!;
  await go(dpm.page, `${clusterUrl}/edit`);
  await pick(dpm.page, I.cluster.fields.fpo);
  await save(dpm.page);
  await expect(savedNotice(dpm.page)).toBeVisible();
  await expect(dpm.page.getByTestId('fpo-link')).toContainText(fpoName);
  await go(dpm.page, `${dpm.d}/ifc/clusters?q=${encodeURIComponent(CODE)}`);
  await expect(dpm.page.getByTestId('cluster-table')).toContainText(fpoName);

  // The APM of that mandal sees the link and opens the FPO's record.
  const apm = await as(browser, 'apm1');
  await go(apm.page, centreUrl);
  await apm.page.getByTestId('managed-by-link').getByRole('link', { name: new RegExp(fpoName) }).click();
  await expect(apm.page.getByRole('heading', { level: 1, name: fpoName })).toBeVisible();
});

const SCREENS = (centre: string, cluster: string) => [
  ['01-chc-overview', '/chc'], ['02-chc-centres', '/chc/centres'], ['03-chc-centre-new', '/chc/centres/new'],
  ['04-chc-centre', centre], ['05-chc-centre-edit', `${centre}/edit`], ['06-chc-equipment', `${centre}/equipment`],
  ['07-chc-equipment-new', `${centre}/equipment/new`], ['08-chc-rates', `${centre}/rates`], ['09-chc-rate-new', `${centre}/rates/new`],
  ['10-chc-hires', `${centre}/hires`], ['11-chc-hire-new', `${centre}/hires/new`], ['12-chc-maintenance', `${centre}/maintenance`],
  ['13-chc-maintenance-new', `${centre}/maintenance/new`], ['14-chc-history', `${centre}/history`],
  ['15-ifc-overview', '/ifc'], ['16-ifc-clusters', '/ifc/clusters'], ['17-ifc-cluster-new', '/ifc/clusters/new'],
  ['18-ifc-cluster', cluster], ['19-ifc-cluster-edit', `${cluster}/edit`], ['20-ifc-plan', `${cluster}/plan`],
  ['21-ifc-plan-new', `${cluster}/plan/new`], ['22-ifc-achievements', `${cluster}/achievements`],
  ['23-ifc-achievement-new', `${cluster}/achievements/new`], ['24-ifc-lsc', `${cluster}/lsc`], ['25-ifc-lsc-setup', `${cluster}/lsc/setup`],
  ['26-ifc-lsc-service-new', `${cluster}/lsc/new`], ['27-ifc-history', `${cluster}/history`],
] as const;

for (const [viewport, size] of [['desktop', { width: 1366, height: 900 }], ['phone', { width: 390, height: 844 }]] as const) {
  for (const locale of ['en', 'te'] as const) {
    test(`axe and screenshots: every CHC and IFC screen (${viewport}, ${locale})`, async ({ browser }) => {
      test.setTimeout(1_200_000); // first visits compile each route in `next dev`
      mkdirSync(SHOTS, { recursive: true });
      const dpm = await as(browser, 'dpm1');
      await dpm.page.setViewportSize(size);
      await dpm.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
      const T = locale === 'te' ? te : en;
      await go(dpm.page, `${dpm.d}/chc/centres?q=${encodeURIComponent(CENTRE)}`);
      const centre = (await dpm.page.getByTestId('centre-table').getByRole('link').first().getAttribute('href'))!.replace(dpm.d, '');
      await go(dpm.page, `${dpm.d}/ifc/clusters?q=${encodeURIComponent(CODE)}`);
      const cluster = (await dpm.page.getByTestId('cluster-table').getByRole('link').first().getAttribute('href'))!.replace(dpm.d, '');
      for (const [name, path] of SCREENS(centre, cluster)) {
        await go(dpm.page, `${dpm.d}${path}`);
        await expect(dpm.page.locator('html')).toHaveAttribute('lang', locale);
        await expect(dpm.page.getByRole('navigation', { name: path.startsWith('/ifc') ? T.ifc.tabsLabel : T.chc.tabsLabel })).toBeVisible();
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
