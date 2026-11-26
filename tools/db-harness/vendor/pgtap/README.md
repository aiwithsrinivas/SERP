# Vendored pgTAP 1.3.3

pgTAP is pure SQL/PL/pgSQL, so it runs inside PGlite, which cannot load extensions from control files.
It is used only by the local test runner (`pnpm db:test`, ADR-20). On real Supabase, `supabase test db`
uses Supabase's own pgTAP extension and this copy is not involved.

| Item | Value |
|---|---|
| Project | pgTAP, https://pgtap.org/ · https://github.com/theory/pgtap |
| Version | 1.3.3 (git tag `v1.3.3`) |
| Downloaded | 25-Nov-2026 from `https://github.com/theory/pgtap/archive/refs/tags/v1.3.3.tar.gz` |
| Archive SHA-256 | `325ea79d0d2515bce96bce43f6823dcd3effbd6c54cb2a4d6c2384fffa3a14c7` |
| Source file | `sql/pgtap.sql.in`, SHA-256 `7be61f3cacc0e85547eae17a4829438029d149e05a1b2cacb7f2727c46326bd6` |
| Processed file | `pgtap.sql`, SHA-256 `1d81791d731bece97e3a334e6467b5db617b6b4502f35aa2378baed578ab5954` |
| Licence | PostgreSQL-style permissive licence (META.json: `PostgreSQL`); full text in `LICENSE`. Copyright (c) 2008-2023 David E. Wheeler |

## How `pgtap.sql` was produced

The upstream Makefile copies `sql/pgtap.sql.in` and substitutes two placeholders. Version-compatibility patches
in `compat/` apply only to PostgreSQL 9.x and were not needed. No function bodies were changed.

```sh
sed -e 's,__OS__,unknown,g' -e 's,__VERSION__,1.3,g' pgtap-1.3.3/sql/pgtap.sql.in > pgtap.sql
```

The runner loads it into schema `extensions` (where Supabase installs extensions) when a test file contains
`create extension if not exists pgtap with schema extensions;`.

## Updating

Download a newer release, repeat the substitution, record the new checksums here and run `pnpm db:test`.
