# ADR-25: Data Exchange as a generic template registry; target functions own matching, commit and rollback

- **Status:** Accepted for Institution Registry / Data Exchange slice 1 (27-Nov-2026), local only.
- **Date:** 27-Nov-2026
- **Builds on:** ADR-08 (trust ladder), ADR-17 (schemes are data, modules are code), ADR-21 (authz semantics), ADR-22 (one RPC surface)
- **Note for the merge:** numbered 25 in the `wave1-inst` branch; renumber if another Wave 1 branch also adds an ADR-25.

## Context

Registers reach the platform as approved spreadsheet exports (SERP MIS exports, DRDA registers). DATABASE_DESIGN §9 asks
for upload → map → validate → match → preview → commit with batch history and rollback, and forbids silent overwrites.
The Institution Registry is the first target; CHC, IFC and other modules will need the same pipeline. Matching and
writing are target-specific (an SHG is matched by official code, then name + village; a CHC differently), while batches,
staged rows, column dictionaries and value checks are not. Imports run with the importer's session, but a committer such
as the PD does not hold create rights on every target table, and matching must see the whole district even when the
uploader's own read scope is smaller.

## Decision

1. **Framework in schema `exchange`** (not exposed; `portal.exchange_*` functions only): `external_systems`, `templates`
   (column dictionary + params + three function references), `import_batches` (status machine and session stamps in a
   guard trigger), `import_rows` (raw, mapped, errors, match, proposed changes, decision, result, undo). Generic value
   checks by column type in `exchange.apply_mapping`.
2. **Targets register templates.** A module inserts `exchange.templates` rows with `stage_function`, `commit_function`
   and `rollback_function` (`regprocedure`, each `(batch_id uuid) returns jsonb`). The framework calls them with
   `exchange.dispatch` (`execute format('select %s($1)', fn::regproc) using batch_id`): the function reference comes
   from a table only the Super Admin can write, never from input. Adding a target changes no framework code.
3. **Target functions are SECURITY DEFINER and check their own permission first** (`exchange.import.run` for stage,
   `exchange.import.commit` for commit and rollback, over the batch's district): matching sees the whole district, and
   the commit right is the right to load the register. Rule triggers on target tables are SECURITY INVOKER and use
   `current_user` to tell API statements (checked against RLS and permissions) from statements inside these functions.
4. **Never silently overwrite.** Filling an empty field is an update; replacing a value, an ambiguous match or any
   change to a verified record is a conflict that needs an explicit decision; a record changed after validation stops
   the commit (40001). Above `core.settings exchange.commit.self_max_rows` written rows the uploader cannot commit.
5. **Rollback only while untouched:** the commit records each written row's version and what to restore; rollback
   refuses (55000) if any of them changed or other records now depend on an inserted one.
6. **Files are parsed on the server** (portal server action): kind and size first, zip-bomb guard, `read-excel-file`
   (MIT) for the first worksheet or an own RFC 4180 CSV parser, limits, Zod. The database receives text cells only and
   re-checks every limit.

## Consequences

- New targets cost one migration (templates + three functions) and their pgTAP tests; the screens are generic (a small
  `TARGET_PATH` map links committed rows to the target's record page).
- Security review concentrates on the target functions (definer) and the dispatcher; pgTAP 141 proves they refuse
  callers without the permission even when called directly.
- Staged rows carry no audit trigger (work data); registry changes and batch steps are audited (rls-lint exception).
- `exchange.matches` and `exchange.reconciliations` from DATABASE_DESIGN §9 are folded into `import_rows` and the batch
  counts for now.

## Note of 30-Nov-2026: eight more templates and two framework additions

CHC centres and equipment, IFC clusters and areas, women-entrepreneur units, targets and figures (long, and the DRDA's
mandal-wise "target & achievement" layout) are registered as templates with their own target functions, as decided
above (DATABASE_DESIGN §9.1.1; OPEN_DECISIONS #280–#296). Two additions to the framework, both additive:

1. **Fixed values in the mapping.** A mapping value may be `{"value": text}` instead of a header: one value for every row,
   entered in the Map step. This is the per-batch parameter DRDA sheets need (programme, indicator, as-of date and source
   stand in the sheet's title, not in a column). `exchange.apply_mapping` and `portal.exchange_map` are replaced with the
   same signatures; header-only mappings behave as before.
2. **The template's own write rights.** `exchange.templates.params.write_permissions` (and `delegation`) name the target
   module's write permissions the **committer** needs besides `exchange.import.commit` (e.g. `proj.target.set` plus the
   delegated `target.set`). This refines point 3 for these targets: writes run with the committer's session, so the
   registers' own guards (trust ladder, links) apply unchanged and the committer is the recorded author. The institution
   templates keep the slice-1 rule (commit right = right to load). Consequence: with the seeded bundles only the Super
   Admin holds both rights for CHC, IFC and units (OPEN_DECISIONS #281).

Spine events written by an import are system events (OPEN_DECISIONS #108), through `exchange.session_suspend` /
`session_resume`, used only inside the security-definer target functions after their permission checks.
