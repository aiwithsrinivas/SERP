# tools/seed-gen

Generates the idempotent seed SQL in `supabase/seed/*.sql` from data, so nothing is typed by hand:

- catalogue JSON in `supabase/seed/data/` (modules, permissions, role templates and bundles, delegation defaults,
  district status configuration), validated with Zod;
- the LGD snapshot in `data/lgd/andhra_pradesh/{districts,mandals,villages}.csv` (read-only input; provenance in
  `data/lgd/README.md`).

```sh
pnpm db:seed:gen     # write supabase/seed/*.sql
pnpm db:seed:check   # fail if the committed files differ from the generator output
pnpm --filter @serp/seed-gen test
```

Values are encoded only through `src/sql.ts` (standard-conforming string literals with doubled quotes; NUL and
malformed Unicode rejected; the file sets `standard_conforming_strings = on`). CSV parsing is RFC 4180 (`src/csv.ts`).
Every insert has an `on conflict` clause; code-owned fields update only when they changed, configuration is
insert-if-missing. Each seed ends with a count assertion that aborts if the load is incomplete.
