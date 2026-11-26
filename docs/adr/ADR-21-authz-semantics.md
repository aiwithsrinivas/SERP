# ADR-21: Authorisation semantics of the foundation (`authz.*`)

- **Status:** Accepted for Phase 1 (26-Nov-2026), as implemented in `supabase/migrations/20261125100200…100700`.
- **Date:** 26-Nov-2026
- **Builds on:** ADR-05 (permission codes), ADR-06 (ltree geography), ADR-11 (Super Admin and delegation)

## Context

SECURITY_DESIGN §2.2 sketches `authz.can(permission, district_id, geo_path)` but leaves open how the Super Admin is recognised without a role-name check, what a null path means, how parents of a scope are shown in drill-downs, and how validity windows and level-based grants are enforced in the database.

## Decision

| Topic | Rule |
|---|---|
| Super Admin | The reserved permission **`platform.full_control`**, held at state level (assignment `district_id` null, no geography scope). `authz.has_full_control()` checks the permission code, never a role key. Only the `platform_super_admin` template bundles it; no other role may bundle any `platform.*` code, and roles bundling one cannot be granted by anyone but the Super Admin. |
| `authz.can(p, d, path)` | True when the user holds `p` for district `d` (or state-wide) and `path` lies at or below one of their scope roots. A **null path means a district-level object**: only district-wide (or state) scopes match. |
| `authz.can_reach(p, d, path)` | Like `can`, but also true for **ancestors** of the user's scope roots, and for the district itself when `path` is null. Used only to **read** geography and district rows (an APM sees their mandal, its villages and the district node above them). Writes always use `can`. |
| Catalogues | Module, permission and role catalogues are readable by **members** (`authz.is_member()`: at least one valid scope). |
| Scopes | `authz.user_scopes` is derived by triggers on assignments, roles, bundles, permissions, profile status and geography paths. Suspended users have no scopes. Validity is checked at query time (`valid_from` inclusive, `valid_to` exclusive), so expiry needs no job. |
| Delegation | `authz.delegated(capability, district)` implements DATABASE_DESIGN §7.2 (district row wins, only `allow` passes, expired rows ignored, Super Admin always true). Policies combine it with `authz.can` (permission AND delegation). |
| Grants | `authz.can_grant_role`: target role level strictly lower than the granter's highest level in that district, district roles only in their own district. Role definitions (`can_define_role`) and bundles (`can_bundle_permission`) follow the same level rule, and a bundle may contain only permissions the editor holds district-wide. |
| Functions | All `authz` functions are `SECURITY DEFINER` with `search_path = ''`, fully qualified names and `operator(extensions.<@)` for ltree. Users can execute the check functions but not the refresh functions; the `authz` schema is not exposed through the API. |

## Consequences

- Policies stay one-liners and identical in shape for every future district table.
- Ancestor visibility is limited to navigation tables; business records keep strict `can` semantics.
- A user with only a partner role reads no catalogue until the partner portal defines partner access (OPEN_DECISIONS #38).
- Per-row function calls are acceptable at pilot scale; the 1M-row p95 target (ARCHITECTURE §11) must be load-tested on Supabase (planned, not done).

## References

SECURITY_DESIGN §2 · DATABASE_DESIGN §3.2, §7.2 · ROLE_PERMISSION_MATRIX §1, §4 · `supabase/tests/database/020_authz_functions.test.sql`
