import { ORIGIN } from './port';
import { mkdirSync } from 'node:fs';
import { deflateSync } from 'node:zlib';
import { isAbsolute, join, resolve } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect as baseExpect, test, type Browser, type Page } from '@playwright/test';
import te from '../../../packages/i18n/messages/te.json' with { type: 'json' };
import { en, signIn, users } from './helpers';

/**
 * Field visits and reports end to end on the local stand-in (ADR-22), per role: the CRP records a visit and adds a photo
 * (stored in the local file store through the same storage rule as Supabase; metadata removed), fills in the sample form
 * (the database refuses missing answers; draft, then send), the APM returns it with a reason (never without), the CRP
 * fixes it and sends version 2, the DPM accepts it; the IFC Anchor pulls the accepted report into an IFC summary and the
 * figures are summed from it (nothing typed twice); a reporter cannot open the review queue and another district is
 * access denied. axe on every screen; screenshots (desktop + phone, te + en). Rows are labelled E2E and live only in the
 * disposable e2e database.
 */
test.describe.configure({ mode: 'serial' });
const expect = baseExpect.configure({ timeout: 60_000 });
test.setTimeout(900_000); // first visits compile each route in `next dev`; other worktrees build on the same machine

const F = en.field;
const FO = en.forms;
const stamp = Date.now();
const NOTE = `E2E visit note ${stamp}`;
const REASON = `E2E: please add the follow-up date ${stamp}`;
const SHOTS_ENV = process.env.E2E_SHOTS_DIR;
const SHOTS = SHOTS_ENV ? (isAbsolute(SHOTS_ENV) ? SHOTS_ENV : resolve(SHOTS_ENV)) : resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'field');
const urls: Record<string, string> = {};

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

const go = async (page: Page, path: string) => page.goto(path).catch(() => page.goto(path));
const status = (page: Page, text: string) => page.getByRole('status').filter({ hasText: text });
const fill = (template: string, values: Record<string, string | number>) =>
  Object.entries(values).reduce((s, [k, v]) => s.replace(`{${k}}`, String(v)), template);
const q = (page: Page, key: string) => page.getByTestId(`q-${key}`);

/** A tiny valid PNG (1x1) with an eXIf chunk, so the test also proves the metadata is removed before storing. */
function pngWithExif(): Buffer {
  const crcTable = Array.from({ length: 256 }, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
  const crc = (b: Buffer) => { let c = 0xffffffff; for (const x of b) c = crcTable[(c ^ x) & 0xff]! ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
  const chunk = (type: string, data: Buffer) => {
    const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
    const td = Buffer.concat([Buffer.from(type, 'ascii'), data]);
    const c = Buffer.alloc(4); c.writeUInt32BE(crc(td));
    return Buffer.concat([len, td, c]);
  };
  const ihdr = Buffer.from([0, 0, 0, 1, 0, 0, 0, 1, 8, 2, 0, 0, 0]);
  return Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), chunk('IHDR', ihdr),
    chunk('eXIf', Buffer.from('GPS 18.1 83.4')), chunk('IDAT', deflateSync(Buffer.from([0, 200, 120, 40]))), chunk('IEND', Buffer.alloc(0))]);
}

