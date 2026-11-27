# Data note: DRDA-Velugu Vizianagaram submission of 26-11-2026

| | |
|---|---|
| **Batch** | `drda-vzm-2026-11-26` · `source_system = drda_submission` · district LGD 521 · as of / captured 26-11-2026 · FY 2026-27 |
| **Trust** | Every row is `reported` (DRDA-supplied, CLAUDE.md principle 6). Nothing is verified by the load. |
| **Files** | Reviewed transcription: `supabase/data/drda/vizianagaram/2026-11-26/*.json`. Generated: `load.sql`, `remove.sql` (`pnpm --filter @serp/drda-data gen`). Apply: `tools/drda-data/apply/apply.mjs`. Test: `tools/drda-data/test/load.test.ts`. |
| **Not in the repository** | The DRDA's files themselves (git-ignored `/DRDA-*/`), the text extracted from them, and the success stories (they name women and their families). |

## 1. What was received

Four folders from the DRDA (IB, CBO Finance, Farm, Non-farm):

| Section | Document | Kind |
|---|---|---|
| IB | Mandal-wise CBO Status Report (26-11-2026) | xls, 1 sheet |
| IB | CBO status pyramid | docx (image + 5 totals) |
| IB | District level staff organogram | doc (image; designations summarised by the lead) |
| CBO Finance | Bank Linkage & Unnathi Target & Achievement Report (26-11-2026) | xls, 2 sheets |
| CBO Finance | ACLP and women-entrepreneur document (26-11-2026) | docx, Telugu |
| Farm | Farm details workbook | xlsx, 13 sheets (FPOs, IFCs, CHCs, CHC machinery, RAS, aqua/CAS, PAVKs, bamboo, moringa, shade nets, egg carts, mother poultry, paddy procurement) |
| Farm | Farm livelihoods note (C1) | docx |
| Farm | 1 success story (Telugu) and a shade-net success-story PDF | doc, pdf |
| Non-farm | Non-farm details workbook | xlsx (SHG-led enterprises, products, skill trainings, enterprise activities, ACLP mandal-wise report) |
| Non-farm | Non-farm livelihoods note (C1) | docx |
| Non-farm | Social security & insurance note and workbook (Swavalambana, PMJJBY & PMSBY) | docx, xlsx |
| Non-farm | 7 success stories | doc / docx |

## 2. What was loaded, where

