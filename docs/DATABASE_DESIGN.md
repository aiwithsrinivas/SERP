# DATABASE DESIGN

| | |
|---|---|
| **Status** | Phase 1 foundation slice **migrated locally** (26-Nov-2026): the `core`, `geo`, `iam`, `authz` and `audit` tables in §3.2, slice 2 in §3.3, the public-site content tables in §10.1 and the Website Manager staff functions in §10.2, tested on PGlite (ADR-20). No hosted database exists and no remote migration has run. Everything else in this document is still proposed. |
| **Engine** | PostgreSQL (Supabase) with the `ltree`, `pg_trgm`, `pgcrypto`, `pg_cron` and (optional, Phase 7) `postgis` extensions |
| **Principle** | Relational core for stable entities, metadata-driven forms for variable fields, and append-only history for assignments, workflow and audit |

---

## 1. Schema layout

Domain schemas keep ownership clear and make RLS review manageable.

| Schema | Owns | Exposed to API |
|---|---|---|
| `core` | districts, domains, modules, settings, reporting periods | yes |
| `geo` | geo_units (hierarchy), boundaries | yes |
| `iam` | profiles, roles, permissions, assignments | yes (restricted) |
| `authz` | security-definer helper functions, derived scope table | **no** (functions only) |
| `inst` | Institution Registry: ZS, MS, VO, SHG, FPO, FPG, CLF; persons, memberships, registrations, documents, meetings | **no** in slice 1 (staff: `portal.inst_*` functions, §4.5) |
| `prog` | *Superseded by `proj` (ADR-17).* Conceptual origin only (§5); not created | no |
| `liv` | livelihood activities, enterprises, assets | yes |
| `agri` | farmers, farms, crop cycles | yes |
| `fpo` | FPO operations: business plans, procurement, sales (module `fpo`; FPO records are in `inst`) | yes |
| `proj` | Project spine: programmes, project types, projects, legs, units, events, milestones, funding, assignments, links, documents (§14.1) | yes |
| `docs` | Circulars and their action items (§14.2) | yes |
| `part` | Implementing partner registry, partner logins, scorecards (§14.3) | yes (partners: restricted) |
| `chc` | Custom Hiring Centres: equipment, rates, availability, bookings, maintenance, cashbook (§14.4) | **no** (staff: `portal.chc_*` functions, §14.4.1) |
| `ifc` | Integrated Farming Clusters and LSCs (§14.5) | **no** (staff: `portal.ifc_*` functions, §14.5.1) |
| `mkt` | Produce, supply, buyers and trade leads (§14.6) | **no** (staff: `portal.mkt_*` functions; public site: `public_site.buyer_lots` / `buyer_lot`, §14.6.1) |
| `support` | Support desk (§14.7) | yes |
| `credit` | fund sources, MCPs, loans/linkages, recovery | yes |
| `field` | visits, field reports, evidence, device sync | **no** in slice 1 (staff: `portal.field_*`, §8.2; phone sync: `portal.fieldapp_*`, §8.3) |
| `work` | tasks from every source (field, projects, circulars, visits), task templates and reporting calendar, reminder rules, reminders, escalations, task history | **no** (staff: `portal.work_*` functions; jobs: `work.run_due`, §8.1.1) |
| `config` | forms, workflows, dashboards, menus, indicators metadata | yes (admin) |
| `data` | form submissions (metadata-driven payloads) | yes |
| `wf` | workflow instances and events | yes |
| `exchange` | external systems, import templates, batches, rows, matches | **no** in slice 1 (staff: `portal.exchange_*` functions, §9.1) |
| `content` | pages, posts, media, documents, offices, people, products, enquiries | **no** (public site: `public_site.*` functions; staff: `portal.*` functions, §10.1) |
| `analytics` | indicator values, rollups, published figures | **no** (read via `public_site.figures` and portal functions, §10.1) |
| `public_site` | security-invoker read functions for the public district sites (no tables) | yes (`anon` only) |
| `audit` | audit events (append-only, partitioned) | **no** (read via RPC) |
| `integ` | API clients, keys, events outbox, webhooks, automations, connectors, MCP registry, data consumers | admin only |
| `ai` | agents, versions, tool catalogue, knowledge sources, runs, budgets | admin / RPC |
| `kb` | knowledge-base articles, categories, feedback, learning paths | yes |
| `notify` | notifications, deliveries, preferences | yes |

---

## 2. Standard columns (every business table)

```sql
id               uuid primary key default gen_random_uuid(),
district_id      uuid not null references core.districts(id),   -- omitted only on true platform/state tables
geo_unit_id      uuid references geo.geo_units(id),              -- lowest applicable geography
geo_path         ltree,                                          -- denormalised from geo_unit_id by trigger; drives RLS
record_status    text not null default 'active',                 -- active | inactive | merged | deleted
trust_level      core.trust_level not null default 'reported',   -- reference|reported|verified|approved|published
data_class       core.data_class not null default 'internal',    -- public|internal|restricted|sensitive
source_system    text,                                           -- 'portal' | 'field_app' | 'serp_tcs_export' | 'serp_public_site' | ...
source_record_id text,                                           -- ID in the source system
import_batch_id  uuid references exchange.import_batches(id),
created_at       timestamptz not null default now(),
created_by       uuid references auth.users(id),
updated_at       timestamptz not null default now(),
updated_by       uuid references auth.users(id),
row_version      integer not null default 1,                     -- optimistic locking
deleted_at       timestamptz                                     -- soft delete; hard delete only via approved purge
```

Indexes on every district table: `(district_id)`, a GiST index on `(geo_path)`, `(source_system, source_record_id)` unique where not null, and trigram indexes on name columns that the UI searches.

