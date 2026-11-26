# ADR-15: Docs-as-code with generated API, DB, event and permission references

- **Status:** Proposed
- **Date:** Recorded as a file 25-Nov-2026. The decision itself dates from the ARCHITECTURE §12 log (undated).

## Context

The platform is built for audit (GIGW, CERT-In, OWASP ASVS L2) and for statewide use by many roles. Hand-maintained references drift from the code; auditors and integrators need references that match what is deployed.

## Decision

- Documentation lives in the repo: `docs/` (architecture, ADRs), module READMEs, runbooks (DOCUMENTATION_STRATEGY §2).
- References are **generated**: OpenAPI 3.1 from routes and Zod schemas; webhook/event and MCP tool references from manifests; the database reference introspected after migrations (fed by `COMMENT ON`); the permission and role reference from the catalogue; the indicator dictionary from the registry; Storybook for components (§1).
- The user knowledge base (Telugu + English) is managed in the portal and linked by `helpKey` to screens.

## Consequences

- Every feature's definition of done includes README, OpenAPI annotations, event/tool descriptions, `COMMENT ON`, stories, a KB article with `helpKey`, a release note, and an ADR for significant decisions (§4).
- CI checks: OpenAPI lint, missing `COMMENT ON` detector, manifest ↔ README sync, broken links, KB coverage.
- Single sources matter: DATABASE_DESIGN is the single source of tables (ADR-18), and ADRs live in `docs/adr/`.

## References

DOCUMENTATION_STRATEGY §1–§4 · CLAUDE.md (Documentation)
