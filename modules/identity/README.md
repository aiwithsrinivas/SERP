# Module: identity (`@serp/module-identity`)

Staff accounts, role assignments and invitations (ARCHITECTURE §6 row 3; PORTAL_SCREEN_INVENTORY §2 "Staff & Users").

| | |
|---|---|
| **Manifest** | `manifest.ts`: nav `identity.staff` (`/staff`, permission `iam.assignment.read`), `identity.invite` (`/staff/invite`, permission `iam.user.invite`) |
| **Tables** | `iam.profiles`, `iam.user_assignments`, `iam.invitations`, `iam.user_preferences` (DATABASE_DESIGN §3.2–3.3) |
| **RPC** | `portal.district_staff`, `portal.district_invitations`, `portal.invite_roles`, `portal.create_invitation`, `portal.revoke_invitation`; service-only `portal.invitation_preview`, `portal.accept_invitation` (ADR-22) |
| **Permissions** | `iam.assignment.read` (list), `iam.user.read` (names, emails, invitations), `iam.user.invite` (invite; also needs the delegated capability `user.manage` and a grantable role: `authz.can_invite`) |
| **Screens** | `apps/portal/src/app/(app)/d/[district]/staff/*`; public `/invite/[token]` |
| **helpKeys** | `portal.staff`, `portal.invite`, `auth.invitation` (KB: `docs/kb/auth-sign-in.*.md` §4) |
| **Events** | Row changes audited by `audit.tg_row_change` (token hash redacted). No outbox events yet (ADR-13 arrives with the integration hub). |
| **Tests** | pgTAP `100_rls_invitations`, `110_portal_rpc`; Playwright `e2e/invite.spec.ts`, `e2e/access.spec.ts` |

Rules: invite-only accounts; a user grants only roles below their own level, in their own scope; platform roles are never
granted by invitation; the acceptance path re-checks that the inviter may still invite.
