# PLATFORM CONTROL, INTEGRATIONS & AI STUDIO

| | |
|---|---|
| **Status** | Phase 0: proposed. Added at the owner's request on 24-Nov-2026. |
| **Where** | **Inside the authenticated portal only.** Public district sites get *no* AI, API or automation surface. The only addition there is an optional contact widget (§5). |
| **Why** | Make the platform an *operating system* for district programmes, not a routine website: total configurability, open integration, and built-in AI agents. |

---

## 1. Control plane: three tiers of administration

```mermaid
flowchart TB
  SA["Platform Super Admin<br/>(platform owner / developer)<br/>controls EVERYTHING"]
  ST["SERP State Admin<br/>controls everything delegated to the State"]
  DA["District Admin (one per district)<br/>controls everything delegated to the district"]
  U["District users<br/>PD · DPM · APM · DC · Module Admin · IFC · CRP"]
  SA -->|"delegation policy"| ST -->|"delegation policy"| DA -->|"roles & assignments"| U
```

### 1.1 Platform Super Admin: full control

The Super Admin can **create, edit, enable, disable and delete** every platform object:

| Object | Super Admin actions |
|---|---|
| Districts | Create, edit, suspend, archive, delete (after export) · domains · branding · status |
| Modules | Install / enable / disable / configure / uninstall, **globally or per district** |
| Schemes & indicators | Full CRUD on the registry, stages, targets and indicator formulas |
| Roles & permissions | Create custom roles, edit any bundle, create new permission codes, delete roles |
| Users | Create, invite, edit, suspend, delete, reset MFA, reassign, bulk import · any district |
| Assignments | Grant or revoke any role at any scope |
| Forms, workflows, dashboards, menus | Full CRUD and versioning |
| Business data | Read, create, edit, delete any record (audited) |
| Public content | Edit, publish, unpublish on any district site |
| Integrations | API clients, keys, webhooks, connectors, automations |
| AI Studio | Agents, models, tool catalogue, budgets, global AI kill switch |
| Delegation | What State Admins and District Admins may manage (§1.3) |
| System | Feature flags, maintenance mode, backups and exports, audit viewer, system health, "view as user" |

**Safety nets.** These are built in without restricting control:
- **Recycle bin:** deletes are soft for 30 days, then purged by a job. Restore is one click.
- **Typed confirmation** for destructive actions (e.g. type the district code to delete a district).
- **Complete audit:** every Super Admin action is logged, with before/after values, and cannot be edited.
- **"View as user"** opens a *read-only* view of exactly what a given user sees, with a persistent banner. This is used to debug permissions without logging in as them.
- **Hardware-key or TOTP MFA** is mandatory for Super Admin accounts. Use 2 named Super Admin accounts, never a shared login.
- *Optional, off by default:* four-eyes approval for district deletion or bulk data deletion. Can be switched on later if SERP asks.

> Governance note: in a government deployment, SERP or State IT may ask that the vendor's Super Admin not edit *business data* without a request. The platform supports that as a policy switch (`super_admin.business_data_write = request_only`) without code changes. Default: **full control**, as requested.

### 1.2 Everything is a toggle

| Level | Switches |
|---|---|
| Global (Super Admin) | Module installed? · feature flags · AI enabled? · API enabled? · webhooks enabled? · maintenance mode |
| Per district | Module enabled? · scheme enabled? · public site live? · contact widget on? · languages · branding |
| Per role | Permission bundle · dashboard template · menu visibility · AI agents available |
| Per user | Assignments · validity dates · suspended? · API access? |

Module lifecycle: `available → enabled → disabled` (hidden; data kept) `→ archived` (read-only) `→ uninstalled` (data exported, then purged after the retention period).

### 1.3 Delegation policies (what each tier may manage)

`core.delegation_policies` defines, per tier, which objects it may manage (table definition and how checks work: DATABASE_DESIGN §7.2). Proposed defaults:

| Capability | Super Admin | State Admin | District Admin |
|---|---|---|---|
| Create / delete districts | ✅ | ❌ (request) | ❌ |
| Enable / disable modules for a district | ✅ | ✅ | ❌ (request) |
| Create custom roles | ✅ | ✅ (state templates) | ✅ (district roles from allowed permissions) |
| Create new permission codes | ✅ | ❌ | ❌ |
| Manage users | ✅ all | ✅ all districts | ✅ own district, roles below their level |
| Edit forms, workflows, dashboards | ✅ | ✅ state templates | ✅ district overrides |
| Scheme registry | ✅ | ✅ | Enable/disable + local targets |
| API keys and webhooks | ✅ | ✅ | ✅ own district (if allowed) |
| AI agents | ✅ create, publish | ✅ create, publish | ✅ use, create from templates (if allowed) |
| Public site publish | ✅ | ✅ | ✅ own district |

