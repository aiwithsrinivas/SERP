# Release note: Buyer hub slice 1 — lots with hidden producers, staff-entered enquiries, read-only "For buyers" pages

- **Date:** 28-Nov-2026
- **Environment:** local only (PGlite stand-in, ADR-20/22). Not deployed; no remote migration has run. The project owner
  releases it (push → Vercel → `supabase db push` with the three new migrations and the regenerated seed).
- **Hosted step needed at release:** apply `20261128300000_mkt_buyer_hub.sql`, `20261128300100_portal_market_rpc.sql` and
  `20261128300200_public_site_buyer_lots.sql`, then the regenerated `supabase/seed/00_platform_catalogue.sql` (13 `mkt.*`
  permission codes, the role bundles, module `market`, setting `mkt.buyer.reveal_level` = `district`). No exposed-schema
  change: `mkt` stays unexposed; `public_site` gains two functions.

## What is in this release

**For DRDA staff (what it means)**
- New menu entry **Produce and buyers** (*FPO & agri*). The DPM enters a **lot** (what will be sold, when, how much and at
  what quality): a range in tonnes for an expected harvest, the exact tonnes for stock in hand, a capacity for a service.
  The FPOs, SHGs, MSs or VOs that supply it are added from the Institution Registry and **never shown to buyers**.
- The **APM** of the lot's mandal checks it; the **PD** publishes it on the district website's "For buyers" pages, and
  withdraws it with a reason. Nobody checks their own entry, and the checker does not publish.
- **Enquiries** that buyers make by phone, e-mail or letter are entered by staff. Contacts are masked in lists and shown on
  the record on request (recorded in the audit log). Staff call the buyer back, match one or more producers and then
  introduce them; the introduction is audited.
- A **buyer registry** of organisations and the **commodity register** (empty: the State Admin adds commodities first).
- **Public website:** "For buyers" lists published lots (cards, supply calendar) and has a page per lot. It never shows
  the producer, mandal or village, only the district (or the state, by district setting). There is **no enquiry form**:
  the pages say how to contact the DRDA. With no published lot the page keeps its "coming soon" state.
- KB articles: `docs/kb/buyer-hub.{en,te}.md` (`helpKey: market.hub`).

**For administrators**
- Permission codes (module `market`): `mkt.lot.read/create/update/check/publish`, `mkt.enquiry.read/create/update/match/reveal`,
  `mkt.buyer.read/manage`, `mkt.commodity.manage`; defaults in ROLE_PERMISSION_MATRIX ("Buyer hub slice 1").
- New link role `mkt_producer` on the institution types FPO, SHG, MS and VO (configuration, `inst.institution_types.link_roles`).
- Setting `mkt.buyer.reveal_level` (platform default `district`); a district override is written by the Super Admin until the
  setting screen exists (OPEN_DECISIONS #150).

**For developers**
- Schema `mkt` (DATABASE_DESIGN §14.6.1): `commodities`, `lots` (generated code, quantity rule and published-needs-check as
  check constraints, `mkt.tg_lot_guard`), `lot_producers`, `buyers`, `enquiries` (`mkt.tg_enquiry_guard`), `lot_matches`;
  RLS through `authz.can`, no delete policy, audit + geo_path triggers, comments everywhere. Contact columns: no select grant,
  masked generated columns, `mkt.reveal_contact` (definer, audited), redacted in the audit log.
- 23 security-invoker `portal.mkt_*` functions; `public_site.buyer_lots` / `buyer_lot` over the definer helper
  `authz.public_buyer_lots` (OPEN_DECISIONS #140); `@serp/db/market` (vocabulary, catalogue, Zod), `publicLotSchema`,
  regenerated types.
- Portal `/d/{district}/market/**`, `components/market/*`, `lib/market-forms.ts`, `lib/market-view.ts`, `server/market.ts`,
  `app/actions/market.ts`; module `modules/market` (manifest, README); icon `store`.
- Public web: `for-buyers/page.tsx` (lists published lots), new `for-buyers/[lot]/page.tsx`, `components/site/buyers.tsx`,
  the approved `.byr-*` rules in `styles/site.css`; server components only (no new client script).
- Local stand-in: LOCAL ONLY sample lots (`packages/local-stack/src/buyer-lots.ts`) seeded only with
  `SERP_LOCAL_SAMPLE_LOTS=1` (the public e2e run).
- Tests: pgTAP `200`–`203`; Vitest `apps/portal/test/market-forms.test.ts`; Playwright `apps/portal/e2e/market.spec.ts`,
  `apps/public-web/e2e/buyers.spec.ts` (axe, desktop + phone, te + en).

## Not in this release
Public enquiry form (needs the owner's approval, OPEN_DECISIONS #141) · encryption of buyer contacts at rest (#142) ·
reveal-level setting screen (#150) · lot expiry and enquiry retention (#151) · public cache revalidation on publish (#152) ·
supply estimates, stock positions, trade leads, export readiness, price observations · product catalogue link (#145) ·
lot pages in `sitemap.xml` · Excel import.
