# DISTRICT PROJECTS, FUNDS, DEADLINES & SERVICES

| | |
|---|---|
| **Status** | Phase 0, proposed (24-Nov-2026) |
| **Why** | Districts receive sanctions and instructions from SERP (letters, circulars, portal approvals), but **everything after the sanction runs on paper**: who does what, by when, where the money is, whether the asset works, and what to report back. |
| **Worked example** | SERP Lr.No.SERP/680/2025-DIR-NRLM-SERP dt. 14-11-2026: Innovation Fund Line C1.2, ₹4.73 Cr for 12 FPO-led farm interventions in 7 districts. **Parvathipuram Manyam: Pachipenta maize procurement & processing unit ₹40 L · Komarada vegetable aggregation centre ₹40 L · Seethampeta pineapple processing & marketing ₹50 L.** The letter requires DPRs, Gramanidhi uploads by mandal logins, PD approval, and submission to the CEO **within one week**. |

---

## 1. Where districts are struggling (assessment)

| Pain | What it looks like today | Consequence |
|---|---|---|
| **Too many programmes** | Dozens of schemes, missions and one-off projects, each with its own formats, sent by letter, email and WhatsApp | Staff can't see everything they are responsible for in one place |
| **No tracking after sanction** | Sanction letters sit in files. Progress lives in people's heads and Excel sheets. | Delays surface only at review meetings |
| **Deadlines in prose** | "Within one week from receipt" is buried in paragraph 9 of a PDF | Missed deadlines, last-minute scrambles |
| **No reminders or escalation** | Follow-up depends on phone calls | Nothing moves unless someone chases it |
| **Money is invisible** | Releases SERP → ZS → FPO, expenditure and utilisation certificates tracked on paper | Idle funds, late UCs, audit queries |
| **Due diligence on paper** | Checking an FPO's certificates, accounts and resolutions means collecting files | Slow approvals, risk of ineligible beneficiaries |
| **Assets disappear from view** | Once a unit or CHC is "grounded", nobody tracks whether it is used or earning | Grounded ≠ working. Outcomes unknown. |
| **The same data asked again and again** | SERP, the Collector and the Ministry ask for the same figures in different formats | Repeated manual compilation |
| **No support channel** | Field staff with questions call whoever they know | Inconsistent answers, no record |
| **Documentation scattered** | DPRs, MoUs, bills and photos in personal phones and folders | Lost evidence, audit trouble |
| **Central systems don't cover district needs** | Waiting for TCS / central portals for district-specific fields | Districts stuck. Work goes back to paper. |

## 2. What the platform adds (all inside the staff portal)

### 2.1 Circulars & Deadlines (letter → action items)
- Upload or forward a SERP letter (PDF). It is stored with its number, date, subject and sender.
- The **"Circular to Tasks" AI agent** (AI Studio) proposes the action items, owners and deadlines found in the letter. For the example letter: prepare DPRs; record technical and financial details; record market linkages; mandal upload to Gramanidhi; PD approval in Gramanidhi; submit DPRs to the CEO. **Deadline: one week from receipt.** A person confirms them before they become tasks.
- Each action becomes a **task** with owner, due date, reminders and escalation, linked back to the paragraph it came from.

### 2.2 District Projects (district-owned, no central dependency)

| Element | Design |
|---|---|
| **Project types** | Configured by the district or shared from the State template library: e.g. Vegetable Aggregation Centre, Maize Procurement & Processing Unit, Pineapple Processing Unit, Agri Model Plot, CHC, Community Tourism. Each type defines **its own fields, stages, required documents, fund tranches, indicators and public-showcase settings**. |
| **Project record** | Sanction reference (letter no., date, PDF), fund line (e.g. Innovation Fund C1.2), sanctioned amount, mandal (LGD), implementing body (ZS / MS), beneficiary institution (FPO from the Institution Registry), **Gramanidhi proposal ID and status** (reference only) |
| **Stages** | Default: Sanctioned → Funds released to ZS → FPO identified → Due diligence → DPR approved → Agreement / MoU → Procurement & works → Installed (grounded) → Operating → Outcomes. Districts can add, rename or skip stages per project type. |
| **District-defined fields** | Built in the form builder (e.g. capacity MT/day, cold storage, commodities, villages covered, farmers linked, daily inflow, price paid, sales). Validated and saved in the central database under the district's `district_id`. Frequently used fields feed indicators. |
| **Template sharing** | A district can publish its project type to the **State template library**, so ASR and Sri Sathya Sai (same activity in the same letter) reuse it instead of inventing their own |
| **No duplication of central data** | Gramanidhi remains the system of record for proposals and budget approval. We store its **reference and status** only. A connector updates status automatically when SERP provides access. |

