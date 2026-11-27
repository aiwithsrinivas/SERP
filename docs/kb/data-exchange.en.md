---
helpKey: exchange.centre
related: [institutions.registry, chc.centres, ifc.clusters, entrepreneurs.pipeline, schemes.catalogue, programmes.figures]
audience: District Admin, PD, DPM, Module Admin, State Admin
language: en
translation: docs/kb/data-exchange.te.md
status: draft (Data Exchange slice 1; to be loaded into kb.articles with the Help Centre)
---

# Importing a register with the Data Exchange Centre

Open **Data Exchange** in the left menu (group *Data & reports*). Use it only for **approved export files** supplied to
the DRDA (for example a SERP MIS export or the district's own register). Nothing is fetched from other websites or
systems.

## 1. Before you start

- **Download the template** of the register (Templates tab, `.xlsx` or `.csv`). It lists every column, which are
  required, and what to enter. Your own file does not need the same column names: you pair them in step 3.
- **Import parents first:** the Zilla Samakhya, then Mandal Samakhyas, then VOs, then SHGs; FPOs after the institutions
  that promoted them. A row can only link to a parent that is already in the registry (by its official code).
- Dates as `DD/MM/YYYY` or `YYYY-MM-DD`. Counts only: no member names, no phone, Aadhaar or bank account numbers.
- Up to 5000 rows and 5 MB per file (settings may be lower). Save CSV files as **CSV UTF-8** so Telugu stays readable.

## 2. Upload

**New import** → choose the template, say where the file comes from, choose the file, **Upload and continue**. The file is
read on the server; nothing is written to the registry yet.

## 3. Map, validate and match

Each template column gets a column of your file (suggestions are pre-selected when the names match). Press **Validate and
match**. Every row is checked and compared with the registry: first by **official code**, then by **name and place**.

| Result | Meaning |
|---|---|
| **New records** | No matching record: it will be added |
| **Fill empty fields** | A matching record exists; the file only adds what was empty (or a newer dated count) |
| **No change** | The record already says the same |
| **Conflicts** | The file would **replace** a value, several records could match, or the record is verified. You decide: *Use the file values*, *Keep the record* or *Add as a new record* |
| **Rows with errors** | Something is missing or wrong (unknown mandal, unknown parent code, date, number…). These rows are never written. Download **problems (.csv)**, fix the file and upload it again |

## 4. Commit

The **PD or District Admin** (holders of the commit right) presses **Commit**. A batch that writes more than 200 rows
must be committed by someone other than the person who uploaded it. If a record changed after validation, commit stops
and asks you to validate again: nothing is ever overwritten without a decision.

## 5. Roll back

A committed batch can be **rolled back** (with a reason) while nothing it wrote has changed since: records it added are
removed, values it changed are restored. Once someone edits or verifies one of those records, or links other records to
them, the rollback is refused.

Every batch keeps its file name, checksum, who uploaded, validated, committed or rolled it back, and the counts.

## 6. Templates for CHC, IFC, entrepreneurs, targets and figures (30-Nov-2026)

| Template | One row per | Import first |
|---|---|---|
| **Custom Hiring Centres** | centre (matched by its name inside the mandal) | the FPO, VO or MS that runs it (Institutions) |
| **CHC equipment** | implement of a centre (matched by registration number, then label) | the centres |
| **Integrated Farming Clusters** | cluster (matched by code, then name inside the primary mandal; a new one needs a code and a phase) | the FPO (Institutions) |
| **IFC cluster areas** | village (or further mandal) a cluster covers | the clusters |
| **Women entrepreneurs** | enterprise of an SHG woman (SHG by official code, or by name **and** village) | the SHGs |
| **Scheme targets** | target of a scheme, place and financial year (quarter optional) | enable the scheme for the district (Schemes) |
| **Figures** | figure of an indicator, place and date | — |
| **Mandal-wise target & achievement (DRDA sheet)** | mandal of the DRDA's sheet (members and amount) | — |

- **Same value for every row.** In the Map step a column can take one value for the whole file instead of a column of
  your file: choose *Same value for every row* and type it (e.g. the as-of date, the source or the scheme that the
  sheet states in its title).
- **The DRDA's mandal-wise sheet as it is.** Use *Mandal-wise target & achievement*: Mandal | Target members | Target
  amount | Achievement members | Achievement amount are paired automatically; give the members indicator, the amount
  indicator, the programme, the as-of date and the source once. If the amounts are in **₹ lakh**, set the amount unit to
  *inr lakh*: they are stored in ₹ crore and the source keeps the lakh values. The **Total** row is the district figure;
  delete the serial-number column or leave it unpaired.
- **Other sheet layouts (converter note).** If a sheet does not fit, convert it to the *Figures* template: one row per
  mandal and indicator, with the columns Indicator, Programme (if the indicator has one), Mandal (empty or Total = the
  district), Value or Target + Achieved, As of, Source. Villages written in one cell ("A, B") go on separate rows of
  *IFC cluster areas*.
- **Entrepreneurs' stages.** Give the stage reached and its date; each step is recorded as its own event with its own
  date (an earlier step without a date takes the next later one). An import never moves an enterprise back.
- **Never real data in samples.** Each sample file has one example row marked EXAMPLE: delete it (it can never be
  committed). Remove columns with members' names or phone numbers before uploading: no template asks for them.
- **Who commits.** Committing also needs the right to write the register (for example the right to set targets for
  *Scheme targets*, delegated to the district). If you see "you do not have the right", ask someone who holds both.
- Figures and targets enter as **reported**. Rolling back withdraws imported figures (they stay in the history) and
  removes imported targets, centres, clusters and enterprises.
