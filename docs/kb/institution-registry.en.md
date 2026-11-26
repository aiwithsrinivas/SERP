---
helpKey: institutions.registry
related: [exchange.centre, auth.sign-in]
audience: District Admin, PD, DPM, APM, District Coordinator, Module Admin, IFC Anchor, CRP
language: en
translation: docs/kb/institution-registry.te.md
status: draft (Institution Registry slice 1; to be loaded into kb.articles with the Help Centre)
---

# Using the Institutions section of the portal

Open **Institutions** in the left menu (group *Institutions*). It holds one record for every community institution of
your district: Zilla Samakhya, Mandal Samakhyas, Cluster Level Federations, Village Organisations, Self Help Groups,
Farmer Producer Organisations and Farmer Producer Groups. You see the records of your area; an APM or CRP also sees the
federation above them (their Mandal Samakhya and the Zilla Samakhya), read only.

**Counts only.** In the pilot we record how many members or shareholders a group has, with the date of the count.
We do **not** record members' names, phone numbers, Aadhaar or bank account numbers.

## 1. The overview

| Part | What it shows |
|---|---|
| **Federation structure** | How many records of each level exist (ZS → MS → VO → SHG) and the total of SHG members as reported, with the latest count date |
| **Producer organisations** | FPOs and FPGs |
| **Record health** | Average profile completeness, records below the threshold, without an official code, without a parent, not verified, possible duplicates and records outside their parent's geography |
| **By mandal** | Records per type in each mandal, the average completeness and how many are incomplete |

A new district starts **empty**. Load the approved SERP export or the district's register in the **Data Exchange
Centre** (see the Data Exchange article), or add records one by one. Nothing is ever filled in with made-up numbers.

## 2. Lists

Each type has its own tab. Filter by mandal, status, profile completeness or verification, or search by name or code.
Each row shows the place, the parent institution, the member count with its date and the completeness bar.

## 3. Adding or editing a record

1. Press **Add institution**, choose the type, then fill in the names (English required, Telugu recommended), the
   **official code** (SERP code, CIN or registration number: it is how imports find the record, so nothing is duplicated),
   the formation date and the status.
2. **Place:** choose the mandal, then the village. Only places in your area are listed. Some types are recorded for the
   whole district (the Zilla Samakhya; an FPO may be).
3. **Parent:** choose the VO an SHG belongs to, the MS a VO belongs to, or the MS/VO that promoted an FPO. Only valid
   parents of your district are listed, those in the same place first. Changing the parent keeps the old link in the
   history.
4. **Counts and details:** the member (or shareholder) count needs the date it refers to.
5. Press **Save**. The record is **Reported** until someone checks it.

If a record lies outside its parent's geography (for example an SHG in another village than its VO), it is saved but
**flagged** so that someone can check it.

## 4. Verifying

A PD, DPM or APM (in their mandal) presses **Verify record** after checking it. You cannot verify a record you changed
last: someone else does it. Any later change sends a verified record back to **Reported**. Registrations are verified one
by one in the **Registrations** tab.

## 5. The record page

| Tab | What you find there |
|---|---|
| **Overview** | Counts, registrations, completeness, the federation chain and what is still missing |
| **Profile** | All recorded details, where the record came from (portal or import) and the last change |
| **Registrations** | Registration or licence numbers with authority, dates and compliance (never bank account numbers) |
| **Federation** | Current parents, member institutions and earlier links |
| **History** | Who created, imported, changed or verified the record, and when |

Members, office bearers, documents, bank and finance, meetings and schemes come in later releases.
