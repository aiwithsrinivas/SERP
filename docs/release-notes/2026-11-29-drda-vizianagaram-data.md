# Release note: DRDA-Velugu Vizianagaram data of 26-11-2026

- **Date:** 29-Nov-2026
- **Environment:** local only (PGlite, ADR-20/22), branch `w25-drda`. Not deployed; no remote migration has run; nothing
  was loaded into the hosted database.
- **Hosted steps at release (in order):** apply `20261129400000_proj_figure_units_precision.sql`,
  `20261129400100_ifc_phase_iii.sql`, `20261129400200_config_designations.sql`; run the changed seeds
  `supabase/seed/30_programmes_reference.sql` (49 indicators, 2 programmes; insert-if-missing) and
  `40_schemes_catalogue.sql` (2 scheme categories); then load the batch with
  `node tools/drda-data/apply/apply.mjs --load --dry-run` and without `--dry-run` (env `DRDA_DATABASE_URL`; stories with
  `--source "<DRDA folder>"`). Details: docs/data/DRDA_VIZIANAGARAM_2026-11-26.md §8.

## What is in this release

**For DRDA staff (Vizianagaram)**
- The dashboard, strategic-targets board, schemes and targets show the DRDA's own figures of 26-11-2026: CBO counts, bank
  linkage and Unnathi (target and achievement, members and ₹), non-farm ACLP per scheme and mandal, social security
  (Swavalambana, PMJJBY & PMSBY), and farm activities (FPOs, IFCs, CHCs, CAS / RAS, PAVKs, bamboo, moringa, shade nets,
  egg carts, poultry, paddy procurement). Every figure is **Reported · DRDA submission · 26 Nov 2026** with its document;
  where two DRDA documents disagree both are kept and the tile says *Sources disagree*.
- FY 2026-27 targets (bank linkage, Unnathi, 17 non-farm schemes, district and mandals) are set as *Reported*; a PD,
  DPM or Module Admin verifies them.
- Institution Registry: 27 Mandal Samakhyas and 28 FPOs (registration and GST numbers, members, commodities). IFCs: 24
  clusters (phases I–III) with their LGD villages; CHCs: 24 centres, 4 operational with their implements.
- Website Manager: five **draft** pages (farm livelihoods, non-farm livelihoods, social security, ACLP in Telugu with an
  English working translation, DRDA structure) and the success stories as drafts that cannot be published until the
  DRDA records consent.
- IFC: **Phase III** can be chosen and is counted on the overview.

**For administrators**
- Designation vocabulary `config.designations` (31 designations of the DRDA organogram) with a suggested role template
  each, to be confirmed (OPEN_DECISIONS #209). It grants nothing.
- Indicator units `acres` and `tonnes`; figure and target values keep four decimals (₹ lakh converts to ₹ crore exactly).

**For developers**
- `tools/drda-data` (workspace package): reviewed JSON → `load.sql` / `remove.sql`, `pnpm --filter @serp/drda-data gen`
  / `check`, Vitest load test on PGlite. `tools/drda-data/apply` (standalone, npm lockfile): applies a batch to a
  PostgreSQL URL and loads story drafts at apply time.
- DATABASE_DESIGN §7.3 (designations), §14.1.4 (units, precision, batch loads), §14.5.1 (phase III).
- Changed: `packages/db` (`INDICATOR_UNITS`, `IFC_PHASES`, IFC overview schema), IFC overview page, i18n
  (`dashboard.sources.drda_submission`, `ifc.vocab.phase.III`, `ifc.overview.byPhases`), seed-gen (units, optional
  programme `name_te`), pgTAP `151` (phase IV is the invalid one now), `160` (indicator / programme counts), new `240`.

## Known limits
- Not loaded: names and phones from the RAS / aqua sheets, the enterprise / product / training lists (no configuration
  for them yet), the shade-net story PDF, RSK-level paddy rows. Dashboard tiles for the new groups are proposed, not
  added (#214). 12 IFC villages are unmatched (#205). Open questions for the DRDA: #200–#206, #210, #215–#218.
