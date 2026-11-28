import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { expect, test } from '@playwright/test';
import districts from '../../../supabase/seed/data/districts.json' with { type: 'json' };
import { sites } from './helpers';

/**
 * Platform Control (DATABASE_DESIGN §3.5; ADR-24, ADR-26): a district that is not pilot or live never resolves on the public
 * site, whether or not it is onboarded. No district literal: the planned districts are every LGD district whose site is
 * not switched on in the configuration (supabase/seed/data/districts.json), with the code derived as the seed does.
 */
const csv = readFileSync(resolve(__dirname, '..', '..', '..', 'data', 'lgd', 'andhra_pradesh', 'districts.csv'), 'utf8');
const lgd = csv.split(/\r?\n/).slice(1).filter(Boolean).map((l) => ({ lgd: l.split(',')[0] ?? '', name: l.split(',')[1] ?? '' }));
const derive = (n: string) => n.normalize('NFKD').toLowerCase().replaceAll('&', ' and ').replaceAll('.', '').replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '');
const overrides = districts.code_overrides as Record<string, string>;
const statusOf = districts.status as Record<string, string>;

test('planned districts do not resolve: path URLs are 404 and they are not listed', async ({ page }) => {
  const listed = new Set((await sites(page)).map((s) => s.code));
  const planned = lgd.filter((d) => (statusOf[d.lgd] ?? districts.default_status) === 'planned').map((d) => overrides[d.lgd] ?? derive(d.name));
  expect(planned.length).toBeGreaterThan(0);
  for (const code of planned) expect(listed.has(code), code).toBe(false);
  // The first planned districts: the home and one page are 404 in both languages (never a default district).
  for (const code of planned.slice(0, 4)) {
    for (const path of [`/en/${code}`, `/te/${code}/about`]) {
      expect((await page.goto(path))?.status(), path).toBe(404);
    }
  }
});