test('CRP records a visit with a photo and sends a report; the APM returns it; version 2 is accepted', async ({ browser }) => {
  const mandal = users().apm1!.scopeName!;
  const crp = await as(browser, 'crp1');
  const nav = crp.page.getByRole('navigation', { name: en.nav.primary });
  await go(crp.page, `${crp.d}/field`);
  await expect(crp.page.getByRole('heading', { level: 1, name: F.title })).toBeVisible();
  await expect(nav.getByRole('link', { exact: true, name: F.mineNavLabel })).toBeVisible();
  await expect(nav.getByRole('link', { exact: true, name: F.reviewNavLabel })).toHaveCount(0);
  await audit(crp.page, 'overview crp');

  // A visit: place, purpose, notes (no GPS from the portal).
  await go(crp.page, `${crp.d}/field/visits/new`);
  await crp.page.getByLabel(F.fields.mandal, { exact: true }).selectOption({ label: mandal });
  await crp.page.getByLabel(new RegExp(`^${F.fields.purpose}`)).selectOption({ label: F.purpose.monitoring });
  await crp.page.getByLabel(new RegExp(`^${F.fields.notes}`)).fill(NOTE);
  await audit(crp.page, 'visit form');
  await crp.page.getByTestId('visit-save').click();
  await expect(status(crp.page, F.done.saved)).toBeVisible();
  await expect(crp.page.getByTestId('visit-notes')).toHaveText(NOTE);
  urls.visit = new URL(crp.page.url()).pathname.replace(crp.d, '');

  // A photo: stored privately, served back through the access-checked route, metadata removed.
  await crp.page.getByLabel(F.evidence.file, { exact: true }).setInputFiles({ name: 'meeting.png', mimeType: 'image/png', buffer: pngWithExif() });
  await crp.page.getByLabel(new RegExp(`^${F.evidence.caption}`)).fill('E2E meeting photo');
  await crp.page.getByTestId('evidence-add').click();
  await expect(status(crp.page, F.done.file)).toBeVisible();
  const img = crp.page.getByTestId('evidence-list').getByRole('img', { name: fill(F.evidence.photoOf, { caption: 'E2E meeting photo' }) });
  await expect(img).toBeVisible();
  const src = (await img.getAttribute('src'))!;
  const file = await crp.page.request.get(src);
  expect(file.status()).toBe(200);
  expect(file.headers()['content-type']).toBe('image/png');
  expect((await file.body()).includes(Buffer.from('eXIf'))).toBe(false);
  await audit(crp.page, 'visit record');

  // A report from the sample form: the database refuses missing answers; draft, then send.
  await go(crp.page, `${crp.d}/field/reports/new`);
  await audit(crp.page, 'form chooser');
  await crp.page.getByRole('link', { name: fill(F.reports.useLabel, { name: 'Field visit note (sample)' }) }).click();
  await expect(crp.page.getByTestId('form-renderer')).toBeVisible();
  await crp.page.getByLabel(F.fields.mandal, { exact: true }).selectOption({ label: mandal });
  await q(crp.page, 'meeting_held').getByLabel(FO.yes, { exact: true }).check();
  await q(crp.page, 'groups_met').locator('input').fill('2');
  await q(crp.page, 'members_present').locator('input').fill('23');
  await q(crp.page, 'savings_collected').locator('input').fill('1,500');
  await audit(crp.page, 'report form');
  await crp.page.getByTestId('report-send').click();
  await expect(crp.page.getByRole('alert').filter({ hasText: F.errors.answers })).toBeVisible();
  await expect(q(crp.page, 'overall')).toContainText(FO.errors.required);
  await crp.page.getByTestId('report-draft').click();
  await expect(status(crp.page, F.done.saved)).toBeVisible();
  await expect(crp.page.getByTestId('report-status')).toHaveText(F.status.draft);
  urls.report = new URL(crp.page.url()).pathname.replace(crp.d, '');
  await crp.page.getByTestId('report-edit').click();
  await expect(q(crp.page, 'members_present').locator('input')).toHaveValue('23');
  await q(crp.page, 'topics').getByLabel('Savings and credit', { exact: true }).check();
  await q(crp.page, 'overall').getByLabel('Going well', { exact: true }).check();
  await q(crp.page, 'follow_up_needed').getByLabel(FO.no, { exact: true }).check();
  await crp.page.getByTestId('report-send').click();
  await expect(status(crp.page, F.done.sent)).toBeVisible();
  await expect(crp.page.getByTestId('report-status')).toHaveText(F.status.submitted);
  await expect(crp.page.getByTestId('a-savings_collected')).toHaveText('₹1,500');
  await expect(crp.page.getByTestId('report-edit')).toHaveCount(0);
  await expect(crp.page.getByTestId('review-panel')).toHaveCount(0); // never the author
  const queue = await crp.page.goto(`${crp.d}/field/review`);
  expect(queue?.status()).toBe(403);

  // The APM returns it: never without a reason.
  const apm = await as(browser, 'apm1');
  await go(apm.page, `${apm.d}/field/review`);
  await expect(apm.page.getByTestId('reports-review')).toContainText('Field visit note (sample)');
  await audit(apm.page, 'review queue');
  await go(apm.page, `${apm.d}${urls.report}`);
  await expect(apm.page.getByTestId('review-panel')).toBeVisible();
  await audit(apm.page, 'report review');
  await apm.page.getByTestId('review-return').click();
  await expect(apm.page.getByText(F.validation.returnNote)).toBeVisible();
  await apm.page.getByLabel(F.review.note, { exact: true }).fill(REASON);
  await apm.page.getByTestId('review-return').click();
  await expect(status(apm.page, F.done.returned)).toBeVisible();
  await expect(apm.page.getByTestId('report-status')).toHaveText(F.status.returned);

  // The CRP fixes it: the reason is on top; sending again makes version 2.
  await go(crp.page, `${crp.d}/field`);
  await expect(crp.page.getByTestId('field-todo')).toContainText(REASON);
  await go(crp.page, `${crp.d}${urls.report}`);
  await expect(crp.page.getByTestId('you-asked')).toContainText(REASON);
  await crp.page.getByTestId('report-edit').click();
  await q(crp.page, 'follow_up_needed').getByLabel(FO.yes, { exact: true }).check();
  await q(crp.page, 'follow_up_by').locator('input').fill('2026-12-15');
  await crp.page.getByTestId('report-send').click();
  await expect(status(crp.page, F.done.sent)).toBeVisible();
  await expect(crp.page.getByTestId('report-status')).toHaveText(fill(F.status.resubmitted, { v: 2 }));
  await expect(crp.page.getByTestId('report-history')).toContainText(fill(F.events.resubmitted, { v: 2 }));

  // The DPM accepts version 2.
  const dpm = await as(browser, 'dpm1');
  await go(dpm.page, `${dpm.d}${urls.report}`);
  await dpm.page.getByTestId('review-accept').click();
  await expect(status(dpm.page, F.done.accepted)).toBeVisible();
  await expect(dpm.page.getByTestId('report-status')).toHaveText(F.status.accepted);
  await expect(dpm.page.getByTestId('report-history')).toContainText(F.events.returned);
  await expect(dpm.page.getByTestId('report-history')).toContainText(REASON);
  await expect(dpm.page.getByTestId('evidence-form')).toHaveCount(0);

  // Another district is access denied (the field section of a district that is not the user's).
  const other = users().pd2!.districtCode!;
  const denied = await dpm.page.goto(`/d/${other}/field`);
  expect(denied?.status()).toBe(403);
});

