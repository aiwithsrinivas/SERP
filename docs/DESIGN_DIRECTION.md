# DESIGN DIRECTION: public district websites and staff portal

| | |
|---|---|
| **Status** | Phase 0: proposed visual and UX direction, for review before the design system (Phase 1) is built |
| **Inputs** | The SERP AP portal (do **not** replicate) · the existing Manyam prototype `drdamanyam.vercel.app` (example only) · established public-sector design systems and data-communication practice |
| **Goal** | Professional, credible and striking, easy to navigate on a ₹8,000 Android phone, Telugu-first, and the same template for all 28 districts |

---

## 1. What we learn from the existing Manyam prototype

**Keep (good ideas)**
- A clear government header with district identity, a Telugu toggle and helplines always visible.
- **Schemes grouped by audience** (Women & SHG · Farmers · Youth & Skills · Entrepreneurs · Tribal Welfare). This is citizen-centred and better than an alphabetical list.
- **Success stories with before/after income**: concrete and human.
- **Value-chain snapshot** (procured → processed → sold → profit): a strong storytelling pattern for FPOs and enterprises.
- An FPO directory as a searchable table.
- A "Need help?" block that links to grievance channels.

**Fix**

| Issue seen | Why it matters | Our approach |
|---|---|---|
| Numbers conflict across pages and with SERP (SHGs 19,918 vs 19,973; VOs 567 vs 119 vs 630; population 1.99 L vs 9.25 L) | Destroys credibility in front of SERP | Every number comes from the Indicator Registry, with source, date and trust badge |
| FPO list includes Bobbili (a Vizianagaram mandal), lists Gummalakshmipuram twice, and misses Balijipeta and Palakonda | Looks fabricated | Directories are generated from the geography master. No hand-typed lists. |
| Many sections are blank in a full-page capture (content appears only on scroll animation) | Breaks SEO, print, screen readers, slow phones | Server-rendered content. Motion is optional enhancement only, respecting `prefers-reduced-motion`. |
| Large saturated colour bands (teal, magenta, green, red) on every section | Visual noise. Hard to scan. | Calm neutral canvas. Colour reserved for meaning (status, category, district accent). |
| Cart and wishlist icons in the header ("Manyam Mart") | Implies e-commerce, which is out of scope and has payment/compliance implications | "District Bazaar" catalogue with an enquiry button (call / WhatsApp / form) |
| Political leadership photo block directly below the hero | Policy-sensitive. Pushes service content down. | "Who's Who" page plus a small leadership strip lower on the home page, using approved photos only (OPEN_DECISIONS #8) |
| Charts without sources or dates | No accountability | Every chart has a source line, an as-of date and a CSV download |

---

## 2. Reference sources (principles to adopt, not designs to copy)

| Source | What we take |
|---|---|
| **GIGW 3.0** (Guidelines for Indian Government Websites, MeitY) | **Mandatory compliance checklist**: accessibility, bilingual content, sitemap, last-updated stamps, content policies, feedback channel, security audit. A must for a `.gov.in` site. |
| **UX4G** (Government of India design system, NeGD) | Indian-government-native components and patterns. Keeps us familiar to officials and acceptable to State IT. |
| **S3WaaS** (NIC district-website platform) | Conventions every Indian district site has: Who's Who, notices, tenders, documents, helplines. We add the **livelihood intelligence** that S3WaaS lacks. |
| **GOV.UK Design System** | Task-first navigation, plain language, "one thing per page" forms, outstanding accessibility. Basis for the portal's form patterns. |
| **US Web Design System (USWDS)** | Government identity banner, clear type scale, utility-first tokens |
| **Singapore government sites (Isomer-style)** | Modern, clean hero with quick links to the top citizen tasks. A light, confident look. |
| **Our World in Data / UK ONS** | Every chart has a source, an as-of date and downloadable data. Annotations that explain the number. |
| **NITI Aayog SDG India Index dashboard** | District and state comparison with a choropleth map as navigation |
| **Behance / Dribbble** (search: *government portal redesign*, *NGO impact dashboard*, *agritech dashboard*, *rural marketplace UI*) | Visual polish only: card treatments, illustration style, photography framing. Every borrowed idea is re-implemented in our own design system. |
| **Mobbin** (website sections, studied 25-Nov-2026): help-centre heroes with search and topic chips, task cards, two-column arrowed lists, non-profit impact stories, multi-column footers | Patterns only, rebuilt from our own components and tokens; nothing is copied. Informed the public site's search-first hero, arrowed lists, stories section and five-column GIGW footer (PUBLIC_WEBSITE_SITEMAP §2). Playful illustration, partner-logo walls and autoplay video were rejected. |
| **Owner-provided reference: ESTAGE HQ admin UI** (screenshots 19–20 Nov 2026) | **Primary reference for the portal and dashboards** (§4–§5): dark, calm, data-dense, Inter type, blue primary, grouped sidebar, ⌘K search, KPI tiles, funnel cards, detail-page timeline, step-by-step setup wizards. We adopt the *style and patterns* in our own components. No ESTAGE branding or assets. |

---

## 3. Design concept: "From village to district"

The site is organised around **places** and **people**, not departments.

```
┌──────────────────────────────────────────────────────────────────────────┐
│ Govt of AP · DRDA Vizianagaram        తెలుగు | EN   A- A A+   ☎ 1902      │  identity bar
├──────────────────────────────────────────────────────────────────────────┤
│ [logo] DRDA Vizianagaram     Programmes  Institutions  Livelihoods       │
│                              FPOs  Bazaar  Stories  Data  About   [Search]│
├──────────────────────────────────────────────────────────────────────────┤
│  HERO (real field photograph, calm overlay)                              │
│  "Women-led livelihoods across <N> mandals"           ┌─────────────────┐ │
│  [Find a scheme for me ▸]   [Explore the data ▸]      │ <NN,NNN> SHGs   │ │
│                                                       │ ⓘ SERP · Nov-26 │ │
│                                                       └─────────────────┘ │
├──────────────────────────────────────────────────────────────────────────┤
│  I AM A…   [Woman / SHG member] [Farmer] [Youth] [Entrepreneur] [Buyer]  │  audience entry
├──────────────────────────────────────────────────────────────────────────┤
│  DISTRICT AT A GLANCE                    │  MANDAL MAP (choropleth)      │
│  KPI tiles, each with source + date      │  tap a mandal → mandal page   │
├──────────────────────────────────────────────────────────────────────────┤
│  WHAT'S WORKING: impact stories (before → after income, scheme, mandal)  │
├──────────────────────────────────────────────────────────────────────────┤
│  DISTRICT BAZAAR: products by SHGs/FPOs, maker profile, [Enquire]        │
├──────────────────────────────────────────────────────────────────────────┤
│  FPOs & VALUE CHAINS: procured → processed → sold, per FPO               │
├──────────────────────────────────────────────────────────────────────────┤
│  NEWS · EVENTS · TRAINING      │   DOCUMENTS & REPORTS (PDF, dated)      │
├──────────────────────────────────────────────────────────────────────────┤
│  Need help?  PGRS · 1902 IVRS · DRDA office (link-outs, no duplication)  │
├──────────────────────────────────────────────────────────────────────────┤
│  Footer: contact · sitemap · accessibility · policies · last updated     │
└──────────────────────────────────────────────────────────────────────────┘
```
*(`<N>` and `<NN,NNN>` are layout placeholders and will be filled from published figures.)*

> **Superseded for navigation and density:** the public sites now use the simpler, task-based structure in PUBLIC_WEBSITE_SITEMAP §1–2: five nav items with one *Products & services* card menu, at most three figures on the home page, and inner pages without KPI tiles or progress bars. The ideas below still apply, except that district comparison and open data are optional public pages.

### Ideas that set it apart (and that scale to 28 districts automatically)

1. **"Every number has a source."** Tap any statistic to see its source, as-of date and trust level (Published / Reference). Nobody else in AP does this, and it directly answers SERP's credibility concerns.
2. **Mandal pages generated from data.** Each district automatically gets one page per mandal (institutions, schemes, FPOs, stories, products). Hundreds of useful, SEO-friendly pages with zero manual work. Local officials share their mandal's page.
3. **Scheme Finder.** "I am a … in … mandal" leads to relevant schemes with eligibility, documents needed and whom to contact. It uses the scheme registry, so it covers every scheme.
4. **District Bazaar.** A product catalogue with maker stories and direct enquiry. It builds a buyer pipeline without payment liability.
5. **Value-chain cards** for FPOs and enterprises: a visual pipeline from raw material to income.
6. **Downloadable district fact sheet** (PDF, bilingual), generated from published figures for officials' review meetings.
7. **Low-bandwidth mode.** Images are swapped for text on slow networks, so the site works in tribal mandals with weak coverage.
8. **District comparison** (State users; on public sites only on the optional *Open data* page, off by default: see PUBLIC_WEBSITE_SITEMAP §1). The same indicators side by side across onboarded districts. This becomes the selling point once more districts join.

---

## 4. Visual language

Following the owner's reference (ESTAGE HQ admin UI), the **portal and dashboards are dark-first** (with a light mode toggle). The **public sites** share the same fonts, tokens and components but default to **light** for outdoor phone readability and GIGW contrast. A dark mode is available there too.

### 4.1 Fonts

| Script | Font | Notes |
|---|---|---|
| Latin (English, numbers) | **Inter** (variable, optical size 14–32, weights 300–800; the public site uses the display optical size for headings) | Same as the reference UI. Tabular numbers (`font-variant-numeric: tabular-nums`) in tables and KPIs. |
| Telugu | **Anek Telugu** (variable, Google Fonts) | Owner's choice. Weights 400/500/600/700. Self-hosted via `next/font` (no runtime calls to Google). |
| Font stack | `"Inter", "Anek Telugu", system-ui, sans-serif` for English UI · `"Anek Telugu", "Inter", sans-serif` when the locale is `te` | Mixed Telugu/English text renders each script in its own font |

Type scale (portal): 12 / 13 / 14 (base) / 16 / 20 / 24 / 30 px. Public: base 16–18 px. Telugu line-height 1.6–1.7 (Anek needs room for vowel signs). Section labels: 11–12 px, uppercase, letter-spacing 0.06em, muted (e.g. `CRM`, `ENGAGE` in the reference → `INSTITUTIONS`, `LIVELIHOODS` for us).

### 4.2 Colour tokens (dark theme, from the reference look)

| Token | Dark value (proposed) | Light value | Use |
|---|---|---|---|
| `bg.canvas` | `#0B1220` (deep navy) | `#F7F8FA` | App background |
| `bg.sidebar` | `#0D1526` | `#FFFFFF` | Sidebar |
| `bg.surface` | `#111A2E` | `#FFFFFF` | Cards, tables |
| `bg.surface-raised` | `#161D2B` | `#F2F4F7` | Hover, selected tiles |
| `border.subtle` | `#1F2836` | `#E4E7EC` | Card and table borders (1 px) |
| `text.primary` | `#E6EAF0` | `#111827` | Headings, values |
| `text.muted` | `#8B95A7` | `#5B6475` | Labels, meta, helper text |
| `primary` (accent) | `#22C55E` (emerald) | `#15803D` | Active nav bar, focus ring, key icons, positive trend (from the EcoChats reference) |
| `primary.solid` | `#16A34A` with near-black text, or `#15803D` with white text (AA) | `#15803D` | Primary buttons |
| `primary.soft` | `rgba(34,197,94,0.12)` | `#E7F7EE` | Active nav pill, selected option tile |
| `link` / `info.blue` | `#3B82F6` | `#2557D6` | Links, informational charts (ESTAGE-style blue) |
| `success` | `#22C55E` | `#15803D` | Active, verified, published |
| `warning` | `#F59E0B` | `#B45309` | Due soon, correction required |
| `danger` | `#EF4444` | `#B91C1C` | Overdue, rejected, destructive |
| `info` | `#38BDF8` | `#0369A1` | Reference-data badge |
| Data palette | 8 categorical colours tuned for dark and light, colour-blind-safe | | One sector = one colour everywhere |
| District accent | optional, from the district registry | | Small accents on the public site only |

Shape: 10–12 px radius on cards, 8 px on inputs and buttons, 1 px subtle borders, almost no shadows in dark mode. Focus ring: 2 px `primary`.

### 4.3 Appearance and custom themes (Day / Night modes + accent themes)

Every colour above is a **design token (CSS variable)**, so the whole UI can switch mode and accent at runtime without code changes.

**Modes** (user choice, shown as large option tiles like the reference):

| Mode | Use |
|---|---|
| **Light (Day)** | Bright offices and outdoor phone use. Light values in §4.2. Default for the public sites. |
| **Dark (Night)** | Default for the portal |
| **System** | Follows the device setting (`prefers-color-scheme`) |
| **High contrast** | GIGW/WCAG accessibility mode: pure black/white surfaces, thicker focus rings, underlined links. Available in portal *and* public sites. |

**Accent themes** (preset tiles with a colour dot, name, one-line description, a preview bar, and an "Active" badge):

| Preset | Accent (dark / light) | Feel |
|---|---|---|
| **Emerald** (platform default) | `#22C55E` / `#15803D` | Growth and livelihoods |
| **Teal** | `#14B8A6` / `#0F766E` | Calm, water, agriculture |
| **Cobalt** | `#3B82F6` / `#1D4ED8` | Official, administrative |
| **Violet** | `#8B5CF6` / `#6D28D9` | Women's empowerment campaigns |
| **Amber** | `#F59E0B` / `#B45309` | Warm, harvest |
| **Rose** | `#F43F5E` / `#BE123C` | Bold |
| **District brand** | from the district registry | Each district's own colour |
| **Custom…** | picked in the theme builder | Anything approved |

**Custom theme builder** (Super Admin, and District Admin if delegated):
- Pick the accent, plus optional overrides for surface tint, corner radius (sharp / default / round), density (comfortable / compact) and base font size (Telugu and English scaled separately).
- **Automatic contrast check:** every token pair is validated against WCAG AA in *both* light and dark. Failing combinations are blocked, and a passing shade is suggested.
- Live preview of a dashboard, a table and a form side by side in light and dark before saving.
- Themes are versioned, with a draft → publish step and roll-back.

**Who sets what (inheritance):**

```
Platform default theme (Super Admin)
  └─ District theme (District Admin, if delegated): accent, logo, public-site theme
       └─ User preference: mode (Light/Dark/System/High contrast), accent from the allowed list,
          density, font size
```
The Super Admin can lock any level (e.g. "public sites must use the district brand, Light by default").

**Implementation notes:**
- Tokens are CSS variables on `<html data-mode="dark" data-accent="emerald">`. Tailwind reads the variables, and charts read the same tokens (the data palette has light and dark variants).
- The theme is resolved **on the server** from the profile, a cookie or the district default. This avoids a flash of the wrong theme on load.
- Storage: `config.themes` (token sets, versioned, scope platform/district) · `iam.user_preferences` (mode, accent, density, font size). It syncs across devices.
- The public sites offer only Light / Dark / High contrast (no accent choice). Their accent comes from the district theme.
- **Imagery:** real field photography of SHG women, farms and products, with consent. No stock imagery and no AI-generated people.
- **Iconography:** one outline icon set (Lucide), with a 1.5 px stroke throughout.
- **Shape:** see §4.2. No glassmorphism, no heavy gradients.
- **Motion:** 150–200 ms fades and slides for state changes only. Respects `prefers-reduced-motion`. Content never depends on scroll animation.
- **Density:** the public site is airy and editorial. The portal is compact and data-dense, with a comfortable/compact toggle.

### 4.4 A different design for each district site (configuration, not code)

Every district site is built from **one component library and one compliance baseline**. What differs is a versioned design record per district (`core.site_designs`), edited in **Portal → Public site → Site design**. There is no per-district code or CSS.

| Element | Options | Notes |
|---|---|---|
| **Layout preset** (since Design A, 25-Nov-2026, presets change navigation style, colours, shape and hero pattern; the page structure is PUBLIC_WEBSITE_SITEMAP §2) | **Atlas**: data-first. Split hero, KPI tiles, mandal chips. · **Harvest**: produce-first. Full-colour hero band (text and search left, photo right), big-number band, rounded cards. · **Ledger**: editorial. Centred masthead, numbered sections, figures as a ruled list. | Changes composition (hero, navigation, how figures are drawn, default section order), never content or data rules. New presets are added to the library by Super Admin and become available to every district. |
| **Colour palette** | Primary + secondary, each with day and night values. | **Contrast gate:** a palette is usable only if every text use passes WCAG 2.1 AA (≥ 4.5:1) in day and night mode. Failing palettes are shown and disabled. High-contrast mode always uses the accessibility palette. |
| **Shape** | Soft · Round · Crisp | Corner radius of cards, photos, buttons. |
| **Hero pattern** | Hill contours · Woven grid · Field rows · Dots · None | Decorative, `aria-hidden`, low opacity, hidden in high-contrast mode. Not a logo or emblem. |
| **Tagline** | Telugu + English, ≤ 70 characters | Plain language; no figures or claims (figures come only from published data). The Telugu text is reviewed by the district. |
| **Home sections** | Order + show/hide. The default home is deliberately simple (PUBLIC_WEBSITE_SITEMAP §2): hero, "What would you like to do?" task tiles (only for services the district has) and help. No figures by default. Previews, "I am a…" and *At a glance* (max three figures) are optional, as are scheme bars and the mandal list. Presets still differ in hero, navigation, colour and shape. |
| **Menu** | One *Products & services* card menu: card header colours come from a contrast-checked library, approved photos replace them when available, and the district pattern is overlaid. Cards are generated from the district's data. | **Locked by GIGW:** identity bar, accessibility controls, navigation, hero, *Need help?* (PGRS · 1902) and the policy footer are always present. |

- **Approved design first (25-Nov-2026):** every district now starts from the approved public design and its *Forest & mango* palette (§4.5). Presets and patterns are kept in the record but no longer change the layout; a district can still pick another contrast-checked palette, which recolours the forest family of tokens. Earlier rule, kept for reference: each of the 28 districts starts from a different layout × palette × pattern combination (assigned from its LGD position, skipping combinations already used by onboarded districts). If two onboarded districts end up with the same layout and palette, the editor warns.
- **Workflow:** edit a **draft** → **preview** (banner; visitors still see the published version) → **publish** (new version, who/when/what changed, previous version kept for rollback). Publishing rights follow `core.delegation_policies`. Default: the PD may change all six elements for their own district; the Super Admin manages the library and the locked parts.
- **Pilot seeds:** both pilots use the approved design palette (*Forest & mango, approved design*); Vizianagaram keeps the Atlas preset record and Parvathipuram Manyam the Harvest one. These are starting points for the districts to confirm (OPEN_DECISIONS #29).

### 4.5 Public site visual system (approved design, 25-Nov-2026)

The public district sites use one light, warm design approved by the owner on 25-Nov-2026: "Design 1" with the terraces journey, the FPO / CHC / IFC art and the mega-menu style from "Design 2", and a woven footer (PUBLIC_WEBSITE_SITEMAP §2, OPEN_DECISIONS #21). It is separate from the portal's dark UI: every public style is scoped under one root class, so neither can change the other.

| Token family | Values | Use |
|---|---|---|
| Forest | `#06201A` · **`#0B3026`** · `#104132` · **`#175A45`** · `#1F7356` · `#2B8C68` | Hero, glance band and footer (950/900); headings links, primary buttons (700) |
| Mango | `#E08A00` · **`#F4A41E`** · `#F7B84A` · `#FFD27A` · `#FFF1D6`, ink `#8A4B00` | Main call to action, active step, eyebrows, "closing soon" |
| Terracotta | **`#C8553D`** · `#B5452B` · `#FBE6DE`, ink `#A23B23` | PDF badges, "days left", woven strip, warm tones |
| Paper | **`#FAF7F0`** · `#F3EDE1` · sand `#F2EADB`; lines `#E6DFD1` / `#D5CCBA` | Page background, alternate sections, card borders |
| Ink | `#10251E` · `#3B4F47` · `#5C6E66` | Text (all pairs pass WCAG 2.1 AA) |
| Accents | river `#256F84` / `#E1F0F3`, plum `#7A3A66` / `#F5E8F1`, leaf `#E2F3E7` | Tile and card tones (one tone per scheme, task or livelihood) |

- **Type:** Inter (variable, display optical size for headings, weights 300–800) and Anek Telugu. In the English view, major headings carry a Telugu second line; in the Telugu view the Telugu text is the main text and the second line is dropped.
- **Shape and depth:** cards 22–30 px radius, pill buttons and chips, soft layered shadows; 48–56 px touch targets.
- **Illustration kit (no stock photos):** an isometric "clay" kit drawn as inline SVG: the six terraces and the walking "You" figure, the FPO godown, the CHC tractor shelter and the IFC farm vignettes, ten scheme scenes (bank, savings pot, calendar loan, market stall, classroom, FPO, CHC, IFC…), drawn slide scenes (dawn, market, millets, river terraces, dusk) and portrait placeholders. Shared gradients are defined once per page and only the symbols a page uses are included.
- **Photos:** slideshow, gallery and leader photos are only the district's own photos or photos used with written permission and the consent of the people shown, uploaded in Site design. Until then the drawn scene shows with an "Approved photo goes here" label. Never newspaper, social-media or stock images.
- **Patterns:** hill-contour line art behind the hero, glance band, page heroes and footer; the woven triangle strip (mango / terracotta) on the footer edge.
- **Palette control:** the approved palette is the default for every district. If the Super Admin or a district picks another contrast-checked palette in Site design, it recolours the forest family of tokens; mango stays the call-to-action colour.
- **Every public page uses it:** products, produce, machinery, training, course and story pages are built from the same parts (page hero with art or key facts, chips, illustrated cards, checklists, the three-step strip, the enquiry / call-back form and designed empty states), so no page falls back to the older style.
- **Motion:** slide cross-fade, the "You" hop and the pulsing ring under her feet, tile lifts. All of it is switched off when the user prefers reduced motion.

---

## 5. Staff portal UX patterns (following the reference UI)

| Reference pattern | Our use |
|---|---|
| **Grouped sidebar** with uppercase group labels, collapsible groups, count badges, "Collapse" at the bottom | Groups: OVERVIEW · INSTITUTIONS · LIVELIHOODS · FINANCE · FPO & AGRI · FIELD OPS · PUBLIC SITE · DATA & REPORTS · INTEGRATIONS · AI STUDIO · ADMINISTRATION. Badges show pending counts (e.g. Approvals 18). Generated from module manifests and filtered by permission. |
| **Top bar**: product mark left, centred **⌘K search**, avatar menu right | Platform mark + district pill ("Vizianagaram ▾" only for multi-district users) · ⌘K global search and command palette · notifications · avatar |
| **KPI tiles**: small uppercase label + icon, large value, one muted helper line | All dashboards. Helper line shows the source/trust badge and as-of date. |
| **Funnel cards with arrows and conversion %** ("Visitors → Registrations → Joined…") | **Scheme pipelines**: Identified → MCP generated → Sanctioned → Grounded, with conversion % between stages and chips for drop-offs ("Sanctioned, not grounded · 2,480 ›") linking to the records |
| **"More conversion rates" list** (label · fraction · %) | Stage-to-stage rates per scheme and mandal |
| **Money table** (label · muted explanation · value, right-aligned) | Credit: allocated, generated, sanctioned, grounded, recovery |
| **Bar distribution with "see these N people ›"** | Mandal comparison bars that link to the underlying records |
| **Record header**: avatar/initials, name, status pill, meta line, actions right ("Sign in as user", "Update") | SHG / VO / FPO / user detail pages. Super Admin gets **"View as user"** (read-only, PLATFORM_CONTROL §1.1). |
| **Tabs under the header** | Overview · Members · Schemes · Credit · Reports · Documents · History |
| **Right-column timeline** with filter ("All events") | Workflow and audit timeline on every record |
| **Step wizard** (left step list "Step 1 of 10", each step saves separately, "Archive" at the bottom) | District onboarding · scheme setup · import wizard · AI agent builder · connector setup |
| **Option tiles** (Live / Recorded / Hybrid with one-line descriptions) | Choices in setup screens (e.g. delivery mode for a dataset, agent trigger type) |
| **Embed / widget builder with live preview** | Public-site contact widget (WhatsApp / phone) configuration with a preview |
| **Settings page** with horizontal tabs and section cards (title, description, fields, Save per card) | Platform and district settings, delegation policies, integrations |
| **Data tables**: checkbox column, sortable uppercase headers, muted IDs, row "⋯" actions, search + primary action top-right | Every list screen |

### 5.1 Navigation system (from the EcoChats + ESTAGE references, improved)

```
EXPANDED (264 px)                         COLLAPSED RAIL (72 px)        MOBILE (≤ 760 px, §5.1.1)
┌──────────────────────────────┐          ┌──────┐                      top bar + ☰ opens a
│ [logo] DRDA Platform         │          │ logo │                      full-height drawer
│ ▌▦ Dashboard                 │ ← active │ ▌▦   │ ← accent bar         (same tree), bottom
│  ▥ Reports                   │          │  ▥   │                      tab bar: Home + 3
│ INSTITUTIONS            ⌄    │ ← open   │ ──   │ ← group divider      permitted pages +
│   ◇ SHGs                     │          │  ◇   │   hover/focus a      Menu (CRP = Home ·
│   ◇ VOs                      │          │  ◇   │   rail icon → flyout My tasks · Reports ·
│   ◇ Federations              │          │      │   with the group's   Groups · Menu)
│ LIVELIHOODS          12  ›   │ ← closed │  ◇   │   children + label
│ FINANCE               4  ›   │   count  │  ◇   │
│ FIELD OPS             9+ ›   │   badge  │  ◇   │
│ ──────────────────────────── │          │ ──   │
│  ▢ Help Centre               │          │  ▢   │
│  ⚙ Settings                  │          │  ⚙   │
│  ⇤ Collapse menu             │          │  ⇥   │
│ ┌──────────────────────────┐ │          │ ┌──┐ │
│ │[emblem] Vizianagaram   ⇅ │ │ ← district│ │VZ│ │
│ │ 👑 PROJECT DIRECTOR      │ │   & role  │ └──┘ │
│ └──────────────────────────┘ │   switcher│ (S)  │
│ (S) Srinivas · email         │ ← profile │      │
└──────────────────────────────┘          └──────┘
```

| Behaviour | Spec |
|---|---|
| States | Expanded / collapsed rail / mobile drawer. Choice remembered per user (profile setting, not just browser storage). |
| Groups | Uppercase label, chevron, count badge (sum of children's pending items). Expand/collapse with animation ≤ 150 ms. The group of the active page opens automatically. |
| Sub-menus | Up to 2 levels in the sidebar (group → item). Deeper structure uses in-page secondary nav (settings pattern, §5.3). |
| Collapsed rail | Icons only. Hover or keyboard focus shows a tooltip (single item) or a **flyout panel** (group with children). |
| Active item | 3 px emerald left bar + soft background + white text |
| Badges | Numeric (≤ 99, else "99+"), tone by urgency (neutral / warning / danger) |
| District & role switcher | Bottom card with district emblem, name, **role badge** and ⇅. Opens a list of the user's district/role assignments. Hidden switch control for single-assignment users. |
| Keyboard | `⌘K`/`Ctrl K` command palette (navigate, search records, run actions, "Ask AI"). `[` toggles the sidebar. Arrow keys move inside the tree. Full ARIA tree semantics. |
| Permissions | The tree is generated from module manifests and filtered by permission. Empty groups disappear. |
| Pinned items | Users can pin up to 5 favourites to the top (improvement over the references) |

#### 5.1.1 The portal on phones (≤ 760 px): simple by default

Same portal, same permissions, same data; phones get fewer things on screen at once. (Prototype: `mobTabs()`, `sideMobTools()`, the `@media (max-width:760px)` block.)

| Element | On phones |
|---|---|
| **Top bar** | Three things only: ☰ menu · page title (one line, truncated) · alerts bell with count. Ask, search, help, display mode and language move into the drawer. |
| **Drawer (☰)** | The same permission-filtered tree as the desktop sidebar, plus a tools row at the top: **Ask** (only with the `ai.agent.use` permission; CRPs are off by default and partners never have it), **Search…** (command palette), display mode, తెలుగు / English. District & role switcher and profile stay at the bottom. |
| **Bottom tab bar** | Fixed, 5 slots, ≥ 52 px touch targets, safe-area aware. **Home** + the first three of *My tasks · Projects · Reports · Approvals · Groups* that the role is **permitted** to open + **Menu** (opens the drawer). Generated from permissions, never role names. Pilot result: most staff get Home · My tasks · Projects · Reports · Menu; IFC Anchor and CRP get Home · My tasks · Reports · Groups · Menu; partner gets Home · My tasks · Menu. The tab for the current page is marked (`aria-current`); a project page marks *Projects*. |
| **Dashboards** | KPI cards in two columns, value and progress only (sub-text, delta and footer hidden on phones; tapping a card opens the records and full detail, and wider screens show everything). Banner compact; its stats scroll sideways in one row. Period switch and date pill hidden (default period applies). *Customise* is hidden: layouts are edited on a larger screen, and phones show the layout the user, PD or Super Admin saved. |
| **Long tab sets** | Pages with many tabs (a project has 11) show one **Section** picker (native select, labelled) instead of a sideways-scrolling tab strip. |
| **Content** | Bottom padding so the tab bar never covers the last item. Tables keep their own horizontal scroll inside the card; the page never scrolls sideways. |
| **Field app** | The offline field app (CRP/IFC data capture) is a separate channel with its own, even simpler shell: five tabs (Today · Groups · Report · Sent · Me), one question group per step, light by default (MOBILE_ARCHITECTURE §6). These rules cover the portal opened in a phone browser. The CRP dashboard's sync card links to the field app. |

### 5.2 Dashboard anatomy (role dashboards)

```
┌ Top bar: Page title ······························ ✦ Ask   ? Guide   ☾   (S) ┐
│ Good afternoon, Srinivas                          [📅 Tuesday, 24 Nov 2026]   │
│ Vizianagaram · Project Director · Data as of 24-Nov 09:00 · [7d|30d|90d|FY]  │
├──────────────┬──────────────┬──────────────┬──────────────────────────────────┤
│ KPI CARD     │ KPI CARD     │ KPI CARD     │ KPI CARD                         │
│ title   [ic] │              │ ₹ value      │                                  │
│ 40,284 [▲12] │              │ ▇▇▇▇▇▇▇ seg- │                                  │
│ vs last month│              │ mented stage │                                  │
│ ╱╲__╱╲_● spark│             │ bar          │                                  │
│ Source·trust │              │ Largest: …   │                                  │
├──────────────┴──────────────┴──────────────┴──────────────────────────────────┤
│ QUICK ACTIONS: [＋ Field report] [⇪ Import data] [＋ SHG] [✎ Publish update]   │
├───────────────────────────────────────────────────────────────────────────────┤
│ ✦ WEEKLY DISTRICT BRIEF (AI Studio)   [Oct 26 – Nov 1 ⌄] (●) Every Monday [Rewrite] │
│ mini KPI tiles · narrative · WHAT WENT WELL · NEEDS ATTENTION · THIS WEEK      │
├───────────────────────────────────────────────┬───────────────────────────────┤
│ SCHEME PIPELINE (funnel cards + conversion %) │ MANDAL COMPARISON (bars / map)│
│ Identified → Sanctioned → Grounded            │ click → drill down            │
├───────────────────────────────────────────────┼───────────────────────────────┤
│ TREND CHART (area lines, legend, Show table)  │ WORK QUEUE (approvals, overdue)│
└───────────────────────────────────────────────┴───────────────────────────────┘
```

| Element | Spec (improvements marked ★) |
|---|---|
| KPI card | Title · tinted icon square (one hue per domain) · big value (tabular numerals, Indian digit grouping 1,23,456) · **delta chip** (▲ green / ▼ red / — neutral) · comparison text · sparkline with end dot · footer (period · last value · date). ★ Trust badge + source on hover. ★ Click opens the records behind the number. |
| Segmented stage bar | For pipelines and credit: colour per stage, legend on hover, "Largest:" caption |
| Quick actions | 4–6 role-specific cards (from configuration), tinted icon + label |
| AI brief card | Generated by the Weekly District Brief agent. Period selector, schedule toggle, "Rewrite", sections. ★ Every number in the narrative links to its source indicator. |
| Period control | Segmented `7d · 30d · 90d · FY · Custom` + timezone note (Asia/Kolkata) + **Export** (permissioned, audited) |
| Charts | Area/line with legend toggles, ★ **"Show table"** on every chart (accessibility + audit), annotations for events |
| Live pill | e.g. "● Pending verification 18" (links to the queue) |
| Empty state | Explains what will appear and the next action (as in the reference "Set up AI to…") |

#### 5.2.1 A different dashboard for each district

**Same everywhere** (staff, SERP users and the Super Admin move between districts, and KB articles and training assume one portal): navigation, components, tokens, and the user's own appearance settings.
**Different per district:** the dashboard, from a versioned layout record (`core.dashboard_layouts`).

| Element | Design |
|---|---|
| **Layout template** | **Command centre**: KPI-led, two columns. · **Pipeline**: projects-led, three columns and a delivery strip in the banner. · **Focus**: main column plus an *action rail* (tasks, circulars, approvals). Templates change the grid shape, not the widgets. |
| **Identity banner** | District name (Telugu + English), tagline, palette and pattern **from the district's site design (§4.4)**. Text stays on portal tokens, so contrast is unaffected. The pattern is hidden in high-contrast mode. Pipeline and Focus add the delivery strip: projects · running late · grounded · my open tasks · circulars with a deadline. |
| **Widget library** | Institution KPIs · FNHW · Quick actions · Weekly brief (AI) · Projects tracker · My tasks & escalations · Circular deadlines · Approvals · Project funds · Projects by mandal · Produce in season · IFC clusters & LSCs · CHC bookings · Entrepreneur pipeline · Livelihoods by sector · Credit linkages · Data onboarding. Each widget declares the **data it needs**. A widget whose data is not loaded for the district is hidden and cannot be added (the editor says why). Nothing is shown with invented figures. |
| **Layers** | Platform default → **district default** (PD or admin, per `core.delegation_policies`; logged with who and when) → **user's own layout** ("Save for me"; "Drop my layout" returns to the district default). Role dashboards (DPM, APM) use the same layers per role: the PD edits *Default for all DPMs / APMs*, can mark widgets **Required** (always shown, even on own layouts), and chooses whether saving replaces own layouts (ROLE_PERMISSION_MATRIX §5). |
| **Editing** | *Customise* on the banner: pick the template, reorder, remove or add widgets, then *Cancel*, *Save for me* or *Save as district default*. |
| **Pilot seeds** | Parvathipuram Manyam: Command centre (KPIs, brief, projects, tasks, produce, IFCs, pipeline, approvals, livelihoods, credit). Vizianagaram: Pipeline (data onboarding, projects, circulars, tasks, funds, mandals, FNHW, quick actions), because its institution and credit exports are not loaded yet. Other districts start with a template assigned from their LGD position and the onboarding widgets. |
| **Field template** | A fourth template for phone-first users: one column (max 760 px), large touch targets (≥ 56 px rows, 22 px tick boxes). It is the platform default for CRPs, and any role may choose it. |
| **Role dashboards** | DPM (portfolio), APM (mandal), CRP (field), IFC Anchor (cluster), District Coordinator (records & coverage), District Admin (operations), Module Admin (module cell) and partner (partner portal) dashboards use the same engine, layers and *Required* widgets (ROLE_PERMISSION_MATRIX §5). The partner banner is neutral (no district palette or pattern), and the partner default is set by the Super Admin for all districts. |

### 5.3 Settings and configuration pages

Breadcrumb (`All settings › INTEGRATIONS › WHATSAPP`) · secondary nav panel (collapsible) · main content in section cards · **right-side "Setup instructions" accordion** with numbered steps and "Expand all" · **"Guide" button** opening the matching Knowledge Base article · status checks ("Credentials valid", "Test connection") · health tiles (quality, limits, usage). Used for: connectors, webhooks, MCP servers, AI agents, delegation policies, district settings, public-site widget.

### 5.4 Account settings (every user): "My account"

**Layout (from the reference):** breadcrumb `All settings › ACCOUNT › <PAGE>` · collapsible secondary nav (ACCOUNT group) · page title with a **?** (opens the KB article) · **"Expand all"** · content in **accordion cards**, each with a tinted icon, a title, a **?** help icon, a **status pill** on the right (`Off`, `On`, `Required`, `3 devices`) and a chevron.

| Page | Cards and fields (our version) |
|---|---|
| **Your profile** | Photo upload (PNG/JPG/WebP, ≤ 2 MB, cropped to a circle, EXIF stripped) · Display name (English + Telugu) · Email (changing it requires verification of the new address) · Mobile / WhatsApp (optional, masked as `+91 98••• ••210`, consent checkbox for WhatsApp alerts) · Designation and office (read-only from the staff record) · **Account details** panel (read-only): user ID (copy button), joined on, last sign-in, **roles and assignments listed per district and geography** (not a single "role") · **Save changes** button inactive until something is edited, with a guard against leaving unsaved changes |
| **Your districts & roles** | Cards per assignment: district, role badge, scope (mandal/cluster), valid from–to, granted by. "Switch to this district". Read-only (changed by admins). |
| **Login & security** | **Password**: change, with a strength meter and breached-password check · **Two-step verification**: TOTP authenticator app, recovery codes; pill shows `Off` / `On`, and `Required` (non-dismissible) for Super, State and District Admin and PD roles · **Active sessions**: device, browser, approximate location (city only), last active, "this device" tag, *Sign out* per session and *Sign out all others* · **Recent sign-ins**: success/failed, time, device, masked IP, with a "Wasn't me?" link that locks the account and alerts the admin · **Trusted field devices** (CRP/IFC): bound device, reset request |
| **Appearance** | §4.3: mode tiles, accent tiles, density, font size (Telugu / English) |
| **Language & region** | Interface language (తెలుగు / English), number format (Indian 1,23,456), date format, time format (12/24 h), timezone (Asia/Kolkata, fixed by default) |
| **Notifications** | A matrix of event categories (approvals, returned reports, overdue tasks, imports, AI briefs, system) × channels (in-app, browser push, email; WhatsApp/SMS once approved), with toggles · quiet hours · daily digest option. Toggle rows show a title and one muted line explaining the limits (e.g. "Works only while the portal is open in a browser tab"). |
| **Help & support** | Search the Help Centre · contact the district admin · report a problem (attaches page and browser info automatically, no personal data) · keyboard shortcuts · "What's new" |

**Rules:** every security change (password, 2-step, sign-out-all, email change) writes an audit event and sends a notification email. Destructive actions ask for confirmation. Each card saves on its own. Field errors are shown inline in plain Telugu/English. All cards work in Light, Dark and High contrast.

### 5.5 Where we go beyond the references

1. **Trust and source on every number** (Reference / Reported / Verified / Approved / Published).
2. **Drill-through everywhere**: any figure opens a filtered list of the underlying records.
3. **Telugu-first typography** (Anek Telugu) with layouts tested in both languages.
4. **"Show table" on every chart** for accessibility and auditors.
5. **Role-specific dashboards from configuration** (dashboard designer), not hard-coded pages.
6. **Command palette with actions** ("approve next report", "import SHGs", "ask AI").
7. **Offline-aware states** in the field interface (sync badges, outbox counts).
8. **Light mode and high-contrast mode** (GIGW) alongside dark.

- **App shell:** collapsible left sidebar (permission-driven) · top bar with a district pill ("Vizianagaram ▾" only if multi-district), global search, notifications and profile · breadcrumbs.
- **Lists:** filter bar (geography cascade District → Mandal → Cluster → Village, period, status, trust level) · saved views · bulk actions · CSV/XLSX export (permissioned).
- **Records:** header with status and trust badge · tabs (Overview · Members · Schemes · Reports · History) · workflow action bar pinned at the bottom (Verify / Return for correction / Approve).
- **Dashboards:** KPI row → trend → mandal comparison → work queues ("12 reports awaiting your verification"). Every widget is clickable down to the records behind the number.
- **Forms:** one section at a time on mobile · autosave drafts · inline validation in plain Telugu or English · evidence capture inline.
- **Empty states:** explain what will appear here and the next action (e.g. "No SHGs imported yet. Import from Data Exchange Centre").

---

## 6. Next design step

Build a **clickable visual concept** before Phase 1: home page, one mandal page, a scheme finder, a PD dashboard and a CRP mobile screen, using the reference data with trust badges. That gives the SERP demo a polished look early, and the design system then grows out of it.