### 2.3 FPO due diligence (automatic)
When an FPO is selected, its Institution Registry record is checked against the project type's rules: incorporation certificate, GST, FSSAI (for food processing), audited accounts (last FY), board resolution for the project, shareholders from the target mandal, active status, no overdue compliance. The result is **Eligible / Eligible with gaps / Not eligible**, with each gap becoming a task. The PD approves with the evidence in view.

### 2.4 Fund tracking (a tracking ledger, not an accounting system)

```
Sanctioned → Released (SERP → ZS: date, UTR) → Transferred in tranches (ZS → FPO, tied to milestones)
→ Expenditure entries (bill, photo, GPS) → Utilisation certificate → next tranche → Closed
```
- Per project: sanctioned, released, transferred, spent, balance, and UC status.
- **Alerts:** idle funds (released and not transferred for N days), tranche due, UC due or overdue, spend over the tranche amount.
- Payments still happen through banks, PFMS and CBO accounting. The ledger records references (UTR, bill numbers) and evidence.

### 2.5 Tasks, schedules, reminders, escalation
- Every task: owner, due date, linked project/circular/institution, checklist, attachments, comments.
- **Reminders** before the due date (configurable, e.g. 3 days and 1 day), **escalation** to the supervisor when overdue (APM → DPM → PD), and a **daily digest**.
- Channels: in-app and browser first, then email, then SMS/WhatsApp once providers are approved. Quiet hours respected.
- A **district calendar** shows deadlines, meetings, trainings, review dates and CHC bookings.

### 2.6 Assets & outcomes (grounded ≠ working)
- Each project's assets (machines, buildings, equipment) are registered with photos and location.
- **Operating reports** (monthly, by form): volumes procured, farmers served, prices, sales, revenue, downtime.
- Indicators: utilisation, income generated, farmers benefited, per-rupee outcomes. Shown on dashboards and (if approved) on the public site as success stories.

### 2.7 Custom Hiring Centre (CHC) services, including public booking
- **CHC manager (portal / field app):** implements (type, photo, specification, rate per hour/acre set by the CHC committee, condition), an availability calendar, booking confirmations, usage log, maintenance, revenue.
- **Public site:** list of CHCs, implements, rates and **free slots**. A farmer sends a **booking request** (name, phone, village, implement, date, acres), verified by **phone OTP**. The CHC manager confirms or reschedules, and the farmer gets an SMS/WhatsApp confirmation. **Payment is offline** (cash/UPI at the CHC). No online payments, no user accounts.
- **District view:** utilisation per implement, idle machines, revenue, villages served.

> **Change to an earlier rule:** public sites remain content-only **except for controlled service requests** (CHC bookings, product enquiries): OTP-verified, rate-limited, captcha-protected, minimal personal data, auto-deleted after the retention period.

### 2.8 Support desk & knowledge base
- **Help requests** from staff and CRPs (category, project, screenshot), routed to the district admin or module owner, with response-time tracking.
- Repeated questions become **Knowledge Base articles** (Telugu + English). The "How do I…?" AI assistant answers from published articles.

### 2.9 Reports for SERP without re-compiling
- **Report templates** that match SERP's formats (e.g. "Innovation Fund C1.2 status": project, FPO, stage, funds, Gramanidhi status, DPR date). Generated in one click, as Excel or PDF.
- The **State view** shows every district's projects under the same fund line side by side.

### 2.10 Produce, supply & buyer linkage ("For buyers")

**Pain:** districts and FPOs produce large volumes (maize, vegetables, pineapple, cashew, millets, turmeric, honey, forest produce…), but **nobody can say how much, of what quality, available when and where**. Buyers and exporters can't find them, and processed products and raw produce are sold through middlemen at low prices.

