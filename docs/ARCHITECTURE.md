# ARCHITECTURE — SERP District Development & Livelihood Intelligence Platform

| | |
|---|---|
| **Status** | Phase 0 — proposed, for review. No code written yet. |
| **Version** | 0.1 · 24-Nov-2026 |
| **Pilot districts** | Vizianagaram (first active), Parvathipuram Manyam (second) |
| **Target** | All 28 districts of Andhra Pradesh through configuration, with no separate builds |
| **Stack (confirmed)** | Next.js (App Router) + TypeScript + Tailwind CSS · Supabase (PostgreSQL, Auth, Storage, RLS) · Vercel |

Related documents: [PROJECT](PROJECT.md) · [DATABASE_DESIGN](DATABASE_DESIGN.md) · [SECURITY_DESIGN](SECURITY_DESIGN.md) · [ROLE_PERMISSION_MATRIX](ROLE_PERMISSION_MATRIX.md) · [PLATFORM_CONTROL_INTEGRATIONS_AI](PLATFORM_CONTROL_INTEGRATIONS_AI.md) · [GOVERNMENT_COMPLIANCE](GOVERNMENT_COMPLIANCE.md) · [DOCUMENTATION_STRATEGY](DOCUMENTATION_STRATEGY.md) · [SCHEME_CATALOGUE](SCHEME_CATALOGUE.md) · [DESIGN_DIRECTION](DESIGN_DIRECTION.md) · [PUBLIC_WEBSITE_SITEMAP](PUBLIC_WEBSITE_SITEMAP.md) · [PORTAL_SCREEN_INVENTORY](PORTAL_SCREEN_INVENTORY.md) · [MOBILE_ARCHITECTURE](MOBILE_ARCHITECTURE.md) · [IMPLEMENTATION_ROADMAP](IMPLEMENTATION_ROADMAP.md) · [OPEN_DECISIONS](OPEN_DECISIONS.md) · [REFERENCE_DATA_SERP](REFERENCE_DATA_SERP.md)

---

## 1. Architecture in one page

**One platform, many districts.** A district is a *tenant*: a row in a registry with its own configuration, hostname, geography, users and data. It is never a copy of the code.

**Three channels on one backend.** The public website, the staff portal and the field app all use the same database, authentication system and permission model.

**Stable core, configurable edges.** Business entities that don't change (SHG, VO, FPO, enterprise, loan…) are proper relational tables. Things that vary by district or scheme are versioned configuration, not code: forms, workflows, dashboards, menus, indicators, scheme lists and targets.

**Schemes are data, modules are code.** Adding a new scheme, mission or fund line means adding a programme (`proj.programmes`); a new kind of project is a versioned project-type template (ADR-17). Only a genuinely new *kind* of activity needs a new module (e.g. CHC equipment hire with bookings and revenue).

**Security lives in the database.** Every district-owned row carries `district_id` and a geography path. Row Level Security (RLS) enforces district, geography and permission rules, so the UI is never the security boundary.

**Every figure carries a trust level:** `reference → reported → verified → approved → published`. Dashboards show which level a figure is at. The public site reads only *published* figures.

**It complements SERP systems and doesn't replace them.** Data comes in through governed Excel/CSV imports that record provenance. There is no scraping and no assumed API. Integration adapters are added only when a system owner approves.

**Nothing is hard-coded.** Districts, roles, schemes, forms, workflows, menus, thresholds, text, integrations and AI agents are configuration ([GOVERNMENT_COMPLIANCE §4](GOVERNMENT_COMPLIANCE.md)). The **Platform Super Admin controls everything**. State and District Admins control what is delegated to them ([PLATFORM_CONTROL_INTEGRATIONS_AI §1](PLATFORM_CONTROL_INTEGRATIONS_AI.md)).

**Open by design, inside the login.** The portal has a versioned REST API, signed webhooks, no-code automations, a connector framework for government APIs, MCP (consume and provide) and an **AI Studio** for building agents. Public district sites stay content-only (plus an optional WhatsApp/contact widget).

**Built to be audited.** GIGW 3.0, WCAG 2.1 AA, CERT-In and OWASP ASVS L2 controls are in the CI gates from the first commit. Documentation (developer, API, database, knowledge base) is produced with every feature ([DOCUMENTATION_STRATEGY](DOCUMENTATION_STRATEGY.md)).