**Demo rows.** `source_system = 'demo'` with `source_record_id = 'demo:<lgd>:<key>'` marks sample data written by the removable demo data pack (`tools/demo-data`; OPEN_DECISIONS #180–#189). It is never official data (CLAUDE.md principle 7); names say "Demo" / "(sample)". `supabase/demo/remove.sql` deletes exactly these rows and refuses while any non-demo row refers to one. The pack adds no table or column: scheme enablements it adds (`proj.programme_districts`, which has no `source_system`) carry `settings.demo_source_record_id` instead.

---

## 3. Core ERD: tenancy, geography, identity

```mermaid
erDiagram
  DISTRICTS ||--o{ DISTRICT_DOMAINS : "served at"
  DISTRICTS ||--o{ DISTRICT_MODULES : enables
  MODULES ||--o{ DISTRICT_MODULES : "enabled in"
  DISTRICTS ||--o{ GEO_UNITS : contains
  GEO_UNITS ||--o{ GEO_UNITS : parent_of
  USERS ||--|| PROFILES : has
  PROFILES ||--o{ STAFF_ASSIGNMENTS : "posted as"
  USERS ||--o{ USER_ASSIGNMENTS : granted
  ROLES ||--o{ USER_ASSIGNMENTS : "via"
  ROLES ||--o{ ROLE_PERMISSIONS : bundles
  PERMISSIONS ||--o{ ROLE_PERMISSIONS : "in"
  DISTRICTS ||--o{ USER_ASSIGNMENTS : "scoped to (null = state)"
  GEO_UNITS ||--o{ USER_ASSIGNMENTS : "scope root (null = whole district)"

  DISTRICTS {
    uuid id PK
    text code UK "vizianagaram"
    text name_en
    text name_te
    text lgd_code
    text status "planned|onboarding|pilot|live|suspended"
    jsonb branding "logo, hero, accent token"
    text default_locale
  }
  DISTRICT_DOMAINS {
    text hostname PK
    uuid district_id FK
    bool is_primary
    text status
  }
  GEO_UNITS {
    uuid id PK
    uuid district_id FK
    text level "district|mandal|cluster|village|habitation"
    uuid parent_id FK
    ltree path "vzm.m03.c12.v0457"
    text code
    text lgd_code
    text name_en
    text name_te
    date valid_from
    date valid_to
  }
  ROLES {
    uuid id PK
    text key "project_director"
    uuid district_id "null = state template"
    bool is_system
  }
  PERMISSIONS {
    text code PK "cbo.shg.update"
    text module_key
    text action "read|create|update|delete|verify|approve|publish|import|export|admin"
  }
  USER_ASSIGNMENTS {
    uuid id PK
    uuid user_id FK
    uuid role_id FK
    uuid district_id "null = all districts (state)"
    uuid scope_geo_unit_id "null = whole district"
    text[] module_keys "null = all modules the role allows"
    date valid_from
    date valid_to
    uuid assigned_by
  }
```

**Geography notes**
- The operational SERP hierarchy is used for drill-down: **District → Mandal → Cluster → Village (→ Habitation)**. Revenue/LGD codes are stored as attributes so that official codes can be reconciled later (OPEN_DECISIONS #5).
- Geography is versioned with `valid_from / valid_to`, so mandal reorganisations keep history. District bifurcations (AP has had them) are handled by closing old units and opening new ones, with a mapping table `geo.unit_lineage`.
- `path` uses short stable codes (`vzm.m03.c12.v0457`). RLS checks scope with `record.geo_path <@ scope_path`.

### 3.1 Geography master: all districts, mandals and villages from an authorised source

**Goal.** Every form that asks "where?" uses **cascading dropdowns** (District → Mandal → Cluster → Village → Habitation) filled from an **authorised master list**, not free text. Users can still add a missing place manually, through an approval step.

| Item | Design |
|---|---|
| **Authorised source** | **LGD, the Local Government Directory** (Ministry of Panchayati Raj, `lgdirectory.gov.in`): official codes for state → district → sub-district (mandal) → village, plus local bodies (gram panchayats). Loaded through the Data Exchange as a downloaded file first, and later via the LGD web service if access is approved. SERP's own operational units (**clusters**) and **habitations** are added from SERP/district lists. (OPEN_DECISIONS #5) |
| **Coverage** | Seed **all 28 districts of Andhra Pradesh** with all their mandals and villages on day one, even before a district is onboarded. Onboarding a new district then needs no geography work. |
| **Codes** | `lgd_code` (official) + `code` (short stable code used in `geo_path`) + names in English and Telugu. Revenue villages and gram panchayats are both kept, linked by LGD mapping. |
| **Versioning** | Each unit has `valid_from / valid_to`. New, renamed, merged or bifurcated units are recorded in `geo.unit_lineage`, so old records still roll up correctly (AP's districts have been reorganised more than once). |
| **Sync** | Periodic LGD re-import produces a **diff report** (new, renamed, moved, closed units). A State Admin reviews it before anything is applied. Nothing changes silently. |
| **Manual additions** | "Not in the list? Add a place": a District Admin (or a delegated role) can add a habitation, cluster or missing village for **their own district only**. It is marked `source = manual`, `status = pending`, and is usable immediately in drafts. It needs approval to count in official reports. When a later LGD import contains the same place, the two are matched and merged. |
| **Locked official units** | LGD-sourced names and codes cannot be edited in the portal. Districts can raise a **correction request** that goes to the State Admin. |
| **Dropdown component** | Searchable (type-ahead in Telugu or English), shows codes on hover, remembers the last selection, and limits choices to the **user's assigned geography** (an APM only sees their mandals; a CRP only their villages). Built once in `packages/ui` and used by every form, import mapping and filter bar. |

**District isolation for geography and everything under it**

- Every geography unit carries `district_id`. RLS on `geo.geo_units` lets a user see **only the units in their assigned districts** (State and Super Admin see all). A Vizianagaram user's dropdown never lists Manyam villages, and API or AI queries can't reach them either.
- Every business record stores the `district_id` and `geo_path` of the place chosen. The database rejects a record whose geography belongs to a different district than the record (a check constraint plus trigger).
- Manual additions are scoped to the adder's district and can never be attached to another district.
- Public sites read only their own district's published geography (for mandal pages).

**Derived scope table (RLS performance)**
`authz.user_scopes(user_id, permission_code, district_id, scope_path)` is materialised from assignments, roles and permissions by trigger whenever any of them changes. RLS reads only this table, which is indexed on `(user_id, permission_code)`.

### 3.2 Phase 1 foundation tables (as migrated)

Migrations: `supabase/migrations/20261125100000` … `20261125100800`. Every table has RLS enabled, `COMMENT ON` for the table and every column, the housekeeping trigger (`core.tg_row_housekeeping`: `created_*`, `updated_*`, `row_version`) and the audit trigger (`audit.tg_row_change`), except where noted. No table has a DELETE policy or a DELETE grant for `anon`/`authenticated` (soft delete). Write policies go through `authz.*` functions (ADR-21).

| Table | Key columns (besides `created_at/by`, `updated_at/by`, `row_version`, `deleted_at`) | Notes |
|---|---|---|
| `core.districts` | `id`, `code` (URL-safe, unique), `name_en`, `name_te`, `lgd_code` (unique), `status` (`planned·onboarding·pilot·live·suspended`), `branding` jsonb, `contact` jsonb, `default_locale` (`te·en`), `source_system`, `source_record_id` | All 28 LGD districts seeded; pilots set by configuration (`supabase/seed/data/districts.json`). `anon` may read display columns of `pilot`/`live` rows only |
| `core.district_domains` | `hostname` (PK), `district_id`, `is_primary` (one per district), `status` (`pending·active·disabled`) | `anon` resolves only `active` hostnames of `pilot`/`live` districts |
| `core.modules` | `key` (PK), `name_en`, `name_te`, `kind` (`platform·domain·operations·public`), `is_core`, `depends_on` text[], `version`, `record_status` | Platform registry from manifests; written only with `platform.module.manage` |
| `core.district_modules` | `id`, `district_id`, `module_key`, `status` (`enabled·disabled·archived`), `settings` jsonb; unique (`district_id`, `module_key`) | Write = `core.module.enable` **and** delegation `module.enable` |
| `core.delegation_policies` | as §7.2: `id`, `capability`, `grantee_role_id`, `district_id`, `effect`, `limits`, `valid_from`, `valid_to`, `reason`; unique nulls-not-distinct (`capability`, `grantee_role_id`, `district_id`) | Platform table (no `geo_path`). Written only with `platform.delegation.manage` |
| `geo.geo_units` | standard columns of §2 **except** `geo_unit_id`/`geo_path`: the unit's own `path` (ltree) is its geo path. Plus `level`, `parent_id`, `code`, `lgd_code`, `name_en`, `name_te`, `valid_from`, `valid_to` | `path` = parent path · `code`, set by trigger; parent must be in the same district and one level up (village may sit under mandal or cluster). LGD units (`source_system = 'lgd'`) are locked for portal edits (Super Admin and system LGD sync excepted). LGD codes: `d<district>`, `m<sub-district>`, `v<village>` (OPEN_DECISIONS #36). `trust_level = reference` until checked against an official LGD download |
| `iam.permissions` | `code` (PK, `<area>.<entity>.<action>`), `module_key`, `action`, `description` | Catalogue; new codes only with `platform.permission.manage` |
| `iam.roles` | `id`, `key`, `district_id` (null = state template), `name_en`, `name_te`, `level` 0–100, `is_system`, `record_status`; unique nulls-not-distinct (`key`, `district_id`) | 13 templates seeded from ROLE_PERMISSION_MATRIX §1. System templates editable only by the Super Admin |
| `iam.role_permissions` | (`role_id`, `permission_code`) PK | Removal = soft delete. A bundle may hold only permissions the editor holds in that district; `platform.*` only by the Super Admin |
| `iam.profiles` | `id` (= `auth.users.id`), `full_name`, `email`, `preferred_locale`, `status` (`invited·active·suspended`) | Created by trigger on `auth.users`. Users edit their own name and language; status and email only by an administrator of higher level in scope |
| `iam.user_assignments` | ERD columns: `id`, `user_id`, `role_id`, `district_id`, `scope_geo_unit_id`, `module_keys`, `valid_from`, `valid_to`, `assigned_by` | `valid_to` is **exclusive** (setting it to today revokes now). Scope unit and district role must be in the assignment's district. Grants need `iam.assignment.manage` + delegation `user.manage` + a role level lower than the granter's |
| `authz.user_scopes` | `assignment_id`, `permission_code` (PK), `user_id`, `district_id`, `scope_path`, `valid_from`, `valid_to`, `refreshed_at` | Derived by trigger; no audit trigger (its inputs are audited); no grants to API roles |
| `audit.events` | §11 columns; `entity_id` is text (composite keys joined with `:`) | Partitioned by month (+ default partition); append-only guard trigger; no grants to `anon`/`authenticated` |

Not yet migrated from §13 (next foundation steps): `core.reporting_periods`, `core.feature_flags`, `core.recycle_bin`, `core.consents`, `geo.unit_lineage`, `geo.lgd_sync_batches`, `geo.place_requests`, `iam.staff_profiles`, `iam.staff_assignments`.

### 3.3 Phase 1 slice 2: sign-in, two-step verification, invitations and the portal shell (as migrated)

Migrations: `supabase/migrations/20261126100000` … `20261126100400`. Same rules as §3.2 (RLS, comments, housekeeping and audit triggers, no delete path). Decisions: ADR-22 (one RPC surface for Supabase and the local stand-in), ADR-23 (two-step verification enforced in the database).

| Object | Key columns / signature | Notes |
|---|---|---|
| `core.settings` | §7.1: `id`, `key` (dotted), `district_id` (null = platform default), `value` jsonb, `description`; unique nulls-not-distinct (`key`, `district_id`) | Platform table with an optional district (no `geo_path`). Platform rows readable by members, district rows by users who reach the district. Written only by the Super Admin until the per-key settings registry exists (manifests). `core.setting(key, district_id)` returns the effective value (district row, else platform row). Seeded keys: `iam.invitation.ttl_hours`, `auth.signin.backoff`, `auth.reset.ttl_minutes` (`supabase/seed/data/settings.json`) |
| `iam.roles` (added columns) | `mfa_required` boolean (default false), `idle_timeout_minutes` integer 5–1440 (default 120) | Configuration, never a role-name check. Seeded `true` / `30` for the Platform Super Admin, State Admin, District Admin and PD templates (ROLE_PERMISSION_MATRIX §1). Effective idle timeout of a user = the lowest value among their active assignments |
| `authz.user_scopes` (added column) | `mfa_required` boolean | Copied from the role by `authz.refresh_user_scopes`. A scope with `mfa_required` counts in `authz.can`, `can_reach`, `can_anywhere`, `has_full_control` and `is_member` **only when the JWT has `aal = 'aal2'`** (`authz.session_is_aal2()`) |
| `iam.invitations` | standard columns of §2 (`geo_unit_id` = scope root, null = whole district; `geo_path` by `geo.tg_set_geo_path`; `data_class` default `restricted`; `source_system` default `portal`) plus `email` (lower-case), `full_name`, `role_id`, `token_hash` (SHA-256 hex of the link token; the token itself is never stored), `expires_at`, `status` (`pending·accepted·revoked·expired`), `invited_by` (from the session), `accepted_at`, `accepted_user_id` | District-owned. One pending invitation per (`district_id`, `email`). Select: `iam.user.read` or `iam.user.invite` over the scope. Insert/update: `authz.can_invite` = `iam.user.invite` over the scope **and** delegation `user.manage` **and** `authz.can_grant_role` (lower level, own district, no `platform.*` bundle). Token, email, district, role, scope and inviter are fixed after insert; users may only move `pending` → `revoked`/`expired`; `accepted` is set only by the server-only acceptance path. `authenticated` cannot select `token_hash`; the audit trigger redacts it |
| `iam.user_preferences` | `user_id` (PK, = `auth.users.id`), `sidebar_state` (`expanded·rail`) | One row per user (no district). Each user reads and writes only their own row (`authz.is_self`). More preference columns (mode, accent, density, font size, pinned items) arrive with *Appearance* (DESIGN_DIRECTION §4.3) |
| schema `portal` (functions only) | `my_context()` jsonb · `district_geo(code, parent_id)` · `geo_unit(code, id)` · `district_staff(code)` · `district_invitations(code)` · `invite_roles(code)` · `create_invitation(…)` · `revoke_invitation(id)` · `set_my_preferences(sidebar_state)` · `set_my_locale(locale)` · service-only `invitation_preview(token_hash)`, `accept_invitation(token_hash, user_id, full_name)` | **The only data surface of the portal** (ADR-22). Exposed through the API (`supabase/config.toml` `[api].schemas`). Every function except `my_context` (security definer, returns only the caller's own data) and the two service-only functions runs as **security invoker**, so RLS decides every row. `invitation_preview` and `accept_invitation` are executable by `service_role` only |

Local development only (never in `supabase/migrations`): `tools/db-harness/sql/local-auth.sql` creates schema `local_auth` (password hashes, TOTP factors, sessions, sign-in back-off, reset tokens) for the local stand-in of Supabase Auth (ADR-22).

### 3.4 Admin "Add user": temporary passwords and the forced password change (as migrated)

Migrations: `supabase/migrations/20261129300000_iam_add_user.sql`, `20261129300100_portal_users_rpc.sql`. Expand only (no column dropped, renamed or narrowed). Who may do what: ROLE_PERMISSION_MATRIX §1.3; flow and password rules: SECURITY_DESIGN §3; open points: OPEN_DECISIONS #190–#199. No new table and no new permission code.

| Object | Key columns / signature | Notes |
|---|---|---|
| `iam.profiles` (added columns) | `must_change_password` boolean (default false), `temporary_password_at` timestamptz, `office_phone` text (optional; digits, spaces, brackets, hyphens, optional `+`, 6–20 characters) | `must_change_password` is true while the account uses a temporary password from an administrator. Guard (`iam.tg_profiles_guard`): only an administrator with `authz.can_update_profile` sets it (never for their own account); it is cleared only by the server-only job (`portal.password_changed`, no session user). While it is true, `authz.refresh_user_scopes` derives **no scopes** for the user (like `suspended`), so the database withholds every permission; trigger `profiles_81_scopes_password` re-derives on change. No password value is stored here (Supabase Auth keeps only its hash) |
| `iam.invitations` (reuse) | an Add user request is a row with `source_system = 'portal_add_user'` and a random `token_hash` (no link is ever sent) | Inserted by `portal.add_user_begin` under the invitation RLS (`authz.can_invite`), so adding a user follows exactly the invitation rules. Accepted by the completion step; withdrawn (`revoked`) when the account cannot be created. Not listed by `portal.district_invitations` |
| `authz.inviter_may_invite(inviter, district_id, geo_path)` | boolean, security definer, service_role only | The administrator (not the session) still holds `iam.user.invite` over the district and scope, or full control; used by the completion step |
| schema `portal` (added functions) | `add_user_begin(code, email, full_name, role_id, scope_geo_unit_id)` → request id · `reset_user_password(code, user_id)` → boolean · `set_user_status(code, user_id, 'active' \| 'suspended')` → boolean · `district_user(code, user_id)` · `district_user_controls(code)` · service-only `add_user_complete(request_id, user_id, full_name, office_phone)` → assignment id, `password_changed(user_id)` → boolean | Security invoker except the two service-only functions (security definer, `service_role` only). `add_user_begin` replaces a pending invitation link or an earlier open request for the same email. `add_user_complete` checks the email of the new Auth account, re-checks the administrator, activates the profile with the forced change and the office phone, creates the assignment and marks the request accepted, all or nothing. `reset_user_password` and `set_user_status` require `authz.can_update_profile` (`iam.user.update` over one of the user's assignments + delegated `user.manage` + a higher level than every role of the user) and refuse the caller's own account; a temporary password only for an `active` account. `my_context()` now returns `user.must_change_password` (replaced function, same signature) |
| `audit.events` (app events) | `user_create` (actor = the administrator; `after`: request, assignment, role, scope, `temporary_password: true`), `password_reset`, `user_deactivate`, `user_reactivate` (actor = the administrator), `password_change` (actor = the user) | Written by the functions above in the same transaction. No event ever contains a password value; the row-change trigger on `iam.profiles` also records the flag and status changes |

### 3.5 Platform Control: districts, module lifecycle, feature flags and maintenance (as migrated, Wave 4)

Migrations: `supabase/migrations/20261201200000_core_platform_control.sql`, `20261201200100_portal_platform_rpc.sql`.
Expand only (new table, new columns, new triggers, new restrictive policies, new functions; nothing dropped, renamed or
narrowed). Screens: `/d/{district}/platform/**` (ADR-26). Design: PLATFORM_CONTROL_INTEGRATIONS_AI §1.1, §1.2, §6.
Open points: OPEN_DECISIONS #365–#379.

| Object | Key columns / signature | Notes |
|---|---|---|
| `core.districts` (added columns) | `status_reason` (3–500 characters), `status_changed_at`, `status_changed_by`, `onboarded_at`, `onboarded_by` | Guard `districts_20_platform_guard`: the LGD code never changes once set; a status change needs `platform.district.manage` (Super Admin) **and** a reason, and stamps `status_changed_*`; `onboarded_*` only with the same permission. Seeds and system jobs (no session user) are not stopped. Branding and contact stay writable as before (`core.district.update`); the portal edits only the known keys (below), never as raw JSON |
| Branding keys (portal) | `accent` (`forest·mango·river·terra·plum`), `tagline_en` (≤160), `tagline_te` (≤320) | Checked by `core.district_profile_problem('branding', value)`. Other keys already in the JSON are kept and shown read-only |
| Contact keys (portal) | `address_en` (≤300), `address_te` (≤600), `phone` (digits, spaces, `+ ( ) -`, 3–20), `email`, `hours_en` (≤120), `hours_te` (≤240) | Checked by `core.district_profile_problem('contact', value)` |
| `core.district_domains` (unchanged) | | A domain row is configuration only: adding or activating it changes no DNS and no Vercel project (the screen says so). Edited by the Super Admin through `portal.platform_domain_save` |
| `core.district_modules` (rules added) | unchanged columns | **No row = enabled** (unchanged behaviour). Guard `district_modules_20_guard`: core modules (`core.modules.is_core`) are always `enabled`; `enabled` needs every `depends_on` module enabled in the district; `archived` is refused while a module that needs it is enabled; `disabled` while one is enabled or archived (SQLSTATE 23514). A soft-deleted row counts as `enabled` |
| `core.module_status(module_key, district_id)` | `enabled·disabled·archived`, or null for an unknown key | Security definer. Core → `enabled`; module `record_status` not active (global switch) → `disabled`; else the district row, else `enabled` |
| `authz.module_writable(module_key, district_id)` | boolean | Security definer. `core.module_status = 'enabled'` **and** not `authz.maintenance_blocks_writes(district_id)`. Used as a **restrictive** insert / update policy (`<table>_module_ins` / `<table>_module_upd`) on the pattern tables `mkt.lots`, `mkt.lot_producers`, `mkt.buyers`, `mkt.enquiries`, `mkt.lot_matches` (module `market`) and `chc.centres`, `chc.equipment`, `chc.rate_cards`, `chc.bookings`, `chc.maintenance` (module `chc`). Reads are not affected. Rollout to the other modules: OPEN_DECISIONS #370 |
| `core.feature_flags` | `id`, `key` (dotted), `district_id` (null = the global row), `module_key`, `enabled`, `name_en`, `name_te`, `description_en`, `description_te`, `district_override` (may a district differ?), `reason` (3–500), `record_status` (`active·inactive`), `source_system`, `source_record_id`, housekeeping columns; unique nulls-not-distinct (`key`, `district_id`) | Platform table with an optional district (no `geo_path`, like `core.settings`). The global row carries the name and description; a district row only `enabled` and `reason`, and needs a live global row with `district_override` (guard `feature_flags_20_guard`; key and district fixed after insert; a user's write needs a reason). Boolean only: no percentage, role or user targeting yet (#373). RLS: global rows readable by members, district rows by users who reach the district; insert / update only with `platform.feature_flag.manage` (Super Admin). Seeded insert-if-missing by the migration: `fieldapp.install_hint` (on) |
| `core.feature_enabled(key, district_id)` | boolean | Security definer. Missing or soft-deleted global row → false; global `record_status` inactive → false everywhere (kill switch); else the district row when the flag allows overrides, else the global value |
| Settings (`config.setting_definitions`, module `platform-control`) | `platform.maintenance.mode` (enum `off·banner·read_only`, district override, Super Admin only), `platform.maintenance.message_en` / `message_te` (text, nullable, district override), `platform.onboarding.default_modules` (json array of module keys, platform-wide) | Platform defaults in `supabase/seed/data/settings.json`: mode `off`, no message, the default module list (#368) |
| `core.maintenance_mode(district_id)` | `off·banner·read_only` | Security definer. The **stronger** of the platform row and the district row (`read_only` > `banner` > `off`), so a district row cannot switch off a platform-wide maintenance |
| `authz.maintenance_blocks_writes(district_id)` | boolean | `read_only` in force and the caller is not the Super Admin. Enforced in the database through `authz.module_writable` on the pattern tables only; the portal refuses every server action of the district while it is on and shows a banner on every page (ADR-26, #371) |
| schema `portal` (added functions) | `platform_overview()` · `platform_districts()` · `platform_district(code)` · `platform_district_save(code, row_version, name_en, name_te, default_locale, branding, contact)` · `platform_district_status(code, row_version, status, reason, confirm)` · `platform_domain_save(code, hostname, row_version, is_primary, status)` · `platform_onboard_options()` · `platform_onboard(code, name_te, default_locale, modules)` · `platform_modules()` · `district_modules(code)` · `district_module_set(code, module_key, status, row_version, confirm)` · `module_states(code)` · `platform_flags(code)` · `platform_flag_set(code, key, scope, enabled, reason, row_version)` · `platform_flag_reset(code, key, reason, row_version)` · `feature_enabled(code, key)` · `maintenance_status(code)` · `platform_maintenance()` · `platform_maintenance_set(code, scope, mode, message_en, message_te)` · `platform_maintenance_clear(code)` | All security invoker (RLS decides). Platform screens need `platform.district.manage`, `platform.feature_flag.manage` or `platform.maintenance.manage`; the module screens `platform.module.manage` or `core.module.enable`, and a change also the delegated `module.enable` (seeded: State Admin allow, District Admin request). Suspending a district needs the district code typed as confirmation, archiving a module its key. Onboarding takes a `planned` district registered from LGD that is not onboarded yet, keeps it `planned` (nothing public) and writes a `core.district_modules` row for every non-core module: enabled for the default list plus its dependencies, disabled for the rest. Errors: 42501 not allowed, 22023 invalid, 23514 dependency or core module, 23505 hostname taken, 40001 someone else saved first, P0002 not found |
| `iam.permissions` (added) | `platform.district.manage`, `platform.feature_flag.manage`, `platform.maintenance.manage` | Bundled to the Platform Super Admin template only (`platform.*` is never bundled into other roles) |

---

## 4. Institution Registry: ZS · MS · VO · SHG · FPO (one model, typed extensions)

**Principle.** Every community institution is one row in `inst.institutions`, with a **configurable institution type**. All types share the same building blocks: **profile, registrations, documents, members, office bearers, federation links, bank accounts, meetings, scheme participation and history**. Type-specific fields live in small extension tables (stable, queried often) or in the type's profile form (variable). A new institution type (e.g. Producer Group, CLF, Enterprise Group) is added by **configuration**, not code.

### 4.1 Institution types (seeded, editable in Platform control)

| Type | Members are | Federates into / linked to | Registration (to confirm with SERP) | Type-specific profile |
|---|---|---|---|---|
| **SHG** | Persons (women members) | VO (member of) | SERP SHG code. Bank account. (Usually not registered under an Act.) | Formation date, category, grade, savings, internal lending, bank linkage (CCL/TL), meeting regularity |
| **VO** (Village Organisation) | SHGs | MS (member of) | Societies / MACS Act (TBC) | VOA, CIF corpus, office bearers, sub-committees |
| **MS** (Mandal Samakhya) | VOs | ZS (member of) | Societies / MACS Act (TBC) | Staff, Stree Nidhi linkage, mandal coverage |
| **ZS** (Zilla Samakhya) | MSs | State federation (optional) | Societies Act (TBC) | District coverage, EC members |
| **CLF** (where used) | VOs | MS | TBC | Configurable |
| **FPO** | Persons (farmer shareholders) and/or SHGs / FPGs | **Promoted by** MS / VO / agency (a relationship, not federation) | Companies Act 2013 (Producer Company) or Cooperative Act | Equity, board, CEO, commodities, licences (GST, FSSAI, seed/fertiliser), business plan, turnover |
| **FPG** (Farmer Producer Group) | Persons | FPO (member of) | — | Commodity, cluster |

Each type's configuration defines: allowed **member kinds** (person / institution type), allowed **parent types**, the **office-bearer roles**, the **registration types**, the **document checklist** (required, optional, renewal period, public or private), the **profile form**, and the **indicators** shown on its overview.

### 4.2 ERD

```mermaid
erDiagram
  INSTITUTION_TYPES ||--o{ INSTITUTIONS : "typed as"
  INSTITUTIONS ||--o{ INSTITUTION_LINKS : "parent / child"
  INSTITUTIONS ||--o{ MEMBERSHIPS : "has members"
  PERSONS ||--o{ MEMBERSHIPS : "is member"
  INSTITUTIONS ||--o{ OFFICE_BEARERS : "led by"
  PERSONS ||--o{ OFFICE_BEARERS : "holds"
  INSTITUTIONS ||--o{ REGISTRATIONS : "registered as"
  INSTITUTIONS ||--o{ DOCUMENTS : "holds"
  DOCUMENT_TYPES ||--o{ DOCUMENTS : "classifies"
  INSTITUTIONS ||--o{ BANK_ACCOUNTS : "banks with"
  INSTITUTIONS ||--o{ MEETINGS : "holds"
  INSTITUTIONS ||--o| SHG_DETAILS : "extends"
  INSTITUTIONS ||--o| FPO_DETAILS : "extends"

  INSTITUTION_TYPES {
    text code PK "shg|vo|ms|zs|clf|fpo|fpg"
    text name_en
    text name_te
    jsonb member_kinds "person | institution types"
    jsonb parent_types "allowed parents + link kind"
    jsonb bearer_roles
    uuid profile_form_id
  }
  INSTITUTIONS {
    uuid id PK
    uuid district_id FK
    text type_code FK
    uuid geo_unit_id FK
    ltree geo_path
    text official_code "SERP code / CIN / reg no."
    text name_en
    text name_te
    date formed_on
    text status "active|dormant|dissolved|merged"
    int profile_completeness "computed %"
    bool is_public "approved for public profile"
    uuid profile_submission_id "type-specific fields"
  }
  INSTITUTION_LINKS {
    uuid id PK
    uuid parent_id FK
    uuid child_id FK
    text link_kind "member_of | promoted_by | supported_by"
    date valid_from
    date valid_to
  }
  PERSONS {
    uuid id PK
    uuid district_id FK
    text name
    text name_te
    int birth_year
    text social_category
    text phone_masked
    text data_class "restricted"
  }
  MEMBERSHIPS {
    uuid id PK
    uuid institution_id FK
    text member_kind "person | institution"
    uuid member_person_id
    uuid member_institution_id
    numeric shares "FPO only"
    date joined_on
    date left_on
    text status
  }
  OFFICE_BEARERS {
    uuid id PK
    uuid institution_id FK
    uuid person_id FK
    text role "president|secretary|treasurer|leader|bookkeeper|director|ceo"
    date from_date
    date to_date
  }
  REGISTRATIONS {
    uuid id PK
    uuid institution_id FK
    text registration_type "societies|macs|companies_act_pc|cooperative|gst|fssai"
    text authority
    text number
    date registered_on
    date valid_until
    text compliance_status "compliant|due|overdue"
    text verification_status
  }
  DOCUMENT_TYPES {
    text code PK "bylaws|reg_certificate|audit_report|agm_minutes|resolution|moa_aoa|business_plan|licence"
    jsonb applies_to "institution types"
    bool required
    int renew_every_months
    bool public_allowed
  }
  DOCUMENTS {
    uuid id PK
    uuid institution_id FK
    text document_type FK
    int version
    text storage_path "private bucket"
    text sha256
    date issued_on
    date expires_on
    text verification_status "uploaded|verified|rejected"
    bool is_public
  }
```

### 4.3 Rules

| Rule | How |
|---|---|
| Valid hierarchy | A trigger checks every `institution_links` row against the type configuration (SHG → VO → MS → ZS; FPG → FPO; FPO *promoted_by* MS/VO). Links are time-bound, so re-federation keeps history. |
| Same district only | Parent, child and members must belong to the **same district**. A cross-district link is rejected by the database. |
| Geography consistency | A child's `geo_path` must sit under its parent's (a VO lies inside its MS's mandal). Exceptions are flagged for review, not blocked silently. |
| Membership history | Members are never deleted. `left_on` closes them. Counts are always "as of" a date. |
| A person in many institutions | A woman can be an SHG member, an FPO shareholder and an office bearer. One `persons` row, many memberships, no duplicates (matched on official codes, then name + geography). |
| Documents | Private by default (signed URLs). Versioned. Checked against the type's checklist: missing, expiring (30/60/90-day alerts) and expired show on the record and in data-quality dashboards. Verification goes through a workflow. |
| Registrations and compliance | Each registration carries authority, number, validity and annual-compliance status (audit done, AGM held, returns filed). Overdue items create tasks. |
| Profile completeness | Computed % from required fields, documents and registrations. Shown on every record and rolled up by mandal. |
| Public profiles | Only `is_public` institutions (typically FPOs, MS, ZS) get a public page, after approval. SHGs and VOs appear publicly only as **aggregates**. **No member names or phone numbers are ever public.** |
| Extension tables | `inst.shg_details` (grade, savings, corpus, bank-linkage cycle) and `inst.fpo_details` (equity, CEO, commodities, turnover by year). Other type-specific fields live in the profile form. |

### 4.4 Record page (same layout for every type)

Header: type badge · name (te/en) · status · official code · geography · **profile completeness** · actions.
Tabs: **Overview** · **Profile** · **Registrations** · **Documents** · **Members** · **Office bearers** · **Federation** (parent chain and children) · **Bank & finance** · **Meetings** · **Schemes** · **Reports** · **History** (workflow + audit timeline).
Which tabs show, and their fields, come from the institution-type configuration.

**Pilot depth (OPEN_DECISIONS #10).** Member-level person records may start as counts only until SERP approves member-level PII. The model supports both.

### 4.5 Institution Registry slice 1 (as migrated, 27-Nov-2026)

Migrations: `supabase/migrations/20261127100100_inst_registry.sql` (types, tables, rule triggers, RLS, type seed),
`20261127100200_inst_exchange.sql` (the Data Exchange target functions and the seven import templates) and
`20261127100300_portal_institutions_rpc.sql` (the staff surface). Pilot depth per OPEN_DECISIONS #10: **SHG-level records
and counts with an as-of date; no person rows**. Not in this slice (next steps, §4.2 ERD): `persons`, `memberships`,
`office_bearers`, `document_types`, `documents` (no uploads yet), `meetings`, `crps`; `bank_accounts` are never stored with
account numbers (CLAUDE.md compliance). Schema `inst` is **not exposed** through the API in slice 1: the portal reaches it
only through the security-invoker `portal.inst_*` functions (ADR-22), like `content` (§10.2).

Every district table has the standard columns of §2 (with `import_batch_id` → `exchange.import_batches`), RLS with
select/insert/update policies and no delete policy, the housekeeping, audit and `geo.tg_set_geo_path` triggers and
`COMMENT ON` for the table and every column. **Read** uses `authz.can_reach('inst.institution.read', district_id,
geo_path)` so a user also sees the institutions placed *above* their scope (the federation chain: an APM sees the MS of
their mandal and the ZS); **writes** use `authz.can` (own scope only). Rule triggers are **security invoker**: statements of
API roles are checked against RLS and permissions; statements inside the security-definer import functions run as their
owner and are checked by those functions (`current_user`).

| Table | Key columns (besides the standard columns of §2) | Rules |
|---|---|---|
| `inst.institution_types` | `code` (PK), `name_en/te`, `plural_en/te`, `short_en/te`, `sort_order`, `member_kinds` text[], `parent_types` jsonb `[{type, link_kind}]`, `geo_levels` text[] (lowest first), `details_kind` (`shg`·`fpo`·null), `registration_types` text[], `completeness_rules` text[], `link_roles` text[] (where a record of the type may be linked from other registers, §4.5.1), `count_indicator_code` and `members_indicator_code` (the indicator that counts the type's active records / sums its SHG member counts for the dashboard, §14.1.1; no foreign key, OPEN_DECISIONS #92) | Platform configuration (no district): members read (`authz.is_member()`), Super Admin writes (`authz.has_full_control()`). Seeded insert-if-missing by the migration: ZS · MS · CLF · VO · SHG · FPO · FPG (Telugu names are working translations, OPEN_DECISIONS #60). A new type is a row, not code |
| `inst.institutions` | `type_code` (fixed), `geo_unit_id` (NOT NULL), `official_code` (unique per district + type among live rows, case-insensitive), `name_en`, `name_te`, `formed_on`, `status` (`active`·`dormant`·`dissolved`·`merged`), `profile_completeness` 0–100, `verified_by`, `verified_at` | `inst.tg_institution_rules`: type active and fixed, district fixed, place a current unit of the district **at a level the type allows** (and visible to the caller), formation date not in the future, completeness computed. `inst.tg_institution_after`: a moved record moves its registrations, details and links and recomputes link flags |
| `inst.institution_links` | `parent_id`, `child_id`, `link_kind` (`member_of`·`promoted_by`·`supported_by`), `valid_from`, `valid_to` (exclusive; null = current), `geo_mismatch`, `note` | `inst.tg_link_rules`: parent, child, kind and start fixed; **same district only** (23514); allowed by the child type's `parent_types` (23514); district and geography from the child; a `member_of` child outside its parent's geography is **flagged** (`geo_mismatch`), not blocked. One current `member_of` per child (unique index); re-federation closes the old link (history kept) |
| `inst.registrations` | `institution_id` (fixed), `registration_type` (in the type's `registration_types`; one live row per type), `authority`, `number` (never a bank account), `registered_on` (not future), `valid_until` (≥ registered), `compliance_status` (`compliant`·`due`·`overdue`·`unknown`), `note`, `verified_by/at` | `inst.tg_child_inherit`: district and geography from the institution |
| `inst.shg_details` | `institution_id` (one live row; type `details_kind = shg`), `members_count` 0–1000 + `members_as_of` (required with a count, not future), `grade`, `meeting_frequency`, `bank_linked` (yes/no only), `verified_by/at` | Counts only, no names. A details change sends a verified institution back to reported (`inst.tg_child_after`) |
| `inst.fpo_details` | `institution_id` (one live row; `details_kind = fpo`), `legal_form`, `shareholders_count`, `women_shareholders_count` (≤ all), `shareholders_as_of` (required with a count), `share_capital_inr`, `commodities` text[] (≤ 20), `ceo_in_place`, `turnover_inr` + `turnover_fy` (`YYYY-YY`), `verified_by/at` | Counts only, no shareholder names |

**Trust ladder** (`inst.tg_trust_guard` on institutions, registrations and both details tables): rows start `reported`;
`reported → verified` needs `inst.institution.verify`, no data change in the same step and a **different user than the
last editor** (separation of duties, ROLE_PERMISSION_MATRIX §4); any later data change needs `inst.institution.update` and
sends a verified row back to `reported` (`verified_by/at` cleared). `approved`/`published` are not used in slice 1
(public profiles come later, §4.3). Verifying an institution verifies its details row with it.

**Profile completeness** = the share of the type's `completeness_rules` that are met (`name_te`, `official_code`,
`formed_on`, `geo_lowest` = placed at the first level of `geo_levels`, `parent`, `registration`, `details`), computed by
`inst.compute_completeness` and refreshed by triggers when links, registrations or details change. The overview threshold
is `core.settings inst.completeness.low_threshold` (platform default 70).

**Staff functions** (schema `portal`, security invoker, `authenticated` only; the one security-definer helper is
`inst.record_history`, schema `inst`, not exposed, which reads `audit.events` for a record the caller can read):

| Function | What it does |
|---|---|
| `inst_types()` | Active types (configuration) in pyramid order |
| `inst_overview(code)` | jsonb: counts per type (total, active, verified, average completeness, below threshold, without code, without parent), SHG members and FPO shareholders **as reported**, counts per mandal and at district level, data-quality flags (geography mismatches, missing parent, missing code, incomplete, unverified, possible duplicates by name + place) and `can` (create/update/verify district-wide, import, import read) |
| `inst_list(code, type, mandal_id, status, completeness, trust, search, limit, offset)` | One page (1–200, default 50) with place, mandal, current parent, count and its date, member institutions, geography flag and the total count; search escapes LIKE wildcards |
| `inst_get(code, id)` | jsonb record: profile, trust (who verified, whether the last change is the caller's own), place and mandal, current parents, members per type, details, registrations count, `can.update/verify` over the record |
| `inst_links(code, id)` · `inst_registrations(code, id)` · `inst_parent_options(code, type, geo_unit_id, search)` · `inst_history(code, id)` | Federation tab (current and ended links) · registrations with trust · valid parents (allowed types, same district, active or dormant, those containing the place first) · history events (created, imported, edited with field names, verified, unverified, closed, deleted) |
| `inst_save(code, id, row_version, type, geo_unit_id, official_code, name_en, name_te, formed_on, status, parent_id, details)` | Insert or update; a new parent closes the current link; details as a JSON object (SHG or FPO fields). `row_version` mismatch = 40001 |
| `inst_save_registration(code, institution_id, id, row_version, type, authority, number, registered_on, valid_until, compliance_status, note, remove)` | Add, edit or remove (soft delete) a registration |
| `inst_verify(code, item, id, action)` | `institution` or `registration`, `verify` or `unverify` (needs `inst.institution.verify`; the guard refuses one's own last change) |

**Import target** (`20261127100200_inst_exchange.sql`, security definer, each checking `exchange.import.run` or
`exchange.import.commit` over the batch district first, because matching must see the whole district and a committer such
as the PD writes records without holding `inst.institution.create`): `inst.exchange_stage` (duplicates in the file, place
by LGD code, short code or name at an allowed level, dates, counts with their as-of date, parent by official code among
the allowed parent types; match by official code, else name + place; action `insert` · `update` (fills only, or a newer
dated count) · `unchanged` · `conflict` (replaces a value, several candidates, or the record is verified) · `error`),
`inst.exchange_commit` (refuses undecided conflicts, records changed since validation (40001) and an over-limit self-commit;
inserts with `source_system` = the batch's external system and trust `reported`; updates only the listed fields; stores
what rollback restores) and `inst.exchange_rollback` (only while untouched, else 55000). One template per type
(`inst.zs` … `inst.fpg`) is built from the type configuration; column labels are generic until the SERP export headers
are known (OPEN_DECISIONS #62).

### 4.5.1 Links from other registers (Wave 1 links, as migrated, 27-Nov-2026)

Migrations `supabase/migrations/20261127400000_inst_register_links.sql` (configuration columns, foreign keys, rule trigger,
register counts) and `20261127400100_portal_register_links_rpc.sql` (picker and the widened CHC / IFC functions). Additive:
no table is created, no column dropped or narrowed.

| Referencing column | Foreign key | Link role (configuration) | Seeded types with the role |
|---|---|---|---|
| `chc.centres.managed_by_institution_id` (§14.4.1) | → `inst.institutions(id)` (`centres_managed_by_institution_fk`) | `chc_manager` | FPO, VO, MS (§14.4 "managed by FPO / VO" and the `managed_by_kind` vocabulary; OPEN_DECISIONS #90) |
| `ifc.clusters.linked_fpo_institution_id` (§14.5.1) | → `inst.institutions(id)` (`clusters_linked_fpo_institution_fk`) | `ifc_fpo` | FPO |

- **Which types may be linked is configuration**: `inst.institution_types.link_roles` (text[] of role codes). The roles are
  named by the referencing module (trigger argument and portal constant); a Super Admin adds or removes a type by editing
  the type row, never code. The migration set the values only on the seeded rows still at their default.
- **Rule trigger** `inst.tg_institution_ref(column, role)` (BEFORE INSERT / UPDATE OF the column or `district_id`; security
  definer so the rules do not depend on what the caller sees): when the link is set or changed, the institution must exist,
  be live (`deleted_at` null, `record_status` not `deleted`), belong to the **same district**, have a type whose
  `link_roles` contain the role, be `active` or `dormant`, and, for a signed-in user, be readable by that user
  (`authz.can_reach('inst.institution.read', ...)`, the institutions select rule); otherwise 23514. An unchanged link is
  not re-checked, so a later status change, or an editor outside the institution's area, does not block other edits.
- **Foreign keys** were added `not valid` and then validated (the tables were empty everywhere), with partial indexes on the
  referencing columns. Rows are soft-deleted, so the foreign key never cascades.
- **Staff functions**: `portal.inst_link_options(code, role, search, limit)` (security invoker: live, active or dormant
  institutions of the district with the role, search on name en / te and official code with LIKE wildcards escaped, pyramid
  then name order, 1-100, default 50); `portal.chc_centres` / `portal.ifc_clusters` return the linked institution's
  name, type, official code and status after their earlier columns (null when the caller cannot read it: RLS); and
  `portal.chc_save_centre` / `portal.ifc_save_cluster` take the link as a **last argument with default null**. These four
  were replaced with `drop function` + `create function` in one migration (a wider signature; no data change; OPEN_DECISIONS
  #91). `chc_save_centre` sets `managed_by_kind` from the linked type (its code when it is a kind of the vocabulary, else
  `other`).

---

## 5. Generic Intervention Model (the core of "all schemes")

> **Superseded and unified by [CORE_FOUNDATION](CORE_FOUNDATION.md)** ([ADR-17](adr/ADR-17-project-lifecycle-spine.md)): scheme = Programme, participation = Unit, and progress is recorded as tracking events with canonical statuses. The tables below remain as the conceptual origin. Implement them as the `proj` tables in §14.1.

Every target-vs-achievement programme in the SERP dashboards has the same shape: *a scheme, a beneficiary unit, a pipeline of stages, targets per geography and period, and achievements.* One model handles all of them.

```mermaid
erDiagram
  SCHEME_CATEGORIES ||--o{ SCHEMES : groups
  SCHEMES ||--o{ SCHEME_STAGES : "pipeline"
  SCHEMES ||--o{ SCHEME_DISTRICT_SETTINGS : "enabled per district"
  SCHEMES ||--o{ TARGETS : "targets"
  SCHEME_STAGES ||--o{ TARGETS : "for stage"
  SCHEMES ||--o{ PARTICIPATIONS : enrols
  PARTICIPATIONS ||--o{ PARTICIPATION_EVENTS : "stage history"
  SCHEMES ||--o{ AGGREGATE_REPORTS : "when only totals exist"
  FORM_VERSIONS ||--o{ PARTICIPATIONS : "extra fields"

  SCHEMES {
    uuid id PK
    text code UK "farm.mini_dairy_unit"
    text name_en
    text name_te
    text category_code "farm|non_farm|credit|fnhw|cbo|social|infrastructure"
    text sector_code "livestock|agriculture|..."
    text beneficiary_type "member|shg|vo|fpo|enterprise|farmer|household"
    text unit "units|households|members|amount_inr_cr"
    text funding_source "e.g. PMFME, SVEP, State"
    uuid form_definition_id "optional custom fields"
    bool is_state_defined
    text status
  }
  SCHEME_STAGES {
    uuid id PK
    uuid scheme_id FK
    int seq
    text code "identified|mcp_generated|sanctioned|disbursed|grounded|achieved"
    text name_en
    bool counts_as_achievement
  }
  TARGETS {
    uuid id PK
    uuid scheme_id FK
    uuid stage_id FK
    uuid district_id FK
    uuid geo_unit_id FK
    uuid period_id FK
    numeric target_value
    text trust_level
  }
  PARTICIPATIONS {
    uuid id PK
    uuid scheme_id FK
    uuid district_id FK
    ltree geo_path
    text beneficiary_type
    uuid beneficiary_id "polymorphic: member/shg/fpo/enterprise..."
    uuid current_stage_id FK
    numeric amount_inr
    uuid form_submission_id "custom fields"
    text trust_level
  }
  AGGREGATE_REPORTS {
    uuid id PK
    uuid scheme_id FK
    uuid stage_id FK
    uuid district_id FK
    uuid geo_unit_id FK
    uuid period_id FK
    numeric value
    text trust_level
    text source_system
  }
```

**Two levels of granularity, by design:**
- `participations` for **record-level** tracking: this SHG member got a dairy unit, sanctioned on a date, grounded with photo evidence.
- `aggregate_reports` for **count-level** data, e.g. "Mini Dairy Units, Manyam, identified 210, achieved 68" imported from SERP. The pilot can start with aggregates from day 1 and move to record-level tracking scheme by scheme.

**Achievement** is computed by the indicator engine: the count or sum of participations at a stage with `counts_as_achievement`, **or** the latest approved aggregate report if no record-level data exists for that scheme and geography. The indicator records which method it used.

**Polymorphic beneficiary.** `beneficiary_id` is validated by a trigger against `beneficiary_type`. A view, `prog.participation_beneficiaries`, resolves display names under RLS.

---

## 6. Domain-specific tables (beyond the generic model)

These get proper tables because they have their own lifecycle, not just targets.

| Schema.table | Purpose | Key columns |
|---|---|---|
| `credit.fund_sources` | Bank Linkage, Stree Nidhi, Unnathi, CIF, CEF, PMEGP, PMFME, Mudra, SVEP, OSF, Lakhpati Didi, SHG internal lending, VO internal lending | code, name, type (bank/state/central/internal), interest_subvention flag |
| `credit.mcps` | Micro Credit Plans | shg_id, member_id (opt), fund_source_id, purpose_sector, amount_planned, status, period |
| `credit.linkages` | Sanctions / disbursements | mcp_id, fund_source_id, sanctioned_amount, sanctioned_on, disbursed_amount, disbursed_on, bank_branch_code |
| `credit.recovery_snapshots` | Recovery % by fund source and geography and period | fund_source_id, geo_unit_id, period_id, demand, collection, recovery_pct |
| `liv.enterprises` | Enterprises / units (grounded assets) | owner type and id, sector, activity, scheme_id, grounded_on, asset_description, evidence |
| `liv.enterprise_assets` | Assets per enterprise | asset_type, quantity, value, photo refs |
| `agri.farmers` | Farmer profile (links to member where applicable) | member_id (opt), land_holding_acres, category |
| `agri.farms` | Plots | farmer_id, village_id, area_acres, irrigation, geo point (opt) |
| `agri.crop_cycles` | Seasons | farm_id, season (kharif/rabi/zaid), crop, practice (natural farming…), sown_on, harvested_on, yield |
| `ifc.*` | Integrated Farming Clusters and LSCs | See §14.5 (replaces `fpo.ifcs`) |
| `chc.*` | Custom Hiring Centres, equipment, rates, bookings, cashbook | See §14.4 (replaces `fpo.chcs`, `fpo.chc_equipment`, `fpo.chc_hirings`) |
| `inst.meetings` | Meetings of any institution (SHG monthly, VO/MS general body and EC, FPO board/AGM), attendance, decisions | institution_id, meeting_type, held_on, attendance, minutes document, decisions (form) |
| `inst.crps` | CRP registry (CRPs are SHG members working as community resource persons) | person_id, crp_type, assigned_geo, active |
| `content.products` | Product catalogue (as migrated: §10.3) | producer type and id, category, name_en/te, description, price_range, images, status |
| `content.enquiries` | Buyer enquiries | product_id, name, phone, message, status (no payment) |

---

## 7. Configuration, forms and workflow

```mermaid
erDiagram
  FORM_DEFINITIONS ||--o{ FORM_VERSIONS : versions
  FORM_VERSIONS ||--o{ FORM_SUBMISSIONS : "filled as"
  WORKFLOW_DEFINITIONS ||--o{ WORKFLOW_INSTANCES : runs
  WORKFLOW_INSTANCES ||--o{ WORKFLOW_EVENTS : history
  DASHBOARDS ||--o{ DASHBOARD_WIDGETS : contains
  INDICATORS ||--o{ DASHBOARD_WIDGETS : feeds
  INDICATORS ||--o{ INDICATOR_VALUES : computed

  FORM_DEFINITIONS {
    uuid id PK
    text key "field.crp_monthly_report"
    uuid district_id "null = state template"
    text module_key
  }
  FORM_VERSIONS {
    uuid id PK
    uuid form_definition_id FK
    int version
    jsonb schema "sections, fields, options, rules, conditions"
    text status "draft|published|retired"
    timestamptz published_at
  }
  FORM_SUBMISSIONS {
    uuid id PK
    uuid form_version_id FK
    uuid district_id FK
    ltree geo_path
    text subject_type "shg|vo|village|cluster|participation..."
    uuid subject_id
    jsonb data "validated against version.schema"
    uuid client_uuid UK "offline idempotency key"
    text trust_level
  }
  WORKFLOW_DEFINITIONS {
    uuid id PK
    text key "field_report|content_publish|import_commit"
    int version
    jsonb states
    jsonb transitions "from, to, permission, approval_level, sla_hours"
  }
  WORKFLOW_INSTANCES {
    uuid id PK
    uuid definition_id FK
    uuid district_id FK
    text entity_type
    uuid entity_id
    text current_state
    uuid assigned_to
    timestamptz due_at
  }
  WORKFLOW_EVENTS {
    uuid id PK
    uuid instance_id FK
    text from_state
    text to_state
    uuid actor
    text comment
    timestamptz at
  }
  INDICATORS {
    text code PK "cbo.shg_count"
    text name_en
    text unit
    text method "count|sum|ratio|custom_sql|aggregate_report"
    text sql_function
    text periodicity
    text aggregation "sum|avg|latest|max"
    text source_note
  }
  INDICATOR_VALUES {
    text indicator_code FK
    uuid district_id
    uuid geo_unit_id
    uuid period_id
    text trust_level
    numeric value
    timestamptz computed_at
  }
```

**Rules for metadata-driven forms**
- Form versions are **immutable once published**. A change creates a new version, and old submissions stay valid against their own version.
- `form_submissions.data` is validated server-side against its version schema (Zod schemas are generated from the form JSON).
- A field that is frequently filtered or aggregated gets **promoted**, either into an indicator function or (by migration) into a real column. Business data is never kept only in JSON.
- Stable entities (SHG, FPO, enterprise, loan) are **never** modelled as form submissions.

**Standard workflows (seeded)**

| Key | States |
|---|---|
| `field_report` | draft → submitted → under_review → (correction_required ↺) → verified → approved → closed |
| `content_publish` | draft → submitted → reviewed → approved → published → archived |
| `achievement_verify` | reported → verified → approved → published |
| `import_commit` | uploaded → mapped → validated → previewed → committed → (rolled_back) |

### 7.1 Settings and thresholds (`core.settings`)

Simple values that change behaviour without code, such as alert thresholds, recovery %, overdue days and the field app's stale-sync hours, live in one table in `core`. Structured configuration (forms, workflows, dashboards, menus, indicators) stays in the `config` schema. There is no `config.settings`.

| Column | Meaning |
|---|---|
| `key` | Dotted name, owned by a module manifest, e.g. `field.sync.stale_hours` |
| `district_id` | `null` = platform default (one row per key). A value = that district's override. Unique on (`key`, `district_id`) |
| `value` | `jsonb`, validated against the key's schema (allowed values or range) declared in the module manifest. Checked server-side (Zod) and by a database check function |
| `updated_by`, `updated_at` | Last change. Each change also writes an `audit.events` row with the old and new value |

- **Resolution:** a district reads its own row if one exists, otherwise the platform default (`core.setting(key, district_id)` returns the effective value). Removing a district row goes back to the default. Nothing is copied into district rows.
- **Who can write:** each key names the permission needed for the district row (e.g. `field.sync.configure`) and for the platform row (Super Admin only, e.g. `field.sync.platform_default`). State Admin and District Admin rights come from `core.delegation_policies`. RLS: platform rows are readable by every signed-in user; district rows by users whose scope includes the district.
- **Example:** `field.sync.stale_hours`: allowed 12 · 24 · 48 · 72 · 168, platform default 24 (MOBILE_ARCHITECTURE §6.4).
- **As seeded:** `dashboard.register_counts.enabled` (boolean, platform default `false`): whether the dashboard shows live counts from the Institution Registry for a district (§14.1.1, OPEN_DECISIONS #94). Written by the Super Admin until per-key write permissions exist.
- **As seeded (buyer hub slice 1, 28-Nov-2026):** `mkt.buyer.reveal_level`: allowed `district` · `state`, platform default `district`; any other value is read as `district` (`mkt.reveal_level`). The district row will need `mkt.cfg` (PD, District Admin); until that screen exists the Super Admin writes it (OPEN_DECISIONS #150). It sets how precisely "For buyers" shows a lot's location before the DRDA introduces the producer; finer levels need a new ADR (ADR-19, §14.6).

- **Settings registry (as migrated 30-Nov-2026, `20261130500000_config_settings_registry.sql`, `20261130500100_portal_settings_rpc.sql`).**
  The per-key schema lives in **`config.setting_definitions`** (data, not code; platform table, members read, Super Admin
  writes, audited): `key` (PK = the `core.settings` key), `module_key`, `value_type` (`boolean` · `integer` · `number` ·
  `text` · `enum` · `url` https only · `phone` · `json`), `allowed_values` (JSON array; required for `enum`), `min_value`,
  `max_value`, `max_length`, `nullable`, `unit_en/te`, `label_en/te`, `help_en/te`, `district_override` (false =
  platform-wide only), `district_permission` (permission a non-Super-Admin needs in the district; null = Super Admin only),
  `editable_in_portal` (false = shown read-only, written by nobody through RLS), `sort_order`, `source_note_en`, standard
  housekeeping columns. Seeded for every key seeded today (OPEN_DECISIONS #300, #307). The check function
  `core.setting_value_problem(key, value)` (null or `required` · `type` · `range` · `length` · `format` · `allowed`) runs in
  the trigger `settings_20_validate` on every live write of `core.settings` and in `portal.settings_save`.
  **Write rule** `authz.can_write_setting(key, district_id)` (replaced): key without a definition → Super Admin; not
  editable in the portal → nobody; platform row → Super Admin; platform-wide key → no district row; district row → Super
  Admin, or `authz.can(district_permission, district, null)` **and** `authz.delegated('settings.write:' || key, district)`
  (#301). New permissions `core.setting.read` / `core.setting.update` (State Admin, PD, District Admin; #302); seeded
  delegation `settings.write:mkt.buyer.reveal_level` (PD, District Admin) and `settings.write:inst.completeness.low_threshold`
  (State Admin, District Admin) (#303). Portal functions (security invoker): `settings_list(district)` (definition,
  platform value, district value, effective value, `can_write_platform`, `can_write_district`, roles holding
  `settings.write:<key>` here), `settings_save(district, key, scope district|platform, value JSON text, row_version)`,
  `settings_reset(district, key, row_version)` (soft-deletes the district row, #308), `settings_history(district, key)`
  (audit trail via `core.setting_history`, security definer). pgTAP `290_settings_registry`, `291_settings_write`.
- **As seeded (product catalogue slice 1, 30-Nov-2026):** `public_site.product_categories`: jsonb array of `{key, name_en, name_te, icon, tone}` (16 categories, §10.3); a district override replaces the list. A `public_site.*` key, so the public site reads it through `authz.public_setting`. Written by the Super Admin (OPEN_DECISIONS #323).

- **As seeded (demo data pack, 29-Nov-2026):** `demo.data.present` (boolean, platform default `false`). The removable demo data pack (`tools/demo-data`, `supabase/demo/load.sql`) writes the district row `true` and `supabase/demo/remove.sql` deletes it; while it is true the portal shows a "Demo data" banner on every page of the district (`portal.demo_status`, OPEN_DECISIONS #180–#189). Written only by the pack as the database owner, never from a screen.
- **As seeded (field app slice 1, 30-Nov-2026):** `field.sync.stale_hours` (number of hours, platform default 24, allowed 12 · 24 · 48 · 72 · 168, database check `settings_field_sync_stale_hours`). Read by `field.sync_stale_hours` (§8.3); since the Wave 3 merge described in `config.setting_definitions` and editable per district by the PD and District Admin (delegated, OPEN_DECISIONS #316).

### 7.2 Delegation policies (`core.delegation_policies`)

The Platform Super Admin controls everything. This table records what the Super Admin has handed down to other roles, and which part of each power. A role's permissions (`iam.role_permissions`) say what it may do with **data**. Delegation says what it may **manage**: configuration, other users' access, and publishing. Both are data; neither is code.

| Column | Meaning |
|---|---|
| `id` | uuid |
| `capability` | Code of a manageable power, declared in a module manifest with `delegable: true`. Examples: `module.enable`, `user.manage`, `role.create`, `site_design.publish`, `dashboard.role_default.manage`, `reminder_rules.override`, `settings.write:field.sync.stale_hours` |
| `grantee_role_id` | → `iam.roles`. The role receiving the power (State Admin, District Admin, PD, …). A role id, never a role name in code |
| `district_id` | `null` = applies in every district. A value = a district-specific exception that overrides the all-district row for that district |
| `effect` | `allow` · `request` (the role may draft the change, but the Super Admin approves it) · `deny` |
| `limits` | `jsonb`, validated against the capability's schema in its manifest. Examples: `{"fields":["before","daily","skipSunday","channels.inapp","channels.email"]}` for reminder rules; `{"own_district":true,"max_role_level":40}` for user management; `{"from_templates_only":true}` for AI agents |
| `valid_from`, `valid_to` | Optional window, e.g. extra rights during onboarding |
| `reason`, `updated_by`, `updated_at` | Why and who. Every change also writes `audit.events` with the old and new row |

Unique on (`capability`, `grantee_role_id`, `district_id`).

**How a check works** (`authz.delegated(capability, district_id, field?)`, used inside `authz.can()`):
1. The Platform Super Admin is always allowed; nothing in this table can restrict them.
2. A delegable action needs **both** the role's permission and a delegation row allowing it. Either one alone is not enough.
3. The district-specific row wins over the all-district row. No row means not delegated, so only the Super Admin can do it.
4. `request` lets the user prepare the change, which waits in the Super Admin's approvals. `deny` hides the control. In the portal, a field the role may not change shows read-only with "Set by Super Admin" (or by whoever holds it).
5. `limits` narrow an `allow`. A field not in `limits.fields` stays read-only, and a role above `max_role_level` cannot be granted. Role grants are still limited to lower levels within the granter's scope (`iam.grant_role`, ROLE_PERMISSION_MATRIX §4).
6. Expired rows (`valid_to` passed) are ignored. Changes take effect on the next request; `authz.user_scopes` is refreshed by trigger.

**Writes and visibility:** only the Super Admin writes, with permission `platform.delegation.manage`, through *Platform control → Delegation*. Administrators can read the rows for their own tier and districts, so the UI can explain why something is locked. Other users only ever see the effect. This is a platform table, not a district-owned business table: `district_id` is optional and it has no `geo_path`. It still has RLS enabled, policies and pgTAP tests, including "District Admin cannot write delegation_policies" and "a district exception does not leak to another district".

**Seeded defaults** (idempotent, editable afterwards by the Super Admin):

| Source | Default |
|---|---|
| PLATFORM_CONTROL_INTEGRATIONS_AI §1.3 | The admin-tier matrix. Examples: State Admin may enable modules for any district; District Admin may *request* it; District Admin may manage users in their own district below their own level |
| CORE_FOUNDATION §14.7.1 | `reminder_rules.override` for PD and District Admin, with `limits.fields` = reminder offsets, overdue reminders, holiday shift and in-app/email channels. Ladder, blocked threshold, acknowledge hold and SMS/WhatsApp stay with the Super Admin |
| DESIGN_DIRECTION §4.4 (site design) | `site_design.publish` for PD, own district, all six elements. The library and GIGW-locked parts stay with the Super Admin |
| ROLE_PERMISSION_MATRIX (dashboards) | `dashboard.role_default.manage` for PD and District Admin, own district |
| MOBILE_ARCHITECTURE §6.4 | `settings.write:field.sync.stale_hours` for PD and District Admin, own district. The platform row stays with the Super Admin |
| Settings registry (30-Nov-2026, OPEN_DECISIONS #303) | `settings.write:mkt.buyer.reveal_level` for PD and District Admin; `settings.write:inst.completeness.low_threshold` for State Admin and District Admin |

**Delegation screen and capability catalogue (as migrated 30-Nov-2026, `20261130500000`, `20261130500100`).**
`config.delegable_capabilities` (platform table: `code` PK, `module_key`, `name_en/te`, `description_en/te`, `sort_order`,
housekeeping; members read, Super Admin writes, audited) lists the capabilities a row may take, seeded with the eight that
`authz.delegated` checks today; `settings.write:<key>` capabilities are derived from district-overridable rows of
`config.setting_definitions` (#313). Portal functions (security invoker, RLS of this table decides):
`delegation_overview(district)` (rows in force for the district with capability and role names, `overridden` when a
district exception replaces the all-district row, `can_manage`; needs `core.delegation.read`), `delegation_options()`,
`delegation_save(district, id, row_version, capability, role_id, scope all|district, effect, reason)` (change effect and
reason, or add a row without limits; a removed row is revived), `delegation_remove(district, id, row_version, reason)` (soft
delete). Only `platform.delegation.manage`; a reason is always required; limits and validity are shown, not edited (#314).
pgTAP `293_delegation_screen`.


### 7.3 Designations (`config.designations`, as migrated 29-Nov-2026)

Migration `supabase/migrations/20261129400200_config_designations.sql`. Staff designations of the DRDA-Velugu offices are
**configuration** (CLAUDE.md principle 4), not access: permissions come only from `iam.user_assignments` (principle 3). A
designation carries the role template **suggested** as the default when a holder is invited; the suggestion is a
proposal until the owner confirms it (OPEN_DECISIONS #209). Platform table (no district): RLS select
`authz.is_member()`, insert / update `authz.has_full_control()` (Super Admin), no delete policy; housekeeping and audit
triggers; `COMMENT ON` everything; schema `config` stays unexposed. Seeded insert-if-missing by the migration with the 31
designations of the DRDA-Velugu Vizianagaram district staff organogram (26-11-2026; designations only, no names), Telugu as
working translations. pgTAP: `supabase/tests/database/240_drda_config.test.sql`.

| Column | Meaning |
|---|---|
| `code` (PK) | Stable designation code (e.g. `project_director`, `dpm_non_farm`, `voa`) |
| `name_en`, `name_te`, `short_en` | Names as in the organogram (abbreviations expanded) and the short form used in DRDA documents (e.g. *DPM LH Farm*) |
| `office` | `leadership` (Collector, PD, APD) · `velugu_hq` (Velugu district headquarters) · `drda_office` (DRDA establishment) · `field` |
| `work_level` | `district` · `cluster` (a group of mandals) · `mandal` · `village` |
| `description_en` | What the post covers where the organogram says it (e.g. a cluster of 5 to 9 villages / VOs) |
| `suggested_role_key` | Key of a state role template (`iam.roles.key`, `district_id` null); null = no portal role suggested. No foreign key (roles are seed data loaded after the migrations); pgTAP checks every key against the seeded templates and that none carries a `platform.*` permission |
| `suggestion_status` | `to_confirm` (seeded) · `confirmed` (by the platform owner) |
| `suggestion_confirmed_by`, `suggestion_confirmed_at` | Who confirmed (or changed and confirmed) the suggestion and when (added 30-Nov-2026, `20261130500000`) |
| `source_note_en`, `sort_order`, housekeeping columns | Source document and date; organogram order |

**Confirmation (as migrated 30-Nov-2026).** The update policy uses `authz.can_confirm_designations()`: the Super Admin, or a
state-wide holder of `config.designation.manage` (seeded to the State Admin) with an allow for the delegated capability
`designation.confirm` (not seeded). The trigger `designations_30_guard` lets a delegated confirmer change only the
suggestion columns. Portal functions: `designations_list()` (with `can_confirm`), `designation_role_options()` (state
templates without `platform.*` permissions, `config.suggestible_role`), `designation_confirm(code, role_key, row_version)`
(empty role = no portal role). pgTAP `292_designation_confirm` (OPEN_DECISIONS #311).

Not built: reporting lines between designations, district-specific designations and a designation field on staff
profiles / invitations (next step with the invitation screen, #312).

### 7.4 Form registry and submissions (minimal, as migrated 30-Nov-2026)

Migration `supabase/migrations/20261130200000_field_forms_and_reports.sql` (module `field`). The minimal registry the field
reports need; the form builder screen and district forms come in Wave 4 (OPEN_DECISIONS #243). Versions are configuration
the Super Admin manages (`config.form.manage`; no screen yet). pgTAP: `supabase/tests/database/260_forms_registry.test.sql`.

| Table | Columns (beyond housekeeping) | Rules |
|---|---|---|
| `config.forms` (platform) | `key` PK (`field.visit_note_sample`), `module_key`, `purpose` (`field_report` · `ifc_consolidated`), `title_en/te`, `description_en/te`, `read_permission`, `submit_permission`, `is_sample`, `sort_order` | Members read; insert / update need `config.form.manage` (Super Admin). Which permission reads and submits a form is data, used by `authz.can_read_form_submission` / `authz.can_submit_form` |
| `config.form_versions` (platform) | `id`, `form_key` → forms, `version` (unique per form), `status` (`draft` · `published` · `retired`), `definition` jsonb, `change_note`, `published_at`, `retired_at` | `config.tg_form_version_guard`: definition checked by `config.form_definition_problem`; a draft may change; **a published version is immutable** (only published → retired). Only published versions are filled in |
| `data.form_submissions` (district) | standard columns, `form_version_id` → versions, `form_key`, `form_version` (copied), `answers` jsonb, `state` (`draft` · `final`), `finalized_at`, `previous_id` (the version it corrects), `client_uuid` unique | `data.tg_submission_guard`: answers checked by **`config.form_answer_errors`** (drafts: types and limits; final: required answers too) — a submission that does not match its version is refused (`22023 forms: answer <key>: <code>`, all errors as JSON in DETAIL). A final submission never changes; only its trust level follows the report's review. RLS: the author, or the form's `read_permission` over the place; writes need the form's `submit_permission` |

**Definition format** (`config.form_versions.definition`; the same rules in TypeScript: `@serp/db/forms` `formDefinitionSchema`,
`answerErrors`, `answersSchema` — "Zod generated from the form JSON"; unknown properties are refused):

```json
{ "note_en": "…", "note_te": "…",
  "sections": [ { "key": "meeting", "title_en": "The meeting", "title_te": "…", "description_en": "…",
    "fields": [
      { "key": "meeting_held", "type": "yes_no", "required": true, "label_en": "Was the meeting held?", "label_te": "…" },
      { "key": "members_present", "type": "count", "min": 0, "max": 2000, "required": true, "label_en": "Members present (total)",
        "help_en": "A number only; no names.", "show_if": { "field": "meeting_held", "equals": true } },
      { "key": "savings_collected", "type": "number", "min": 0, "decimals": 2, "unit_en": "₹", "label_en": "Savings collected" },
      { "key": "follow_up_by", "type": "date", "not_future": false, "label_en": "Follow up by" },
      { "key": "overall", "type": "select", "options": [ { "value": "good", "label_en": "Going well", "label_te": "…" } ] },
      { "key": "topics", "type": "multi_select", "min_choices": 1, "max_choices": 3, "options": [ … ] },
      { "key": "note", "type": "text", "max_length": 300, "label_en": "Anything else?" } ] } ] }
```

Types: `text` (`max_length` 1-2000, default 300) · `number` (`min`, `max`, `decimals` 0-4 default 2, `unit_en/te`) · `count`
(whole number, `min` default 0, `max`, unit) · `date` (`not_future`, IST) · `select` · `yes_no` · `multi_select` (`min_choices`,
`max_choices`). Sections are the section headers (one step per section in the field app). `show_if` refers to an earlier
field; a skipped field must not be answered. Answers: text = string, number / count = number, date = `YYYY-MM-DD`, select =
option value, yes_no = boolean, multi_select = array of option values. Error codes (shared by SQL and TS, i18n
`forms.errors.*`): `required`, `unknown_field`, `not_shown`, `type`, `empty`, `too_long`, `min`, `max`, `decimals`,
`whole_number`, `date`, `future`, `not_option`, `duplicate`, `too_few`, `too_many`.

**Seeded (samples only, OPEN_DECISIONS #240):** the docs do not list the fields of the CRP or IFC report formats (the
prototype's four forms are labelled samples), so two clearly labelled sample forms are seeded, insert-if-missing:
*Field visit note (sample)* (`field.visit_note_sample`, purpose `field_report`) and *IFC cluster monthly summary (sample)*
(`field.ifc_summary_sample`, purpose `ifc_consolidated`: narrative only, the figures come from the CRP reports it pulls in).
Group-level answers only: no member names, phone, Aadhaar or bank numbers (pgTAP checks the field keys). SERP supplies the
real formats; they become new forms or versions, never code.

Not built: the `workflow_definitions` / `workflow_instances` tables of the diagram above (the `field_report` workflow is
enforced by `field.tg_report_guard` with its own history, §8.2; OPEN_DECISIONS #245), district-specific forms, conditions
other than `show_if … equals`, a form builder screen. District forms, more conditions and the builder screen came with Wave 4 (§7.4.1).

#### 7.4.1 District forms and the form builder (Wave 4, as migrated 01-Dec-2026)

Migrations `20261201100000_config_district_forms.sql` (expand only) and `20261201100100_portal_form_builder_rpc.sql`
(module `field`; OPEN_DECISIONS #243, #350-#364). Screens `/d/{district}/forms` (PORTAL_SCREEN_INVENTORY "Forms").
pgTAP `320`-`324`; the SQL and TypeScript validators are held to one shared fixture
(`packages/db/test/fixtures/form-parity.json`, run against `@serp/db/forms` in `packages/db` and against the SQL functions in
`tools/db-harness`).

| Change | As migrated |
|---|---|
| `config.forms.district_id` (new, nullable → `core.districts`) | `null` = a **state form** (every district), else a **district form** of that district. Fixed once set (`config.tg_form_guard`, 42501). `key` stays the primary key (it is referenced by `config.form_versions`, `data.form_submissions`, `field.reports` and `work.task_templates.form_key`), so keys are unique across scopes: a district form's key is `<module>.<district segment>.<name>` (segment = the district code with `-` → `_`, `config.form_district_segment`), checked by the guard. A district form therefore never shadows a state form (#350). Its read / submit permissions must be catalogue codes of the form's module |
| Who manages | **State forms**: `config.form.manage` platform-wide (the Super Admin), unchanged. **District forms**: `config.form.manage`, or `field.form.manage` district-wide in that district **and** an allow for the delegable capability `forms.manage` (`config.delegable_capabilities`, `core.delegation_policies`; seeded allow for State Admin and District Admin, deny for PD, DPM and Module Admin). One rule, `authz.can_manage_forms(district_id)` / `authz.can_manage_form(form_key)`, used by the insert / update policies of both tables |
| Who reads | State forms: every member (unchanged). District forms: holders of the form's read or submit permission reaching that district, or of `field.form.manage` there (`authz.can_read_form`, `authz.can_read_form_key`). `authz.can_submit_form` now also requires a district form to be filled in only in its own district |
| Versions | Unchanged guard (draft editable, published immutable, published → retired). New: **one open draft per form** (partial unique index `form_versions_one_draft`); a draft may be discarded (`deleted_at`). Publishing a new version **supersedes** the older published one (the chooser offers the newest published version) but does not retire it, so offline phones holding the older version can still send (#353). Retiring is a separate step |
| Conditions | `show_if` takes one of `{"field", "equals": v}`, `{"field", "not_equals": v}` or `{"field", "in": [v, …]}` (1-50 text / number / yes-no values) on an earlier field (`config.form_condition_holds`). `not_equals` and `in` hold only when the controlling question is shown **and answered** (#352). `config.form_definition_problem` and `config.form_answer_errors` replaced with the same signatures; every earlier definition stays valid. Field types unchanged (the seven above) |
| Telugu | `config.form_translation_gaps(definition)`: every section title, field label, option label, and any help, description, unit or note that has English text needs its Telugu text. A version is **published only without gaps** (`portal.form_publish`); drafts may have gaps (#354) |
| Usage | `config.form_usage(form_key, district_id)` (security definer, counts only): submissions, sent submissions and answers per field key in one district (all districts only for the Super Admin) |

Portal functions (security invoker; 42501 not allowed, 22023 invalid, 40001 someone else saved first, P0002 not found):
`portal.form_list(district)`, `portal.form_get(district, key)`, `portal.form_options(district)`,
`portal.form_save(district, key, row_version, scope, name, purpose, title_en/te, description_en/te, read_permission,
submit_permission, definition)` (create with a first draft, or change the header), `portal.form_new_version(district, key,
change_note)` (a draft copied from the newest version), `portal.form_save_draft(district, version_id, row_version, definition,
change_note)` (the definition is checked by `config.form_definition_problem` before it is stored), `portal.form_check(district,
definition, answers, complete)` (definition problem, Telugu gaps and the database's answer errors for test answers),
`portal.form_publish(district, version_id, row_version, confirm_removed)` (refuses Telugu gaps; refuses until confirmed when a
field of the published version that has answers is removed or changes type: `forms: confirm removed fields`), `portal.form_retire`,
`portal.form_discard_draft`, `portal.form_set_active`. `portal.field_forms` (replaced) offers state forms plus the district's own
forms, so a newly published district version reaches the portal and the field app at the next load, without a deploy.


---

## 8. Field operations

| Table | Purpose |
|---|---|
| `field.visits` | Visit log: who, where, when, GPS (optional, consent-based), linked tasks (`work.tasks`) |
| `field.reports` | Report header: reporter role (CRP/IFC), period, subject geography, workflow instance, `form_submission_id`, optional `task_id` (the `work.tasks` row it completes) |
| `field.report_links` | IFC consolidation: the IFC report references the CRP reports it summarises, so nothing is entered twice |
| `field.evidence` | Files: storage path, type, hash (sha256), captured_at, GPS (opt), linked report or participation |
| `field.sync_log` | Device sync history: device id, client_uuid, status, conflict resolution. **As migrated (field app slice 1): §8.3** |
| `field.sync_log` | Device sync history: device id, client_uuid, status, conflict resolution (field app slice) |

As migrated: §8.2 (visits, reports, report events, report links, evidence).

Field tasks (e.g. "CRP monthly SHG visit", the IFC monthly report) are not kept here. They are `work.tasks` rows like every other task (§8.1), so a CRP has one to-do list, with the same reminders and escalation as project and circular tasks.

### 8.1 Tasks, reminders and escalation (`work`)

One task model for the whole platform (module `work`, ARCHITECTURE #30). It replaces the earlier `field.tasks` and `field.task_templates`. Behaviour (sources, boards, ladder, jobs) is in CORE_FOUNDATION §14.7.

| Table | Purpose |
|---|---|
| `work.task_templates` | Recurring task definitions and the reporting calendar: e.g. "CRP monthly SHG visit", "IFC monthly report, due 5th". Title, recurrence, owner rule (resolved from assignments, never a name), `form_key` when the task is done by sending a form, district scope. A job creates the `work.tasks` rows |
| `work.tasks` | Every task. `source_type` (`template` · `milestone` · `circular` · `visit_plan` · `visit_followup` · `visit_review` · `due_diligence` · `fund_rule` · `document` · `assignment` · `manual`) + `source_id`. Also: `project_id` (null for district and field tasks), owner (a user, or a role group such as "APMs (all mandals)"), due, `letter_due` (a circular's original deadline, kept for audit), priority, status (`open` · `in_progress` · `blocked` + reason · `done`), checklist, `form_key`, standard columns incl. `district_id` + `geo_path` |
| `work.task_watchers` | People informed about a task without owning it (e.g. the other roles a circular names). One owner per task |
| `work.reminder_rules` | Reminder and escalation rule set: one platform default + optional district override. Which fields a district may change is set by `core.delegation_policies` (capability `reminder_rules.override`, §7.2). Task types may carry their own offsets |
| `work.task_reminders` | Append-only log of reminders sent (task, offset, channel, day). Idempotent per task and day |
| `work.task_escalations` | Append-only escalation levels (task, level, target resolved from assignments, reason overdue/blocked, acknowledged by/at). Idempotent per task, level and day |

- **Field link:** a task with a `form_key` closes when the matching `field.reports` row is submitted with its `task_id`. A report that is returned reopens nothing; the correction is tracked on the report (§7 `field_report` workflow).
- **Events:** `task.overdue`, `task.reminded`, `task.escalated`, `task.escalation_acknowledged` go to `integ.event_outbox` and `notify`. `notify` delivers messages; it does not hold the rules.
- **RLS:** owners and watchers see their tasks; supervisors see tasks in their geography (`geo_path`); PD and admins see the district. The state roll-up reads counts only, through an aggregate view with no names.

### 8.3 Device sync log (`field.sync_log`, as migrated 30-Nov-2026)

Migrations `supabase/migrations/20261130300000_field_sync_log.sql` (schema `field` created if missing, the table, helpers,
RLS, the threshold check) and `20261130300100_portal_fieldapp_rpc.sql` (staff and phone surface). Module `fieldapp`
(MOBILE_ARCHITECTURE §3, §6.2-§6.4; OPEN_DECISIONS #260-#273). Standard columns (§2), geo_path + guard + housekeeping +
audit triggers, `COMMENT ON` everything. Schema `field` is **not exposed**: the phone and the portal reach it only through
`portal.fieldapp_*`. pgTAP: `supabase/tests/database/270_field_sync_log.test.sql`.

| Column | Meaning |
|---|---|
| `district_id`, `geo_unit_id`, `geo_path` | District of the sync and the user's working place there (the scope of their `fieldapp.use` assignment, deepest first; the district unit for district-wide users), set by the logging function; drives RLS |
| `user_id` | The session user (stamped by `field.tg_sync_log_guard`; a row naming another user is re-stamped) |
| `device_id` | Random id of one installation (made on the phone; no hardware id or device data) |
| `app_version` | Field app version the phone reported |
| `kind` | Outbox kind (`proj_event`; later `field_visit`, `field_report`, `task_done`) or `sync_run` (one summary row per sync) |
| `client_uuid` | The item's id from the phone (the idempotency key of the target function); null only on `sync_run`. Not unique here: every attempt is logged |
| `status` | `received` (not processed, the phone retries) · `applied` · `duplicate` (already had it: the existing row returned) · `conflict` (changed meanwhile) · `rejected` (no permission / not found / invalid) |
| `server_message`, `result_ref` | The server's message for a refusal; the id of the row created or matched (e.g. `proj.events.id`) |
| `queued_at_device`, `attempts` | When the phone saved it (phone clock, informational) and its earlier tries |
| `details` | `sync_run` only: the phone's counts as numbers (`pushed`, `failed`, `pending`, `attention`) |
| `received_at` | Server time (stamped) |

**Append-only:** select and insert policies only; no update or delete grant; a signed-in update is refused by the guard.
**RLS:** select `authz.is_self(user_id) or authz.can('fieldapp.sync.monitor', district_id, geo_path)` (APM: own mandal; PD,
DPM, District Admin: the district; State Admin, Super Admin: any); insert `authz.is_self(user_id) and
authz.can('fieldapp.use', district_id, geo_path)`.

**Helpers (schema `field`):** `sync_district_id(code)` (invoker) · `sync_scope_unit(district)` (definer; the caller's own
assignments only) · `sync_stale_hours(district)` (effective `field.sync.stale_hours`, 24 when unset or not allowed) ·
`sync_people(district)` (definer; holders of `fieldapp.use` whose place the **caller** may monitor; `field_staff` = through an
assignment without `fieldapp.sync.monitor`, #267).

**Functions (schema `portal`, security invoker, `authenticated`):**

| Function | What it does |
|---|---|
| `fieldapp_capabilities(code, functions)` | jsonb: user id, `can_use`, `can_monitor`, stale hours, and for each requested name whether a function of that name exists in schema `portal` (feature detection for the phone) |
| `fieldapp_log_sync(code, device_id, app_version, entries)` | Writes 1-60 entries (items + one `sync_run`) for the session user; needs `fieldapp.use` |
| `fieldapp_settings(code)` | jsonb: stale hours, source (`platform` / `district`), when the district value changed |
| `fieldapp_sync_monitor(code)` | One row per phone (user + device) in the caller's geography: last sync, the phone's counts at its last sync, refusals / applied in 7 days, `stale`, the last five log rows; plus field users who never synced. Needs `fieldapp.sync.monitor` |
| `fieldapp_device_log(code, device_id, limit)` | Recent rows of one phone the caller may read |

**Setting:** `core.settings` `field.sync.stale_hours` (§7.1) with the database check `settings_field_sync_stale_hours`
(12, 24, 48, 72, 168). Retention of the log: #268.
### 8.2 Field visits, reports, IFC links and evidence (slice 1, as migrated 30-Nov-2026)

Migrations `supabase/migrations/20261130200000_field_forms_and_reports.sql` (tables, guards, RLS, storage) and
`20261130200100_portal_field_rpc.sql` (staff functions). Schemas `field` and `data` are **not exposed**; the portal and the
field app call security-invoker `portal.field_*` functions. Standard columns (§2), `district_id` + `geo_path`, RLS through
`authz.*` (no delete policy or grant), geo_path + guard + housekeeping + audit triggers (visits and evidence redact
latitude / longitude in the audit diff), `COMMENT ON` everything. pgTAP: `261_field_reports`, `262_field_visits_evidence`.
`field.sync_log` (device sync) belongs to the field app slice and is not created here.

| Table | Purpose and main columns | Rules (guard) | RLS |
|---|---|---|---|
| `field.visits` | `visitor_id`, `visited_on`, `purpose` (`monitoring` · `verification` · `joint_inspection` · `handholding` · `fund_verification`, CORE_FOUNDATION §14.2), place `geo_unit_id`, optional subject (`subject_type` `institution` · `ifc_cluster` · `chc_centre` · `project_unit` + `subject_id`), `notes`, location (`location_consent`, `location_precision` `none` · `coarse` · `exact`, `latitude`, `longitude`, `accuracy_m`), `task_id` (no FK, #246), `source`, `client_uuid` unique | visitor = session user; not in the future (IST); a subject sets the place from its own record (same district, `field.subject_geo`); **a point only with consent** (`field.check_location`), coarse rounded to 0.01°, exact ⇒ `data_class = restricted`; only the visitor changes it | select: own, or `field.visit.read` over the place · insert `field.visit.create` · update own + `field.visit.create` |
| `field.reports` | `kind` (from the form's purpose), `form_key`, `form_submission_id` (current answers), `version`, `reporter_id`, subject + place, `period_start/end`, `status` (`draft` · `submitted` · `accepted` · `returned`), `submitted_at`, `first_submitted_at`, `reviewed_by/at`, `review_note`, `visit_id`, `task_id` (no FK), `source`, `client_uuid` unique | workflow `field_report` (`field.tg_report_guard`): the reporter saves / sends draft and returned reports; a returned report is corrected as a **new submission** (`previous_id`, version + 1) and sent again; review = `submitted → accepted / returned` by a holder of `field.report.verify` over the place, **never the reporter**, a return needs a reason, nothing else changes; accepted ⇒ report and answers `verified` | select: own, or `field.report.read` over the place · insert `field.report.create` · update: own + create, or `field.report.verify` |
| `field.report_events` | `kind` (`created` · `submitted` · `resubmitted` · `accepted` · `returned`), `version`, `note`, `actor_id`, `occurred_at` | append-only, written only by `field.tg_report_history` | select as the report |
| `field.report_links` | `report_id` (an `ifc_consolidated` report), `linked_report_id` (an accepted `field_report`) | author of the IFC report, while draft / returned; the linked report is accepted, same district, inside the period; removing sets `deleted_at` | select as the report · insert / update `field.report.create` |
| `field.evidence` | `visit_id` xor `report_id`, `storage_bucket` (`field-evidence`), `storage_path` (set by the database: `district/<code>/field/<yyyy>/<mm>/<id>.<ext>`), `mime_type` (JPEG · PNG · WebP · PDF), `bytes` (≤ `core.settings field.evidence.max_bytes`, default 4 MiB), `sha256`, `caption`, `captured_at` (device), location with consent, `stored_at`, `client_uuid` unique | only the visitor / reporter adds files; an accepted report takes no more; immutable except `stored_at` (once, by the uploader) | select: own, or `field.evidence.read` · insert / update `field.evidence.create` (+ own) |

**Workflow and tasks.** States as MOBILE_ARCHITECTURE §6.1 (`submitted` = *With APM*, `returned` = *Sent back*, `accepted` =
*Accepted*; the diagram's `under_review` / `verified` are shown as *waiting* / *accepted*, OPEN_DECISIONS #245). When a
report with `task_id` is sent (first time or again), `field.tg_report_task` calls
**`work.complete_from_report(p_task_id uuid, p_report_id uuid, p_form_key text)`** with the report's form key
(`to_regprocedure('work.complete_from_report(uuid,uuid,text)')` guard, parameterised EXECUTE, security invoker so the tasks
slice decides; its refusal stops the send). A return reopens nothing; a corrected version sent again returns
`already_closed`. **Task links (wiring, migration `20261130800000_field_work_links.sql`, #246):** foreign keys
`reports_task_fk` / `visits_task_fk` on `field.reports.task_id` / `field.visits.task_id` → `work.tasks (id)` (added NOT VALID,
then validated), partial indexes `reports_task_idx` / `visits_task_idx` (`where task_id is not null`), and triggers
`reports_12_task_link` / `visits_12_task_link` (`field.tg_task_link`: the task must be a current task of the row's district,
23503; checked through the security-definer yes / no helper `field.task_in_district(task, district)`). A visit's task is only
linked, never closed by the visit. pgTAP `310_field_work_links` (structure, district, the report → task contract end to end).

**IFC consolidation (CORE_FOUNDATION §14.6).** An IFC report (form purpose `ifc_consolidated`) is about a cluster or a place.
`portal.field_link_candidates` offers the accepted CRP reports of the period located in that place, or (for a cluster) about
the cluster or in one of its `ifc.cluster_areas`; "Pull in all" links them; `portal.field_report` returns the figures summed
from their answers (numbers and counts summed, yes/no counted as yes). Nothing is typed twice.

**Storage (SECURITY_DESIGN §4).** Private bucket `field-evidence` (`file_size_limit` 4 MiB, the MIME allow-list
above). The row comes first (`portal.field_add_evidence` returns the path), the bytes follow as the user, then
`portal.field_confirm_evidence` (on Supabase it checks the object through the definer helper `field.storage_object_exists`, because the select policy hides an unconfirmed object). Policies on `storage.objects` (select / insert
only) call **`authz.field_evidence_object(bucket, name, action)`**, the same rule as the row RLS: insert = the uploader's
row not yet stored with `field.evidence.create`; select = stored and the uploader or `field.evidence.read` over the place;
the path's district code must match. Downloads: a 5-minute signed URL through `GET /d/{district}/field/evidence/{id}`.
The migration creates bucket and policies only where the storage schema exists (Supabase; skipped on PGlite); the local
stand-in's file store (`packages/local-stack/src/file-store.ts`) applies `authz.field_evidence_object` itself. The portal
decides the type from the file's signature and removes image metadata (EXIF / XMP / text chunks) before storing.

**Staff functions** (`portal.field_*`, security invoker): `field_forms`, `field_overview`, `field_visits`, `field_reports`
(scope `all` · `mine` · `review`), `field_report` (definition, answers, versions, history, links, figures),
`field_link_candidates`, `field_evidence`, `field_subject_options`, `field_save_visit`, `field_save_report`,
`field_review_report`, `field_set_links`, `field_add_evidence`, `field_confirm_evidence`. Every create is idempotent on
`client_uuid` (a retry by the same user returns the first row with `duplicate = true`; another user's key is refused).

**Settings (§7.1):** `field.evidence.max_bytes` (4194304) and `field.report.review_due_days` (7, the overdue mark of the review
queue). **Configuration:** link role `field_subject` on every institution type (who may be a subject is data).

### 8.1.1 Tasks slice 1 (as migrated, 30-Nov-2026)

Migrations `supabase/migrations/20261130100000_work_tasks.sql` (schema, tables, guards, RLS, configuration),
`20261130100100_work_jobs.sql` (the jobs as idempotent SQL functions) and `20261130100200_portal_work_rpc.sql` (21
security-invoker `portal.work_*` functions). Schema `work` is **not exposed** through the API (staff use `portal.work_*`; the
jobs are security-definer `work.*` functions). Module `work`, nine permission codes (ROLE_PERMISSION_MATRIX §3 "Tasks"). pgTAP:
`supabase/tests/database/250_work_tasks.test.sql` (structure, configuration, RLS matrix role × district × action, guards) and
`251_work_jobs.test.sql` (generator, reminders, ladder, milestone tasks, the report contract, with a fixed `p_now`).

Every district table has the standard columns (§2), `district_id` + `geo_path`, RLS through `authz.*` with no delete policy or
grant, geo_path + housekeeping + audit triggers and `COMMENT ON` for every table and column. Children of a task (watchers,
reminders, escalations, events) take district and place from the task (`work.tg_inherit`). The guards are **security invoker**
and tell a signed-in user (`current_user = authenticated`) from the platform's own functions (jobs, triggers,
`work.complete_from_report`), which run as the function owner.

| Table | As migrated |
|---|---|
| `work.reminder_rules` | One platform default (`district_id` null, every field set, Super Admin only) + at most one override per district whose **null fields inherit** (nothing is copied). Fields: `before_days int[]`, `overdue_daily`, `holiday_shift` (Sunday → Saturday; no overdue reminder on Sundays), `ladder` (jsonb, `work.valid_ladder`), `blocked_days`, `ack_hold_days`, `channels` (`inapp` · `email` · `sms` · `whatsapp`), `digest_time`, `quiet_start` / `quiet_end`, `note`. District writes need `work.reminder_rule.manage` + delegated `reminder_rules.override`; the guard allows only the fields in the delegation's `limits.fields` and the channels in `limits.channels` (`work.override_limits`). Seeded default: reminders 2, 1, 0 days before, daily while overdue, Sunday shift, ladder 1 / 3 / 7 days, blocked threshold 5, acknowledge hold 2, in-app (OPEN_DECISIONS #224). No geography: a district configuration table like `core.settings` |
| `work.task_templates` | `district_id` (null = a platform **configuration example**, always disabled, `is_example`), place (`geo_unit_id`, required for a district template), `code` (unique per district, fixed), titles en / te, descriptions, `recurrence` (`{"freq":"monthly","day":N}` clamped to the month's end · `{"freq":"weekly","weekday":1-7}` · `{"freq":"once","on":date}`), `lead_days`, `owner_rule` (`{"kind":"each_holder"|"group","permission":code}`: a permission code over the template's geography, never a name or role name), `form_key`, `priority`, `reminder_before_days` (the task type's own offsets), `enabled` (new templates start off), `valid_from` / `valid_to`, `note_en`. Writes: `work.template.manage` + delegated `task_templates.manage`. Seeded: the two examples the documents name ("CRP monthly SHG visit", "IFC monthly report, due 5th"), disabled, no district (OPEN_DECISIONS #222) |
| `work.tasks` | `source_type` (all eleven values of §8.1) + `source_id` (null only for manual tasks) + `period_key` (template tasks: `YYYY-MM`, `YYYY-Www`, `once`), `project_id`, titles, `description`, **one owner**: `owner_user_id` *or* `owner_permission` (a group = holders of the permission whose scope reaches the place; a district-level group task is on every holder's board), `due_on`, `letter_due`, `priority`, `status` (`open` · `in_progress` · `blocked` + `blocked_reason` / `blocked_since` · `done` · `cancelled`; done and cancelled are final), `status_note`, `checklist`, `form_key`, `waits_for_task_id` (waiting tasks neither remind nor escalate), `completed_at` / `completed_by` / `completed_by_ref` (`field.reports:<id>` or `proj.milestones:<id>`). Unique per template, period and owner, and per milestone. Users create **manual** tasks only (open, reported, due today or later, owner holds `work.task.mine` in the district); the owner changes status, note and checklist; `work.task.update` also title, due date, priority, place and cancel (with a note); `work.task.assign` the owner. A form task closes only from its report, a milestone task only when the milestone is reached |
| `work.task_watchers` | Task, person (holds `work.task.mine` in the district), note; removing = `deleted_at`. Written with `work.task.update` |
| `work.task_reminders` | Append-only log: `kind` (`before` · `due` · `overdue` · `manual`), `offset_days` (negative = days overdue; null for manual), `on_date`, `channel` (only `inapp` is written), `sent_by` (manual). Unique per task, offset, day and channel (the job is idempotent). Users insert only `manual` (Remind owner, `work.task.update`) |
| `work.task_escalations` | Append-only levels: `level`, `on_date`, `reason` (`overdue` · `blocked` · `manual`), `target_user_ids`, `escalated_by`, `note`; the only later write is the acknowledgement (`acknowledged_by` / `_at` / `ack_note`, once, by a target). Unique per task, level and day; one level per task and day (job and Escalate now) |
| `work.task_events` | **Added by this slice** (not in the §8.1 list): the task's append-only history (created, status with its note, assigned, due, edited, watcher, manual reminder, escalated, acknowledged), written only by trigger; the source of `task.*` events once `integ.event_outbox` exists (OPEN_DECISIONS #229) |

**RLS.** Tasks: `work.task.read` over the place (supervisors by geography; PD and admins district-wide; State Admin all), or the
caller's part in the task (`authz.work_task_party`: owner, group member, watcher, escalation target, with `work.task.mine` in the
district). Insert `work.task.create` over the place; update `work.task.update` / `work.task.assign` over the place, or the owner.
Children: visible when the task is (escalations also to their targets). Templates: examples to members; district templates to
`work.task.read` / `work.template.manage` holders. Rules: the platform row to members; a district row to `work.task.mine` /
`work.reminder_rule.manage` holders.

**Jobs** (security definer; no scheduler is created): `work.run_due(p_now)` runs, for the IST day of `p_now`,
`work.generate_from_templates` (enabled district templates whose Sunday-shifted due date falls within `lead_days`, catching up
seven days back; one task per period and owner: each holder of the owner permission in the template's geography, on their own
scope root, or one group task), `work.sync_milestone_tasks` (one task per open milestone with a planned date whose unit, leg or
project has a current owner assignment; follows a change of owner or plan; closes reached ones), `work.send_reminders` and
`work.escalate_due` (the ladder: the next level when the days overdue, or the days blocked beyond `blocked_days`, reach the
level's `after_days`; held for `ack_hold_days` after an acknowledgement; targets from `work.ladder_targets`: `project_owner` =
the project's current owner assignment, `nearest` = holders of a permission whose scope covers the place, narrowest first,
`district` = district-wide holders; nobody twice, never the owner, logged with no target when nobody resolves). Callable by the
service role (and the Super Admin). **Scheduled** (owner decision, #225) by `20261130800100_work_schedule.sql`: pg_cron job
`work-run-due`, `30 0 * * *` (06:00 IST), `select work.run_due(now())`, created only where pg_cron is available (a no-op on
PGlite, pgTAP `312`); `POST /api/jobs/work` stays the documented alternative and is not enabled.
`work.tg_milestone_reached` (AFTER UPDATE OF `actual_on` on `proj.milestones`) closes a milestone's task at once.
`work.escalate_now(task, note)` is Escalate now. **Field link:** `work.complete_from_report(p_task_id, p_report_id, p_form_key)`
is the contract for the field-reports slice (`modules/work/README.md` "Contract").

**Mark done from the field app (wiring, `20261130800000_field_work_links.sql`, #273, #340).** Column
`work.tasks.done_client_uuid uuid` (nullable; unique partial index `tasks_done_client_uuid_idx`): the phone's idempotency key
of the *Mark done* that closed the task. Written only by `work.record_done_receipt(task, client_uuid)` (security definer; only
for a task the caller closed in the same transaction, else 42501); the task guard keeps the column from users.
`portal.work_mark_done(p_district_code, p_id, p_note, p_client_uuid)` (security invoker) returns `(task_id, status, duplicate)`:
a known key by the same user = `duplicate`; otherwise the same path as the record's Done (`portal.work_set_status`: owner or
`work.task.update` holder; a form task and a milestone task are refused), then the receipt. Already done or cancelled: 22023;
another user's key: 23505. pgTAP `311_work_mark_done`.

Not built: circular, visit, due-diligence, fund-rule, document and assignment sources (allowed values only), checklist editing,
comments and attachments, a district holiday calendar, email / SMS delivery and the digest, the state roll-up view (counts
only), `integ.event_outbox` events, assignment-based ladder targets beyond the project owner.

---

## 9. Data exchange

| Table | Purpose |
|---|---|
| `exchange.external_systems` | Registry of source systems (SERP/TCS MIS, HRMS…), owner, approved exchange mode |
| `exchange.templates` | Import templates per target entity, column dictionary, required columns |
| `exchange.import_batches` | Batch: file, uploader, template, district, counts, status (workflow `import_commit`) |
| `exchange.import_rows` | Staged rows: raw jsonb, mapped jsonb, validation errors, match result, action (insert/update/skip/conflict) |
| `exchange.matches` | Candidate matches against existing records (by official code, then fuzzy name + geography) |
| `exchange.reconciliations` | Post-commit summary and diff per batch |

**Never silently overwrite.** An update to a record that came from a different `source_system`, or that was changed manually after import, becomes a **conflict** that needs explicit review. Rollback is allowed only while no later batch or manual edit has touched the rows.

### 9.1 Data Exchange slice 1 (as migrated, 27-Nov-2026)

Migrations: `supabase/migrations/20261127100000_exchange_framework.sql` (tables, guards, value parsing, RLS, two external
systems) and `20261127100400_portal_exchange_rpc.sql` (the staff surface). Schema `exchange` is **not exposed** through
the API: staff use the security-invoker `portal.exchange_*` functions. `exchange.matches` and `exchange.reconciliations`
(table above) are folded into `exchange.import_rows` (`candidates`, `changes`, `committed_action`, `undo`) and the batch
`counts` in this slice.

**Generic by design.** The framework owns batches, staged rows and value checks against a template's column dictionary.
A target module registers templates with three functions of its own (`stage_function`, `commit_function`,
`rollback_function`, each `(batch_id uuid) returns jsonb`); the framework calls them through `exchange.dispatch` (the
function reference is a `regprocedure` from `exchange.templates`, which only the Super Admin can write; the batch id is a
bound parameter). CHC, IFC and other modules add templates without changing the framework.

| Table | Key columns | Rules |
|---|---|---|
| `exchange.external_systems` | `code` (PK), `name_en/te`, `exchange_mode` (`file_upload`·`api`·`manual`), `description_en/te`, `sort_order`, `record_status` | Platform configuration (members read, Super Admin writes). Seeded: `serp_mis_export` (a file supplied by SERP), `district_register` (a DRDA spreadsheet). Labels only: no connection to any system (CLAUDE.md principle 8) |
| `exchange.templates` | `code` (PK, `<module>.<entity>`), `module_key`, `target`, `name_en/te`, `description_en/te`, `columns` jsonb (dictionary: `key`, `type` text·code·date·integer·decimal·choice·geo_mandal·geo_village·parent_code, `label_en/te`, `required`, `max`, `max_value`, `choices`, `aliases`, `help_en/te`; checked by `exchange.valid_columns`), `params` jsonb, `read_permission`, `stage_function`, `commit_function`, `rollback_function` (regprocedure), `sort_order`, `record_status` | Platform configuration (members read, Super Admin writes); modules seed their templates in their migrations |
| `exchange.import_batches` | standard columns (district level, no geography) + `template_code`, `external_system`, `file_name`, `file_kind` (`xlsx`·`csv`), `file_sha256`, `file_bytes`, `sheet_name`, `headers` jsonb, `mapping` jsonb, `status` (`uploaded`·`validated`·`committed`·`rolled_back`·`discarded`), `row_count`, `counts` jsonb, `staged_at/by`, `committed_at/by`, `rolled_back_at/by`, `rollback_reason`, `discarded_at/by` | `exchange.tg_batch_guard`: starts `uploaded` with an active template and source; file, template, source and district fixed; uploaded → validated (→ uploaded) → committed → rolled_back, or discarded; committing and rolling back need `exchange.import.commit`, other steps `exchange.import.run`; a rollback needs a reason; stamps from the session only. RLS: read with `exchange.import.read`, `.run` or `.commit`; insert with `.run`; update with `.run` or `.commit` |
| `exchange.import_rows` | standard columns (`geo_unit_id` = the row's resolved place) + `batch_id`, `row_no`, `raw` (header → cell), `mapped` (column key → normalised value), `errors` `[{column, code}]`, `match_kind` (`none`·`official_code`·`name_geo`·`ambiguous`), `match_target_id`, `match_row_version`, `match_label`, `candidates`, `changes` `[{field, from, to, kind fill·replace·newer}]`, `action`, `decision` (`update`·`skip`·`insert`), `committed_action`, `target_id`, `target_row_version`, `undo` | `exchange.tg_row_inherit`: district from the batch; batch, row number and cells fixed; rows only added to an uploaded batch; API roles cannot change rows of a closed batch. No audit trigger (staging work data; every registry change is audited on the target table and every batch step on the batch, `tools/rls-lint` exception) |

**Value checks** (`exchange.apply_mapping`, invoker): mapping applied, values normalised by type (`exchange.parse_date`:
`YYYY-MM-DD` or day-first `DD/MM/YYYY`, `DD-MM-YYYY`, `DD.MM.YYYY`; `exchange.parse_int` / `parse_decimal` ignore spaces and
thousands separators; choices by code), generic errors `required`, `too_long`, `date`, `integer`, `range`, `decimal`,
`choice`. `exchange.norm_name` is the matching key of a name (case, spaces and punctuation ignored; Telugu letters kept),
mirrored in the portal for header suggestions.

**Staff functions** (schema `portal`, security invoker, `authenticated` only):

| Function | What it does |
|---|---|
| `exchange_overview(code)` | jsonb: what the caller may do district-wide (read, run, commit), limits from `core.settings` (`exchange.import.max_rows` 5000, `exchange.import.max_bytes` 5 MiB, `exchange.commit.self_max_rows` 200) and batches per status |
| `exchange_templates(code)` · `exchange_sources()` | Active templates with their dictionaries (`usable` = the caller holds the template's read permission district-wide) · active sources |
| `exchange_batches(code, id)` · `exchange_rows(code, batch, action, limit, offset)` | Batch history (latest 200) or one batch with who uploaded, validated, committed, rolled back · staged rows (filter by action or `undecided`) |
| `exchange_upload(code, template, source, file_name, kind, sha256, bytes, sheet, headers, rows)` | Starts a batch from the file the portal parsed on the server (headers: 1–100 distinct names; rows: text cells ≤ 1000 characters; limits from settings). Needs `exchange.import.run` |
| `exchange_map(code, batch, mapping)` | Stores the mapping (required columns mapped, each header once), runs `apply_mapping` and the template's stage function; batch `validated` with counts. Repeatable until commit |
| `exchange_decide(code, batch, row, decision)` | `update` (matched rows) · `skip` · `insert` (ambiguous rows) · `clear`; row null + skip = every undecided conflict |
| `exchange_commit(code, batch)` | Template commit function, batch `committed`, `import_commit` audit event |
| `exchange_rollback(code, batch, reason)` | Template rollback function (only while untouched), batch `rolled_back`, `import_rollback` audit event |
| `exchange_discard(code, batch)` | Uploaded or validated batch → `discarded`; nothing written |

**The portal side**: the file is parsed in a server action (size and kind first, an xlsx zip-bomb guard of 50 MiB
uncompressed, the first worksheet via `read-excel-file` 9.3.14 (MIT) or UTF-8 CSV, 5000 rows, 100 columns, 1000 characters
per cell; Zod), and downloads (template `.xlsx`/`.csv`, problems `.csv`) escape every cell against formula injection.

### 9.1.1 Import templates for CHC, IFC, project units, targets and figures (as migrated, 30-Nov-2026)

Migrations: `supabase/migrations/20261130400000_exchange_import_kit.sql` (shared kit), `20261130400100_chc_ifc_exchange.sql`
(CHC and IFC targets), `20261130400200_proj_exchange.sql` (project-spine targets). No new table and no new column: eight
`exchange.templates` rows, three sets of target functions per module, two framework functions replaced with the same
signatures, and the guards of `proj.targets` / `proj.aggregate_reports` replaced (same behaviour plus import rows).
Tests: pgTAP `280`–`286`. Decisions: OPEN_DECISIONS #280–#296, ADR-25 note of 30-Nov-2026.

**Framework extension: a fixed value in the mapping.** A value of `exchange.import_batches.mapping` is a file header
(`"Mandal"`) **or** `{"value": text}`: one value for every row (1–1000 characters), entered in the Map step ("Same value for
every row"). `exchange.apply_mapping` reads it like a cell (same type checks, errors on every row); `portal.exchange_map`
accepts it for required columns and still uses each header once. DRDA sheets state the programme, the as-of date and the
source in their title, so they import as they are. A header-only mapping behaves exactly as before.

**Template parameters (configuration, `exchange.templates.params`).** `write_permissions` — permission codes the committer
needs district-wide **besides** `exchange.import.commit` (checked by `exchange.require_write` at commit and rollback);
`delegation` — a capability that must be delegated to the committer in the district (`target.set`); `total_labels` — place
cells that mean the district row ("Total", "మొత్తం"…); `entity` / `layout` / `project_type` — which variant the module's
functions run. Column dictionaries may carry `example`: the value of the one clearly marked example row of the sample
file (synthetic; example places and codes are marked `EXAMPLE` and never found, so a row left in a file is never committed).

**Shared helpers (schema `exchange`, not executable by API roles unless pure):** `stage_batch` / `commit_batch` /
`rollback_batch` (prologues: permission, status, undecided conflicts, the second-person rule of
`exchange.commit.self_max_rows`, the template's write rights), `geo_match(district, level, within, text)` (LGD code, short
code or English/Telugu name, case-insensitive, optionally inside a mandal; a unit only when exactly one matches — never
guessed), `is_total`, `change` / `has_change`, `action_counts`, `write_allowed(batch, source, district, table)` (used by
the targets and figures guards: a signed-in user may insert a row stamped with a batch only while that batch — validated,
same district, same source, template targeting that table — is committed by a holder of `exchange.import.commit`), and
`session_suspend` / `session_resume` (spine events of an import are **system events**, OPEN_DECISIONS #108).

| Template (`code`) | Target | Columns (key; **required**) | Matching | Write rights at commit |
|---|---|---|---|---|
| `chc.centre` | `chc.centres` | **name_en**, name_te, **mandal**, village, managed_by_kind, managed_by_code (FPO / VO / MS official code, link role `chc_manager`), opened_on, committee_formed_on, committee_size, status, notes | name (en / te) inside the mandal (`chc.centres` has no code, #282) | `chc.centre.create`, `chc.centre.update` |
| `chc.equipment` | `chc.equipment` | **centre_name**, **mandal**, **equipment_type** (CHC vocabulary), **label**, make, model, specification, registration_no, purchase_value, purchased_on, condition, working (yes / no), not_working_reason, not_working_note | the centre by name inside the mandal; then registration number, else label within the centre | `chc.centre.update` |
| `ifc.cluster` | `ifc.clusters` | cluster_code, **name_en**, name_te, **mandal** (primary), phase (I / II / III, also 1 / 2 / 3), fpo_code (link role `ifc_fpo`), target_households, covered_households + covered_as_of + covered_source, notes | cluster code, then name inside the primary mandal; a new cluster needs a code and a phase | `ifc.cluster.create`, `ifc.cluster.update` |
| `ifc.cluster_area` | `ifc.cluster_areas` | cluster_code, or cluster_name (+ cluster_mandal); **mandal**; village (LGD name / code inside the mandal) | the cluster by code or name; an area already recorded (or the primary mandal itself) is unchanged; an unknown village is a row error | `ifc.cluster.update` |
| `proj.women_entrepreneur` | `proj.units` (+ `proj.links` `enterprise_shg`, `proj.events`) | project_code (empty = the district's only open project of the type), unit_code, shg_code or shg_name (+ village), **mandal**, village, **sector** (of the project type), activity_en / te, new_enterprise, investment_amount, credit_amount, credit_fund_line, start_date, stage, one `<stage>_on` date column per forward stage (built from the published project type) | unit code, else SHG + sector + activity in the project; an import never moves a unit back or out of an exception stage | `proj.unit.create`, `proj.unit.update` |
| `proj.target` | `proj.targets` | **programme**, **financial_year** (2026-27, 2026-2027, 2026/27), quarter, mandal (empty / Total = district), **target_value**, unit (`inr_lakh` converted to ₹ crore), **source_note**, source_note_te | the live target of the same programme, place and period | `proj.target.set` + delegated `target.set` |
| `proj.figure` | `proj.aggregate_reports` | **indicator**, programme, sector, mandal (empty / Total = district), value or target + achieved, unit, **as_of**, period_label, **source_note**, source_note_te | the district's own live figures of the same indicator, breakdown, place and date (SERP `reference` figures never conflict) | `proj.aggregate.create` |
| `proj.figure_pair` | `proj.aggregate_reports` | **mandal**, target_members, target_amount, achieved_members, achieved_amount (the DRDA sheet), members_indicator, amount_indicator, programme, unit (`inr_crore` / `inr_lakh`), **as_of**, period_label, **source_note** | per figure as `proj.figure`; one decision applies to the row's two figures | `proj.aggregate.create` |

**Stage, commit, rollback.** As for institutions (ADR-25): in-file duplicates are errors; filling an empty field (or a
later dated count, or a later stage) is an update; replacing a value, an ambiguous match or any change to a verified
record is a **conflict** needing a decision; a record changed after validation stops the commit (40001); rollback only
while untouched (55000: every written record still has the version the batch left and nothing new refers to what it
created). Writes run with the **committer's session**, so each register's own guards apply (trust ladder, institution and
project links) and the committer is the recorded author (they cannot verify it). Specifics:

- **Units:** the stage reached becomes one auto-accepted `status_change` event **per step**, dated at noon IST of its own
  date (a missing intermediate date takes the next later one; dates in order, not in the future), written as system
  events (`actor_type`/`source` `import`, no session user, `proj.tg_event_guard` still checks the order). Rollback
  soft-deletes an inserted unit with its SHG link and milestones (its events stay: events are never deleted) and records
  one move back (reason `other`) for steps added to an existing unit; any event recorded on the unit since refuses it.
- **Targets:** "use the file" replaces value and source note (a verified target goes back to reported); rollback
  soft-deletes inserted targets and restores replaced values.
- **Figures:** "use the file" corrects a matched **reported** figure in place and records a **new** reported figure next to
  a verified one (never changed); ambiguous matches take "new record". Rollback **withdraws** inserted figures
  (`record_status inactive`, reason "Import rolled back (file)") and corrects corrected ones back. ₹ lakh in the file
  becomes ₹ crore (÷ 100) and the source note keeps the lakh values.

---

## 10. Content and public data

| Table | Purpose |
|---|---|
| `content.pages` + `content.page_translations` | Static pages per district (about, contact…) with te/en bodies |
| `content.posts` | News, events, success stories (type), with workflow status |
| `content.media` | Images and documents in storage (public bucket only once published) |
| `content.galleries` | Albums |
| `content.documents` | Public reports and PDFs |
| `content.products` / `content.enquiries` | See §6 |
| `analytics.published_figures` | Immutable dated snapshots of public statistics: indicator, district, geo, period, value, source note, published_by, published_at |

Public RLS: anonymous users can `select` only rows with `status = 'published'` (content) and all rows of `published_figures`, always filtered to the hostname's district at query level.

### 10.1 Public site slice 1 (as migrated, 26-Nov-2026)

Migrations: `supabase/migrations/20261126200000_content_public_site.sql` (tables, triggers, RLS) and `20261126200100_public_site_rpc.sql` (the anon read surface). Decisions: ADR-24 (district resolution by host with a path fallback). Same rules as §3.2: RLS on every table, select/insert/update policies through `authz.*`, no delete policy or grant, housekeeping + audit + geo_path triggers, `COMMENT ON` everything.

**Schemas.** `content` and `analytics` are **not exposed** through the API (`supabase/config.toml [api].schemas`). The public site reaches them only through the security-invoker functions of the exposed schema `public_site`, executable by `anon` only. Staff screens (*Public Website Manager*) use `portal.*` functions as every other screen does (ADR-22; §10.2).

**Workflow columns (every `content.*` table):** `status` (`draft` · `in_review` · `approved` · `published` · `withdrawn`), `approved_by` / `approved_at`, `published_by` / `published_at`. A guard trigger (`content.tg_workflow_guard`) enforces: a user inserts only `draft` or `in_review`; moving to `approved` needs `content.page.approve`; moving to `published` needs `content.publish` **and** an `approved` row (OPEN_DECISIONS #15: PD approves, District Admin publishes); `withdrawn` needs `content.publish`; changing anything but the status needs `content.page.update`, and changing a `published` row needs `content.publish`. `trust_level` follows the status (`approved` → `approved`, `published` → `published`, otherwise `reported`). Approver and publisher come from the session (`auth.uid()`), never from the client. Body text is **plain text** (paragraphs separated by blank lines), rendered by React without `dangerouslySetInnerHTML`; a rich-text format comes with the Website Manager (OPEN_DECISIONS #50).

| Table | Key columns (besides the standard columns of §2 and the workflow columns) | Notes |
|---|---|---|
| `content.pages` | `kind` (`page` · `scheme` · `policy`), `slug` (URL-safe; unique per district + kind among live rows), `category`, `audiences` text[], `programme_code` (future link to `proj.programmes`, ADR-17), `sort_order` | District pages: About sections (`page`: `district-profile`, `drda-profile`), scheme pages (`scheme`) and overrides of the GIGW policy pages (`policy`: `accessibility`, `privacy`, `terms`, `hyperlink-policy`, `copyright`, `help`, `screen-reader-access`). Until a published row exists the site shows the platform template text with a "not yet approved" note, or a designed empty state |
| `content.page_translations` | `page_id` → `content.pages`, `locale` (`te` · `en`), `title`, `summary`, `body_text`; unique (`page_id`, `locale`) among live rows | `district_id`, `geo_unit_id` and the workflow state come from the page (trigger `content.tg_translation_inherit`); visible to `anon` only while its page is published. Editing a translation of a published page needs `content.publish` |
| `content.posts` | `kind` (`announcement` · `tender` · `news` · `event` · `story`), `title_en/te`, `summary_en/te`, `body_en/te`, `issued_on`, `last_date` (closing date; closed items move to the archive), `event_starts_at`, `event_ends_at`, `place_en/te`, `reference_no`, `document_id` → `content.documents`, `media_id` → `content.media`, `consent_recorded_at` | A `story` cannot be published without `consent_recorded_at` (written consent, PUBLIC_WEBSITE_SITEMAP §1 "Stories") |
| `content.documents` | `kind` (`report` · `notice` · `publication` · `order` · `form` · `other`), `title_en/te`, `description_en/te`, `issued_on`, `language` (`te` · `en` · `both`), `media_id` → `content.media` (the file) | Public reports and PDFs |
| `content.media` | `kind` (`image` · `pdf` · `video`), `usage` (`hero_slide` · `gallery` · `person_photo` · `document_file` · `post_image`), `storage_bucket`, `storage_path`, `mime_type`, `bytes`, `sha256`, `width`, `height`, `alt_en/te`, `caption_en/te`, `credit`, `rights_confirmed_at`, `sort_order` | Metadata only; files live in the `public-media` bucket once published (SECURITY_DESIGN §4). An image or video cannot be published without `rights_confirmed_at` (rights and consent of the people shown, DESIGN_DIRECTION §4.5) |
| `content.offices` | `kind` (`drda` · `mandal` · `other`), `name_en/te`, `address_en/te`, `phone`, `email`, `hours_en/te`, `services_en/te`, `sort_order`; `geo_unit_id` = the mandal for mandal offices | Office contact details only (never personal numbers). The Contact page lists every LGD mandal and shows its office once one is published |
| `content.people` | `kind` (`leader` · `team`), `designation_en/te`, `name_en/te` (null = designation only), `organisation_en/te`, `office_phone`, `photo_media_id` → `content.media`, `sort_order` | "Who's who" and "Our team". Officials appear by designation only until a name is approved (PUBLIC_WEBSITE_SITEMAP §1) |
| `analytics.published_figures` | `indicator_code` (e.g. `cbo.shg_count`, SCHEME_CATALOGUE §1), `value` numeric, `unit` (`count` · `percent` · `inr`), `as_of` date, `period_label`, `source_note_en/te`, `status` (`published` · `withdrawn`), `published_by/at`, `withdrawn_by/at`, `withdrawn_reason`; `trust_level` default `published` | **Immutable snapshots** (SECURITY_DESIGN §7 "Tampering"): after insert only `status` → `withdrawn` (with a reason) may change. Insert and withdraw need `analytics.figure.publish`; staff read needs `analytics.figure.read`. The public site shows the latest published value per indicator with its source and date; with no row it shows "—" and "DRDA to confirm" |

**Site switch (configuration).** `core.settings` key `public_site.enabled` (platform default `false`; district override `true` for the districts listed in `supabase/seed/data/districts.json` `public_site`, today the two pilots). Further keys: `public_site.helpline` (platform default `"1902"`, PUBLIC_WEBSITE_SITEMAP §1) and `public_site.grievance_url` (platform default `null` until the Super Admin sets the PGRS link). `geo.lgd.snapshot` records the LGD source and extraction time of the loaded geography (seeded from `data/lgd/andhra_pradesh/manifest.json`) so public pages can label LGD facts with their source and date.

**authz helpers** (security definer, `search_path = ''`, executable by `anon`): `authz.public_site_enabled(district_id)` (district `pilot`/`live`, not deleted, `public_site.enabled` true) · `authz.public_setting(key, district_id)` (only `public_site.*` keys and `geo.lgd.snapshot`) · `authz.public_geo_counts(district_id)` and `authz.public_mandals(district_id)` (LGD reference geography of a site-enabled district; `anon` keeps no access to schema `geo`).

**Anon policies.** Every `content.*` table and `analytics.published_figures` has a `*_public_select` policy `to anon`: `status = 'published' and deleted_at is null and authz.public_site_enabled(district_id)` (translations: their page is published). `anon` has usage on `content` and `analytics`, column-level `select` on the public columns only (no `*_by`, source or import columns) and no other privilege.

| Function (schema `public_site`, security invoker, `anon` only) | Returns |
|---|---|
| `sites()` | Districts whose public site is switched on: code, names, default locale, primary hostname |
| `resolve_host(hostname)` | The district code of an active hostname of a site-enabled district (no row = not mapped) |
| `site(code)` | jsonb: code, names, LGD code, default locale, primary hostname, helpline, grievance URL, LGD source + mandal/village counts, last updated. `null` = no such public site (404) |
| `mandals(code)` | LGD mandals with their published mandal office, if any |
| `offices(code)` · `people(code)` · `documents(code)` · `media(code, usage)` | Published rows of the district |
| `pages(code, kind)` · `page(code, kind, slug)` | Published pages with both translations |
| `posts(code, kind)` | Published posts (`kind` null = all) with `is_open` (closing date not passed) and the attached document |
| `figures(code)` | Latest published figure per indicator (district level) |

### 10.2 Website Manager slice 1: staff functions (as migrated, 26-Nov-2026)

Migrations: `supabase/migrations/20261126300000_content_workflow_v2.sql` (stricter workflow triggers) and `20261126300100_portal_website_rpc.sql` (the staff surface). **No new table and no new column**: the slice uses the §10.1 tables. Staff reach `content` and `analytics` only through these `portal.*` functions (ADR-22); every one is **security invoker**, so the §10.1 RLS policies and the workflow guard decide every row. Item types covered in this slice: `page` (with both translations), `post`, `office`, `person` (no photo) and published figures. `content.documents` and `content.media` wait for file uploads (next slice).

**Workflow triggers, version 2** (replace the §10.1 functions; same triggers):

| Function | Added rule |
|---|---|
| `content.tg_workflow_guard()` | An **approved** item cannot be changed while it stays approved (42501): an edit sends it back to draft or review first, so text can never change between the PD's approval and publication. When the status changes, the approval and publication stamps are first restored from the old row (a client can never write them), then the new stamp is set; moving back to `draft` or `in_review` clears `approved_by` / `approved_at` (the approval no longer applies) |
| `content.tg_translation_inherit()` | The text of an **approved** page cannot be changed or added to either (42501) |

**Helpers** (schema `content`, not exposed; executable by `authenticated`):

| Function | Purpose |
|---|---|
| `content.website_district(code)` | Security invoker. The district id for a code the caller can see (`core.districts` RLS), else 42501 |
| `content.clean(text)` | Trimmed text, empty → null |
| `content.status_after_edit(old_status, submit)` | Status a saved edit gets: `published` stays `published` (only `content.publish` may edit it in place); otherwise `in_review` when sent for review, else `draft` |
| `content.put_translation(page_id, locale, title, summary, body)` | Security invoker. Upserts one live `content.page_translations` row; an empty title soft-deletes it |
| `content.workflow_history(district_id, item_type, item_id)` | **Security definer** (reads `audit.events`, which has no user grants). Returns only the workflow events (created, edited, status changes, with the send-back or withdrawal note) of `page`/`post`/`office`/`person` rows the caller holds `content.page.read` for (`authz.can` over each row's district and geography). The actor's name is returned only when the caller may read that profile (`authz.can_read_profile`) or is the actor |

**Staff functions** (schema `portal`, security invoker, `authenticated` only):

| Function | What it does |
|---|---|
| `website_overview(code)` | jsonb: district (code, names, status), site switch, helpline and grievance URL (effective value and whether the district overrides it), counts per item type × kind × status (rows the caller can see), published/withdrawn figure counts and the published indicator codes, and `can`: what the caller may do **district-wide** (`authz.can` with no geography: create, update, approve, publish, figure read/publish, change the district's Telugu name, write the site settings). An area-scoped user (APM) gets `create_district = false` and works in their own mandals |
| `website_offices(code, id)` · `website_people(code, id)` · `website_posts(code, id)` · `website_pages(code, id)` | List (id null) or one item, drafts included, with the workflow columns, the last editor's name (when the caller may see it) and, for offices and posts, the mandal names. Pages include both translations |
| `website_save_office(code, id, row_version, kind, geo_unit_id, name_en, name_te, address_en, address_te, phone, email, hours_en, hours_te, services_en, services_te, sort_order, submit)` | Insert (id null) or update. A mandal office needs a current mandal of the district (security invoker: only mandals the caller reaches); a DRDA office has no geography. `submit` true = `in_review`, else `draft`; a published item stays published (§ `status_after_edit`). `row_version` mismatch = 40001 (someone else saved first) |
| `website_save_person(code, id, row_version, kind, designation_en, designation_te, name_en, name_te, organisation_en, organisation_te, office_phone, sort_order, submit)` | Same pattern; district level; no photo in this slice |
| `website_save_post(code, id, row_version, kind, geo_unit_id, title_en, title_te, summary_en, summary_te, body_en, body_te, issued_on, last_date, event_starts_at, event_ends_at, place_en, place_te, reference_no, consent_recorded_on, submit)` | Same pattern. Event fields kept only for `event`, closing date only for `announcement` and `tender`, consent only for `story`. A story cannot be **sent for review** without the date its written consent was recorded (not in the future); publishing still needs it (§10.1 constraint) |
| `website_save_page(code, id, row_version, kind, slug, category, sort_order, title_en, summary_en, body_en, title_te, summary_te, body_te, submit)` | Page row and both translations in one transaction; at least one title. `category` only for `scheme` pages. Plain text (OPEN_DECISIONS #50) |
| `website_transition(code, item_type, id, action, note)` | `submit` (draft → in_review, `content.page.update`) · `approve` (in_review → approved, `content.page.approve`) · `send_back` (in_review/approved → draft, `content.page.approve` or `content.publish`, **note required**) · `publish` (approved → published, `content.publish`) · `withdraw` (published → withdrawn, `content.publish`, **reason required**). Permission is checked first (42501), then the current status (22023); the guard trigger enforces it again. The note is written with `audit.log_event` (`content_sent_back` / `content_withdrawn`) |
| `website_queue(code)` | Every `in_review` and `approved` page, post, office and person the caller can see, with who created, last changed and approved it, and when |
| `website_history(code, item_type, id)` | Wrapper over `content.workflow_history` (item_type and id null = the latest 300 events of the district) |
| `website_figures(code)` | Published and withdrawn figures (needs `analytics.figure.read` or `.publish`) |
| `website_publish_figure(code, indicator_code, value, unit, as_of, period_label, source_note_en, source_note_te)` | Inserts an immutable district-level snapshot (`analytics.figure.publish`). Value ≥ 0, whole number for `count`, ≤ 100 for `percent`; as-of date not in the future; English source note required |
| `website_withdraw_figure(code, id, reason)` | published → withdrawn with a reason (`analytics.figure.publish`) |
| `website_save_site_name(code, name_te)` | Sets `core.districts.name_te` (LGD has no Telugu name). RLS: `core.district.update` (District Admin, State Admin). Must contain Telugu script; empty clears it |
| `website_save_setting(code, key, value)` | District override of `public_site.helpline` or `public_site.grievance_url` (https only); empty = back to the platform default (override soft-deleted). RLS on `core.settings`: Super Admin only until the settings registry delegates these keys (OPEN_DECISIONS #56) |

### 10.3 SHG product catalogue, slice 1 (as migrated, 30-Nov-2026)

Migrations: `supabase/migrations/20261130600000_content_products.sql` (table, rule triggers, RLS, grants, link role, the
`mkt.lots.product_id` foreign key), `20261130600100_portal_products_rpc.sql` (the staff surface) and
`20261130600200_public_site_products.sql` (the anon read surface). Same rules as §10.1: RLS with select/insert/update
policies through `authz.*`, no delete policy or grant, geo_path + housekeeping + audit triggers, `COMMENT ON` everything;
`content` stays **unexposed**. **No new permission code**: products use the `content.page.*` / `content.publish` codes and
the §10.2 workflow (draft → in review → approved by the PD → published by the District Admin → withdrawn), enforced by the
shared guard `content.tg_workflow_guard` (v2). Decisions: OPEN_DECISIONS #320–#339.

| Table | Key columns (besides the standard columns of §2 and the workflow columns of §10.1) | Notes |
|---|---|---|
| `content.products` | `slug` (URL-safe, ≤ 80, unique per district among live rows), `category` (a key of the configuration list below; checked by trigger when set or changed), `name_en` (required, ≤ 200) and `name_te` (≤ 200), `te_working_translation` (the Telugu text is a working translation pending native review), `description_en/te` (one line, ≤ 300), `unit_en/te` (≤ 60, e.g. "500 g pack"), `price_inr` (numeric(12,2) > 0; **null = "Price on request from the DRDA"**, never pre-filled; a price needs an English unit), `min_order_en/te` (≤ 120), `availability_en/te` (≤ 200), `producer_type` (`shg` · `fpo` · `vo`), `producer_institution_id` → `inst.institutions` (**internal**, optional), `producer_consent_recorded_at` (when the producer group's consent to the listing was recorded), `note_en/te` (≤ 200, only what staff enter, e.g. natural farming), `image_media_id` → `content.media` (optional; kind `image`, same district), `sort_order` | District-level listings (`geo_unit_id` null in this slice; the save function never sets a place). Check **`products_listing_ready`**: an item `in_review`, `approved` or `published` has a producer type and a recorded consent (PUBLIC_WEBSITE_SITEMAP §3 "producer consent recorded"). Check **`products_price_unit`**: a price has a unit. The public site shows the image only once its `content.media` row is published (rights and consent confirmed, §10.1); there is **no upload in this slice** (no Storage in the local stand-in; OPEN_DECISIONS #327) |

**Rule triggers** (BEFORE, in name order): `products_05_geo_path` (`geo.tg_set_geo_path`), `products_07_producer`
(`inst.tg_institution_ref('producer_institution_id', 'product_producer')`: a live, active or dormant institution of the
same district whose type has the link role `product_producer`, readable by the signed-in user; 23514 otherwise),
`products_08_rules` (`content.tg_product_rules`, security definer: the category is a key of the district's effective
`public_site.product_categories` list when it is set or changed; a linked producer's type equals `producer_type`; the image
is an `image` row of `content.media` of the same district; `te_working_translation` is false without a Telugu name),
`products_10_workflow` (`content.tg_workflow_guard`), `products_20_housekeeping`, then `products_90_audit` (AFTER).

**Configuration.**
- `core.settings` key **`public_site.product_categories`** (seeded platform default; a district override replaces the whole
  list): a jsonb array of `{key, name_en, name_te, icon, tone}` in display order. `key` matches `^[a-z][a-z0-9_]{0,39}$`;
  `icon` and `tone` name the public design kit's icon and card tone (unknown values fall back to the default look). The
  seeded list has 16 categories derived from the DRDA Vizianagaram product list of 26-11-2026 (pickles and pastes, flours and
  millet foods, spices and powders, moringa, oils, snacks, cashew and nuts, jaggery and preserves, honey and juices, bamboo,
  bags, home and décor, terracotta and coir, soaps and cleaning, eco-friendly disposables, textiles and garments; Telugu
  labels are working translations). It is a `public_site.*` key, so `authz.public_setting` returns it to the public site.
- `inst.institution_types.link_roles` gains **`product_producer`** for `shg`, `fpo` and `vo` (§4.5.1), so the portal's
  producer picker (`portal.inst_link_options`) offers exactly those types.
- `mkt.lots.product_id` gets its foreign key to `content.products` (OPEN_DECISIONS #145; added `not valid`, then
  validated; the column is null everywhere).

**Anon.** Policy `products_public_select`: `status = 'published' and deleted_at is null and authz.public_site_enabled(district_id)`.
Column-level `select` on the public columns only: **never** `producer_institution_id`, `producer_consent_recorded_at`,
`te_working_translation`, the `*_by` stamps or the source columns.

**Staff functions** (schema `portal`, security invoker, `authenticated` only; named `product_*` so the §10.2 set stays as it is):

| Function | What it does |
|---|---|
| `product_categories(code)` | The district's effective category list (key, names, icon, tone, seq) |
| `product_counts(code)` | Rows `(item_type 'product', kind 'product', status, n)` of the products the caller can see, merged into the Website Manager overview counts by the portal |
| `products(code, id)` | List (id null) or one product, drafts included: every column above, the linked producer's name, type and official code (when the caller can read it), the last editor's name, `source_system` and `source_record_id` |
| `product_save(code, id, row_version, slug, category, name_en, name_te, te_working, description_en, description_te, unit_en, unit_te, price_inr, min_order_en, min_order_te, availability_en, availability_te, producer_type, producer_institution_id, consent_recorded_on, note_en, note_te, sort_order, submit)` | Insert (id null) or update. An empty slug is made from the English name (`content.slugify`). A linked producer sets the producer type. The consent date is an IST date, not in the future. **Sending for review needs the producer type and the consent date** (22023, message names the producer); a price needs a unit. Status rules of §10.2 (`content.status_after_edit`); `row_version` mismatch = 40001; a duplicate slug = 23505 |
| `product_transition(code, id, action, note)` | The five §10.2 steps with the same permissions and status rules; `submit` and `publish` also need the producer type and the consent (22023). Notes go to `audit.log_event` (`content_sent_back` / `content_withdrawn`) |
| `product_queue(code)` | In-review and approved products, in the shape of `website_queue` rows (merged into the Approval queue by the portal) |
| `product_history(code, id)` | Workflow events of one product from the audit log through the security-definer helper `content.product_history(district_id, id)` (same rules as `content.workflow_history`) |

**Public functions** (schema `public_site`, security invoker, `anon` only):

| Function | Returns |
|---|---|
| `product_categories(code)` | The district's category list (key, names, icon, tone, seq) with the number of published products in each |
| `products(code)` | Published products of a site-enabled district: slug, category, names, description, unit, price, minimum order, availability, producer type, note, the published image (bucket, path, size, alt text), published / updated time. **No producer link, consent or staff column** |
| `product(code, slug)` | One published product (the product page); no row = not published (404) |

---

## 11. Audit

`audit.events` is append-only, partitioned by month, and has no update or delete grants.

| Column | Notes |
|---|---|
| `at`, `actor_user_id`, `actor_role_keys`, `district_id` | who and where |
| `action` | `insert / update / delete / login / export / import_commit / role_grant / publish / privileged_*` |
| `entity_type`, `entity_id` | what |
| `before`, `after` | jsonb diff (sensitive fields redacted) |
| `request_id`, `ip_hash`, `user_agent` | traceability |

Row changes are written by a generic trigger attached to every business table. App-level events (export, login, publish) are written by server actions through `audit.log_event()`.
### 11.1 Audit explorer read surface (as migrated, 1-Dec-2026, `20261201300000_audit_explorer.sql`)

`audit.events` itself is unchanged and keeps **no grant to `anon` or `authenticated`**. Staff read it only through
security-definer helpers in schema `audit` (not exposed) wrapped by security-invoker `portal.audit_*` functions.

- **Who sees what** (`audit.reader_mode(district, all)`; permission `audit.event.read`, ROLE_PERMISSION_MATRIX "Audit log"):
  `platform` = Super Admin (every district and the platform events whose `district_id` is null); `state` = a state-wide
  holder (scope row without a district, e.g. State Admin) may ask for every district at once, never platform events;
  `district` = holder over the whole district (District Admin, PD): that district's events only; `geography` = holder over
  part of a district: only events whose row carried a `geo_path` (`after`, else `before`) inside the scope, events without
  one hidden; no holder = 42501. The same rule as `authz.can()`, applied in SQL; pgTAP `340`.
- **Masking** on the way out (`audit.mask(config, entity_type, jsonb)`, pure): values of the columns listed in
  `core.settings audit.masked_fields` become `"[masked]"`; keys `*` (every type), `schema.*`, `schema.table`; nulls stay
  null; the stored event is not rewritten. Seeded with tokens, password hashes, coordinates, staff e-mail / phone (`iam.*`),
  buyer and enquiry contacts (`mkt.buyers`, `mkt.enquiries`) and hirer names (`chc.bookings`), on top of the trigger's own
  redaction. `ip_hash` and `user_agent` are never returned. Platform-wide setting (Super Admin). pgTAP `341`.
- **Functions.** `audit.explore(district, all, from_at, to_at, entity, action, actor, record, event_id, before_at,
  before_id, limit)` (security definer; filters: time range, module = schema or record type = schema.table, action, actor
  user, record id, one event; keyset on `(at, id)` newest first; actor names only when `authz.can_read_profile`);
  `audit.ist_range(from_date, to_date)` (IST calendar days, at most 400); `audit.export_events(...)` (volatile: at most
  `core.settings audit.export.max_rows` rows, default 5000, and an app event `export` on `audit.events` with the filters,
  row count and whether it was capped). Portal: `audit_scope(district)`, `audit_events(district, all, from, to, entity,
  action, actor, record, before_at, before_id, limit ≤ 200)`, `audit_event(district, all, id)`, `audit_export(...)`,
  `audit_entity_types()` (tables carrying the audit trigger, from the catalogue).
- **Settings** (`config.setting_definitions`): `audit.masked_fields` (json, platform-wide), `audit.export.max_rows`
  (integer 100-50000, platform-wide).
- **Retention (GOVERNMENT_COMPLIANCE, CERT-In ≥ 180 days):** nothing in this slice deletes audit rows; the recycle bin's
  purge never touches `audit.events` (the delete row event keeps the full purged row). Dropping old monthly partitions
  stays a separate, approved job (OPEN_DECISIONS #386).

### 11.2 Recycle bin (as migrated, 1-Dec-2026, `20261201300100_core_recycle_bin.sql`, `20261201300200_recycle_schedule.sql`)

**Design choice: a registry plus functions, not the `core.recycle_bin` copy table sketched in §13** (OPEN_DECISIONS #387).
The soft-deleted row itself (`deleted_at` set) is the bin entry: one source of truth, the owning table's RLS decides who
sees it, its guards run on restore, and rows soft-deleted before this release (import rollbacks, removed lots) appear
without a backfill. A copy table would need a trigger on every module table, a backfill, and its own RLS that could drift
from the table's. The restore metadata the §13 sketch wanted comes from the row (`deleted_at`, `updated_by` of the deleting
update) and the audit log (reason, actor); the purge date is computed (`deleted_at + recycle_bin.retention_days`).

`config.recycle_bin_tables` (platform configuration; members read, Super Admin writes; audited; RLS select / insert /
update; no delete):

| Column | Meaning |
|---|---|
| `table_name` (PK) | `schema.table` of a district table with `id` (uuid), `district_id`, `geo_path`, `deleted_at`; checked against the catalogue by `config.tg_recycle_bin_table_check` (23514) |
| `module_key`, `name_en`, `name_te` | Owning module; what one row is ("Product") |
| `restore_permission` | Permission the restorer needs **over the row** (district + geography), besides `core.recycle.restore` |
| `title_column`, `title_te_column`, `detail_columns` | What the card shows (≤ 6 detail columns; never sensitive columns) |
| `purge_order` | Retention purge order (children first) |
| `enabled` | False = not listed and not purged |
| standard platform columns | `sort_order`, `record_status`, `source_system`, `source_record_id`, `created_*`, `updated_*`, `row_version`, `deleted_at` |

Registered: `content.products` (`content.page.update`), `mkt.lots` (`mkt.lot.update`), `chc.bookings` and `chc.equipment`
(`chc.centre.update`), `ifc.achievements` (`ifc.cluster.update`): the tables whose portal already soft-deletes (or does
from this release: Website Manager product **Delete**, `portal.product_delete`, draft or withdrawn only, reason required,
app event `content_deleted`).

- **List**: `portal.recycle_items(district, table, before_at, before_id, limit ≤ 100)` / `recycle_counts(district)`
  (security invoker; one `UNION ALL` built by `core.recycle_union_sql` from the registry with `%I` / `%L`; each table's
  select policy decides; `can_restore` per row). Gate: `core.recycle.restore` in the district (42501).
- **Restore**: `portal.recycle_restore(district, table, id, reason)` (security invoker): `core.recycle.restore` + the
  delegated capability `recycle_bin.restore` (`authz.delegated`), the registry's restore permission over the row, the row
  deleted, not removed by an import rollback (`core.recycle_rolled_back_import`: its `import_batch_id` batch is
  `rolled_back`; import it again instead), no linked row (single-column FK, not the `*_by` / `import_batch_id` stamps) soft-deleted
  (`core.recycle_deleted_parent`), then an ordinary `UPDATE … set deleted_at = null` (record_status `deleted` → `active`):
  the table's update policy and its workflow / trust guards decide (an approved product stays locked; a published product
  needs `content.publish`; a published lot must be withdrawn first; a checked lot and a verified CHC / IFC entry come back
  unchecked / reported); a live duplicate code = 23505. App event `recycle_restored` with the reason. pgTAP `342`, `343`.
- **Purge**: `core.recycle_purge(district, table, id, confirm)` / `portal.recycle_purge(...)`: Super Admin only, typed
  confirmation (first 8 characters of the id), refused with 23503 while **any** row of any table refers to the record
  through a single-column foreign key, whatever its ON DELETE rule (never a silent cascade); app event `recycle_purged`.
  `core.recycle_purge_due(p_now)` (job): every enabled table in `purge_order`, rows with `deleted_at < p_now -
  recycle_bin.retention_days` (district value, else platform; default 30, 7-365); referred-to rows kept and counted;
  repeated passes (≤ 5) so a parent goes once its children went; one `recycle_purge_run` event; idempotent for a fixed
  `p_now`; runs with no signed-in user (pg_cron) or as the Super Admin. Scheduled by `20261201300200` like
  `work_schedule`: pg_cron `recycle-bin-purge` daily 21:00 UTC (02:30 IST), skipped where pg_cron is absent (PGlite).
  pgTAP `344`.
- **Permissions and delegation** (seeds): `core.recycle.restore` (State Admin, District Admin); delegable capability
  `recycle_bin.restore` (allow: State Admin all districts, District Admin own district). Setting
  `recycle_bin.retention_days` (integer, platform-wide).


---

## 12. Migration rules

1. One migration per change, named `<timestamp>_<module>_<change>.sql`. Never edit a merged migration.
2. Each migration that adds a district table also adds: RLS enable, select/insert/update policies through `authz.*` (no delete policy: deletes are soft, SECURITY_DESIGN §2.3; this replaces the earlier "four policies"), the audit trigger, the geo_path trigger and pgTAP tests. `tools/rls-lint` enforces this.
3. Destructive changes (drop or rename columns, type narrowing) use expand → migrate → contract across releases and **need approval**.
4. Seed data (roles, permissions, scheme catalogue, periods) is idempotent (`on conflict do update`).
5. Generated TypeScript types (`supabase gen types`) are committed to `packages/db`, and CI fails if they drift.

---

## 13. Table inventory (initial)

`core`: districts · district_domains · modules · district_modules · settings · reporting_periods · feature_flags
`geo`: geo_units (all 28 districts, mandals, clusters, villages, habitations; LGD codes) · unit_lineage · lgd_sync_batches · place_requests (manual additions and corrections) · boundaries (Phase 7)
`iam`: profiles · staff_profiles · staff_assignments · roles · permissions · role_permissions · user_assignments · invitations (migrated, §3.3)
`authz`: user_scopes (derived) + functions
`inst`: institution_types · institutions · institution_links · registrations · shg_details · fpo_details (migrated, §4.5) · persons · memberships · office_bearers · document_types · documents · bank_accounts · meetings · crps
`prog`: superseded (ADR-17). scheme_categories → `config.categories` · schemes → `proj.programmes` · scheme_stages → project-type stages · scheme_district_settings → `proj.programme_districts` · targets → `proj.targets` · participations → `proj.units` · participation_events → `proj.events` · aggregate_reports → `proj.aggregate_reports`
`credit`: fund_sources · mcps · linkages · recovery_snapshots
`liv`: livelihood_activities · enterprises · enterprise_assets
`agri`: farmers · farms · crop_cycles
`fpo` (FPO operations): tables defined with the `fpo` module (FPO records themselves live in `inst`)
`proj`: programmes · programme_districts · targets · aggregate_reports · project_types · projects · legs · units · events · milestones · funding_sources · assignments · links · documents · due_diligence_runs
`docs`: circulars · circular_actions
`part`: partners · partner_users · performance_snapshots
`chc`: centres · equipment · rate_cards · bookings · maintenance (migrated, §14.4.1) · slots · cashbook
`ifc`: clusters · cluster_areas · plan_lines · achievements · lscs · lsc_services (migrated, §14.5.1) · households
`mkt`: commodities · lots · lot_producers · buyers · enquiries · lot_matches (migrated, §14.6.1) · supply_estimates · stock_positions · leads · lead_events · export_readiness · price_observations
`support`: tickets · messages
`field`: visits · reports · report_links · evidence · sync_log
`work`: task_templates · tasks · task_watchers · reminder_rules · task_reminders · task_escalations · task_events (migrated, §8.1.1)
`config`: recycle_bin_tables (migrated, §11.2) · form_definitions · form_versions · workflow_definitions · dashboards · dashboard_widgets · dashboard_widget_kinds · dashboard_layouts · dashboard_layout_versions · dashboard_layout_widgets (migrated, §14.1.5) · menus · indicators · designations (migrated, §7.3) · setting_definitions (migrated, §7.1) · delegable_capabilities (migrated, §7.2) · categories · notification_templates · categories · notification_templates
`data`: form_submissions
`wf`: instances · events
`exchange`: external_systems · templates · import_batches · import_rows (migrated, §9.1) · matches · reconciliations
`content`: pages · page_translations · posts · media · documents · offices · people (migrated, §10.1) · products (migrated, §10.3) · galleries · enquiries
`analytics`: published_figures (migrated, §10.1) · indicator_values · (materialised rollup views)
`public_site` (functions only, exposed to `anon`): §10.1
`audit`: events
`notify`: notifications · deliveries · preferences
`core` (additions): delegation_policies · consents · recycle_bin (not created: registry `config.recycle_bin_tables` + functions instead, §11.2)
`integ`: api_clients · api_keys · event_types · event_outbox · webhook_subscriptions · webhook_deliveries · inbound_hooks · automations · automation_runs · connectors · connector_operations · mcp_servers · data_consumers · shared_datasets
`ai`: agents · agent_versions · tool_catalogue · knowledge_sources · runs · run_steps · budgets
`kb`: articles · article_translations · categories · learning_paths · feedback
`content` (additions): site_widgets · layouts
`config` (additions): themes (token sets, versioned, scope platform/district, lock flags) · translations (Telugu/English overrides of i18n catalogue strings by key, platform or district scope, reviewed before use)
`iam` (additions): user_preferences (mode, accent, density, font size, language, sidebar state, pinned items)

Details for `integ` and `ai`: [PLATFORM_CONTROL_INTEGRATIONS_AI §4](PLATFORM_CONTROL_INTEGRATIONS_AI.md).

---

## 14. Projects, partners and operations schemas

The single source for tables first sketched in DISTRICT_PROJECTS_AND_SERVICES §3 and CORE_FOUNDATION. It was reconciled on 25-Nov-2026 under ADR-17 (one spine) and ADR-18 (one task model, one CHC schema, one IFC schema). All district-owned tables carry the standard columns (§2), RLS with the select/insert/update policies (no delete policy), the audit and geo_path triggers, `COMMENT ON` and pgTAP tests.

### 14.1 Project spine (`proj`): ADR-17

| Table | Purpose |
|---|---|
| `proj.programmes` | Scheme, mission or fund line, usually state-level (e.g. Innovation Fund C1.2, PAVK rollout, CHC Phase-II). Classified under a `config.categories` node (state master, Super Admin only; CORE_FOUNDATION §12) |
| `proj.programme_districts` | Which programmes a district runs, with local labels and settings. Enabling is a delegated capability (§7.2) |
| `proj.targets` | Targets per programme × geography × period (district, mandal…), set by the state or the district as delegated. Achievement is counted from units and accepted events, never typed |
| `proj.aggregate_reports` | Count-level figures where unit records don't exist yet, e.g. "Mini Dairy Units, Manyam, identified 210, achieved 68" imported from SERP, each with source and trust level. A programme can move from aggregates to unit records later |
| `proj.project_types` | Versioned templates: legs, milestones with SLA offsets, canonical-status mapping, required documents and the milestone each gates, fields, budget heads with ceilings, tranche rules, visit checklists. Scope state/district; projects pin a version |
| `proj.projects` | One district's execution: programme, type + version, owner, `district_id`, `geo_path` |
| `proj.legs` | Every project has ≥ 1 leg (`seq`, name, category node, `is_lead`, status). Handover is an event (CORE_FOUNDATION §13) |
| `proj.units` | The thing that gets grounded and counted: site, facility, asset (e.g. each tractor) or beneficiary household. `unit_kind` incl. `group_unit` and `individual_enterprise` (the only place a member is named; CORE_FOUNDATION §14.5). Counts always come from units |
| `proj.events` | Append-only tracking history (CORE_FOUNDATION §4): status changes, progress updates, visits, **fund events** (release · transfer · expenditure · refund · UC), documents, issues, handovers. `review_state` (`auto_accepted` · `pending` · `accepted` · `returned`), `client_uuid` for offline idempotency |
| `proj.milestones` | Planned vs actual per project / leg / unit, from the type's SLA offsets. Actual = the accepted event that reached it. Delay reason required when it slips |
| `proj.funding_sources` | Co-funding per project: fund line + amount (e.g. C1.2 ₹5,00,000 + APSGDCFL ₹1,50,000). Released / spent / balance are derived from fund events, never typed |
| `proj.assignments` | **The one assignment table** (owner · updater · reviewer · watcher), time-bound. The subject is a project, leg or unit, or (for partners and CRPs) an IFC cluster, institution or CHC. Assignees are users or partner organisations |
| `proj.links` | The one typed link table: geography, institutions (beneficiary · implementing body · fund recipient), SHG groups with members covered, IFC cluster / LSC, partner, source document, external system reference, fund line, scheme indicator |
| `proj.documents` | Project, leg, unit, fund-event and visit documents: versioned, SHA-256, visibility (internal · partner-visible · public-eligible), verification state. Institution documents are referenced from `inst.documents`, not copied |
| `proj.due_diligence_runs` | Each eligibility check of the linked FPO or institution: rule version, findings |

**Replaced:** earlier sketches named `proj.stage_events`, `proj.fund_events` and `proj.operating_reports`; these are all `proj.events` rows (`status_change`, `fund_event`, `progress_update` with a `data.form_submissions` payload). The earlier `proj.assets` is now `proj.units`: grounded ≠ working is tracked by events on the unit. The `prog` scheme/participation tables in §5 are the conceptual origin, implemented as programmes and units.

### 14.1.1 PD dashboard slice 1: indicator registry, programmes, aggregate reports, dashboards (as migrated, 27-Nov-2026)

Migrations: `supabase/migrations/20261127300000_proj_config_aggregate_reports.sql` (tables, triggers, RLS) and `20261127300100_portal_dashboard_rpc.sql` (the staff surface). Roadmap row 7a. Same rules as §3.2: RLS on every table, select/insert/update policies through `authz.*`, no delete policy or grant, housekeeping + audit triggers (+ geo_path trigger on the district table), `COMMENT ON` everything. **Schemas `config` and `proj` are not exposed through the API** in this slice (`supabase/config.toml [api].schemas` unchanged): the portal reaches them only through the security-invoker `portal.dashboard_*` / `portal.aggregate_*` functions (ADR-22), as with `content`. Only the tables below are created; the rest of §7 (`config.forms`, …) and §14.1 (`proj.programme_districts`, `proj.targets`, `proj.project_types`, `proj.units`, `proj.events`, …) stay proposed.

| Table | Key columns (besides `record_status`, `source_system`, `source_record_id`, `created_at/by`, `updated_at/by`, `row_version`, `deleted_at`) | Notes |
|---|---|---|
| `config.indicators` | `code` (PK, dotted, e.g. `cbo.shg_count`), `category_code` (`cbo` · `entrepreneurs` · `livelihoods` · `strategic_targets` · `credit` · `fnhw`), `name_en`, `name_te`, `definition_en`, `definition_te`, `definition_note_en` (where SERP sources define or show it differently, REFERENCE_DATA_SERP §10, OPEN_DECISIONS #14), `unit` (`count` · `percent` · `inr_crore`), `shape` (`value` = one number · `pair` = target/identified and achieved/grounded), `target_label_en/te`, `achieved_label_en/te` (pair only), `direction` (`up` · `down` · `none`), `dimension` (`none` · `programme` · `sector`: which breakdown its figures carry), `method` (`aggregate` = from `proj.aggregate_reports` · `register` = counted from a register, OPEN_DECISIONS #82), `sort_order` | Platform table (no district). The indicator registry of §7 (`INDICATORS`), seeded from REFERENCE_DATA_SERP §1–8 and SCHEME_CATALOGUE §1–7 (`supabase/seed/data/indicators.json`, insert-if-missing). Readable by members; written only by the Super Admin until the Indicator registry screen exists (Phase 6) |
| `proj.programmes` | `id`, `code` (unique, dotted, e.g. `farm.mini_dairy_units`, `fund.bank_linkage`), `category_code` (`strategic_target.farm` · `strategic_target.nonfarm` · `credit.fund_source`), `name_en` (as displayed by SERP), `name_te` (null until supplied), `full_name_en` (expansion when known), `name_confirmed` (false = truncated or TBC label, OPEN_DECISIONS #16), `name_note_en`, `sort_order` | Platform table: the 34 farm and 17 non-farm strategic targets and the 13 credit fund lines as **data** (ADR-17, CLAUDE.md principle 5), seeded from SCHEME_CATALOGUE §4–6 (`programmes.json`). `category_code` becomes an FK to `config.categories` when that table exists. Members read; Super Admin writes |
| `proj.aggregate_reports` | standard columns of §2, **except that `district_id` is nullable: null = a state-wide figure** (the SERP state view). Plus `indicator_code` → `config.indicators`, `programme_id` → `proj.programmes` (indicator dimension `programme`), `sector_code` (dimension `sector`, SCHEME_CATALOGUE §3 codes), `value` (shape `value`) or `target_value` + `achieved_value` (shape `pair`), `unit` (copied from the indicator), `as_of` (date the value describes), `period_label`, `captured_on` (date captured from the source), `source_note_en/te` (required), `quality_flag` (`sources_disagree` · `needs_reconciliation`), `quality_note_en`, `verified_by`, `verified_at` | Count-level figures (§5, §14.1). **Reference load:** REFERENCE_DATA_SERP §1–8 for the State and Parvathipuram Manyam columns only (never "Dist-X", OPEN_DECISIONS #17), `trust_level = reference`, `source_system` `serp_pd_dashboard` or `serp_public_site`, `captured_on = 2026-11-24`, stable `source_record_id` (`<capture>:<state or LGD code>:<indicator>:<programme>:<sector>`), from `supabase/seed/data/reference_serp.json`. Where SERP sources disagree both rows are kept, flagged `sources_disagree`. Guard trigger `proj.tg_aggregate_guard`: values match the indicator's shape, dimension and unit (≥ 0, whole counts, % ≤ 100); a signed-in user inserts only `reported` rows with `source_system = 'portal'`; **reference rows are read-only**; after insert the only change is `reported → verified` (needs `proj.aggregate.verify`, and the verifier must not be the creator; `verified_by/at` from the session). A correction is a new row |
| `config.dashboards` | `id`, `key` (unique), `template` (`district_overview` · `targets_page`), `name_en`, `name_te`, `description_en`, `view_permission` → `iam.permissions`, `placement` (`home` · `page`), `priority` | Platform table: the role default dashboards (ROLE_PERMISSION_MATRIX §5). The district home shows the first active `home` dashboard (lowest `priority`) whose `view_permission` the user holds district-wide (`authz.can`), never a role-name check; none = the honest empty state. A `page` row is a section page drawn from configuration by its template (the full strategic-targets board), never a home. District overrides and personal layouts come with *Customise* (`dashboard.role_default.manage`, DESIGN_DIRECTION §5.2.1) |
| `config.dashboard_widgets` | `id`, `dashboard_id` → `config.dashboards`, `seq` (unique per dashboard), `kind` (`kpi` · `livelihood_sectors` · `entrepreneur_split` · `targets_board` · `credit_linkages` · `fnhw`), `indicator_code`, `of_indicator_code` (denominator of a progress bar), `sub_indicator_codes` text[], `programme_code` → `proj.programmes`, `settings` jsonb (e.g. `{"programme_categories": […], "limit": 8}`) | Which indicators each tile and table shows is **configuration** (no indicator, programme or district literal in app code). The portal draws a widget by its `kind` |

**Function (schema `proj`, security invoker):** `proj.register_indicator_values(district_id)` returns `(indicator_code, programme_code, sector_code, value, as_of, source_note_en)` counted from registers. Slice 1 returned no rows; the Wave 1 links migration `20261127400000_inst_register_links.sql` replaced it (OPEN_DECISIONS #82, #94):

- **Counts**: per indicator named by `inst.institution_types.count_indicator_code` (zs, ms, clf, vo, shg → `cbo.*_count`), the number of **active** (`status`), live (`record_status = active`, not deleted) institutions of that type in the district, `as_of` = today (IST). Zero is a value.
- **Members**: per indicator named by `members_indicator_code` (shg → `cbo.member_count`), the sum of `inst.shg_details.members_count` of the active live SHGs that have a count, `as_of` = the latest `members_as_of`; the source note says how many of the active SHGs have a count. No row when none has one.
- Only indicators that exist in `config.indicators` with `method = 'register'` are returned (the six `cbo.*` count indicators, set in `indicators.json`; the seed is insert-if-missing, OPEN_DECISIONS #93). `source_note_en` starts "Counted from the Institution Registry".
- **Switch**: rows only when `core.setting('dashboard.register_counts.enabled', district)` is `true` (platform default `false`, §7.1): the registers start empty and must not replace SERP reference figures with low counts until a district's register is complete.
- **District-wide only**: rows only when the caller holds `inst.institution.read` district-wide (`authz.can(p, district, null)` is true only for a scope without a path, or full control). Institution reads use `can_reach`, so a mandal-scoped reader would otherwise count their mandal (plus the federations above it) and see it labelled as the district figure.
- Security invoker: the registers' RLS applies as well. On the tile the value shows *Reported · Register · date* and has no source row (`report_id` null); the reference figure stays among the alternatives.

**Which figure a tile shows** (`portal.dashboard_values`): per scope (district / state) × indicator × programme × sector, a register value first (indicators with `method = 'register'`), else the aggregate row with the highest rank: trust `verified`/`approved`/`published` first, then the latest `as_of`, then the higher trust level, then `source_system`, then the newest row. The other live rows for the same key are returned as `alternatives` (so "sources disagree" is shown, never hidden).

| Function (schema `portal`, security invoker, `authenticated` only) | What it does |
|---|---|
| `dashboard_home(code)` | jsonb: district, the chosen dashboard (`config.dashboards` by permission and priority) with its widgets, or `null`; `can` (district-wide `proj.aggregate.read/create/verify`) |
| `dashboard_values(code)` | The resolved figure per key for the district and for the state (rows the caller may read: RLS), with trust level, source, dates, quality flag, the source row id (drill-through) and the alternatives |
| `dashboard_page(code, template)` | A configured section page (`placement = page`) with that template if the caller holds its view permission; `null` otherwise |
| `dashboard_indicators()` · `dashboard_programmes()` | The indicator registry and the programme registry (live rows) |
| `aggregate_reports(code, scope, id)` | Figures of the district (`scope` `district`), the state (`state`) or both (`all`), or one row (`id`), with creator and verifier names when the caller may see them and `created_by_me` |
| `aggregate_create(code, indicator_code, programme_code, sector_code, value, target_value, achieved_value, as_of, period_label, source_note_en, source_note_te)` | Inserts a district-level **reported** figure (`proj.aggregate.create`), source required, as-of date not in the future; nothing pre-filled by the portal |
| `aggregate_verify(code, id, row_version)` | `reported → verified` (`proj.aggregate.verify`; not your own figure; row version must match, else 40001) |

RLS: `proj.aggregate_reports` select = `proj.aggregate.read` over the row's district and geography, and for state rows (`district_id` null) `authz.can_anywhere('proj.aggregate.read')` (state reference figures are context for every district); insert = `proj.aggregate.create` (state rows: only state-level holders, because `authz.can(p, null, null)` matches state scopes only); update = `proj.aggregate.verify`. Platform tables: select = `authz.is_member()`, insert/update = `authz.has_full_control()`.

**Editable figures (as migrated, 29-Nov-2026; `20261129100000_proj_aggregate_corrections.sql`; OPEN_DECISIONS #160–#165).** Additive:

- `proj.aggregate_reports` gains `corrected_at`, `corrected_by` (last in-place correction, from the session), `withdrawn_at`, `withdrawn_by`, `withdrawn_reason` (3–500 characters; a withdrawn row has `record_status = 'inactive'` and is never shown, but stays in the history and the audit log).
- `proj.aggregate_check_values(indicator, programme_id, sector, value, target, achieved)` (security invoker): the shape / dimension / unit checks, used by the guard on insert and on correction.
- Guard `proj.tg_aggregate_guard` (replaced): reference and withdrawn rows read-only; indicator, place, breakdown, unit, capture date, source system and quality flag never change; **one step per update**: correct a *reported* row (`value`, `target_value`, `achieved_value`, `as_of` not in the future, `period_label`, `source_note_en/te`; needs `proj.aggregate.create`), withdraw (reason required; reported: `create` or `verify`, verified: `verify`), or verify (reported → verified; `verify`; not the creator and **not the last corrector**).
- RLS: an extra permissive UPDATE policy `aggregate_reports_update_correct` = `proj.aggregate.create` on the district's active **reported** rows (the verify policy stays).
- **Which figure a tile shows** (`portal.dashboard_values`, replaced with the same signature; also `proj.programme_achievement`): a register value first, else the **latest `as_of`**; on the same date a district entry (`source_system = 'portal'`, newest first) before a SERP capture; then trust, source, newest. Supersedes the "verified-or-better first" rule above and in §14.1.3.
- `portal.aggregate_reports` (same signature) leaves withdrawn rows out of the lists (still returned by id).
- New staff functions (security invoker): `aggregate_history(code, id)` (every row of the figure's key, withdrawn included, newest first, with who recorded / corrected / verified / withdrew and the reason), `aggregate_correct(code, id, row_version, value, target_value, achieved_value, as_of, period_label, source_note_en, source_note_te)` (row version must match, else 40001) and `aggregate_withdraw(code, id, row_version, reason)`.
- Seed: the District Admin template holds `dashboard.district.view` (OPEN_DECISIONS #161).

### 14.1.2 Project spine slice 1 and the women-entrepreneur pipeline (as migrated, 28-Nov-2026)

Migrations: `supabase/migrations/20261128100000_proj_spine.sql` (configuration, tables, triggers, RLS, the unit-based
achievement function), `20261128100100_proj_templates.sql` (the two seeded project-type templates, configuration) and
`20261128100200_portal_projects_rpc.sql` (the staff surface). Roadmap row "Project spine slice 1". Same rules as §14.4.1:
standard columns (§2), RLS with select/insert/update policies through `authz.*` (no delete policy or grant), geo_path +
guard + housekeeping + audit triggers, `COMMENT ON` everything. The schema `proj` stays **unexposed**: staff reach it
only through the security-invoker `portal.proj_*` functions (ADR-22). `proj.programmes` and `proj.aggregate_reports`
(§14.1.1) are not changed.

**Built:** `proj.canonical_statuses`, `proj.delay_reasons`, `proj.project_types`, `proj.projects`, `proj.legs`,
`proj.units`, `proj.events`, `proj.milestones`, `proj.assignments`, `proj.links`. **Not yet** (next slice):
`proj.documents` (the template lists required documents and the stage each gates, but nothing is uploaded or gated yet),
`proj.funding_sources`, `proj.due_diligence_runs`, fund events and visits (`proj.programme_districts` and `proj.targets` came with the scheme catalogue slice, §14.1.3; `proj.programme_unit_counts` counts scheme achievement from these units since `20261128400000_proj_wave2_links.sql`)
(the event `kind` check already allows `fund_event`, `visit` and `document`; the portal refuses them for now).

**Women entrepreneurs are data, not a module** (ADR-17, CLAUDE.md principle 5): a state project-type template whose
units are `individual_enterprise` units moving through SERP's stages (SCHEME_CATALOGUE §2, pipeline EP: *Identified*
= CC identified and MCP generated · *Credit sanctioned* = loan sanctioned and disbursed · *Grounded* = asset grounded and
asset details uploaded; the definitions are SERP's dashboard footnotes). The `/entrepreneurs` screens show every
published type whose `unit.kinds` contains `individual_enterprise`; no type code in app code. **Pilot depth
(OPEN_DECISIONS #10, CORE_FOUNDATION §14.5):** an entrepreneur unit carries a generated code, its SHG (a `proj.links`
row), sector, activity, place and amounts; **no member name, phone, Aadhaar or bank detail**. The owner-member column
exists for the design but is blocked (`check (owner_member_id is null)`) until the DPDP review (OPEN_DECISIONS #100).

| Table | Key columns (besides the standard columns of §2) | Notes |
|---|---|---|
| `proj.canonical_statuses` | `code` (PK: `proposed` · `sanctioned` · `preparing` · `funded` · `executing` · `grounded` · `operating` · `closed` · `on_hold` · `cancelled`, fixed by check), `name_en`, `name_te`, `description_en`, `reason_required` (exception statuses), `sort_order` | Platform table (CORE_FOUNDATION §3, F2): the only cross-district status vocabulary. Labels are configuration (Super Admin); codes never change. Seeded by the migration |
| `proj.delay_reasons` | `code` (PK), `name_en`, `name_te`, `note_required`, `sort_order` | Platform taxonomy (CORE_FOUNDATION §5, §12) for slipped milestones, holds, cancellations and backward corrections. Seeded with the examples CORE_FOUNDATION §3 names (beneficiary not interested · water issue · fund lapse) and *other (explain)* |
| `proj.project_types` | `code` (dotted), `version` (unique per code), `district_id` (**null = state template**; a district template otherwise), `name_en/te`, `description_en/te`, `category_code` (category node; FK when `config.categories` exists), `programme_id` (default programme), `status` (`draft` · `published` · `retired`), `published_at`, `template` jsonb | **Versioned templates** (F7, CORE_FOUNDATION §12). `template`: `legs[]` (key, names, category, exactly one `lead`), `project_stages[]` and optional `unit_stages[]` (code, names, `canonical` → `proj.canonical_statuses`, `counts_as_achievement`, definitions), `milestones[]` (code, names, `applies_to` project/unit, `stage`, `sla_days` from the subject's start date, or null = no planned date), `documents[]` (code, names, `gates_stage`; listed, not enforced yet), `project_fields[]` (district fields: key, names, kind text/number/date/boolean, required), `unit` (`kinds[]`, `label` none/optional/required, `sectors[]` with a farm/non-farm group), `sources_en`. Validated by `proj.tg_project_type_guard`; a **published version is immutable** (only → retired); a change is a new version. Projects pin a version. Members read, the Super Admin writes |
| `proj.projects` | `code` (`PRJ-{LGD district code}-{YYYY}-{NNNN}`, generated per district and year, never reused), `project_type_id` (a published version, state or own district; fixed), `programme_id`, `name_en/te`, `description`, `source_reference` (letter no. / date as written), `sanctioned_on`, `start_date` (**required**: the base of the SLA offsets), `sanctioned_amount` (₹), `details` jsonb (validated against `project_fields`), read model `stage_code` · `canonical_status` · `progress_stage_code` (last non-exception stage) · `stage_changed_at` · `last_event_at`; `geo_unit_id` **required** (the district unit for a district-wide project, or a mandal / village) | Insert `proj.project.create` over the place; update `proj.project.update`. Read **reaches** (`authz.can_reach`): an APM sees district-wide projects and those of their mandal. The read model changes only from accepted events (`pg_trigger_depth() > 1`); users cannot write it. An AFTER INSERT trigger creates the legs and the project milestones from the template |
| `proj.legs` | `project_id`, `seq`, `key` (template leg), `name_en/te`, `category_code`, `is_lead` (one per project), `status` (`planned` · `active` · `handed_over` · `closed`) | ≥ 1 per project (F10), created from the template. District and geography follow the project. A handover is an event |
| `proj.units` | `project_id` (fixed), `leg_id`, `code` (`UNT-{LGD}-{YYYY}-{NNNNNN}`), `unit_kind` (`site` · `facility` · `asset` · `household` · `group_unit` · `individual_enterprise`; allowed kinds from the template), `label` (**null for individual enterprises**: they are known by code), `sector_code` (from the template's sectors), `activity_en/te`, `is_new_enterprise` (SERP's new / existing split), `investment_amount` and `credit_amount` (₹), `credit_programme_id` (the credit fund line, `proj.programmes`), `start_date` (base of unit SLAs), `owner_member_id` (**blocked: always null**, #100), `details` jsonb, the same read model as projects; `geo_unit_id` **required** (a mandal or village **inside the project's place**) | **Counts come from units** (F4). Insert `proj.unit.create`, update `proj.unit.update`, read `proj.unit.read`, all over the unit's own place (an APM sees and adds the units of their mandal, also on a district-wide project). AFTER INSERT creates the unit milestones |
| `proj.events` | `project_id`, `unit_id` (null = project level), `leg_id`, `to_leg_id` (handover), `kind` (`status_change` · `progress_update` · `issue` · `handover` from the portal; `created` · `system` · `visit` · `fund_event` · `document` · `assignment_change` · `comment` reserved), `from_stage`, `to_stage`, `from_canonical`, `to_canonical`, `reason_code` (→ `proj.delay_reasons`), `note`, `quantities` jsonb (numbers only), `occurred_at` (not in the future) vs `recorded_at`, `actor_type`, `source`, `visibility` (`internal` · `partner` · `public_eligible`), `review_state` (`auto_accepted` · `pending` · `accepted` · `returned`), `reviewed_by/at`, `review_note`, `client_uuid` (**unique**: offline idempotency) | **Append-only** (F3): no delete, `deleted_at` stays null; after insert the only change is pending → accepted / returned. `proj.tg_event_guard` sets the subject's district and place, checks `proj.event.create`, and checks a status change against the template: forward only to the **next** stage (no skipping), back to an earlier stage or onto an exception stage (on hold, cancelled) only **with a reason**, resume from an exception to the last stage or the next one; a move that reaches a milestone after its planned date **needs a delay reason**; one pending status change per subject. The review state is decided by permission, never chosen: `auto_accepted` when the author holds `proj.event.review` over the row, else `pending` (handovers are always pending). Review needs `proj.event.review` and **a different person than the author**; acceptance re-checks the move against the current stage. `proj.tg_event_apply` (security definer) applies an accepted event: read model, milestones reached (actual = the event's date, its reason kept as the delay reason), handover (from leg handed over, to leg active). Accepted by a reviewer = trust `verified` |
| `proj.milestones` | `project_id`, `unit_id`, `leg_id`, `code`, `name_en/te`, `stage_code`, `seq`, `planned_on` (start date + `sla_days`; null when the template has no SLA), `actual_on`, `reached_event_id` (→ `proj.events`), `delay_reason_code`, `delay_note` | Generated from the template on project / unit insert. Users change only the delay reason and note (`proj.project.update`, or `proj.unit.update` for unit milestones), and only on a late milestone; the rest comes from events |
| `proj.assignments` | `project_id`, `leg_id`, `unit_id` (subject), `assignee_user_id` (a user with a current assignment in the district), `role` (`owner` · `updater` · `reviewer` · `watcher`), `valid_from`, `valid_to`, `note` | **The one assignment table** (F5), time-bound. At most one current owner per project / leg / unit. Insert / update `proj.project.update`. In slice 1 an assignment does **not** widen access (RLS is by place; OPEN_DECISIONS #103) |
| `proj.links` | `project_id`, `unit_id`, `leg_id` (subject), `object_type` (`geo_unit` · `institution` · `ifc_cluster` · `chc_centre` · `programme`) with exactly one of `object_geo_unit_id`, `institution_id`, `ifc_cluster_id`, `chc_centre_id`, `programme_id` (foreign keys), `role`, `members_covered` (SHG links: a **number**), `valid_from`, `valid_to`, `note` | **The one typed link table** (F6). Roles per object type: geography `location` · `coverage`; institution `beneficiary` · `implementing_body` · `fund_recipient` · `enterprise_shg`; IFC cluster `located_in` · `covers` · `action_plan`; CHC `created_by_project` · `delivery_point`; programme `funded_by` · `counts_towards`. `proj.tg_link_guard` (security definer): same district, a live object the user can read, and for institutions a **type whose `inst.institution_types.link_roles` has `proj_<role>`** (configuration, the OPEN_DECISIONS #90 pattern; seeded for FPO, VO, MS, ZS and SHG, #105); `enterprise_shg` only on an individual-enterprise unit and at most one current. Unlinking sets `valid_to` (history kept) |

**Functions (schema `proj`):** `proj.stage_list(template, level)` · `proj.stage_seq(template, level, code)` (stage
lookups over the template; seq counts the non-exception stages), `proj.validate_template` · `proj.check_transition` · `proj.check_details`, `proj.unit_achievement_values(district_id)` (**security invoker**: per programme, live units of the
district's projects and those whose current stage counts as achievement in their pinned template, as of today IST; rows
only for a caller who reads units district-wide, so a mandal reader never sees a mandal count as the district figure;
**not wired to the dashboard tiles yet**, OPEN_DECISIONS #104), and the trigger functions above.

**Staff functions** (schema `portal`, security invoker, `authenticated` only):

| Function | What it does |
|---|---|
| `proj_overview(code)` | jsonb: district; projects by canonical status and by programme; units total / achieved; events waiting for review that the caller may review; delayed milestones; district-wide `can` flags |
| `proj_vocab()` | jsonb: canonical statuses, delay reasons and the programme registry with ids (labels) |
| `proj_types(code)` | Published templates the district may use (state + own district), latest version per code, with the template |
| `proj_projects(code, id)` | List or one project with type (code, version, template), programme, place, stage, unit counts, pending events, next and delayed milestones, owner, trust |
| `proj_save_project(…)` | Create (id null) from a template, or change the editable fields; place inside the district the caller reaches; `row_version` mismatch = 40001 |
| `proj_legs(code, project_id)` · `proj_milestones(code, project_id, unit_id)` · `proj_events(code, project_id, unit_id)` · `proj_assignments(code, project_id)` · `proj_links(code, project_id, unit_id)` | A project's legs, milestones (planned vs actual, delay), timeline (with author and reviewer names when visible), assignments and links |
| `proj_units(code, project_id, id, type_code)` | Units of a project, one unit, or every unit of the projects of a template code (the pipeline list); stage, SHG link, place, sector, amounts |
| `proj_save_unit(…)` | Add (id null) or change a unit; an individual enterprise needs its SHG (link role `enterprise_shg`) when added; a changed SHG ends the old link |
| `proj_record_event(…)` | Records an event (status change, progress update, issue, handover); idempotent on `client_uuid` (a retry returns the first row) |
| `proj_review_queue(code)` · `proj_review_event(code, id, decision, note)` | Pending events the caller may review (never their own) · accept or return (returning needs a note) |
| `proj_set_delay_reason(code, milestone_id, reason_code, note)` | Delay reason of a late milestone |
| `proj_save_assignment(…)` · `proj_add_link(…)` · `proj_end_link(code, id)` | Assignments (owner / updater / reviewer / watcher with dates) and typed links |
| `proj_pipeline(code, type_code, mandal_id)` | jsonb for the pipeline view: stages of the latest published version with units **at** and units **reached** (cumulative, as SERP counts), exception stages, farm / non-farm and new / existing splits, sectors and mandals |

RLS: projects, legs and project-level events / milestones / assignments / links: select `proj.project.read` through
`authz.can_reach`; units and unit-level rows: `proj.unit.read` through `authz.can` over the unit's place. Writes through
`authz.can` with `proj.project.create/update`, `proj.unit.create/update`, `proj.event.create/review`. Platform tables:
select `authz.is_member()`, insert/update `authz.has_full_control()`.

### 14.1.3 Scheme catalogue, district programmes and targets, slice 1 (as migrated, 28-Nov-2026)

Migrations: `supabase/migrations/20261128200000_proj_schemes_targets.sql` (columns, tables, functions, triggers, RLS) and
`20261128200100_portal_schemes_rpc.sql` (the staff surface). Roadmap row 4a. Same rules as §14.1.1: RLS on every
table, select/insert/update policies through `authz.*`, no delete policy or grant, housekeeping + audit triggers (+ geo_path
trigger on `proj.targets`), `COMMENT ON` everything; `config` and `proj` stay **unexposed** (the portal uses
`portal.scheme_*` / `portal.target_*`, security invoker). Additive only: new columns with defaults on `proj.programmes`, two
new tables, new functions; the two existing `proj.programmes` write policies are **altered** (not dropped) so that a
delegated State Admin can write the catalogue as well as the Super Admin. No existing function changes signature.

**Catalogue facts on `proj.programmes`** (new columns; existing rows keep their values, new columns start empty):

| Column | Meaning |
|---|---|
| `sector_code` | Livelihood sector (SCHEME_CATALOGUE §3 codes, e.g. `livestock`); null = not supplied by SERP yet |
| `beneficiary_type` | Who is reached: `member` · `shg` · `vo` · `fpo` · `enterprise` · `farmer` · `household` (§5); null = not supplied |
| `funding_source_en` | Funding source as SERP states it (e.g. "State", "PMFME"); null = not supplied |
| `eligibility_summary_en` / `_te` | Short eligibility summary for staff; null = not supplied (the portal says *Not supplied by SERP yet*) |
| `facts_source_en` | Where the catalogue facts above come from (letter, circular, SERP page and date). Required by the portal when any fact is set |
| `stages` | jsonb array of `{code, name_en, name_te?, counts_as_achievement}` (the scheme's pipeline, §5 `SCHEME_STAGES`); checked by `proj.valid_stages` (≤ 20 stages, unique word codes, English name 1–80). `[]` = not set |
| `measure_indicator_code` | → `config.indicators` (dimension `programme`): the indicator whose figures are this programme's **achievement**, and whose unit is the unit of its **targets** (e.g. `targets.strategic` for strategic targets, `credit.linkage_amount` for fund lines). Null = no targets can be set yet |

Seeded by `supabase/seed/40_schemes_catalogue.sql` from `supabase/seed/data/schemes.json`: per category, the pipeline of
SCHEME_CATALOGUE (§4–§5 strategic targets: TA *Identified → Achieved*; §6 fund lines: CR *MCP generated → Sanctioned →
Grounded*) and the measure indicator the dashboard already uses for that category. It **updates only rows still at the
default** (`stages = '[]'` and `measure_indicator_code` null), so it fills both a fresh database and one seeded before this
slice (the seed file is new, so a hosted push runs it), and never overwrites a Super Admin edit. Sector, beneficiary
type, funding source and eligibility are **not** in SCHEME_CATALOGUE and stay null (CLAUDE.md principle 7,
OPEN_DECISIONS #125). A guard `proj.tg_programme_guard` keeps `code` permanent once created (signed-in users) and checks
that the measure indicator has dimension `programme`. The category tree `config.categories` is **not** created in this
slice; `category_code` stays the classification (OPEN_DECISIONS #120).

| Table | Key columns (besides the housekeeping columns) | Notes |
|---|---|---|
| `proj.programme_districts` | `district_id` → `core.districts`, `programme_id` → `proj.programmes` (unique pair), `status` (`enabled` · `disabled`), `local_name_en`, `local_name_te` (the district's own label; the state name stays the key), `achievement_source` (`aggregate` = from `proj.aggregate_reports`, default · `units` = counted from the project spine), `settings` jsonb, `note_en` (why it was enabled or disabled) | District configuration, not a located record (no geo_path; rls-lint `districtConfigTables`), like `core.district_modules`. No row = the district does not run the programme. **Enabling is delegated**: insert/update need `proj.programme_district.manage` in the district **and** `authz.delegated('programme.enable', district)` (§7.2; seeded allow for State Admin and District Admin). Select: `proj.programme.read` reaching the district (`can_reach`, so mandal-scoped staff see which schemes their district runs) |
| `proj.targets` | standard columns of §2 (`district_id` not null; `geo_unit_id` null = district level, else **a mandal of that district**; `geo_path` by trigger), `programme_id`, `financial_year` (`YYYY-YY`, April–March, `proj.valid_financial_year`), `quarter` (1–4 of that financial year, null = the whole year), `target_value` (≥ 0; whole for counts; ≤ 100 for percent), `unit` (copied from the programme's measure indicator), `source_note_en` (required: the letter or plan that fixes the target), `source_note_te`, `verified_by`, `verified_at` | One live target per district × place × programme × year × quarter (partial unique index). **Never pre-filled**: rows exist only when a person sets them. Trust ladder `reported → verified` through the shared guard `core.tg_trust_verify_guard('proj.target.set', 'proj.target.verify')`: a change puts the row back to *reported*; verifying needs `proj.target.verify`, no other change in the same step, and a different person from the one who **set or last changed** it. Guard `proj.tg_target_guard`: the programme must have a measure indicator and (for signed-in users) be **enabled for the district**; place, programme, year, quarter and unit cannot change after insert (set a new target instead); a value change needs `proj.target.set` **and** `authz.delegated('target.set', district)`. RLS: select `proj.target.read` with `can_reach` (district-level rows and the rows of one's own mandal; never another mandal's); insert `proj.target.set` over the row's district and place + delegated `target.set`; update the same, or `proj.target.verify` (the guards stop a verifier from changing values) |

**Periods.** There is no `core.reporting_periods` table yet. A target names its financial year as text with a check and an
optional quarter (OPEN_DECISIONS #121). `proj.period_bounds(financial_year, quarter)` returns the `[from, to)` date range
(financial year from 1 April; Q1 April–June … Q4 January–March); `proj.financial_year_of(date)` gives the year of a date
(the portal uses the IST date).

**Achievement is never typed** (CORE_FOUNDATION §2, F4). `proj.programme_achievement(district_id, from, to)` (security
invoker, so the RLS of every source applies) returns one row per programme × place (`geo_unit_id` null = district total;
a mandal id = that mandal) with `achieved_value`, `unit`, `method`, `trust_level`, `source_system`, source note, `as_of`,
`period_label`, `report_id` (drill-through) and `quality_flag`:

- **`method = aggregate`** (default): the programme's measure-indicator row in `proj.aggregate_reports` for the district
  (district level or a mandal) with `as_of` inside `[from, to)` (no bound = any date): `achieved_value` for pair
  indicators, `value` otherwise. Ranked as on the dashboard (§14.1.1; since 29-Nov-2026 latest `as_of` first, OPEN_DECISIONS #160): verified-or-better first, then latest `as_of`,
  then higher trust, then `source_system`, then newest. A cumulative SERP figure is shown with its own as-of date and
  period wording; it is not split into quarters (OPEN_DECISIONS #127).
- **`method = units`**, only where the district's `programme_districts.achievement_source = 'units'`: the rows of the
  **hook** `proj.programme_unit_counts(district_id, from, to)` → `(programme_id, geo_unit_id, achieved_value, as_of,
  trust_level, source_note_en)`, unit `count`. **In this slice the hook returns no rows** (stub, security invoker). After
  the project spine (`proj.projects` / `proj.units` / `proj.events`, built in parallel) is merged, it is replaced with
  `create or replace` (same signature): the number of units of the district's projects of that programme that reached
  canonical status `grounded` (latest accepted event) inside `[from, to)` (or up to `to` when `from` is null), one row per
  mandal of the unit and one district-total row (`geo_unit_id` null), `trust_level` `verified` when every counted event
  was accepted by a reviewer, else `reported` (OPEN_DECISIONS #126). Aggregates are not used for a programme a district
  counts from units.

The portal compares a target with an achievement only when both have the same unit; otherwise it shows both with their
units and no percentage.

| Function (schema `portal`, security invoker, `authenticated` only) | What it does |
|---|---|
| `scheme_overview(code)` | jsonb: district, current financial year (IST), number of enabled programmes, and what the caller may do district-wide: `read`, `manage_catalogue` (`proj.programme.manage` at state level + delegated `programme.catalogue.manage`), `enable` (permission + delegated `programme.enable`), `targets_read`, `targets_set` (permission + delegated `target.set`), `targets_verify`, `figures_read` |
| `scheme_catalogue(code, programme_code)` | The live programmes (all, or one) with their catalogue facts, stages, measure indicator, `record_status`, `row_version`, and the district's settings (status, local names, achievement source, note, its row version) and number of live targets |
| `scheme_set_district(code, programme_code, status, local_name_en, local_name_te, note_en, row_version)` | Enable or disable a programme for the district, with local labels; first time inserts (row version null), later updates (row version must match, else 40001). Needs `proj.programme_district.manage` + delegated `programme.enable` |
| `scheme_targets(code, programme_code, financial_year, id)` | Live targets of the district (filters optional) with place name and level, trust, creator / last editor / verifier names when the caller may see them, `created_by_me`, `last_changed_by_me` |
| `scheme_achievement(code, programme_code, financial_year, quarter)` | `proj.programme_achievement` for the period, with programme code and place names |
| `target_save(code, programme_code, geo_unit_id, financial_year, quarter, target_value, source_note_en, source_note_te, id, row_version)` | Sets a target (`id` null; refused with 23505 when one exists for that place and period: change it instead) or changes its value and source (`id` + `row_version`, else 40001); a change puts a verified target back to *reported*. Needs `proj.target.set` over the place + delegated `target.set`; the programme must be enabled for the district |
| `target_verify(code, id, row_version)` | `reported → verified` (`proj.target.verify`; not the person who set or last changed it; row version must match, else 40001) |
| `scheme_catalogue_save(programme_code, row_version, category_code, name_en, name_te, full_name_en, name_confirmed, sector_code, beneficiary_type, funding_source_en, eligibility_summary_en, eligibility_summary_te, facts_source_en, measure_indicator_code)` | **State master** (CORE_FOUNDATION §12): adds a programme (`row_version` null, new code) or changes one. Needs `proj.programme.manage` at state level **and** delegated `programme.catalogue.manage`; no delegation row is seeded, so only the Super Admin can until the Super Admin delegates it (OPEN_DECISIONS #124). A fact needs its source note |

`proj.programmes` write policies become `authz.can('proj.programme.manage', null, null) and
authz.delegated('programme.catalogue.manage', null)` (true for the Super Admin, as before; true for a State Admin only
once delegated). Read stays `authz.is_member()`.

### 14.1.4 DRDA data submissions: units, precision and batch loads (as migrated 29-Nov-2026)

Migration `supabase/migrations/20261129400000_proj_figure_units_precision.sql` (widening only, no data change):

- **Units** of `config.indicators.unit`, `proj.aggregate_reports.unit` and `proj.targets.unit`: `count` · `percent` ·
  `inr_crore` · **`acres`** (land extent) · **`tonnes`** (metric tonnes) (OPEN_DECISIONS #207). The portal shows acres and
  tonnes as plain numbers; the indicator name carries the unit.
- **Precision:** `proj.aggregate_reports.value / target_value / achieved_value` and `proj.targets.target_value` are
  `numeric(20,4)` (were `numeric(18,2)`; the same 16 integer digits). DRDA reports state amounts in ₹ lakh; ₹ lakh with
  two decimals is ₹ crore with four, so a converted amount is stored exactly.

**Batch loads of DRDA submissions** (no new table): reviewed JSON transcriptions of a DRDA's documents live in
`supabase/data/drda/<district>/<date>/` (figures, targets, registers, commodities, website drafts, the reviewed mandal-name
table); `tools/drda-data` generates `load.sql` and `remove.sql` from them and tests both on PGlite. Every loaded row has
`source_system = 'drda_submission'`, `source_record_id = '<batch id>:<kind>:…'` and `trust_level = reported`; it is written
as a system load with every trigger and guard on. A re-run updates only rows no user has created or changed since
(`created_by` / `updated_by` null) and reports the rest; `remove.sql` hard-deletes the batch's rows only (an approved
purge; the audit log keeps them) and refuses while other rows reference them or users have changed them. `proj.programme_districts`
rows enabled by a batch carry the batch in `note_en` (the table has no source columns). Disagreeing documents of one
batch are separate rows flagged `sources_disagree`; deterministic row ids put the primary document first in the
dashboard ranking (its last tie-breaker is the id). The first batch: docs/data/DRDA_VIZIANAGARAM_2026-11-26.md.

### 14.1.5 Dashboard designer: widget catalogue, versioned layouts, district variants (as migrated 30-Nov-2026)

Migrations: `supabase/migrations/20261201400000_config_dashboard_designer.sql` (tables, guards, RLS, the layout seed) and
`20261201400100_portal_dashboard_design_rpc.sql` (the staff surface; `portal.dashboard_home` replaced with the same
signature). Phase 6 dynamic admin ("Admin can add … a dashboard widget without code"); DESIGN_DIRECTION §5.2.1;
OPEN_DECISIONS #395–#409. Additive only. `config` stays unexposed: the portal uses the security-invoker
`portal.dashboard_design_*` functions. Standard columns (§2) on every table; housekeeping + audit triggers; no delete
policy or grant (removals are soft); `COMMENT ON` everything.

| Table | Key columns | Notes |
|---|---|---|
| `config.dashboard_widget_kinds` | `code` (PK: `kpi` · `targets_board` · `livelihood_sectors` · `entrepreneur_split` · `credit_linkages` · `fnhw` · `indicator_table` · `text_note`), `name_en/te`, `description_en/te`, `sizes` text[] (`small` · `medium` · `large`), `default_size`, `indicator_mode` (`required` · `none`), `indicator_shapes` text[], `indicator_dimensions` text[], `of_allowed`, `sub_min`, `sub_max`, `sub_dimensions` text[], `settings_keys` text[] (`programme_categories` · `limit` · `sector_indicator` · `programme_category`), `settings_required` text[], `title_mode` (`none` · `optional` · `required`), `body_mode` (`none` · `required`), `max_per_layout`, `sort_order` | Platform table: the widget catalogue as **data**. The portal draws a widget by its kind; the catalogue decides what a designer may configure. Members read; the Super Admin writes. Seeded insert-if-missing by the migration (the six kinds the District overview draws plus a table of chosen indicators and a te + en text note) |
| `config.dashboard_layouts` | `id`, `dashboard_id` → `config.dashboards` (placement `home`), `district_id` (null = **state template**, else **district variant**) | One per dashboard and scope (unique index on `dashboard_id, coalesce(district_id, …)` among live rows). Dashboard and district fixed (`config.tg_dashboard_layout_guard`). `record_status = inactive` = the district falls back to the state template |
| `config.dashboard_layout_versions` | `id`, `layout_id`, `district_id` (copied from the layout), `version_no` (per layout, set by the guard), `status` (`draft` · `published` · `superseded`), `based_on_version_id`, `change_note`, `published_at`, `published_by` | `config.tg_dashboard_version_guard`: a version starts as a draft numbered after every earlier one (discarded drafts included, numbers never reused); layout, district, number and origin fixed; a draft is published (needs ≥ 1 widget; `published_at/by` from the session) or discarded (`deleted_at`); a published version can only become superseded; published and superseded versions never change otherwise. At most one live draft and one published version per layout (partial unique indexes) |
| `config.dashboard_layout_widgets` | `id`, `version_id`, `district_id` (copied), `seq` (unique among live widgets of the version), `kind` → `config.dashboard_widget_kinds`, `size`, `indicator_code`, `of_indicator_code` → `config.indicators`, `sub_indicator_codes` text[], `programme_code` → `proj.programmes.code`, `settings` jsonb, `title_en/te`, `body_en/te` (plain text) | `config.tg_dashboard_widget_guard`: changes only while the version is a live draft (42501); every live widget passes `config.dashboard_widget_problem` (allowed indicators only: active registry rows of a shape and breakdown the kind allows; programme exactly for a KPI over a programme indicator; sub-indicator count, uniqueness and breakdown; settings keys and values against the registries; size; title and note text) and the limits (40 per version, `max_per_layout` per kind); 22023 with the problem code |

**Who designs:** `authz.can_design_dashboard(district)` = the Super Admin, or `dashboard.layout.manage` in that scope
(district null = the state template: a state-level assignment only) **and** an allow for the delegated capability
`dashboard.customise` (`core.delegation_policies`; catalogued in `config.delegable_capabilities`; seeded allows: State
Admin, District Admin own district). Opening the designer needs `dashboard.layout.manage` in the district
(`config.dashboard_designer_gate`); without the allow it is read-only.

**RLS:** layouts select = members of the scope (`authz.can_read_setting(district_id)`: members for the state template,
the district's reach for a variant) or designers; versions select = published versions for the members of their scope,
everything for designers; widgets select = `authz.dashboard_version_visible(version_id)` (same rule through the version).
Insert / update on all three = `authz.can_design_dashboard(district_id)`. So a viewer never sees a draft, and a district
never sees another district's variant.

**Which layout the home shows** (`config.dashboard_resolved(dashboard, district)`, used by `portal.dashboard_home`): the
published version of the district's live variant, else of the state template, else the dashboard's
`config.dashboard_widgets` (no layout; as before). The dashboard itself is still chosen by its view permission and
priority (§14.1.1). `dashboard_home` also returns `layout` {`layout_id`, `version_id`, `version_no`, `scope`} and
`can.design`.

**Version 1:** `config.dashboard_seed_layouts()` (owner only; run by the migration and by the seed
`30_programmes_reference.sql`) copies each live home dashboard's `config.dashboard_widgets` into a published version 1 of
its state template, at each kind's default size (KPI tiles small, tables large), insert-if-missing. With no designer
change the District overview is drawn exactly as before. `config.dashboard_widgets` stays for section pages
(`placement = page`, the full targets board) and as the fallback.

| Function (schema `portal`, security invoker, `authenticated` only) | What it does |
|---|---|
| `dashboard_design_catalogue()` | The widget catalogue |
| `dashboard_design_overview(code)` | Per home dashboard: the state template and this district's variant, published and draft versions, widget count, `in_use` (what the district's viewers see now), `can_edit` |
| `dashboard_design_layout(code, layout_id)` | One layout with its dashboard, `can_edit`, `in_use` and its live versions newest first (who created / published, origin) |
| `dashboard_design_widgets(code, version_id)` · `dashboard_design_preview(code, version_id)` | The widgets of a version; a version drawn like the home (live preview with the district's real figures) |
| `dashboard_design_create_variant(code, dashboard_key)` | The district's own layout: version 1 = a published copy of the state template (no visible change), version 2 opened as the draft |
| `dashboard_design_start_draft(code, layout_id)` | Opens the draft (the existing one, else a copy of the published version) |
| `dashboard_design_add_widget(…)` · `update_widget(…, row_version, …)` · `move_widget(code, id, up/down)` · `remove_widget(code, id)` | Edit a draft; the guard checks every widget; sub-indicators and settings arrive as JSON |
| `dashboard_design_publish(code, version_id, row_version, note)` | Draft → published; the previous published version → superseded (40001 on a stale row version) |
| `dashboard_design_restore(code, version_id)` | Copies a superseded version into a new published version (history is never rewritten); refused while a draft is open |
| `dashboard_design_discard(code, version_id, row_version)` | Discards a draft (soft delete) |

The designer arranges and chooses; it never changes a figure, trust level or source (those stay in
`proj.aggregate_reports`, §14.1.1), and nothing of it reaches the public site, which reads only
`analytics.published_figures`.

### 14.2 Circulars (`docs`)

| Table | Purpose |
|---|---|
| `docs.circulars` | SERP letters and circulars received by the district: number, date, subject, file (private storage), confirmed once |
| `docs.circular_actions` | Action items extracted from a letter (paragraph reference, owner designation, deadline as written). The person confirming turns them into `work.tasks` (`source_type = circular`) or project milestones (CORE_FOUNDATION §14.7.2) |

### 14.3 Implementing partners (`part`)

| Table | Purpose |
|---|---|
| `part.partners` | State-level registry: organisation, type (MoU partner · vendor · government agency · other), MoU/work-order reference and dates, scope, districts covered |
| `part.partner_users` | Partner staff logins: MFA required, expire with the MoU |
| `part.performance_snapshots` | Periodic scorecard per partner and district: updates on time, accepted vs returned, milestones met, units completed |

Partner **mapping** is a `proj.assignments` row with a partner organisation as assignee. Partner **updates** are `proj.events` rows with `source = partner portal` and `review_state = pending`, accepted or returned by the PD or DPM. There are no separate `part.assignments`, `part.updates` or `part.update_reviews` tables (ADR-17, F5 "one assignment table"). RLS for partner users reads those assignment rows (SECURITY_DESIGN).

### 14.4 Custom Hiring Centres (`chc`): ADR-18

One schema replaces the earlier `fpo.chcs` / `fpo.chc_equipment` / `fpo.chc_hirings`, the `fpo.chc_implements` / `fpo.chc_slots` / `fpo.chc_bookings` sketch, and `chc.tractors` / `chc.hires`.

| Table | Purpose |
|---|---|
| `chc.centres` | The CHC: managed by (FPO / VO, linked from `inst`), location (LGD), opened on, committee. Linked to its project via `proj.links` when a project created it |
| `chc.equipment` | Every implement, tractors included: type, make, specification, photo, purchase value, condition, status (working / not working + reason). `unit_id` → `proj.units` when the implement is a counted unit (e.g. "139 tractors") |
| `chc.rate_cards` | Committee/BoD-approved rate per equipment type per hour or acre, effective dates, market rate for comparison |
| `chc.slots` | Availability calendar per implement (shown on the public CHC page as free slots) |
| `chc.bookings` | One record from request to completion. Request from the public site (OTP-verified, minimal personal data, auto-deleted after retention) or staff. Then confirmed / rescheduled / cancelled, then completed with actual hours or acres, charges and revenue. Replaces separate hire records |
| `chc.maintenance` | Service and repair log per implement, with cost and downtime |
| `chc.cashbook` | The CHC's books: income and expense entries with references and evidence. A tracking ledger, not an accounting system |

#### 14.4.1 CHC slice 1 (as migrated, 27-Nov-2026)

Migrations: `supabase/migrations/20261127200000_chc_ifc_registers.sql` (tables, triggers, RLS, both schemas) and `20261127200100_portal_chc_ifc_rpc.sql` (the staff functions). Same rules as §10.1: standard columns (§2), RLS with select/insert/update policies through `authz.can`, no delete policy or grant, geo_path + trust + housekeeping + audit triggers, `COMMENT ON` everything. The schemas `chc` and `ifc` are **not exposed** through the API (`supabase/config.toml`); staff reach them only through security-invoker `portal.chc_*` / `portal.ifc_*` functions (ADR-22), as the Website Manager does.

Built in slice 1: `centres`, `equipment`, `rate_cards`, `bookings` (as a **staff-entered hire log**) and `maintenance`. **Not yet:** `chc.slots`, public booking requests (OTP, retention) and `chc.cashbook`. Pilot depth is counts (OPEN_DECISIONS #10): the only personal datum is the hirer's name and village on a hire entry; no phone number, no Aadhaar, no bank account.

**Links (OPEN_DECISIONS #70):** `chc.centres.managed_by_institution_id` → `inst.institutions` (the FPO / VO / MS that runs the centre) has its **foreign key and rule trigger** since the Wave 1 links migration (§4.5.1: same district, live, link role `chc_manager` from configuration, readable by the user); the centre form has an Institution Registry picker and the record page shows and links the institution. `chc.equipment.unit_id` → `proj.units` stays a nullable `uuid` without a foreign key until the project spine exists.

**Trust (ADR-08), verification.** Every `chc.*` and `ifc.*` row starts `reported`. The shared trigger `core.tg_trust_verify_guard(update_permission, verify_permission, ignored_columns)` enforces: users insert `reported` rows only; changing content needs the update permission; moving to `verified` needs the verify permission over the row, must not change anything else, and is refused for the user who last changed the row (separation of duties, ROLE_PERMISSION_MATRIX §4); `verified_by` / `verified_at` are set from the session only; **any later edit puts the row back to `reported`** and clears the stamps; other trust levels (`approved`, `published`) are not reachable in slice 1. System processes (no session user, e.g. a future import) are not restricted by the guard.

**Child rows** carry `district_id` and `geo_unit_id` copied from their centre by `chc.tg_inherit_centre()` (the parent is fixed after insert; the equipment of a hire or maintenance entry must belong to the same centre), so an APM sees a centre's registers exactly when they see the centre. When a centre moves, `chc.tg_centre_cascade()` copies the new geography to its child rows.

| Table | Key columns (besides the standard columns of §2, `verified_by` and `verified_at`) | Notes |
|---|---|---|
| `chc.centres` | `name_en` (required), `name_te`, `geo_unit_id` (**required**: an LGD mandal or village of the district), `managed_by_kind` (`fpo` · `vo` · `ms` · `other`; follows the linked institution's type), `managed_by_institution_id` (→ `inst.institutions`, §4.5.1), `opened_on`, `committee_formed_on`, `committee_size` (a count, no member names), `committee_note`, `status` (`proposed` · `operational` · `not_operational` · `closed`), `notes` | Insert needs `chc.centre.create`; update `chc.centre.update`; verify `chc.centre.verify`. A centre is closed (status), never deleted |
| `chc.equipment` | `centre_id`, `equipment_type` (vocabulary key, `packages/db/src/chc.ts`; OPEN_DECISIONS #71), `label` (required), `make`, `model`, `specification`, `registration_no` (vehicle registration, not personal), `purchase_value` (₹), `purchased_on`, `condition` (`new` · `good` · `fair` · `poor`), `is_working`, `not_working_reason` (vocabulary key; **required when not working**, cleared when working), `not_working_note`, `unit_id` (uuid → `proj.units`, no FK yet) | Every implement, tractors included. No photo in slice 1 |
| `chc.rate_cards` | `centre_id`, `equipment_type`, `charge_unit` (`hour` · `acre` · `day` · `trip`), `rate` (₹ per unit, > 0), `market_rate` (₹ per unit, for comparison), `effective_from` (required), `effective_to` (≥ from), `approved_note` (e.g. the committee / BoD resolution reference) | The rate in force on a date is the live row of that type and unit whose period covers the date |
| `chc.bookings` | `centre_id`, `equipment_id` (same centre), `hire_date` (not in the future), `quantity` (> 0) + `charge_unit`, `rate` (₹ per unit applied), `charges` (₹ billed; quantity × rate when not given), `amount_received` (₹ collected = revenue), `requester_name` (optional), `requester_village_id` (LGD village of the district, optional), `status` (`completed` · `cancelled`), `notes`; `data_class` default `restricted` | **Hire log, staff-entered.** No phone column. `requester_name` is redacted in `audit.events`. Request / confirm / reschedule states and the public request form are the next slice (§14.4 `chc.bookings`) |
| `chc.maintenance` | `centre_id`, `equipment_id` (same centre), `kind` (`service` · `repair`), `started_on`, `completed_on` (≥ started), `downtime_days` (completed − started when not given), `cost` (₹), `description` (required), `done_by` (workshop or mechanic business) | Service and repair log |

**Helpers** (schema `chc`, not exposed): `chc.tg_inherit_centre()`, `chc.tg_centre_cascade()`, and `chc.centre_history(centre_id)` (**security definer**: reads `audit.events`; returns only events of a centre the caller holds `chc.centre.read` for and of its child rows: created / edited (with the changed column names, never values) / verified / removed (with the reason); actor names only when the caller may read the profile or is the actor).

**Staff functions** (schema `portal`, security invoker, `authenticated` only):

| Function | What it does |
|---|---|
| `chc_overview(code)` | jsonb: district; centres by status; equipment total / working / not working (with the reasons); hires, ₹ charges and ₹ revenue **this month** and **this financial year** (April–March, IST; agricultural seasons wait for OPEN_DECISIONS #75); centres per mandal; and `can` (create district-wide, update, verify). Rows are what the caller can see (an APM: own mandal) |
| `chc_centres(code, id)` | List (id null) or one centre with mandal / village names, managed-by kind and link, equipment counts, hires this month and revenue this financial year, trust and verifier |
| `chc_equipment(code, centre_id)` · `chc_rates(code, centre_id)` · `chc_hires(code, centre_id)` · `chc_maintenance(code, centre_id)` | One centre's registers (live rows), with trust and the last editor. Hires include the equipment label and village name |
| `chc_save_centre(…)` · `chc_save_equipment(…)` · `chc_save_rate(…)` · `chc_save_hire(…)` · `chc_save_maintenance(…)` | Insert (id null) or update; the location must be a current mandal or village of the district; `row_version` mismatch = 40001 |
| `chc_verify(code, item_type, id)` | `centre` · `equipment` · `rate` · `hire` · `maintenance` → `verified` (`chc.centre.verify`; not your own last change) |
| `chc_remove(code, item_type, id, reason)` | Soft-deletes a wrong `equipment` / `rate` / `hire` / `maintenance` entry (`chc.centre.update`), reason required, written with `audit.log_event('chc_entry_removed')` |
| `chc_history(code, centre_id)` | Wrapper over `chc.centre_history` |

### 14.5 Integrated Farming Clusters (`ifc`): ADR-18

Replaces the earlier `fpo.ifcs`.

| Table | Purpose |
|---|---|
| `ifc.clusters` | Cluster code, phase (I/II), mandal(s) and villages (LGD), linked FPO, target households (250–300). The Anchor Person and IFC CRPs are `proj.assignments` on the cluster |
| `ifc.households` | Households covered by the cluster: village, category, activities taken up. Minimal personal data, masked in lists; no Aadhaar or bank numbers |
| `ifc.plan_lines` | Quarterly action plan: activity × month × funding source, with targets |
| `ifc.achievements` | Achievement against plan lines. Projects linked as *contributes to the IFC action plan* (`proj.links`) count automatically (CORE_FOUNDATION §14.6) |
| `ifc.lscs` | Livelihood Service Centre, one per cluster: status (not started · premises identified · operational), services offered, location |
| `ifc.lsc_services` | Service log per LSC: inputs, CHC booking, advisory, aggregation, market linkage |

#### 14.5.1 IFC slice 1 (as migrated, 27-Nov-2026)

Same migrations, rules, trust guard and portal pattern as §14.4.1. Built: `clusters`, `cluster_areas` (new: the further mandals and the villages a cluster covers), `plan_lines`, `achievements`, `lscs` and `lsc_services`. **Not built:** `ifc.households` (OPEN_DECISIONS #10: the pilot keeps a **covered-households count with its as-of date and source**, no household records), the quarterly compliance report, and the automatic count of projects linked to the action plan (needs `proj.links`). Anchor Person and IFC CRP assignments are `proj.assignments` rows (ADR-17) and arrive with the project spine (OPEN_DECISIONS #72).

**Linked FPO (OPEN_DECISIONS #70):** `ifc.clusters.linked_fpo_institution_id` → `inst.institutions` has its **foreign key and rule trigger** since the Wave 1 links migration (§4.5.1: same district, live, link role `ifc_fpo`, readable by the user); the cluster form has the picker and the cluster page and list show the FPO.

**Geography and RLS.** A cluster's `geo_unit_id` is its **primary mandal** (required); RLS for the cluster and everything under it follows that mandal (`ifc.tg_inherit_cluster()` copies district and geography to the child rows; `ifc.tg_cluster_cascade()` follows a change). Further mandals and the villages covered are `ifc.cluster_areas` rows; an APM of a further mandal does not see the cluster (OPEN_DECISIONS #73).

| Table | Key columns (besides the standard columns of §2, `verified_by` and `verified_at`) | Notes |
|---|---|---|
| `ifc.clusters` | `cluster_code` (required, unique per district among live rows), `name_en` (required), `name_te`, `phase` (`I` · `II` · `III`; III since `20261129400100_ifc_phase_iii.sql`, OPEN_DECISIONS #208), `geo_unit_id` (**required**: primary LGD mandal), `linked_fpo_institution_id` (→ `inst.institutions`, §4.5.1), `target_households`, `covered_households` (a **count**), `covered_as_of` and `covered_source` (both required with the count; the date not in the future), `notes` | Insert `ifc.cluster.create`; update `ifc.cluster.update`; verify `ifc.cluster.verify` |
| `ifc.cluster_areas` | `cluster_id`, `area_unit_id` (a current LGD mandal or village of the district; unique per cluster among live rows) | The coverage list shown on the cluster page |
| `ifc.plan_lines` | `cluster_id`, `activity_en` (required), `activity_te`, `category` (vocabulary key: `agri` · `livestock` · `fishery` · `production` · `marketing` · `service` · `trading` · `other`; OPEN_DECISIONS #71), `funding_source` (text as written in the plan until `proj.programmes` exists, OPEN_DECISIONS #74), `period_month` (first day of the month), `target_value` (≥ 0), `target_unit` (`households` · `number` · `acres` · `tonnes`) | Quarterly action plan: one row per activity × month × funding source, unique per cluster among live rows. A plan line with live achievements cannot be removed |
| `ifc.achievements` | `plan_line_id`, `cluster_id` (copied from the plan line), `achieved_on` (not in the future), `value` (> 0, in the plan line's unit), `source_note` (**required**: where the figure comes from), `notes` | Counts towards its plan line; screens show achieved (all) and achieved (verified only) |
| `ifc.lscs` | `cluster_id` (**one live LSC per cluster**), `name_en` (required), `name_te`, `status` (`not_started` · `premises_identified` · `operational`), `services` text[] (vocabulary: `inputs` · `chc_booking` · `advisory` · `aggregation` · `market_linkage`), `location_unit_id` (LGD mandal or village of the district), `location_note`, `opened_on` (required when operational) | Livelihood Service Centre |
| `ifc.lsc_services` | `lsc_id`, `cluster_id` (copied from the LSC), `service` (vocabulary key above), `served_on` (not in the future), `households_served` (a count), `value_inr` (₹, optional), `description` | Service log; households are counted, not named |

**Helpers** (schema `ifc`, not exposed): `ifc.tg_inherit_cluster()`, `ifc.tg_cluster_cascade()`, `ifc.cluster_history(cluster_id)` (security definer, same rules as `chc.centre_history`).

**Staff functions** (schema `portal`, security invoker, `authenticated` only):

| Function | What it does |
|---|---|
| `ifc_overview(code, quarter_start)` | jsonb: district; clusters by phase and per mandal (target and covered households); LSCs by status (a cluster without an LSC counts as *not started*); plan vs achievement of the quarter (default: the current financial-year quarter in IST) per cluster as the average line progress, capped at 100% per line (all entries and verified only); `can` flags |
| `ifc_clusters(code, id)` | List or one cluster with mandal, LSC status, area count and the current quarter's progress |
| `ifc_areas(code, cluster_id)` · `ifc_plan(code, cluster_id, from, to)` · `ifc_achievements(code, cluster_id)` · `ifc_lsc(code, cluster_id)` · `ifc_lsc_services(code, cluster_id)` | A cluster's areas, plan lines of a period (with achieved all / verified), achievements, its LSC and the LSC service log |
| `ifc_save_cluster(…)` · `ifc_add_area(code, cluster_id, area_unit_id)` · `ifc_save_plan_line(…)` · `ifc_save_achievement(…)` · `ifc_save_lsc(…)` · `ifc_save_lsc_service(…)` | Insert or update (same pattern as §14.4.1) |
| `ifc_verify(code, item_type, id)` | `cluster` · `plan_line` · `achievement` · `lsc` · `lsc_service` → `verified` (`ifc.cluster.verify`) |
| `ifc_remove(code, item_type, id, reason)` | Soft-deletes an `area` / `plan_line` (none with live achievements) / `achievement` / `lsc_service` entry with a reason (`ifc_entry_removed`) |
| `ifc_history(code, cluster_id)` | Wrapper over `ifc.cluster_history` |

### 14.6 Produce and buyers (`mkt`)

| Table | Purpose |
|---|---|
| `mkt.commodities` | Commodity register |
| `mkt.supply_estimates` | Seasonal volume estimates per mandal / FPO, each with source and trust level |
| `mkt.stock_positions` | Current stock at FPOs and aggregation centres |
| `mkt.buyers` | Buyer registry |
| `mkt.lots` | **Buyer lots** shown on "For buyers" (ADR-19). Standard district columns (`district_id`, `geo_path`, audit, soft delete). Key columns: `code` (generated: district code · commodity code · season year · sequence, unique per district), `kind` (`produce` · `product` · `service`), `commodity_id` → `mkt.commodities` or `product_id` → `content.products`, `variety`, `stage` (`expected` · `stock`; null for services), `qty_low_t` / `qty_high_t` (required when `expected`, `qty_low_t ≤ qty_high_t`), `qty_t` (required when `stock`, exact tonnes in hand), `qty_per` (null · `week` · `month`), `capacity_text` (services), `months smallint[]` (1–12), `season_year`, `grade`, `certifications text[]`, `packing`, `link_page` (e.g. machinery hire → the CHC page), `status` (`draft` · `published` · `withdrawn`), `verified_by` / `verified_at` (the APM check, `mkt.lot.check`, OPEN_DECISIONS #32), `published_by` / `published_at` (the PD, `mkt.lot.publish`; a check constraint refuses `status = published` while `verified_at` is null), `trust_level`. A check constraint enforces the quantity rule (range for expected, exact for stock). **No producer columns**: producers live in `mkt.lot_producers` |
| `mkt.lot_producers` | **Internal** producer refs per lot: `lot_id`, `institution_id` → `inst.institutions` (FPO, SHG, MS or CHC operator), `share_t` (optional planned share). Never exposed to `anon`. Staff RLS as for district tables (`mkt.lot.read`) |
| `mkt.lot_matches` | Producers matched to one lot enquiry: `enquiry_id` → `mkt.enquiries`, `institution_id`, `qty_t`, `matched_by`, `matched_at`. **Several rows per enquiry** when the DRDA combines producers to fill one order. Insert needs `mkt.enquiry.match` |
| `mkt.enquiries` | Purchase enquiries from the public "For buyers" lot pages (and the older commodity-level sourcing enquiries; different from product enquiries in `content.enquiries`). Columns include `lot_id` (nullable for commodity-level enquiries), organisation, `buyer_type` (trader · processor · retailer · exporter · institution · other), contact (email or phone, encrypted at rest, masked in lists), quantity needed, delivery place, preferred dates, quality requirements, consent timestamp, `stage` (`enquiry` · `matched` · `introduced` · `sample` · `order` · `delivered` · `closed`), `introduced_by` / `introduced_at`. Moving to `introduced` goes through an RPC that checks `mkt.enquiry.reveal` and that at least one `mkt.lot_matches` row exists, and writes `audit.events`. Retention per policy (OPEN_DECISIONS #26 pattern) |
| `mkt.leads` / `mkt.lead_events` | Trade-lead pipeline and its history. A lot enquiry's stage changes are written as `mkt.lead_events` too, so the pipeline view shows both |
| `mkt.export_readiness` | Per-FPO export checklist, linked to Institution Registry documents |
| `mkt.price_observations` | Mandi prices from Agmarknet / eNAM (connector, once approved) for comparison |

**RLS for buyer lots (ADR-19):** `anon` has **no** grant on `mkt.lots`, `mkt.lot_producers`, `mkt.lot_matches` or `mkt.enquiries`. The public site reads lots only through the view **`mkt.v_public_lots`** (`security_invoker = true`, owned by a role without bypass), which selects `status = 'published'` rows of the hostname's district and **excludes every producer reference** (no join to `mkt.lot_producers`, no mandal or village, no producer count); its location column is computed from the district's `core.settings` key `mkt.buyer.reveal_level` (`district` default · `state`). Purchase enquiries are created only through the rate-limited, OTP/email-verified `mkt.submit_enquiry` RPC (insert-only, returns no rows). Staff policies use `authz.can()` with `mkt.lot.read`, `mkt.lot.publish` (status → published/withdrawn), `mkt.enquiry.match` and `mkt.enquiry.reveal`. pgTAP tests: `anon` cannot select base tables; the view never returns producer columns; a role without `mkt.enquiry.reveal` cannot move an enquiry to `introduced`; RLS matrix role × district × action.

**Future (not designed, ADR-19):** bidding would need `mkt.buyer_accounts` (verified buyers in a separate authenticated buyer area) and `mkt.bids`; neither exists until OPEN_DECISIONS #31 is decided.

#### 14.6.1 Buyer hub slice 1 (as migrated, 28-Nov-2026)

Migrations: `supabase/migrations/20261128300000_mkt_buyer_hub.sql` (schema, tables, triggers, RLS, the `mkt_producer` link role), `20261128300100_portal_market_rpc.sql` (the staff functions) and `20261128300200_public_site_buyer_lots.sql` (the public read surface). Same rules as §14.4.1: standard columns (§2), RLS with select / insert / update policies through `authz.can`, **no delete policy or grant**, geo_path + housekeeping + audit triggers, `COMMENT ON` everything. The schema `mkt` is **not exposed** through the API (`supabase/config.toml`): staff reach it only through security-invoker `portal.mkt_*` functions (ADR-22) and the public site only through `public_site.buyer_lots` / `public_site.buyer_lot`.

Built in slice 1: `commodities`, `lots`, `lot_producers`, `buyers`, `enquiries` (**entered by staff only**, from the phone calls, e-mails and letters the DRDA receives) and `lot_matches`. **Not yet:** the public purchase enquiry form and `mkt.submit_enquiry` (CLAUDE.md principle 10 overrides the earlier design; OPEN_DECISIONS #141), `supply_estimates`, `stock_positions`, `leads` / `lead_events` (stage history comes from the audit log), `export_readiness`, `price_observations`, the supply calendar in the portal, the `mkt.cfg` setting screen (#150), retention and automatic withdrawal of lots whose months have passed (#151).

**Public read surface (ADR-19; deviation recorded as OPEN_DECISIONS #140).** `anon` has **no** usage on schema `mkt` and no grant on any `mkt` table. Instead of the view `mkt.v_public_lots` (a security-invoker view would need an `anon` grant on `mkt.lots`), the public site calls `public_site.buyer_lots(code)` and `public_site.buyer_lot(code, lot_code)` (security invoker, executable by `anon` only), which read through the narrow helper **`authz.public_buyer_lots(district_id, lot_code)`** (security definer, pinned search path). It returns `status = 'published'`, live lots of a site-enabled district with a **fixed list of public columns**: code, kind, commodity code and names, variety, stage, quantities, months, season year, grade, certifications, packing, link page, location level and the district names (null when the level is `state`), checked and published dates. It has **no producer reference, no mandal, village or geography, no producer count, no internal note and no staff name**. The location follows `core.setting('mkt.buyer.reveal_level', district)` (`district` default · `state`; anything else is read as `district`). The portal preview (`portal.mkt_lot_preview`) uses the same projection function `mkt.public_lot_projection`, so staff see exactly what buyers will see.

**Lot workflow (OPEN_DECISIONS #32, #143, #146).** `mkt.tg_lot_guard` (BEFORE INSERT / UPDATE, security definer) enforces:

| Step | Needs | Rules |
|---|---|---|
| create (draft) | `mkt.lot.create` (RLS insert) | Status `draft`, trust `reported`, no stamps. `code` generated: `{district code}-{commodity code with - for _}-{season year}-{sequence of 3 digits}`, unique per district. The commodity must be live and active and of the lot's kind. `kind`, `commodity_id` and `code` are fixed after insert |
| edit | `mkt.lot.update` | Refused while `published` (withdraw first). An edit of a draft clears the check; an edit of a withdrawn lot makes it a draft again and clears the check and the publish / withdraw stamps. Trust back to `reported` |
| check | `mkt.lot.check` over the lot's mandal | Draft only, not yet checked, **not by the user who created or last changed it**; `verified_by` / `verified_at` from the session, `check_note` (what was confirmed: weighment slip, business plan); trust `verified`. *Uncheck* (same permission) clears it |
| publish | `mkt.lot.publish` | From draft or withdrawn, **checked** (table constraint `lots_published_checked` refuses `published` while `verified_at` is null), **not by the user who checked it** (separation of duties); `published_by` / `published_at` from the session; trust `published` |
| withdraw | `mkt.lot.publish` | From published, a reason (`withdrawn_reason`) is required; stamps from the session; trust back to `verified` |
| remove | `mkt.lot.update` | Soft delete of a draft or withdrawn lot with a reason (`audit.log_event('mkt_lot_removed')`) |

Every other status change is refused (22023); stamps cannot be written directly. No session user (a future import) is not restricted.

**Enquiry pipeline (ADR-19 §4; OPEN_DECISIONS #33, #147).** `mkt.tg_enquiry_guard` (BEFORE INSERT / UPDATE) enforces: a new enquiry is at stage `enquiry` with consent recorded (`consent_at`) and no stamps; content edits need `mkt.enquiry.update`; the **buyer check** (the DRDA called the buyer back, #33) is stamped from the session with `mkt.enquiry.update` and is cleared when the organisation or contact changes; stage moves:

| From → to | Needs | Rules |
|---|---|---|
| enquiry → matched | `mkt.enquiry.match` | Buyer checked and at least one live match (automatic when the first match is added) |
| matched → enquiry | `mkt.enquiry.match` | Automatic when the last match is removed |
| matched → **introduced** | **`mkt.enquiry.reveal`** | Buyer checked, **at least one live `mkt.lot_matches` row**; `introduced_by` / `introduced_at` from the session; `portal.mkt_introduce` writes `audit.log_event('mkt_enquiry_introduced')` with the matched institutions |
| introduced → sample · introduced / sample → order · order → delivered | `mkt.enquiry.match` | Forward only |
| any open stage → closed | `mkt.enquiry.update` | A reason (`closed_reason`) is required; `closed_at` from the session |

Matches can be added or removed only at stages `enquiry` and `matched` (after the introduction the contacts have been exchanged).

**Contact data (SECURITY_DESIGN §6; OPEN_DECISIONS #142).** Buyer contacts (`mkt.buyers.contact_phone` / `contact_email`, `mkt.enquiries.contact_name` / `contact_phone` / `contact_email`) are `data_class = restricted`. They are **not encrypted at rest** in slice 1 (no approved key management yet): `authenticated` has **no select grant on those columns** (column-level grants), lists and records show only the generated masked columns (`*_masked`, e.g. `••••••3210`, `r•••@example.com`), and the full value is returned only by `portal.mkt_reveal_contact` through the security-definer `mkt.reveal_contact(kind, id)`, which checks `mkt.enquiry.read` / `mkt.buyer.read` over the row and writes `audit.log_event('mkt_contact_viewed')`. The audit trigger redacts the contact columns. No Aadhaar, bank or personal identity number is stored; a buyer is an organisation.

| Table | Key columns (besides the standard columns of §2) | Notes |
|---|---|---|
| `mkt.commodities` | `code` (`^[a-z][a-z0-9_]{1,39}$`, unique among live rows), `kind` (`produce` · `product` · `service`), `name_en` (required), `name_te`, `source_note`, `sort_order`; platform table (no `district_id`), standard columns without district / geography / trust | **Platform vocabulary, seeded empty** (no commodity list exists in the sources, OPEN_DECISIONS #144): added by holders of `mkt.commodity.manage` (State Admin, Super Admin). Readable by holders of any `mkt.lot.read` / `mkt.enquiry.read` assignment. Retired by `record_status = inactive`, never deleted |
| `mkt.lots` | `code`, `kind`, `commodity_id` (→ commodities), `product_id` (uuid → `content.products`; foreign key since the product catalogue, §10.3, #145; still null in practice), `geo_unit_id` (**required**: the internal LGD mandal or village of the lot; drives RLS and the APM check; **never public**), `variety`, `stage` (`expected` · `stock`; null for services), `qty_low_t` / `qty_high_t` / `qty_t` (tonnes, 2 decimals), `qty_per` (null · `week` · `month`), `capacity_text` (services, required for them), `months` smallint[] (1–12, 1 to 12 distinct values), `season_year` (2020–2100), `grade`, `certifications` text[] (≤ 10, each ≤ 80), `packing`, `link_page` (a public page key, `^[a-z0-9-]{1,40}$`), `notes` (internal), `status` (`draft` · `published` · `withdrawn`), `verified_by` / `verified_at` / `check_note`, `published_by` / `published_at`, `withdrawn_by` / `withdrawn_at` / `withdrawn_reason` | Check constraint **`lots_quantity_rule`**: produce and product lots have a stage; `expected` = `0 < qty_low_t ≤ qty_high_t` with `qty_t` null; `stock` = `qty_t > 0` with no range; services have no stage and no tonnes but a capacity text. RLS: select `mkt.lot.read`; insert `mkt.lot.create`; update `mkt.lot.update` or `mkt.lot.check` or `mkt.lot.publish` (the guard decides the step) |
| `mkt.lot_producers` | `lot_id`, `institution_id` (→ `inst.institutions`, FK), `share_t` (planned share in tonnes, optional), `note`; unique (lot, institution) among live rows | **Internal.** District and geography copied from the lot (`mkt.tg_inherit_parent`). The institution rule trigger `inst.tg_institution_ref('institution_id', 'mkt_producer')` (§4.5.1): live, same district, readable by the user, of a type with the link role **`mkt_producer`** (configuration, seeded for FPO, SHG, MS and VO). RLS: select `mkt.lot.read`; insert / update `mkt.lot.update` |
| `mkt.buyers` | `name` (required, unique per district among live rows), `buyer_type` (`trader` · `processor` · `retailer` · `exporter` · `institution` · `other`), `place`, `contact_phone`, `contact_email`, `website` (https), `notes`, masked columns; `data_class` default `restricted`, `geo_unit_id` always null (district level) | Staff-maintained registry of **organisations**. RLS: select `mkt.buyer.read`; insert / update `mkt.buyer.manage` |
| `mkt.enquiries` | `lot_id` (→ lots, null = commodity-level), `commodity_id` (required; copied from the lot), `buyer_id` (→ buyers, optional), `organisation`, `buyer_type`, `contact_name`, `contact_phone`, `contact_email` (phone or e-mail required), masked columns, `channel` (`phone` · `email` · `letter` · `visit` · `other`), `received_on` (not in the future), `quantity_t`, `delivery_place`, `preferred_from` / `preferred_to`, `quality_requirements`, `consent_at` (required: the buyer agreed that the DRDA keeps the contact for this enquiry), `buyer_checked_by` / `buyer_checked_at` / `buyer_check_note`, `stage`, `introduced_by` / `introduced_at`, `closed_at` / `closed_reason`, `notes`; `data_class` default `restricted`, `geo_unit_id` always null | District-level: only district-wide holders see enquiries (an APM does not). RLS: select `mkt.enquiry.read`; insert `mkt.enquiry.create`; update `mkt.enquiry.update` or `.match` or `.reveal` (the guard decides) |
| `mkt.lot_matches` | `enquiry_id`, `lot_id` (the lot the share comes from, optional, same district), `institution_id` (→ `inst.institutions`, rule trigger with `mkt_producer`), `qty_t`, `note`, `matched_by` / `matched_at` (from the session); unique (enquiry, institution) among live rows | **Several rows per enquiry** = a combined order. District copied from the enquiry. RLS: select `mkt.enquiry.read`; insert / update `mkt.enquiry.match`. Removed with a reason (`mkt_match_removed`) |

**Helpers** (schema `mkt`, not exposed): `mkt.district_id(code)`, `mkt.mask_phone(text)` / `mkt.mask_email(text)` / `mkt.mask_name(text)` (immutable, used by the generated columns), `mkt.public_lot_projection(…)` (the public column list), `mkt.tg_lot_guard()`, `mkt.tg_enquiry_guard()`, `mkt.tg_inherit_parent()`, `mkt.reveal_contact(kind, id)` (security definer, audited) and `mkt.record_history(kind, id)` (security definer: events of one lot or enquiry the caller may read, with changed column names only, never values).

**Staff functions** (schema `portal`, security invoker, `authenticated` only):

| Function | What it does |
|---|---|
| `mkt_overview(code)` | jsonb: district; lots by status (drafts to check, checked drafts, published, withdrawn); enquiries by stage; buyers and active commodities; reveal level. Rows are what the caller can see |
| `mkt_commodities(include_inactive)` · `mkt_save_commodity(…)` | The commodity register; save needs `mkt.commodity.manage` (state level) |
| `mkt_lots(code, id)` · `mkt_save_lot(…)` · `mkt_lot_step(code, id, step, note)` · `mkt_remove_lot(code, id, reason)` | Lots (with internal place and mandal, producer and enquiry counts, stamps with names); insert or update with the quantity rule; `check` · `uncheck` · `publish` · `withdraw` |
| `mkt_lot_producers(code, lot_id)` · `mkt_add_producer(…)` · `mkt_remove_producer(code, id, reason)` | The hidden producers of a lot |
| `mkt_lot_preview(code, id)` | The lot exactly as the public site would show it (same projection and reveal level), any status |
| `mkt_buyers(code, id)` · `mkt_save_buyer(…)` | Buyer registry (masked contact; an empty contact on save keeps the stored one) |
| `mkt_enquiries(code, id)` · `mkt_save_enquiry(…)` · `mkt_check_buyer(code, id, note)` | Enquiries (masked contact, lot code, commodity, match count); staff entry; the call-back check |
| `mkt_matches(code, enquiry_id)` · `mkt_add_match(…)` · `mkt_remove_match(code, id, reason)` | Producers matched to an enquiry |
| `mkt_introduce(code, enquiry_id, note)` · `mkt_set_stage(code, enquiry_id, stage, note)` | Introduced (reveal) and the later stages / closing |
| `mkt_reveal_contact(code, kind, id)` · `mkt_history(code, kind, id)` | Full contact of a buyer or enquiry (audited) · history of a lot or an enquiry from the audit log |

pgTAP: `supabase/tests/database/200_mkt_structure.test.sql` (structure, grants, ADR-19: `anon` has no access to `mkt`, the public functions return no producer, mandal or village column), `201_mkt_lots.test.sql` (RLS matrix role × district × action for lots and producers, quantity rule, check / publish separation, withdraw, edit rules), `202_mkt_enquiries.test.sql` (enquiries, buyers, contact columns and reveal, matching, no introduction without `mkt.enquiry.reveal` or without a match) and `203_mkt_public.test.sql` (published only, district only, reveal level, no producer names in any public result).

### 14.7 Support desk (`support`)

| Table | Purpose |
|---|---|
| `support.tickets` | Help requests from staff, CRPs and partners: category, routed owner, status, SLA, linked Knowledge Base article |
| `support.messages` | Conversation on a ticket, with attachments (private storage) |
