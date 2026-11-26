# ADR-04: Portal district in the URL (/d/{code})

- **Status:** Proposed
- **Date:** Recorded as a file 25-Nov-2026. The decision itself dates from the ARCHITECTURE §12 log (undated).

## Context

The staff portal is one app at `portal.[domain]`. State users work across districts, and district staff may hold assignments in more than one.

## Decision

- Portal routes are `portal.[domain]/d/{district-code}/…`. The district segment is validated against the user's assignments on every request (ARCHITECTURE §4.3).
- A user with one district is redirected there automatically; the district switcher appears only for users with more than one.
- The field app takes the district from the user's assignments (chosen at login when there is more than one).

## Consequences

- Links are shareable and unambiguous, and a state user can open two districts in two tabs (the reasons given in ARCHITECTURE §4.3).
- Server-side checks and RLS both enforce the district, so editing the URL to another district gives an access-denied state, not data.

## References

ARCHITECTURE §4.3 · SECURITY_DESIGN §1 (server layer)
