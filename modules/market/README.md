# Module: market (Produce and buyers, the buyer hub)

Buyer lots with hidden producers, staff-entered purchase enquiries, producer matches and the introduction, the buyer
registry and the commodity register (ADR-19; DATABASE_DESIGN §14.6.1; PORTAL_SCREEN_INVENTORY #9d; slice 1). The portal
(`apps/portal`, `/d/{district}/market/…`) reads and writes only through `portal.mkt_*` functions; the public site reads
published lots only through `public_site.buyer_lots` / `buyer_lot`. The schema `mkt` is not exposed.

| | |
|---|---|
| **Manifest** | `manifest.ts`: one sidebar item `market.hub` (group *FPO & agri*, icon `store`, permission `mkt.lot.read`, `helpKey: market.hub`) |
| **Tables** | `mkt.commodities` (platform register, seeded empty), `mkt.lots`, `mkt.lot_producers` (internal), `mkt.buyers`, `mkt.enquiries` (staff-entered), `mkt.lot_matches` (migration `20261128300000_mkt_buyer_hub.sql`) |
| **Guards** | `mkt.tg_lot_guard`: generated code, draft → checked (`mkt.lot.check`, not the last editor) → published (`mkt.lot.publish`, not the checker) → withdrawn (reason); edits refused while published and clearing the check. `mkt.tg_enquiry_guard`: call-back check, stage moves, introduced only with `mkt.enquiry.reveal`, the check and ≥ 1 match. `mkt.tg_inherit_parent`: producers and matches follow their lot / enquiry. Producers and matches use `inst.tg_institution_ref` with the link role `mkt_producer` (configuration) |
| **Staff functions** | 23 `portal.mkt_*` functions (migration `20261128300100_portal_market_rpc.sql`), all security invoker; security definer only for `mkt.reveal_contact` (audited contact) and `mkt.record_history` |
| **Public surface** | `public_site.buyer_lots(code)` / `buyer_lot(code, lot_code)` over `authz.public_buyer_lots` (migration `20261128300200_public_site_buyer_lots.sql`): published lots of site-enabled districts, public columns only (`mkt.public_lot_projection`), location by `core.settings mkt.buyer.reveal_level`. **No enquiry form** (CLAUDE.md principle 10; OPEN_DECISIONS #141) |
| **Permissions** | `mkt.lot.read/create/update/check/publish`, `mkt.enquiry.read/create/update/match/reveal`, `mkt.buyer.read/manage`, `mkt.commodity.manage` (ROLE_PERMISSION_MATRIX "Buyer hub slice 1") |
| **Vocabulary** | `packages/db/src/market.ts` (`@serp/db/market`, client-safe): kinds, stages, statuses, steps, buyer types, channels, enquiry stages, reveal levels, `MKT_PRODUCER_LINK_ROLE`, the catalogue and Zod schemas. Commodities are data |
| **Portal screens** | `apps/portal/src/app/(app)/d/[district]/market/`: Overview · Lots · Enter a lot · lot record (Overview · Producers · Public preview · History) · Enquiries · Enter / change an enquiry · enquiry record · Buyers · buyer record · Commodities. Forms and actions in `components/market/`, validation in `lib/market-forms.ts`, view rules in `lib/market-view.ts`, data in `server/market.ts`, actions in `app/actions/market.ts` |
| **Public pages** | `apps/public-web/src/app/[locale]/[site]/for-buyers/page.tsx` and `for-buyers/[lot]/page.tsx`, components `components/site/buyers.tsx`, approved `.byr-*` design rules in `styles/site.css` |
| **Personal data** | Buyer contacts (organisation phone / e-mail; an enquiry's contact person) are `restricted`: no select grant on the columns, masked generated columns in lists, the full value only on the record through `mkt.reveal_contact` (audit event `mkt_contact_viewed`), redacted in `audit.events`. Not encrypted at rest yet (OPEN_DECISIONS #142). No Aadhaar, bank or identity number |
| **Tests** | pgTAP `200_mkt_structure`, `201_mkt_lots`, `202_mkt_enquiries`, `203_mkt_public`; Vitest `apps/portal/test/market-forms.test.ts`, `manifests-nav.test.ts`; Playwright `apps/portal/e2e/market.spec.ts` and `apps/public-web/e2e/buyers.spec.ts` (with LOCAL ONLY sample lots, `packages/local-stack/src/buyer-lots.ts`, `SERP_LOCAL_SAMPLE_LOTS=1`) |
| **Help** | `docs/kb/buyer-hub.{en,te}.md` (`helpKey: market.hub`) |
| **Not in slice 1** | public enquiry form (#141), contact encryption (#142), reveal-level screen `mkt.cfg` (#150), lot expiry and enquiry retention (#151), public cache revalidation (#152), supply estimates, stock positions, trade leads, export readiness, price observations, product catalogue link (#145), Excel import |
