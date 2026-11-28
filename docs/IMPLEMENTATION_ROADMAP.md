# IMPLEMENTATION ROADMAP

| | |
|---|---|
| **Status** | Phase 0: proposed. Durations are **indicative** for a core team of 3–4 (1 lead/architect, 2 full-stack, 1 designer/QA). Final figures come from discovery and the DPR. |
| **Strategy** | A **demo-first vertical slice** for the SERP presentation, built on the production foundation (no throw-away prototype), then the full phases. |

## 1. Milestones

```mermaid
gantt
  dateFormat  YYYY-MM-DD
  title Indicative plan (weeks from kickoff)
  section Foundation
  Phase 0 Architecture & sign-off         :p0, 2026-12-01, 2w
  Phase 1 Design system + secure core     :p1, after p0, 4w
  section SERP demo track
  Phase 2a Public site (reference data)   :p2a, after p1, 3w
  Phase 7a PD dashboard on reference data :p7a, after p1, 3w
  M1 SERP DEMO (Vizianagaram + Manyam)    :milestone, m1, after p2a, 0d
  section Pilot build
  Phase 3 Geography, staff, CBOs          :p3, after m1, 4w
  Phase 4 Livelihoods, schemes, credit, FPO/IFC/CHC, FNHW :p4, after p3, 6w
  Phase 5 Field ops, CRP/IFC, workflows (PWA) :p5, after p3, 5w
  Phase 6 Dynamic admin + Data Exchange   :p6, after p4, 4w
  Phase 7 Dashboards, analytics, reports  :p7, after p6, 3w
  Phase 9 Security, UAT, go-live (pilot)  :p9, after p7, 3w
  M2 PILOT LIVE                           :milestone, m2, after p9, 0d
  section Scale
  Phase 8 Native app (Expo) + offline     :p8, after m2, 6w
  M3 STATE ROLLOUT READY                  :milestone, m3, after p8, 0d
```

## 2. Phases (aligned to the brief, with the demo track added)

