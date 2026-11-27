# PUBLIC WEBSITE SITEMAP

| | |
|---|---|
| **Applies to** | Every district public site, `<district>.[APPROVED_DOMAIN]`, served by one `public-web` app |
| **Locales** | `/te/...` and `/en/...` (default locale per district registry; Telugu proposed) |
| **Rule** | Every page is generated from district data and published content. No page contains district-specific code. |

## 1. Sitemap (simple, task-based)

The public site tells people **what is going on, which schemes exist, whether they are eligible and how to apply**, and how the DRDA helps them start and grow a business (owner direction, 25-Nov-2026). The look and structure are the **approved final design** (OPEN_DECISIONS #21), which replaces Design A. It shows simple public facts with their source (mandals, villages, SHGs, VOs). **Targets, achievement percentages and funding figures never appear on the public site**; they stay in the staff portal and SERP's systems.

```
/{locale}
├── /                         Home (see §2)
├── /for-buyers               For buyers (ADR-19): hero for traders, processors, retailers, exporters, institutions · tabs Produce · Products · Services · "All lots / In stock now / Coming soon" chips · 12-month supply calendar · lot cards (lot code, item, window, quantity, quality, certification, packing, district) · how buying works (4 steps). No login. Linked from the top strip on every page
│   └── /for-buyers/{lot-code} Lot page: lot details · "Producer introduced after a match" · purchase enquiry (organisation, buyer type, email or phone, quantity, delivery place, preferred dates, quality requirements, consent) · what happens next · more lots
│       (Buyer hub slice 1, 28-Nov-2026: read-only. Published lots come from public_site.buyer_lots / buyer_lot; the purchase enquiry form is NOT built: the lot page and the hub show how to contact the DRDA (helpline, DRDA office e-mail, Contact page) with the lot code; OPEN_DECISIONS #141)
├── /products                 Buy from SHGs (small packs): category chips + simple cards (photo, name, producer type · district, price, unit); links to For buyers for bulk
│   └── /products/{slug}      Product page (see "Product pages" below)
├── /source, /source/{crop}   Old "Source in bulk" routes: redirect to /for-buyers (Produce tab) or to the crop's published lot
├── /hire-machinery           Hire farm machinery: one card per machine (rate, centre and mandal, free days this week)
│   └── /hire-machinery/{centre}/{machine}   Two steps: 1. pick a free day · 2. name, mobile, village (LGD), how much, consent → request
├── /schemes                  Schemes for you: the eligibility finder (I am · I want to · my mandal → matching schemes first) or browse by who you are
│   └── /schemes/{slug}       Scheme page: what you get · who can apply · documents you need · how to apply (steps) · where to apply (with the person's mandal) · related schemes · source note (SERP summary or "DRDA to confirm") · Request a call back
├── /training                 Training & jobs: one card per course (named in the RSETI letter)
│   └── /training/{course}    Course page: who can join · what you learn · how to join (steps) · "Tell me when the next batch starts"
├── /stories                  Stories: published stories, or an honest "none yet" · how stories are published (3 steps) · Share your story
├── /district                 Redirects to /contact#mandal (the mandal office finder lives on Contact only)
├── /about                    About us: district profile (LGD facts with source) · DRDA profile · SERP vision & mission (quoted from SERP with source and date) · our team (designations, office numbers only) · who's who (leadership cards)
├── /start-a-business         Start a business: the six-step terraces journey (§2.2) · compare money options (Stree Nidhi, SHG bank linkage, Unnathi, One Family One Entrepreneur) · help along the way (who helps, all free) · request a call back
├── /livelihoods              Livelihoods: FPOs (illustration, cards from the Institution Registry with consent, value chain) · Custom Hiring Centres (3 steps + booking card: pick a machine and a free day; pay at the centre) · Integrated Farming Clusters (crops · livestock · kitchen gardens + cluster list with Livelihood Service Centre status)
├── /projects                 Projects in progress: title, mandal, status in words (Approved → Getting ready → Building → Ready → Working); no amounts; only projects marked public
├── /gallery                  Photos, videos and stories: filter chips (All · Photos · Videos · Stories), a simple lightbox, and a story block; approved photos with caption and credit, drawn placeholders until then
├── /updates                  Announcements · Tenders · News · Events (tabs); each notice has issue date, PDF and last date; closed items move to the archive automatically (GIGW)
├── /contact                  Contact: Helpline 1902 · DRDA office · Grievances (PGRS link-out) · Email · **Find your mandal office** (LGD mandal list → APM office, hours and what is available in that mandal) · request a call back
└── footer only               /accessibility · /policies · /sitemap · /search (GIGW)
```

**Every inner page uses one template (approved design):**
1. a page hero: breadcrumb · eyebrow with icon · one title (the page's only h1, focused when the page opens) · a Telugu line in the English view · a one-line lead · an illustration from the kit or a short fact list (e.g. "Can reach you within 48 hours");
2. long pages (About, scheme pages) get an *On this page* list on the left with a *Call 1902* card;
3. content sections with plain headings, simple cards and source notes ("Sources. …", "Sample", "DRDA to confirm");
4. the *Need help?* band (1902 · PGRS) and the woven footer, the same on every page.

Inner pages have **no KPI tiles, progress bars or status counts**; this is checked automatically in the prototype tests. Scheme and page text is district content (te + en) published through the content workflow. Until approved, it carries a *Sample* label. The site never asks for Aadhaar or bank account numbers.

**Product pages (keep them simple):**
- **Shows:** breadcrumb (Home › Products › Category › Product) · one approved photo · name · one-line description · price per unit · minimum order · when available · producer type (SHG or FPO) and **district only** · one optional note (e.g. natural farming). The group's name, mandal and village are not shown; the DRDA passes the enquiry on and the group calls the buyer (ADR-19).
- **Enquiry:** name, phone and quantity only, plus a consent box. "What happens next": the DRDA checks the enquiry and passes it to the group, the group calls the buyer, and the buyer pays the group directly.
- **Also:** "More from this group" (up to 3).
- **Never:** cart, online payment, ratings or reviews, stock counts, or member names. Listings appear only with the producer group's consent and district approval. The prototype stores only the enquirer's initial and quantity, and the PD gets a "New product enquiry" notification.
- **As built in product catalogue slice 1 (30-Nov-2026):** `/products` lists the district's **published** products (`public_site.products`, DATABASE_DESIGN §10.3) grouped by the configured categories (`public_site.product_categories`), with category chips that jump to each group (anchors, no script) and simple cards (the design's `.scheme-card` with `.pd-price`: category, name, one line, the price per unit as listed or **"Price on request from the DRDA"**, producer type · district). `/products/{slug}` shows the breadcrumb (Home › Buy from SHGs › Category › Product), the details checklist (price, minimum order, availability, "Made by: SHG · district", note), the "group is introduced by the DRDA" card, **How to buy: contact the DRDA** (helpline, published DRDA office e-mail, Contact page) with a link to For buyers for bulk, What happens next and **More in this category** (not "More from this group", which would group one producer's products; OPEN_DECISIONS #324). Drafts, approved, withdrawn, other districts' and unknown slugs are 404. JSON-LD `Product` without an offer. Published product pages are in `sitemap.xml`. Server components only, ISR 300 s with the `public-site:<district>` tag. **No enquiry form** (CLAUDE.md principle 10; OPEN_DECISIONS #141, #326) and no photo upload yet (#327). With no published product the designed "coming soon" state stays. Menu: *Livelihoods → Buy and hire → Buy from SHGs*.

**For buyers (ADR-19, DISTRICT_PROJECTS_AND_SERVICES §2.10):**
- **Entry points:** a highlighted **"For buyers"** button at the end of the main menu bar (and beside *Menu* on phones) on **every page**, marked as the current page on the hub (moved from the Government of AP strip on 26-Nov-2026 at the owner’s request, so buyers see it clearly), a call-to-action band on the home page, and *Livelihoods → Buy and hire*. Mega menus still open on hover.
- **Identity hidden until a match:** no producer name, mandal, village or producer count on the hub, lot pages, old source routes or product pages (checked automatically in the prototype tests against every LGD mandal and village and every registry name). The location is the district only; the level is a per-district setting (`mkt.buyer.reveal_level`, default `district`, or `state`).
- **Quantity rule:** expected lots show a **range in tonnes** ("120–180 t expected"); stock in hand shows **exact tonnes** ("In stock now: 12 t").
- **Plain words:** seasons are written out ("January to March, from Jan 2027"); the calendar uses month abbreviations with full names for screen readers. A crop named in the district's SERP letter carries a *SERP letter* mark; everything else is *Sample* until confirmed.
- **Purchase enquiry:** organisation, buyer type, email or phone, quantity, delivery place, preferred dates, quality requirements, consent. "What happens next": the DRDA checks the enquiry → matches one or more producers (can combine) → introduces the buyer → price, grade and delivery are agreed directly. No payment on the site. The prototype stores the contact masked and raises a "New buyer enquiry" notification.
- **Empty district** (any district with no published lots): a designed empty state with links (how producer organisations work, request a call back, contact the DRDA) and the 4 steps. In the prototype both pilot districts carry clearly labelled *Sample* lots (Vizianagaram added 25 Nov 2026 at the owner's request: mango, cashew, paddy, coconut, jackfruit, ragi; SHG products; grading, storage and a planned ripening unit). They are illustrations until the DRDA sends real lots through the staff template.
- **Bidding** is a future phase only and would need a separate authenticated buyer area (OPEN_DECISIONS #31).
- **As built in buyer hub slice 1 (28-Nov-2026):** `/for-buyers` lists the district's **published** lots grouped by Produce · Products · Services (approved `.byr-lot` cards: code, stage, item, quantity, window, quality, packing, district), the 12-month supply calendar (IST), a "Contact the DRDA" card and How buying works; with no published lot the designed empty state stays. `/for-buyers/{lot-code}` shows the lot details checklist, the "Producer introduced after a match" card, the contact card with the lot code, What happens next and More lots; drafts, withdrawn lots, other districts' lots and unknown codes are 404. Server components only (no script added), ISR 300 s with the `public-site:<district>` cache tag. **No enquiry form** (CLAUDE.md principle 10; the form above waits for the owner, OPEN_DECISIONS #141). Lot pages are not yet in `sitemap.xml`.

**Machinery pages (same pattern as products):**
- **Machinery booking:** the dense 7-day availability grid stays in the **staff portal**. The public site shows "free this week" on each card and day buttons on the machine page; booked days are shown struck through and cannot be picked. Booking request: name, mobile (one-time code on the live site), village from LGD, acres, hours or days, consent. Payment happens at the centre after the work; there is no online payment. Requests reach the District Admin's queue and the CHC manager.

**Scheme and course pages:**
- **Plain language, no figures:** what you get, who can apply, and three numbered steps. Where a scheme comes from a SERP or RSETI letter, the page names the letter. No progress figures, no eligibility calculators, and no document checklists the DRDA cannot vouch for: the office that runs the scheme confirms the details.
- **Service links:** schemes that are really services on this site (machinery, Bazaar) link straight to that page instead of showing a form. A scheme for any eligible family (e.g. NFBS) is marked *Everyone* and appears under every group.
- **Call-back form:** name, mobile, mandal (LGD), consent. It reaches staff as a *Call-back request* or *Training interest* notification for that mandal's APM office, storing only the first initial and last 4 digits of the phone. No promised reply time is shown until the DRDA sets one.
- **Approval:** text is district content (te + en), labelled *Sample* until the DRDA approves it. The site never asks for Aadhaar or bank account numbers.

**Stories and contact:**
- **Stories are never invented or used as placeholders.** Until a real story is approved, the page says "No stories published yet". It explains how publishing works: the DRDA visits and takes **written consent**, the person sees the story first, and they can ask for removal at any time (DPDP).
- **Share your story:** name, mobile, mandal, one line, consent. It reaches the District Admin's content queue as "Story to follow up — take written consent before publishing".
- **Write to us:** topic, mandal, name, mobile, message, consent. It reaches staff as "Message from the public site". Both forms keep only the first initial and last 4 digits of the phone.
- **Complaints** are not handled on the site: they link to PGRS and 1902.
- **No unverified claims:** contact details come from the district registry. The site claims nothing it hasn't confirmed (e.g. whether 1902 is toll-free).

**About and district pages:**
- **No statistics.** The mandal finder lists what a person can use in their mandal, generated from the district's own data. Each line links to its page:
  - "Hire farm machinery: CHC Kurupam" (CHC registry);
  - "Bulk produce from here: Vegetables, Millets, Turmeric" (produce catalogue);
  - "Products made here: …" (product catalogue);
  - "Livelihood Service Centre: Inputs, CHC booking", only if the LSC is operational.
- **Empty mandals:** a mandal with nothing listed says so and points to its APM office.
- **People:** officials appear by designation only, until names and photos are approved.
- **Documents:** reports & documents show an honest empty state until approved documents are published.

**On phones (≤ 760 px):**
- **Top strip:** Government of AP · language · helpline 1902 (text size moves into the browser's own zoom).
- **Header:** emblem + DRDA name; the SERP logo shrinks to an icon on the right.
- **Sticky bar:** *Menu* (`aria-expanded`, Esc closes it and returns focus) · **For buyers** · search. The menu is one list; items with sub-menus open in place with a chevron.
- **Journey:** the terraces become a vertical trail of six small terraces; the step panel opens under the chosen step.
- **Elsewhere:** task tiles become 2 columns; cards and forms stack; the footer becomes two columns.
- **No chat widget or trackers** are drawn by default (the optional contact widget stays off unless the district switches it on).

**Primary navigation (8 items):** *Home* · *About ▾* · *Schemes ▾* · *Start a Business ▾* · *Livelihoods ▾* · *Projects* · *Updates ▾* · *Contact*, plus a highlighted **For buyers** button (26-Nov-2026; *Am I eligible?* stays in the hero, the task tiles, the *Schemes* menu card and the footer). Items with ▾ open a mega menu on hover, on keyboard focus (caret button, Esc closes) or on tap: each link has a tinted icon tile and a one-line description. *Schemes* is a wide menu: *By who you are* (from the audience list) + *All schemes*, *By what you need* (from the scheme categories), and a dark *Not sure which scheme is for you? → Am I eligible?* card. Menus are generated from configuration and the district's data, not written per district.

**Optional pages, off by default.** A district can switch these on in *Site design*; they keep the same simple template:

| Brief item (original prompt) | Where it lives now |
|---|---|
| Home, Products, Training, Contact | Pages above |
| Programmes | *Schemes for you* (plain language; no progress bars) |
| FPOs, Agriculture, Livelihoods, Enterprises | *Source in bulk*, *Hire machinery*, *Products*; optional FPO directory |
| Community Institutions, SHGs, VOs | Optional *Institutions* page (what an SHG/VO is and how to join; no counts) |
| About District, Reports | *Know your district* |
| Achievements, Gallery | *Stories* (consented photos and stories) |
| Data | Optional *Open data* page (published figures and downloads) for districts that want it |

## 2. Home page (approved final design, 25-Nov-2026)

The approved design is "Design 1" with the terraces journey, the FPO / CHC / IFC illustrations and the mega-menu style taken from "Design 2", and a woven footer (OPEN_DECISIONS #21). It replaces Design A (#19, #20). It is the same layout for every district; the district's name, tagline, leaders, facts, schemes, notices and projects come from data.

**Always present:** prototype note → Government of Andhra Pradesh strip (skip link · screen reader access · text size A− A A+ · తెలుగు / English · **For buyers** · helpline 1902) → header: **AP emblem with the DRDA name** (English, Telugu, "District Rural Development Agency") on the left, search in the middle, and a separate **SERP block** on the right ("Working under SERP, Govt. of AP" + logo, linking to serp.ap.gov.in); the emblem and the SERP logo are never side by side → main navigation with mega menus → page → *Need help?* band → footer.

| # | Section | What it shows | Rules |
|---|---|---|---|
| 1 | **Hero** | Dark forest band with hill contours: kicker (the district tagline from Site design), "Grow from a Self Help Group to your own business." with a Telugu line, a short lead, *Find a scheme for me* and *See the 6 steps*, helpline line; slideshow on the right | Slides are the district's uploaded photos (caption = alt text, credit, rights-and-consent confirmed). Until a slide has a photo, a drawn scene from the illustration kit shows with "Approved photo goes here" and a *Sample caption* label. Auto-advance every 6.5 s; pause, previous, next, dots and a 01 / 05 counter; stops on reduced motion. |
| 2 | **What would you like to do?** | Six coloured task tiles: Find a scheme · Am I eligible? · Start a business · Book farm machinery · Tenders · Contact us | Bilingual labels; no mandal picker on the home page. |
| 3 | **Your path: from SHG member to entrepreneur** | Six sunlit isometric terraces climbing to the right (see §2.2) | Configuration: `PD_JOURNEY` (labels, what you get, who helps, where to apply, link). |
| 4 | **Support you can apply for** | Six featured scheme cards with an illustration, category, Telugu name, one line, "For: …" and *Eligibility & how to apply* | Cards come from the scheme list; the drawing and colour per scheme are configuration. |
| 5 | **Notices, tenders and events** | Tabs (Announcements · Tenders · News · Events, with counts): date block, type, date, *Sample*, title, PDF size, last date, "6 days left", place; a dark *Closing soon* list on the right | Only open items on the home page; closed items move to the archive on /updates. |
| 6 | **How rural livelihoods work** | Three cards (FPO · CHC · IFC) with the isometric vignettes, a three-step flow each and a link to the Livelihoods page section | Plain words only. |
| 7 | **District at a glance** | Mandals and villages from LGD, with source; Self Help Groups, SHG members and Village Organisations show **"—" with "DRDA to confirm"** until the DRDA verifies and approves the figures | SERP dashboard reference figures are **not** shown on the public site. A short district line (sample until the DRDA writes it). |
| 8 | **Who's who** | Leadership cards: Chief Minister, Minister, SERP CEO, District Collector, Project Director (name, role, organisation) | Drawn portrait placeholder until an official photo is uploaded in Site design. |
| 9 | **Featured stories + Media** | Three news cards (drawn placeholder, tag, date, *Sample*, title, excerpt) and six media tiles (Photos · Videos · Press releases · Publications · Products · Stories) | Published news with approved photos only in the live site. |

**Section control:** sections 2–9 can be reordered and switched on or off in *Site design*; *Need help?* is locked on. Optional sections (off by default): eligibility finder, "help for people like you", welcome, projects, stories, produce, machinery, District Bazaar. The old mandal list is no longer available on the home page: the mandal office finder is on **Contact only**.

### 2.1 Footer (GIGW)
- A **woven triangle strip** (mango and terracotta) along the top edge of the dark forest footer.
- Emblem tile, DRDA name (English, Telugu), office address (to be confirmed by the DRDA), helpline 1902, and a "Working under SERP …" block with the SERP logo.
- Four link columns: Schemes · Services · About · Help.
- Policy row: Accessibility statement · Privacy policy · Copyright policy · Hyperlinking policy · Terms & conditions · Sitemap · Help. Then *Last updated*, "Content owned and maintained by DRDA <district>", "Visitors are not tracked", and the prototype note.

### 2.2 The six-step journey (terraces)
- Six terraces: Join a Self Help Group → Save and build credit → Choose your business → Learn the skills → Get a loan → Sell and grow. Each label is a numbered pill above its terrace.
- **Choosing a step** (click, tap, or arrow keys / Home / End on a step): the pill turns dark with a mango number, the terrace gets a mango rim, terraces already passed get **gold stepping stones**, earlier numbers become ticks, and the **"You · మీరు" figure** hops to the chosen terrace.
- **Panel under the scene:** step number, title (with Telugu), one-line summary, *What you get*, *Who helps you*, *Where to apply* with a button to the right page, *Previous* / *Next: <step>* and a six-segment meter.
- **Read all six steps as text** (a native disclosure) gives the whole path as a list for screen readers and low-end phones.
- On phones the scene becomes a vertical trail of six small terraces, with the panel opening under the chosen step.

### 2.3 Inner pages (same visual system)
| Page | Sections |
|---|---|
| About | District profile (sample text · LGD facts · "—" for SHG figures) · DRDA profile (four areas + how SHG → VO → Mandal Samakhya → DRDA → SERP fit together) · SERP vision & mission (quoted verbatim, with source) · Our team (designations, "To be added" numbers) · Who's who |
| Schemes | Dark eligibility finder (*I am* · *I want to* → schemes that may fit, guidance only) · browse by who you are (illustrated cards with counts) · category chips · scheme grid with *Clear filters* |
| Scheme page | Hero with key facts · What you get · Who can apply · Documents (each "DRDA to confirm") · How to apply (numbered steps with who helps) · Where to apply · Related schemes · Request a call back (name, mobile, topic, best time, consent; **no Aadhaar or bank fields**) |
| Start a Business | Journey · compare money options (table on desktop, cards on phones) · help along the way · call back |
| Livelihoods | FPO · CHC (booking card: machine, free day in a 2-week calendar, booked/closed days disabled, name, mobile, "pay at the centre"; nothing is sent in the prototype) · IFC |
| Projects | Stage key (Approved → Getting ready → Building → Ready → Working) · stage chips · type and mandal filters · cards with a stage rail; no amounts |
| Updates | Closing soon in the hero · tabs (deep link from menus, e.g. *Tenders*) · archive table of closed notices |
| Gallery | Filter chips · photo/video grid · lightbox · story block |
| Contact | Helpline · DRDA office · PGRS · Email · mandal office finder · call back |
| For buyers (/for-buyers) | Hero with three facts (no login or fees · producer introduced after a match · large orders welcome) · tabs Produce / Products / Services with counts (arrow keys move between tabs) · stage chips · 12-month supply calendar (scrolls sideways inside its box on phones) · lot cards · how buying works · designed empty state |
| Lot page (/for-buyers/{lot-code}) | Hero with quantity, window and district · Lot details checklist with the *SERP letter* or *Sample* mark · "Producer introduced after a match" card · purchase enquiry · What happens next (4 steps) · More lots |
| Buy from SHGs (/products) | Hero with the market-stall art · category chips with counts · product cards (drawing, category, name, one line, the group's listed price per unit, producer type · district) · "How buying works" (3 steps) · designed empty state when the district lists no products |
| Product page | Hero with key facts (price per unit as listed, minimum order, availability) · Details (checklist + "the group is introduced after your enquiry" card with a link to For buyers) · Send an enquiry (name, phone, quantity, consent; no cart or payment) · What happens next · More from this group |
| Hire farm machinery (/hire-machinery) | Hero with the CHC art · three steps · one section per Custom Hiring Centre with machine cards (centre's rate, free days this week) · designed empty state that points to the Livelihoods explainer and the mandal office |
| Machine page | Hero with rate, mandal and "pay at the centre" · booking card in the Livelihoods style: free days for the next week (booked days disabled) · name, mobile (one-time code on the live site), village from LGD, hours / acres / days, consent · What happens next |
| Training & jobs (/training) · Course page | Course cards (from the RSETI letter) and three steps · course page: who can join, where, source · What you learn · How to join · "Tell me when the next batch starts" (call-back pattern) |
| Stories | Approved stories as news cards, or a designed "No stories published yet" state · How stories are published (consent first, removal at any time) · Share your story |

All public pages, including these, use the same v4 visual system: there are no older-style pages left. The district's own services (products, the *For buyers* hub, machinery) appear in the *Livelihoods* menu ("Buy and hire", with up to two "in season now" produce links that open the crop's lot) and on the Livelihoods page only when the district's registries have them; the home tile *Book farm machinery* opens the booking page when the district has Custom Hiring Centres, otherwise the Livelihoods explainer. *Training & jobs* sits under *Schemes*, and *Stories* under *Updates*. Optional home sections (produce, machinery, District Bazaar, stories) use the same cards.

## 3. Data rules for public pages

| Content | Source | Shown when |
|---|---|---|
| Statistics | `analytics.published_figures` | Published. Each has a source note and as-of date. |
| Reference figures (SERP) | `analytics.published_figures` with `source = SERP` | Only if allowed by policy (OPEN_DECISIONS #9), always labelled "Source: SERP AP, as of <date>" |
| Pages, news, stories, gallery | `content.*` | `status = published` |
| Products | `public_site.products` / `public_site.product` over `content.products` (no producer link or consent column; DATABASE_DESIGN §10.3) | `status = published` (needs producer type and recorded consent), site switched on |
| Buyer lots | `public_site.buyer_lots` / `public_site.buyer_lot` through `authz.public_buyer_lots` (no producer columns; OPEN_DECISIONS #140) | `status = published` in `mkt.lots`; location to the district's `mkt.buyer.reveal_level` |
| FPO / enterprise profiles | `fpo.fpos` / `liv.enterprises` via public views | `is_public = true` and approved |
| Personal data | — | **Never**, except consented story subjects (first name, village, photo) |

## 4. What is deliberately NOT on public sites

No login, no AI chat, no API, no automations, no cart or payments, no third-party trackers. **Exception: controlled service requests** (CHC booking requests and product enquiries, OTP-verified; purchase enquiries on buyer lots, verified by a DRDA call-back instead of a code per OPEN_DECISIONS #33) that are rate-limited and minimal-data (DISTRICT_PROJECTS_AND_SERVICES §2.7). The other optional add-on is a **contact widget** per district (WhatsApp click-to-chat / phone / other ID), configured in the portal (*Public Website Manager → Widgets*). Default: off. See PLATFORM_CONTROL_INTEGRATIONS_AI §5.

## 5. SEO, performance and compliance

- Static generation per district and locale, revalidated by tag when content or figures are published.
- `sitemap.xml` per hostname (generated from the district's published pages and mandals) · `robots.txt` per hostname (staging: `noindex`).
- Metadata: title template "<Page> | DRDA <District>", Open Graph images generated per page, `hreflang` te/en, JSON-LD (`GovernmentOrganization`, `Article`, `Product` without price/offer, `BreadcrumbList`).
- Images: responsive `next/image`, AVIF/WebP, lazy-loaded below the fold, with a size budget per page.
- Performance budget: LCP < 2.5 s, CLS < 0.1, JS < 150 KB on the home page.
- GIGW 3.0 checklist and WCAG 2.1 AA audit before go-live.
