---
helpKey: exchange.centre
related: [institutions.registry]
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
