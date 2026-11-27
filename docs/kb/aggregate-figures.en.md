---
helpKey: programmes.figures
related: [programmes.targets, dashboard.district_overview]
audience: DPM, Module Admin, District Admin, PD, State Admin, APM, District Coordinator
language: en
translation: docs/kb/aggregate-figures.te.md
status: draft (PD dashboard slice 1; editable figures 29-Nov-2026; to be loaded into kb.articles with the Help Centre)
---

# Aggregate figures and strategic targets

**Aggregate figures** (group *Data & reports*) lists the count-level figures of your district: SHGs, entrepreneurs,
strategic targets, credit, FNHW and more, each with its source and trust level. **Strategic targets** (group
*Livelihoods*, `helpKey: programmes.targets`) shows every farm and non-farm programme with identified, achieved and
progress.

## 1. Finding a figure

Figures are shown as **cards in groups** (one group per indicator group; the strategic targets in *Farm* and
*Non-farm*). Click a group's title to open or close it; a group shows its first cards and **Show all** opens the rest
in place. Use the bar at the top to **search**, to filter with the chips (trust level, source, progress), to **sort**,
and to switch between **Cards** and **Table** (your choice is remembered on this computer). On a phone the chips and
sort are under **Filters**. *Showing* switches between this district, the state, or both.

## 2. Updating a figure (District Admin, DPM, Module Admin, State Admin)

Every figure has an **Update** button: on the District overview tiles and tables, on each strategic-target card, in
the figures list and on a scheme's record.

1. Click **Update** next to the figure. The form is already set to that indicator (and programme or sector).
2. The box **Shown on the dashboard now** gives the current value with its trust level, source and date, and the value
   fields **start with that value**. For a target and achieved figure both fields are filled.
3. Correct what changed. The **as-of date** starts with today; change it only if the value describes another date.
4. Type the **source** of the new value (system or document and its date). The source is never copied.
5. Click **Save as reported**. The dashboard shows the new value at once, with its *Reported* badge.

The earlier value is not overwritten: it stays in the figure's **History**, so every change can be traced. A SERP
reference figure is never changed; your newer figure is simply shown in its place.

A figure counted live from a register (marked *Live count from the registers*) has no Update: update the register.

## 3. Correcting or withdrawing a reported figure

Open the figure (click its value or *Source row*).

- **Correct this figure** fixes a mistake in place while the figure is still *Reported*: change the value, the as-of
  date, the period or the source and click *Save correction*. The person who corrects a figure cannot verify it.
- **Withdraw this figure** takes a wrong figure off the dashboard. Give a reason (3 to 500 characters). The dashboard
  then shows the next figure of that indicator, if any. A withdrawn figure stays in the history with its reason.
- A *Verified* figure is not corrected in place: record a new figure with **Update** instead. A verifier can withdraw
  a verified figure with a reason.

## 4. History of a figure

The **History** section on a figure's page lists every row recorded for that indicator (and programme or sector),
newest first: the value, its trust level, as-of date and source, who recorded, corrected, verified or withdrew it, and
which row the dashboard shows now (*On the dashboard*).

## 5. Verifying a figure (PD, DPM, Module Admin, State Admin)

Open a figure with the level **Reported**, check it against its source, and click **Verify**. You cannot verify a
figure you recorded or corrected yourself; someone else must do it. Your name and the time are saved.

## 6. Which figure the dashboard shows

For each indicator the dashboard shows the figure with the **latest as-of date**. On the same date a figure entered by
the district comes before a SERP capture, and the newest entry comes first. Older figures, including SERP reference
figures and earlier verified figures, are listed as alternatives and in the history.

## 7. SERP reference figures

Figures marked **Reference** come from SERP's dashboard or website as captured on the date shown. They are read-only
for everyone. Where two SERP sources show different numbers, both are kept and marked **SERP sources disagree**; some
SERP figures that do not add up are marked **Needs reconciliation**.

## 8. District targets on the board

When your district has set a target for a programme this year, its card shows *District target*: click it to open the
target record, where **Change** is. Holders of the target right see **Set target** on cards without one.

## 9. If something is refused

The portal shows a plain message, for example "You recorded this figure, so someone else must verify it" or "This
figure changed in the meantime". Nothing is lost; the page shows the latest version.
