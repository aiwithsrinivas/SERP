# Release note: SHG product catalogue, slice 1

- **Date:** 30-Nov-2026
- **Environment:** local only (PGlite stand-in, ADR-20/22). Not deployed; no remote migration has run.
- **Hosted steps at release (lead, OPEN_DECISIONS #333):** apply `20261130600000_content_products.sql`,
  `20261130600100_portal_products_rpc.sql` and `20261130600200_public_site_products.sql`; run the regenerated seed
  `supabase/seed/00_platform_catalogue.sql` (adds the setting `public_site.product_categories`, insert-if-missing); then load
  the DRDA batch again with `node tools/drda-data/apply/apply.mjs --load --dry-run` and `--load` (its new step 9 adds the
  80 Vizianagaram products as **drafts**; the load is idempotent and keeps rows users have changed). No exposed-schema
  change (`portal` and `public_site` are already exposed; `content` stays unexposed). Nothing is published by any step.

## What is in this release

**For DRDA staff**
- **Public website → Products**: products made by SHGs, FPOs and VOs, grouped by category, with search, status and
  producer filters, cards or table. *Add product* with English and Telugu side by side.
- **Nothing is pre-filled.** Price, unit, minimum order and availability start empty; without a price the public page says
  *Price on request from the DRDA*.
- **The producer group is internal.** Choose the producer type (SHG, FPO, VO) or link the group from the Institution
  Registry; record the date the group agreed to be listed. A product cannot be sent for review without both.
- **Same workflow as other website content:** send for review → PD approves or sends back → District Admin publishes or
  withdraws. Products appear in the Approval queue, the overview counts, history and preview.
- **The DRDA's list of 80 products** (Vizianagaram, 26-11-2026) is ready as drafts once the lead loads the batch: names
  exactly as the DRDA wrote them, a category for each, obvious Telugu names marked as working translations. The DRDA adds
  units, prices, producer type and consent before anything goes live (OPEN_DECISIONS #328–#332).
- No photo upload yet (#327).

**For the public**
- **Buy from SHGs** (`/products`, *Livelihoods → Buy and hire*): published products by category, with the price as the group
  lists it or *Price on request from the DRDA*, and *SHG · district* (never the group's name or village).
- **Product page** (`/products/{slug}`): details, how to buy (contact the DRDA by helpline or e-mail; no order form, cart or
  payment), For buyers for bulk orders. Drafts and other districts' products are not found (404).
- Designed "coming soon" state while a district has no published product. No script added (JS budget unchanged).

## Technical
- `content.products` (DATABASE_DESIGN §10.3) with the shared workflow guard, rule triggers (configured category, producer
  type matches the linked group, image of the same district), RLS by `content.page.*` / `content.publish`, anon column
  grants without the producer link or consent. `mkt.lots.product_id` gets its foreign key (#145).
- `portal.product_*` (7, security invoker) and `public_site.product_categories / products / product` (anon only).
- pgTAP 300–304; Vitest (portal product form and view, public look and contract, local stack, DRDA load); Playwright portal
  `products.spec.ts`, public `products.spec.ts`, and the hand-off run `playwright.handoff.config.ts`.
- Not built: the "Scheme facts" box on scheme pages (catalogue facts have no publication state; #335).
