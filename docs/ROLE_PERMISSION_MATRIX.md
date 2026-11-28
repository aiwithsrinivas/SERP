# ROLE–PERMISSION MATRIX

| | |
|---|---|
| **Status** | Phase 0, proposed. Actual designations, reporting lines and delegated approval powers **must be validated with SERP and both pilot districts**. |
| **Principle** | Code checks permissions, never role names. Roles are seeded as *state templates* and can be cloned or adjusted per district through configuration. |

## 1. Roles

| Key | Role | Typical scope | Level |
|---|---|---|---|
| `platform_super_admin` | Platform Super Admin (platform owner / developer) | **Everything**: all districts, modules, roles, permissions, users, data, integrations and AI. Every action is audited. See [PLATFORM_CONTROL_INTEGRATIONS_AI §1](PLATFORM_CONTROL_INTEGRATIONS_AI.md). | 100 |
| `state_admin` | State Admin (SERP HO) | All districts | 90 |
| `district_admin` | District Admin (DRDA IT/MIS) | One district | 70 |
| `project_director` | Project Director (PD, DRDA) | One district | 80 |
| `dpm` | District Project Manager | One district, assigned modules | 60 |
| `apm` | Assistant Project Manager | One or more mandals | 50 |
| `district_coordinator` | District Coordinator | District or assigned mandals, assigned modules | 50 |
| `module_admin` | Module Admin (e.g. FPO cell, Credit cell) | One district, one or more modules | 55 |
| `ifc_anchor` | IFC Anchor Person | Assigned cluster(s) | 30 |
| `crp` | Community Resource Person | Assigned villages / SHGs | 20 |
| `content_editor` *(proposed addition)* | Public website editor | One district, `content` + `products` | 40 |
| `partner_user` *(external)* | Staff of an implementing partner (MoU partner, vendor, convergence agency) | **Only the projects, units, IFCs, FPOs or CHCs mapped to their organisation**, in the mapped districts. Submit updates and evidence. No other data. | 15 |
| `viewer` *(proposed addition)* | Read-only observer (auditors, line departments) | Configurable | 10 |

The **level** controls delegation: a user may grant only roles with a lower level than their own, within their own scope.

### 1.1 Sign-in requirements per role (configuration, Phase 1 slice 2)

Two columns on `iam.roles` (ADR-23). They are data, set per template and per district role, and never checked by role name.

| Role template | `mfa_required` (TOTP, JWT `aal2`) | `idle_timeout_minutes` |
|---|---|---|
| `platform_super_admin`, `state_admin`, `district_admin`, `project_director` | **true** | 30 |
| every other template | false | 120 |

Holders of an MFA-required role get **no** permissions from it (no `authz.can`, no rows, no navigation) until they complete
two-step verification; their other roles still apply. A user's idle limit is the lowest among their active assignments.

### 1.2 Invitations (`iam.invitations`)

No new permission code. Inviting uses the existing codes, and the database checks all three conditions on insert and on
revoke (`authz.can_invite`):

| Condition | Source |
|---|---|
| `iam.user.invite` over the invitation's district and geography scope | role bundle (State Admin S, District Admin D; Super Admin always) |
| delegated capability `user.manage` in that district | `core.delegation_policies` (State Admin all districts, District Admin own district) |
| the invited role is grantable: lower level than the inviter's, own district for district roles, no `platform.*` permission | `authz.can_grant_role` (ADR-21) |

Reading invitations needs `iam.user.read` or `iam.user.invite` over the scope (PD, DPM: district; APM: own mandal only).
Acceptance runs only as the server-only invitation job and re-checks that the inviter may still invite.

### 1.3 Who adds users, resets passwords and deactivates accounts (29-Nov-2026)

