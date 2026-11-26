# Staff information workbook

Builds the Excel workbook that DRDA staff fill in with the content for their district website: office and leaders, staff, district and DRDA profile, schemes, business support, FPOs, CHCs, IFCs, **lots for buyers**, projects, mandal offices, updates, photos, stories, GIGW pages and sign-off. There is one workbook per district, with the district's mandals already listed from the Local Government Directory (LGD).

## Set up once

```sh
cd tools/staff-template
npm install
```

## Add a district

1. Create `districts/<folder>/staff-information/config.json`:

   ```json
   {
     "lgd_district_name": "Srikakulam",
     "name": "Srikakulam",
     "collector": "",
     "pd": ""
   }
   ```

   - `lgd_district_name` must match the district name in `data/lgd/andhra_pradesh/districts.csv` exactly. The mandal list and the village count come from that LGD data.
   - `name` is the name shown in the workbook.
   - `collector` and `pd` are optional. When given, tab 2 shows them as "Name we have (please check)", so staff confirm or correct them. Leave them empty if they are not known.
2. Build it:

   ```sh
   node build.js <folder>    # one district
   node build.js             # every district that has a config.json
   ```

   The workbook is written to `districts/<folder>/staff-information/DRDA_<Name>_Website_Information.xlsx`. Rebuilding overwrites that file, so don't rebuild over a copy staff have already filled in.

## What is in the workbook

- **Read me:** how to fill it in, a colour legend, and what not to send (Aadhaar, bank accounts, beneficiary details, targets and budgets).
- **Checklist:** one row per tab, with a status (Not started, Collecting, Sent, Approved), who is collecting it and the due date. Formulas count the filled rows in each tab and the sections approved.
- **Yellow** cells are for staff to fill in. **Green** cells are prefilled for staff to check. The **grey italic** row is an example and is not counted.
- Drop-down lists, date checks and red warnings:
  - a photo of identifiable people without written consent;
  - a story without signed consent;
  - an FPO or CHC contact entered without the person agreeing to be shown;
  - a lot marked "In stock" with no tonnes, an "Expected" lot without a range, or a range the wrong way round.
- **8d Lots for buyers:** one row per lot, with exact tonnes for stock in hand and a range for expected harvests. The supplying producer, mandal and contact columns are marked **DRDA only**. Buyers see the district name only (ADR-19).

## Changing the template

Change `build.js`, bump `TEMPLATE_VERSION`, and rebuild. The version and build date appear on the Read me tab, so a returned workbook shows which template it came from. Fonts are Arial. Formulas use only Excel 2007-era functions (`COUNTA`, `COUNTIF`, `LEN`, `SUBSTITUTE`), so they also work in LibreOffice and older Excel.

Checked on 25 Nov 2026: in Excel, 36 formulas with 0 errors for both pilot districts, and the checklist counts and red warnings respond when cells are filled. A build for Srikakulam from config alone also ran. Error messages appear for a missing config and for a misspelt LGD name.
