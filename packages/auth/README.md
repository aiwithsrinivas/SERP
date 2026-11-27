# @serp/auth

Auth logic shared by both identity transports (ADR-22). No Next.js imports.

| Entry | What |
|---|---|
| `@serp/auth` | Zod schemas for every auth form (`signInSchema`; `passwordSchema`: 8+ characters, mirrors `supabase/config.toml`; `totpCodeSchema`, `resetCompleteSchema`, `inviteFormSchema`, `safeNextPath`); invitation tokens (`generateInviteToken`, `hashInviteToken`, `isInvitationExpired`); idle timeout (`effectiveIdleMinutes`, `isIdle`, `idleDecision`, signed activity cookie `signActivity` / `verifyActivity`); sign-in back-off (`lockSeconds`, `recordFailure`); access decisions over `portal.my_context()` (`accessDecision`, `needsTwoStep`, `landingPath`, `twoStepStatus`); `classifyDbError`; the `AuthProvider`, `InvitationService` and `CookieJar` interfaces |
| `@serp/auth/supabase` | `SupabaseAuthProvider`: the real path over a `@supabase/ssr` client (publishable key) |
| `@serp/auth/supabase/invite-job` | `server-only` invitation job with the secret-key admin client |
| `@serp/auth/supabase/user-admin-job` | `server-only` user-administration job (Add user, temporary password, end of the forced change) with the secret-key admin client |

Add user (ROLE_PERMISSION_MATRIX §1.3): `addUserFormSchema`, `userTargetSchema`, `userStatusFormSchema`, `generateTemporaryPassword` (16 characters from a 53-character unambiguous alphabet, about 91 bits, WebCrypto only), `accessDecision` kind `change_password`, `AuthProvider.changePassword` and the `UserAdminService` interface.

**Verification status:** the Supabase entries are type-checked and unit-tested with a mocked supabase-js client
(`test/supabase-path.test.ts`). They have **not** run against Supabase Auth.

Tests: `pnpm --filter @serp/auth test`.
