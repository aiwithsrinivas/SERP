import { ORIGIN } from './port';
import { mkdirSync } from 'node:fs';
import { resolve } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect as baseExpect, devices, test, type Browser, type BrowserContext, type Page } from '@playwright/test';
import { en, signIn, users } from './helpers';

/**
 * Field app slice 1 (MOBILE_ARCHITECTURE §1 step A, §3, §6; ADR-09) end to end on the local stand-in (ADR-22), `next dev`:
 * the DPM sets up a project with a unit in the APM's mandal; the APM opens the field app on a phone (manifest, service worker
 * with scope /f/), goes offline (context.setOffline), records an update and two stage moves, sees them waiting, opens the Sent
 * page from the phone's cache, goes online and sees them sent once: a forced replay of a sent item creates no duplicate
 * ("already received"), and the second stage move is refused by the server and kept as "needs attention" with its message.
 * The sign-out guard warns about unsent items. The DPM's Sync monitor lists the phone. axe on every screen; screenshots of
 * the phone screens (phone x en/te) and the monitor (desktop x en/te). Test rows are labelled E2E in the disposable database.
 */
test.describe.configure({ mode: 'serial' });
const expect = baseExpect.configure({ timeout: 60_000 });
test.setTimeout(900_000);

const F = en.fieldApp;
const P = en.projects;
const W = en.website;
const stamp = Date.now();
const PROJECT = `E2E field project ${stamp}`;
const SITE = `E2E field site ${stamp}`;
const NOTE = `E2E offline note ${stamp}`;
const SHOTS = process.env.E2E_SHOTS_DIR ?? resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'field-app');
const today = () => new Date(Date.now() + 5.5 * 3_600_000).toISOString().slice(0, 10);
const fill = (template: string, values: Record<string, string | number>) =>
  Object.entries(values).reduce((s, [k, v]) => s.replace(`{${k}}`, String(v)), template);
const byLabel = (page: Page, label: string) => page.getByLabel(label, { exact: true });
const bi = (page: Page, label: string, lang: 'English' | 'Telugu') =>
  page.getByLabel(`${label} (${lang === 'English' ? W.form.english : W.form.telugu})`, { exact: true });
const go = async (page: Page, path: string) => page.goto(path).catch(() => page.goto(path));

