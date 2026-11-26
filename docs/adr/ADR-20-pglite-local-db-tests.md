# ADR-20: PGlite for local database tests until Docker / Supabase local is available

- **Status:** Accepted for Phase 1 (26-Nov-2026). Revisit when Docker and the Supabase CLI are installed.
- **Date:** 26-Nov-2026
- **Builds on:** ADR-10 (portable hosting), ADR-16 (compliance gates in CI)

## Context

The roadmap (IMPLEMENTATION_ROADMAP §4, §5) assumes `supabase start` (Docker) for local development and `supabase test db` (pgTAP via `pg_prove`) for the RLS matrix. The development machine has no Docker, no WSL, no Supabase CLI and no `psql`, and the CLAUDE.md rules forbid creating hosted projects or running remote migrations without authorisation. The database layer is the mandatory security boundary (SECURITY_DESIGN §1), so it must be tested from the first migration anyway.

## Decision

1. **Local database for tests = PGlite** (`@electric-sql/pglite` 0.6.0: PostgreSQL compiled to WebAssembly, run in Node) with the `ltree` contrib extension.
2. **A test-only Supabase shim** (`tools/db-harness/sql/supabase-shim.sql`) is loaded *before* the migrations. It recreates only what Supabase already provides: roles `anon`, `authenticated`, `service_role` (BYPASSRLS), schema `auth` with `auth.users` and `auth.uid()` / `auth.role()` / `auth.jwt()` reading the `request.jwt.claims` GUC exactly as PostgREST sets it, and schema `extensions`. **The shim is never part of `supabase/migrations`.**
3. **Migrations stay standard Supabase SQL** (`supabase/migrations/<timestamp>_<module>_<change>.sql`), valid for PostgreSQL 15+ and `supabase db reset`. Extensions go in schema `extensions`; nothing PGlite-specific is allowed in a migration.
4. **pgTAP is vendored** (`tools/db-harness/vendor/pgtap`, pgTAP 1.3.3, PostgreSQL-style licence, source and checksums recorded there). Test files in `supabase/tests/database/*.test.sql` are ordinary pgTAP files for `supabase test db`. The PGlite runner (`pnpm db:test`) mimics `pg_prove`: files run in name order on one database with a clean session each; the single statement `create extension if not exists pgtap with schema extensions;` is satisfied by loading the vendored SQL.
5. **Database types** (`packages/db/src/database.types.ts`) are generated from the PGlite catalog in the shape of `supabase gen types typescript` (`pnpm db:types`; drift fails a Vitest test) until the CLI can generate them.
6. Seeds (`supabase/seed/*.sql`) are generated from data files and applied by both `supabase db reset` (`[db.seed]` in `supabase/config.toml`) and the PGlite harness.

## Consequences

- RLS, triggers, functions, seeds and the RLS lint are tested on every run in about 10–15 s with no services.
- PGlite 0.6.0 runs PostgreSQL **19**, while Supabase local runs 15/17. Features newer than PostgreSQL 15 must not be used in migrations; the first `supabase db reset` + `supabase test db` on real Supabase is the confirmation step (README "Moving to Supabase local").
- PGlite runs as a superuser; on Supabase, tests and migrations run as `postgres` (table owner). Fixtures are inserted as the table owner in both cases, so RLS behaviour for `anon`/`authenticated` is the same.
- Not covered by PGlite: Supabase Auth flows (invite, login, MFA), PostgREST exposure of schemas, Storage policies, `pg_cron`. These need Supabase local (Docker) and Playwright.
- When Docker is available, keep PGlite as a fast pre-check or drop it; either way the SQL test files do not change.

## References

IMPLEMENTATION_ROADMAP §4–5 · SECURITY_DESIGN §8 · DATABASE_DESIGN §12 · `tools/db-harness/README.md` · `supabase/README.md`
