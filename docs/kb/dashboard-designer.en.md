---
helpKey: dashboard.designer
helpKeys: [dashboard.designer, dashboard.district_overview]
related: [portal.dashboard, core.delegation, programmes.figures]
audience: District Admin, State Admin, Platform Super Admin
language: en
translation: docs/kb/dashboard-designer.te.md
status: draft (dashboard designer slice 1; to be loaded into kb.articles with the Help Centre)
---

# Dashboard designer

**Administration → Dashboard designer** arranges the widgets of the **role dashboards** without code: which KPI tiles,
tables and notes a dashboard shows, in which order and at which size. The designer **only arranges and chooses**. It never
changes a figure, its trust badge or its source: those stay exactly as recorded on **Aggregate figures**. Nothing you do
here reaches the public website.

## State template and district variant

Every role dashboard (for example the *District overview*, shown to users who hold `dashboard.district.view`) has:

- a **state template**, which every district uses, and
- optionally a **district variant** for one district. When a district has a published variant, its users see the variant
  instead of the state template.

The list shows both, with **Shown to this district now** on the one your district's users see.

Who may change what is set by the Super Admin in **Delegation** (capability *Design dashboard layouts*,
`dashboard.customise`): by default the **District Admin** designs its own district's variant and the **State Admin** the
state templates and any variant. Others can open the designer read-only if they hold the permission.

## Start a district variant

1. Open **Dashboard designer** and choose **Create the district variant** on your district's card.
2. Version 1 of the variant is an exact copy of the state template and is published at once, so nobody sees a change.
3. Version 2 opens as a **draft**. Nobody sees a draft until you publish it.

## Edit the draft

- **Add a widget**: search the palette (for example "KPI" or "note"), choose **Add**, fill in its settings and save. A
  widget that may appear only once on a layout (such as the strategic-targets board) says so instead of offering *Add*.
- **Settings**: pick indicators from the **indicator registry**. Each choice shows what your district has now, for example
  *Reference · SERP dashboard · 24 Nov 2026* or *Awaiting DRDA data*. Only indicators the widget can show are offered; the
  database checks every choice again.
- **Move up / Move down** change the order (buttons; no dragging is needed). **Small / Medium / Full width** change the
  size on wide screens; phones always show one column.
- **Remove** takes a widget out of the draft.
- A **text note** has an English text and, optionally, a Telugu text. It is plain text and shows no figures.

A widget never invents a number: with no data it shows **Awaiting DRDA data**, like the rest of the dashboard.

## Preview, publish, restore

- **Live preview** draws the draft with your district's real figures, exactly as readers see it (no *Update* buttons).
  Switch between **Desktop** and **Phone** width.
- **Publish…** asks you to confirm and lets you note what changed. The previous version becomes an *earlier version* and
  stays in the history.
- **Version history** lists every version with who published it and when. **Preview** shows any version;
  **Restore version N…** copies it into a new published version (the history is never rewritten). Publish or discard an
  open draft first.
- **Discard draft…** drops the draft; the published version stays.

## Good to know

- The dashboard a user gets is still chosen by **permission**, never by role name.
- Every step (draft, widget change, publish, restore) is recorded in the audit log with who and when.
- The full strategic-targets page (**Strategic targets**) is not changed by the designer.
