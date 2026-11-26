# ADR-12: A separate apps/api for the REST API, webhooks and MCP server

- **Status:** Proposed
- **Date:** Recorded as a file 25-Nov-2026. The decision itself dates from the ARCHITECTURE §12 log (undated).

## Context

The platform offers a versioned REST API, inbound and outbound webhooks and MCP (consume and provide) to integrators and other departments, alongside the staff UI.

## Decision

- `apps/api` at `api.[domain]/v1` is a separate small app, so API traffic, rate limits and versioning are isolated from the UI (PLATFORM_CONTROL_INTEGRATIONS_AI §2.1).
- Resources and the OpenAPI 3.1 spec are generated from module manifests.
- **API clients are service principals:** a client has role assignments like a user (district, geography, modules), expiry, IP allow-list and rate limit. The API mints a short-lived JWT for it, so RLS applies to API calls exactly as to people.
- Auth: OAuth2 client credentials (preferred) or hashed API keys shown once.

## Consequences

- No API can bypass RLS. API writes enter as `reported` and follow the same workflows (ADR-08).
- `/v1` is stable; breaking changes go to `/v2` with deprecation headers and 6 months' overlap.
- Public district sites stay content-only: no API, login or AI there (CLAUDE.md principle 10).

## References

PLATFORM_CONTROL_INTEGRATIONS_AI §2.1, §2.7 · ARCHITECTURE §10 · SECURITY_DESIGN §7
