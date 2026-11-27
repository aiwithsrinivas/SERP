import { expect, test } from '@playwright/test';
import { LOCAL_DRAFT_TITLE, LOCAL_HOST_SUFFIX } from '@serp/local-stack/public-site-constants';
import { audit, en, PORT, sites, te } from './helpers';

const S = en.site;

test('directory: an unmapped host lists the switched-on district sites (te and en)', async ({ page }) => {
  const list = await sites(page);
  await expect(page.getByRole('heading', { level: 1 })).toHaveText(S.directory.title);
  await page.goto('/te');
  await expect(page.getByRole('heading', { level: 1 })).toHaveText(te.site.directory.title);
  await expect(page.locator('a.dir-card')).toHaveCount(list.length);
  await audit(page, 'directory te');
});

test('home (path mode) in English and Telugu: approved design, honest placeholders, no invented data', async ({ page }) => {
  const [first] = await sites(page);
  const code = first?.code ?? '';
  await page.goto(`/en/${code}`);
  await expect(page.locator('html')).toHaveAttribute('lang', 'en');
  await expect(page.getByRole('heading', { level: 1 })).toHaveText(S.home.h1);
  await expect(page.locator('.hero-te')).toHaveText(te.site.home.h1); // Telugu second line in the English view
  await expect(page.getByRole('navigation', { name: S.chrome.mainNav })).toBeVisible();
  // District at a glance: LGD facts with a source; SHG figures "DRDA to confirm" until published.
  await expect(page.locator('.gl-fact').filter({ hasText: S.facts.mandals }).locator('dd:not(.gl-src-tag)')).toHaveText(/^\d+$/);
  await expect(page.locator('.gl-fact').filter({ hasText: S.facts.shg }).locator('dd:not(.gl-src-tag)')).toHaveText('—');
  await expect(page.locator('.gl-src')).toContainText('Local Government Directory');
  // Who's who: designations only, no names until approved.
  await expect(page.locator('.leader').first()).toContainText(S.leaders.namePending);
  // GIGW footer.
  for (const label of [S.footer.accessibility, S.footer.privacy, S.footer.copyright, S.footer.hyperlink, S.footer.terms, S.footer.sitemap]) {
    await expect(page.locator('.ft-policies').getByRole('link', { name: label, exact: true })).toBeVisible();
  }
  await expect(page.locator('.ft-meta')).toContainText(S.footer.notTracked);
  await expect(page.locator('.ft-meta')).toContainText('Last updated');
  // hreflang and noindex on an unmapped host.
  await expect(page.locator('link[rel="alternate"][hreflang="te"]')).toHaveCount(1);
  await expect(page.locator('meta[name="robots"]')).toHaveAttribute('content', /noindex/);
  await audit(page, 'home en');

  await page.locator('.seg-lang a[lang="te"]').click();
  await expect(page).toHaveURL(new RegExp(`/te/${code}$`));
  await expect(page.locator('html')).toHaveAttribute('lang', 'te');
  await expect(page.getByRole('heading', { level: 1 })).toHaveText(te.site.home.h1);
  await expect(page.locator('.hero-te')).toHaveCount(0); // no repeated Telugu line in the Telugu view
  await audit(page, 'home te');
});

test('the public site sets no cookies and loads nothing from other origins', async ({ page, context }) => {
  const [first] = await sites(page);
  const foreign: string[] = [];
  page.on('request', (r) => { if (!r.url().startsWith(`http://localhost:${PORT}`) && !r.url().startsWith('data:')) foreign.push(r.url()); });
  await page.goto(`/en/${first?.code}`);
  await page.goto(`/te/${first?.code}/contact`);
  expect(await context.cookies()).toEqual([]);
  expect(foreign).toEqual([]);
});

test('key inner pages render in both languages and pass axe', async ({ page }) => {
  test.setTimeout(600_000); // 21 pages with axe; each first visit compiles the route in `next dev`
  const [first] = await sites(page);
  const code = first?.code ?? '';
  const pages: [string, string, string][] = [
    ['about', S.menu.drdaProfile, 'about'], ['schemes', S.schemes.title, 'schemes'], ['start-a-business', S.business.title, 'business'],
    ['livelihoods', S.livelihoods.title, 'livelihoods'], ['projects', S.projects.title, 'projects'], ['updates', S.updates.title, 'updates'],
    ['contact', S.contact.title, 'contact'], ['for-buyers', S.buyers.title, 'buyers'], ['accessibility', S.policy.accessibility.title, 'a11y'],
    ['privacy', S.policy.privacy.title, 'privacy'], ['terms', S.policy.terms.title, 'terms'], ['hyperlink-policy', S.policy.hyperlink.title, 'hyperlink'],
    ['copyright', S.policy.copyright.title, 'copyright'], ['help', S.policy.help.title, 'help'], ['sitemap', S.policy.sitemap.title, 'sitemap'],
    ['screen-reader-access', S.policy.screenReader.title, 'screen reader'],
  ];
  for (const [path, heading, label] of pages) {
    const res = await page.goto(`/en/${code}/${path}`);
    expect(res?.status(), path).toBe(200);
    if (path === 'about') await expect(page.locator('#drda-h')).toHaveText(heading);
    else await expect(page.getByRole('heading', { level: 1 }), path).toHaveText(heading);
    await audit(page, `${label} en`);
  }
  for (const path of ['about', 'schemes', 'contact', 'for-buyers', 'accessibility']) {
    await page.goto(`/te/${code}/${path}`);
    await expect(page.locator('html')).toHaveAttribute('lang', 'te');
    await audit(page, `${path} te`);
  }
});

