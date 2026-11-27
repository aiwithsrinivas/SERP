# SECURITY DESIGN

| | |
|---|---|
| **Status** | Phase 0: proposed. Hosting, retention and privacy policies need approval by State IT and the data-governance authority. |
| **Baseline** | OWASP ASVS L2 · GIGW 3.0 security provisions · CERT-In guidelines · DPDP Act 2023 principles (minimisation, purpose limitation, consent where applicable) |

---

## 1. Defence layers

| Layer | Controls |
|---|---|
| **Edge** (Vercel + proxy) | Host allow-list (unknown host → 404). HTTPS only, with HSTS. Security headers: CSP, X-Frame-Options DENY, Referrer-Policy, Permissions-Policy. Rate limits on login, OTP, enquiry and "share your concern" endpoints. Bot protection (Turnstile or hCaptcha) on public forms. |
| **Server** (Next.js server components and actions) | Session validated on every request (`@supabase/ssr`, cookie-based, httpOnly, SameSite=Lax, Secure). District in the URL is checked against the user's assignments. Permission checked with `can()`. All inputs validated with Zod. The secret key is never imported into the app bundles (lint rule plus build check). |
| **Database** (mandatory) | RLS on every exposed table. `authz.*` security-definer functions in an unexposed schema. Minimal grants per role (`anon`, `authenticated`). No `security definer` views exposed. Storage RLS by path. |
| **Audit** | Append-only `audit.events` for row changes and privileged actions. Exports, imports, publishing and role grants are always logged. |

> **The rule:** if the UI and server checks were removed, a user should still be unable to read or change anything outside their scope. Phase 1 tests prove this.

---

## 2. Authorisation model

### 2.1 Concepts

- **Permission**: an action on a module, e.g. `cbo.shg.update`, `field.report.verify`, `content.publish`. The catalogue is generated from module manifests.
- **Role**: a named bundle of permissions. State templates (`project_director`, `crp`, …) can be cloned and adjusted per district **without code changes**.
- **Assignment**: a user plus a role, scoped to **district** (null = all districts, State users only), **geography root** (null = whole district), **modules** (optional) and a **validity period**. One user can hold several assignments, e.g. APM for two mandals.
- **Effective scope**: `authz.user_scopes(user_id, permission_code, district_id, scope_path)`. It is derived by trigger and used by every policy.

### 2.2 Core functions (sketch, not yet implemented)

```sql
-- In schema authz (NOT exposed through the API)
create function authz.can(p_permission text, p_district uuid, p_path ltree)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from authz.user_scopes s
    where s.user_id = (select auth.uid())
      and s.permission_code = p_permission
      and (s.district_id is null or s.district_id = p_district)
      and (s.scope_path  is null or p_path <@ s.scope_path)
  );
$$;
```

### 2.3 Standard policy pattern (every district table)

```sql
alter table cbo.shgs enable row level security;

create policy shg_select on cbo.shgs for select to authenticated
  using (authz.can('cbo.shg.read', district_id, geo_path));

create policy shg_insert on cbo.shgs for insert to authenticated
  with check (authz.can('cbo.shg.create', district_id, geo_path));

create policy shg_update on cbo.shgs for update to authenticated
  using      (authz.can('cbo.shg.update', district_id, geo_path))
  with check (authz.can('cbo.shg.update', district_id, geo_path));

-- no delete policy: soft delete via update; hard purge only through an approved admin RPC
```

The public site uses a separate, narrow policy on `anon`, and only on public tables:

```sql
create policy product_public_read on content.products for select to anon
  using (status = 'published');
```

### 2.4 Special cases