---

## 2. System context

```mermaid
flowchart LR
  subgraph Users
    CIT[Citizens / Buyers / Media]
    SERP[SERP State officials]
    DIST[District officials<br/>PD · DPM · APM · DC · Admin]
    FIELD[Field staff<br/>CRP · IFC Anchor]
  end

  subgraph Platform["SERP District Platform (one codebase, one database)"]
    PUB[Public District Websites<br/>vizianagaram.domain · manyam.domain · ...]
    POR[Staff Portal<br/>portal.domain]
    APP[Field App<br/>PWA → Android/iOS]
    SB[(Supabase<br/>PostgreSQL + Auth + Storage)]
  end

  subgraph External["Existing systems (owned by others)"]
    TCS[SERP / TCS MIS]
    OTH[HRMS · CBO accounting · Bank / Stree Nidhi systems]
  end

  CIT --> PUB
  SERP --> POR
  DIST --> POR
  FIELD --> APP
  FIELD --> POR
  PUB --> SB
  POR --> SB
  APP --> SB
  TCS -. "approved Excel/CSV exports<br/>(API adapters only after approval)" .-> POR
  OTH -. approved exchange only .-> POR
```

---

## 3. Deployment topology

```mermaid
flowchart TB
  subgraph DNS["DNS — [APPROVED_DOMAIN]"]
    D1[vizianagaram.domain]
    D2[manyam.domain]
    D3["&lt;district&gt;.domain (future)"]
    D4[portal.domain]
  end

  subgraph Vercel
    V1["Project: district-public-web<br/>(one project, many domains)"]
    V2["Project: district-portal"]
  end

  subgraph Supabase["Supabase (region per OPEN_DECISIONS #2)"]
    PG[(PostgreSQL<br/>RLS · pg_cron · ltree)]
    AU[Auth]
    ST[Storage<br/>public + private buckets]
    EF[Edge Functions<br/>notifications · scheduled jobs]
  end

  D1 & D2 & D3 --> V1
  D4 --> V2
  V1 -- "publishable key only<br/>(reads published data)" --> PG
  V2 -- "user session (JWT) → RLS" --> PG
  V2 --> AU
  V2 --> ST
  EF -- "secret key (server only)" --> PG
```

**Key decisions**

| Decision | Choice | Why |
|---|---|---|
| Public site hosting | **One** Vercel project (`district-public-web`) with every district's domain attached | Adding a district means attaching a domain, not creating a project. Avoids 28 projects. |
| Portal hosting | One Vercel project (`district-portal`) at `portal.[domain]` | Single login point. State users can work across districts. |
| Public site keys | Publishable (anon) key only. **No secret key in public-web.** | Even if public-web is compromised, RLS only allows reading published rows. |
| Portal data access | As the logged-in user (cookie session via `@supabase/ssr`), so RLS always applies | No "god mode" queries from the UI. |
| Secret key usage | Only inside Edge Functions / server jobs for operations that cannot run as a user (inviting users, scheduled rollups, notifications) | Keeps the blast radius small. |
| Environments | local (Supabase CLI + Docker) → dev → staging → production | Previews use staging, never production. |

---

## 4. Multi-district tenancy

### 4.1 Model: shared database, shared schema, row-level isolation

| Option | Verdict |
|---|---|
| Separate database per district | Rejected: 28 migrations, 28 backups, and no state-level rollups. |
| Separate schema per district | Rejected: migration fan-out and RLS complexity. |
| **Shared schema + `district_id` + RLS** | **Chosen.** Simplest to operate, scales to 28 districts easily, and makes state rollups trivial. |

### 4.2 District registry (`core.districts`)

Each district row holds: code (`vizianagaram`), names (en/te), LGD code, status (`planned / onboarding / pilot / live / suspended`), branding (logo, hero image, accent token), contact block, default locale, enabled modules and feature flags.

Hostnames live in `core.district_domains` (hostname → district, `is_primary`, `status`).

### 4.3 District resolution