test('contact: every LGD mandal is listed, office details "to be published"', async ({ page }) => {
  const [first] = await sites(page);
  await page.goto(`/en/${first?.code}/contact`);
  const n = await page.locator('.mandal-list > li').count();
  expect(n).toBeGreaterThan(5);
  await expect(page.locator('#ps-mandal .src-note')).toContainText(String(n));
  await page.locator('.mandal-list summary').first().click();
  await expect(page.locator('.mandal-list details[open]')).toContainText(S.contact.officeDetailsPending);
});

test('a draft page is never visible (seeded draft in the local stand-in)', async ({ page }) => {
  for (const s of await sites(page)) {
    for (const locale of ['en', 'te']) {
      await page.goto(`/${locale}/${s.code}/about`);
      await expect(page.locator('#ps-drda')).toBeVisible();
      await expect(page.locator('body')).not.toContainText(LOCAL_DRAFT_TITLE);
    }
  }
  const sitemap = await page.request.get('/sitemap.xml');
  expect(await sitemap.text()).not.toContain(LOCAL_DRAFT_TITLE);
});

test('unknown districts, unknown pages and unpublished schemes are 404 (never a default district)', async ({ page }) => {
  const [first] = await sites(page);
  for (const path of ['/en/no-such-district', '/te/no-such-district/about', `/en/${first?.code}/no-such-page`, `/en/${first?.code}/schemes/not-published`, '/en/about']) {
    const res = await page.goto(path);
    expect(res?.status(), path).toBe(404);
  }
  await expect(page.getByRole('heading', { level: 1 })).toHaveText(S.notFound.title);
  await audit(page, '404');
});

test('host mode: <code>.localhost serves its own district without a district segment, and nothing else', async ({ page }) => {
  const [a, b] = await sites(page);
  const origin = `http://${a?.code}${LOCAL_HOST_SUFFIX}:${PORT}`;
  const res = await page.goto(`${origin}/en`);
  expect(res?.status()).toBe(200);
  await expect(page.getByRole('heading', { level: 1 })).toHaveText(S.home.h1);
  await expect(page.locator('.brand-en')).toContainText(a?.name.replace(/^DRDA /, '') ?? '');
  await expect(page.locator('.nav-list a', { hasText: S.nav.about }).first()).toHaveAttribute('href', '/en/about');
  expect((await page.goto(`${origin}/en/contact`))?.status()).toBe(200);
  // A mapped host never serves another district through a path URL.
  expect((await page.goto(`${origin}/en/${b?.code}`))?.status()).toBe(404);
  // robots.txt: mapped hosts are indexable; unmapped hosts are not.
  // (through the browser: Node's resolver does not map *.localhost, Chromium does)
  expect(await (await page.goto(`${origin}/robots.txt`))?.text()).toContain('Allow: /');
  expect(await (await page.request.get('/robots.txt')).text()).toContain('Disallow: /');
  const xml = (await (await page.goto(`${origin}/sitemap.xml`))?.text()) ?? '';
  expect(xml).toContain(`${origin}/te/about`);
  expect(xml).toContain('hreflang="en"');
});

test('keyboard: skip link, menus and the six-step journey', async ({ page }) => {
  const [first] = await sites(page);
  await page.goto(`/en/${first?.code}`, { waitUntil: 'networkidle' });
  await page.keyboard.press('Tab');
  await expect(page.locator('a.skip')).toBeFocused();
  const caret = page.locator('.nav-caret[aria-controls="mg-about"]');
  // The caret works once the page is hydrated (menus already open on hover and focus without JavaScript).
  await expect(async () => {
    await caret.click();
    await expect(caret).toHaveAttribute('aria-expanded', 'true', { timeout: 1000 });
  }).toPass();
  await page.keyboard.press('Escape');
  await expect(caret).toHaveAttribute('aria-expanded', 'false');
  await expect(caret).toBeFocused();
  const step1 = page.locator('.jr-btn').first();
  await step1.focus();
  await page.keyboard.press('ArrowRight');
  await expect(page.locator('.jr-btn').nth(1)).toHaveAttribute('aria-pressed', 'true');
  await expect(page.locator('#jr-panel h3')).toHaveText(S.journey.steps['2'].title);
  await page.keyboard.press('End');
  await expect(page.locator('#jr-panel h3')).toHaveText(S.journey.steps['6'].title);
  // Text size control (A- A A+), kept only in this browser.
  await page.getByRole('button', { name: S.chrome.textLarger }).click();
  await expect(page.locator('#pd-root')).toHaveCSS('zoom', '1.15');
});

test('phone: menu, layout and axe @phone', async ({ page }) => {
  const [first] = await sites(page);
  await page.goto(`/te/${first?.code}`, { waitUntil: 'networkidle' });
  const menu = page.locator('[data-pd-menu]');
  await expect(menu).toBeVisible();
  await expect(page.locator('#site-nav')).toBeHidden();
  await expect(async () => {
    await menu.click();
    await expect(menu).toHaveAttribute('aria-expanded', 'true', { timeout: 1000 });
  }).toPass();
  await expect(page.locator('#site-nav')).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(menu).toHaveAttribute('aria-expanded', 'false');
  await expect(menu).toBeFocused();
  const overflow = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
  expect(overflow).toBeLessThanOrEqual(1);
  await audit(page, 'home te phone');
  await page.goto(`/en/${first?.code}/contact`);
  await audit(page, 'contact en phone');
});
