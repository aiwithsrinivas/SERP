# ADR-11: Platform Super Admin has full control; State and District Admins get delegated capabilities

- **Status:** Proposed (owner request)
- **Date:** Recorded as a file 25-Nov-2026. The decision itself dates from the ARCHITECTURE §12 log (undated).

## Context

The owner asked that the Platform Super Admin control everything: districts, modules, roles, users, data, integrations and AI. SERP's State Admin and each district's admin still need to manage their own areas without asking for every change.

## Decision

- Three tiers: Super Admin → State Admin → District Admin → district users (PLATFORM_CONTROL_INTEGRATIONS_AI §1).
- The Super Admin can create, edit, enable, disable and delete every platform object (§1.1).
- What State and District Admins may manage comes from **delegation policies** set by the Super Admin, stored in `core.delegation_policies` (table and check order: DATABASE_DESIGN §7.2). Nothing is hard-coded.
- Safety nets without restricting control: recycle bin (30 days), typed confirmation for destructive actions, complete audit, read-only "view as user", mandatory hardware-key or TOTP MFA, two named Super Admin accounts.

## Consequences

- Any admin power not delegated stays with the Super Admin. Delegated fields show read-only with "Set by Super Admin" to other roles.
- A governance switch (`super_admin.business_data_write = request_only`) can limit the vendor's Super Admin to requests if SERP or State IT asks; the default is full control.
- Every Super Admin action is audited and cannot be edited.

## References

PLATFORM_CONTROL_INTEGRATIONS_AI §1 · DATABASE_DESIGN §7.2 · CLAUDE.md principle 9
