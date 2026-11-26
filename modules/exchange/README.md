# Module: exchange (Data Exchange Centre)

A generic import pipeline for approved export files (DATABASE_DESIGN §9, §9.1; PORTAL_SCREEN_INVENTORY #18):
**upload → map → validate → match → review → commit → rollback while untouched**. Never silently overwrite: replacing a
value is a conflict that needs an explicit decision.

| | |
|---|---|
| **Manifest** | `manifest.ts`: one sidebar item `exchange.centre` (group *Data & reports*, permission `exchange.import.read`, `helpKey: exchange.centre`; icon `upload` added to the SDK) |
| **Tables** | `exchange.external_systems`, `exchange.templates` (configuration), `exchange.import_batches`, `exchange.import_rows` (migration `20261127100000_exchange_framework.sql`) |
| **Framework** | Batch guard (status machine, stamps from the session, commit/rollback need `exchange.import.commit`), value parsing (`parse_date` day-first, `parse_int`, `parse_decimal`, `norm_name`), `exchange.apply_mapping` (generic value checks by column type) and `exchange.dispatch` (calls the template's registered function) |
| **Adding a target** | A module inserts `exchange.templates` rows (column dictionary, params, read permission) and provides three functions `(batch_id uuid) returns jsonb`: stage (target validation + matching; sets each row's action), commit (writes decided rows, stores `undo`), rollback (only while untouched). No framework change. The portal links committed rows to the target screen through `TARGET_PATH` in the batch page |
| **Staff functions** | `portal.exchange_*` (migration `20261127100400_portal_exchange_rpc.sql`), all security invoker: overview, templates, sources, batches, rows, upload, map, decide, commit, rollback, discard |
| **Permissions** | `exchange.import.read`, `exchange.import.run`, `exchange.import.commit` (ROLE_PERMISSION_MATRIX §3, §4) |
| **Settings** | `exchange.import.max_rows` (5000), `exchange.import.max_bytes` (5 MiB), `exchange.commit.self_max_rows` (200: above it the uploader cannot commit) |
| **File handling** | Server-side only, in a server action: kind and size first, an xlsx zip-bomb guard (50 MiB uncompressed, `fflate`), the first worksheet with `read-excel-file` 9.3.14 (MIT; numbers kept as cell text) or UTF-8 CSV (own RFC 4180 parser), 5000 rows, 100 columns, 1000 characters per cell. Downloads (template `.xlsx`/`.csv`, problems `.csv`) escape every cell against formula injection. `pnpm audit`: no known vulnerabilities |
| **Portal screens** | `apps/portal/src/app/(app)/d/[district]/exchange/`: Batches (history, rules, limits) · New import · Templates · Template (column dictionary, downloads) · Batch (map, review with conflicts and decisions, commit, result, rollback). Logic in `apps/portal/src/lib/exchange-file.ts`, `exchange-forms.ts`, `exchange-view.ts`; parsing in `apps/portal/src/server/exchange-upload.ts` |
| **Tests** | pgTAP `supabase/tests/database/141_exchange_import.test.sql` (structure, parsing, the whole flow, conflicts, stale matches, second person, rollback untouched, RLS matrix); Vitest `apps/portal/test/exchange-file.test.ts` (parser, matcher, guards, writers, RPC catalogue vs migrations); Playwright `apps/portal/e2e/institutions.spec.ts` |
| **Help** | `docs/kb/data-exchange.{en,te}.md` (`helpKey: exchange.centre`) |
| **Not in slice 1** | exports history, external-systems and template admin screens, approved connectors (API mode), reconciliation report across batches, scheduled re-import diffs (OPEN_DECISIONS #69) |