```mermaid
sequenceDiagram
  participant B as Browser
  participant P as public-web proxy (middleware)
  participant C as Cache (revalidate on change)
  participant DB as core.district_domains

  B->>P: GET https://vizianagaram.domain/te/fpos
  P->>C: lookup host "vizianagaram.domain"
  alt cache miss
    C->>DB: select district by hostname (status = live/pilot)
  end
  C-->>P: district_id, code, locale default
  P-->>B: render /[locale]/fpos with district context
  Note over P: unknown or suspended host → 404, never a "default district"
```

| Channel | How the district is decided | Enforced by |
|---|---|---|
| Public site | Request **hostname** → `district_domains` lookup. Host headers are validated against the allow-list. | Lookup + RLS (`published` rows of that district only) |
| Portal | **URL segment** `portal.domain/d/{district-code}/…`, validated against the user's assignments on every request | Server-side authorisation + RLS |
| Field app | The user's assignment(s). The active district is chosen at login when there is more than one. | RLS |

The portal puts the district in the URL so that links are shareable and unambiguous, and so a state user can open two districts in two tabs. A user with a single district is redirected there automatically. The district switcher is shown only to users with more than one district.

### 4.4 Onboarding a new district (target: days, not months)

```
1. State Admin creates the district in the portal (or runs `pnpm district:onboard <code>`).
2. Load the geography master (mandals → clusters → villages) from the approved CSV.
3. Apply branding and content from districts/<code>/ (logo, hero, about text). All drafts.
4. Enable modules and schemes for the district (inherits state defaults).
5. Invite district users; assign roles and geography scope.
6. Load the reference/opening data through the Data Exchange Centre (provenance recorded).
7. District Admin reviews and approves public content and figures.
8. Attach <code>.domain to the district-public-web Vercel project and add a DNS record.
9. Set the status pilot → live.
```

No code change, no new deployment and no new database.

---

## 5. Application architecture

### 5.1 Layering (modular monolith)

```mermaid
flowchart TB
  subgraph Apps
    A1[apps/public-web]
    A2[apps/portal]
    A3[apps/field-app]
  end
  subgraph Modules["modules/* — business domains (each has a manifest)"]
    M1[cbo] --- M2[livelihoods] --- M3[strategic-targets] --- M4[credit]
    M5[fpo] --- M6[ifc] --- M7[chc] --- M8[fnhw] --- M9[...]
  end
  subgraph Engines["packages/* — platform engines"]
    E1[module-sdk] 
    E2[forms-engine]
    E3[workflow-engine]
    E4[indicators]
    E5[data-exchange-core]
    E6[permissions + auth + district-context]
    E7[ui + design-tokens + i18n]
    E8[db — generated types & clients]
  end
  DB[(Supabase PostgreSQL<br/>schemas per domain + RLS)]

  Apps --> Modules --> Engines --> DB
  Apps --> Engines
```

**Rules**

1. Apps compose modules. Apps contain routing, layout and the shell, not business logic.
2. Modules own their domain: screens, server actions, queries, forms, indicators and public sections.
3. A module may depend only on engines and on modules listed in its manifest's `dependsOn`. Circular dependencies fail the build.
4. Engines know nothing about specific schemes.
5. The database is the final authority on access (RLS). The server repeats the checks for better error messages. The UI only hides what the user can't do.

### 5.2 Module manifest — how every domain plugs in

Every module exports one manifest. The platform reads the manifests to build menus, permission catalogues, dashboard widget palettes, public sections and the module registry. Modules are **enabled per district** in `core.district_modules`.

```ts
// modules/credit/manifest.ts (illustrative)
export default defineModule({
  key: 'credit',
  version: '1.0.0',
  name: { en: 'Credit & Finance', te: '<<telugu label — to be supplied>>' },
  dependsOn: ['core', 'cbo', 'programmes'],
  permissions: [
    'credit.read', 'credit.create', 'credit.update',
    'credit.verify', 'credit.approve', 'credit.export',
  ],
  navigation: [
    { label: 'Credit & Finance', href: '/credit', permission: 'credit.read', icon: 'landmark' },
  ],
  indicators: ['credit.target_amount', 'credit.achieved_amount', 'credit.recovery_pct'],
  widgets: ['credit.fund-source-summary', 'credit.mcp-pipeline'],
  forms: ['credit.mcp_entry@1'],
  workflows: ['field_report@1'],
  publicSections: ['credit.highlights'],
  migrations: 'supabase/migrations/*_credit_*.sql',
});
```

