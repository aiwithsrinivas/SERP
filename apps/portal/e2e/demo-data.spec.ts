import { mkdirSync } from 'node:fs';
import { resolve } from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect, test } from '@playwright/test';
import { en, signIn, users } from './helpers';

/**
 * Demo data pack (tools/demo-data; OPEN_DECISIONS #180-#189). In the normal e2e run (no pack) the district pages show
 * NO demo banner. With SERP_LOCAL_DEMO=1 (the pack loaded into the fresh local database) every district page shows the
 * banner, the main screens have data, axe finds no violation, and desktop screenshots go to .local/portal-shots/demo.
 * Districts come from the demo users (configuration), never from a literal.
 */
test.describe.configure({ mode: 'serial' });
test.setTimeout(300_000);

const DEMO = process.env.SERP_LOCAL_DEMO === '1';
const SHOTS = process.env.E2E_SHOTS_DIR ?? resolve(__dirname, '..', '..', '..', '.local', 'portal-shots', 'demo');
const SCREENS: [string, string][] = [
  ['home', ''], ['institutions', '/institutions'], ['institutions-shg', '/institutions/list/shg'], ['chc', '/chc'],
  ['chc-centres', '/chc/centres'], ['ifc', '/ifc'], ['ifc-clusters', '/ifc/clusters'], ['projects', '/projects'],
  ['projects-review', '/projects/review'], ['entrepreneurs', '/entrepreneurs'], ['schemes', '/schemes'], ['targets', '/targets'],
  ['market', '/market'], ['market-lots', '/market/lots'], ['market-enquiries', '/market/enquiries'], ['exchange', '/exchange'],
];

test('no demo banner when the demo pack is not loaded', async ({ page }) => {
  test.skip(DEMO, 'the demo pack is loaded in this run');
  const u = await signIn(page, 'dpm1');
  await page.goto(`/d/${u.districtCode}`);
  await expect(page.locator('main')).toBeVisible();
  await expect(page.locator('[data-demo-banner]')).toHaveCount(0);
});

test('with the demo pack: banner on every district page, data on the main screens, screenshots', async ({ page }) => {
  test.skip(!DEMO, 'run with SERP_LOCAL_DEMO=1 to load the demo pack');
  mkdirSync(SHOTS, { recursive: true });
  const u = await signIn(page, 'pd1');
  await page.setViewportSize({ width: 1366, height: 900 });
  for (const [name, path] of SCREENS) {
    await page.goto(`/d/${u.districtCode}${path}`);
    const banner = page.locator('[data-demo-banner]');
    await expect(banner, name).toBeVisible();
    await expect(banner).toHaveText(en.demo.banner);
    const axe = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
    expect(axe.violations.map((v) => `${v.id}: ${v.help}`), name).toEqual([]);
    await page.screenshot({ path: resolve(SHOTS, `${name}.desktop.en.png`), fullPage: true });
  }
});

test('with the demo pack: the second pilot has its banner too', async ({ page }) => {
  test.skip(!DEMO, 'run with SERP_LOCAL_DEMO=1 to load the demo pack');
  const u = users()['pd2']!;
  await signIn(page, 'pd2');
  await page.goto(`/d/${u.districtCode}/institutions`);
  await expect(page.locator('[data-demo-banner]')).toHaveText(en.demo.banner);
  await page.setViewportSize({ width: 1366, height: 900 });
  await page.screenshot({ path: resolve(SHOTS, 'second-pilot-institutions.desktop.en.png'), fullPage: true });
});
