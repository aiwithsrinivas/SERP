# @serp/drda-data

Loads data submitted by a DRDA (district figures and registers) from **reviewed JSON** into the platform, with the same
rules as everything else: `trust_level = reported`, a source note and date on every row, triggers and guards on, no
personal data. DATABASE_DESIGN §14.1.4; the first batch: docs/data/DRDA_VIZIANAGARAM_2026-11-26.md.

| Path | What |
|---|---|
| `supabase/data/drda/<district>/<date>/documents.json` | Batch header (id, LGD district code, dates, FY) and the DRDA documents with their source notes (en / te) |
| `mandal_names.json` | Reviewed table: each mandal name as written → LGD mandal (exact · spelling · short · lineage · combined). A name missing here stops the generator: nothing is guessed |
| `figures.json`, `targets.json` | Aggregate figures (indicator × programme × district or mandal) and FY targets |
| `registers.json`, `commodities.json`, `pages.json` | Institutions, IFC clusters (villages by LGD code), CHCs and implements, commodities, Website Manager drafts |
| `products.json` (optional) | Product catalogue drafts (`content.products`, DATABASE_DESIGN §10.3): the DRDA's product names exactly as written, the category assigned by review from `public_site.product_categories`, obvious Telugu names marked as working translations; no price, unit, producer or consent (status `draft`; never published by the load) |
| `sum_checks.json` | Mandal rows vs the sheet total rows, from the transcription |
| `load.sql`, `remove.sql` | **Generated**: `pnpm --filter @serp/drda-data gen` (`check` fails on drift) |

`load.sql` is one transaction, idempotent on `(source_system, source_record_id)`, keeps rows a user has created or changed
since (and reports them), and refuses to run before the migrations and seeds it needs. `remove.sql` deletes the batch's
rows only and refuses while other rows reference them (or users changed them, unless `drda.remove_user_changed = 'on'`).

`pnpm --filter @serp/drda-data test` loads every batch into PGlite (migrations + seeds), checks it against the JSON, the
sheet totals, the mandal mapping, the dashboard (as a PD: reported, DRDA source, alternatives), the register counts and
the absence of personal data, then reloads, verifies a figure as a PD, reloads (the figure is kept) and removes.
Set `DRDA_SOURCE_EXTRACT_DIR` to the local text extraction of the DRDA files to also check that no person named in them
is in the generated SQL.

`apply/` is standalone (own npm lockfile, not in the workspace): `npm ci`, then `node apply.mjs --load | --remove`
with `DRDA_DATABASE_URL` (never printed). With `--source <DRDA folder>` it also loads the success stories as drafts
(text read at apply time, phone numbers and long digit runs removed, no consent date). See the header of `apply.mjs`.

Never commit the DRDA's source files or text extracted from them; the repository ignores `/DRDA-*/`.