### 5.3 Platform engines

| Engine | Responsibility | Storage |
|---|---|---|
| **Permissions & auth** | Permission catalogue, roles as bundles of permissions, assignments with geography/module scope, `can(user, permission, district, geoPath)` | `iam.permissions`, `iam.roles`, `iam.role_permissions`, `iam.user_assignments`, `authz.*` functions |
| **District context** | Resolve the district per request. Expose branding, locale, enabled modules and feature flags. | `core.districts`, `core.district_domains`, `core.district_modules` |
| **Forms engine** | Metadata-driven forms: sections, fields, options, validation, conditional logic. Versions are immutable once published. Renders on web and mobile. | `config.form_definitions`, `config.form_versions`, `data.form_submissions` |
| **Workflow engine** | State machines with permissioned transitions, approval levels, SLAs and escalation. Each workflow is versioned. Used by field reports, content publishing, imports and achievement verification. | `config.workflow_definitions`, `wf.instances`, `wf.events` |
| **Indicator Registry** | One definition per metric: formula, unit, period, aggregation, source and trust level. Feeds dashboards, reports and the public site. | `config.indicators` (definitions), `analytics.indicator_values`, `analytics.published_figures` |
| **Data exchange** | Template → upload → map → validate → match → preview → commit → reconcile → rollback | `exchange.*` |
| **Module SDK** | `defineModule`, registry, navigation and widget composition, dependency checks | code + `core.modules` |
| **UI + design tokens** | One set of tokens, two themes (portal and public), district branding through token overrides | `packages/ui`, `packages/design-tokens` |
| **i18n** | Telugu + English for interface strings (message catalogues) and content (per-locale fields) | `packages/i18n` + `*_te / *_en` columns |

### 5.4 Schemes vs modules: the scaling rule

```mermaid
flowchart LR
  Q{New requirement} -->|"Same kind of activity:<br/>identify → sanction → ground,<br/>targets vs achievement"| S[Add a programme<br/>(proj.programmes)<br/>or a project-type template]
  Q -->|"New kind of entity with its own lifecycle<br/>(e.g. CHC equipment bookings)"| M[Build a new module<br/>(manifest + tables + screens)]
  Q -->|"Only extra fields on an existing record"| F[Add fields to a form version<br/>(no schema change)]
```

The **project lifecycle spine** ([CORE_FOUNDATION](CORE_FOUNDATION.md), [ADR-17](adr/ADR-17-project-lifecycle-spine.md); tables in [DATABASE_DESIGN §14.1](DATABASE_DESIGN.md)) covers every target-vs-achievement scheme seen in the SERP dashboards: 34 farm strategic targets, 17 non-farm strategic targets, the women-entrepreneur pipeline, FNHW interventions, credit fund sources and more. The scheme catalogue is in [SCHEME_CATALOGUE](SCHEME_CATALOGUE.md). The earlier Generic Intervention Model (DATABASE_DESIGN §5) is its conceptual origin.

---

## 6. Domain module map (full scope)

