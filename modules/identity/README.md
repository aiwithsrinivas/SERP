# Module: identity (`@serp/module-identity`)

Staff accounts, role assignments, Add user and invitations (ARCHITECTURE §6 row 3; PORTAL_SCREEN_INVENTORY §2 "Staff & Users").

| | |
|---|---|
| **Manifest** | `manifest.ts`: nav `identity.staff` (`/staff`, permission `iam.assignment.read`), `identity.add_user` (`/staff/new`, permission `iam.user.invite`; replaces the former `identity.invite` menu entry, the invite screen stays at `/staff/invite`) |
| **Tables** | `iam.profiles` (with `must_change_password`, `temporary_password_at`, `office_phone`), `iam.user_assignments`, `iam.invitations`, `iam.user_preferences` (DATABASE_DESIGN §3.2–3.4) |
| **RPC** | `portal.district_staff`, `portal.district_invitations`, `portal.invite_roles`, `portal.create_invitation`, `portal.revoke_invitation`, `portal.add_user_begin`, `portal.reset_user_password`, `portal.set_user_status`, `portal.district_user`, `portal.district_user_controls`; service-only `portal.invitation_preview`, `portal.accept_invitation`, `portal.add_user_complete`, `portal.password_changed` (ADR-22) |
| **Server-only jobs** | `@serp/auth/supabase/invite-job`, `@serp/auth/supabase/user-admin-job` (secret key; SECURITY_DESIGN §2.4); local stand-ins in `@serp/local-stack` |
| **Permissions** | `iam.assignment.read` (list), `iam.user.read` (names, emails, invitations), `iam.user.invite` (add user and invite; also needs the delegated capability `user.manage` and a grantable role: `authz.can_invite`), `iam.user.update` (reset password, deactivate / reactivate: `authz.can_update_profile`) |
| **Screens** | `apps/portal/src/app/(app)/d/[district]/staff/*` (list, `new`, `invite`, `users/[userId]`); public `/invite/[token]`; `/password` (forced change) |
| **helpKeys** | `portal.staff`, `portal.add-user`, `portal.invite`, `auth.invitation`, `auth.temporary-password` (KB: `docs/kb/add-user.*.md`, `docs/kb/auth-sign-in.*.md` §4) |
| **Events** | Row changes audited by `audit.tg_row_change` (token hash redacted); app events `user_create`, `password_reset`, `password_change`, `user_deactivate`, `user_reactivate` (no password values). No outbox events yet (ADR-13 arrives with the integration hub). |
| **Tests** | pgTAP `100_rls_invitations`, `110_portal_rpc`, `230_add_user`; Vitest `packages/auth/test/add-user.test.ts`, `apps/portal/test/add-user.test.ts`, `packages/local-stack/test/stack.test.ts`; Playwright `e2e/users.spec.ts`, `e2e/invite.spec.ts`, `e2e/access.spec.ts` |

Rules: no public sign-up; a user grants only roles below their own level, in their own scope; platform roles are never
granted by invitation or Add user; the completion paths re-check that the administrator may still add users. A temporary
password is shown once, never stored or logged, and the account holds no permission until the person sets their own.