| Phase | Scope | Exit criteria |
|---|---|---|
| **0: Architecture** | This document set · repo audit (done: empty repo, screenshots only) · open decisions | Sign-off on ARCHITECTURE, DATABASE_DESIGN, SECURITY_DESIGN, ROLE_PERMISSION_MATRIX and the decisions in OPEN_DECISIONS |
| **1: Foundation** | Monorepo (pnpm + Turborepo) · **compliance CI gates** (SAST, SCA, secrets, SBOM, a11y, RLS lint) · **docs site + Storybook skeleton** · design tokens (reference-UI dark theme, Inter + Anek Telugu) and component catalogue · Supabase local (CLI) · migrations: core, geo, iam, authz, audit · Auth (invite, login, MFA) · district registry and resolution (host + URL) · permission engine + RLS · protected portal shell · CLAUDE.md, `.env.example`, Vercel configs (not deployed) | pgTAP RLS matrix green · cross-district access tests green · role-based navigation tests green · no secret key in client bundles |
| **2a: Public site (demo)** | public-web: home, about, programmes, institutions, livelihoods, FPOs, bazaar, stories, data, contact · te/en · reference figures with source badges · district branding from the registry · Vizianagaram **and** Manyam running from one deployment | Both district hosts render from the DB · Lighthouse ≥ 90 · no hard-coded district content |
| **7a: Dashboard slice (demo)** | PD dashboard and strategic-targets board on `aggregate_reports` loaded from REFERENCE_DATA_SERP via Data Exchange (template import) | Every tile traceable to a source row · trust badges visible |
| **M1: SERP demo** | Two districts, public + portal, same codebase, onboarding a district shown live from configuration | SERP feedback recorded → go / no-go |
| **2b: CMS** | Content workflow (draft → published), media, products, enquiries, revalidation on publish | The publish workflow is enforced by RLS and RPC |
| **3: Institutions** | Geography import · staff and assignments · SHG / VO / MS / ZS / members (depth per decision #10) | Definition of done (below) |
| **4: Programmes & livelihoods** | Scheme registry + Generic Intervention Model · strategic targets · entrepreneurs pipeline · livelihoods · credit (fund sources, MCP, linkages, recovery) · agriculture · FPO / FPG / IFC / CHC · enterprises · FNHW · social catalogue | Definition of done per module |
| **5: Field operations** | Task templates and calendar · CRP and IFC reports · evidence · `field_report` workflow · PWA offline drafts + sync | Duplicate-free sync proven · returned-report loop tested |
| **6: Dynamic admin + Data Exchange** | Form builder (versions) · workflow designer · dashboard designer · menus · indicator registry UI · full import pipeline with matching, conflicts and rollback · **Platform Control** (delegation, module lifecycle, recycle bin, view-as-user) | Admin can add a scheme, a form field and a dashboard widget **without code** |
| **6b: Integration Hub** | `apps/api` REST v1 + OpenAPI · API clients and keys · outbox → signed webhooks · inbound hooks · automations builder · connector framework (first: n8n, email, LGD) · MCP server (provide) and MCP registry (consume) · data consumers and shared datasets | An external n8n flow reads data and receives a webhook under RLS scope · API reference auto-published |
| **6c: AI Studio** | `AgentRuntime` + tool catalogue · agent builder wizard · templates (Ask the Data, Weekly Brief, Report Verification Assistant, Data-Quality, Translator) · approvals inbox · budgets · run logs | Agent answers only within the user's scope (tested) · every write needs approval · costs tracked. **Gated on the AI data-governance decision.** |
| **7: Analytics** | Rollups (`pg_cron`) · report library · report builder · district comparison · data-quality reports · scheduled exports | Figures reconcile with the source batches |
| **8: Native app** | Expo app, SQLite store, background sync, device binding, Play Store release | Offline week-long test in a low-connectivity mandal |
| **9: Hardening & go-live** | Pen test (CERT-In empanelled) · GIGW 3.0 audit · WCAG audit · load test · restore drill · UAT with both districts · training (Telugu + English guides, videos) | Sign-offs from State IT and SERP |

### 2.1 Phase 1 status (26-Nov-2026, local only)

Foundation slice, slice 2 (sign-in + protected shell) and public site slice 1 (the district public websites) built and tested on the developer machine. Nothing deployed by this work; no remote migration. Commands and results: root `README.md`; release notes: `docs/release-notes/2026-11-26-phase1-foundation-slice.md`, `docs/release-notes/2026-11-26-phase1-slice2-sign-in-and-portal-shell.md`, `docs/release-notes/2026-11-26-public-site-slice1.md`.

| Phase 1 item | Status |
|---|---|
| Monorepo (pnpm + Turborepo), TypeScript strict, root scripts | **Done** (`build`, `typecheck`, `lint`, `test`, `db:test`, `rls-lint`, `bundle-scan`, `verify`) |
| Migrations: core, geo, iam, authz, audit | **Done for the foundation tables** (DATABASE_DESIGN §3.2) **and slice 2** (§3.3: `core.settings`, `iam.invitations`, `iam.user_preferences`, MFA/idle role columns, schema `portal`). Not yet: `reporting_periods`, `feature_flags`, `recycle_bin`, `consents`, `geo.unit_lineage`, `lgd_sync_batches`, `place_requests`, `iam.staff_*` |
| Permission engine + RLS | **Done**: `authz.can` / `can_reach` / `delegated` / grant rules (ADR-21) |
| Seeds | **Done**: 13 role templates, 27 permissions (20 foundation + 7 public content/figures), 7 delegation defaults, 28 districts (2 pilots by configuration), 28 + 688 + 17,957 LGD units |
| pgTAP RLS matrix green | **Done on PGlite** (ADR-20): 13 files, 657 assertions, including the aal2 rule (`090`), invitations (`100`), the portal RPC surface (`110`) and the public site (`120`). To repeat on Supabase local (`supabase test db`) once Docker exists |
| Cross-district access tests green | **Done** (part of the matrix) |
| `tools/rls-lint` | **Done** (catalog-based; 0 violations) |
| No secret key in client bundles | **Done locally** (`pnpm bundle-scan` after build; ESLint import ban in public-web). The scan also fails if the local stand-in appears in the portal build (ADR-22) |
| Generated DB types in `packages/db` | **Done** from the PGlite catalog (shape of `supabase gen types`); switch to the CLI with Docker |
| Next.js skeletons (portal, public-web) with Tailwind, next-intl te/en, Inter + Anek Telugu | **Done** (one page each; `next build` passes) |
| Compliance CI gates | **Partly**: typecheck, ESLint, no-hard-coding literal scan, RLS lint, bundle key scan run locally via `pnpm verify`; SCA run by hand once (`pnpm audit`: no known vulnerabilities). **Not wired:** SAST (CodeQL/Semgrep), SCA in CI (`pnpm audit`/OSV), Gitleaks, SBOM (CycloneDX), licence check, DAST (ZAP), axe/Lighthouse. No CI provider is configured yet |
| Supabase local (CLI) | **Not done**: no Docker on the machine (ADR-20) |
| Auth (invite, login, MFA) | **Done on the local stand-in** (ADR-22): login, TOTP enrol/challenge (optional since #45; can be required per role by configuration and is then enforced in the database, ADR-23), reset, invitations, idle timeout, off-boarding. **Supabase path built but not verified** (mocked unit tests only) |
| Protected portal shell, district resolution in the portal URL | **Done**: `/`, `/d/[district]/…` (403 for other districts), manifest-driven sidebar, rail, drawer, phone tabs, Dashboard (empty state), Geography, Staff & users, Invite, My account. Public-site district resolution: **done** (public site slice 1, ADR-24) |
| Role-based navigation tests, Playwright, axe | **Done locally**: Vitest (manifests → nav per permission set) and Playwright + axe against the local stand-in (`pnpm e2e`; see README for counts). Not yet in CI |
| Docs site + Storybook skeleton, design-token component catalogue | **Not started** (tokens exist in `packages/design-tokens`; no Storybook stories for the shell components yet: gap). KB article `docs/kb/auth-sign-in.{en,te}.md` written; Help Centre screens not built |
| Vercel configs | **Not started** (nothing deployed, by rule) |
| **Public site slice 1** (Phase 2a start) | **Done locally**: `content.*` + `analytics.published_figures` with the publication workflow and RLS (DATABASE_DESIGN §10.1), schema `public_site` (anon read surface), site switch per district, district by host with a path fallback (ADR-24), home + About + Schemes (+ scheme pages) + Start a Business + Livelihoods + Projects + Updates + Contact (LGD mandal office finder) + For buyers (read-only) + the GIGW pages, te/en, ISR, per-host robots/sitemap, hreflang, JSON-LD, A− A A+, skip link, phone layout; pgTAP `120`, Vitest, Playwright + axe. **Not built:** Website Manager screens, enquiry/booking/call-back forms, search, slideshow controls, gallery, product and machinery pages, dark/high-contrast modes, revalidation hook (#51). **Content:** none published; every content section shows a "coming soon" state |
| **Website Manager slice 1** (Phase 2b start) | **Done locally (26-Nov-2026)**: staff screens `/d/{district}/website` (Overview, Offices, Who's who, Pages, Updates, Published figures, Approval queue, Preview, Site details) over 17 security-invoker `portal.website_*` functions (DATABASE_DESIGN §10.2), workflow guard v2 (approved items cannot change; stamps from the session), history from the audit log, te + en side-by-side forms with Zod, APM limited to own mandal; pgTAP `130` (144), local-stack integration (portal publish → public transport), Vitest, Playwright + axe (desktop + phone, te + en). **Next (slice 2):** file uploads (photos, PDFs, Storage) with Documents / Gallery / person photos, home-page layout and menu editor, widgets, rich text (#50), Excel import, revalidation hook (#51: 5-minute ISR kept for the pilot), deleting drafts, filters and search, delegated helpline / grievance settings (#56) |
| **Institution Registry + Data Exchange slice 1** (Phase 3 start, Phase 6 import pipeline) | **Done locally (27-Nov-2026)**: schema `inst` at pilot depth (#10: SHG-level records and counts, no person rows): configurable types (ZS, MS, CLF, VO, SHG, FPO, FPG), institutions, time-bound federation links (type hierarchy and same district enforced, geography mismatches flagged), registrations, SHG/FPO counts with as-of dates, computed completeness, trust ladder reported → verified (never one's own change) (DATABASE_DESIGN §4.5); generic Data Exchange framework in schema `exchange` with templates per type, server-side xlsx/csv parsing, map → validate → match → review (explicit conflict decisions) → commit (second person above 200 rows) → rollback while untouched (§9.1, ADR-25); 22 security-invoker `portal.inst_*` / `portal.exchange_*` functions; 7 permission codes; screens `/d/{district}/institutions` (overview, lists per type, record with 5 tabs, add/edit) and `/d/{district}/exchange` (batches, new import, templates, batch wizard). Not yet: persons, office bearers, documents, meetings, exports (OPEN_DECISIONS #69) |
| **PD dashboard slice 1** (Phase 7a) | **Done locally (27-Nov-2026)**: indicator registry (`config.indicators`, 42), programme registry (`proj.programmes`: 34 farm + 17 non-farm strategic targets, 13 fund lines, as data), role default dashboards (`config.dashboards` + widgets, chosen by permission) and `proj.aggregate_reports` with the trust ladder (DATABASE_DESIGN §14.1.1); REFERENCE_DATA_SERP §1–8 loaded for the State (145) and Parvathipuram Manyam (98) as `reference` with source and capture date, both values kept where SERP sources disagree; **District overview** at `/d/{district}` (KPI tiles, strategic-targets board, sectors, entrepreneurs, credit, FNHW; trust badge + source row on every figure; *Awaiting DRDA data* for Vizianagaram), `/targets`, `/figures` (record reported → verify by another person); 8 security-invoker `portal.dashboard_*` / `portal.aggregate_*` functions; pgTAP `160`, Vitest, Playwright + axe (desktop + phone, te + en). **Exit criteria met locally:** every tile links to its source row; trust badges visible. **Not yet:** import through the Data Exchange template (#83; seeded meanwhile), register-backed live counts (#82), other role templates, period/mandal views, approve/publish of figures |
| **Dashboard designer slice 1** (Wave 4, Phase 6 dynamic admin) | **Done locally (30-Nov-2026)**: widget catalogue as data (`config.dashboard_widget_kinds`: the six District overview kinds, a table of indicators, a te + en text note), versioned layouts per role default dashboard with a **state template** and optional **district variant** (`config.dashboard_layouts`, `_versions` draft → published → superseded, immutable once published, restore as a new version; `_widgets` checked by the database against the catalogue and registries), today's page seeded as version 1, the home drawn from the published layout (variant beats template), delegated `dashboard.customise` + permission `dashboard.layout.manage`, 14 security-invoker `portal.dashboard_design_*` functions; portal `/d/{district}/dashboards` (list, designer with palette, settings, move / size / remove buttons, live preview desktop + phone, publish with confirmation, history with restore); pgTAP `350`–`354`, Vitest, Playwright + axe (desktop + phone, te + en). **Exit criterion met locally:** an admin adds a dashboard widget without code. **Next:** other role templates, personal layouts and Required widgets, grid templates, drop a variant, indicator registry screen |
| **CHC and IFC slice 1** (Wave 1B) | **Done locally (27-Nov-2026)**: schemas `chc` (centres, equipment, rate cards, staff-entered hire log, maintenance) and `ifc` (clusters, areas, quarterly action plan, achievements, LSCs, LSC service log) with RLS, the trust guard `core.tg_trust_verify_guard` (reported → verified, not your own last change, edits reset) and 30 security-invoker `portal.chc_*` / `portal.ifc_*` functions (DATABASE_DESIGN §14.4.1, §14.5.1); 8 permission codes in the role bundles; portal `/d/{district}/chc` and `/d/{district}/ifc` (overviews, filtered lists, record pages with tabs, forms, history); counts only (no household or member records, no phone numbers); pgTAP `150` (114) and `151` (80), Vitest, Playwright + axe (desktop + phone, te + en). **Links without foreign keys** to `inst.institutions` / `proj.units` until those modules merge (OPEN_DECISIONS #70). **Next:** institution picker and foreign keys, Anchor / CRP assignments (`proj.assignments`), Excel import (Data Exchange), CHC slots and public booking requests, cashbook, household register, compliance report |
| **Project spine slice 1 + women-entrepreneur pipeline** (Wave 2, Phase 4 start) | **Done locally (28-Nov-2026)**: the ADR-17 spine in schema `proj` (DATABASE_DESIGN §14.1.2): canonical statuses and delay reasons (configuration), versioned project-type templates (legs, project / unit stages mapped to canonical statuses, milestones with SLA offsets, document checklist, district fields, unit rules), projects (generated PRJ codes), legs, units (UNT codes; counts come from units), the append-only event log (stage order without skipping, reasons, delay reasons for late milestones, review state by permission, review by someone other than the author, offline idempotency on client ids, handovers), milestones (planned vs actual), assignments and typed links (place, institution by configured link role, IFC cluster, CHC, programme); 20 security-invoker `portal.proj_*` functions; 8 permission codes; the women-entrepreneur pipeline as a **template** (SERP stages Identified → Credit sanctioned → Grounded, SCHEME_CATALOGUE §2; no member personal data, the owner-member column blocked until the DPDP review); `proj.unit_achievement_values` for the dashboard to use later (not wired); portal `/d/{district}/projects` (list, new from a template, record with Overview · Units · Milestones · Timeline · Team · Links, unit record, record an update, review queue) and `/d/{district}/entrepreneurs` (pipeline by stage, add an entrepreneur, entrepreneur record); pgTAP `180` (138) and `181` (122), Vitest, Playwright + axe (desktop + phone, te + en). **Next:** documents (gating), funding sources and fund events, visits, due diligence, programme targets and the dashboard tiles from units, kanban board and map, assignment-based access for partners and CRPs, Data Exchange import of entrepreneurs |
| **Scheme catalogue, district programmes and targets slice 1** (Phase 4a, Wave 2) | **Done locally (28-Nov-2026)**: catalogue facts on `proj.programmes` (sector, beneficiary type, funding source, eligibility te/en, facts source, stages, measure indicator; additive columns; stages and measure seeded per category from SCHEME_CATALOGUE only, other facts left empty), `proj.programme_districts` (delegated `programme.enable`), `proj.targets` (district or mandal × financial year / quarter; delegated `target.set`; reported → verified by another person; never pre-filled), achievement computed by `proj.programme_achievement` from aggregate figures with a hook for project-spine unit counts (DATABASE_DESIGN §14.1.3); 8 security-invoker `portal.scheme_*` / `portal.target_*` functions; 6 permissions, 6 delegation defaults, module `schemes`; portal screens `/d/{d}/schemes/**` (catalogue, scheme record, two-step target setting, target record with verify / change, state master list / add / edit) and a *District target* column on `/targets`; pgTAP `190`, Vitest, Playwright `schemes.spec.ts` with axe and screenshots (te + en, desktop + phone); KB `docs/kb/schemes.{en,te}.md`; release note `docs/release-notes/2026-11-28-schemes-slice1.md`. Open: #120–#131 |
| **Buyer hub slice 1** (Wave 2, Phase 4 marketing) | **Done locally (28-Nov-2026)**: schema `mkt` (not exposed): empty commodity register, buyer lots (generated code, quantity rule as check constraints, APM check / PD publish guard with separation of duties), hidden producers (`inst.institutions`, link role `mkt_producer`), buyer registry and **staff-entered** enquiries with restricted, masked, audited contacts, call-back check, matches and the audited introduction; 23 security-invoker `portal.mkt_*` functions; `public_site.buyer_lots` / `buyer_lot` through `authz.public_buyer_lots` (DATABASE_DESIGN §14.6.1); 13 permission codes, module `market`; portal `/d/{district}/market` (overview, lots, lot record with producers / preview / history, enquiries, buyers, commodities); public "For buyers" list and lot pages read-only (no enquiry form, OPEN_DECISIONS #141); pgTAP `200`–`203`, Vitest, Playwright + axe (portal and public, desktop + phone, te + en). **Next:** public enquiry form only with the owner's approval (#141), contact encryption (#142), reveal-level screen (#150), lot expiry and enquiry retention (#151), cache revalidation (#152), supply estimates, stock positions, trade leads, price observations, product catalogue link (#145) |
| **Field app slice 1: installable PWA, offline outbox, Sync monitor** (Wave 3, Phase 5 start) | **Done locally (30-Nov-2026)**: module `fieldapp` (ADR-09 step A, MOBILE_ARCHITECTURE §6): the field app at `/f/{district}` inside the portal (same session and RLS; Today · Update · Sent · Me; light, te + en), web app manifest and icons from the brand mark, a hand-written service worker (scope `/f/`; app shell and pages kept for offline use; never `/f/api/*`; cleared at sign-out), an IndexedDB outbox with client ids, replay on reconnect with back-off, conflicts kept as *needs attention*, the sign-out guard; `POST /f/api/sync` into the security-invoker `portal.*` functions (project / entrepreneur updates through `portal.proj_record_event` now; visits, reports and task completion registered as disabled kinds); `field.sync_log` (append-only, RLS by geography) and the portal Sync monitor (`/d/{district}/field-sync`) with the district stale-sync threshold (`core.settings`, read-only for now); permissions `fieldapp.use`, `fieldapp.sync.monitor`; pgTAP `270`, Vitest (outbox on fake-indexeddb), Playwright with offline emulation + axe (phone te + en, monitor desktop te + en). Service worker verified under `next dev` only (OPEN_DECISIONS #271). **Next:** wire visits, reports and task completion (merge), PIN lock, threshold editor, photos, pull of returned reports, production check of the worker |
| **Field visits and reports slice 1** (Wave 3, Phase 5 field operations) | **Done locally (30-Nov-2026)**: the minimal form registry (DATABASE_DESIGN §7.4: `config.forms`, immutable published `config.form_versions` with JSON field definitions, `data.form_submissions` validated **by the database** with `config.form_answer_errors` and by the same rules in `@serp/db/forms`); schema `field` (§8.2): visits (GPS only with consent), reports with the `field_report` workflow (draft → sent → accepted / returned with a reason → sent again as a new version; never reviewed by the author), the append-only report history, IFC consolidation (pull in accepted CRP reports; figures summed, nothing typed twice) and evidence in the private bucket `field-evidence` (storage rule `authz.field_evidence_object`, metadata removed, SHA-256, size from `core.settings`); the task hook `work.complete_from_report` (only if installed); 16 `portal.field_*` functions; 8 permission codes; two **sample** forms until SERP supplies the formats (#240); portal `/d/{district}/field` (overview, visits, reports, my reports, review queue, report record, IFC pull-in, evidence) with a reusable form renderer for the field app; pgTAP `260`–`262`, Vitest, Playwright + axe (desktop + phone, te + en). **Next:** field app shell and offline outbox (PWA slice), `work.tasks` FKs, form builder (Wave 4), official report formats |
| **Tasks slice 1: one task model, reminders and escalation** (Wave 3, Phase 5 field operations) | **Done locally (30-Nov-2026)**: schema `work` (not exposed, DATABASE_DESIGN §8.1.1): reminder rules (platform default + delegated district override), task templates (monthly / weekly / once, owner by permission over a geography, form key; two configuration examples, disabled), tasks (every §8.1 source allowed; manual and template and milestone tasks built), watchers, append-only reminders, escalations and task history; the jobs as idempotent SQL functions behind `work.run_due(p_now)` (generator, milestone tasks, reminders, escalation ladder with acknowledge hold and blocked-too-long) and the field-report contract `work.complete_from_report`; 21 security-invoker `portal.work_*` functions; 9 permission codes, 2 delegated capabilities; portal `/d/{district}/tasks` (My tasks with the in-app inbox, team board, record, new / edit, templates, reminder rules) and the protected job route `POST /api/jobs/work` (not scheduled, #225); pgTAP `250` (170) and `251` (80), Vitest, Playwright + axe (desktop + phone, te + en). **Next:** schedule the job, circular / visit / due-diligence / fund-rule / document sources, checklist and comments, email digest once a provider is approved, state roll-up, `integ.event_outbox` events |
| **Platform Control: districts, modules, feature flags, maintenance** (Wave 4, Phase 6 dynamic admin) | **Done locally (Wave 4)**: `/d/{district}/platform` (ADR-26): districts list and record (status with a reason, typed suspension, branding and contact as form fields, domain rows as configuration only), onboarding a planned LGD district with default modules, module lifecycle per district with dependency checks (`district_modules_20_guard`) and delegated `module.enable`, nav hiding and a "not enabled in this district" notice, archived / disabled read-only in the database on the buyer hub and CHC tables (`authz.module_writable`), `core.feature_flags` with `featureEnabled` (field app install hint), maintenance banner and read-only mode (portal-side block; database on the pattern tables). pgTAP 330–334; e2e `platform.spec.ts`. Next: OPEN_DECISIONS #370, #371 |
| **Audit explorer and recycle bin** (Wave 4, Phase 6 Platform Control safety nets) | **Done locally (1-Dec-2026)**: `/d/{district}/audit` (audit.event.read: district / geography / state-wide / platform reading modes decided by `audit.reader_mode`; IST date, module or record type, action, actor and record filters; keyset pages of 50; field-level diff with masking from `core.settings audit.masked_fields`; event detail with a link back to the record; capped, audited CSV export with formula-injection escaping) and `/d/{district}/recycle-bin` (registry `config.recycle_bin_tables` of 5 tables; restore through `portal.recycle_restore` under the table's own RLS and guards; Super Admin purge with typed confirmation, refused on any foreign key; daily retention job `core.recycle_purge_due` on pg_cron, `recycle_bin.retention_days` = 30); Website Manager product Delete into the bin. DATABASE_DESIGN §11.1-§11.2; pgTAP `340`-`344`; e2e `audit.spec.ts`; OPEN_DECISIONS #380-#394. **Not yet:** View as user (#394), purge of old audit partitions (#386) |
| **Form builder** (Wave 4, Phase 6 dynamic admin) | **Done locally (01-Dec-2026)**: district forms (`config.forms.district_id`, keys `<module>.<district>.<name>`), `field.form.manage` + delegated `forms.manage` (State / District Admin), one open draft, published versions immutable, supersede vs retire, `show_if` `equals` / `not_equals` / `in` in both validators held to one shared fixture, Telugu required to publish, impact confirmation for answered questions; 11 `portal.form_*` functions; `/d/{district}/forms` (list, new, record with versions / compare / preview, builder with live preview and "Check with the database"); the portal report form and the field app pick up a new district version without a deploy; pgTAP `320`-`324`, Vitest, Playwright + axe (desktop + phone, te + en). **Next:** official SERP formats (#240), more field types (#360), per-district switch for state forms (#363) |

## 3. Definition of done (every module)

From the module prompt, applied to every module:

- [ ] Impact analysis: architecture, migrations, components, dependencies, tables, RLS, permissions, dashboards. No duplication.
- [ ] Migration(s) with RLS + select/insert/update policies via `authz.*` (no delete policy) + audit trigger + geo_path trigger
- [ ] pgTAP tests: role × district × action
- [ ] Manifest updated (permissions, navigation, indicators, widgets, forms)
- [ ] CRUD with Zod validation (server), optimistic locking
- [ ] Search, filters, pagination, saved views
- [ ] Loading / empty / error / access-denied states
- [ ] Audit events for privileged actions and exports
- [ ] Responsive (360 px → desktop), keyboard and screen-reader checked
- [ ] te/en strings
- [ ] Vitest unit + Playwright e2e per relevant role
- [ ] Docs updated (module README + affected design docs)
- [ ] Documentation set per DOCUMENTATION_STRATEGY §4: OpenAPI annotations, event/tool descriptions, `COMMENT ON` for tables, Storybook stories, KB article (te + en) with `helpKey`, release note
- [ ] Compliance gates green (GOVERNMENT_COMPLIANCE §3). No hard-coded district, scheme or role values.
- [ ] Report of what actually works, run against the test results

## 4. Testing strategy

| Level | Tool | Gate |
|---|---|---|
| Unit | Vitest | PR |
| DB / RLS | pgTAP via `supabase test db` | PR (migrations) |
| RLS coverage lint | `tools/rls-lint` | PR |
| Integration (server actions vs local Supabase) | Vitest + Supabase CLI | PR |
| E2E per role | Playwright with seeded users per role and district | PR (smoke), nightly (full) |
| Accessibility | axe (Playwright) | PR on UI changes |
| Performance | Lighthouse CI budgets (public), k6 load test (portal) | Nightly / release |
| Security | dependency audit, secret scan, bundle key scan, pen test | Daily / release / pre-go-live |

## 5. Environments and deployment

| Env | Database | Apps | Data |
|---|---|---|---|
| Local | Supabase CLI (Docker) | `pnpm dev` (public on :3000, portal on :3001) | Synthetic seed, clearly labelled |
| Dev | Hosted Supabase project `dev` | Vercel previews | Synthetic + reference |
| Staging | Hosted `staging` | Vercel preview (protected) | Reference + masked samples |
| Production | Hosted `prod` (region per decision #2) | Vercel production (protected, manual promotion) | Real, approved only |

- Migrations go through CI (`supabase db push`) with a manual approval gate for staging and production. Destructive migrations require written approval.
- Production deploys only with explicit authorisation. Never from a local machine.
- Vercel projects: `district-public-web` (all district domains attached) and `district-portal`.

### 5.1 What is live now (26-Nov-2026, authorised by the project owner)

The target set-up above (separate dev, staging and production projects, CI with approval gates) is not in place yet. Until it
is, there is **one hosted environment that is also production**:

| Part | Where | Access |
|---|---|---|
| Code | GitHub `aiwithsrinivas/SERP` (private), branch `main` | Project team |
| Database | Supabase project `SERP` (`grpcrobgbczjjdixxvfx`), region ap-south-1 (Mumbai), Postgres 17 | Invite-only sign-in (public sign-up off); password ≥ 8 (#44); two-step optional (#45) |
| Staff portal | Vercel `serp-portal` (root `apps/portal`), https://serp-portal.vercel.app | Public sign-in page; accounts by invitation only |
| Public site | Vercel `serp-public-web` (root `apps/public-web`), https://serp-public-web.vercel.app | Public. A placeholder until real district content is approved and published |
| Prototype | Vercel `serp-prototype` (static copy of `prototype/`) | Vercel sign-in only. Not public: it shows sample data with official emblems and names |

- **Release flow:** a change that passes `pnpm verify` (and `pnpm e2e` for UI changes) is pushed to `main`. Vercel's GitHub
  integration deploys both apps to production; preview deployments of other branches stay behind Vercel sign-in. New
  migrations are applied to Supabase after the tests pass (`supabase db push --remote`, dry run first). Destructive
  migrations, domain/DNS changes and opening the prototype still need the owner's approval.
- **Secrets:** Supabase URL, publishable key, secret key (sensitive), session secret (sensitive) and `PORTAL_ORIGIN` are set on
  `serp-portal` only (production and preview). `serp-public-web` has no Supabase secret.
- **Known gaps before real staff use:**
  - The Vercel Hobby plan is for non-commercial use; move to Pro or a SERP-owned account.
  - No custom domain yet.
  - No invitation email provider yet (#39).
  - No staging project.
  - CI gates (SAST, SCA, secrets scan, DAST, a11y) are not wired.
  - Logs are not yet retained for 180 days in India (CERT-In).

## 6. District rollout playbook (after pilot approval)

Per district: discovery call (1 day) → geography + staff CSVs → district pack in `districts/<code>/` → onboarding wizard → reference import → content approval → domain + DNS → training (2 days) → go-live. **Target: 2–3 districts per week**, with no engineering work per district.
