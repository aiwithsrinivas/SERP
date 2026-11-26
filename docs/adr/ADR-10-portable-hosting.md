# ADR-10: No Supabase-Cloud-only features in critical paths

- **Status:** Proposed
- **Date:** Recorded as a file 25-Nov-2026. The decision itself dates from the ARCHITECTURE §12 log (undated).

## Context

Production hosting and data residency are not yet decided: Supabase Cloud (Mumbai) or self-hosted Supabase/PostgreSQL on a MeitY-empanelled cloud or the AP State Data Centre (OPEN_DECISIONS #2). Government hosting rules may require an approved setup in India (GOVERNMENT_COMPLIANCE §1).

## Decision

Critical paths must not depend on features available only in Supabase Cloud, so the platform can move to a self-hosted Supabase or plain PostgreSQL stack (State Data Centre or empanelled cloud) without redesign. Dev, staging and demo run on Supabase Cloud Mumbai meanwhile.

## Consequences

- Security, data and jobs are built on portable PostgreSQL features: RLS, `ltree`, `pg_cron`, triggers, SQL functions.
- Production follows the State IT decision (OPEN_DECISIONS #2) without an architecture change.
- The docs do not yet list which Supabase features count as "cloud-only". That list should be written when State IT decides on hosting.

## References

OPEN_DECISIONS #2 · GOVERNMENT_COMPLIANCE §1 (Hosting) · ARCHITECTURE §3
