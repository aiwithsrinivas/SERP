# ADR-24: Public district sites: resolve the district by host, fall back to the path, read only through `public_site.*`

- **Status:** Accepted for public site slice 1 (26-Nov-2026), local only. Revisit when the approved domain (OPEN_DECISIONS #1) and custom domains arrive.
- **Date:** 26-Nov-2026
- **Builds on:** ADR-02 (shared-schema tenancy), ADR-03 (one public-web project), ADR-08 (trust ladder), ADR-22 (one RPC surface, two transports)

## Context

One `public-web` deployment serves every district (ADR-03). The design resolves the district from the hostname
(`<district>.[APPROVED_DOMAIN]`, `core.district_domains`) and answers unknown hosts with a 404 (SECURITY_DESIGN §1).
Today no district hostname exists: the approved domain is undecided (OPEN_DECISIONS #1) and the site is reached at the
Vercel project URL, which has no district. The pilots must still be visitable, other districts must be switchable on by
configuration only, and nothing may be hard-coded (CLAUDE.md principles 1, 4). The public site holds only the
publishable key and has no session (CLAUDE.md principle 10).

## Decision

1. **District resolution.**
   - A hostname with an active `core.district_domains` row of a site-enabled district serves **that district only**, with
     URLs `/{locale}/{page}`.
   - A hostname without a mapping (the vercel.app URL, previews, localhost) serves the **path fallback**
     `/{locale}/{district code}/{page}`; its root `/{locale}` lists the switched-on sites.
   - A mapped host never serves path URLs of any district (404), so a Host header can never show another district's
     site. Unknown or switched-off districts, unknown pages and unpublished content are 404, never a default district.
2. **Site switch = configuration.** `core.settings` `public_site.enabled` (platform default `false`; a district override
   `true` is seeded for the LGD codes in `supabase/seed/data/districts.json` `public_site`). Only `pilot`/`live`
   districts can be switched on. `authz.public_site_enabled(district_id)` is the single check every anon policy uses.
3. **No database in the proxy.** `src/proxy.ts` only parses the Host header (never `X-Forwarded-Host`) and rewrites the
   public URL to an internal site token: `h~<host>` when the first segment is empty or a known page slug, else
   `p~<host>~<code>`. The `[locale]/[site]` layout resolves the token through the data layer. Page slugs are a fixed
   list in code (`PAGE_SLUGS`); a Vitest check proves no district code (LGD-derived or overridden) collides with them.
4. **Read surface.** The public site calls only the SECURITY INVOKER functions of the exposed schema `public_site`
   (`sites`, `resolve_host`, `site`, `mandals`, `offices`, `people`, `pages`, `page`, `posts`, `documents`, `media`,
   `figures`), executable by `anon` only. `content` and `analytics` are **not exposed**; their anon policies allow
   `status = 'published'` rows of site-enabled districts and column grants cover public columns only. Geography and
   settings reach anon only through narrow `authz.public_*` security-definer helpers, so `anon` still has no access to
   schemas `geo` and `iam` (pgTAP 010 and 120).
5. **Two transports, one contract** (as ADR-22): production uses supabase-js with the publishable key
   (`.schema('public_site').rpc()`); `pnpm dev:public:local` and the e2e tests use the local stand-in as role `anon`.
   The stand-in maps `<code>.localhost` for switched-on sites so host mode is tested locally. Production builds alias
   the stand-in to a stub; `pnpm bundle-scan` checks both apps.
6. **Static generation.** Pages are ISR (`revalidate = 300`); each primary hostname is prerendered at build time when the
   data API is reachable, everything else on first request. Data reads are cached with tags `public-site:<code>` and
   `public-sites` so publishing can revalidate one district at once (the trigger is OPEN_DECISIONS #51).
7. **Indexing.** Only mapped hosts are indexable: unmapped hosts send `noindex` on pages and `Disallow: /` in
   `robots.txt`, with an empty `sitemap.xml`; mapped hosts publish a per-host sitemap with hreflang te/en. Canonical
   URLs point to the district's primary hostname when it has one.

## Consequences

- Switching a district's site on or off, or adding a hostname, is data only; no deployment.
- Arbitrary Host headers that reach the app (only those the edge allows on Vercel) get the directory page; they cannot
  reach district data in another district's name. Self-hosting must keep a host allow-list at the edge.
- The vercel.app URL is not indexed (intended: placeholder content, and a future official domain must not compete with it).
- Custom domains (several hostnames per district) work with the same table; their verification flow is out of scope.
