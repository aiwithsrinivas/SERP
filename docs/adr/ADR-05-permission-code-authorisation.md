# ADR-05: Permission-code authorisation; roles are bundles

- **Status:** Proposed
- **Date:** Recorded as a file 25-Nov-2026. The decision itself dates from the ARCHITECTURE §12 log (undated).

## Context

Roles differ by district and change over time (custom district roles, partner users, viewers). Checks written against role names break whenever a role is renamed, cloned or adjusted.

## Decision

- **Permission** = an action on a module, e.g. `cbo.shg.update`, `field.report.verify`, `content.publish`. The catalogue is generated from module manifests (SECURITY_DESIGN §2.1).
- **Role** = a named bundle of permissions. State templates can be cloned and adjusted per district without code changes.
- **Assignment** = user + role, scoped to district, geography root, modules and a validity period. Effective scope is derived into `authz.user_scopes`.
- Code and policies check permission codes (`authz.can()`, `can()` in the UI), **never role names** (ARCHITECTURE §9, CLAUDE.md principle 3).
- Role **levels** limit delegation: a user may grant only roles with a lower level, within their own scope (ROLE_PERMISSION_MATRIX §1).

## Consequences

- New roles and district variants are data. The role × permission matrix is a generated reference (DOCUMENTATION_STRATEGY §1, item 7).
- Some powers are also *delegable* and need a delegation row as well as the permission (ADR-11, DATABASE_DESIGN §7.2).
- Tables: `iam.permissions`, `iam.roles`, `iam.role_permissions`, `iam.user_assignments`, plus `authz.*` functions (DATABASE_DESIGN §13, ARCHITECTURE §5.3).

## References

SECURITY_DESIGN §2 · ROLE_PERMISSION_MATRIX §1–§4 · ARCHITECTURE §5.3, §9