| # | Module key | Covers | Kind |
|---|---|---|---|
| 1 | `core` | District registry, domains, modules, settings, periods | Platform |
| 2 | `geography` | **Geography master for all 28 districts** (LGD-sourced mandals, villages; SERP clusters; habitations), cascading dropdowns, manual additions with approval, LGD sync with diff review, boundaries. See DATABASE_DESIGN §3.1. | Platform |
| 3 | `identity` | Users, staff profiles, roles, permissions, assignments | Platform |
| 4 | `institutions` | **Institution Registry**: ZS, MS, VO, SHG, **FPO**, FPG, CLF as configurable types. Each has a profile, registrations, documents, members, office bearers, federation links, bank, meetings, schemes and history. Persons, CRPs, e-naaris, FRS and geo-fencing indicators. See DATABASE_DESIGN §4. | Domain |
| 5 | `programmes` | Programme registry (schemes, missions, fund lines), district enablement, targets per geography and period, aggregate reports. On the project spine shared with `projects` (ADR-17, DATABASE_DESIGN §14.1) | Domain (generic engine) |
| 6 | `entrepreneurs` | Women-entrepreneur pipeline (identified → credit sanctioned → grounded), new/existing, farm/non-farm, sector | Domain |
| 7 | `livelihoods` | Sector activities: agriculture, horticulture, livestock, fisheries, sericulture, apiculture, manufacturing, services, trading | Domain |
| 8 | `strategic-targets` | 34 farm + 17 non-farm strategic targets (as programmes with targets, ADR-17) | Domain (configuration-heavy) |
| 9 | `credit` | Bank Linkage, Stree Nidhi, Unnathi, CIF, CEF, PMEGP, PMFME, Mudra, SVEP, OSF, Lakhpati Didi, internal lending; MCP/ACLP pipeline; targets, achievement, recovery | Domain |
| 10 | `agriculture` | Farmers, farms, crop cycles, natural farming | Domain |
| 11 | `fpo` | FPO *operations* (business activity, value chains, procurement, sales). FPO records, shareholders, board and documents live in the Institution Registry. | Domain |
| 12 | `ifc` | Integrated Farming Clusters, anchor persons, cluster plans | Domain |
| 13 | `chc` | Custom Hiring Centres: equipment, hiring, usage, revenue | Domain |
| 14 | `enterprises` | Enterprises / units, assets, grounding evidence | Domain |
| 15 | `fnhw` | Food baskets, nutri enterprises, cold-pressed oil, kitchen gardens, bio-resource centres, circular-economy units | Domain |
| 16 | `social` | Non-livelihood interventions: pensions visibility, gender, disability, health and education linkages (catalogue first, depth later) | Domain (phase 2+) |
| 17 | `field-ops` | Tasks, visits, CRP reports, IFC reports, evidence, sync | Operations |
| 18 | `content` | Public pages, news, events, success stories, gallery, documents | Public |
| 19 | `products` | SHG/FPO product catalogue and enquiries (not e-commerce) | Public |
| 20 | `data-exchange` | Imports, exports, reconciliation, external system registry | Platform |
| 21 | `analytics` | Indicators, rollups, dashboards, reports | Platform |
| 22 | `notifications` | In-app first; SMS, WhatsApp and email adapters after approval | Platform |
| 23 | `audit` | Append-only audit trail, privileged-action log | Platform |
| 24 | `platform-control` | Super Admin console: districts, modules, delegation, feature flags, recycle bin, view-as-user, system health | Platform |
| 25 | `integration-hub` | REST API clients and keys, webhooks, inbound hooks, automations, connectors (government APIs), MCP registry, data-sharing consumers | Platform |
| 26 | `ai-studio` | Agent builder, tool catalogue, knowledge sources, runs, approvals, budgets | Platform |
| 27 | `knowledge-base` | Help Centre, contextual help, learning paths (te/en) | Platform |
| 28 | `projects` | **District Projects**: district-owned project types (own fields, stages, documents), sanction references, Gramanidhi reference/status, FPO due diligence, fund-tracking ledger (sanction → release → transfer → spend → UC), assets and outcomes. Same spine as `programmes` (ADR-17). See DISTRICT_PROJECTS_AND_SERVICES. | Domain |
| 29 | `circulars` | SERP letters and circulars → AI-proposed action items → confirmed tasks with deadlines | Operations |
| 30 | `work` | Tasks, schedules, district calendar, reminders, escalations, daily digests (generalises field tasks) | Operations |
| 31 | `chc` (extended) | CHC implements, availability calendar, **public booking requests** (OTP), usage, maintenance, revenue | Domain |
| 33 | `market` | **Produce & buyers**: commodity supply consolidation, supply calendar, public "For buyers" hub (lots with producer identity hidden until the DRDA introduces the buyer, ADR-19) with purchase enquiries, lot matching and introductions, buyer registry, trade-lead pipeline, export readiness, price comparison | Domain |
| 32 | `support` | Help desk for staff and CRPs, routed and tracked, feeding the Knowledge Base | Platform |

### 6.1 Module dependency map

