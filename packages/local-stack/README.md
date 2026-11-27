# @serp/local-stack: LOCAL DEVELOPMENT ONLY

Local stand-in for Supabase Auth + PostgREST, so the portal's whole flow runs and is tested on a machine without Docker
(ADR-22). **Never deployed:** it refuses to start unless `SERP_AUTH_MODE=local`, and whenever `VERCEL`, `VERCEL_ENV`,
`SERP_ENV=staging|production|preview` or `NODE_ENV=production` is present; `next build` replaces it with a stub; and
`pnpm bundle-scan` fails if its marker appears in the portal build output.

| Piece | File |
|---|---|
| Env guard + banner | `src/guard.ts` |
| File-backed PGlite with the real shim, migrations, seeds and `tools/db-harness/sql/local-auth.sql`; rebuilt when that SQL changes; per-request `role` + `request.jwt.claims` in one transaction; RPC by catalogue name | `src/database.ts` |
| Local auth provider: scrypt passwords, RFC 6238 TOTP via `otpauth` with a replay guard, server sessions + HMAC-signed httpOnly cookie, back-off from `core.settings`, reset links | `src/auth-provider.ts`, `src/crypto.ts` |
| Invitation job: account + `portal.accept_invitation` as service_role in one transaction | `src/invitations.ts` |
| Mail outbox (`<dataDir>/mail-outbox.jsonl`; nothing is sent) | `src/mail.ts` |
| Demo users (never in `supabase/seed`) | `src/demo-users.ts` |

## Running the portal locally

```sh
pnpm dev:local                                # http://localhost:3001, data in .local/portal-dev (git-ignored)
$env:SERP_LOCAL_RESET='1'; pnpm dev:local     # PowerShell: rebuild the local database and demo users
pnpm local:totp pd1                           # current TOTP code of a pre-enrolled demo user
```

Demo users. Passwords are random per database build and are in `.local/portal-dev/demo-credentials.json`, together
with the TOTP secrets (add one to an authenticator app, or use `pnpm local:totp <key>`).

| Key / email | Role | Two-step verification |
|---|---|---|
| `super@example.invalid` | Platform Super Admin (all districts, district chooser) | on (pre-enrolled) |
| `pd1@example.invalid` | Project Director, first pilot | on (pre-enrolled) |
| `pd2@example.invalid` | Project Director, second pilot | off; can turn it on in My account |
| `da1@example.invalid` | District Admin, first pilot (can invite) | on (pre-enrolled) |
| `dpm1@example.invalid` | DPM, first pilot | off |
| `apm1@example.invalid` | APM, one mandal of the first pilot | off |
| `ended1@example.invalid` | DPM whose assignment has ended | signs in, then "no access" |

Pilots and the APM's mandal come from the seeded configuration (status `pilot`, LGD order). Invitation and reset links
appear in `.local/portal-dev/mail-outbox.jsonl` and in the dev server console.

LOCAL ONLY samples on request (never in `supabase/seed`): `SERP_LOCAL_SAMPLE_LOTS=1` (buyer lots, `src/buyer-lots.ts`) and
`SERP_LOCAL_SAMPLE_PRODUCTS=1` (two published sample products and a draft, `src/products.ts`), both set by the public e2e run.

Tests: `pnpm --filter @serp/local-stack test` (guard refusal; the full stack against real RLS).
