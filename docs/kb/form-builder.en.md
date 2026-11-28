---
helpKey: field.forms
helpKeys: [field.forms]
related: [field.reports, field.app, core.delegation, work.tasks]
audience: District Admin, State Admin, Platform Super Admin
language: en
translation: docs/kb/form-builder.te.md
status: draft (form builder, Wave 4; to be loaded into kb.articles with the Help Centre)
---

# Forms: build and publish report forms

**Administration → Forms** lists the report forms your field staff fill in, in the portal (*Field work → New report*) and
on the field app. There are two kinds:

- **State forms** are the same in every district and are kept by the Platform Super Admin. Until SERP supplies the
  official report formats, the two state forms are clearly marked **Sample form**.
- **District forms** belong to your district only. A District Admin (or a State Admin) builds them here.

Each card shows the form's status (*Published*, *Draft*, *Switched off*), the version that is offered now and how many
task templates and submissions in your district use it. *Read only* means you can look at the form but not change it.

## Make a new district form

1. Select **New form**.
2. Give it a **short name** (lower-case letters, digits or `_`). It becomes part of the form's key, for example
   `field.<district>.monthly_visit`, and never changes.
3. Choose the **kind of report**, and enter the title in **English and Telugu** (a description is optional).
4. Choose **who fills it in** and **who reads the answers** (the suggestions are those of the state forms).
5. Select **Create and open the builder**. The form starts as **draft version 1** with one question.

## The builder

- **Add a question**: choose the type (text, number, count, date, one choice, yes / no, several choices) and select
  **Add a question**. The editor opens under the question.
- **Edit** a question: the question and its help in English and Telugu, *An answer is required*, limits (longest
  answer, smallest / largest, decimal places, unit, fewest / most choices, no future date) and, for choices, the options
  with a code and an English and Telugu label.
- **When is it shown?** Tick *Show it only when an earlier answer matches*, choose the earlier question, then *equal to*,
  *not equal to* or *one of* and the value(s). A question that depends on another one is only asked when that one is
  answered and matches.
- **Order**: use the **↑** and **↓** buttons (they work with the keyboard; nothing needs dragging). At the top or bottom
  of a section a question moves into the next section.
- **Remove**: if the question already has answers in earlier versions, you are told how many. Their answers stay with
  their version; the new version simply does not ask it.
- **Checks** lists every problem as you go, and the **Telugu text that is missing**. A version can be saved with
  missing Telugu but not published.

## Test it with answers

The **Preview** on the right (below on a phone) is the real form, exactly as staff see it: one page as in the portal, or
steps as on the field app. Answer it, then:

- **Check answers** shows the errors the browser finds (*as sent*: required answers needed; untick it to check as a draft);
- **Check with the database** asks the database, which checks every report the same way, and tells you whether it gives
  the same errors.

Nothing you type in the preview is saved.

## Save and publish

- **Save draft** at any time. If someone else saved the draft first, reload the page.
- **Publish…** shows what changed against the published version and, if questions with answers are removed or change
  type, asks you to confirm. Select **Publish version N**.
- A published version **never changes**. New reports use it at once, in the portal and on the field app; reports already
  started or sent keep the version they were filled in with. A phone that still has the older version can still send it.

## Change a published form

On the form's page select **Start a new version**: a draft copied from the newest version opens in the builder. Use
**Compare versions** to see what changed between any two versions, and **Preview** to look at an old one. **Retire** a
version when no new report may use it any more, and **Switch off** a form to stop offering it altogether. A draft you no
longer want can be **discarded**.

## Who may build forms

District forms need the **Forms** permission (`field.form.manage`) for the whole district **and** the power
**Build the district's own forms** (`forms.manage`) on **Settings → Delegation**. By default the District Admin and the
State Admin have it; the PD, DPM and Module Admin do not. Only the Platform Super Admin changes state forms. Every change
is recorded in the audit trail.