| Target | Rows | What |
|---|---|---|
| `proj.aggregate_reports` | 899 (79 district, 820 mandal) | CBO 117 · credit 113 · non-farm ACLP total 56 · non-farm schemes (`targets.strategic`) 243 · social security 212 · farm 158 |
| `proj.programme_districts` | 21 enabled (only where the district had no row) | `fund.bank_linkage`, `fund.unnathi`, the 17 `nonfarm.*` schemes, `socsec.pmjjby_pmsby`, `socsec.swavalambana` |
| `proj.targets` | 270 (19 district, 251 mandal), FY 2026-27 | Bank linkage and Unnathi (₹ crore), 17 non-farm ACLP schemes (count; only cells with a written target) |
| `inst.institutions` | 55 | 27 Mandal Samakhyas (one per CBO-report row) and 28 FPOs (official code = registration number) |
| `inst.fpo_details` | 28 | legal form cooperative, members as shareholders (33,705 as of 26-11-2026), commodities |
| `inst.registrations` | 55 | 28 cooperative (number, note: year of formation and member groups) + 27 GST (Merakamudidam has none) |
| `inst.institution_links` | 28 | FPO `promoted_by` the MS of its mandal (OPEN_DECISIONS #203) |
| `ifc.clusters` | 24 | phase I 2 · II 2 · III 20; Mahila Kisans as target households (6,818); FPO linked in 23 (not Therlam, #204); codes IFC-01 … IFC-24 given by the load |
| `ifc.cluster_areas` | 76 | LGD villages matched of 88 written (§6) |
| `chc.centres` | 24 | 4 `operational` (machinery listed), 20 `proposed` (under establishment); managed by the mandal's FPO in 23 |
| `chc.equipment` | 24 | 6 implements × 4 centres: tractor, trolley → `trailer`, rotovator → `rotavator`, cultivator, power weeder → `power_weeder`, power sprayer → `sprayer`; working |
| `mkt.commodities` | 10 | paddy, cashew, vegetables, mango, livestock, sugarcane, maize, pulses, banana, fish (kind produce; only while the register holds no other source's rows) |
| `content.pages` (+ translations) | 5 pages, 6 texts, **draft** | Farm livelihoods (scheme/farm), Non-farm livelihoods (scheme/business), Social security and insurance (scheme/benefit), ACLP (scheme/loan, Telugu original + English working translation), DRDA structure (page `drda-profile`, designations only). English notes have no Telugu yet. |
| `content.posts` (by `apply.mjs` only) | 8 stories, **draft**, `data_class restricted`, no consent date | From the local source folder at apply time; phone numbers and long digit runs removed; the PDF is not extracted (#210) |
| Configuration (seed) | 49 indicators, 2 programmes, 2 scheme categories | `indicators.json`, `programmes.json`, `schemes.json` (append-only) |
| Configuration (migration) | 31 designations | `config.designations` (DATABASE_DESIGN §7.3) |

Figures per group (district totals as loaded; every one equals the sheet's total row, checked by the test):

- **CBO:** MS 27 · VOs 1,196 · SHGs 40,285 · members 4,37,546 (CBO Status Report) · ZS 1 (pyramid).
- **Bank linkage FY 2026-27:** target to Mar 2027 1,29,116 members / ₹1,607.37 crore; achievement to Nov 2026 84,070 / ₹1,058.62 crore. SHGs in the plan 13,133 (ACLP document).
- **Unnathi:** target 2,021 members / ₹922.55 lakh = **₹9.2255 crore**; achievement 734 / ₹528.55 lakh = **₹5.2855 crore**.
- **Non-farm ACLP 2026-27:** target 4,278 · identified 2,795 · grounded 593; per scheme (target / identified / grounded): PMFME seed capital 100 / 200 / 64 · recycle seed capital 723 / 302 / 28 · PMFME HOE 686 / 427 / 74 · PMEGP 100 / 200 / 39 · Native Araku Coffee 5 / 3 / 0 · Gatos Café 5 / 10 / 1 · Trupthi Canteen 5 / 10 / 2 · MED 400 / 0 / 0 · SVEP 1,194 / 839 / 210 · OSF 300 / 161 / 42 · AGEY 10 / 16 / 2 · sectoral cluster 325 / 116 / 17 · artisan cluster 0 / 0 / 0 · Chai Rasta 5 / 10 / 0 · Thick Shake Factory 20 / 39 / 20 · Ezimart 200 / 147 / 17 · circular economy 200 / 315 / 77. Identified and grounded are the pair of `targets.strategic` (labels *Identified* / *Achieved*); targets are `proj.targets`.
- **Social security:** Swavalambana claims target 11,444 (registered above 60: 2,185; premature exit: 9,259), documents received 818, uploaded 634. PMJJBY & PMSBY: identified 4,36,317, enrolled 73,159 (both covers 47,773; PMJJBY only 10,100; PMSBY only 15,286).
- **Farm:** FPOs 28, members 33,705, member groups 3,282 · IFCs 24, Mahila Kisans 6,818 · CHCs 24, constructed 4, FPOs funded 27 · CAS units 9 · RAS units 5 · PAVKs 5 · bamboo 269 farmers, 16,140 saplings, 99.53 acres · moringa 11 farmers, 12 acres · ultra-low-cost shade nets 60 (villages 30, delivered 60, installed 60, handed over 60, first crop 34) + 7 regular · egg carts 62 (sheet; phases 10 / 40 / 12) and 50 (note) · backyard poultry 672 units paid, ₹30.24 lakh = ₹0.3024 crore, 307 units / 7,392 birds supplied · mother poultry mandals 9 · paddy procurement Kharif 2025-26: 34,127.76 tonnes, 17 FPOs, 33 RSKs, commission ₹106.65 lakh = ₹1.0665 crore, hamali ₹7.75 lakh = ₹0.0775 crore.

## 3. Unit conversions

- ₹ lakh → ₹ crore (÷ 100) for Unnathi (sheet and targets), backyard poultry amount and paddy commission / hamali. The source note of each converted row states the ₹ lakh value. Values keep four decimals (`numeric(20,4)`, OPEN_DECISIONS #207), so nothing is rounded; the portal displays crore with two decimals (₹9.23 crore).
- Acres (bamboo, moringa) and tonnes (paddy) use the new units `acres` and `tonnes`.
- Paddy per mandal = the sum of its RSK rows (the RSK names are not loaded: no RSK register exists).

## 4. Mandal names

All 28 LGD mandals receive at least one row; **no mandal name was left unmatched**. The reviewed table is
`mandal_names.json` (letters-only, case-insensitive match):

| As written | LGD mandal | Kind |
|---|---|---|
| Bhoghapuram | Bhogapuram (4840) | spelling |
| Bondapalle, BONDAPAILLI | Bondapalli (4829) | spelling |
| Cheepurupalle, CHEEPURAPALLI | Cheepurupalli (4827) | spelling |
| Dattarajeru, DATTI RAJERU | Dattirajeru (4823) | spelling |
| Gajapathinagram, Gajapatinagaram | Gajapathinagaram (4825) | spelling |
| L KOTA | Lakkavarapukota (4833) | short form |
| S KOTA | Srungavarapukota (4831) | short form |
| Pusapatirega | Poosapatirega (4838) | spelling |
| Ramabadrapuram | Ramabhadrapuram (4819) | spelling |
| Regidiamadalavalasa | Regidi Amadalavalasa (4786) | spelling |
| Terlam | Therlam (4821) | spelling |
| NELLIMARALA - R + NELLIMARALA - U | Nellimarla (4837) | combined (Swavalambana: 300 + 69 = 369) |
| Vizianagaram | **Vizianagaram Rural (4836)** | lineage: the LGD unit with the 2011 Census code of the old mandal; to confirm (#201) |
| VIZIANAGARAM - R / - U | Vizianagaram Rural (4836) / Vizianagaram Urban (7431) | exact |

Institution, CHC and cluster names keep the DRDA's spelling (e.g. "Bhoghapuram Mandal Samakhya", "Dattarajeru CHC").

## 5. Discrepancies (kept, flagged, to confirm with the DRDA)

| Figure | Values and sources | Shown first |
|---|---|---|
| VOs | 1,196 (CBO Status Report) · 1,188 (PMJJBY & PMSBY sheet) · 1,193 (ACLP document) | 1,196 |
| SHGs | 40,285 (CBO Status Report) · 40,226 (PMJJBY & PMSBY sheet) | 40,285 |
| SHG members | 4,37,546 (CBO Status Report) · 4,36,317 (PMJJBY & PMSBY sheet, = the note's "identified") | 4,37,546 |
| Egg carts grounded | 62 (mandal-wise sheet) · 50 (farm note; the sheet's category columns add up to 50) | 62 |

Each is a separate `proj.aggregate_reports` row with `quality_flag = sources_disagree` and a note naming the other
document(s); the dashboard shows the first and lists the others as alternatives. Row ids are deterministic and their
first hex digit is the precedence (0 = primary) because the dashboard's last tie-breaker is the id (same date, trust and
source). Other observations (OPEN_DECISIONS #215, #216, #218): the Swavalambana sheet has no rows for Rajam, Regidi
Amadalavalasa, Santhakaviti and Vangara (and no row 19); bank-linkage mandal amounts add up to ₹1,607.35 / ₹1,058.61
crore against totals of ₹1,607.37 / ₹1,058.62 (rounding); the CHC note says 4 are constructed and the machinery sheet
lists 4 centres with implements (assumed the same, to confirm); the moringa sheet lists Nellimarla with no figures; the
non-farm note says "Out of 100 identified, 64 grounded" for PMFME seed capital while the sheet has target 100,
identified 200, grounded 64 (the sheet is loaded). Every other sum check of the sheets passes
(`sum_checks.json`, 105 checks).

## 6. IFC villages

88 villages written; 76 matched to LGD villages of the cluster's mandal (47 exact, 23 spelling, 6 by expanding initials),
**12 not matched** and not loaded as cluster areas (listed in each cluster's notes; OPEN_DECISIONS #205):

| Cluster | As written | LGD village | Kind / note |
|---|---|---|---|
| IFC-01 Porali (Dattirajeru) | T.Bhurjivalasa | — | not matched; probably Timiteru Burjavalasa (S. Burjavalasa also exists) |
| IFC-04 Gajapathinagaram | Budipeta | — | not matched; nearest Bhudevipeta |
| IFC-05 Devupalli (Bondapalli) | Gollupalem | — | not matched ("Gollupalem Gittupalli" read as two villages; Gittupalle matched) |
| IFC-06 Bhimasingi (Jami) | Ramayyapalem | — | not matched (possibly a habitation) |
| IFC-07 Nadupuru (Gurla) | Bhupalapuram | — | not matched (possibly a habitation) |
| IFC-10 Mettavalasa (Bobbili) | J Rangarayapuram | — | not matched: two LGD candidates (Janardhana Ranga Rayapuram @ Kintalavanipeta / @ Kunukuvanivalasa) |
| IFC-10 Mettavalasa (Bobbili) | Kothapenta | — | not matched |
| IFC-20 Maidipalli (Santhakaviti) | Maidipalli, Puliti | — | not matched; nearest Mamidipalle, Pullita |
| IFC-21 Z Kumaram (S. Kota) | Jirayathi | — | not matched: two candidates (Jirayathi Kumaram, Jirayathi Mukundapuram) |
| IFC-24 Vepada | Khadakonda, Sanjivmetta | — | not matched |
| IFC-09 Kancharam (Rajam) | G Ch Palli · M Jogivalasa | Garraju Cheepurupalli · Muddadajogi Valasa | initials expanded (only match in the mandal) |
| IFC-10 Mettavalasa | M. Bhurjavalasa | Burjavalasa (Near) Mettavalasa | initials expanded |
| IFC-15 Khasapeta | Talari | Lakkavarapu Kota Talari | the only Talari of the mandal |
| IFC-18 Pusapatirega | Ch Agraham | Chodamma Agraharam | initials expanded (the paddy sheet's RSK "CH AGRAHARAM") |
| IFC-21 Z Kumaram | Z Kumaram | Jirayathi Kumaram | initials expanded |

Spelling matches (e.g. Lakkidam → Lakhidam, Budathanpalli → Budatanapalle, Chinasilam → China Sirlam, Sankli → Sankili,
Vavilapudu → Vavilapadu, MSR Puram → M S Puram) are listed per village in `registers.json`.

## 7. Deliberately not loaded

| What | Why |
|---|---|
| RAS and aqua (CAS) sheets' names, SHG names and phone numbers | Personal data (OPEN_DECISIONS #10); only the per-mandal unit counts are figures. The test checks, with the lead's local extraction, that no such name is in the files |
| Success-story text in the repository | Names and family details; loaded only by `apply.mjs` from the local folder, as drafts without consent (#210). The shade-net PDF has no text to extract |
| SHG-led enterprises (96), products (80), skill trainings (25), enterprise activities (20) | No matching configuration exists (#213) |
| RSK-level paddy rows, egg-cart social-category columns, Swavalambana daily / period columns, PMJJBY daily columns | No register or indicator for them; the category columns do not add up to the total (#202) |
| A Zilla Samakhya register record, VO / SHG records | Not in the sources as records; counts are figures |
| FPO formation dates | Only a year is given (#212) |
| Dashboard tiles | The PD template pins five KPI tiles; proposals in #214 |
| Anything verified or published | Trust stays `reported`; content stays `draft` |

## 8. Applying, re-applying, removing

```sh
cd tools/drda-data/apply && npm ci                     # pg, mammoth, word-extractor (standalone, own lockfile)
$env:DRDA_DATABASE_URL = '<postgres url>'              # never printed; optional DRDA_DATABASE_CA_FILE for TLS
node apply.mjs --load --dry-run --source "<DRDA folder>"   # everything in a rolled-back transaction, with a report
node apply.mjs --load --source "<DRDA folder>"             # load.sql (one transaction) + the story drafts
node apply.mjs --remove [--force]                          # this batch only; --force also removes rows users changed
```

`load.sql` can also be run with `psql -v ON_ERROR_STOP=1 -f load.sql` (no stories). It needs the migrations up to
`20261129400200` and the seeds of this branch first and refuses otherwise. A re-run changes only rows no user has
touched and reports the kept ones. `remove.sql` refuses while other rows reference the batch.
