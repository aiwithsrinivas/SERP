# ADR-01: Modular monolith in a pnpm/Turborepo monorepo

- **Status:** Proposed
- **Date:** Recorded as a file 25-Nov-2026. The decision itself dates from the ARCHITECTURE §12 log (undated).

## Context

The platform has three channels (public sites, staff portal, field app) on one backend, around 30 business domains (ARCHITECTURE §6), and must onboard districts without code changes. Domains need clear ownership without the cost of running separate services.

## Decision

- One repository: `apps/*` (public-web, portal, api, docs, field-app), `modules/*` (one package per business domain) and `packages/*` (platform engines) (ARCHITECTURE §10).
- **Apps compose modules.** Apps hold routing, layout and the shell; modules own their screens, server actions, queries, forms, indicators and public sections. Engines know nothing about specific schemes (ARCHITECTURE §5.1).
- A module may depend only on engines and on modules listed in its manifest's `dependsOn`. Circular dependencies fail the build.
- Every module exports a `manifest.ts`. Menus, permission catalogue, widget palettes, public sections, events and the module registry are built from manifests (ARCHITECTURE §5.2).
- Tooling: pnpm workspaces + Turborepo, chosen in the docs for strict dependency isolation, build caching and native Vercel support (ARCHITECTURE §10).

## Consequences

- One deployable per app, not per domain. Modules are enabled per district in `core.district_modules`.
- Module boundaries are enforced by the build (dependency rules), not by network separation.
- The docs do not compare this with microservices; the record captures the choice and the stated tooling reasons only.

## References

ARCHITECTURE §5.1, §5.2, §10
