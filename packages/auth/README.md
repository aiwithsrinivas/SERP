# @serp/auth

Auth logic shared by both identity transports (ADR-22). No Next.js imports.

| Entry | What |
|---|---|
| `@serp/auth` | Zod schemas for every auth form (`signInSchema`; `passwordSchema`: 12+ characters, mirrors `supabase/config.toml`; `totpCodeSchema`, `resetCompleteSchema`, `inviteFormSchema`, `safeNextPath`); invitation tokens (`generateInviteToken`, `hashInviteToken`, `isInvitationExpired`); idle timeout (`effectiveIdleMinutes`, `isIdle`, `idleDecision`, signed activity cookie `signActivity` / `verifyActivity`); sign-in back-off (`lockSeconds`, `recordFailure`); access decisions over `portal.my_context()` (`accessDecision`, `needsTwoStep`, `landingPath`, `twoStepStatus`); `classifyDbError`; the `AuthProvider`, `InvitationService` and `CookieJar` interfaces |
| `@serp/auth/supabase` | `SupabaseAuthProvider`: the real path over a `@supabase/ssr` client (publishable key) |
| `@serp/auth/supabase/invite-job` | `server-only` invitation job with the secret-key admin client |

**Verification status:** the Supabase entries are type-checked and unit-tested with a mocked supabase-js client
(`test/supabase-path.test.ts`). They have **not** run against Supabase Auth.

Tests: `pnpm --filter @serp/auth test`.
