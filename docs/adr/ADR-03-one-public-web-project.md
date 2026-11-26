# ADR-03: One public-web project for all districts (host-resolved)

- **Status:** Proposed. Changes an earlier plan for per-district Vercel projects.
- **Date:** Recorded as a file 25-Nov-2026. The decision itself dates from the ARCHITECTURE §12 log (undated).

## Context

Each district has a public site at `<district>.[domain]`. With 28 districts, a project per district would mean 28 deployments to create, configure and keep in step.

## Decision

- **One** Vercel project, `district-public-web`, with every district's domain attached (ARCHITECTURE §3).
- The district is resolved from the request **hostname** via `core.district_domains`, with host headers checked against an allow-list. An unknown or suspended host returns 404, never a "default district" (ARCHITECTURE §4.3).
- Public-web uses the publishable key only and reads published rows; no secret key is ever in public-web.

## Consequences

- Adding a district means attaching a domain and a DNS record, not creating a project (ARCHITECTURE §4.4, step 8).
- All districts share one release of the public site; district differences are configuration (site design, content, modules), not code (DESIGN_DIRECTION §4.4).
- Even if public-web were compromised, RLS allows only reading published rows.
- The earlier per-district naming is no longer described in the docs; this record notes only that it was replaced.

## References

ARCHITECTURE §3, §4.3, §4.4 · IMPLEMENTATION_ROADMAP (Vercel projects)
