# ADR-22: One RPC surface for the portal, two transports (Supabase and a local stand-in)

- **Status:** Accepted for Phase 1 slice 2 (26-Nov-2026). Revisit when Docker / Supabase local or a hosted dev project exists.
- **Date:** 26-Nov-2026
- **Builds on:** ADR-10 (portable hosting), ADR-20 (PGlite for local database tests), ADR-21 (authz semantics)

## Context

The portal needs sign-in, two-step verification (TOTP), password reset, invitations and a protected shell. The design
(SECURITY_DESIGN §3, ARCHITECTURE §9) uses Supabase Auth with `@supabase/ssr` cookie sessions and PostgREST. Neither
GoTrue nor PostgREST can run on the development machine (no Docker, ADR-20), and creating a hosted project is not
authorised (CLAUDE.md "Deployment restrictions"). Building the screens against mocks only would leave the most
security-relevant part of the slice (who sees which rows) untested; building them against a bespoke local backend
would let the two paths drift.

## Decision

1. **The portal's only data surface is SQL functions in schema `portal`** (migration `20261126100400_portal_rpc.sql`,
   DATABASE_DESIGN §3.3): `my_context()`, `district_geo`, `geo_unit`, `district_staff`, `district_invitations`,
   `invite_roles`, `create_invitation`, `revoke_invitation`, `set_my_preferences`, `set_my_locale`, and the service-only
   `invitation_preview` and `accept_invitation`. All but `my_context` (own data) and the two service-only functions are
   `SECURITY INVOKER`, so RLS decides every row. The schema is exposed through the API (`supabase/config.toml`
   `[api].schemas` now includes `"portal"`). One catalogue (`@serp/db` `portalRpc`: names, argument names, result
   kinds) and one set of Zod result schemas are shared by both transports.
2. **Real path (production):** `apps/portal/src/server/supabase.ts` creates the `@supabase/ssr` server client with the
   publishable key and calls `.schema('portal').rpc(name, args)`; `@serp/auth/supabase` (`SupabaseAuthProvider`) wraps
   `supabase.auth` sign-in, MFA (`enroll`, `challengeAndVerify`, `getAuthenticatorAssuranceLevel`, `listFactors`) and
   reset (`resetPasswordForEmail`, `exchangeCodeForSession`, `updateUser`). The secret key appears only in the
   server-only invitation job (`@serp/auth/supabase/invite-job`: `auth.admin.createUser` → `portal.accept_invitation`
   as service role → `auth.admin.deleteUser` on failure). Its deployment target is a Supabase Edge Function or another
   server-only job. **This path is type-checked and unit-tested with a mocked supabase-js client only; it has never run
   against Supabase Auth.**
3. **Local stand-in (development and tests only):** `@serp/local-stack`
   - an in-process, file-backed PGlite database (`.local/<dir>/pgdata`) built from the same shim, migrations and seeds
     (+ `tools/db-harness/sql/local-auth.sql`), rebuilt automatically when that SQL changes;
   - a local auth provider with the same `AuthProvider` contract: scrypt password hashes (`node:crypto`), RFC 6238
     TOTP via `otpauth` with replay protection, server-side sessions with an httpOnly, SameSite=Lax cookie holding only
     an HMAC-signed session id, back-off from `core.settings` `auth.signin.backoff`, reset links and invitations written
     to a local mail outbox file;
   - every request runs in one transaction with `set_config('role', 'authenticated')` and
     `request.jwt.claims = {sub, role, aal, email, session_id}`, exactly as PostgREST does, so the real RLS and the
     ADR-23 aal2 rule apply;
   - local demo users are created only here (never in `supabase/seed`), with pilots and the APM's mandal taken from the
     seeded configuration; passwords are random per build and written to the git-ignored `demo-credentials.json`.
4. **The stand-in cannot reach production:**
   - it refuses to start unless `SERP_AUTH_MODE=local`, and refuses when `VERCEL` or `VERCEL_ENV` is set, `SERP_ENV` is
     staging/production/preview or `NODE_ENV` is production (`guard.ts`, Vitest);
   - it prints a banner on start and the portal shows a "development mode" strip on every page;
   - `next build` aliases `@serp/local-stack` to a stub that throws (`next.config.ts`);
   - `pnpm bundle-scan` fails if the stand-in's marker or `local_auth.*` appears anywhere in the portal build output.
5. **Shared mechanisms are not duplicated:** the idle timeout (signed activity cookie checked by `proxy.ts`), the
   invitation token (random 256 bits, SHA-256 stored), the Zod schemas and the access decisions (`@serp/auth`) are the
   same for both transports.

## Consequences

- The whole flow (login, MFA enrol/challenge, reset, invite → accept → sign in, off-boarding, scope checks) runs and is
  tested on this machine with real SQL, real RLS and a real browser (Playwright), and both transports call the same
  functions with the same identity.
- What the stand-in cannot show: GoTrue behaviour (JWT issuing and refresh, rate limits, email templates, leaked-password
  protection, factor limits), PostgREST exposure and grants over HTTP, cookie chunking of `@supabase/ssr`, and the Edge
  Function deployment of the invitation job. These are the first things to verify on Supabase local or a hosted dev
  project (release note "Not verified").
- Sign-in back-off differs: the stand-in uses `auth.signin.backoff`; Supabase uses its per-IP `[auth.rate_limit]`.
  A per-account limit on the real path is open (OPEN_DECISIONS #41).
- Writes also go through `portal.*` functions, so new screens add a function (security invoker), its pgTAP tests and a
  catalogue entry, not ad-hoc table access.

## References

SECURITY_DESIGN §2–3 · DATABASE_DESIGN §3.3 · ADR-20 · ADR-23 · `packages/local-stack/README.md` · `packages/auth/README.md`
