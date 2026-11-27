# Release note: import templates for CHC, IFC, women entrepreneurs, targets and figures

- **Date:** 30-Nov-2026
- **Environment:** local only (PGlite stand-in, ADR-20/22). Not deployed; no remote migration has run. The project owner
  releases it (push → Vercel → `supabase db push`).
- **Hosted steps needed at release:** apply `20261130400000_exchange_import_kit.sql`, `20261130400100_chc_ifc_exchange.sql`
  and `20261130400200_proj_exchange.sql` (additive: no table or column change, eight template rows, new functions; two
  framework functions and the guards of `proj.targets` / `proj.aggregate_reports` replaced with unchanged signatures). No
  seed change, no new permission code, no exposed-schema change.

## What is in this release

**For DPMs, Module Admins, District Admins and PDs (Data Exchange)**
- Eight new templates: **Custom Hiring Centres**, **CHC equipment**, **Integrated Farming Clusters**, **IFC cluster areas**,
  **Women entrepreneurs**, **Scheme targets**, **Figures** and **Mandal-wise target & achievement (DRDA sheet)**, each with
  te + en column names, help and a downloadable `.xlsx` / `.csv` sample that has one row marked EXAMPLE (synthetic; it
  can never be committed).
- The DRDA's mandal-wise "target & achievement" sheet imports **as it is**: Mandal | Target members | Target amount |
  Achievement members | Achievement amount, the Total row as the district figure, amounts in ₹ lakh converted to ₹ crore
  (the lakh values are kept in the source note).
- Map step: **Same value for every row** — give a column one value for the whole file (as-of date, source, programme,
  indicator) instead of a column of the file.
- Matching and decisions as for institutions: centres by name inside the mandal, equipment by registration number or
  label, clusters by code or name, villages by their LGD name inside the mandal (unknown villages are reported, never
  guessed), SHGs by official code or name + village, targets by scheme, place and period, figures by indicator, breakdown,
  place and date. Replacing a value is always a decision; a verified figure is never changed (a new reported figure is
  added next to it).
- Women entrepreneurs: the stage reached is recorded as **one event per step, each with its own date**; an import never
  moves an enterprise back. No member name or personal data column.
- Commit needs the commit right **and** the right to write the register (e.g. *set targets*, delegated to the district).
  Roll back while untouched: imported figures are withdrawn (kept in the history), other imported records removed,
  replaced values restored.
- KB: `docs/kb/data-exchange.{en,te}.md` §6 (`helpKey: exchange.centre`).

**Known limits / to decide** (OPEN_DECISIONS #280–#296)
- With the seeded role bundles only the Super Admin holds both rights for CHC, IFC and entrepreneur batches (#281): the PD
  commits but cannot write those registers; the DPM writes but cannot commit. Decide per district (role configuration).
- CHC centres have no code (#282); villages written in one cell are not split (#289); staged rows keep every cell of the
  file, so delete personal columns before uploading (#292).

## Tests

pgTAP `280_import_kit` … `286_import_templates_rls` (stage / commit / rollback per template, conflicts, stale matches,
permissions and the RLS matrix); `141_exchange_import` scoped to the institution templates. Vitest
`apps/portal/test/exchange-import-kit.test.ts`. Playwright `apps/portal/e2e/imports.spec.ts` (DRDA sheet: map → validate →
commit → rollback; one upload per other template; axe on the new pages).
