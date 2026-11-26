# ADR-02: Shared-schema multi-tenancy with district_id + RLS

- **Status:** Proposed
- **Date:** Recorded as a file 25-Nov-2026. The decision itself dates from the ARCHITECTURE §12 log (undated).

## Context

The platform serves 28 districts, starting with two pilots. Each district must see only its own data, and SERP needs state-level roll-ups across districts.

## Decision

Options considered (ARCHITECTURE §4.1):

| Option | Verdict |
|---|---|
| Separate database per district | Rejected: 28 migrations, 28 backups, no state-level roll-ups |
| Separate schema per district | Rejected: migration fan-out and RLS complexity |
| **Shared schema + `district_id` + RLS** | **Chosen:** simplest to operate, scales to 28 districts, state roll-ups are straightforward |

Every district-owned row carries `district_id` and `geo_path`. Row Level Security on every exposed table enforces district, geography and permission rules through `authz.can(permission, district_id, geo_path)` (SECURITY_DESIGN §2).

## Consequences

- A district is a row in `core.districts`, never a copy of the code or database. Onboarding needs no new deployment or database (ARCHITECTURE §4.4).
- **The database is the security boundary.** If UI and server checks were removed, a user still could not read or change anything outside their scope (SECURITY_DESIGN §1). This is proven by the pgTAP RLS matrix and `tools/rls-lint` on every PR (SECURITY_DESIGN §8).
- A missing policy is a cross-district data leak, so RLS coverage is a blocking CI gate (ADR-16).
- Deletes are soft (an update), so district tables have select, insert and update policies and no delete policy. A hard purge goes only through an approved admin RPC (SECURITY_DESIGN §2.3, ARCHITECTURE §9, CLAUDE.md).

## References

ARCHITECTURE §4, §9 · SECURITY_DESIGN §1–§2, §8 · DATABASE_DESIGN §2
