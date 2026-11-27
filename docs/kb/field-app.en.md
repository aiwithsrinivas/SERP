---
helpKey: fieldapp.app
helpKeys: [fieldapp.app, fieldapp.monitor]
related: [projects.register, auth.sign-in]
audience: CRPs, IFC Anchors, APMs, District Coordinators (field app); APM, PD, DPM, District Admin (Sync monitor)
language: en
translation: docs/kb/field-app.te.md
status: draft (field app slice 1 and the Wave 3 wiring, 30-Nov-2026; to be loaded into kb.articles with the Help Centre)
---

# The field app: install it on your phone and work without signal

The field app is the portal's phone app. You sign in with your usual portal account; there is no separate password. It
saves your updates **on the phone first**, so you can work where there is no signal. They are sent by themselves when
there is signal.

## 1. Install it on an Android phone

1. Open **Chrome** on the phone and go to the portal address your district gave you. Sign in as usual.
2. In the portal menu choose **Field ops → Open the field app** (or go to `/f` after the portal address).
3. Install it:
   - If the app shows **Install the app** (under **Me**), tap it and confirm.
   - Otherwise open the Chrome menu (**⋮**) and choose **Install app** or **Add to home screen**.
4. The app now has its own icon (green square, **DP**) on the home screen. Open it from there.

On an iPhone: open the portal in Safari, tap **Share**, then **Add to Home Screen**.

Open the app once **where there is signal** after installing: it then keeps its pages on the phone for use without signal.

## 2. The four tabs

| Tab | What it is for |
|---|---|
| **Today** | Greeting, cards that need you (not synced for a long time, updates the office could not accept, updates waiting for signal), and the main actions. *My tasks* appears here when the tasks module is switched on. |
| **Update** | Record an update for a project or an entrepreneur: progress, a problem, or the next stage. |
| **Sent** | Everything saved on this phone: needs attention, waiting to send, sent. *Sync now*, and the last five syncs. |
| **Me** | Language (తెలుగు / English), install, this phone's id and app version, sign out. |

The line at the top always shows the sync status: **Synced 08:12** (green), **n waiting** or **No signal** (amber), or
**n need attention** (red). Tap it to sync now.

## 3. Record an update

1. **Update** → search or pick the project or entrepreneur (only those of your area are listed; no names of people).
2. Choose what happened: **Progress**, **Problem**, or **Next stage** (shows the stage it moves to).
3. Write a short note (at most 300 characters; no names, phone or bank numbers) and the day it happened.
4. **Save and send**. You will see one of:
   - *Sent. The office can see it now.*
   - *Saved on this phone. It will be sent when there is signal.*
   - *Saved, but the office could not accept it.* (see section 4)

Updates from CRPs and APMs wait for review by the DPM or PD, as in the portal.

## 4. When the office cannot accept an update

Sometimes the server refuses an update, for example because the stage was changed by someone else meanwhile, or another
stage change is already waiting for review. The update is **never thrown away**: it stays under **Sent → Needs attention**
with the office's message. Read it, then **Try again** (for example after the review) or **Remove from phone**.

Sending the same update twice never creates a second copy: if the office already had it, the app says *Already received
earlier*.

## 5. Signing out

**Me → Sign out** removes this app's saved updates and pages from the phone. If some updates are **not sent yet**, the
app warns you first and signs out only if you confirm that they will be lost. Sync first when there is signal.

## 6. For supervisors: the Sync monitor

**Field ops → Sync monitor** (APM: your mandal; PD, DPM, District Admin: the district) lists every field phone: the
person, place, phone id, app version, last sync, and what the phone reported at that sync (waiting, needing attention).
Phones not synced within the district's threshold (24 hours by default) and field staff who never opened the app are at
the top. The page shows only what each phone reported at its last sync: work on a phone without signal is not visible
until it syncs. If something is urgent, phone the person.

## 7. Record a visit

1. **Today → Record a visit**. Choose what you visited (an IFC cluster, a CHC centre or a project unit of your area), or
   **No particular group or centre** and then the village, mandal or district.
2. Choose why you went (monitoring, verification, joint inspection, handholding or training, fund verification).
3. Write what you found and what happens next (at most 300 characters; no names, phone or bank numbers of members) and the
   day of the visit.
4. **Location (optional):** only if you tick **Keep my location with this visit** does the phone ask for your location.
   *Approximate (about 1 km)* is the default; *Exact* is seen only by the reviewers of your area. Without the tick nothing is
   kept. The location works without signal; it is saved with the visit.
5. **Save and send**: sent now, or saved on the phone and sent when there is signal.

## 8. Send a report

1. **Today → Send a report** (or **Send the report** on a task, see section 9).
2. Choose the report form, the month and the place, then **Start the questions**.
3. Answer one step at a time: **Next** checks only the questions of that step. Questions that do not apply are skipped.
4. On **Check and send** you see every answer with **Change**. Tap **Send the report**.
5. It is sent now, or saved on the phone and sent when there is signal. In the portal it waits for review (*With the
   reviewer* under **Sent**). Keep the page open until you tap Send: answers are not kept if you close it before.

## 9. My tasks

**Today** lists your open tasks, soonest first, as of the last time the page loaded (sync to see new ones):

- A task **without a form**: tap **Mark done**. Without signal it shows *Marked done · waiting for signal* and goes later.
- A task **done by a report**: tap **Send the report**. The form and month are filled in for you; when the report is sent, the
  task closes by itself. If the task was cancelled meanwhile, the report stays under **Sent → Needs attention** with the
  reason.
- A task from a project milestone closes when the project reaches the milestone.

**All my tasks in the portal** opens the full task list (needs signal).

## Limits of this version

No PIN lock on the phone yet, no photos from the phone, no drafts kept after closing a report, and groups (SHGs, VOs) are
not offered as visit subjects yet. The threshold is changed by the Super Admin only for now.
