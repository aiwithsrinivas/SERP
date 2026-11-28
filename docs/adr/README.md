# Architecture decision records

One file per significant decision: `ADR-NN-title.md` (DOCUMENTATION_STRATEGY §2). Each has Status, Date, Context, Decision, Consequences and References. A decision that changes later gets a new ADR that supersedes the old one, which is never edited away.

| ID | Decision | Status | Record |
|---|---|---|---|
| ADR-01 | Modular monolith in a pnpm/Turborepo monorepo | Proposed | [ADR-01](ADR-01-modular-monolith.md) |
| ADR-02 | Shared-schema multi-tenancy with `district_id` + RLS | Proposed | [ADR-02](ADR-02-shared-schema-tenancy.md) |
| ADR-03 | One public-web project for all districts (host-resolved) | Proposed | [ADR-03](ADR-03-one-public-web-project.md) |
| ADR-04 | Portal district in the URL (`/d/{code}`) | Proposed | [ADR-04](ADR-04-district-in-portal-url.md) |
| ADR-05 | Permission-code authorisation; roles are bundles | Proposed | [ADR-05](ADR-05-permission-code-authorisation.md) |
| ADR-06 | Geography as an `ltree` hierarchy, RLS by path prefix | Proposed | [ADR-06](ADR-06-ltree-geography.md) |
| ADR-07 | Generic Intervention Model for target/achievement schemes | Superseded by ADR-17 | [ADR-07](ADR-07-generic-intervention-model.md) |
| ADR-08 | Trust ladder plus immutable published snapshots | Proposed | [ADR-08](ADR-08-trust-ladder.md) |
| ADR-09 | Field interface: PWA in the pilot, native app in Phase 8 | Proposed (OPEN_DECISIONS #4) | [ADR-09](ADR-09-pwa-then-native.md) |
| ADR-10 | No Supabase-Cloud-only features in critical paths | Proposed | [ADR-10](ADR-10-portable-hosting.md) |
| ADR-11 | Super Admin has full control; other admins get delegated capabilities (`core.delegation_policies`, DATABASE_DESIGN §7.2) | Proposed | [ADR-11](ADR-11-super-admin-and-delegation.md) |
| ADR-12 | Separate `apps/api` for REST, webhooks and MCP | Proposed | [ADR-12](ADR-12-separate-api-app.md) |
| ADR-13 | Transactional outbox for events | Proposed | [ADR-13](ADR-13-transactional-outbox.md) |
| ADR-14 | AI Studio behind an `AgentRuntime` interface | Proposed (data governance) | [ADR-14](ADR-14-agent-runtime.md) |
| ADR-15 | Docs-as-code with generated references | Proposed | [ADR-15](ADR-15-docs-as-code.md) |
| ADR-16 | Compliance gates in CI from the first commit | Proposed | [ADR-16](ADR-16-compliance-gates-in-ci.md) |
| ADR-17 | Project lifecycle spine | Accepted (25-Nov-2026) | [ADR-17](ADR-17-project-lifecycle-spine.md) |
| ADR-18 | One task model, one CHC schema, one IFC schema | Accepted (docs) | [ADR-18](ADR-18-one-task-model-and-operations-schemas.md) |
| ADR-19 | Buyer hub "For buyers" with producer identity hidden until a match; bidding deferred to a separate authenticated buyer area after regulatory review | Accepted in principle (tables proposed) | [ADR-19](ADR-19-buyer-hub-hidden-producer-identity.md) |
| ADR-20 | PGlite for local database tests until Docker / Supabase local is available; migrations stay Supabase-compatible | Accepted for Phase 1 (26-Nov-2026) | [ADR-20](ADR-20-pglite-local-db-tests.md) |
| ADR-21 | Authorisation semantics: `platform.full_control`, `can` vs `can_reach`, derived scopes, delegation and level-based grants | Accepted for Phase 1 (26-Nov-2026) | [ADR-21](ADR-21-authz-semantics.md) |
| ADR-22 | One RPC surface (`portal.*`) for the portal; Supabase Auth + supabase-js in production, a local stand-in (PGlite + local auth) for development, never deployable | Accepted for Phase 1 slice 2 (26-Nov-2026) | [ADR-22](ADR-22-auth-transport-and-local-stand-in.md) |
| ADR-23 | Two-step verification is role configuration (`mfa_required`) and enforced in `authz.*` via the JWT `aal` claim | Accepted for Phase 1 slice 2 (26-Nov-2026) | [ADR-23](ADR-23-mfa-enforced-in-database.md) |
| ADR-24 | Public district sites: district by hostname (`core.district_domains`) with a path fallback on unmapped hosts; site switch in `core.settings`; anon reads only through `public_site.*` (content/analytics not exposed) | Accepted for public site slice 1 (26-Nov-2026) | [ADR-24](ADR-24-public-site-district-resolution.md) |
| ADR-25 | Data Exchange as a generic template registry: target modules register templates with their own (security-definer, permission-checking) stage, commit and rollback functions; never silently overwrite; rollback only while untouched | Accepted for Institution Registry / Data Exchange slice 1 (27-Nov-2026) | [ADR-25](ADR-25-data-exchange-template-registry.md) |
| ADR-26 | Platform Control under the district shell (`/d/{district}/platform`); module lifecycle (no row = enabled, dependency guard) and read-only maintenance enforced by the restrictive helper `authz.module_writable` on module tables (pattern: buyer hub, CHC), routes refused by `requireDistrict`, not inside `authz.can` | Accepted for Wave 4 Platform Control (30-Nov-2026) | [ADR-26](ADR-26-platform-control-area-and-module-enforcement.md) |