| Case | Handling |
|---|---|
| **Workflow transitions** | Never a direct `update` of status. Done through the `wf.transition(instance, to_state, comment)` RPC, which checks the transition permission from the workflow definition, the separation of duties (a submitter can't verify their own report) and the SLA. |
| **IFC consolidation** | An IFC Anchor can *read* CRP reports in their cluster path (`field.report.read`). They create their own report with `report_links`. They can never edit CRP reports. |
| **State users** | An assignment with `district_id = null` gives state-wide read. Writes on district records still require an explicit district assignment, unless the permission is a `state.*` one. |
| **Partner users** | RLS on `proj.assignments` rows whose assignee is the partner organisation (DATABASE_DESIGN §14.3): a partner user can read only items mapped to their organisation (active dates, mapped districts) and can only *insert* updates; stage and figures change only when the PD/DPM accepts the update. Partner logins require MFA and expire with the MoU. |
| **Geography master** | `geo.geo_units` has RLS too. Users see only their assigned districts' units, so dropdowns, imports, API and AI never list another district's mandals or villages. Records must reference geography from their own district (constraint + trigger). |
| **Institution links** | Parent, child and member institutions must be in the same district. Enforced in the database. |
| **Cross-district** | Impossible by default. Explicit multi-district assignments are audited and shown in the UI ("You are viewing Manyam"). |
| **Public data** | `analytics.published_figures`, `content.*` with `status = 'published'`. Public queries always filter by the district resolved from the hostname. |
| **Service jobs** | Edge Functions use the secret key only for: user invitations and user administration (`auth.admin`: Add user, temporary passwords; §3), scheduled indicator rollups and notification delivery. Each job writes an audit event. The user-administration job runs only after a `portal.*` function has decided the request as the administrator (RLS); until an Edge Function host exists it is a `server-only` module of the portal (`@serp/auth/supabase/user-admin-job`), so the portal server needs `SUPABASE_SECRET_KEY` (OPEN_DECISIONS #198). |

---

## 3. Authentication

| Item | Proposal |
|---|---|
| Provider | Supabase Auth |
| Staff login | Email + password. **TOTP two-step verification is optional for every user** (OPEN_DECISIONS #45, 26-Nov-2026; it was mandatory for State Admin, District Admin, PD and Platform Super Admin). Anyone can turn it on in My account, and is then asked for a code at every sign-in. Re-requiring it for a role is a data change (`iam.roles.mfa_required`), enforced in the database (ADR-23) |
| Field staff (CRP / IFC) | Phone OTP *or* issued username + PIN. Needs a decision: SMS OTP requires an approved SMS gateway with DLT template registration (OPEN_DECISIONS #3) |
| Account creation | No public sign-up. **Add user** (primary since 29-Nov-2026): a District Admin, State Admin or the Super Admin creates the account within their scope and grantable roles (ROLE_PERMISSION_MATRIX §1.3) with a temporary password. **Invite by email** (secondary; needs the email provider, OPEN_DECISIONS #39): the person sets their own password from the link. |
| Temporary passwords and the forced change | Generated on the server (`generateTemporaryPassword`: 16 characters from a 53-character alphabet without look-alikes, about 91 bits, WebCrypto only), sent once to Supabase Auth (`auth.admin.createUser` / `updateUserById`) and shown **once** to the administrator with a copy button and a hand-over warning (in person or by phone, never by email or chat). Never stored in our database, never logged, never in a URL; the screen state is not sent back to the server. `iam.profiles.must_change_password` marks the account: the database derives **no permission** for it (DATABASE_DESIGN §3.4) and the portal sends every request to `/password` until the user sets their own password with their own session; an account that already has a TOTP factor (reset) answers the code first. Then the usual two-step verification rules apply (enrolment for a role that requires it). Reset password and deactivation: `authz.can_update_profile`, never one's own account. Every step is audited (`user_create`, `password_reset`, `password_change`, `user_deactivate`, `user_reactivate`) without password values. If any step of Add user fails, the Auth account is deleted again and the request withdrawn (no half-created account). Open: expiry of an unused temporary password (#191), session revocation on the hosted path (#196) |
| Sessions | httpOnly cookies on `portal.[domain]` only. The public site has no session. Idle timeout 30 min for portal admin roles; longer refresh for field devices with device binding (Phase 8). |
| Redirect URLs | Allow-list: `https://portal.[domain]/**`, staging and preview patterns, `http://localhost:3001/**` for local |
| Off-boarding | Ending an assignment (`valid_to`) revokes its scopes immediately (trigger), and the session is revoked on the next request |
| Password policy | Minimum 8 characters with lower-case, capital letters and a digit (OWASP ASVS 5.0 V6.2.1; OPEN_DECISIONS #44), breached-password check, lockout with back-off. TOTP two-step verification is optional (#45) |
| **As built (Phase 1 slice 2)** | MFA is `iam.roles.mfa_required` (data) and is enforced in `authz.*` with the JWT `aal` claim: an aal1 session of an MFA role gets no rows (ADR-23). Idle timeout = lowest `iam.roles.idle_timeout_minutes` among active assignments, enforced by a signed activity cookie in the portal proxy. Invitations: `iam.invitations` (SHA-256 token hash, expiry from `core.settings`), accepted only by the server-only job. The portal reads and writes only through `portal.*` functions; a local stand-in runs the same functions for development and cannot be deployed (ADR-22). Open: email provider (#39), breached-password check (#40), per-account back-off on Supabase (#41) |

---

## 4. Storage

| Bucket | Access | Path convention |
|---|---|---|
| `public-media` | Public read. Write only by `content.publish` users. | `d/{district_code}/content/{yyyy}/{uuid}.{ext}` |
| `field-evidence` | Private. Signed URLs (5-minute expiry) for the uploader and holders of `field.evidence.read` over the place (storage policies call `authz.field_evidence_object`, the same rule as the row RLS; DATABASE_DESIGN §8.2). JPEG, PNG, WebP, PDF; 4 MiB. Image metadata (EXIF) removed on upload. | `district/{district_code}/field/{yyyy}/{mm}/{evidence_id}.{ext}` (set by the database; OPEN_DECISIONS #247) |
| `imports` | Private. Uploader and data-exchange admins only. Auto-delete after 90 days (confirm). | `d/{district_id}/imports/{batch_id}/{file}` |
| `exports` | Private. Requester only. Expires after 24 h. | `d/{district_id}/exports/{user_id}/{uuid}.xlsx` |

Storage RLS parses the district from the path and checks it with `authz.can`. Uploads are checked for MIME type and size, and their EXIF location is stripped from **public** images (kept in private evidence only when consented). Malware scanning is required before any import file is parsed (open: provider).

---

## 5. Threat model (STRIDE summary)

| Threat | Example | Mitigation |
|---|---|---|
| **Spoofing** | Stolen CRP phone used to submit fake reports | Device binding, PIN on the app, GPS/time evidence metadata, verifier review, anomaly flags (many reports from one device in a short window) |
| **Tampering** | Editing an approved figure after publication | Published figures are immutable snapshots. Approved records are locked (edit requires reopening the workflow). Audit diff. |
| **Tampering** | Import overwriting official records | Staging plus conflict detection. No silent overwrite. Rollback window. |
| **Repudiation** | "I never approved that" | Workflow events with actor and time, audit log, MFA for approvers |
| **Information disclosure** | Vizianagaram user reads Manyam data | RLS with `district_id`, pgTAP cross-district tests in CI |
| **Information disclosure** | Member PII in exports or on the public site | Data classification, export permission, masking, no PII on public pages without consent, CSV injection escaping |
| **Information disclosure** | Evidence photo URLs guessed | Private bucket, signed short-lived URLs, UUID paths |
| **Information disclosure** | Host-header trick shows another district's public data | Host allow-list. District resolved server-side, never from query params. |
| **Denial of service** | Enquiry or concern form flooding | Rate limit, captcha, queue |
| **Elevation of privilege** | District Admin grants themselves State Admin | A role can only grant roles at or below its own level, within its own scope (checked in the grant RPC). Every grant is audited and notified. |
| **Elevation of privilege** | Secret key leaked from the client bundle | Server-only module boundary, build-time scan for `sb_secret_` / `service_role` in client chunks, key rotation runbook |
| **Supply chain** | Malicious npm package | Lockfile, `pnpm audit` in CI, Renovate with review, minimal dependencies |

---

## 6. Data classification and privacy

| Class | Examples | Rules |
|---|---|---|
| `public` | Published figures, approved content, product listings | May appear on public sites |
| `internal` | SHG/VO records, targets, scheme progress | Authenticated users in scope |
| `restricted` | Member names, phone numbers, farmer land details | In scope **and** a module permission. Masked in lists, revealed on the detail page with an audit event. |
| `sensitive` | Health (FNHW) individual data, social category, disability, GPS of homes | Collected only if a form is approved for it. Field-level access. Excluded from exports by default. |

**Not stored in the pilot:** Aadhaar numbers, bank account numbers, biometric data. If SERP mandates linkage, store only a reference token or masked value (decision needed).

**Retention (to confirm):** operational records for the scheme lifetime plus 5 years · audit 5+ years · import files 90 days · exports 24 h · rejected drafts 1 year.

---

## 7. APIs, webhooks, MCP and AI (summary)

Full design: [PLATFORM_CONTROL_INTEGRATIONS_AI](PLATFORM_CONTROL_INTEGRATIONS_AI.md).

| Surface | Key controls |
|---|---|
| REST API / MCP server | Service-principal identities with role assignments, so **RLS applies**. Hashed keys or OAuth client-credentials, expiry, IP allow-list, per-client rate limits, idempotency keys, audit of every call. |
| Webhooks out | Outbox pattern, HMAC-SHA256 signatures with timestamp and replay window, minimal payloads (IDs), rotating secrets, delivery logs |
| Webhooks in | Per-integration URL and secret, signature verification, staged processing (never direct writes to official records) |
| Connectors / external MCP | Registered only by the Super Admin (or delegated) with an approval reference. Credentials in an encrypted vault. Allowed data classes per connector. |
| AI Studio | Runs as the user (or a narrower service principal). PII redaction by data class. Write tools always need human approval. Budgets. Full run logs. State IT approval before non-public data leaves the platform. |
| Logs | Application, auth, API, webhook and AI logs retained **≥ 180 days in India** (CERT-In) |

## 8. Mandatory tests

| Test | Tool | When |
|---|---|---|
| RLS matrix: every role × every district table × {select, insert, update} × {own district, other district, out-of-scope geography} | pgTAP | Every PR touching migrations |
| `rls-lint`: every table with `district_id` has RLS enabled and policies | custom script | Every PR |
| Secret-key leak scan in client bundles | build step | Every build |
| Auth flows: invite, login, MFA, expiry, off-boarding | Playwright | Nightly + release |
| Role-based UI: each role sees only permitted navigation | Playwright fixtures per role | Release |
| Dependency vulnerabilities | `pnpm audit` / Renovate | Daily |
| Penetration test | Third party / CERT-In empanelled auditor | Before production (needed for gov hosting) |
| Restore drill | Backup → restore to staging | Before go-live, then quarterly |