| Layer | Design |
|---|---|
| **Supply consolidation** | A commodity register per district: commodity, variety, mandal/village (LGD), FPOs and SHGs producing, area, **expected volume per season**, harvest window, grade/quality, certifications (organic/PGS, GI), storage, current stock. Built from **existing data flows**, not new surveys: CRP crop updates (field app), FPO procurement records, aggregation-centre operating reports (projects), FPO business plans, and, with approval, AP e-Crop data and Agmarknet/eNAM prices via connectors. Each figure carries its source and trust level. |
| **Supply calendar** | Month-by-month view of what is harvested where. This lets buyers and the district plan procurement, and lets aggregation centres plan capacity. |
| **Buyer-facing hub: "For buyers" (public site, ADR-19)** | One place for buyers (traders, processors, retailers, exporters, institutions), reached from a **"For buyers" link in the top utility bar of every page** (like a staff-login link, but with **no login behind it**), a home-page call-to-action and the *Livelihoods* menu. Three tabs: **Produce** (FPO lots) · **Products** (SHG enterprise products in trade quantities) · **Services** (cleaning/grading, storage, ripening/processing job-work, and machinery hire, which links to the existing *Hire farm machinery* page). A **12-month supply calendar** shows what is available when. Each **lot** shows a generated lot code (district code · commodity · season year · sequence, e.g. `PVM-MAI-26-01`), item and variety, availability window, quantity, quality/grade, certifications, packing and **location to the district only**. The old "Source in bulk" list and produce pages fold into the hub; their links land on the hub or on the matching lot, so there is one buyer catalogue. The small-pack *Buy from SHGs* catalogue stays for retail customers and cross-links to the hub. |
| **Producer identity is hidden until a match** | Buyer-facing pages **never** show the producer's name, mandal, village or the number of producers behind a lot (this replaces the earlier "supplying FPOs (approved public profiles)"). The DRDA checks each enquiry, matches it with **one or more producers**, and only then **introduces** the buyer and producer (contact shared off-site). The DRDA can **combine several producers** to fill one large order. The location level shown before a match is a **per-district setting** (`core.settings` key `mkt.buyer.reveal_level`: `district` by default, or `state`), changed by holders of `mkt.cfg`; finer levels (mandal, village) would need a new ADR. Product pages in *Buy from SHGs* follow the same rule (producer type and district only). |
| **Quantity rule** | **Expected** harvests or production show a **range in tonnes** ("120–180 t expected", optionally "per week/month"); **stock already in hand** shows **exact tonnes** ("In stock now: 12 t"). Who verifies a stock figure before a lot is published is an open decision (OPEN_DECISIONS #32); buyer verification is #33. |
| **Purchase enquiry** | On each lot page: organisation, buyer type, email or phone, quantity needed, delivery place, preferred dates, quality requirements and a consent box. "What happens next": the DRDA checks the enquiry → matches one or more producers → introduces you → you agree price, grade and delivery directly. **The site takes no payments.** On the live site the enquiry is email/OTP-verified and rate-limited; the contact is stored masked in lists and visible only to the district marketing team. |
| **Buyer registry & trade leads** | Buyers (processors, retailers, institutional, exporters, government procurement) and a **lead pipeline**: Enquiry → Matched to FPOs → Sample sent → Negotiation → Order → Delivered → Repeat. Owners, follow-up reminders, and value of business generated. Matchmaking suggests FPOs by commodity, volume, season and certification. **Lot enquiries** run through the same pipeline view with their own steps: **Enquiry → Matched** (pick one or more producers, `mkt.enquiry.match`) **→ Introduced** (identity revealed to that buyer, `mkt.enquiry.reveal`) **→ Sample → Order → Delivered**. Staff see the hidden producers of every lot in *Produce & buyers → Buyer lots* and publish or unpublish lots with `mkt.lot.publish`. A new lot enquiry raises a staff notification. |
| **Future phase: bidding (not built)** | When demand exceeds supply, buyers could bid on a lot. That needs **verified buyer accounts in a separate authenticated buyer area** (the public site stays content-only), bidding rules, and a legal/regulatory review (APMC Act, e-NAM, GeM; complement, don't duplicate). Out of scope now (ADR-19, OPEN_DECISIONS #31). |
| **Export readiness** | Per FPO: IEC, APEDA registration (RCMC), FSSAI, GST, lab test reports, phytosanitary and packhouse capability, organic/PGS certificates. Gaps become tasks, and readiness rolls up into a district "export-ready supply" view. Actual export documentation stays with the exporter and the relevant authorities. |
| **Outcomes** | Value of sales linked through the platform, price realised vs mandi price, farmers benefited, repeat buyers. These feed the district dashboard and (when approved) public success stories. |
| **State view** | SERP sees consolidated supply across districts (e.g. total maize surplus in the north coastal districts), useful for state-level buyer meets and MoUs. |

**Data rules:** public pages show **quantity ranges (expected) or exact stock tonnes, and aggregates**, never individual farmers, producer names, mandals, villages or producer counts. Producer references on a lot are internal and never leave the staff portal before the *Introduced* step. Buyer contact details are restricted to the district's marketing team. Enquiries are retained per policy.

### 2.11 Implementing partners: map any project or activity, and route their updates to the PD

**Why:** SERP works through MoU partners (WASSAN, Kalgudi, BREDS, VJF, Heifer International, Digital Green, Vrutti), vendors (e.g. Uday Aqua Connect for CAS-Murrel), government agencies in convergence (Forest Department/DFOs, APSGDCFL/Animal Husbandry, RSETIs) and others. Today their progress reaches the PD as letters and spreadsheets months later (see SERP-589/2026 asking for 12 months of reports at once).

| Element | Design |
|---|---|
| **Partner registry** | Organisation, type (**MoU partner / vendor / government agency (convergence) / other**), MoU or work-order reference and dates, scope, contact persons, districts covered. State-level registry: SERP adds a partner once and every district can use it. |
| **Mapping (optional)** | Any **project, scheme unit, IFC cluster, FPO or CHC** can be mapped to **one implementing partner, several, or none** ("district team"). Each mapping has a role (implementing / technical support / supplier / convergence), deliverables, start–end dates and fee terms. Changing a mapping is audited. |
| **Partner access (limited)** | Partner staff get a **partner login** that shows **only the items mapped to their organisation**, in the mapped districts. They can submit **updates**: progress text, stage moves, quantities, photos/GPS, documents, monthly work logs. They **cannot** see anything else (enforced by RLS on the assignment). |
| **Update flow** | Partner submits → (if required) **FPO/beneficiary confirmation** → lands in the **PD's (and DPM's) review queue** with a notification → **Accept** (stage and figures update; audit) or **Return with comment** (partner notified) |
| **Reminders** | Monthly work-log reminders to partners. Escalation to the PD when a partner misses an update. A "stale" flag when a mapped item has no update for N days. |
| **Performance** | Per partner and district: updates on time, accepted vs. returned, milestones met, units completed (e.g. CAS-Murrel funnel), beneficiary issues. This feeds the PD's **continuation / fee recommendation** to SERP. Next year's "12 months of reports" becomes a one-click export. |
| **Not mapped** | Items with no partner work exactly as before (district team updates them). |

## 3. Data model

The tables for this document live in **DATABASE_DESIGN §14**, the single source, reconciled on 25-Nov-2026 under ADR-17 and ADR-18:

| Feature (this doc) | Tables |
|---|---|
| District Projects, funds, assets & outcomes, due diligence (§2.2–2.4, 2.6) | `proj.*` (§14.1). Stage and fund movements are `proj.events`; assets are `proj.units` |
| Circulars & deadlines (§2.1) | `docs.circulars`, `docs.circular_actions` (§14.2) |
| Tasks, schedules, reminders, escalation (§2.5) | `work.*` (§8.1) |
| CHC services and public booking (§2.7) | `chc.*` (§14.4) |
| IFC clusters and LSCs | `ifc.*` (§14.5) |
| Support desk (§2.8) | `support.*` (§14.7) |
| Produce, supply & buyers (§2.10) | `mkt.*` (§14.6) |
| Implementing partners (§2.11) | `part.*` (§14.3). Mapping = `proj.assignments`; updates = `proj.events` pending review |

All tables follow the standard rules: `district_id`, RLS, audit, documents in private storage.

## 4. Screens

**Portal:** Projects (list, board by stage, map) · Project record (Overview · Due diligence · Fields · Funds · Tasks & reminders · Documents · Assets & outcomes · Timeline) · New project (pick a type or a template) · Circulars & deadlines · Calendar · Funds overview · CHC management (implements, calendar, bookings) · Support desk · SERP report templates.
**Public:** CHC page (implements, rates, availability, booking request) · "For buyers" hub (Produce · Products · Services tabs, 12-month supply calendar, lot cards) and lot page with purchase enquiry; producer identity hidden until the DRDA introduces the buyer (§2.10, ADR-19) · project success stories (approved only).
**Portal (Produce & buyers):** supply calendar · reveal-level setting · Buyer lots (staff see the hidden producers; the APM marks a lot *checked* with `mkt.lot.check`, then the PD publishes it with `mkt.lot.publish`; an unchecked lot cannot be published, OPEN_DECISIONS #32) · Lot enquiries (Enquiry → Matched → Introduced → Sample → Order → Delivered) · commodity register · trade leads · export readiness.

## 5. What this will and won't solve (to set expectations honestly)

| Will solve | Won't solve on its own |
|---|---|
| One place for every district project, task, deadline and document | **Data entry discipline:** if staff don't update it, it can't track it. Field app + reminders + supervisor dashboards reduce this, but adoption needs PD backing. |
| Automatic reminders, escalations and digests | **Central approvals:** Gramanidhi, SERP and banks still approve and pay. We track and remind, but we can't approve on their behalf. |
| Fund visibility from sanction to UC | **Actual payments and accounting:** stay in banks, PFMS and CBO accounts (no duplication, by design) |
| FPO due diligence with evidence | **Missing source data:** if an FPO has no audited accounts, the platform shows the gap but can't create the document |
| District-specific fields and project types without waiting for TCS | **Integration with central systems:** possible only with SERP/TCS approval and access |
| CHC booking for farmers | **Connectivity:** offline-first app helps, but some steps need a network |
| Repeated reports generated in one click | **Policy decisions:** what to fund, which FPO to choose remain people's decisions |