Each ✅/❌ is editable by the Super Admin. Nothing is hard-coded.

---

## 2. Integration Hub (APIs, webhooks, automations)

```mermaid
flowchart LR
  subgraph Platform
    EV[(integ.event_outbox<br/>written by DB triggers)]
    DSP[Webhook dispatcher<br/>signed · retried · logged]
    API["Public REST API v1<br/>api.[domain]/v1 · OpenAPI"]
    INB[Inbound webhook endpoints]
    AUTO[Automation rules<br/>When → If → Then]
  end
  EXT1[n8n / Zapier-style tools]
  EXT2[WhatsApp Business · SMS · Email]
  EXT3[Google Sheets · BI tools]
  EXT4[Other government systems<br/>(only with owner approval)]

  EV --> DSP --> EXT1 & EXT2 & EXT3
  EXT1 & EXT3 & EXT4 -->|API key / OAuth client| API
  EXT1 & EXT4 --> INB --> AUTO
  EV --> AUTO
```

### 2.1 REST API

- **Host:** `api.[APPROVED_DOMAIN]/v1`, as a separate small app (`apps/api`) so that API traffic, rate limits and versioning are isolated from the UI.
- **Generated from module manifests:** each module declares its resources (`/shgs`, `/schemes/{code}/targets`, `/field-reports`, `/indicators/{code}/values`…). An OpenAPI 3.1 spec is published in the portal's developer page.
- **Auth:** OAuth2 client-credentials (preferred) or API keys (`dpk_live_…`, shown once, stored hashed, with a prefix visible for identification).
- **API clients are service principals.** A client has role assignments exactly like a user (district, geography, modules), expiry, IP allow-list and rate limit. The API mints a short-lived JWT for the principal, so **RLS applies to API calls exactly as it does to people**.
- **Write rules:** API writes enter as `trust_level = reported` and follow the same workflows. No API can bypass verification or publish directly unless explicitly granted `*.publish`.
- **Versioning:** `/v1` is stable. Breaking changes go to `/v2`, with deprecation headers and 6 months' overlap.
- **Limits:** per-client rate limits, pagination with cursors, ETags, idempotency keys on POST.

### 2.2 Outbound webhooks

- **Event catalogue** generated from manifests, for example: `shg.created`, `shg.updated`, `participation.stage_changed`, `field_report.submitted`, `field_report.returned`, `field_report.verified`, `field_report.approved`, `task.overdue`, `import.committed`, `content.published`, `figure.published`, `product.enquiry_received`, `user.invited`, `module.toggled`.
- **Delivery:** a transactional **outbox** (`integ.event_outbox`) written in the same DB transaction as the change. A dispatcher (Edge Function + `pg_cron`/`pg_net`) delivers events.
- **Security:** HMAC-SHA256 signature header, timestamp and replay window, per-subscription secret (rotatable). Payloads carry IDs and non-sensitive fields only, and the receiver fetches details through the API with its own scope.
- **Reliability:** exponential back-off retries (up to 24 h), dead-letter queue, delivery log with response codes, manual **replay**.
- **Scope:** subscriptions are per district (or state-wide for State/Super Admin) and filtered by event type and conditions.

### 2.3 Inbound webhooks

A unique URL per integration (`api.[domain]/v1/hooks/{integration_id}`) with signature verification. Each hook is mapped to an **action**: create task · stage import rows · create notification · trigger an automation or AI agent. Inbound data **never** writes directly into official records. It goes to staging or workflow first.

### 2.4 Automation rules (no-code)

`When <event> · If <conditions> · Then <actions>`, built in the portal. Examples:
- *When* a field report is overdue by 3 days *then* notify the APM and create a follow-up task.
- *When* an import is committed *then* recompute indicators and notify the PD.
- *When* a product enquiry is received *then* send a WhatsApp message to the producer SHG leader (once the WhatsApp provider is approved).
- *When* a figure is published *then* revalidate the public site and post to the district's channel.

Actions: notify · create task · call webhook · start AI agent · transition workflow (only where permitted) · send email or SMS or WhatsApp (via approved providers).

### 2.5 Connectors (catalogue)