**Add user** (Staff & users → *Add user*, the primary way to create an account; *Invite by email* stays as the secondary
option, #192) creates the account directly with a temporary password (SECURITY_DESIGN §3). **No new permission code**
(#193): adding a user is recorded as an invitation row and the database applies **exactly the invitation rules of §1.2**
(`authz.can_invite`), so the same people may add the same roles in the same places:

| Who | May add | Where |
|---|---|---|
| Platform Super Admin | any non-platform role | any district, any scope |
| State Admin (`iam.user.invite` S + delegated `user.manage`) | roles below level 90 (District Admin and below) | any district |
| District Admin (`iam.user.invite` D + delegated `user.manage` in the district) | roles below level 70 (DPM, APM, CRP, …) | own district: whole district or a mandal of it |
| PD, DPM, APM, CRP and every other role | nobody (no `iam.user.invite`; no *Add user* button, `/staff/new` is access denied, the database refuses) | — |

Nobody adds a role at or above their own level, outside their own scope, or a role that bundles `platform.*`. Removing the
delegation `user.manage` for a district (a `core.delegation_policies` deny row) removes adding users there, as for invitations.

**Reset password** (new temporary password, forced change) and **Deactivate / Reactivate** (`iam.profiles.status`
`suspended` ↔ `active`) need `authz.can_update_profile`: `iam.user.update` over one of the person's assignments (State Admin S,
District Admin D; Super Admin always) **and** delegated `user.manage` **and** a level higher than every role the person
holds. Never for one's own account. A deactivated account keeps its assignments and history but holds no permission.
Checked in the database (`portal.reset_user_password`, `portal.set_user_status`, pgTAP `230_add_user`).

### 1.4 Settings, designations and delegation (30-Nov-2026)

Who may change a setting is **data**: the setting's definition (`config.setting_definitions.district_permission`) plus a
delegation row for `settings.write:<key>` (DATABASE_DESIGN §7.1, §7.2; OPEN_DECISIONS #300-#319). Checked by
`authz.can_write_setting` in RLS and in `portal.settings_save`; the portal only shows what the database answers.

| Code | What it allows | Default holders (scope) |
|---|---|---|
| `core.setting.read` | Open *Settings* (district values, who may change each, history) and *Designations* (read) | State Admin (S), PD (D), District Admin (D) |
| `core.setting.update` | Write a district value of a setting whose definition names this permission **and** where `settings.write:<key>` is delegated to the role | State Admin (S), PD (D), District Admin (D) |
| `config.designation.manage` | Confirm or change a designation's suggested role template, **only with** the delegated `designation.confirm` (none seeded) | State Admin (S) |
| `core.delegation.read` (existing) | Open *Delegation* (read-only) | State Admin (S), District Admin (D) |
| `platform.delegation.manage` (existing) | Add, change and remove delegation rows | Super Admin |

| Setting (district value) | Super Admin | State Admin | District Admin | PD | Others |
|---|---|---|---|---|---|
| `inst.completeness.low_threshold` | ✅ | ✅ delegated | ✅ own district, delegated | — | — |
| `mkt.buyer.reveal_level` (the matrix's `mkt.cfg`) | ✅ | — | ✅ own district, delegated | ✅ own district, delegated | — |
| `public_site.enabled`, `public_site.helpline`, `public_site.grievance_url`, `dashboard.register_counts.enabled` | ✅ | — (delegable) | — (delegable; #304 for the helpline) | — | — |
| Platform-wide keys (`exchange.*`, `iam.invitation.ttl_hours`, `auth.reset.ttl_minutes`) | ✅ platform default only | — | — | — | — |
| `demo.data.present`, `auth.signin.backoff`, `geo.lgd.snapshot` | read-only (written by the pack / seeds) | — | — | — | — |

Platform defaults: Super Admin only. A district `deny` row takes a delegated setting away in that district only (pgTAP
`291`). Designations: Super Admin; State Admin once `designation.confirm` is delegated (pgTAP `292`). Delegation rows:
Super Admin only (pgTAP `293`).

### 1.5 Platform Control: districts, modules, feature flags, maintenance (Wave 4)

DATABASE_DESIGN §3.5; ADR-26; OPEN_DECISIONS #365–#379. Screens under `/d/{district}/platform`. New codes are bundled to
the Platform Super Admin template only (`platform.*` is never bundled into other roles).

| Code | Lets the holder | Held by |
|---|---|---|
| `platform.district.manage` (new) | Open Platform control; list, edit and onboard districts; change a district's status (with a reason; suspension typed); add and change domain rows (configuration only) | Super Admin |
| `platform.feature_flag.manage` (new) | Switch feature flags globally or per district, with a reason | Super Admin |
| `platform.maintenance.manage` (new) | Set maintenance mode (banner or read-only) for the platform or a district | Super Admin |
| `platform.module.manage` (existing) | See the module registry (read-only metadata from the manifests) | Super Admin |
| `core.module.enable` (existing) | Open the district's module list; change a module's lifecycle **only with** the delegated `module.enable` | State Admin (S, delegated allow), District Admin (D, delegated request: read-only) |

| Action | Super Admin | State Admin | District Admin | PD, DPM, others |
|---|---|---|---|---|
| Onboard a district, change its status, domains | ✅ | — | — | — |
| Branding and contact of a district (table) | ✅ | ✅ (`core.district.update`, unchanged) | ✅ own district (unchanged) | — |
| Enable / disable / archive a module in a district | ✅ | ✅ delegated | read-only (request; ✅ with a district exception) | — |
| Feature flags, maintenance mode | ✅ | — | — | — |
| Writes while read-only maintenance is on | ✅ | refused | refused | refused |
| Writes to a disabled or archived module (pattern tables) | refused (re-enable first) | refused | refused | refused |

pgTAP `330`–`334` hold the matrix (role × district × action).
**Audit log and recycle bin (1-Dec-2026, local; DATABASE_DESIGN §11.1-§11.2).**

| Screen / action | Super Admin | State Admin | District Admin | PD | Others |
|---|---|---|---|---|---|
| Audit log `/d/{d}/audit` (`audit.event.read`): read, filter, open the diff | ✅ every district + platform events | ✅ any district; "All districts" at once (no platform events) | ✅ own district | ✅ own district | — (a geography-scoped holder would see events of rows inside the scope only) |
| Audit log CSV export (capped by `audit.export.max_rows`, itself audited) | ✅ | ✅ | ✅ | ✅ | — |
| Recycle bin `/d/{d}/recycle-bin` (`core.recycle.restore`): list | ✅ | ✅ any district | ✅ own district | — (403) | — |
| Restore a record (also needs the record's own permission from `config.recycle_bin_tables`, e.g. `content.page.update`; the record's workflow and trust guards still apply) | ✅ | ✅ when it holds that permission (delegated `recycle_bin.restore`) | ✅ own district, delegated `recycle_bin.restore` | — | — |
| Delete permanently (typed confirmation; refused while other records refer to the row) | ✅ only | — | — | — | — |
| Delete a product draft / withdrawn product into the bin (Website Manager) | ✅ | — (no `content.page.update`) | ✅ | — | DPM, APM, Module Admin and others holding `content.page.update` |

The Audit log row above keeps the matrix's "R (S) / R (D)"; `core.recycle.restore` is new (module `platform-control`),
bundled to the State Admin and District Admin templates, and only works where the Super Admin's delegation allows
`recycle_bin.restore` (seeded allow for both; a district `deny` row takes it away there, pgTAP `342`).


## 2. Permission actions

`R` read · `C` create · `U` update · `V` verify · `A` approve · `P` publish · `I` import · `X` export · `M` manage (configure) · `—` none
Scope shorthand: **S** state-wide · **D** own district · **G** assigned geography · **O** own records only

## 3. Matrix: business modules

> **Platform Super Admin = every action on every row, all districts.** The Super Admin column below shows only the *default dashboard emphasis*; actual rights are unrestricted. What State Admin and District Admin may manage is set by the Super Admin in **delegation policies** (PLATFORM_CONTROL_INTEGRATIONS_AI §1.3).

| Module / permission group | Super Admin | State Admin | District Admin | PD | DPM | APM | Dist. Coord. | Module Admin | IFC Anchor | CRP |
|---|---|---|---|---|---|---|---|---|---|---|
| District & geography | M (S) | R U M (S) | R U (D) | R (D) | R (D) | R (G) | R (G) | R (D) | R (G) | R (G) |
| Staff & users | M (S) | R C U (S) | R C U (D) | R (D) | R (D) | R (G) | — | — | — | — |
| Community institutions (SHG/VO/MS/ZS) | — | R X (S) | R C U I X (D) | R V A X (D) | R C U V X (D) | R C U V (G) | R C U (G) | R C U (D, module) | R (G) | R C U (O, G) |
| Members (restricted PII) | — | R* (S) | R C U I (D) | R* (D) | R* (D) | R* (G) | R* (G) | R* (D) | R* (G) | R C U (G) |
| Programmes, schemes & targets | M (S) | R C U A M (S) | R U (D) | R A (D) | R C U V (D) | R U V (G) | R U (G) | R C U V (D, module) | R (G) | R (G) |
| Participations / achievements | — | R X (S) | R I X (D) | R V A X (D) | R C U V X (D) | R C U V (G) | R C U (G) | R C U V (D) | R C U (G) | R C U (O, G) |
| Credit & finance | — | R X (S) | R I X (D) | R A X (D) | R C U V X (D) | R U V (G) | R (G) | R C U V (D, credit) | R (G) | R C (O, G) |
| Livelihoods & enterprises | — | R X (S) | R I X (D) | R A X (D) | R C U V X (D) | R C U V (G) | R C U (G) | R C U V (D) | R C U (G) | R C U (O, G) |
| Agriculture & farmers | — | R X (S) | R I X (D) | R A X (D) | R C U V (D) | R C U V (G) | R C U (G) | R C U V (D) | R C U (G) | R C U (O, G) |
| FPO / IFC / CHC | — | R X (S) | R I X (D) | R A X (D) | R C U V (D) | R U V (G) | R U (G) | R C U V (D, fpo) | R C U (G) | R (G) |
| FNHW | — | R X (S) | R I X (D) | R A X (D) | R C U V (D) | R C U V (G) | R C U (G) | R C U V (D, fnhw) | R (G) | R C U (O, G) |
| Field tasks | — | R (S) | R C U (D) | R C (D) | R C U (D) | R C U (G) | R C U (G) | R C (D) | R C U (G) | R U (O) |
| Field reports | — | R (S) | R (D) | R A (D) | R V A (D) | R V (G) | R V (G) | R V (D) | R C U + read CRP (G) | R C U (O) |
| Evidence files | — | R (S) | R (D) | R (D) | R (D) | R (G) | R (G) | R (D) | R C (G) | R C (O) |
| Reports & analytics | R (S) | R X (S) | R X (D) | R X (D) | R X (D) | R X (G) | R (G) | R X (D) | R (G) | R (O) |
| Data Exchange Centre | M (S) | R I X M (S) | R I X (D) | R A (D) | R I (D) | — | — | R I (D, module) | — | — |
| Public website content | M (S) | R A P (S) | R C U P (D) | R A (D) | R C U (D) | R C (G) | R C (G) | R C U (D) | R C (G) | R C (O)† |
| Product catalogue | — | R (S) | R C U P (D) | R A (D) | R C U (D) | R C U (G) | R C U (G) | R C U (D) | R C U (G) | R C (O)† |
| Buyer lots & lot enquiries (`mkt`, ADR-19) | M (S) | R (S) | R (D) · reveal level | R C U P (D) · check · match · introduce · reveal level | R C U (D) · match · introduce | R (G) · check | R (G) | R (D) · match | R (G) | — |
| Notifications | M (S) | R C (S) | R C (D) | R C (D) | R C (D) | R C (G) | R (G) | R C (D) | R (G) | R (O) |
| Platform administration (forms, workflows, dashboards, menus, indicators) | M (S) | M (S) | M (D) templates read-only | R (D) | — | — | — | M (D, module) | — | — |
| Audit log | R (S) | R (S) | R (D) | R (D) | — | — | — | — | — | — |
| Platform control (districts, modules, delegation, flags, recycle bin) | M (S) | per delegation | per delegation | — | — | — | — | — | — | — |
| Integration Hub (API clients, webhooks, automations, connectors) | M (S) | M (S)* | M (D)* | R (D) | — | — | — | — | — | — |
| AI Studio: build / publish agents | M (S) | M (S)* | C (D)* from templates | — | — | — | — | — | — | — |
| AI Studio: use agents (the **Ask** button, permission `ai.agent.use`) | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | off by default; ✅ if granted |
| Knowledge base: author / publish | M (S) | M (S) | C U (D) | — | — | — | — | C (D) | — | — |

`*` = subject to the delegation policy set by the Super Admin.

The **Ask** button (top bar on desktop; drawer on phones, DESIGN_DIRECTION §5.1.1) appears only when the user holds `ai.agent.use`. Partner users never receive it. The **field app** (MOBILE_ARCHITECTURE §6) needs `fieldapp.use` (named `field.app.use` before slice 1, OPEN_DECISIONS #260): CRPs and IFC Anchors use it daily, APMs and District Coordinators may, PD / DPM / District Admin / State Admin / Super Admin may open it to preview and support; Partners and Module Admins do not get it. The phone bottom tab bar is also built from permissions: Home, then the first three of My tasks, Projects, Reports, Approvals and Groups the user can open, then Menu.

**Field app reports in Approvals** (MOBILE_ARCHITECTURE §6.1): each reviewer sees the field reports in their own scope from the *Field reports* row above. APMs see their mandal (`G`); PD, DPM, District Coordinator and Module Admin see their district. Verify and return need `V` (permission `field.report.verify`). State Admin and District Admin have `R` only, so they can open a report but get no Verify or Return buttons. Returning a report needs a comment for the sender.

**Sync monitor** (MOBILE_ARCHITECTURE §6.3, permission `fieldapp.sync.monitor`): APM (own mandal), PD, DPM and District Admin (district), State Admin and Super Admin (any district). Not Module Admin, District Coordinator, Partner, CRP or IFC Anchor.

**Stale-sync threshold** (MOBILE_ARCHITECTURE §6.4): the district value is set by the PD, District Admin or Super Admin (`field.sync.configure`). The platform default is set by the Super Admin only (`field.sync.platform_default`). State Admin gets the district right only if a delegation policy grants it. Others see it read-only. *Slice 1:* the codes `field.sync.configure` / `field.sync.platform_default` are not created yet; the value is read-only on the monitor and written by the Super Admin (OPEN_DECISIONS #266).

**Field app slice 1 (as seeded, 30-Nov-2026; module `fieldapp`).** Checked in the database (`authz.can`, RLS on `field.sync_log`), never by role name:

| Code | What it allows | Default holders |
|---|---|---|
| `fieldapp.use` | Open the field app (`/f/{district}`), save updates offline and send them through `/f/api/sync` (each kind also needs its own module permission, e.g. `proj.event.create`); write own rows of `field.sync_log`; *Open the field app* in the sidebar | CRP, IFC Anchor (daily); APM, District Coordinator; DPM, PD, District Admin, State Admin (preview and support); Super Admin always. **Not** Module Admin, Partner, website editor, viewer |
| `fieldapp.sync.monitor` | The Sync monitor and the sync log rows of phones **inside the holder's geography** | APM (own mandal), DPM, PD, District Admin (district), State Admin (any district); Super Admin always. **Not** District Coordinator, Module Admin, Partner, CRP, IFC Anchor |

pgTAP: `supabase/tests/database/270_field_sync_log.test.sql`.

**Buyer hub "For buyers"** (DISTRICT_PROJECTS_AND_SERVICES §2.10, ADR-19). Permission codes, checked in the database (`authz.can`), never by role name:

| Code | What it allows | Default holders |
|---|---|---|
| `mkt.lot.read` | See buyer lots in the portal, **including the hidden producers** of each lot | Super Admin, State Admin (read, any district), District Admin, PD, DPM, APM, District Coordinator, Module Admin, IFC Anchor |
| `mkt.lot.check` | Mark a lot as **checked**: quantity, months and quality confirmed with the producer (stock in hand: photo + weighment slip). Required before publishing (OPEN_DECISIONS #32) | Super Admin, PD, APM (own mandals) |
| `mkt.lot.publish` | Publish a **checked** lot on "For buyers", or unpublish or withdraw one. Publishing an unchecked lot is refused (OPEN_DECISIONS #32, 25 Nov 2026) | Super Admin, PD |
| `mkt.enquiry.match` | Match a lot enquiry with one or more producers (combine to fill an order) and move it through Sample → Order → Delivered | Super Admin, PD, DPM, Module Admin |
| `mkt.enquiry.reveal` | Move an enquiry to **Introduced**: the buyer and the matched producers receive each other's contact. Needs at least one match; written to the audit log | Super Admin, PD, DPM |
| `mkt.cfg` | Change the district's `mkt.buyer.reveal_level` (what location buyers see before a match: district or state) | Super Admin, PD, District Admin |

State Admin, District Admin, APM, District Coordinator, IFC Anchor, CRP and Partner cannot publish lots or reveal a producer unless a delegation policy grants it. The public site has no permission at all: it reads published lots only through `public_site.buyer_lots` / `buyer_lot` (the definer helper `authz.public_buyer_lots`, OPEN_DECISIONS #140), which return no producer column.

**Buyer hub slice 1, as seeded (28-Nov-2026; DATABASE_DESIGN §14.6.1; module `market`; `supabase/seed/data/permissions.json` and the role bundles in `roles.json`).** Checked in the database (`authz.can` over the row's district and geography, plus the guards `mkt.tg_lot_guard` and `mkt.tg_enquiry_guard`), never by role name. Lots carry an internal mandal or village, so an APM sees and checks the lots of their mandal; enquiries and buyers are **district level**, so only district-wide holders see them.

| Code | What it allows | Default holders (scope) |
|---|---|---|
| `mkt.lot.read` | See lots and their hidden producers, the public preview and the history | State Admin (S), District Admin, PD, DPM, Module Admin (D); APM, District Coordinator, IFC Anchor (G) |
| `mkt.lot.create` | Enter a lot as a draft | PD, DPM (D) |
| `mkt.lot.update` | Change a draft or withdrawn lot (clears the check), add or remove producers, remove a lot entered by mistake | PD, DPM (D) |
| `mkt.lot.check` | Check a lot (not your own last change) or remove the check | PD (D), APM (G) |
| `mkt.lot.publish` | Publish a checked lot (not one you checked) or withdraw it with a reason | PD (D) |
| `mkt.enquiry.read` | See enquiries (masked contact; full contact on the record, audited), matches and history | PD, DPM, Module Admin (D) |
| `mkt.enquiry.create` | Enter an enquiry the DRDA received (no public form) | PD, DPM (D) |
| `mkt.enquiry.update` | Change an enquiry, record the call-back check, close with a reason | PD, DPM (D) |
| `mkt.enquiry.match` | Match and unmatch producers; move an introduced enquiry to sample, order, delivered | PD, DPM, Module Admin (D) |
| `mkt.enquiry.reveal` | Introduce the buyer and the matched producers (needs a match and the check; audited) | PD, DPM (D) |
| `mkt.buyer.read` | See the buyer registry (masked contact; full contact on the record, audited) | PD, DPM, Module Admin (D) |
| `mkt.buyer.manage` | Add and change buyer organisations | PD, DPM (D) |
| `mkt.commodity.manage` | Add and change entries of the platform commodity register | State Admin (S) |

`mkt.cfg` (the district reveal level) is not seeded yet: the Super Admin sets a district override in `core.settings` (OPEN_DECISIONS #150). Separation of duties (§4): the checker is never the last editor, and the publisher is never the checker (OPEN_DECISIONS #143). The Super Admin holds everything; CRPs, partner users, viewers and the public website editor hold none of these codes (OPEN_DECISIONS #148).

**Public website content and published figures** (public site slice 1, DATABASE_DESIGN §10.1; seeded in
`supabase/seed/data/permissions.json` and the role bundles in `roles.json`). Checked in the database (`authz.can` over the
row's district and geography, plus the workflow guard `content.tg_workflow_guard`), never by role name. One code family
covers every public-site content table (pages and translations, posts, documents, media, offices, people):

| Code | What it allows | Default holders (scope) |
|---|---|---|
| `content.page.read` | See the district's public-site content in the portal, drafts included | State Admin (S), District Admin, PD, DPM, Module Admin, Public website editor (D); APM, District Coordinator, IFC Anchor, CRP (G) |
| `content.page.create` | Create content as a draft or send it for review | District Admin, DPM, Module Admin, Public website editor (D); APM, District Coordinator, IFC Anchor, CRP (G) |
| `content.page.update` | Edit content that is not published | District Admin, DPM, Module Admin, Public website editor (D) |
| `content.page.approve` | Approve content for publication (OPEN_DECISIONS #15, #49) | PD (D), State Admin (S) |
| `content.publish` | Publish **approved** content, edit published content, withdraw it | District Admin (D), State Admin (S) |
| `analytics.figure.read` | See published figures in the portal, withdrawn ones included | State Admin (S), District Admin, PD, DPM, Module Admin, Public website editor (D); APM, District Coordinator (G) |
| `analytics.figure.publish` | Publish a verified figure as an immutable snapshot, or withdraw one with a reason | District Admin (D), State Admin (S) |

**Website Manager slice 1** (portal `/d/{district}/website`, DATABASE_DESIGN §10.2) uses only these codes, no new one:
the *Public website* menu entry needs `content.page.read`; *Add* needs `content.page.create` (district-level pages and
who's who also need it district-wide, so an APM adds items of their own mandal only); *Send for review* and editing need
`content.page.update`; *Approve* needs `content.page.approve`; *Send back* needs `content.page.approve` or
`content.publish`; *Publish*, *Withdraw* and editing a published item need `content.publish`; the figures tab needs
`analytics.figure.read` (publish / withdraw: `analytics.figure.publish`). The district's Telugu name (*Site details*) uses
the existing `core.district.update` (District Admin, State Admin). The helpline and grievance link stay Super Admin only
until the settings registry delegates them (OPEN_DECISIONS #56). The item history ("who did what") shows only workflow
events of items the user may read, from the audit log; it is not the Audit log screen, which still needs
`audit.event.read` (OPEN_DECISIONS #54).

**Product catalogue slice 1** (portal `/d/{district}/website/products`, DATABASE_DESIGN §10.3) adds **no new code**: products follow the
Website Manager rules above (create, update, approve by the PD, publish and withdraw by the District Admin). Products are
district-level, so an APM (mandal scope) neither sees nor adds them. Linking the internal producer group also needs
`inst.institution.read` over that group (the picker only offers groups the user reads).

**PD dashboard and aggregate figures** (PD dashboard slice 1, roadmap 7a, DATABASE_DESIGN §14.1.1; seeded in
`supabase/seed/data/permissions.json` and the role bundles in `roles.json`). Checked in the database (`authz.can` over
the figure's district and geography, plus the guard `proj.tg_aggregate_guard`), never by role name:

| Code | What it allows | Default holders (scope) |
|---|---|---|
| `dashboard.district.view` | Get the **District overview** (PD template, §5) as the district home. The home is chosen by this permission (`config.dashboards.view_permission`), never by role | PD, District Admin (D; since 29-Nov-2026 so the DA can update the figures, OPEN_DECISIONS #161), State Admin (S) |
| `proj.aggregate.read` | See the aggregate figures of the district (reference, reported, verified) with their source and trust level, the strategic-targets board, and the **state** reference figures as context | State Admin (S), District Admin, PD, DPM, Module Admin (D); APM, District Coordinator (G: district-level figures need a district-wide scope, so they see the state context only) |
| `proj.aggregate.create` | Record a **reported** figure for the district, with its source (*Update* pre-fills the value shown now, OPEN_DECISIONS #162); **correct** a reported figure in place and **withdraw** it with a reason (#163). State-wide figures only with a state-level assignment | State Admin (S), District Admin, DPM, Module Admin (D) |
| `proj.aggregate.verify` | Move a reported figure to **verified** after checking it against its source. Never your own figure (separation of duties, §4; enforced in the database) | State Admin (S), PD, DPM, Module Admin (D) |
| `dashboard.layout.manage` | Open the **Dashboard designer** (`/d/{d}/dashboards`, DATABASE_DESIGN §14.1.5): see the layouts of the role default dashboards, preview any version. **Changing** a layout (draft, widgets, publish, restore) also needs an allow for the delegated capability `dashboard.customise` in `core.delegation_policies` (seeded: State Admin all districts → the state templates and every district variant; District Admin own district → its variant; OPEN_DECISIONS #397), checked by `authz.can_design_dashboard` | State Admin (S), District Admin (D) |

SERP **reference** figures are read-only for everyone, the Super Admin included (they change only with a new capture). The
indicator, programme and dashboard registries (`config.indicators`, `proj.programmes`, `config.dashboards`) are readable
by every member and written by the Super Admin only until the registry screens (Phase 6) delegate them to the State
Admin ("Programmes, schemes & targets: M (S)"). Every other role keeps the honest empty dashboard until its template is
built (§5 table); `dashboard.role_default.manage` (Customise of the DPM / APM / CRP defaults by the PD) is not used yet. Since 30-Nov-2026 the
**Dashboard designer** (`dashboard.layout.manage` + delegated `dashboard.customise`) arranges the published layout of a role default
dashboard: a state template and an optional district variant (OPEN_DECISIONS #395-#409).

The Super Admin holds everything (`platform.full_control`). Partner users and viewers hold none. The public site itself
holds no permission: it runs as `anon` and reads only published rows of site-enabled districts through `public_site.*`
(ADR-24). Switching a district's public site on (`core.settings public_site.enabled`) is a platform setting: Super Admin
only until the settings registry delegates it.

**Community institutions and the Data Exchange Centre** (Institution Registry slice 1, DATABASE_DESIGN §4.5 and §9.1;
seeded in `supabase/seed/data/permissions.json` and the role bundles in `roles.json`). Checked in the database
(`authz.can` over the record's district and geography; reading also reaches the institutions *above* one's scope with
`authz.can_reach`, so an APM sees the MS of their mandal and the ZS), never by role name:

| Code | What it allows | Default holders (scope) |
|---|---|---|
| `inst.institution.read` | See the district's institutions (SHG, VO, CLF, MS, ZS, FPO, FPG): profile, registrations, federation links, counts, history | State Admin (S); District Admin, PD, DPM, Module Admin (D); APM, District Coordinator, IFC Anchor, CRP (G) |
| `inst.institution.create` | Add an institution in scope (it starts reported) | District Admin, DPM, Module Admin (D); APM, District Coordinator, CRP (G) |
| `inst.institution.update` | Edit institutions in scope: profile, place, parent, counts, registrations. A change sends a verified record back to reported | District Admin, DPM, Module Admin (D); APM, District Coordinator, CRP (G) |
| `inst.institution.verify` | Verify a record or registration (reported → verified), **never one's own last change** | PD, DPM (D); APM (G) |
| `exchange.import.read` | See the district's import batches: files, counts, errors, conflicts, results | State Admin (S); District Admin, PD, DPM, Module Admin (D) |
| `exchange.import.run` | Upload an approved export file, map, validate, match and decide conflicts (nothing reaches the registry) | State Admin (S); District Admin, DPM, Module Admin (D) |
| `exchange.import.commit` | Commit a validated batch into the registry, or roll it back while untouched. A batch that writes more than `core.settings exchange.commit.self_max_rows` (200) rows must be committed by someone other than the uploader (§4) | State Admin (S); District Admin, PD, DPM (D) (DPM added 28-Nov-2026, OPEN_DECISIONS #281) |

This follows the §3 rows: *Community institutions* (State Admin R; District Admin R C U I; PD R V A; DPM R C U V; APM
R C U V (G); District Coordinator R C U (G); Module Admin R C U; IFC Anchor R (G); CRP R C U (G)) and *Data Exchange
Centre* (State Admin R I M; District Admin R I; PD R A = commit; DPM R I; Module Admin R I). Export (`X`) and the
module-only scope of Module Admins and District Coordinators (`module_keys`) are not used in slice 1; the CRP's "own
records only" (`O`) is not enforced yet: a CRP edits any record of their villages (OPEN_DECISIONS #61). The Super Admin
holds everything (`platform.full_control`). Partner users, viewers and the public website editor hold none of these codes.
The *Institutions* menu entry needs `inst.institution.read`; *Data Exchange* needs `exchange.import.read`.

`R*` = restricted fields are masked in lists and revealed on the detail page, with an audit event.
`†` = CRPs may *submit* success stories, photos and product details. These go through the `content_publish` workflow and are never published directly.

**Custom Hiring Centres and IFCs** (CHC and IFC slice 1, DATABASE_DESIGN §14.4.1 / §14.5.1; seeded in
`supabase/seed/data/permissions.json` and the role bundles in `roles.json`). These codes implement the *FPO / IFC / CHC*
row of the matrix above for the two registers; the matrix's **A** for the PD is the **verify** step in slice 1 (the
trust ladder reaches *verified*; approval and publication come later). Checked in the database (`authz.can` over the
row's district and geography, plus the trust guard `core.tg_trust_verify_guard`), never by role name. One family per
module; `update` covers the record **and all its registers** (equipment, rate card, hire log, maintenance; areas,
action plan, achievements, LSC, service log), including removing a wrong entry with a reason.

| Code | What it allows | Default holders (scope) |
|---|---|---|
| `chc.centre.read` · `ifc.cluster.read` | See centres / clusters and all their registers | State Admin (S), District Admin, PD, DPM, Module Admin (D); APM, District Coordinator, IFC Anchor (G); CRP (G: a village scope sees only rows located in that village) |
| `chc.centre.create` · `ifc.cluster.create` | Register a new centre / cluster | DPM, Module Admin (D); IFC Anchor (G) |
| `chc.centre.update` · `ifc.cluster.update` | Change the record and keep its registers | DPM, Module Admin (D); APM, District Coordinator, IFC Anchor (G) |
| `chc.centre.verify` · `ifc.cluster.verify` | Verify an entry someone else entered or changed last (reported → verified) | PD, DPM, Module Admin (D); APM (G) |

The District Admin and State Admin read only (the matrix's **I X** wait for the Data Exchange import and exports). The
IFC Anchor enters but does not verify; an IFC Anchor's or CRP's assignment to a particular cluster becomes a
`proj.assignments` row later (OPEN_DECISIONS #72), so today their scope is their geography. Verification is refused for
the user who last changed the row (separation of duties, §4) and every later edit puts the row back to *reported*. The
Super Admin holds everything; partner users, viewers and the public website editor hold none of these codes.

**Projects and the women-entrepreneur pipeline** (project spine slice 1, DATABASE_DESIGN §14.1.2, CORE_FOUNDATION §6;
seeded in `supabase/seed/data/permissions.json` and the role bundles in `roles.json`, module `projects`). Checked in the
database (`authz.can` over the row's district and place; project reads **reach** with `authz.can_reach`, so an APM sees
district-wide projects and those of their mandal; units, unit events and unit links are read over the unit's own place),
never by role name. These codes implement the *Programmes, schemes & targets* and *Participations / achievements* rows of the
matrix above for the spine; the entrepreneur pipeline (*Livelihoods & enterprises*) uses the same codes because it is data on
the spine. CORE_FOUNDATION §6 decides who reviews: the **owner / reviewer** side (PD, DPM, Module Admin) accepts or returns,
the **updater** side (APM, District Coordinator, IFC Anchor, CRP) records updates that wait for review (OPEN_DECISIONS #107).

| Code | What it allows | Default holders (scope) |
|---|---|---|
| `proj.project.read` | See projects (district-wide ones too), legs, milestones, project timeline, team and links | State Admin (S); District Admin, PD, DPM, Module Admin (D); APM, District Coordinator, IFC Anchor, CRP (G, reaching district-wide projects) |
| `proj.project.create` | Create a project from a published template | DPM, Module Admin (D) |
| `proj.project.update` | Change a project's details, its team (assignments), links and project-milestone delay reasons | DPM, Module Admin (D) |
| `proj.unit.read` | See units located in scope (sites, facilities, assets, individual enterprises) and the entrepreneur pipeline | State Admin (S); District Admin, PD, DPM, Module Admin (D); APM, District Coordinator, IFC Anchor, CRP (G) |
| `proj.unit.create` | Add a unit, e.g. an entrepreneur's enterprise with her SHG | DPM, Module Admin (D); APM, District Coordinator, CRP (G) |
| `proj.unit.update` | Change a unit, its links (e.g. the SHG) and unit-milestone delay reasons | DPM, Module Admin (D); APM, District Coordinator, CRP (G) |
| `proj.event.create` | Record a tracking event (stage move, progress update, issue, handover). Without `proj.event.review` it waits for review | DPM, Module Admin (D); APM, District Coordinator, IFC Anchor, CRP (G) |
| `proj.event.review` | Accept or return pending events; one's own events are accepted automatically. **Never one's own pending event** (handovers are always pending; separation of duties, §4; enforced in the database) | PD, DPM, Module Admin (D) |

The PD reviews but does not record or edit (matrix: R A); the District Admin and State Admin read only. The project-type
templates, canonical statuses and delay reasons are platform configuration: every member reads them, the Super Admin writes
them (no screen yet). An assignment (owner · updater · reviewer · watcher) names who is responsible but does **not** widen
access in slice 1 (OPEN_DECISIONS #103). No member is named anywhere (OPEN_DECISIONS #10, #100). The Super Admin holds
everything; partner users, viewers and the public website editor hold none of these codes. Menu entries: *Projects*
(`proj.project.read`), *Entrepreneurs* (`proj.unit.read`), *Updates to review* (`proj.event.review`).

**Scheme catalogue, district programmes and targets** (scheme catalogue slice 1, DATABASE_DESIGN §14.1.3; seeded in
`supabase/seed/data/permissions.json`, the role bundles in `roles.json` and `delegation_policies.json`). These codes
implement the *Programmes, schemes & targets* row of the matrix above. Checked in the database (`authz.can` over the
district and place, plus `authz.delegated` for the three **delegable** powers and the guards `proj.tg_target_guard` /
`core.tg_trust_verify_guard`), never by role name:

| Code | What it allows | Default holders (scope) |
|---|---|---|
| `proj.programme.read` | See the scheme catalogue, which schemes the district runs, stages and district settings (the *Schemes* menu entry) | State Admin (S); District Admin, PD, DPM, Module Admin (D); APM, District Coordinator, IFC Anchor, CRP (G: they see the district's settings) |
| `proj.programme.manage` | Open the **state catalogue** (*Administration → Scheme catalogue (state)*); add or change schemes **only with the delegated `programme.catalogue.manage`** (CORE_FOUNDATION §12). No delegation row is seeded: the Super Admin alone until delegated (OPEN_DECISIONS #124) | State Admin (S) |
| `proj.programme_district.manage` | Enable or disable a scheme for the district, with local labels and a reason. **Delegable** `programme.enable` (seeded allow: State Admin all districts, District Admin own district) | State Admin (S), District Admin (D) (OPEN_DECISIONS #122: the PD's *A* is not an enabling right) |
| `proj.target.read` | See targets: district-level targets and those of one's own mandal (`can_reach`), never another mandal's; achievement needs `proj.aggregate.read` district-wide as well | State Admin (S); District Admin, PD, DPM, Module Admin (D); APM, District Coordinator, IFC Anchor, CRP (G) |
| `proj.target.set` | Set or change a target for the district or a mandal, with its source (never pre-filled). **Delegable** `target.set` (seeded allow: State Admin, District Admin, DPM, Module Admin) | State Admin (S), District Admin, DPM, Module Admin (D) (OPEN_DECISIONS #123: APM / District Coordinator *U (G)* not in slice 1) |
| `proj.target.verify` | Move a reported target to **verified**. Never a target you set or last changed (§4; enforced in the database). A later change puts it back to reported | State Admin (S), PD, DPM, Module Admin (D) |

A district-specific `deny` row in `core.delegation_policies` (Super Admin) takes a delegable power away in one district
only, e.g. "the State sets this district's targets" (tested in pgTAP `190`). The Super Admin holds everything; partner
users, viewers and the public website editor hold none of these codes. Targets never appear on the public site.

**Field visits, reports and evidence** (field slice 1, DATABASE_DESIGN §7.4, §8.2; seeded in `supabase/seed/data/permissions.json` and the role bundles in `roles.json`, module `field`). These codes implement the *Field reports* and *Evidence files* rows of the matrix above (and visits, CORE_FOUNDATION §14.2). Checked in the database (`authz.can` over the row's district and place; the reporter / visitor / uploader always reads their own rows), never by role name. A CRP holds no read code: they see only their own work (`O`, OPEN_DECISIONS #242).

| Code | What it allows | Default holders (scope) |
|---|---|---|
| `field.visit.read` | See visits in scope (own visits always) | State Admin (S); District Admin, PD, DPM, Module Admin (D); APM, District Coordinator, IFC Anchor (G) |
| `field.visit.create` | Record a visit and correct one's own | PD, DPM (D); APM, District Coordinator, IFC Anchor (G); CRP (O) |
| `field.report.read` | See reports, answers, history in scope (own reports always) | State Admin (S); District Admin, PD, DPM, Module Admin (D); APM, District Coordinator, IFC Anchor (G: the anchor pulls in CRP reports) |
| `field.report.create` | Fill in, save and send reports and IFC summaries; correct a returned one | IFC Anchor (G); CRP (O) |
| `field.report.verify` | Accept or send back (with a reason) a sent report; **never one's own** (enforced in the database) | PD (D, the matrix's *A* as the verify step of slice 1, #241), DPM, Module Admin (D); APM, District Coordinator (G) |
| `field.evidence.read` | Open evidence files in scope (own files always) | as `field.report.read` |
| `field.evidence.create` | Add photos / PDFs to one's own visits and reports | IFC Anchor (G); CRP (O) |
| `config.form.manage` | Add forms and versions, publish or retire versions of **state forms** (configuration; also every district form) | Super Admin only (no bundle) |
| `field.form.manage` | Build the district's **own forms** on the Forms screens: create, edit drafts, publish, retire, switch off (DATABASE_DESIGN §7.4.1). District-wide only; effective only with an allow for the delegable capability `forms.manage` (seeded: allow State Admin, District Admin; deny PD, DPM, Module Admin; OPEN_DECISIONS #351) | State Admin (S), District Admin (D) |

State Admin and District Admin read only (no Verify or Return). Partner users, viewers and the website editor hold none of these codes. Menu entries: *Field work* (`field.report.read`), *My field reports* (`field.report.create`), *Field reports to review* (`field.report.verify`).

**Tasks, reminders and escalation** (tasks slice 1, DATABASE_DESIGN §8.1.1, CORE_FOUNDATION §14.7; seeded in
`supabase/seed/data/permissions.json`, the role bundles in `roles.json` and `delegation_policies.json`, module `work`). These
codes implement the *Field tasks* row of the matrix above for every kind of task (one task model, ADR-18). Checked in the
database (`authz.can` over the task's district and place, `authz.work_task_party` for owners and watchers, `authz.delegated`
for the two delegable powers, and the guards of `work.*`), never by role name:

| Code | What it allows | Default holders (scope) |
|---|---|---|
| `work.task.mine` | *My tasks* (the menu entry): see the tasks you own (yourself or as one of an owner group), watch or that were escalated to you; change the status, note and checklist of your own; acknowledge escalations to you | State Admin (S); District Admin, PD, DPM, Module Admin (D); APM, District Coordinator, IFC Anchor, CRP (O) |
| `work.task.read` | The team / district board: every task within your scope, with reminders and escalations; read the district's task templates | State Admin (S); District Admin, PD, DPM, Module Admin (D); APM, District Coordinator, IFC Anchor (G) |
| `work.task.create` | Create a manual task for yourself or a person of the district, within your scope | District Admin, PD, DPM, Module Admin (D); APM, District Coordinator, IFC Anchor (G) |
| `work.task.update` | Change title, due date, priority and place; cancel (with a note); watchers; *Remind owner* and *Escalate now* | District Admin, DPM (D); APM, District Coordinator, IFC Anchor (G) |
| `work.task.assign` | Give a task to another person (one owner per task) | District Admin, DPM (D); APM, District Coordinator, IFC Anchor (G) |
| `work.template.manage` | Create, change and switch on / off the district's task templates. **Delegable** `task_templates.manage` (seeded allow: PD and District Admin, own district; OPEN_DECISIONS #223) | District Admin, PD (D) |
| `work.reminder_rule.manage` | The district's reminder-rule override, **only the fields of the delegation** `reminder_rules.override` (seeded allow: PD and District Admin, `limits.fields` = reminder days, overdue reminders, Sunday shift, channels; `limits.channels` = in-app, email). Ladder, blocked threshold, acknowledge hold and SMS / WhatsApp stay with the Super Admin | District Admin, PD (D) |
| `work.escalation.receive` | Receive escalations of overdue or blocked tasks within your scope: the nearest supervisor on the default ladder | DPM (D); APM (G) |
| `work.escalation.top` | Receive the district's top-level escalations (last step of the default ladder) | PD (D) |

The ladder targets are configuration (permission codes in `work.reminder_rules.ladder`), so the APM → DPM → PD line of CORE_FOUNDATION
§14.7.1 needs no role name: level 1 = the project's owner or the nearest holder of `work.escalation.receive` above the owner,
level 2 = the next one up, level 3 = district-wide holders of `work.escalation.top` (OPEN_DECISIONS #224, #227). The PD reads and
creates but does not edit, reassign or cancel others' tasks (matrix R C); the Module Admin likewise. Partner users, viewers and the
public website editor hold none of these codes (partners: OPEN_DECISIONS #231). Menu entry: *My tasks* (`work.task.mine`, group
*Field ops*); the tabs Team board (`work.task.read`), Templates (`work.task.read` or `work.template.manage`) and Reminder
rules (`work.reminder_rule.manage`) follow the same codes. The job `work.run_due` runs as the service role (or the Super Admin).

## 4. Separation of duties

| Rule | Enforcement |
|---|---|
| A submitter cannot verify or approve their own report or record | `wf.transition` RPC; institution records and registrations: `inst.tg_trust_guard` refuses verifying one's own last change (slice 1); project tracking events: `proj.tg_event_guard` refuses reviewing one's own pending event (project spine slice 1) |
| The verifier and approver must be different users for `achievement_verify` | Workflow definition flag `distinct_actors` |
| A target is verified by someone other than the person who set or last changed it | `core.tg_trust_verify_guard` on `proj.targets` and `portal.target_verify` (scheme catalogue slice 1) |

| The person who entered or last changed a buyer lot cannot check it; the person who checked it cannot publish it | `mkt.tg_lot_guard` (buyer hub slice 1, OPEN_DECISIONS #143) |
| An importer cannot approve their own import commit above N rows (configurable) | `inst.exchange_commit` (and every target commit function): above `core.settings exchange.commit.self_max_rows` (default 200) written rows the uploader cannot commit (slice 1, 27-Nov-2026) |
| Role grants are limited to lower levels and the granter's own scope | `iam.grant_role` RPC |
| Platform Super Admin has full control. Every action is audited, deletes go to the recycle bin, and destructive actions need typed confirmation. | `iam` + `core.recycle_bin` + audit. Optional policy switch `super_admin.business_data_write = request_only` if SERP requires it later. |

## 5. Dashboard per role (default templates)

| Role | Default dashboard |
|---|---|
| State Admin | District comparison, state rollups, reporting completeness by district, data quality |
| PD | District overview, institution and livelihood indicators, programme target vs achievement, mandal comparison, pending approvals, alerts |
| Module Admin | **Module cell dashboard** (Focus template). Scope: one district × assigned module (FPO cell · Credit cell · FNHW cell · Livelihoods cell). Banner: to verify · mandals below threshold · forms in module · imports waiting · threshold.<br>Widgets:<br>• *Module KPIs* (module figures, e.g. FPOs and due-diligence gaps, bank linkage and recovery, kitchen gardens, scheme conversion; plus queue size and mandals below threshold)<br>• *Mandal performance* (lowest first, against the threshold)<br>• *Module configuration* (the module's forms with version, the verification workflow, and the module's **indicator threshold**, which the Module Admin sets for the district; state templates read-only, district changes versioned and audited)<br>• *Verification queue* (module records submitted by APMs and CRPs; **Verify** or **Return**)<br>• *Module data* (the module's imports)<br>• *Help articles* (te + en)<br>• my tasks<br>No users, geography or platform control. Cannot accept project milestones. The PD sets the district default for Module Admins. |
| DPM | **Portfolio dashboard** (Pipeline template). Banner: my projects · running late · milestones due in 14 days · reviews waiting · escalated to me. Widgets: portfolio KPIs · *My projects* (owner or leg owner; my part, status, next milestone, delay, document gate, open tasks, partner) · *Waiting for my review* (milestone reviews, documents to verify, partner updates) · *Handovers* on multi-leg projects (receive from / hand over to) · *APMs on my projects* (open/overdue per mandal APM) · funds on my projects · my tasks · circular deadlines |
| APM | **Mandal dashboard** (Focus template: main column plus action rail). Banner: projects here · need a visit · documents to collect · CRPs · my overdue tasks. Main: mandal KPIs · *Visit plan* (30-day cycle per project) · *Projects in my mandal* (what each needs from me) · institutions in my mandal. Rail: my tasks · *Documents to collect* (blocking the next milestone) · CRPs in my mandal · IFC cluster |

**Scope rules behind these dashboards** (enforced by RLS in the live system, mirrored in the prototype):
- **DPM:** reads all district projects; changes only projects they own or lead a leg of (assignment-based). Accepts milestones only on those projects. The project list defaults to *Mine*, with an *All district* toggle.
- **APM:** sees only projects, institutions and CRPs in their mandal(s) (`geo_path`). APMs propose milestones through visits and evidence but cannot accept them. They upload documents; the owning DPM or the PD verifies.
- Role dashboards use the same engine as district dashboards (DESIGN_DIRECTION §5.2.1): a platform default per role → a district override per role (set by the PD) → the user's own layout. Role-specific widgets are offered only to that role.
- **Widget visibility by role:** district-wide widgets (credit, livelihoods, entrepreneur pipeline, project funds, projects tracker, projects by mandal) are offered only to the PD, admins and DPMs. Approvals, circulars, IFCs, CHCs and FNHW are also offered to APMs. Produce is also offered to partners. Every role gets *My tasks*. Row-level scope still comes from RLS.
- **PD sets the DPM, APM and CRP defaults** (permission `dashboard.role_default.manage`; PD and admins by default, via `core.delegation_policies`). In *Customise*, "Whose dashboard are you editing?" switches between *My dashboard*, *Default for all DPMs*, *Default for all APMs*, *Default for all CRPs*, *Default for all IFC Anchors*, *Default for all District Coordinators* and *Default for all Module Admins* (plus *Default for all partners* and *Default for District Admins* for the Super Admin only). The role default is previewed with a real DPM's or APM's data, and the person used for the preview can be changed.
  - **Required widgets:** the PD can mark widgets *Required*. They cannot be removed by the DPM or APM, and they are appended to any layout the person saved for themselves.
  - **Own layouts:** on saving, the PD chooses whether to keep people's own layouts (default; required widgets are still added) or replace them.
  - **Audit:** every save is logged (who, when, template, widget count, required count).
  - **Scope:** a DPM or APM can never edit a role default. Each district's role defaults are separate.
| District Coordinator | **Records & coverage dashboard** (Pipeline template). Scope: assigned module(s) (Institution Building · FPOs & value chains · Bank linkage & credit · FNHW) × whole district or assigned mandals. Banner: records · need update · average completeness · requests open · quiet mandals (>14 days).<br>Widgets:<br>• *Records needing update* (institution records of the module's types in scope: missing, unverified or expiring documents, profiles under 70%, dormant groups; missing documents first). **Ask to update** creates a request to the mandal APM (ZS office for district-level records); **Mark updated** is logged with the DC's name.<br>• *My geography* (records and open issues per mandal)<br>• *Field activity* (CRP reports and project visits per mandal in the last 30 days, quiet mandals first)<br>• *My module figures*<br>• *Follow-ups* (open requests, plus the module's data-quality findings from the circular analysis, e.g. the ₹3.78 Cr budget-sheet error for credit)<br>• my tasks<br>The DC cannot accept milestones or verify project documents. If the district's registry is not imported yet, the records widget says so and links to the Data Exchange Centre. The PD sets the district default for District Coordinators. |
| IFC Anchor | **Cluster dashboard** (Command centre template). Scope: the assigned IFC cluster(s). Banner: target households · quarter plan % · days to quarter close · entries to verify · LSC status.<br>Widgets:<br>• *Quarter action plan* (activity × Oct/Nov/Dec targets vs achieved, with funding source; verified field entries count towards achievement)<br>• *Entries to verify* (IFC CRP achievement entries with masked household, GPS photos; **Verify** or **Return**)<br>• *Quarter compliance report* (days left, readiness, reminders 15/7/1 days before 31 Dec, *Generate draft report* in SERP's format → DPM review)<br>• *Household register* (unique families vs activity entries, to stop double-counting)<br>• *IFC CRP reporting*<br>• *Livelihood Service Centre* (setup checklist and service log)<br>• *Follow-ups* (activities behind plan, returned entries, LSC gaps)<br>• *Projects in this cluster*<br>• my tasks<br>The anchor cannot accept project milestones or verify project documents (DPM/PD). The PD sets the district default for IFC Anchors. Until a district enters its own split of SERP's state-only annexure, cluster targets are sample values. |
| CRP | **Field dashboard** (Field template: one column, large touch targets, phone-first). Banner: today · overdue · my projects · SHGs in my area · waiting to sync. Widgets: *Today* (my tasks due today or tomorrow, ticked off in place; planned visits with GPS check-in; monthly report due on the 5th) · *My project assignments* (role, stage, next milestone, *Send update* in the field app) · returned for correction · SHGs in my area (member names stay restricted) · my reports · field-app sync. The PD sets the district default for CRPs. |
| Partner (`partner_user`) | **Partner portal** (Command centre template, neutral banner with no district colours, because a partner is not part of any one district). Banner: projects · waiting with PD · returned · MoU months reported · evidence needed. Widgets: partner KPIs · *Send a progress update* per mapped project (any district) · *My updates and PD decisions* · *MoU monthly work reports* (12 months, FPO-approved, then PD-verified) · *Evidence needed* (documents the next milestone is waiting for) · *Who reviews your updates* (designations only) · my tasks. **The partner default is set by the Super Admin only** and applies in every district; a PD cannot change it. |
| District Admin | **Operations dashboard** (Command centre template). Scope: one district. Banner: staff accounts · assignment gaps · imports waiting · data-quality issues · content waiting.<br>Widgets:<br>• *Users & assignments* (accounts per role: active, invitation pending, no login in 30 days, without MFA; *Invite user*; *Resend pending invitations*)<br>• *Assignment gaps* (projects or legs with no owner, mandals without an active APM, CRPs not on any project, CRPs with more than 3 active assignments)<br>• *Data Exchange · import status* (each dataset loaded or waiting; LGD with mandal and village counts, LGD code, capture date and SHA-256 check)<br>• *Content & approvals queue* (site-design drafts, manually added places awaiting approval, CHC booking requests, news posts)<br>• *Data-quality checks*: ambiguous places in SERP letters, sites with no LGD match, duplicate sites, projects without an LGD mandal, incomplete institution records<br>• *Access & security* (no MFA, dormant accounts, failed sign-ins, audit volume; CERT-In 180-day logs)<br>• my tasks<br>No Integration Hub, platform control or AI Studio by default (those follow the delegation policy). Cannot accept milestones or verify project documents. **The District Admin default is set by the Super Admin.** |
