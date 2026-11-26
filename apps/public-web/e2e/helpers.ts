import AxeBuilder from '@axe-core/playwright';
import { expect, type Page } from '@playwright/test';
import en from '../../../packages/i18n/messages/site.en.json';
import te from '../../../packages/i18n/messages/site.te.json';

export { en, te };
// eslint-disable-next-line no-restricted-properties -- test-runner port only (parallel worktrees), never app config
export const PORT = Number(process.env.E2E_PUBLIC_PORT ?? 3102);

export interface SiteLink {
  code: string;
  name: string;
}

/**
 * The switched-on district sites, read from the directory page (no district literal in tests: the pilots come from
 * configuration, supabase/seed/data/districts.json public_site).
 */
export async function sites(page: Page): Promise<SiteLink[]> {
  await page.goto('/en');
  const links = await page.locator('a.dir-card').evaluateAll((as) =>
    as.map((a) => ({ code: new URL((a as HTMLAnchorElement).href).pathname.split('/')[2] ?? '', name: a.querySelector('.dir-name')?.textContent ?? '' })));
  expect(links.length).toBeGreaterThanOrEqual(2);
  return links;
}

/** WCAG 2.1 AA rules via axe; the gate is: no serious or critical violation. */
export async function audit(page: Page, label: string) {
  const result = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const bad = result.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical');
  expect(bad.map((v) => `${label}: ${v.id} (${v.impact}) ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)).toEqual([]);
}