| Connector | Direction | Notes |
|---|---|---|
| **n8n** | both | Via webhooks plus the REST API. Ideal for custom automations without code changes. |
| WhatsApp Business API | out | Notifications and enquiry relay. Needs an approved BSP and templates. |
| SMS gateway (DLT) | out | OTP and alerts. Needs DLT-registered templates. |
| Email (SMTP / transactional) | out | Digests, invites |
| Google Sheets / Excel Online | both | Scheduled export and import (owner approval) |
| BI tools (Power BI / Metabase) | out | Read-only reporting views via API or a read replica |
| SERP / TCS, HRMS, banks, Stree Nidhi | both | **Only after written approval and interface documentation.** Built as adapters in `exchange.external_systems`. |

### 2.6 Connector framework: add any government API without rebuilding

Every external system is a **connector**, made from a *connector definition* (configuration) plus, only when needed, a small *adapter* (code). Nothing about a specific external system is hard-coded in the core.

| Part | What it holds | Where |
|---|---|---|
| Connector definition | Base URL, auth type (API key / OAuth2 / mTLS / signed JWT), credentials (encrypted vault ref), rate limits, environments, owner, approval reference (GO / MoU number), data classes allowed | `integ.connectors` (configuration via UI) |
| Operation mappings | Each external endpoint ↔ platform entity or field mapping, transforms, schedule (pull) or trigger (push) | `integ.connector_operations` (configuration) |
| Adapter (optional) | Code only for unusual protocols (SOAP, SFTP batch, custom signing). Implements one `ConnectorAdapter` interface. | `packages/connectors/<name>`, published like a module |
| Provenance | Every inbound record keeps `source_system`, `source_record_id`, `import_batch_id` | standard columns |

**Candidate government integrations** (each needs owner approval and interface documentation before activation):
- **LGD**: Local Government Directory codes for districts, mandals and villages (geography master)
- **API Setu**: national API exchange, to consume government APIs and publish ours
- **SERP / TCS MIS**: approved exports first, then API when provided
- **data.gov.in (OGD)**: publish open datasets (NDSAP)
- **DigiLocker / e-Sign**: certificates, signed documents (future)
- **Bhashini**: Government of India language AI for Telugu ↔ English translation and speech (an alternative or complement to Claude for translation)
- **PFMS / bank / Stree Nidhi systems**: credit data (strictly with approvals)
- **AP state systems** (e.g. grievance/PGRS, Meeseva): link-outs today, data exchange only if approved

### 2.7 MCP: both directions

| Direction | What | Control |
|---|---|---|
| **MCP client** (consume) | The Super Admin registers external **MCP servers** (government or approved third-party). AI Studio agents can then be granted specific tools from them. | Registry `integ.mcp_servers` (URL, auth, allowed tools, data classes, approval ref). Per-agent tool allow-list. Calls logged in `ai.run_steps`. |
| **MCP server** (provide) | The platform exposes its own **MCP server** (`mcp.[domain]`) offering the same tool catalogue as AI Studio (read, draft and write tools), so approved government AI systems or internal tools can work with the data | Same API-client identity, scopes, RLS, rate limits and audit as the REST API. Write tools follow workflows. Off by default per district. |

### 2.8 Sharing our data with other departments (data-exchange APIs)

- **Data consumer registry** (`integ.data_consumers`): department, purpose, legal basis / data-sharing agreement reference, datasets, fields, frequency, expiry.
- **Dataset definitions** (`integ.shared_datasets`): versioned views over published or approved data. Field-level selection (minimisation). Aggregation level (e.g. mandal-level only, no individual records).
- **Delivery modes:** REST API (pull), webhook (push), scheduled file (CSV/XLSX/JSON to SFTP or object storage), and optionally publication through **API Setu**.
- **Controls:** purpose-bound API clients, consent where individual data is involved (DPDP), automatic expiry, usage logs per consumer, and a quarterly access review report.

---

## 3. AI Studio: build and run AI agents inside the portal

### 3.1 What it is

A workspace where authorised admins **create, test, version, publish and monitor AI agents** that work on the platform's data *within the permissions of the person using them*. Agents can be started by chat, on a schedule, by an event or webhook, or from an automation rule.

### 3.2 Agent builder

| Setting | Description |
|---|---|
| Name, purpose, icon | Shown to users |
| Instructions | The agent's system prompt (Telugu/English output preference) |
| Model & effort | Default `claude-opus-5-5` with adaptive thinking. Effort is set explicitly per agent (e.g. `low` for quick look-ups, `high` for analysis). Other models are selectable by the Super Admin. |
| Tools | Picked from the **platform tool catalogue**, generated from module manifests (§3.4) |
| Knowledge | Published documents, scheme guidelines (PDF), FAQs, uploaded per district |
| Triggers | Chat · schedule (cron) · platform event · inbound webhook · automation rule |
| Outputs | In-app chat · notification · email digest · dashboard card · draft content · task |
| Audience | Which roles or users may use the agent, in which districts |
| Limits | Token budget per run · monthly cost cap · max tool calls · allowed data classes |
| Approval policy | Read tools run automatically. **Every write tool requires human confirmation.** |
| Versions | Draft → test → published. Runs pin to a version. Roll back in one click. |
| Kill switch | Per agent, per district, global |

