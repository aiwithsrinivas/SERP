# tools/rls-lint

CI gate from DATABASE_DESIGN §12.2, SECURITY_DESIGN §8 and GOVERNMENT_COMPLIANCE §3. It applies every migration
to a scratch PGlite database (`@serp/db-harness`, no seeds) and reads the catalog. Exit code 1 on any violation.

```sh
pnpm rls-lint
```

## Rules

| Rule | Fails when |
|---|---|
| `rls_disabled` | A table in `core`, `geo`, `iam`, `authz` or `audit` lacks `ENABLE ROW LEVEL SECURITY` |
| `missing_policy` | A table in an exposed schema (`supabase/config.toml` `[api].schemas`) lacks a SELECT, INSERT or UPDATE policy for `authenticated` |
| `policy_without_authz` | An `authenticated` policy does not go through an `authz.*` function |
| `delete_policy` / `delete_grant` | A DELETE/ALL policy exists, or `anon`/`authenticated` hold DELETE or TRUNCATE (deletes are soft) |
| `anon_grant` / `anon_write` | `anon` has any privilege on a table that is not declared public, or any non-SELECT privilege |
| `missing_audit_trigger` | A table has no `audit.tg_row_change` trigger |
| `district_columns` | A table with `district_id` (not declared district configuration) lacks a standard column of DATABASE_DESIGN §2, or `district_id` is nullable |
| `missing_geo_path_trigger` | Such a table has no `geo.tg_set_geo_path` trigger |
| `missing_comment` | A table or column has no `COMMENT ON` |
| `definer_search_path` | A `SECURITY DEFINER` function has no pinned `search_path` |
| `stale_exception` | The config names a table that no longer exists |

## Exceptions

`rls-lint.config.json` lists every exception with a reason: public tables `anon` may read, tables without an
audit trigger (the audit log itself and the derived scope cache), district configuration tables without
geography, and `geo.geo_units`, whose own `path` is its geo path. Add an exception only with a reason a reviewer
can check.

## Tests

`pnpm --filter @serp/rls-lint test`: passes on the real migrations and catches a deliberately bad table, a
policy that bypasses `authz`, a delete policy and an unpinned security-definer function.
