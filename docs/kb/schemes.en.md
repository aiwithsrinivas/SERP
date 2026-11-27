---
helpKey: schemes.catalogue
related: [schemes.targets, programmes.targets, programmes.figures]
audience: District Admin, PD, DPM, Module Admin, APM, District Coordinator, IFC Anchor, CRP, State Admin, Super Admin
language: en
translation: docs/kb/schemes.te.md
status: draft (scheme catalogue slice 1; to be loaded into kb.articles with the Help Centre)
---

# Schemes, district schemes and targets

**Schemes** (group *Livelihoods*) lists every scheme, mission and fund line of the **state catalogue** and whether your
district runs it. Open a scheme to see its facts, its stages, the district's setting and its **targets and
achievement** (`helpKey: schemes.targets`).

## 1. Finding a scheme

Filter by **Category**, **Sector**, **Who it reaches** and **In this district**, or search by name, then *Apply*. A fact
that SERP has not supplied yet shows **Not supplied by SERP yet**; the platform never guesses it. Choose *Not supplied*
in a filter to see the schemes still missing that fact.

## 2. Running a scheme in the district (District Admin, State Admin)

On the scheme page, under **In {district}**:

1. Choose **Yes, it runs here** (or **No, not run here**).
2. Optionally give the district's own name for the scheme (English and Telugu). Leave it empty to show the state name.
3. Give the **reason** (for example the order that starts the scheme) and click **Save**.

Disabling keeps the scheme's targets and history. The right to enable is **delegated** by the Super Admin; if it is not
delegated to you, the section is read-only.

## 3. Setting a target (DPM, Module Admin, District Admin, State Admin)

1. On the scheme page click **Set a target** (the scheme must run in the district and have a measure).
2. **Step 1:** choose the **financial year**, the **quarter** (or the whole year) and the **place**: the whole district
   or one mandal. Click *Continue*.
3. **Step 2:** type the **target** in the unit shown (a count is a whole number) and its **source**: the letter, action
   plan or decision and its date. Click **Save target**.

Nothing is filled in for you. There is one target per place and period: if one exists, open it and change it. A new or
changed target is **Reported**.

## 4. Verifying a target (PD, DPM, Module Admin, State Admin)

Open a **Reported** target, check it against its source and click **Verify**. You cannot verify a target you set or last
changed; another person must do it. If someone changes a verified target later, it goes back to *Reported*.

## 5. Achievement is never typed

The **Achieved** column comes from the scheme's figures (the SERP reference figures or the district's own figures on
*Aggregate figures*, with their trust badge and a link to the source row), and later from **counted project units**.
Only figures dated inside the chosen year or quarter count. Progress is shown only when the target and the achievement
have the same unit. Staff without district-wide access to figures (for example an APM) see targets only.

## 6. The state catalogue (Super Admin; a State Admin once delegated)

*Administration → Scheme catalogue (state)* lists every scheme with its code, measure, stages and how many facts SERP has
supplied. **Add a scheme** creates a new catalogue row (a new scheme is data, not a new screen); **Edit** changes names
and facts. Every fact needs its **source**. The code is permanent. Changes apply to every district at once.

## Who can do what

| Action | Who (by default) |
|---|---|
| See schemes and targets | State Admin, District Admin, PD, DPM, Module Admin, APM, District Coordinator, IFC Anchor, CRP (APMs and field staff see district-level targets and their own mandal's) |
| Enable or disable a scheme for the district | District Admin (own district), State Admin, Super Admin (delegated `programme.enable`) |
| Set or change a target | DPM, Module Admin, District Admin (own district), State Admin, Super Admin (delegated `target.set`) |
| Verify a target | PD, DPM, Module Admin, State Admin, Super Admin (never your own) |
| Change the state catalogue | Super Admin; a State Admin only when delegated `programme.catalogue.manage` |