```mermaid
flowchart BT
  core --> geography --> identity
  identity --> cbo
  identity --> programmes
  geography --> programmes
  cbo --> entrepreneurs
  programmes --> entrepreneurs
  programmes --> strategic-targets
  programmes --> credit
  cbo --> credit
  programmes --> livelihoods
  cbo --> livelihoods
  agriculture --> fpo
  cbo --> fpo
  fpo --> ifc
  agriculture --> ifc
  fpo --> chc
  programmes --> fnhw
  livelihoods --> enterprises
  enterprises --> products
  fpo --> products
  cbo --> field-ops
  programmes --> field-ops
  workflow[[workflow-engine]] --> field-ops
  workflow --> content
  forms[[forms-engine]] --> field-ops
  analytics --> dashboards[[dashboards / reports / public figures]]
  credit & livelihoods & fnhw & strategic-targets & cbo & fpo --> analytics
  data-exchange --> cbo & programmes & credit & fpo
```

(Read arrows as "is used by". Engines are shown in double brackets.)

---

## 7. Data flow and the trust ladder

```mermaid
flowchart LR
  subgraph In["Ways data enters"]
    I1[Field app / portal forms<br/>CRP, IFC, DC]
    I2[Data Exchange imports<br/>SERP/TCS exports, Excel]
    I3[Reference capture<br/>published SERP figures]
  end
  I1 --> R[reported]
  I2 --> R
  I3 --> REF[reference]
  R -->|reviewer checks evidence| V[verified]
  V -->|competent officer approves| A[approved]
  A -->|publisher selects for public| P[published]
  REF -.->|"may be shown publicly as 'Source: SERP, as of date'<br/>only if policy allows (OPEN_DECISIONS #9)"| P
  A --> DASH[Internal dashboards<br/>show level badges]
  V --> DASH
  R --> DASH
  P --> SNAP[(analytics.published_figures<br/>dated, immutable snapshots)]
  SNAP --> WEB[Public district website]
```

- Internal dashboards can show figures at every level, each with a visible badge (`Reported`, `Verified`, `Approved`, `Reference`).
- The public site reads **only** `published_figures`, which are immutable, dated snapshots with a source note. Publishing a new figure creates a new snapshot. History is kept.
- Reference figures (e.g. counts taken from serp.ap.gov.in on 24-Nov-2026) are loaded with `trust_level = reference`, `source_system = 'serp_public_site'` and a capture date. This lets the SERP demo show real numbers honestly without claiming they were verified locally.

---

## 8. Reporting and analytics

| Layer | Implementation |
|---|---|
| Operational queries | Direct table queries under RLS (lists, detail pages) |
| Indicator computation | SQL functions per indicator, registered in `config.indicators` (type: `count`, `sum`, `ratio`, `custom_sql`, `aggregate_report`) |
| Rollups | `analytics.indicator_values` keyed by (indicator, district, geo_unit, period, trust_level). Refreshed by `pg_cron` and on workflow approval events. |
| Drill-down | District → Mandal → Cluster → Village → Institution → Activity using `ltree` geography paths |
| Dashboards | `config.dashboards` + `config.dashboard_widgets`, assigned per role (state template plus district override) |
| Exports | Server-side XLSX/CSV, permission `*.export`, logged in the audit trail, CSV-injection-safe |
| Public | `analytics.published_figures` only |
| Charts | One chart library wrapped in `packages/ui/charts` (Recharts proposed; ECharts if maps or heavy charts need it) |

---

## 9. Security architecture (summary)

Details: [SECURITY_DESIGN](SECURITY_DESIGN.md).

```mermaid
flowchart LR
  U[User request] --> E1[Edge: host allow-list,<br/>rate limit, headers]
  E1 --> E2[Server: session valid?<br/>district in user's scope?<br/>permission for action?]
  E2 --> E3[Database RLS:<br/>authz.can(permission, district_id, geo_path)]
  E3 --> E4[Audit trigger<br/>who · what · before/after]
```

- Four layers: edge, server, database and audit. The **database layer is mandatory and tested**. The others improve user experience and defence in depth.
- Permissions are checked by permission code (`shg.update`), never by role name.
- Every table with `district_id` **must** have RLS enabled and policies for select, insert and update. Deletes are soft (an update); a hard purge goes only through an approved admin RPC (SECURITY_DESIGN §2.3). A CI lint fails the build otherwise.
- PII is minimised: no Aadhaar or bank account numbers are stored in the pilot, and phone numbers are masked by default (see SECURITY_DESIGN §6).

---

## 10. Repository structure