### 3.3 Starter agent templates

| Agent | Trigger | What it does |
|---|---|---|
| **Ask the Data** | chat | Natural-language questions ("How many dairy units were grounded in Bobbili mandal this quarter?") answered from indicators, with source and trust level cited |
| **Report Verification Assistant** | event `field_report.submitted` | Checks completeness, consistency with past reports and evidence metadata. *Suggests* verify or return with reasons. The human decides. |
| **Weekly District Brief** | schedule (Mon 8 am) | A one-page Telugu/English brief for the PD: progress, laggard mandals, pending approvals, alerts |
| **Data-Quality Agent** | schedule (nightly) | Finds duplicates, orphan SHGs, outliers and stale records, and creates tasks for the right person |
| **Success-Story Drafter** | chat / event | Turns an approved field report and photos into a draft story (te + en), entered as `draft` in the content workflow |
| **Translator** | chat / on save | Telugu ↔ English for content and form labels, with glossary support for SERP terms |
| **Import Mapping Assistant** | Data Exchange step | Suggests column mappings and flags likely mismatches |
| **Scheme Advisor (staff)** | chat | Helps APMs and CRPs match a household or SHG to eligible schemes from the scheme registry |

### 3.4 Tool catalogue (agents ↔ platform)

Tools are **thin wrappers over the same REST API** (§2.1), so an agent can never do more than its caller can.

| Class | Examples | Policy |
|---|---|---|
| Read | `query_indicator`, `list_records`, `get_record`, `search`, `get_scheme`, `get_report` | Auto-run, scoped by RLS |
| Draft | `draft_content`, `draft_report_comment`, `draft_notification` | Auto-run. Creates drafts only. |
| Write | `create_task`, `transition_workflow`, `update_record`, `send_notification` | **Always ask** the human (approve / edit / reject) |
| Forbidden | publish, delete, role grants, exports of restricted data | Not exposed to agents |

### 3.5 Runtime architecture

```mermaid
sequenceDiagram
  participant U as User (portal)
  participant S as AI Studio service (server-side)
  participant C as Claude (Anthropic)
  participant API as Platform API (user JWT → RLS)
  U->>S: "Which mandals are behind on dairy units?"
  S->>S: load agent version, check user may use it, apply budget
  S->>C: instructions + tools (cached prefix) + question
  C-->>S: tool_use query_indicator(...)
  S->>API: call as the user (RLS applies)
  API-->>S: scoped results (PII redacted per data class)
  S->>C: tool_result
  C-->>S: answer with citations
  S-->>U: answer + sources + trust badges
  Note over S: every prompt, tool call, result, token count and cost is logged to ai.runs / audit
```