test('IFC Anchor pulls the accepted CRP report into the IFC summary; figures are summed, nothing typed twice', async ({ browser }) => {
  const mandal = users().apm1!.scopeName!;
  const ifc = await as(browser, 'ifc1');
  await go(ifc.page, `${ifc.d}/field/reports/new`);
  await ifc.page.getByRole('link', { name: fill(F.reports.useLabel, { name: 'IFC cluster monthly summary (sample)' }) }).click();
  await ifc.page.getByLabel(F.fields.mandal, { exact: true }).selectOption({ label: mandal });
  await q(ifc.page, 'highlights').locator('textarea').fill('E2E: two groups started saving');
  await q(ifc.page, 'lsc_working').getByLabel(FO.yes, { exact: true }).check();
  await ifc.page.getByTestId('report-draft').click();
  await expect(status(ifc.page, F.done.saved)).toBeVisible();
  urls.ifc = new URL(ifc.page.url()).pathname.replace(ifc.d, '');
  await expect(ifc.page.getByTestId('links-form')).toContainText('Field visit note (sample)');
  await audit(ifc.page, 'ifc report');
  await ifc.page.getByTestId('links-all').click();
  await expect(status(ifc.page, F.done.linked)).toBeVisible();
  const row = ifc.page.getByTestId('ifc-figures').locator('tr[data-key="members_present"]');
  await expect(row).toContainText('23');
  await expect(ifc.page.getByTestId('ifc-figures').locator('tr[data-key="savings_collected"]')).toContainText('₹1,500');
  await ifc.page.getByTestId('report-edit').click();
  await ifc.page.getByTestId('report-send').click();
  await expect(ifc.page.getByTestId('report-status')).toHaveText(F.status.submitted);
  await expect(ifc.page.getByTestId('links-form')).toHaveCount(0);
});

const SCREENS = () => [
  ['01-overview', '/field'], ['02-visits', '/field/visits'], ['03-visit-new', '/field/visits/new'], ['04-visit', urls.visit!],
  ['05-reports', '/field/reports'], ['06-report-new', '/field/reports/new'], ['07-report-form', '/field/reports/new?form=field.visit_note_sample'],
  ['08-report', urls.report!], ['09-ifc-report', urls.ifc!], ['10-review', '/field/review'],
] as const;

for (const [viewport, size] of [['desktop', { width: 1366, height: 900 }], ['phone', { width: 390, height: 844 }]] as const) {
  for (const locale of ['en', 'te'] as const) {
    test(`axe and screenshots: field screens (${viewport}, ${locale})`, async ({ browser }) => {
      test.setTimeout(1_200_000);
      mkdirSync(SHOTS, { recursive: true });
      const T = locale === 'te' ? te : en;
      // The IFC Anchor reads CRP reports and visits in the mandal, writes reports, and sees no review queue (403 there is checked above).
      for (const key of ['ifc1', 'apm1'] as const) {
        const u = await as(browser, key);
        await u.page.setViewportSize(size);
        await u.page.context().addCookies([{ name: 'NEXT_LOCALE', value: locale, url: ORIGIN }]);
        for (const [name, path] of SCREENS()) {
          if (key === 'apm1' && ['06-report-new', '07-report-form'].includes(name)) continue; // the APM does not write reports
          if (key === 'ifc1' && name === '10-review') continue;
          await go(u.page, `${u.d}${path}`);
          await expect(u.page.locator('html')).toHaveAttribute('lang', locale);
          await expect(u.page.getByRole('navigation', { name: T.field.tabsLabel })).toBeVisible();
          await u.page.waitForLoadState('networkidle');
          await audit(u.page, `${name} ${key} ${viewport} ${locale}`);
          if (viewport === 'phone') {
            expect(await u.page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth), `${name} scrolls sideways`).toBeLessThanOrEqual(1);
          }
          await u.page.screenshot({ path: join(SHOTS, `${name}-${key}-${viewport}-${locale}.png`), fullPage: true });
        }
        await u.page.context().close();
      }
    });
  }
}