```
serp-district-platform/
├── apps/
│   ├── public-web/                 # Next.js — every district's public site, resolved by hostname
│   │   └── src/
│   │       ├── proxy.ts            # host → district, locale negotiation, security headers
│   │       └── app/[locale]/       # home, about, programmes, institutions, fpos, livelihoods, ...
│   ├── portal/                     # Next.js — staff portal at portal.[domain]
│   │   └── src/app/
│   │       ├── (auth)/login/
│   │       └── d/[district]/       # all district-scoped screens; modules mount here
│   ├── api/                        # REST API v1 + webhook receiver + MCP server (api.[domain], mcp.[domain])
│   ├── docs/                       # developer docs + API reference site (docs.[domain], behind login)
│   └── field-app/                  # Phase 8 — Expo / React Native (see MOBILE_ARCHITECTURE)
│
├── modules/                        # one workspace package per business domain
│   ├── cbo/  programmes/  entrepreneurs/  livelihoods/  strategic-targets/
│   ├── credit/  agriculture/  fpo/  ifc/  chc/  enterprises/  fnhw/  social/
│   ├── field-ops/  content/  products/  data-exchange/  analytics/  notifications/
│   ├── platform-control/  integration-hub/  ai-studio/  knowledge-base/
│   └── <module>/
│       ├── manifest.ts             # the module contract (§5.2)
│       ├── server/                 # queries, server actions (zod-validated)
│       ├── ui/                     # portal screens & components
│       ├── public/                 # public-site sections
│       ├── forms/                  # seeded form definitions
│       ├── indicators/             # indicator definitions
│       └── tests/
│
├── packages/
│   ├── ui/                         # component library (portal + public themes)
│   ├── design-tokens/              # colour, type, spacing tokens; district overrides
│   ├── db/                         # generated Supabase types, server/browser client factories
│   ├── auth/                       # session helpers, route guards
│   ├── permissions/                # permission codes, can() helpers (mirror DB authz)
│   ├── district-context/           # resolver + React context
│   ├── module-sdk/                 # defineModule, registry, nav/widget composition
│   ├── forms-engine/               # schema → renderer (web; mobile renderer reuses schema)
│   ├── workflow-engine/            # transition client + UI (timeline, action bar)
│   ├── indicators/                 # indicator client, formatting, trust badges
│   ├── data-exchange-core/         # parsers (xlsx/csv), mapping, validation pipeline
│   ├── i18n/                       # te/en catalogues, formatters (Indian number format)
│   ├── validation/                 # shared zod schemas
│   ├── connectors/                 # ConnectorAdapter interface + optional adapters (LGD, API Setu, ...)
│   ├── ai-runtime/                 # AgentRuntime interface (Managed Agents | Messages API tool runner), tool catalogue
│   ├── api-kit/                    # route definitions → OpenAPI generation, auth for API clients, rate limits
│   ├── shared-utils/
│   └── config/                     # eslint, tsconfig, tailwind presets, compliance lint rules
│
├── supabase/
│   ├── config.toml
│   ├── migrations/                 # <timestamp>_<module>_<change>.sql — reviewed, never edited after merge
│   ├── seed/                       # platform seed: roles, permissions, scheme catalogue, periods
│   ├── functions/                  # edge functions: notify, rollups, invite-user
│   └── tests/                      # pgTAP: RLS matrix, constraints, functions
│
├── districts/                      # district onboarding packs (no code)
│   ├── vizianagaram/
│   │   ├── district.config.ts      # names, codes, branding, enabled modules, locale
│   │   ├── geography/              # mandals.csv, clusters.csv, villages.csv
│   │   ├── content/                # about, intro (draft until approved)
│   │   └── reference-data/         # SERP reference figures with source + capture date
│   └── parvathipuram-manyam/
│
├── tools/
│   ├── district-onboard/           # validates and loads a district pack
│   ├── module-scaffold/            # generates a module skeleton + manifest
│   └── rls-lint/                   # fails CI if a district table lacks RLS/policies
│
├── docs/                           # this document set
├── CLAUDE.md                       # rules for AI-assisted development
├── turbo.json · pnpm-workspace.yaml · package.json · .env.example · README.md
```

