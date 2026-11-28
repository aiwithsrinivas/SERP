# Release note: Audit log and recycle bin

- **Date:** 1-Dec-2026 (Wave 4, file dated with the Wave 3/4 release set)
- **Environment:** local only (PGlite stand-in, ADR-20/22). Not deployed; no remote migration has run. The project owner
  releases it (push → Vercel → `supabase db push`).
- **Hosted steps needed at release:**
  1. Apply `20261201300000_audit_explorer.sql`, `20261201300100_core_recycle_bin.sql` and `20261201300200_recycle_schedule.sql`
     (expand only: one new `config` table, new functions, settings catalogue rows, one delegable capability; no existing
     table or function changes). The third one creates the pg_cron job `recycle-bin-purge` (daily 02:30 IST) where pg_cron
     is available.
  2. Re-run the platform catalogue seed (`supabase/seed/00_platform_catalogue.sql`): permission `core.recycle.restore`
     (State Admin and District Admin bundles), two `recycle_bin.restore` delegation rows, three settings
     (`audit.masked_fields`, `audit.export.max_rows` = 5000, `recycle_bin.retention_days` = 30), insert-if-missing.
  3. **Before the first nightly run**, decide whether rows already soft-deleted more than 30 days ago in the five registered
     tables (removed lots, CHC hire / equipment entries, IFC achievements) may be deleted permanently; if not, raise
     `recycle_bin.retention_days` first (OPEN_DECISIONS #390).

## What is in this release

**For District Admins, PDs and State Admins: Administration → Audit log**
- Every change to a record of the district and every privileged action, newest first, grouped by day (India time).
- Filters: dates (at most 400 days), module or record type, action, who made the change, record id; *History of this
  record* and *Only this person* on every event. State Admins may tick **All districts**; platform events without a
  district stay with the Super Admin.
- **Show changes**: each changed field, before and after. Contacts, e-mail, coordinates and similar values are **[masked]**
  for everyone (a setting the Super Admin keeps).
- **Details**: who, when, roles held at the time, a link back to the record.
- **Export CSV** of the filtered events (up to 5,000; the export is itself in the audit log; spreadsheet-safe cells).

**For District Admins and State Admins: Administration → Recycle bin**
- Deleted records of the district (products, buyer lots, CHC hire entries and equipment, IFC achievements) for 30 days,
  with who deleted them and when they will be deleted for good.
- **Restore** (optional reason). The record's own rules apply: an approved item stays locked, a published product needs
  someone who may publish, a restored lot or CHC / IFC entry comes back unchecked; a deleted linked record or a live
  duplicate stops the restore with a plain message.
- The PD reads the audit log but has no recycle bin.

**For the Website Manager**
- **Delete** on a draft or withdrawn product (with a reason) moves it to the recycle bin.

**For the Platform Super Admin**
- **Delete permanently** in the recycle bin with a typed code; refused while other records still refer to the record.
- The daily clean-up job, the retention days, the export cap and the masked fields are settings in
  **Settings → Platform defaults**.

## Under the hood

- `audit.events` unchanged, still no grant to signed-in users. Readers: `audit.explore`, `audit.export_events`,
  `audit.reader_mode`, `audit.mask` (schema `audit`), wrapped by `portal.audit_scope / audit_events / audit_event /
  audit_export / audit_entity_types`. DATABASE_DESIGN §11.1.
- Recycle bin: registry `config.recycle_bin_tables`; `portal.recycle_scope / recycle_tables / recycle_items /
  recycle_counts / recycle_restore / recycle_purge`, `portal.product_delete`; `core.recycle_purge`,
  `core.recycle_purge_due` (job), helpers `core.recycle_union_sql`, `core.recycle_deleted_parent`,
  `core.recycle_rolled_back_import`, `core.recycle_purge_row`. No `core.recycle_bin` table (OPEN_DECISIONS #387).
  DATABASE_DESIGN §11.2.
- Portal: `/d/{district}/audit`, `/audit/{id}`, `/audit/export`, `/d/{district}/recycle-bin`; nav items `core.audit`,
  `core.recycle_bin`; i18n namespaces `audit`, `recycleBin`; CSS prefix `au-`; catalogue `@serp/db/audit`.

## Tests (results of this branch)

- pgTAP `340_audit_explorer` (58), `341_audit_masking` (25), `342_recycle_bin` (66), `343_recycle_guards` (23),
  `344_recycle_purge` (31): all pass; full `pnpm db:test`: 61 files, 4110 tests, 0 failed, `Result: PASS`.
- Vitest: `apps/portal/test/audit-view.test.ts` (diff, CSV formula-injection escaping, cursor, filters, record links, error
  keys) and the updated `manifests-nav.test.ts`; portal suite 19 files passed.
- e2e `apps/portal/e2e/audit.spec.ts` (ports 3251/3252): 6 / 6 passed (District Admin deletes two product drafts, finds
  them in the bin, restores one; PD gets 403 on the bin; audit log filtered to one record, diff, event detail, CSV export
  checked for formula-safe cells; axe + screenshots desktop / phone × en / te). Closest existing specs: `products.spec.ts`
  6 / 6 passed; `settings.spec.ts` failed once on a cold compile of the history page (19 s > 15 s wait), then 2 / 2 passed
  on its own.
- `pnpm rls-lint`: 0 violations. `pnpm verify`: exit 0.

## Not yet

"View as user" (OPEN_DECISIONS #394, with its security notes); archiving old audit partitions (#386); more tables in the
recycle bin (registry rows, #393); a district-less `/platform` area.
