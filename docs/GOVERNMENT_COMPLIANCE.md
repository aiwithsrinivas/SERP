# GOVERNMENT COMPLIANCE & CODE QUALITY

| | |
|---|---|
| **Purpose** | The platform will be tested and audited by government agencies before go-live. This document is the compliance baseline that every feature is built and tested against **from day one**, not retrofitted. |
| **Status** | Phase 0: proposed. Exact applicable policies, auditors and hosting rules must be confirmed with SERP and AP State IT (OPEN_DECISIONS #21). |

---

## 1. Applicable frameworks (to be confirmed)

| Area | Framework / guideline | What it means for us |
|---|---|---|
| Government websites | **GIGW 3.0** (Guidelines for Indian Government Websites & Apps, MeitY/NIC) | Bilingual content, accessibility, sitemap, "last updated" dates, website policies (copyright, privacy, hyperlinking, terms), content archival, feedback, security audit certificate before hosting on `gov.in` |
| Accessibility | **WCAG 2.1 AA** (referenced by GIGW) · IS 17802 (Indian accessibility standard for ICT) | Keyboard access, contrast, screen-reader labels, captions, text resizing, no seizure risks |
| Security | **CERT-In guidelines and Directions (April 2022)** | Security audit by a **CERT-In empanelled auditor**. Incident reporting to CERT-In within the prescribed time. **ICT logs kept for 180 days within Indian jurisdiction.** Clock sync with NTP (NIC/NPL). |
| Application security | **OWASP ASVS Level 2**, OWASP Top 10, OWASP API Security Top 10 | Coding and testing checklist (§3) |
| Hosting | **MeitY cloud empanelment** / AP State Data Centre policy (confirm) | Production hosting in an approved setup. Region in India. This affects the Supabase/Vercel deployment (ADR-10 keeps a self-hosted option). |
| Data protection | **DPDP Act 2023 and DPDP Rules** · IT Act 2000 and SPDI Rules | Purpose limitation, data minimisation, notice and consent where personal data is collected, data-principal rights (access and correction), breach notification, retention limits |
| Aadhaar | Aadhaar Act & UIDAI regulations | **Do not store Aadhaar numbers.** Use a reference token or vault only if mandated. |
| Open data | **NDSAP** (National Data Sharing and Accessibility Policy) | Publish approved aggregates as open data with metadata |
| APIs | **MeitY Policy on Open APIs for Government of India** · API Setu standards | OpenAPI specs, versioning, open standards, documented and secured APIs |
| Architecture | **IndEA** (India Enterprise Architecture) principles | Interoperability, reuse, federated design |
| Language | Unicode (UTF-8) Telugu, no font hacks | Telugu content searchable and accessible |
| Software quality testing | **STQC** (Standardisation Testing and Quality Certification) or the agency named by State IT | Functional, performance and security test evidence |

## 2. Compliance built into the architecture

| Requirement | Where it is handled |
|---|---|
| Audit trail of every change and privileged action | `audit.events` (append-only, partitioned), DATABASE_DESIGN §11 |
| 180-day log retention in India | Application, auth, API, webhook and AI logs shipped to India-region storage, with a retention policy ≥ 180 days (configurable upward) |
| Role and geography-based access, least privilege | RLS + permission engine (SECURITY_DESIGN) |
| Data minimisation and classification | `data_class` on every table/field, masking, no Aadhaar/bank numbers |
| Consent | `core.consents` for story subjects, photos and any individual-level data sharing |
| Data-principal rights | Admin screens to export or correct a person's record, with audit |
| Bilingual and accessible UI | i18n framework, design system with AA contrast, axe tests in CI |
| Website policies and "last updated" | Public-site templates (PUBLIC_WEBSITE_SITEMAP) |
| Incident response | Runbook: detect → contain → report to CERT-In and SERP within prescribed timelines → remediate → post-mortem |
| Backup and DR | Daily backups, point-in-time recovery, tested restore, RPO ≤ 24 h / RTO ≤ 8 h (to confirm) |
| Secure configuration | No secrets in code, environment-specific configuration, key rotation |

## 3. Secure coding standard (enforced in CI)

| Control | Tool / rule | Gate |
|---|---|---|
| Static analysis (SAST) | CodeQL and/or Semgrep (OWASP rules), ESLint security plugins | Block on high severity |
| Code quality | SonarQube (or SonarCloud) quality gate: coverage ≥ 80% on server code, no new critical issues, duplication < 3% | Block |
| Dependency vulnerabilities (SCA) | `pnpm audit`, OSV scanner, Renovate | Block on critical / high |
| SBOM | CycloneDX SBOM generated per release (needed for audits) | Release artefact |
| Licence compliance | Licence checker: allow-list of OSI licences, no GPL/AGPL in distributed code without review | Block |
| Secret scanning | Gitleaks pre-commit + CI | Block |
| Client-bundle key scan | Fail the build if a secret-key pattern appears in browser chunks | Block |
| DAST | OWASP ZAP baseline scan against staging | Nightly + release |
| RLS coverage | `tools/rls-lint` + pgTAP matrix | Block |
| Accessibility | axe-core in Playwright, Lighthouse a11y ≥ 95 | Block on violations |
| Input validation | Zod on every server action and API route. Parameterised SQL only (no string-built queries). | Review + lint |
| Output encoding | React escaping by default. `dangerouslySetInnerHTML` banned except for sanitised CMS HTML (DOMPurify server-side). | Lint |
| CSV / Excel export injection | Escape leading `= + - @` in exported cells | Unit tests |
| File uploads | MIME sniffing, size limits, malware scan, re-encoded images, no execution | Tests |
| Security headers | CSP (nonce-based), HSTS, frame-ancestors none, Referrer-Policy, Permissions-Policy | E2E header test |
| Error handling | No stack traces or SQL errors to users. Correlation ID shown, details logged. | Tests |
| Rate limiting | Login, OTP, public forms, API, webhooks | Tests |

## 4. No hard-coding rule

Everything that a government user or administrator might reasonably want to change is **configuration**, editable in the portal and versioned:

| Never hard-code | Lives in |
|---|---|
| District names, codes, domains, branding, contacts | `core.districts`, `core.district_domains` |
| Geography | `geo.geo_units` |
| Roles, permissions, delegation | `iam.*`, `core.delegation_policies` (DATABASE_DESIGN §7.2) |
| Schemes, stages, targets, fund sources, sectors, categories | `proj.programmes`, `proj.project_types`, `proj.targets`, `credit.fund_sources`, `config.categories` |
| Indicators and formulas | `config.indicators` |
| Forms, fields, validations, dropdown lists | `config.form_*` |
| Workflows, approval levels, SLAs | `config.workflow_definitions` |
| Menus, dashboards, widgets | `config.menus`, `config.dashboards` |
| UI text (Telugu and English) | i18n catalogues + `config.translations` overrides |
| Thresholds (alerts, recovery %, overdue days, field-app stale sync) | `core.settings` (platform default + optional district override; DATABASE_DESIGN §7.1) |
| Notification templates | `config.notification_templates` |
| Integrations, webhooks, MCP servers, connectors | `integ.*` |
| AI agents, models, budgets | `ai.*` |
| Feature switches | `core.feature_flags` |
| Public-site widgets and home-page layout | `content.site_widgets`, `content.layouts` |

Code holds only the **mechanisms**: engines, entity tables and module behaviour. A CI check flags literals that look like district names, mandal names or scheme codes in application code.

## 5. Evidence pack for auditors (produced continuously)

| Artefact | Source |
|---|---|
| Architecture and data-flow documents | `docs/` |
| API reference (OpenAPI 3.1) | Generated per release |
| Database and RLS reference | Generated per release (DOCUMENTATION_STRATEGY) |
| Test reports (unit, integration, e2e, RLS, accessibility, performance) | CI artefacts |
| SAST / DAST / SCA reports, SBOM | CI artefacts |
| Security audit report and closure | CERT-In empanelled auditor |
| GIGW compliance checklist | Maintained per release |
| User manuals (Telugu + English), training records | Knowledge base |
| Change log and release notes | Generated from commits / PRs |
| Incident and backup-restore drill records | Ops runbook log |
