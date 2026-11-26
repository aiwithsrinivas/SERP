# ADR-23: Two-step verification is role configuration and is enforced in the database

- **Status:** Accepted for Phase 1 slice 2 (26-Nov-2026), as implemented in `supabase/migrations/20261126100100_iam_mfa_assurance.sql`.
- **Date:** 26-Nov-2026
- **Builds on:** ADR-05 (permission codes), ADR-21 (authz semantics)

## Context

SECURITY_DESIGN §3 makes TOTP mandatory for the Platform Super Admin, State Admin, District Admin and PD. Checking this
in the portal alone would make it UI security, and checking role names would break CLAUDE.md principle 3. Supabase Auth
records the assurance level of a session in the JWT (`aal1` after a password, `aal2` after a verified factor), which RLS
can read through `auth.jwt()`.

## Decision

| Topic | Rule |
|---|---|
| Configuration | `iam.roles.mfa_required` (boolean) and `iam.roles.idle_timeout_minutes` (5–1440). Seeded `true` / `30` for the four templates above, `false` / `120` for the rest (`supabase/seed/data/roles.json`). Districts' own roles carry their own values. |
| Derivation | `authz.refresh_user_scopes` copies the flag to `authz.user_scopes.mfa_required`; a change to a role re-derives its holders at once (existing trigger). |
| Enforcement | `authz.can`, `can_reach`, `can_anywhere`, `has_full_control` and `is_member` count a scope with `mfa_required` **only when `authz.session_is_aal2()`** (`auth.jwt() ->> 'aal' = 'aal2'`; a missing claim counts as aal1). Every policy and every `portal.*` function inherits this without change. |
| Mixed users | A user with an MFA role and a non-MFA role keeps the non-MFA permissions at aal1. |
| What still works at aal1 | Own rows that do not go through `authz.can`: the user's own profile and assignments, `portal.my_context()` (which reports `mfa_required`, `aal` and no districts), own preferences and locale. This is what the portal needs to send the user to `/mfa`. |
| Idle timeout | Effective limit = the lowest `idle_timeout_minutes` among active assignments (`portal.my_context().idle_timeout_minutes`), enforced by the portal proxy with a signed activity cookie (ADR-22). |
| Not role checks | Nothing in code compares a role key; the portal reads `mfa_required` from `my_context`. |

## Consequences

- Removing every UI check would still leave an aal1 session of a PD with no rows (pgTAP `090_mfa_aal`: matrix at aal1
  vs aal2, mixed users, configuration change).
- The existing RLS matrix now runs as verified (aal2) sessions; `tests.authenticate_as(user, aal)` defaults to `aal2`.
- `authz.delegated`, `max_role_level` and `can_grant_role` read assignments directly; they are always combined with
  `authz.can` in policies, so the rule still holds. Partner logins (SECURITY_DESIGN §2.4 "Partner users require MFA")
  use the same flag when the partner role gets permissions.
- On Supabase, AAL comes from GoTrue; the local stand-in sets the same claim (ADR-22). Supabase's own MFA enforcement
  options (e.g. requiring aal2 in a database hook) are not needed for this rule.

## Update 26-Nov-2026: two-step is optional (OPEN_DECISIONS #45)

The project owner made two-step verification optional for every role. Migration `20261126100500_iam_mfa_optional` sets
`iam.roles.mfa_required = false` on the system templates and the seed no longer sets it. The mechanism in this ADR is
unchanged and still tested (the pgTAP files turn the flag on inside their own transactions): setting the flag back to true
for a template makes its holders' permissions depend on an aal2 session again, with no code change. Users who turn two-step
on in My account are asked for the code at every sign-in by the portal (`needsTwoStep`).

## References

SECURITY_DESIGN §3 · DATABASE_DESIGN §3.3 · ROLE_PERMISSION_MATRIX §1 · `supabase/tests/database/090_mfa_aal.test.sql`