**Tooling:** pnpm workspaces + Turborepo (strict dependency isolation, build caching, native Vercel support) · Vitest · Playwright · pgTAP (via `supabase test db`) · ESLint + Prettier · Zod · React Hook Form · next-intl · TanStack Query (client cache, mainly for the field interface).

---

## 11. Non-functional targets (proposed — confirm in discovery)

| Area | Target |
|---|---|
| Public page load | LCP < 2.5 s on a 4G mid-range Android phone. Pages statically generated and revalidated on publish. |
| Portal list screens | p95 < 1.5 s at 1M rows per district table (RLS included; tested in Phase 1) |
| Availability | 99.5% during the pilot |
| Scale envelope | 28 districts · ~85 lakh members · ~8.3 lakh SHGs · ~10k staff users · ~40k field users |
| Backups | Daily plus point-in-time recovery (hosted tier dependent). Restore drill before go-live. |
| Accessibility | WCAG 2.1 AA for public and portal |
| Languages | Telugu + English across the full interface and public content |
| Audit retention | ≥ 5 years (confirm with State IT) |

---

## 12. Architecture decisions log (summary)

Full records and their index: [docs/adr/](adr/README.md).

| ID | Decision | Status |
|---|---|---|
| ADR-01 | Modular monolith in a pnpm/Turborepo monorepo | Proposed |
| ADR-02 | Shared-schema multi-tenancy with `district_id` + RLS | Proposed |
| ADR-03 | One public-web project for all districts (host-resolved) | Proposed (changes the earlier per-district Vercel naming) |
| ADR-04 | Portal district in the URL (`/d/{code}`) | Proposed |
| ADR-05 | Permission-code authorisation; roles are bundles | Proposed |
| ADR-06 | Geography as an `ltree` hierarchy, with RLS by path prefix | Proposed |
| ADR-07 | Generic Intervention Model for target/achievement schemes | Superseded by ADR-17 |
| ADR-08 | Trust ladder plus immutable published snapshots for public figures | Proposed |
| ADR-09 | Field interface as a mobile-first PWA in the pilot; native app (Expo) in Phase 8 | Proposed. Needs a decision (OPEN_DECISIONS #4). |
| ADR-10 | No Supabase-Cloud-only features in critical paths, to keep a self-hosted or State Data Centre option open | Proposed |
| ADR-11 | Platform Super Admin has full control; State and District Admins get delegated capabilities via policy | Proposed (owner request) |
| ADR-12 | A separate `apps/api` for the REST API, webhooks and MCP server. API clients are service principals under RLS. | Proposed |
| ADR-13 | Transactional outbox for events → webhooks, automations and AI triggers | Proposed |
| ADR-14 | AI Studio behind an `AgentRuntime` interface. Claude Managed Agents proposed, Messages API tool runner as fallback. Default model `claude-opus-5-5`. | Proposed. Needs a data-governance decision. |
| ADR-15 | Docs-as-code with generated API, DB, event and permission references | Proposed |
| ADR-16 | Compliance gates (SAST, SCA, DAST, SBOM, a11y, RLS lint) in CI from the first commit | Proposed |
| **ADR-17** | **Project lifecycle spine** (CORE_FOUNDATION): Category → Programme → Project → Unit → Event · canonical statuses · append-only events · counts from units · one assignment table · one typed link table · versioned templates with milestone SLAs. Supersedes the separate "intervention" and "project" models. | **Accepted** (25-Nov-2026, F1–F11 confirmed) · [record](adr/ADR-17-project-lifecycle-spine.md) |
| ADR-18 | One task model (`work`), one `chc` schema, one `ifc` schema; partners use the ADR-17 assignment table and event log; DATABASE_DESIGN is the single source of tables | Accepted (docs, 25-Nov-2026) · [record](adr/ADR-18-one-task-model-and-operations-schemas.md) |
| ADR-20 | PGlite (Postgres in WASM) plus a test-only Supabase shim for local database tests until Docker / Supabase local is available; migrations stay standard Supabase SQL | Accepted for Phase 1 · [record](adr/ADR-20-pglite-local-db-tests.md) |
| ADR-21 | Authorisation semantics: Super Admin = permission `platform.full_control`; `authz.can` (strict) vs `authz.can_reach` (navigation); derived scopes; delegation; level-based grants | Accepted for Phase 1 · [record](adr/ADR-21-authz-semantics.md) |
