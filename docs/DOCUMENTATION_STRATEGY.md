# DOCUMENTATION STRATEGY: docs are built with every feature

| | |
|---|---|
| **Rule** | A feature is **not done** until its documentation is done. Documentation is written in the same pull request as the code, and as much as possible is **generated from the code and configuration** so it never drifts. |
| **Audiences** | Developers · integrators (API/webhook/MCP consumers) · administrators · end users (PD → CRP) · auditors |

## 1. Documentation set

| # | Type | Audience | Source | Generated? | Published at |
|---|---|---|---|---|---|
| 1 | **Architecture & design** (this `docs/` folder, ADRs) | Developers, auditors | Markdown in repo | Hand-written | Developer docs site |
| 2 | **Module reference** (one README per module: purpose, entities, permissions, indicators, events, screens) | Developers | `modules/<m>/README.md` + manifest | **Partly**: tables generated from `manifest.ts` | Developer docs site |
| 3 | **API reference** (REST v1) | Integrators | OpenAPI 3.1 generated from route definitions + Zod schemas | **Yes** | Developer portal (interactive "try it" in sandbox) |
| 4 | **Webhook & event reference** | Integrators | Event catalogue from manifests (payload schemas, examples, signature verification) | **Yes** | Developer portal |
| 5 | **MCP tool reference** | Integrators, AI builders | Tool catalogue (name, description, schema, permission) | **Yes** | Developer portal |
| 6 | **Database reference** (schemas, tables, columns, relationships, RLS policies, indexes) | Developers, auditors | Introspected from the database after migrations | **Yes** (CI job) | Developer docs site |
| 7 | **Permission & role reference** | Admins, auditors | Permission catalogue + role bundles | **Yes** | Admin docs + portal |
| 8 | **Component catalogue** (design system) | Developers, designers | Storybook stories per component | **Yes** | Storybook |
| 9 | **Indicator dictionary** (definition, formula, unit, source, periodicity) | Everyone | `config.indicators` | **Yes** | Portal ("ⓘ" on every figure) + docs |
| 10 | **Configuration guides** (forms, workflows, dashboards, schemes, connectors, AI agents) | Admins | Markdown + screenshots | Hand-written | Knowledge base |
| 11 | **User knowledge base**: how-to articles, FAQs, short videos, per role | End users | KB articles (Telugu + English) | Hand-written, managed in the portal | Portal **Help Centre** + contextual help |
| 12 | **Runbooks** (deploy, rollback, restore, incident, key rotation, district onboarding) | Ops | Markdown | Hand-written | Developer docs site (restricted) |
| 13 | **Release notes / changelog** | Everyone | Conventional commits + PR descriptions | **Yes** (draft), edited | Portal "What's new" + docs |
| 14 | **Compliance evidence pack** | Auditors | See GOVERNMENT_COMPLIANCE §5 | Mostly generated | Restricted |

## 2. Where documentation lives

```
repo
├── docs/                       # architecture, ADRs, strategy (this folder)
├── docs/adr/                   # architecture decision records (ADR-NN-title.md)
├── docs/runbooks/
├── modules/<m>/README.md       # module reference (manifest-generated tables + prose)
├── apps/docs/                  # developer docs site (Next.js + MDX, e.g. Fumadocs/Nextra)
│                               #   pulls in docs/, module READMEs, generated references
├── apps/api/openapi/           # generated OpenAPI spec (committed per release)
├── packages/ui/**/*.stories.tsx  # component catalogue
└── supabase/                   # source for the generated DB reference
```

**Hosting (all behind login, none on the public district sites):**
- **Developer docs + API reference:** `docs.[APPROVED_DOMAIN]`, protected (portal SSO). API consumers are given access per API client.
- **Help Centre / knowledge base:** inside the portal at `/help`, Telugu + English, searchable, filtered by role. **Contextual help**: each screen has a "?" that opens the matching article.
- **Storybook:** internal only.

## 3. Knowledge base design (inside the portal)

| Feature | Detail |
|---|---|
| Content model | `kb.articles` (district or state scope, roles, module, screen key, te/en bodies, video link, version, status) · `kb.categories` · `kb.feedback` ("Was this helpful?") |
| Workflow | `content_publish` workflow (draft → reviewed → published) |
| Contextual help | Each portal route declares a `helpKey`. The help panel shows matching articles. |
| Search | Full-text search in Telugu and English (pg_trgm + text search) |
| AI | The KB is a **knowledge source** for AI Studio agents (e.g. a "How do I…?" assistant), answering only from published articles, with citations |
| Training | Articles grouped into role-based learning paths (CRP onboarding, APM verification, PD dashboards), with completion tracking for training records |

## 4. Definition-of-done additions (every feature)

- [ ] Module README updated (purpose, entities, screens, permissions, events, indicators)
- [ ] OpenAPI annotations on every new endpoint (summary, description, examples, errors). Spec regenerates without warnings.
- [ ] New events and tools have a description and example payloads
- [ ] Migration comments: every table and column has `COMMENT ON` (feeds the DB reference)
- [ ] New UI components have Storybook stories with accessibility notes
- [ ] New indicators have definitions in the registry
- [ ] At least one KB article (te + en) for each new user-facing screen or workflow, and the screen's `helpKey` linked
- [ ] Release-note entry
- [ ] ADR written for any significant architectural decision

**CI checks:** OpenAPI lint (Spectral) · missing `COMMENT ON` detector · manifest ↔ README sync check · broken-link checker · KB-coverage report (routes without a `helpKey` article).