async function audit(page: Page, label: string) {
  const result = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const bad = result.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical');
  expect(bad.map((v) => `${label}: ${v.id} (${v.impact}) ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)).toEqual([]);
}

async function phone(browser: Browser, key: string): Promise<{ ctx: BrowserContext; page: Page; d: string }> {
  const ctx = await browser.newContext({ ...devices['Pixel 5'], locale: 'en-IN', timezoneId: 'Asia/Kolkata' });
  const page = await ctx.newPage();
  const u = await signIn(page, key);
  return { ctx, page, d: u.districtCode! };
}

async function desktop(browser: Browser, key: string): Promise<{ page: Page; d: string }> {
  const page = await (await browser.newContext({ viewport: { width: 1366, height: 900 } })).newPage();
  const u = await signIn(page, key);
  return { page, d: u.districtCode! };
}

async function telugu(ctx: BrowserContext) {
  await ctx.addCookies([{ name: 'NEXT_LOCALE', value: 'te', url: ORIGIN }]);
}
async function english(ctx: BrowserContext) {
  await ctx.addCookies([{ name: 'NEXT_LOCALE', value: 'en', url: ORIGIN }]);
}

let district = '';

test('DPM sets up a project with a unit in the APM\'s mandal', async ({ browser }) => {
  const mandal = users().apm1!.scopeName!;
  const dpm = await desktop(browser, 'dpm1');
  district = dpm.d;
  await go(dpm.page, `/d/${dpm.d}/projects/new`);
  await dpm.page.getByRole('link', { name: fill(P.new.useLabel, { name: 'Facility or asset project' }) }).click();
  await bi(dpm.page, P.fields.name, 'English').fill(PROJECT);
  await byLabel(dpm.page, P.fields.startDate).fill(today());
  await byLabel(dpm.page, 'Capacity (MT per day)').fill('5');
  await dpm.page.getByRole('button', { exact: true, name: P.shared.save }).click();
  await expect(dpm.page.getByRole('heading', { level: 1, name: PROJECT })).toBeVisible();
  const projectUrl = new URL(dpm.page.url()).pathname;
  await go(dpm.page, `${projectUrl}/units/new`);
  await byLabel(dpm.page, P.fields.unitKind).selectOption('facility');
  await byLabel(dpm.page, P.fields.label).fill(SITE);
  await byLabel(dpm.page, P.fields.mandal).selectOption({ label: mandal });
  await expect(dpm.page.getByText(en.chc.shared.place.loading)).toHaveCount(0);
  await dpm.page.getByRole('button', { exact: true, name: P.shared.save }).click();
  await expect(dpm.page.getByTestId('unit-title')).toContainText(SITE);
  // The portal shows "Open the field app" and the Sync monitor to holders of the permissions.
  const nav = dpm.page.getByRole('navigation', { name: en.nav.primary });
  await expect(nav.getByRole('link', { exact: true, name: en.nav.items.fieldApp })).toBeVisible();
  await expect(nav.getByRole('link', { exact: true, name: en.nav.items.fieldSync })).toBeVisible();
});

test('manifest and service worker are served for the field app only', async ({ request }) => {
  const m = await request.get('/f/manifest.webmanifest');
  expect(m.ok()).toBe(true);
  expect(m.headers()['content-type']).toContain('application/manifest+json');
  const body = await m.json() as { display: string; scope: string; start_url: string; icons: { src: string; sizes: string }[] };
  expect(body).toMatchObject({ display: 'standalone', scope: '/f/', start_url: '/f/' });
  expect(body.icons.map((i) => i.sizes)).toEqual(expect.arrayContaining(['192x192', '512x512']));
  for (const icon of body.icons) expect((await request.get(icon.src)).ok(), icon.src).toBe(true);
  const sw = await request.get('/sw.js');
  expect(sw.ok()).toBe(true);
  expect(sw.headers()['cache-control']).toContain('no-cache');
  expect(sw.headers()['content-security-policy']).toContain("default-src 'self'");
  expect(await sw.text()).toContain("startsWith('/f/api/')");
  // The sync route refuses a request without a session, as JSON.
  const anon = await request.post('/f/api/sync', { data: { district: 'x' }, headers: { Origin: ORIGIN } });
  expect([400, 401, 403]).toContain(anon.status());
});

test('APM records updates offline; they are sent once when signal returns; a refused one needs attention', async ({ browser }) => {
  const apm = await phone(browser, 'apm1');
  const { page, ctx } = apm;
  const base = `/f/${apm.d}`;
  await go(page, base);
  await expect(page.getByRole('heading', { level: 1, name: fill(F.home.greeting, { name: users().apm1!.name }) })).toBeVisible();
  await expect(page.locator('link[rel="manifest"]')).toHaveAttribute('href', '/f/manifest.webmanifest');
  // The service worker registers with scope /f/ and takes control.
  await expect.poll(() => page.evaluate(async () => (await navigator.serviceWorker.getRegistration('/f/'))?.active?.state ?? null)).toBe('activated');
  await page.reload();
  await expect.poll(() => page.evaluate(() => navigator.serviceWorker.controller?.scriptURL ?? null)).toContain('/sw.js');
  await expect(page.getByTestId('fa-status')).toContainText(/Synced \d{2}:\d{2}/);
  await audit(page, 'field home');
  mkdirSync(SHOTS, { recursive: true });
  await page.screenshot({ path: resolve(SHOTS, 'phone-en-01-today.png'), fullPage: true });

  // Visit the pages online once (the worker keeps them), then lose signal.
  for (const p of ['/sync', '/settings', '/update']) await go(page, `${base}${p}`);
  await expect(page.getByTestId('fa-update-form')).toBeVisible();
  await expect.poll(() => page.evaluate(async () => {
    const c = await caches.open('fa-pages');
    return (await c.keys()).length;
  })).toBeGreaterThanOrEqual(3);
  await ctx.setOffline(true);

  // 1. A progress update for the unit.
  await page.getByLabel(F.update.search).fill(SITE);
  await page.getByTestId('fa-subject').filter({ hasText: SITE }).click();
  await page.getByTestId('fa-kind-progress_update').click();
  await page.getByRole('button', { name: F.update.save }).click();
  await expect(page.getByText(F.update.noteRequired)).toBeVisible(); // clear error, nothing saved
  await page.getByLabel(F.update.note, { exact: true }).fill(NOTE);
  await page.getByRole('button', { name: F.update.save }).click();
  await expect(page.getByTestId('fa-saved')).toHaveAttribute('data-result', 'queued');
  await expect(page.getByTestId('fa-saved')).toContainText(F.update.savedQueued);
  await expect(page.getByTestId('fa-status')).toContainText(fill(F.status.offlineWaiting, { n: 1 }));
  // 2 and 3. Two moves of the unit to its next stage: the server will take the first (waiting for review) and refuse
  // the second (one pending stage change per unit).
  for (let k = 0; k < 2; k += 1) {
    await page.getByRole('button', { name: F.update.another }).click();
    await page.getByLabel(F.update.search).fill(SITE);
    await page.getByTestId('fa-subject').filter({ hasText: SITE }).click();
    await page.getByTestId('fa-kind-status_change').click();
    await page.getByRole('button', { name: F.update.save }).click();
    await expect(page.getByTestId('fa-saved')).toHaveAttribute('data-result', 'queued');
  }
  await expect(page.getByTestId('fa-status')).toContainText(fill(F.status.offlineWaiting, { n: 3 }));
  await page.screenshot({ path: resolve(SHOTS, 'phone-en-02-update-saved-offline.png'), fullPage: true });

  // A page opens without signal from the phone's cache (the service worker answers; no network).
  // Note: `next dev` does not hydrate a page loaded offline (its client waits for the dev server's HMR socket), so the
  // outbox lists are checked online below; a production build hydrates from the cached files (not verified here).
  const cached = await ctx.newPage();
  await cached.goto(`${base}/sync`);
  await expect(cached.getByRole('heading', { level: 1, name: F.sent.title })).toBeVisible();
  await cached.screenshot({ path: resolve(SHOTS, 'phone-en-03-sent-offline-from-cache.png'), fullPage: true });
  await cached.close();

  // Signal returns: the open page replays the outbox by itself (online event), in the order saved.
  await ctx.setOffline(false);
  await expect(page.getByTestId('fa-status')).toContainText(fill(F.status.attention, { n: 1 }));
  await go(page, `${base}/sync`);
  await expect(page.getByTestId('fa-group-sent')).toContainText(fill(F.sent.sentGroup, { n: 2 }));
  await expect(page.getByTestId('fa-group-attention')).toContainText(fill(F.sent.attention, { n: 1 }));
  await expect(page.getByTestId('fa-server-message')).toContainText(/pending|waiting|already/i);
  await expect(page.getByTestId('fa-status')).toContainText(fill(F.status.attention, { n: 1 }));
  await expect(page.getByTestId('fa-last-sync')).toContainText(/\d{2}:\d{2}/);
  await audit(page, 'field sent');
  await page.screenshot({ path: resolve(SHOTS, 'phone-en-04-sent-online.png'), fullPage: true });

  // Forced replay of the sent progress update (as if the answer had been lost): the server returns the existing event.
  const replayed = await page.evaluate(async (note) => {
    const db = await new Promise<IDBDatabase>((ok, ko) => { const r = indexedDB.open('serp-fieldapp'); r.onsuccess = () => ok(r.result); r.onerror = () => ko(r.error); });
    const all = await new Promise<Record<string, unknown>[]>((ok) => { const r = db.transaction('outbox').objectStore('outbox').getAll(); r.onsuccess = () => ok(r.result as Record<string, unknown>[]); });
    const item = all.find((i) => (i.payload as { note?: string }).note === note)!;
    await new Promise<void>((ok) => { const t = db.transaction('outbox', 'readwrite'); t.objectStore('outbox').put({ ...item, status: 'queued' }); t.oncomplete = () => ok(); });
    db.close();
    return item.clientUuid as string;
  }, NOTE);
  await page.reload();
  await page.getByTestId('fa-sync-now').click();
  const again = page.locator(`[data-client-uuid="${replayed}"]`);
  await expect(again).toHaveAttribute('data-status', 'sent');
  await expect(again).toContainText(F.sent.duplicate);

  // The sign-out guard: with an item not accepted, signing out first warns; keep it.
  await go(page, `${base}/settings`);
  await expect(page.getByTestId('fa-device-id')).toContainText(/Phone id: [0-9a-f]{8}/);
  await page.getByTestId('fa-signout-start').click();
  await expect(page.getByTestId('fa-signout-warning')).toContainText(fill(F.me.signOutUnsent, { n: 1 }));
  await page.getByRole('button', { name: F.me.signOutCancel }).click();
  await audit(page, 'field me');
  await page.screenshot({ path: resolve(SHOTS, 'phone-en-05-me.png'), fullPage: true });

  // Telugu screens.
  await telugu(ctx);
  for (const [name, p] of [['01-today', ''], ['02-update', '/update'], ['03-sent', '/sync'], ['04-me', '/settings']] as const) {
    await go(page, `${base}${p}`);
    await expect(page.locator('html')).toHaveAttribute('lang', 'te');
    await audit(page, `field te ${name}`);
    await page.screenshot({ path: resolve(SHOTS, `phone-te-${name}.png`), fullPage: true });
  }
  await english(ctx);

  // Discard the refused item, then sign out: caches and outbox are cleared.
  await go(page, `${base}/sync`);
  await page.getByRole('button', { name: F.sent.discard }).click();
  await page.getByRole('button', { name: F.sent.discardYes }).click();
  await expect(page.getByTestId('fa-group-attention')).toHaveCount(0);
  await go(page, `${base}/settings`);
  await page.getByTestId('fa-signout-start').click();
  await page.waitForURL(/\/login/);
  expect(await page.evaluate(async () => (await caches.keys()).filter((k) => k.startsWith('fa-')))).toEqual([]);
  await ctx.close();
});

test('the APM\'s update reached the project once; the DPM\'s Sync monitor lists the phone', async ({ browser }) => {
  const dpm = await desktop(browser, 'dpm1');
  await go(dpm.page, `/d/${dpm.d}/projects/review`);
  await expect(dpm.page.getByText(NOTE)).toHaveCount(1);
  await go(dpm.page, `/d/${dpm.d}/field-sync`);
  await expect(dpm.page.getByRole('heading', { level: 1, name: F.monitor.title })).toBeVisible();
  await expect(dpm.page.getByTestId('sync-threshold')).toContainText(fill(F.monitor.threshold, { value: fill(F.monitor.hours, { n: 24 }) }));
  const card = dpm.page.getByTestId('sync-device').filter({ hasText: users().apm1!.name });
  await expect(card.first()).toBeVisible();
  await expect(card.first()).toHaveAttribute('data-state', /ok|attention/);
  await audit(dpm.page, 'sync monitor');
  mkdirSync(SHOTS, { recursive: true });
  await dpm.page.screenshot({ path: resolve(SHOTS, 'monitor-desktop-en.png'), fullPage: true });
  await telugu(dpm.page.context());
  await go(dpm.page, `/d/${dpm.d}/field-sync`);
  await expect(dpm.page.locator('html')).toHaveAttribute('lang', 'te');
  await audit(dpm.page, 'sync monitor te');
  await dpm.page.screenshot({ path: resolve(SHOTS, 'monitor-desktop-te.png'), fullPage: true });
});

test('roles without the field app or the monitor are refused', async ({ browser }) => {
  const apm = await desktop(browser, 'apm1');
  // The APM has the monitor (own mandal) ...
  await go(apm.page, `/d/${apm.d}/field-sync`);
  await expect(apm.page.getByRole('heading', { level: 1, name: F.monitor.title })).toBeVisible();
  // ... but not another district's field app.
  const other = (await apm.page.request.get(`/f/${district === apm.d ? 'no-such-district' : district}`)).status();
  expect(other).toBe(403);
});

// ---------------------------------------------------------------------------------------------
// Wave 3 wiring (OPEN_DECISIONS #244, #246, #273): visits, reports and Mark done from the phone, offline, replayed once
// ---------------------------------------------------------------------------------------------
const TASK = `E2E phone task ${stamp}`;
const VISIT_NOTE = `E2E phone visit ${stamp}`;
const dayIST = (n: number) => new Date(Date.now() + 5.5 * 3_600_000 + n * 86_400_000).toISOString().slice(0, 10);

test('location is allowed on the field app only (Permissions-Policy)', async ({ request }) => {
  const portal = await request.get('/login');
  expect(portal.headers()['permissions-policy']).toContain('geolocation=()');
  const fieldApp = await request.get('/f/offline');
  expect(fieldApp.headers()['permissions-policy']).toContain('geolocation=(self)');
  expect(fieldApp.headers()['permissions-policy']).toContain('camera=()');
});

test('DPM gives the CRP a task; the CRP records a visit, sends a report and marks the task done offline; all go once', async ({ browser }) => {
  const crpUser = users().crp1!;
  // A task for the CRP (manual: closed by Mark done).
  const dpm = await desktop(browser, 'dpm1');
  await go(dpm.page, `/d/${dpm.d}/tasks/new`);
  await dpm.page.waitForLoadState('networkidle');
  await bi(dpm.page, en.tasks.fields.title, 'English').fill(TASK);
  await byLabel(dpm.page, en.tasks.fields.due).fill(dayIST(2));
  await byLabel(dpm.page, en.tasks.fields.mandal).selectOption({ label: crpUser.scopeName! });
  await byLabel(dpm.page, en.tasks.fields.owner).selectOption({ label: `${crpUser.name} · ${crpUser.roleName}` });
  await dpm.page.getByRole('button', { exact: true, name: en.tasks.form.save }).click();
  await expect(dpm.page.getByRole('heading', { level: 1, name: TASK })).toBeVisible();
  const taskPath = new URL(dpm.page.url()).pathname;

  // The CRP's phone, with location permission granted by the "user" (the app still asks only after the consent tick).
  const ctx = await browser.newContext({ ...devices['Pixel 5'], locale: 'en-IN', timezoneId: 'Asia/Kolkata', permissions: ['geolocation'],
    geolocation: { latitude: 18.106712, longitude: 83.395541, accuracy: 25 } });
  const page = await ctx.newPage();
  const u = await signIn(page, 'crp1');
  const base = `/f/${u.districtCode}`;
  await go(page, base);
  await expect.poll(() => page.evaluate(async () => (await navigator.serviceWorker.getRegistration('/f/'))?.active?.state ?? null)).toBe('activated');
  const card = page.getByTestId('fa-task').filter({ hasText: TASK });
  await expect(card).toBeVisible();
  await expect(card.getByTestId('fa-task-done')).toBeVisible();
  await expect(page.getByTestId('fa-quick-visit')).toBeVisible();
  await expect(page.getByTestId('fa-quick-report')).toBeVisible();
  await audit(page, 'field today with tasks');
  mkdirSync(SHOTS, { recursive: true });
  await page.screenshot({ path: resolve(SHOTS, 'phone-en-06-today-tasks.png'), fullPage: true });

  // Open the visit and report screens while there is signal (in `next dev` a page opened offline does not hydrate).
  const visitPage = await ctx.newPage();
  await go(visitPage, `${base}/visit`);
  await expect(visitPage.getByTestId('fa-visit-form')).toBeVisible();
  await audit(visitPage, 'field visit');
  const reportPage = await ctx.newPage();
  await go(reportPage, `${base}/report`);
  await expect(reportPage.getByTestId('fa-report-form')).toBeVisible();
  await audit(reportPage, 'field report');
  await visitPage.waitForLoadState('networkidle');
  await reportPage.waitForLoadState('networkidle');
  await ctx.setOffline(true);

  // 1. Record a visit: a place (no particular group), why, a note, the location after the consent tick.
  const v = visitPage;
  if (await v.getByTestId('fa-visit-no-subject').count()) await v.getByTestId('fa-visit-no-subject').click();
  await v.getByTestId('fa-visit-save').click();
  await expect(v.getByText(F.visit.pickSubject)).toBeVisible(); // clear errors, nothing saved
  await v.getByTestId('fa-visit-place').first().click();
  await v.getByTestId('fa-purpose-monitoring').click();
  await v.getByLabel(F.visit.notes, { exact: true }).fill(VISIT_NOTE);
  await v.getByTestId('fa-visit-consent').check();
  await expect(v.getByTestId('fa-visit-geo')).toHaveAttribute('data-state', 'ok');
  await v.screenshot({ path: resolve(SHOTS, 'phone-en-07-visit.png'), fullPage: true });
  await v.getByTestId('fa-visit-save').click();
  await expect(v.getByTestId('fa-saved')).toHaveAttribute('data-result', 'queued');

  // 2. Send a report: the sample form, this month, a place; the questions one step at a time.
  const r = reportPage;
  await r.getByTestId('fa-report-pick-form').filter({ hasText: 'Field visit note (sample)' }).click();
  await r.getByTestId('fa-report-place').first().click();
  await r.getByTestId('fa-report-start').click();
  await expect(r.getByTestId('fa-report-questions')).toBeVisible();
  await r.getByTestId('q-meeting_held').getByLabel(en.forms.no, { exact: true }).check();
  await r.getByRole('button', { name: en.forms.next }).click();
  await r.getByTestId('q-topics').getByLabel('Savings and credit', { exact: true }).check();
  await r.getByTestId('q-overall').getByLabel('Going well', { exact: true }).check();
  await r.getByTestId('q-follow_up_needed').getByLabel(en.forms.no, { exact: true }).check();
  await r.getByRole('button', { name: en.forms.next }).click();
  await expect(r.getByRole('heading', { name: en.forms.check })).toBeVisible();
  await r.screenshot({ path: resolve(SHOTS, 'phone-en-08-report-check.png'), fullPage: true });
  await r.getByTestId('fa-report-send').click();
  await expect(r.getByTestId('fa-saved')).toHaveAttribute('data-result', 'queued');

  // 3. Mark the task done on Today.
  await card.getByTestId('fa-task-done').click();
  await expect(card.getByTestId('fa-task-state')).toHaveText(F.home.markedWaiting);
  await expect(page.getByTestId('fa-status')).toContainText(fill(F.status.offlineWaiting, { n: 3 }));
  await visitPage.close();
  await reportPage.close();

  // Signal returns: the three go, in order, once.
  await ctx.setOffline(false);
  await go(page, `${base}/sync`);
  await page.getByTestId('fa-sync-now').click();
  await expect(page.getByTestId('fa-group-sent')).toContainText(fill(F.sent.sentGroup, { n: 3 }));
  await expect(page.getByTestId('fa-group-attention')).toHaveCount(0);
  await audit(page, 'field sent wave3');

  // Forced replay of all three (as if every answer had been lost): the server returns what it already has.
  const uuids = await page.evaluate(async () => {
    const db = await new Promise<IDBDatabase>((ok, ko) => { const q = indexedDB.open('serp-fieldapp'); q.onsuccess = () => ok(q.result); q.onerror = () => ko(q.error); });
    const all = await new Promise<Record<string, unknown>[]>((ok) => { const q = db.transaction('outbox').objectStore('outbox').getAll(); q.onsuccess = () => ok(q.result as Record<string, unknown>[]); });
    const mine = all.filter((i) => ['field_visit', 'field_report', 'task_done'].includes(i.kind as string));
    await new Promise<void>((ok) => { const t = db.transaction('outbox', 'readwrite'); for (const i of mine) t.objectStore('outbox').put({ ...i, status: 'queued' }); t.oncomplete = () => ok(); });
    db.close();
    return mine.map((i) => i.clientUuid as string);
  });
  expect(uuids).toHaveLength(3);
  await page.reload();
  await page.getByTestId('fa-sync-now').click();
  for (const id of uuids) {
    const item = page.locator(`[data-client-uuid="${id}"]`);
    await expect(item).toHaveAttribute('data-status', 'sent');
    await expect(item).toContainText(F.sent.duplicate);
  }
  await go(page, base);
  await expect(page.getByTestId('fa-task').filter({ hasText: TASK })).toHaveCount(0); // done: no longer an open task
  await ctx.close();

  // The office sees each once: the visit, the report in the review queue, the task done.
  const apm = await desktop(browser, 'apm1');
  await go(apm.page, `/d/${apm.d}/field/visits`);
  await expect(apm.page.getByText(VISIT_NOTE)).toHaveCount(1);
  await go(dpm.page, taskPath);
  await expect(dpm.page.getByTestId('task-status')).toHaveText(en.tasks.vocab.status.done);
});
