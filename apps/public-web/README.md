# Public district websites (`@serp/public-web`)

One Next.js app serves the public website of **every** district whose site is switched on (ADR-03, ADR-24). It is
content-only: no login, session, cookies, analytics, AI, API, payments or forms (CLAUDE.md principle 10). It holds the
**publishable key only** and reads data only through the `public_site.*` SQL functions as role `anon`.

| | |
|---|---|
| **Design** | The approved public design (DESIGN_DIRECTION §4.5, OPEN_DECISIONS #21), ported from `prototype/index.html`: `src/styles/pd.css` is the prototype's `pd-css` verbatim; `art/pdart.mjs` is its illustration kit, turned into static SVG files by `scripts/build-art.mjs` (`public/art`, `src/art/*.generated.ts`) |
| **Routes** | `src/app/[locale]/[site]/…`: home, `about`, `schemes` (+ `schemes/[slug]`), `start-a-business`, `livelihoods`, `projects`, `updates`, `contact`, `for-buyers`, `products` (+ `products/[slug]`, DATABASE_DESIGN §10.3), and the GIGW pages `accessibility`, `privacy`, `terms`, `hyperlink-policy`, `copyright`, `help`, `sitemap`, `screen-reader-access`; `robots.txt` and `sitemap.xml` per host |
| **District resolution** | `src/proxy.ts` (no database) rewrites to a site token; `src/server/site.ts` resolves it: mapped host → that district; unmapped host → path `/{locale}/{district}` and a list of sites at `/{locale}` (ADR-24, `src/lib/site-routing.ts`) |
| **Data** | `src/server/backend.ts` (supabase-js + publishable key, or the local stand-in as anon), `src/server/data.ts` (Zod-validated, cached with tags `public-site:<code>`, ISR 300 s) |
| **Placeholders** | `src/lib/content.ts`: every "coming soon" state is driven by the absence of published rows (CLAUDE.md principle 7) |
| **Text** | `packages/i18n/messages/site.{en,te}.json` (Telugu: working translation, native review pending, OPEN_DECISIONS #53) |
| **Client JS** | Only the menu behaviour, the A− A A+ control and the six-step journey (`src/components/site/client.tsx`, `journey-client.tsx`). Budget checked by `pnpm --filter @serp/public-web budget` (home < 150 KB gzip) |

## Run it locally

```sh
pnpm dev:public:local      # http://localhost:3000/te : list of switched-on district sites (local stand-in, PGlite as anon)
                           # http://localhost:3000/en/<district code> : a district site, path mode
                           # http://<district code>.localhost:3000/en : the same site, host mode (the stand-in maps <code>.localhost)
pnpm --filter @serp/public-web test    # Vitest: routing, placeholders, illustration kit
pnpm --filter @serp/public-web e2e     # Playwright + axe on port 3102 (fresh local database, sample lots and products)
pnpm --filter @serp/public-web exec playwright test -c playwright.handoff.config.ts   # after the portal products e2e: the product it published is public
pnpm --filter @serp/public-web art     # rebuild public/art after changing art/pdart.mjs
```

Production configuration: `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` only (`.env.example`).
Without them pages answer with the error page. A district appears once `core.settings public_site.enabled` is true for it
and it is `pilot` or `live`; a hostname is served once it has an active `core.district_domains` row.