**Runtime options (decision needed, OPEN_DECISIONS #20):**

| Option | How | Pros | Cons |
|---|---|---|---|
| **A. Claude Managed Agents** (proposed default) | AI Studio stores each agent as a versioned Managed Agent. Sessions run on Anthropic's orchestration. Platform tools are *custom tools* executed by our server with the user's JWT. Scheduled agents use scheduled deployments. Write tools use an `always_ask` permission policy. | Versioned agents, sessions, schedules and approvals come built in. The least agent-loop code for us to own. | Beta. Billed for session runtime on top of tokens. Session history is kept at Anthropic until deleted (needs data-governance approval). |
| **B. Claude Messages API + SDK Tool Runner** (self-hosted loop) | `@anthropic-ai/sdk` tool runner inside our backend. We store agent versions, schedules (`pg_cron`) and approvals ourselves. | We control the loop, storage and retention completely | More code to own: scheduling, approvals UI, session state |

An internal `AgentRuntime` interface lets AI Studio run on either option, so the choice can change without rebuilding the Studio.

**Model defaults:** `claude-opus-5-5` with adaptive thinking and an explicit effort per agent. Prompt caching puts the agent's frozen instructions and tool list first, with per-request context after the cache breakpoint. Server-side refusal fallbacks are enabled.

### 3.6 AI guardrails

| Risk | Control |
|---|---|
| Agent sees data the user can't | Tools call the API **as the user** (or as a scoped service principal for scheduled runs, with narrower permissions than any human) |
| Personal data sent to the model | Data-class filter: `restricted` and `sensitive` fields are redacted unless the agent is explicitly approved for them. Names and phone numbers are masked by default. |
| Prompt injection via field reports or uploaded files | Report text and documents are passed as *data* (clearly delimited). Write tools always need human confirmation. Forbidden tools are never exposed. |
| Hallucinated numbers | Numeric answers must come from tool results. The UI shows the source query and trust level for every figure. |
| Runaway cost | Per-run token budget, per-agent monthly cap, global cap, alerts at 80% |
| Accountability | Full run log (prompt, tool calls, results, model, tokens, cost, approver) in `ai.runs` and `audit.events` |
| Government data residency | **State IT approval required before any non-public data is sent to an external AI service.** Pilot AI Studio first on *published* and *aggregate* data only. Check regional processing options (e.g. the API's inference-geography setting, or a cloud-provider region) for availability in India. |

---

## 4. Data model additions

| Schema.table | Purpose |
|---|---|
| `core.delegation_policies` | Capability matrix per admin tier (editable by Super Admin). Columns, check order and seeded defaults: DATABASE_DESIGN §7.2 |
| `core.feature_flags` | Global, district, role and user flags |
| `core.recycle_bin` | Soft-deleted objects with restore metadata and purge date |
| `integ.api_clients` | Service principals: name, district, owner, status, expiry, IP allow-list, rate limit |
| `integ.api_keys` | Hashed keys, prefix, last used, revoked_at |
| `integ.event_types` | Event catalogue (from manifests) |
| `integ.event_outbox` | Transactional outbox |
| `integ.webhook_subscriptions` | Target URL, events, filters, secret (encrypted), status |
| `integ.webhook_deliveries` | Attempts, status codes, latency, next retry, dead-letter flag |
| `integ.inbound_hooks` | Endpoint config, secret, mapped action |
| `integ.automations` / `integ.automation_runs` | When/If/Then rules and their execution log |
| `integ.connectors` | Configured connectors (n8n, WhatsApp, SMS, email, government APIs…) and credentials (encrypted, vault), approval reference |
| `integ.connector_operations` | Endpoint ↔ entity mappings, transforms, schedules |
| `integ.mcp_servers` | Registered external MCP servers, auth, allowed tools, data classes, approval reference |
| `integ.data_consumers` | Departments receiving our data: purpose, legal basis / agreement, expiry |
| `integ.shared_datasets` | Versioned, minimised dataset views offered to consumers |
| `ai.agents` / `ai.agent_versions` | Agent definitions, instructions, tools, triggers, limits, runtime refs |
| `ai.tool_catalogue` | Tool name, description, schema, class (read/draft/write), required permission |
| `ai.knowledge_sources` | Documents per district/agent (storage refs, status) |
| `ai.runs` / `ai.run_steps` | Each run: trigger, user, version, tool calls, approvals, tokens, cost, outcome |
| `ai.budgets` | Caps per agent, district and global, with usage counters |
| `content.site_widgets` | Public-site widgets per district (§5) |

All tables follow the standard columns, RLS and audit rules in DATABASE_DESIGN.

## 5. Public site: contact widget only

The public district site stays **content-only**: no login, no AI, no API surface. Per district, an admin may switch on **one floating contact widget**:

| Widget type | Config |
|---|---|
| WhatsApp click-to-chat | Business number (`wa.me/<number>`) + prefilled message (te/en) |
| Phone call | Helpline number(s) |
| Other ID | e.g. Telegram or email link, configured by the Super Admin |

Configured in *Public Website Manager → Widgets* (`content.site_widgets`). Default: **off**. No third-party chat scripts and no tracking, which keeps the site fast and privacy-clean.

## 6. Portal additions (screens)

| Section | Screens |
|---|---|
| **Platform Control** (Super Admin) | Districts · Modules (global & per district) · Delegation policies · Feature flags · Roles & permissions (all) · Users (all) · Recycle bin · View-as-user · Maintenance · System health · Audit explorer |
| **Integration Hub** | API clients & keys · Developer docs (OpenAPI explorer) · Webhook subscriptions · Delivery log & replay · Inbound hooks · Automations (builder + run log) · Connectors |
| **AI Studio** | Agents list · Agent builder (instructions, tools, knowledge, triggers, limits, approvals) · Test console · Versions · Run history (with tool calls and approvals) · Approvals inbox · Usage & cost · Knowledge library · Global AI settings |
