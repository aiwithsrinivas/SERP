# tools/db-harness

Local database harness for tests and tools (ADR-20). It gives every test a real PostgreSQL (PGlite 0.6.0,
PostgreSQL compiled to WebAssembly) with the Supabase pieces the migrations rely on, without Docker.

| Piece | File |
|---|---|
| TEST-ONLY Supabase shim: roles `anon` / `authenticated` / `service_role`, `auth.users`, `auth.uid()` / `auth.role()` / `auth.jwt()` from `request.jwt.claims`, schema `extensions` | `sql/supabase-shim.sql` (never copied into migrations) |
| Database factory: shim, then `supabase/migrations/*.sql`, then `supabase/seed/*.sql`, cached as a gzip snapshot keyed by their content (`.cache/`, git-ignored) | `src/database.ts` |
| pgTAP runner modelled on `pg_prove` | `src/pgtap.ts`, `src/cli/db-test.ts` |
| Vendored pgTAP 1.3.3 | `vendor/pgtap/` (source, licence, checksums) |
| Type generator in the shape of `supabase gen types typescript` | `src/gen-types.ts`, `src/cli/gen-types.ts` |

## Commands (from the repository root)

```sh
pnpm db:test            # migrations + seeds + every supabase/tests/database/*.test.sql
pnpm db:types           # regenerate packages/db/src/database.types.ts
pnpm db:types:check     # fail if the generated types drifted
pnpm --filter @serp/db-harness test   # Vitest: seed idempotency, LGD counts, types drift
pnpm --filter @serp/db-harness exec node src/cli/db-test.ts --no-cache   # rebuild without the snapshot
```

## How the runner differs from `supabase test db`

- One PGlite database for the whole suite, files in name order, `discard all` between files (pg_prove opens a
  new connection per file). Every test file wraps itself in `begin … rollback`.
- `create extension if not exists pgtap with schema extensions;` is replaced by loading `vendor/pgtap/pgtap.sql`.
- PGlite runs PostgreSQL 19 as a superuser; Supabase runs 15/17 with `postgres` as table owner. Fixtures are
  created by the table owner in both, and RLS is exercised as `anon`/`authenticated` in both.

## Not covered here

Supabase Auth flows, PostgREST, Storage policies, `pg_cron` and performance at 1M rows. These need Supabase local.
