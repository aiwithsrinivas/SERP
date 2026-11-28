# PORTAL SCREEN INVENTORY

| | |
|---|---|
| **Host** | `portal.[APPROVED_DOMAIN]` |
| **URL pattern** | `/d/{district-code}/{module}/...` (district-scoped) · `/state/...` (State users) · `/platform/...` (super admin) |
| **Rule** | Navigation is generated from module manifests and filtered by the user's permissions. Hidden ≠ secure: every route also checks on the server and is protected by RLS. |

Each list screen has: filters, search, pagination, saved views, export (permissioned), and empty / loading / error / access-denied states.
Each record screen has: status and trust badges, a history tab (audit and workflow) and a workflow action bar.

## 1. Global

| Screen | Route |
|---|---|
| Login (email+password / OTP), MFA challenge, forgot password, accept invite, set own password after a temporary one | `/login`, `/mfa`, `/reset`, `/invite/{token}`, `/password` |
| District chooser (multi-district users only) | `/` |
| Profile, language, notification preferences, sessions | `/me` |
| Notifications centre | `/d/{d}/notifications` |
| Global search (records within scope) | `⌘K` / `/d/{d}/search` |
| Access denied · Not found · Maintenance | system |

## 2. Navigation and screens (22 sections)

| # | Section | Screens |
|---|---|---|
| 1 | **Overview** | Role dashboard (template per role) · Alerts · My work queue. **PD dashboard slice 1 built (27-Nov-2026, local), `/d/{d}`:** the role default dashboard chosen by permission (`config.dashboards`); **District overview** (PD template, `dashboard.district.view`): 5 KPI tiles, strategic-targets board (8 rows, tabs, sort, *View all*), livelihood sectors, women entrepreneurs, credit linkages, FNHW, each figure with a trust badge (level · source · date) and a link to its source row; designed *Awaiting DRDA data* state when the district has no figure of its own ✅. Other roles: honest empty state. **Not yet:** other role templates, Customise, period selector, mandal map, alerts, pending approvals. Module README: `modules/dashboard/README.md` |
| 1b | **Projects** (project spine, CORE_FOUNDATION §11) | Projects list / board · New project from a template · Project tracking page (status, milestone tracker, timeline, units, team, links) · Updates to review. **Slice 1 built (28-Nov-2026, local), `/d/{d}/projects`:** list with KPIs (projects, units achieved / total, delayed milestones, waiting for review) and filters (name or code, programme, canonical status, mandal or district-wide, project type) ✅ · *New project*: pick a published template (state or district; stages, legs, milestones and document checklist shown), then the form (names en + te, place district / mandal / village, programme, source letter, dates, amount, the template's district fields, owner) ✅ · project record: Overview (details and district fields, milestone tracker planned vs actual, legs with lead and owner, document checklist of the template) · Units · Milestones (planned, actual, state, days late, delay reason) · Timeline (stage moves, progress, issues, handovers; author, review state, reviewer note) · Team (owner, updater, reviewer, watcher with dates) · Links (place, institution, IFC cluster, CHC, programme; end a link) ✅ · add / edit a unit, unit record (stage tracker, details, milestones, record an update, timeline) ✅ · *Record an update* (only the moves the template allows; reasons and delay reasons) ✅ · *Updates to review* `/d/{d}/projects/review` (accept, or return with a note; never one's own) ✅. **Not yet:** board by stage (kanban), map, wizard steps, documents upload, funds, visits, tasks, due diligence, partner updates, SERP central view. Module README: `modules/projects/README.md` |
| 2 | **District & Geography** | District profile & settings · Mandals list/detail · Clusters list/detail · Villages list/detail · Geography import · Boundary viewer (Phase 7) |
| 3 | **Staff & Users** | Users list · User detail (assignments, history; reset password, deactivate) · Add user (temporary password, forced change) · Invite user · Assignments by geography · Staff postings (HR-light, not an HRMS) |
| 4 | **Institutions: overview** | Pyramid (ZS → MS → VO → SHG → members, plus FPOs) with counts · profile completeness by mandal · documents missing or expiring · registrations due · data-quality checks **Slice 1 built (27-Nov-2026, local), `/d/{d}/institutions`:** pyramid from the type configuration with counts and SHG members as reported ✅ · producer organisations ✅ · record health and data-quality flags (incomplete, no code, no parent, unverified, possible duplicates, outside the parent's geography) ✅ · by mandal (counts per type, average completeness, incomplete) ✅. **Not yet:** documents missing or expiring, registrations due (need documents and compliance dates) |
| 5–9 | **Zilla Samakhya · Mandal Samakhyas · VOs · SHGs · FPOs (+ FPGs, CLFs)** | One list screen per type (filters: mandal, cluster, status, completeness, compliance). **One shared record page** for every type with tabs: Overview · Profile · Registrations · Documents · Members · Office bearers · Federation · Bank & finance · Meetings · Schemes · Reports · History. "Add institution" wizard with **cascading geography dropdowns** and parent selection (only valid parents in the same district). **Slice 1 built (27-Nov-2026, local):** one list per configured type (filters: mandal, status, completeness, verification, search; paging) ✅ · shared record page with Overview · Profile · Registrations · Federation · History ✅ · add (type choice, cascading mandal → village, only valid parents of the same district, counts with their date) and edit ✅ · verify / take back (never one's own last change) ✅. **Not yet:** Documents, Members, Office bearers, Bank & finance, Meetings, Schemes, Reports tabs; compliance filter; export |
| 9b | **Members (people)** | Person directory (restricted, masked), with every membership across SHG, FPO and office-bearer roles · duplicate-candidate review |
| 9c | **Agri operations** | **IFCs** list/detail · **CHCs** list/detail (equipment, hire log, revenue) · FPO business activity and value chains. **CHC and IFC slice 1 built (27-Nov-2026, local):** `/d/{d}/chc`: Overview (centres, equipment working / not working with reasons, hires and revenue this month and this financial year, per mandal) ✅ · Centres list with filters (name or village, mandal, status, some not working) ✅ · Centre record: Overview (place, run by: *Not linked yet*, committee counts, trust, Verify) · Equipment · Rate card · Hire log (staff-entered; hirer name and village only) · Maintenance · History ✅ · add / edit forms and Remove with a reason ✅. `/d/{d}/ifc`: Overview (clusters by phase and mandal, households covered / target as counts, LSC status, plan vs achievement per quarter, all and verified) ✅ · Clusters list with filters (code or name, mandal, phase, LSC status) ✅ · Cluster record: Overview (households count with date and source, linked FPO: *Not linked yet*, areas covered) · Action plan (activity × month grid) · Achievements (with source) · LSC (status, services, location, service log) · History ✅ · add / edit forms ✅. **Not yet:** FPO business activity, CHC slots / public booking requests / cashbook, household register, quarterly compliance report, Anchor and CRP assignments, IFC Anchor dashboard, Excel import. Module READMEs: `modules/chc/README.md`, `modules/ifc/README.md` |
| 9d | **Produce & buyers** (buyer hub, ADR-19) | **Slice 1 built (28-Nov-2026, local), `/d/{d}/market`** (sidebar *FPO & agri*, permission `mkt.lot.read`, `helpKey: market.hub`; DATABASE_DESIGN §14.6.1): Overview (lots to check / checked / published / withdrawn, enquiries by stage, buyers, commodities, reveal level) ✅ · Lots (filters: state, kind, search) ✅ · Enter a lot (quantity rule explained: range when expected, exact tonnes in stock, capacity for a service; internal place) ✅ · Lot record (Overview with the two-step check by the APM and publish / withdraw-with-reason by the PD · Producers (internal, Institution Registry picker) · Public preview (the exact public projection) · History) ✅ · Enquiries (masked contacts, stage filter) ✅ · Enter / change an enquiry (staff only, consent) ✅ · Enquiry record (contact shown on request and audited, call-back check, matches, introduce with `mkt.enquiry.reveal`, later stages, history) ✅ · Buyers register (list, record with audited contact, add / change) ✅ · Commodities (platform register; add / change for `mkt.commodity.manage`) ✅. Loading / empty / error / 403 / 404 states, te + en, phone layout, axe. **Not yet:** supply calendar and supply estimates in the portal, the reveal-level setting screen (`mkt.cfg`, OPEN_DECISIONS #150), trade leads, export readiness, price observations, Excel import |
| 2b | **District & Geography → Geography master** | Tree browser (district → mandal → cluster → village → habitation), LGD codes · manual place requests and approvals · LGD sync batches with diff review (State Admin) · correction requests |
| 10 | **Agriculture & Farmers** | Farmers list/detail · Natural farming coverage |
| 11 | **Farms & Crops** | Farms list · Crop cycles by season · Crop calendar |
| 12 | **Livelihoods** | Sector overview (farm / non-farm) · Women-entrepreneur pipeline (identified → credit sanctioned → grounded; **built 28-Nov-2026: `/d/{d}/entrepreneurs`**, stages of the configured template with units reached (cumulative) and at each stage, farm / non-farm and new / existing splits, by mandal and sector, list by code with filters; *Add an entrepreneur* (SHG from the Institution Registry, place, sector, activity, amounts; no name, phone, Aadhaar or bank field); entrepreneur record with stage tracker and *Record an update* (waits for review unless the author may review) ✅) · Strategic targets board (34 farm + 17 non-farm; **built 27-Nov-2026: `/d/{d}/targets`**, farm / non-farm tabs, sort by lowest progress, largest or A–Z, trust badge and source row per programme ✅) · Scheme detail (targets vs achievement by mandal; **built 28-Nov-2026: `/d/{d}/schemes/{code}`**, see #14) · District target column on the full board (`/targets`, *District target {year}*, trust badge, link to the target) ✅ · Participations list/detail · Value chains |
| 13 | **Enterprises** | Enterprise list · Enterprise detail (assets, grounding evidence, scheme, credit) |
| 14 | **Programmes & Schemes** | Scheme registry · Scheme detail (stages, form, districts enabled) · Targets setting (by geography and period) · **Scheme catalogue slice 1 built (28-Nov-2026, local):** `/d/{d}/schemes` catalogue (filters category, sector, who it reaches, run in this district, search; *Not supplied by SERP yet* for missing facts) ✅ · `/schemes/{code}` scheme record (facts, stages, district setting with enable / disable for the delegated District Admin / State Admin, targets vs achievement by district and mandal for a financial year or quarter, achievement computed with trust badge and source row) ✅ · `/schemes/{code}/targets/new` set a target in two steps (period and place, then target and source; nothing pre-filled) ✅ · `/schemes/{code}/targets/{id}` target record (computed achievement, *Verify* for another person, *Change* → back to Reported) ✅ · `/schemes/catalogue`, `/schemes/catalogue/new`, `/schemes/{code}/edit` state master (Super Admin; State Admin once delegated) ✅. **Not yet:** form per scheme, stage editing, withdrawing a target, approve / publish, target import. Module README: `modules/schemes/README.md` · Aggregate report entry (**built 27-Nov-2026: `/d/{d}/figures`** list with district / state, indicator-group and trust filters; `/figures/new` record a reported figure in two steps, nothing pre-filled; `/figures/{id}` source row with definition, quality flag, who recorded and verified, *Verify* for another person ✅; reference rows read-only. Module README: `modules/programmes/README.md`) · **Credit & Finance**: fund-source dashboard, MCP list/detail, linkages, recovery · **FNHW** dashboard & entries · Social / non-livelihood catalogue |
| 15 | **Field Operations** | Field ops overview · Task templates & reporting calendar · Task board · Visits log · **CRP reports** (list / submit / detail) · **IFC Anchor reports** (cluster summary, linked CRP reports) · Evidence gallery · **Sync monitor** (phones by last sync, photos still on phones, returns not yet seen, failures, per-phone sync log, *Remind*; MOBILE_ARCHITECTURE §6.3) **Field slice 1 built (30-Nov-2026, local), `/d/{d}/field`** (sidebar *Field ops*: *Field work* = `field.report.read`, *My field reports* = `field.report.create`; *Approvals → Field reports to review* = `field.report.verify`; `helpKey: field.reports`; DATABASE_DESIGN §8.2): Overview (visits this month, reports waiting / accepted / sent back, to review with overdue, your drafts and returned reports with *Fix and send again*) · Visits (cards by month, table) · Record a visit (place, purpose, optional subject: institution / IFC cluster / CHC / project unit, notes; no GPS from the portal) · Visit record (details, photos and PDFs, add a file) · Reports (all in scope, grouped by status) · My reports · Send a report (form chooser of published forms, then period, place, subject and the form rendered from its version; Save draft / Send) · Report record (answers, *You asked*, evidence thumbnails, review panel Accept / Send back with a reason, history and earlier versions; IFC: pulled-in CRP reports, *Pull in all*, summed figures) · Review queue (oldest first, days waiting) · GET `/field/evidence/{id}` (access-checked file) and `/field/subject-options`. Loading, empty, error, 403 and 404 states; te + en. · **Tasks slice 1 built (30-Nov-2026, local), `/d/{d}/tasks` (menu *My tasks*, `work.task.mine`):** My tasks with KPIs (overdue, due today, this week, escalated to you), *Escalated to you* (acknowledge) and recent reminders (the in-app inbox), cards grouped Overdue · Due today · This week · Later · Waiting · Blocked · Done ✅ · Team board `/tasks/board` by owner (workload) / mandal / due date with the escalation queue ✅ · task record (details, status moves start / blocked with reason / done with note / cancel with note, reassign, watchers, *Remind owner*, *Escalate now*, history of reminders, escalations and acknowledgements) and edit ✅ · New task ✅ · Task templates `/tasks/templates` (district templates and configuration examples to copy, preview of next occurrences, switch on / off, edit) ✅ · Reminder rules `/tasks/rules` (platform default read-only, effective values, ladder, district override within the delegation) ✅. **Not yet:** checklist editing, comments, attachments, state roll-up, "My tasks" card on the district home (#232). Module README: `modules/work/README.md` |
| 16 | **Tasks & Approvals** | My approvals queue (verify / approve / return; **project updates to review built 28-Nov-2026**, `/d/{d}/projects/review`), including **field app reports** (tagged *Field app*, filtered to the reviewer's geography) · Review panel for a field report: answers, evidence, history, return comment with ready-made reasons, versions (MOBILE_ARCHITECTURE §6.1) · Workflow instance detail (timeline) · SLA breaches / escalations |
| 17 | **Reports & Analytics** | (Slice 1 of 7a: *Aggregate figures* sits in this group of the sidebar; the report builder is not built.) Report library (standard reports) · Report builder (indicator × geography × period) · District comparison (State) · Data quality report · Scheduled reports |
| 18 | **Data Exchange Centre** | Templates · New import (upload → map → validate → match → preview → commit) · Batch history · Batch detail (errors, conflicts, reconciliation, rollback) · Exports history · External systems registry **Slice 1 built (27-Nov-2026, local), `/d/{d}/exchange`:** Templates with column dictionary and .xlsx/.csv download ✅ · New import (xlsx/csv parsed on the server) → Map (suggestions) → Validate & match → Review (conflicts decided explicitly, errors, problems .csv) → Commit (second person above the limit) ✅ · Batch history ✅ · Batch detail with result and rollback while untouched ✅. Templates for the seven institution types. **Not yet:** Exports history, External systems registry screen, reconciliation across batches |
| 19 | **Public Website Manager** | Pages · News & events · Success stories · Gallery · Documents · Published figures (select indicator values to publish) · Home-page layout · Menu · Content approval queue · Preview as public. **Slice 1 built (26-Nov-2026, local), `/d/{d}/website`:** Overview (site switch, live address, counts per status, what still shows "Coming soon") ✅ · Offices ✅ · Who's who (no photo) ✅ · Pages (About, policy, scheme; plain text) ✅ · Updates (notices, tenders, news, events, stories with consent) ✅ · Published figures (publish / withdraw with a reason) ✅ · Content approval queue (approve, send back, publish, withdraw; who and when) ✅ · Preview as public (staff only, te + en) ✅ · Site details (Telugu district name; helpline and grievance link read-only except Super Admin) ✅. **Not yet:** Gallery, Documents, photos (uploads), Home-page layout, Menu, Widgets, filters and search. Module README: `modules/content/README.md` |
| 20 | **Product Catalogue** | Products list/detail · Producers · Categories · Enquiries inbox |
| 21 | **Notifications** | Compose (in-app, later SMS/WhatsApp) · Templates · Delivery log |
| 22 | **Platform Administration** | Modules per district · Roles & permissions · Form builder (versions; **built 01-Dec-2026, local: `/d/{d}/forms`**, sidebar *Administration → Forms*, `field.form.manage`, `helpKey: field.forms`: list of district and state forms (collection) ✅ · New form ✅ · form record with versions, history, compare (diff) and preview ✅ · builder: add / move up-down (keyboard) / edit / remove questions and sections, options and condition editors, Telugu gaps, live preview with the real FormRenderer and test answers checked by the browser and the database ✅ · publish with confirmation and impact of removed answered questions ✅ · retire, discard draft, switch off ✅; DATABASE_DESIGN §7.4.1) · Workflow designer · Dashboard designer (**slice 1 built 30-Nov-2026, local:** `/d/{d}/dashboards` list of layouts (state template and district variant per role dashboard, status, which one the district sees) ✅ · `/dashboards/{layout}` designer: widgets of the draft with Move up / Move down, size and Remove buttons, settings panel (indicators from the registry with the district's trust · source · date), palette with search, live preview at desktop and phone width with the district's real figures, Publish with confirmation, Discard draft, version history with Preview and Restore ✅; `dashboard.layout.manage` + delegated `dashboard.customise`; module README `modules/dashboard/README.md`. **Not yet:** other role templates, personal layouts, Required widgets, grid templates, dropping a variant) · Indicator registry · Menus · Categories / dropdown lists · District onboarding wizard · Feature flags · Audit log viewer · System health |

### 2.1 Additional sections (control, integrations, AI, help)

| # | Section | Screens |
|---|---|---|
| 23 | **Platform Control** (Super Admin; delegated parts for State/District Admin) | Districts (create, suspend, delete) · Modules (global and per district, lifecycle) · Delegation policies · Feature flags · All users / all roles · Recycle bin · View as user · Maintenance mode · System health · Audit explorer. **Settings slice 1 built (30-Nov-2026, local), `/d/{d}/settings`** (sidebar *Administration → Settings*, permission `core.setting.read`; `helpKey: core.settings`; DATABASE_DESIGN §7.1-§7.3): *This district* (every `core.settings` key grouped by module; value in force, district value vs platform default, who may change it, typed editor from `config.setting_definitions`, *Reset to default*, history per key from the audit trail) ✅ · *Platform defaults* tab (only when the database says the user may write a platform default: Super Admin) ✅ · *Designations* (31 designations, suggested role template, to confirm / confirmed by whom and when; confirm or change for the Super Admin or a delegated State Admin) ✅ · **Delegation** `/d/{d}/settings/delegation` (sidebar entry, `core.delegation.read`; `helpKey: core.delegation`): matrix capability × role for the district, rows with scope, limits, validity and reason; Super Admin adds / changes / removes rows with a reason) ✅. Loading / empty / error / 403 states, te + en, axe. **Not yet:** district-less `/platform/...` area, editing delegation limits and validity, JSON settings editor, approvals for `request` rows |
| 23a | **Platform Control slice (Wave 4)**, `/d/{d}/platform` (sidebar *Administration → Platform control*, `platform.district.manage`, Super Admin; `helpKey: core.platform`; ADR-26) | *Overview* (districts by status, modules, flags on, maintenance) ✅ · *Districts* (collection cards grouped by status: domains, module counts, maintenance) ✅ · *Onboard a district* (`/districts/new`: planned LGD districts not onboarded yet; Telugu name, language, default or chosen modules; stays planned) ✅ · *District record* (`/districts/{code}`: LGD code read-only, status with reason and typed suspension, names / branding / contact as form fields, read-only JSON view, domain rows marked configuration only: no DNS or Vercel change) ✅ · *Modules* (`/modules?d=`: lifecycle per district with needs / needed by, typed archive; global registry for the Super Admin; opens read-only or delegated for `core.module.enable`, linked from Settings) ✅ · *Feature flags* (`/flags?d=`: global and district value, reason required) ✅ · *Maintenance* (`/maintenance`: platform and per-district mode and notice) ✅ · *Module not enabled in this district* notice (403) on a disabled module's pages ✅ · maintenance banner on every district page ✅. Loading / empty / error / 403 / 404 states, te + en, phone, axe. **Not yet:** district delete / archive, view as user, system health, global install / uninstall (OPEN_DECISIONS #379) |
| 24 | **Integration Hub** | API clients and keys · Developer docs link (OpenAPI explorer) · Webhook subscriptions · Delivery log and replay · Inbound hooks · Automations (When/If/Then builder + run log) · Connectors (government APIs, n8n, WhatsApp, SMS, email) · MCP servers (consume) · MCP server settings (provide) · Data consumers and shared datasets |
| 25 | **AI Studio** | Agents · Agent builder (wizard: basics → instructions → tools → knowledge → triggers → limits → approvals → test → publish) · Test console · Versions · Run history (tool calls, approvals, cost) · Approvals inbox · Knowledge library · Usage and budgets · Global AI settings / kill switch |
| 26 | **Help Centre** | KB home (role-filtered) · Article · Search · Learning paths · Contextual help panel (from any screen) · What's new (release notes) · KB authoring (for authors) |
| — | **Public Website Manager → Widgets** | Contact widget (WhatsApp / phone / other) with live preview, per district |
| — | **Settings → Account** (every user; spec in DESIGN_DIRECTION §5.4) | Your profile · Your districts & roles · Login & security (password, two-step verification, active sessions, recent sign-ins, trusted field devices) · Language & region · **Appearance** (Light / Dark / System / High contrast tiles · accent tiles with an Active badge · density · font size, Telugu and English) · Language · Notifications · Help & support |
| — | **Platform Control → Themes** (Super Admin; District Admin if delegated) | Theme list · **Theme builder** (accent, surface tint, radius, density, fonts) with automatic contrast check and a light/dark live preview · Assign to platform / district / public site · Lock settings · Versions |
| — | **Platform Control → Audit explorer and Recycle bin** (built 1-Dec-2026, local) | **Audit log** `/d/{d}/audit` (sidebar *Administration → Audit log*, permission `audit.event.read`; `helpKey: core.audit`): filter card (IST from / to, module or record type, action, changed by, record id; *All districts* only when the database says the reader is state-wide or the Super Admin), event cards grouped by IST day with an expandable field-level diff (masked values), *Only this person* / *History of this record* / *Open the record* links, keyset *Older events*, *Export CSV* (capped, audited) ✅ · event detail `/d/{d}/audit/{id}` ✅ · **Recycle bin** `/d/{d}/recycle-bin` (*Administration → Recycle bin*, `core.recycle.restore`; `helpKey: core.recycle_bin`): type chips with counts, cards (title, type, deleted when / by, purge date, details), *Restore* (optional reason), *Delete permanently* for the Super Admin with a typed code ✅ · product page *Delete* (draft / withdrawn) ✅. Loading / empty / error / 403 states, te + en, axe, phone cards. A Super-Admin cross-district view is the *All districts* filter, not a separate app. **Not yet:** View as user (OPEN_DECISIONS #394), a district-less `/platform` area |

### 2.2 Sidebar grouping (reference-UI style)

```
OVERVIEW        Dashboard · My work · Notifications
INSTITUTIONS    Community institutions · SHGs · VOs · Mandal Samakhyas · Zilla Samakhyas
LIVELIHOODS     Livelihoods · Strategic targets · Entrepreneurs · Enterprises · FNHW
FINANCE         Credit & finance · Fund sources · MCPs
FPO & AGRI      FPOs · IFCs · CHCs · Produce & buyers · Farmers · Farms & crops
FIELD OPS       Tasks · Reports (CRP / IFC) · Visits · Evidence · Sync
APPROVALS       Approvals queue (badge) · Escalations
PUBLIC SITE     Pages · News · Stories · Gallery · Documents · Published figures · Bazaar · Widgets
DATA & REPORTS  Reports · Analytics · Data Exchange Centre
INTEGRATIONS    API & keys · Webhooks · Automations · Connectors · MCP
AI STUDIO       Agents · Runs · Approvals · Knowledge
ADMINISTRATION  District & geography · Staff & users · Roles · Forms · Workflows · Dashboards · Settings · Platform control
HELP            Help Centre · What's new
```
Every group and item is generated from module manifests and shown only if the user holds the permission.

## 3. Dashboard wireframes

### 3.1 Project Director

```
┌ <District> ▾   │ Overview                          🔍  🔔 3  👤 PD ┐
│ Period: [FY 2026-27 ▾] [Nov ▾]   Trust: [Approved+ ▾]  [Export]    │
├────────────┬────────────┬────────────┬────────────┬───────────────┤
│ SHGs       │ VOs        │ Entrepr.   │ Grounded   │ Credit (₹ Cr) │
│ 40,284 ⓡ   │ 1,205 ⓡ    │ 19,235 ⓡ   │ 9,020 ⓡ    │ 1,051/1,605   │
│ ▲0.4% m/m  │            │            │ 46.9%      │ 65.5% ⓡ       │
├────────────┴────────────┴────────────┴────────────┴───────────────┤
│ Programme progress (target vs achieved)    │ Mandal comparison map │
│ ▇▇▇▇▇▇▇▇░░ Dairy units      2,586/8,641    │ [choropleth: grounded │
│ ▇▇▇▇▇░░░░░ Backyard poultry   756/2,493    │  % by mandal]         │
│ ▇▇▇▇▇▇░░░░ Natural farming    555/1,724    │  tap → mandal drill   │
│ [View all 51 strategic targets ▸]           │                       │
├─────────────────────────────────────────────┼───────────────────────┤
│ Field reporting this month                  │ Needs your action     │
│ CRP reports 1,240/1,571 submitted (79%)     │ • 18 approvals        │
│ Verified 960 · Returned 42 · Overdue 331    │ • 3 imports to review │
│ [by mandal ▸]                               │ • 5 content items     │
├─────────────────────────────────────────────┴───────────────────────┤
│ Alerts: 4 mandals < 50% reporting · Unnathi recovery below threshold│
│ Data quality: 212 SHGs missing VO link · 37 duplicate candidates    │
└─────────────────────────────────────────────────────────────────────┘
ⓡ = Reference (SERP, 24-Nov-2026), unverified. Dist-X figures used only as an illustration of layout.
```

### 3.2 CRP (mobile-first)

```
┌──────────────────────────┐
│ ☰  Namaste, Lakshmi   ⟳✓ │  ← sync status
│ Village: <assigned>      │
├──────────────────────────┤
│ TODAY                    │
│ ▢ SHG visit: Sri Durga   │
│ ▢ SHG visit: Lakshmi     │
│ ▢ Monthly report (due 5) │
├──────────────────────────┤
│ RETURNED (1)          ⚠  │
│ Oct report: add photo    │
├──────────────────────────┤
│ DRAFTS (2) · SENT (14)   │
├──────────────────────────┤
│ [ + New report ]         │
├──────────────────────────┤
│ 🏠  📋  ➕  🔔  👤        │
└──────────────────────────┘
```

### 3.3 IFC Anchor

```
Cluster: <assigned>   CRP reports this month: 22/28 submitted
┌───────────────┬──────────┬──────────┬────────────┐
│ CRP           │ Status   │ Visits   │ Follow-ups │
│ ...           │ Verified │ 12       │ 1          │
└───────────────┴──────────┴──────────┴────────────┘
[Prepare cluster report ▸]  ← pre-filled from the CRP reports (linked, not re-typed)
```

## 4. Field interface screens (PWA in pilot → native app in Phase 8)

Simplified (owner decision, 25-Nov-2026): the 15 screens first listed are merged into **five tabs plus a lock screen**, so a CRP never has to look for where something lives. Rules and the screen list: MOBILE_ARCHITECTURE §6. Prototype: `#field`.

| Tab | Holds (originally separate screens) |
|---|---|
| **Today** | Home · task list (tick to finish) · planned visits (Check in) · returned reports (reviewer comment + *Fix and send again*) · unfinished draft (*Continue*) · notifications |
| **Groups** | Assigned villages and SHGs · search · SHG quick view (group facts only, no member data) · start a report for that group |
| **Report** (centre button) | Report type picker → report form, one question group per step, evidence capture (photo, optional GPS) inside the form, *Check and send* |
| **Sent** | Last synced + *Sync now* · drafts · outbox / waiting for signal · sent history with status (With APM / Accepted, *Photo waits for Wi-Fi*) · returned reports |
| **Me** | Profile · language · display · photos on Wi-Fi only · **Sync** (last synced, waiting, photos waiting, *Sync now*, recent syncs) · call my APM · lock · open staff portal |
| *(no tab)* | Login / PIN lock · offline banner (shown on every tab when there is no signal) |

### 4.1 Field app slice 1 as built (30-Nov-2026)

Module `fieldapp` (modules/fieldapp/README.md). Four of the five tabs exist; *Groups* and the report forms come with the field visits / reports slice.

| Route | Screen | Permission | States |
|---|---|---|---|
| `/f/{district}` | **Today**: greeting, phone cards (not synced since …, needs attention, waiting for signal, sign in again), *My tasks* only when the tasks module is installed, quick actions | `fieldapp.use` | loading (cards appear after the phone store is read), empty (no cards), error (`error.tsx`), access denied (403) |
| `/f/{district}/update` | **Update**: pick a project or entrepreneur (search, big buttons), what happened (progress / problem / next stage), note and day, *Save and send* (offline-capable) | `fieldapp.use` + `proj.event.create` | empty working set, not available for the role, saved / queued / needs-attention result |
| `/f/{district}/sync` | **Sent**: last successful sync, *Sync now*, needs attention (message, *Try again*, *Remove from phone*), waiting, sent (30 days), last five syncs | `fieldapp.use` | empty, offline, signed out |
| `/f/{district}/settings` | **Me**: language, install hint / button, phone id and app version, sign out with the unsent-items warning | `fieldapp.use` | |
| `/f`, `/f/offline` | Start page of the installed app (first permitted district); offline fallback page (no data) | session / none | |
| `/d/{district}/field` | *Open the field app* (sidebar, Field ops): redirects to `/f/{district}` | `fieldapp.use` | |
| `/d/{district}/field-sync` | **Sync monitor** (Field ops): read-only threshold, stats, phones grouped *Needs a sync or attention* / *Synced*, status filter, search, cards / table, last five syncs per phone | `fieldapp.sync.monitor` | empty (no phones), loading, access denied |

