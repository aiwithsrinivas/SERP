# @serp/db

Database types and environment validation shared by the apps.

| Export | What |
|---|---|
| `@serp/db` | `Database`, `Tables<schema, table>`, `TablesInsert`, `TablesUpdate`, `Enums`, `Json`; `parsePublicEnv` (Zod) for `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`, which rejects a secret key placed in a public variable |
| `@serp/db/server` | `server-only` entry: `parseServerEnv` for `SUPABASE_SECRET_KEY` (server jobs only). Forbidden in `apps/public-web` (ESLint + `pnpm bundle-scan`) |

## Generated types

`src/database.types.ts` is generated, not written by hand:

```sh
pnpm db:types          # regenerate from the migrated schema
pnpm db:types:check    # fail on drift (also a Vitest test in tools/db-harness)
```

Until Docker and the Supabase CLI are available, the generator reads the PGlite catalog after the migrations and
emits the same shape as `supabase gen types typescript` for the exposed schemas (`core`, `geo`, `iam`). After that,
`supabase gen types typescript --local --schema core,geo,iam` replaces it (ADR-20).

`@serp/db` also exports the portal RPC contract (`portalRpc`, result Zod schemas, `RpcError`; ADR-22) used by both the Supabase
transport and the local stand-in. The `@supabase/ssr` client factories live in `apps/portal/src/server/supabase.ts`.

## Tests

`pnpm --filter @serp/db test` — env validation (publishable vs secret keys, legacy JWT roles).
