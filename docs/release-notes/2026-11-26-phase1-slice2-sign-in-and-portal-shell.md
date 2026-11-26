# Release note: Phase 1 slice 2, sign-in and the protected portal shell (0.2.0, local only)

- **Date:** 26-Nov-2026
- **Environment:** developer machine only. No hosted Supabase or Vercel project, no deployment, no remote migration,
  no secrets committed. The real Supabase path is built but **not verified** against Supabase (see "Not verified").

## What is in this release

**For staff (what it means)**
- Invite-only sign-in to the staff portal with email and password (at least 8 characters since 26 Nov 2026, OPEN_DECISIONS #44; with lower-case and capital
  letters and a digit). Repeated wrong passwords make you wait before trying again.
- Two-step verification with an authenticator app (TOTP) is **optional** for everyone since 26 Nov 2026
  (OPEN_DECISIONS #45; it was required for the Platform Super Admin, State Admin, District Admin and Project Director).
  Anyone can turn it on in My account. A role can be made to require it again by configuration, and the database then
  shows its holders nothing until the code step is done (ADR-23).
- Forgot-password links, invitation links (district, role and area shown before you accept), and sign-out.
- Automatic sign-out after inactivity: 30 minutes for the roles above, 2 hours for others (role configuration).
- A user whose assignment has ended is signed out and told they have no access.
- The district workspace `/d/{district}`: sidebar built from module manifests and filtered by your permissions (groups
  without permitted items disappear), collapsible rail remembered on your profile, top bar, district & role card with a
  district switcher for multi-district users, and on phones (≤ 760 px) a drawer and a bottom tab bar (Home + up to three
  permitted pages + Menu).
- Screens: district chooser; Dashboard (an honest empty state: no modules yet, no figures); District & geography
  (mandals, and villages of a mandal, limited to your area, from the LGD snapshot); Staff & users (assignments and
  invitations in your scope, Invite user, Withdraw); My account (profile, districts & roles, language, two-step status,
  sign out). Typing another district's or mandal's address shows "Access denied".
- తెలుగు / English everywhere; the choice is saved on your profile.

**For administrators**
- `iam.roles.mfa_required` and `iam.roles.idle_timeout_minutes` are configuration (ROLE_PERMISSION_MATRIX §1.1).
- Inviting needs `iam.user.invite` in the scope, the delegated capability `user.manage` and a role below your own level
  (ROLE_PERMISSION_MATRIX §1.2). Invitation links expire after `core.settings` `iam.invitation.ttl_hours` (72 h).

**For developers**
- Migrations `20261126100000…100400`: `core.settings` (+ `core.setting()`), MFA/idle columns and the aal2 rule in
  `authz.*` (ADR-23), `iam.invitations`, `iam.user_preferences`, schema `portal` (RPC surface, ADR-22).
- `supabase/config.toml`: `portal` exposed; password policy, refresh-token rotation, auth rate limits, MFA settings.
- Packages: `@serp/auth` (schemas, tokens, idle, back-off, decisions, Supabase provider + server-only invite job),
  `@serp/module-sdk`, `@serp/local-stack` (dev only), modules `core`, `geography`, `identity` with manifests.
- Local stand-in: `pnpm dev:local` (PGlite + local auth + demo users; refuses Vercel/staging/production; excluded from
  production builds and checked by `pnpm bundle-scan`).
- Tests: pgTAP `090_mfa_aal`, `100_rls_invitations`, `110_portal_rpc`; Vitest in `@serp/auth`, `@serp/module-sdk`,
  `@serp/local-stack`, `apps/portal`; Playwright + axe (`pnpm e2e`). Commands and results: root `README.md`.
- KB article `docs/kb/auth-sign-in.{en,te}.md` (helpKeys `auth.sign-in`, `auth.two-step`, `auth.invitation`).
- Decisions: ADR-22, ADR-23; OPEN_DECISIONS #39–#43 and assumption 24.

## Not verified

- **The Supabase path** (`SupabaseAuthProvider`, `@supabase/ssr` cookies and refresh in `proxy.ts`, supabase-js
  `.schema('portal').rpc`, the secret-key invitation job): type-checked and unit-tested with mocks only. It has never run
  against GoTrue/PostgREST. First check on Supabase local: sign-in, `aal` claim after `challengeAndVerify`, cookie
  chunking, `portal` schema exposure, the reset `?code=` flow, `auth.admin.createUser` + `accept_invitation`.
- Email delivery of invitations in production (OPEN_DECISIONS #39); breached-password check (#40); per-account back-off
  on the real path (#41).
- Idle timeout over a real 30 minutes (the mechanism is unit-tested and the missing-cookie path is e2e-tested).

## Not in this release

Host → district resolution on the public site; field app and phone OTP (#42); CI wiring; Storybook (gap: no stories
for the shell components yet); nonce-based CSP; Help Centre screens (the KB article is in `docs/kb/` with its helpKeys);
active-sessions / recent sign-ins cards on My account; state-level invitations (#43); command palette (⌘K), alerts bell
and pinned items (no features behind them yet).

## Telugu text

All new Telugu strings (portal and KB article) are a working translation **pending native-speaker review** by SERP / the
DRDAs.

## Fix found during review (26 Nov 2026)

- **Slow Geography page:** the mandal list took 12–22 s, so the phone-layout browser test failed when run on its own.
  - Cause: after the bulk load of 17,957 villages the database had no planner statistics, so the access-checked query re-read every geography row once per row (about 8.4 million buffer reads).
  - Fix: the generated geography seed (`tools/seed-gen`) now ends with `analyze geo.geo_units; analyze core.districts;`. A new check in `tools/db-harness/test/seeds-and-geography.test.ts` confirms the statistics exist after seeding.
  - Result: the query takes 0.1 s instead of 12 s; the page loads in 0.4–1.4 s instead of 15–22 s on the local stand-in.
- **The same applies to any future bulk import** (LGD sync batches, the Data Exchange Centre): run `analyze` on the target tables after the load.
