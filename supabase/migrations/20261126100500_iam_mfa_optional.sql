-- Two-step verification becomes optional for every role template (OPEN_DECISIONS #45, decided 26-Nov-2026 by the
-- project owner). Anyone may still turn it on from My account; once a user has a verified factor the portal asks
-- for the code at every sign-in (packages/auth needsTwoStep).
--
-- Only data changes here. The enforcement stays in place (ADR-23): any role whose mfa_required is set back to true
-- gives no permissions through authz.can / can_reach / can_anywhere / has_full_control / is_member until the
-- session is aal2. The roles_80_scopes trigger copies the new flag into authz.user_scopes.
-- No role key is named: the change applies to the state-level system templates as a whole.

update iam.roles
   set mfa_required = false
 where district_id is null
   and is_system
   and mfa_required;

comment on column iam.roles.mfa_required is 'Holders must complete two-step verification (TOTP, JWT aal2) before the role''s permissions apply. Configuration, never checked by role name (SECURITY_DESIGN §3). Off for every template since 26-Nov-2026 (OPEN_DECISIONS #45); two-step is then optional per user.';
