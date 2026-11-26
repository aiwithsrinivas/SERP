# ADR-19: Buyer hub with hidden producer identity; bidding deferred

- **Status:** Accepted in principle by the owner (25-Nov-2026: one buyer hub, producer hidden until a match, quantity rule, district-only location, bidding deferred). The table and RLS details are proposed until the first `mkt` migration is reviewed.
- **Date:** 25-Nov-2026
- **Builds on:** ADR-03 (one public-web project), ADR-05 (permission codes), ADR-08 (trust ladder), ADR-18 (DATABASE_DESIGN is the single source of tables)

## Context

DRDA-supported women's enterprises (SHG units), FPOs and Custom Hiring Centres set up production but then struggle to find buyers. The public site had two separate places a buyer might look: "Source in bulk" (FPO produce, with mandal names and the number of FPOs per crop) and "Buy from SHGs" (small packs, with the producer group's name and mandal).

The owner asked for one buyer-facing page, reachable from every page like a "staff login" link but with no login. It should show what is coming, when, how much and at what quality. It must **not reveal who the producer is**: the DRDA introduces the producer only after an enquiry is matched. This protects producers from being bypassed or approached directly, lets the DRDA combine several small producers into one order, and keeps buyer contacts with the district marketing team.

Owner decisions (25-Nov-2026):

1. **Quantity:** a range in tonnes for expected harvests ("40–60 t expected"), exact tonnes only for stock already in hand ("In stock now: 12 t").
2. **Location before a match:** the district only, as a per-district configuration value rather than a literal.
3. **Bidding** among buyers when demand exceeds supply is a future phase only.

## Decision

1. **One hub, "For buyers"** (`/for-buyers`, prototype page key `buyers`), with tabs Produce (FPO lots) · Products (SHG enterprise products in trade quantities) · Services (job-work, storage, machinery hire), a 12-month supply calendar, and one page per lot (`/for-buyers/{lot-code}`) with a purchase enquiry. The old "Source in bulk" routes redirect into it; "Buy from SHGs" stays for small packs and cross-links. Entry points: a "For buyers" button in the main menu bar of every page (moved from the top strip on 26-Nov-2026 at the owner’s request), a home call-to-action and the Livelihoods menu.
2. **A lot is data** (`mkt.lots`, DATABASE_DESIGN §14.6): generated code (district code · commodity · season year · sequence), kind, stage (`expected` | `stock`), quantity range or exact tonnes (enforced by a check constraint), months, grade, certifications, packing, status. Producers are in a separate internal table (`mkt.lot_producers`).
3. **Producer identity is never public before a match.** The public site reads only `mkt.v_public_lots`, a view without any producer reference, mandal, village or producer count. Its location column follows the district setting `mkt.buyer.reveal_level` (`district` by default, `state` allowed; anything finer needs a new ADR).
4. **Enquiry flow:** Enquiry → Matched (one or more producers, `mkt.lot_matches`; several rows = a combined order) → Introduced (contacts exchanged off-site; RPC checks `mkt.enquiry.reveal` and writes the audit log) → Sample → Order → Delivered. Permission codes: `mkt.lot.read`, `mkt.lot.publish`, `mkt.enquiry.match`, `mkt.enquiry.reveal`, `mkt.cfg` (ROLE_PERMISSION_MATRIX).
5. **The public site stays content-only** (CLAUDE.md principle 10): no buyer login, no prices, no payments, no bidding. The purchase enquiry is a controlled, rate-limited, spam-filtered request like product enquiries and CHC booking requests. By owner decision (OPEN_DECISIONS #33, 25 Nov 2026) it has **no one-time code**: DRDA staff call the buyer back to verify the business before matching. Lots are checked by the APM and approved by the PD before publishing (#32).
6. **Bidding is out of scope.** If it is ever built, it needs:
   - **verified buyer accounts** in a **separate authenticated buyer area** (its own app or route group with its own auth), never inside the content-only district site;
   - **written bidding rules** (sealed or open, reserve price, who accepts a bid, how producers consent);
   - a **legal and regulatory review** of the AP Agricultural Produce Marketing (APMC) framework, **e-NAM** and **GeM**, so that the platform **complements and does not duplicate** them (CLAUDE.md principle 8). Where e-NAM or GeM already provide trading, the platform should link or hand over instead of rebuilding.
   Tracked as OPEN_DECISIONS #31.

## Consequences

- Buyers get one place with honest quantities: ranges stay ranges until the harvest is in hand.
- Producers are protected until the DRDA has checked the buyer; the DRDA can pool small producers for large orders.
- Staff work is explicit and auditable: publishing, matching and revealing are separate permissions.
- Buyers cannot contact a producer directly from the site, which adds a step and staff workload. The DRDA must respond quickly (OPEN_DECISIONS #33 covers buyer verification; #32 covers who verifies quantities before a lot is published).
- The Livelihoods page no longer lists which crops each FPO sells, because that would identify a lot's producer.
- Prototype tests check every buyer-facing page against all LGD mandal and village names and all registry names for the district.

## Implementation notes (buyer hub slice 1, 28-Nov-2026)

- The public read surface is `public_site.buyer_lots` / `buyer_lot` over the security-definer helper `authz.public_buyer_lots`, not a view: `anon` has no usage on schema `mkt` (OPEN_DECISIONS #140). The fixed public column list has no producer, mandal, village, count, note or staff name.
- The purchase enquiry form (Decision 5) is **not built**: CLAUDE.md principle 10 keeps the public site content-only, so buyers contact the DRDA and staff enter the enquiry in the portal. A public form needs the owner's approval (OPEN_DECISIONS #141).
- The checker of a lot cannot publish it, and the last editor cannot check it (OPEN_DECISIONS #143). Matching needs the recorded call-back check (#33, #147).

## References

- DISTRICT_PROJECTS_AND_SERVICES §2.10
- DATABASE_DESIGN §7.1 (`mkt.buyer.reveal_level`), §14.6 (`mkt.lots`, `mkt.lot_producers`, `mkt.lot_matches`, `mkt.enquiries`, `mkt.v_public_lots`)
- PUBLIC_WEBSITE_SITEMAP (For buyers, lot page, top strip)
- ROLE_PERMISSION_MATRIX (buyer hub permission codes)
- OPEN_DECISIONS #31, #32, #33 and assumption 22
