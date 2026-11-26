# PROJECT — SERP District Development & Livelihood Intelligence Platform

| | |
|---|---|
| **Sponsor (proposed)** | Society for Elimination of Rural Poverty (SERP), Government of Andhra Pradesh |
| **Pilot** | Vizianagaram (first) → Parvathipuram Manyam (second) |
| **Expansion** | All 28 districts through configuration, if SERP approves after the pilot. Otherwise the two pilot districts continue on the same platform. |
| **Stage** | Phase 0: architecture and pre-implementation planning |
| **Repository** | `c:\PER\SERP` (new; Phase 0 docs only) |

## 1. Problem

District information on SHGs, VOs, FPOs, livelihoods, credit, agriculture and field activity is scattered across Excel files, registers, WhatsApp reports and several state portals. Districts can't easily consolidate it, verify achievements, monitor mandals, or show their work to the public in a credible way. Every district that wants a website builds it separately, with inconsistent and often unverifiable numbers.

## 2. Solution

One secure, configurable platform that gives **every district**:

1. A **public district website** (Telugu + English) showing approved achievements, programmes, institutions, FPOs, products and stories. Every number shows its source.
2. A **staff portal** with role-based dashboards, records, scheme pipelines, verification workflows, imports and reports.
3. A **field app** for CRPs and IFC Anchor Persons, working offline.
4. A **control plane**: the Super Admin controls everything, and State and District Admins control what is delegated to them.
5. **Open integration**: REST API, webhooks, automations, government-API connectors and MCP.
6. **AI Studio**: AI agents built and governed inside the portal.

It **complements** SERP and other government systems and does not replace them.

## 3. Scope (full)

Community institutions (SHG → VO → MS → ZS) · women-entrepreneur pipeline · livelihood sectors (farm and non-farm) · 34 farm and 17 non-farm strategic targets · credit and finance (Bank Linkage, Stree Nidhi, Unnathi, CIF, PMEGP, PMFME, Mudra, SVEP, OSF, Lakhpati Didi, internal lending; MCP and ACLP) · agriculture and natural farming · FPOs / FPGs · IFCs · CHCs · enterprises and value chains · FNHW · social / non-livelihood catalogue · field operations · public content and product catalogue · data exchange · analytics · notifications · integrations · AI · knowledge base. Details: [SCHEME_CATALOGUE](SCHEME_CATALOGUE.md).

**Out of scope:** payments and e-commerce · grievance redressal (link to PGRS/1902) · HRMS, accounting and pension disbursement (owned by other systems).

## 4. Objectives and pilot success measures

| Objective | Measure (baselines agreed in discovery) |
|---|---|
| Users actually use it | % of invited users active monthly, by role |
| Field reporting on time | % of CRP/IFC reports submitted by the due date |
| Faster verification | Median submit → verify time |
| Data quality | Completeness %, duplicate and conflict counts, reconciliation with SERP figures |
| Credible public information | % of public figures that are published with source and date. Zero unverified claims. |
| Offline reliability | Sync success rate, duplicate submissions (target 0) |
| Scalability proven | Second district onboarded by configuration only (no code change) |
| Satisfaction | User survey (PD → CRP) |

## 5. Stakeholders

SERP State (sponsor, nodal officer, technical review) · Project Directors and DRDA teams of the two districts · DPMs, APMs, coordinators · CRPs, IFC Anchor Persons · SHG and FPO members (beneficiaries, product makers) · State IT (hosting, security, data governance) · CERT-In empanelled auditor · the platform owner (development, Super Admin).

## 6. Document map

| Document | Purpose |
|---|---|
| [ARCHITECTURE](ARCHITECTURE.md) | Main framework: tenancy, layers, modules, data flow, repo structure, ADRs |
| [DATABASE_DESIGN](DATABASE_DESIGN.md) | Schemas, ERDs, Generic Intervention Model, table inventory |
| [SECURITY_DESIGN](SECURITY_DESIGN.md) | RLS, auth, storage, threat model, privacy |
| [ROLE_PERMISSION_MATRIX](ROLE_PERMISSION_MATRIX.md) | Roles, permissions, delegation, separation of duties |
| [PLATFORM_CONTROL_INTEGRATIONS_AI](PLATFORM_CONTROL_INTEGRATIONS_AI.md) | Super Admin control, APIs, webhooks, connectors, MCP, AI Studio, public widget |
| [GOVERNMENT_COMPLIANCE](GOVERNMENT_COMPLIANCE.md) | GIGW, WCAG, CERT-In, OWASP, DPDP, secure coding gates, no hard-coding |
| [DOCUMENTATION_STRATEGY](DOCUMENTATION_STRATEGY.md) | Docs, API reference and knowledge base built with every feature |
| [SCHEME_CATALOGUE](SCHEME_CATALOGUE.md) | Every scheme and indicator in scope |
| [REFERENCE_DATA_SERP](REFERENCE_DATA_SERP.md) | Figures captured from the SERP portal, with data-quality notes |
| [DESIGN_DIRECTION](DESIGN_DIRECTION.md) | Visual and UX direction (reference UI, fonts, patterns) |
| [PUBLIC_WEBSITE_SITEMAP](PUBLIC_WEBSITE_SITEMAP.md) | Public site structure and rules |
| [PORTAL_SCREEN_INVENTORY](PORTAL_SCREEN_INVENTORY.md) | Every portal screen, dashboard wireframes |
| [MOBILE_ARCHITECTURE](MOBILE_ARCHITECTURE.md) | Field app, offline sync |
| [IMPLEMENTATION_ROADMAP](IMPLEMENTATION_ROADMAP.md) | Phases, milestones, definition of done, testing, environments |
| [OPEN_DECISIONS](OPEN_DECISIONS.md) | Decisions needed, recommendations, assumptions |
| [SERP_ARCHITECTURE_SUMMARY](SERP_ARCHITECTURE_SUMMARY.md) | Non-technical summary for SERP |
