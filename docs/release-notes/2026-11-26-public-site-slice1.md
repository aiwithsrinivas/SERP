# Release note: public site slice 1, the district public websites (0.3.0)

- **Date:** 26-Nov-2026
- **Environment:** live. Migrations and seeds applied to the hosted Supabase project (Mumbai); `public_site` added to
  the exposed schemas; `serp-public-web` on Vercel has only `NEXT_PUBLIC_SUPABASE_URL` and the publishable key.
  Vizianagaram: https://serp-public-web.vercel.app/te/vizianagaram (path mode, not indexed, ADR-24).
- **Hosted check (anon, publishable key):** `public_site.sites` lists the two pilots; `site('vizianagaram')` returns
  the LGD counts (28 mandals, 983 villages) with source; a switched-off district returns null; `geo` is refused
  (permission denied) and `content` is not exposed.
- **Operations note:** `supabase db push --include-seed` only updated the seed hashes for changed seed files; the
  seeds were then run directly (each file in one transaction; all are idempotent).

## What is in this release

**For the public (what it means)**
- A public website for every district whose site is switched on, today the two pilots (configuration, not code), in
  తెలుగు and English, in the approved design (DESIGN_DIRECTION §4.5): Government of AP strip with skip link, screen
  reader access, A− A A+, language switch, *For buyers* and the helpline; header; menus that open on hover and by
  keyboard; *Need help?*; the GIGW footer with *Last updated*, "Visitors are not tracked".
- Pages: home (hero, six task tiles, *For buyers* band, the six-step journey, schemes, notices, how livelihoods work,
  district at a glance, who's who, featured stories and media), About, Schemes (+ a page per published scheme), Start a
  Business, Livelihoods (FPO, CHC, IFC), Projects, Updates (announcements, tenders, news, events, archive, stories),
  Contact (helpline, DRDA office, PGRS, email, and every LGD mandal with its office), For buyers (read-only), and the
  GIGW pages: accessibility statement, privacy, terms, hyperlinking, copyright, help, sitemap, screen reader access.
- **No invented data.** Facts shown: the district name and, from LGD, the mandal and village counts and the mandal list,
  each with its source and extraction date. Everything the DRDA must supply (office address and phone, leaders' names
  and photos, scheme pages, notices, news, stories, photos, SHG figures, buyer lots) shows a designed "Coming soon"
  state until a row is published. Leaders appear by designation only. The AP emblem and SERP logo are replaced by
  neutral text marks until their use is approved (OPEN_DECISIONS #46).
- No login, no cookies, no analytics, no third-party requests, no forms.

**For administrators**
- Switch a district's site on with `core.settings` `public_site.enabled` (seeded true for the LGD codes in
  `supabase/seed/data/districts.json` `public_site`). Map a hostname with an active, primary `core.district_domains`
  row; without one the site is reachable at `/{locale}/{district code}` and is not indexed (ADR-24).
- New permissions: `content.page.read/create/update/approve`, `content.publish`, `analytics.figure.read/publish`
  (ROLE_PERMISSION_MATRIX §3). The workflow (draft → approved by the PD → published by the District Admin) is enforced
  in the database. The *Public Website Manager* screens come next; KB: `docs/kb/public-site-publishing.{en,te}.md`.

**For developers**
- Migrations `20261126200000_content_public_site.sql` (schemas `content`, `analytics`; 8 tables with RLS, workflow and
  immutability guards, audit and geo_path triggers, comments; `authz.public_*` helpers) and
  `20261126200100_public_site_rpc.sql` (schema `public_site`, 12 security-invoker functions, `anon` only).
  DATABASE_DESIGN §10.1. `supabase/config.toml` exposes `public_site` (not `content`/`analytics`).
- Seeds: modules `content`, `analytics`; 7 permissions; role bundles; settings `public_site.enabled`,
  `public_site.helpline`, `public_site.grievance_url`; district overrides from `districts.json`; `geo.lgd.snapshot`.
- `@serp/db`: `public_site` RPC catalogue + Zod schemas, `readPublicSiteEnv()`. `@serp/local-stack`: `publicRpc()` as
  anon, local `<code>.localhost` hostnames and one draft page per site (local only). `@serp/i18n`: `site.{en,te}.json`.
- `apps/public-web`: proxy (host → site token, no database), `[locale]/[site]` routes, ISR (300 s) with cache tags,
  per-host `robots.txt` / `sitemap.xml`, metadata with hreflang and canonical, JSON-LD (GovernmentOrganization,
  BreadcrumbList), static SVG illustration kit (`scripts/build-art.mjs`), JS budget check (`budget`).
- `pnpm dev:public:local`, `pnpm e2e` now runs the portal and the public suites (`e2e:portal`, `e2e:public`).
- Bundle scan: the local stand-in must not appear in either app's production build. pgTAP 000/030/050 now compare
  catalogue counts with the session owner's view instead of hard-coded numbers.

## Results (this machine)

See the root `README.md` "Results of the last local run" for the exact commands and numbers of this release.

## Not verified / not built

- The rendered pages on the live site are checked after the Vercel deploy (see "Hosted check" above for the API).
- LCP and CLS were not measured on a production server: production pages need the data API, which is not available
  locally. The JS budget is measured from the production build (home 142.4 KB gzip of 150 KB); CLS is guarded by
  explicit image sizes.
- Not built: Website Manager screens, enquiry / booking / call-back / contact forms, site search, the hero slideshow
  controls (a single drawn scene until photos are published), gallery, products and machinery pages, dark and
  high-contrast modes, the publish → revalidate hook (OPEN_DECISIONS #51), Storybook stories.
- Telugu text is a working translation pending native-speaker review (OPEN_DECISIONS #53).
- New open decisions: #46–#53.

## Update 26-Nov-2026: "For buyers" in the menu bar

- At the owner's request, **For buyers** is now a highlighted (gold) button at the end of the main menu bar on every
  page, and beside *Menu* on phones, in place of *Am I eligible?*. It was a small link in the Government of AP strip.
- *Am I eligible?* is still on the home hero (*Find a scheme for me*), the task tiles, the *Schemes* menu card and the
  footer. PUBLIC_WEBSITE_SITEMAP §4–5 and ADR-19 are updated.

## Update 26-Nov-2026: AP emblem and SERP logo, phone menu fix

- **Logos (OPEN_DECISIONS #46, decided by the owner):** the AP emblem is shown at the left of the header and in the
  footer, the SERP logo in *Working under SERP* and in the footer, replacing the text marks.
- **Phone menu:** the menu now opens directly under the *Menu* bar instead of a fixed 56 px from the top, so the bar no
  longer covers menu items when the page has not been scrolled; the page behind the open menu no longer scrolls; the
  duplicate *For buyers* button inside the open menu is removed (it is in the bar).
- **For buyers on smaller laptops:** the menu-bar button now also shows between 1081 and 1280 px wide (it was hidden there).
