# MOBILE ARCHITECTURE

| | |
|---|---|
| **Users** | CRPs and IFC Anchor Persons (primary), APMs and Coordinators (secondary) |
| **Devices** | Low/mid-range Android (majority), some iOS · patchy 2G/4G in tribal mandals |
| **Status** | Phase 0: recommendation; decision needed (OPEN_DECISIONS #4) |

## 1. Recommendation: two steps

| Step | What | When | Why |
|---|---|---|---|
| **Step A: mobile-first PWA** inside the portal (`portal.[domain]/d/{d}/field`) | Installable web app with an offline draft store (IndexedDB), a background sync queue and camera capture | Pilot (Phase 5) | Fastest to put in CRPs' hands. No store approval. Same codebase. Validates forms and workflow with real users. |
| **Step B: native app** with **Expo (React Native)** | Android + iOS app with SQLite, robust background sync, better camera/GPS, device binding | Phase 8, after the pilot proves the forms | Reliable offline on low-end Android. Push notifications. Play Store distribution. Shares TypeScript, Zod schemas, the forms schema and the API with the web. |

**Capacitor vs React Native.** Capacitor would wrap the web UI quickly, but the field workload (large offline queues, photos, background sync on low-RAM Android) is where native storage and background tasks matter. Expo React Native is recommended for Step B. A short proof of concept (2 weeks) at the start of Phase 8 confirms the choice.

## 2. What is available offline

| Data | Offline? | Notes |
|---|---|---|
| User's assignments (villages, SHGs, clusters) | ✅ | Names and IDs only. No member PII beyond what the form needs. |
| Published form versions for the user's tasks | ✅ | Versioned, so a form changed mid-month doesn't break drafts |
| Tasks due in the next 30 days | ✅ | |
| Drafts and outbox | ✅ | Encrypted at rest (SQLite + SQLCipher / secure storage key) |
| Evidence photos pending upload | ✅ (limited) | Compressed to ~200–400 KB. Cap per device. |
| Dashboards, other users' data, member lists | ❌ | Online only |

## 3. Sync design

```mermaid
sequenceDiagram
  participant App
  participant Q as Local outbox
  participant API as Supabase (RPC + Storage)
  App->>Q: Save report (client_uuid = UUIDv7, form_version, payload, evidence refs)
  Note over Q: works fully offline
  loop when online
    Q->>API: upload evidence (resumable), get storage paths
    Q->>API: rpc submit_report(client_uuid, ...)
    alt new client_uuid
      API-->>Q: 201 created (server id, workflow state)
    else client_uuid already exists
      API-->>Q: 200 already received (idempotent, no duplicate)
    end
  end
  API-->>App: pull changes since last_sync_at (tasks, returned reports, form versions)
```

- **Idempotency:** `client_uuid` is unique in `data.form_submissions` and `field.reports`, so retries never create duplicates.
- **Conflicts:** field reports are append-only submissions (no shared editing), which removes most conflicts. A report returned for correction is pulled down. The CRP's resubmission creates a new version linked to the original.
- **Master-data edits** (e.g. SHG details) made offline are queued as *change requests* that need verification, never as direct overwrites.
- **Sync log:** `field.sync_log` per device. The portal's Sync Monitor (§6.3) shows stuck devices.
- **Clock skew:** server timestamps are authoritative. Device time is stored as `captured_at_device` for evidence only.

## 4. Device security

PIN or biometric unlock after login · device binding (one active device per field user, admin reset) · remote wipe of the local store on off-boarding (next sync) · no screenshots on sensitive screens (Android `FLAG_SECURE`, optional) · local data purged 30 days after sync.

## 5. Low-bandwidth UX

Text-first screens · image upload on Wi-Fi only (optional setting) · progress shown for each queued item · Telugu as the default language · large touch targets (48 px) · works on 5-inch screens.

## 6. Simple screens (owner decision, 25-Nov-2026)

The field app is for people who may use it once a day, outdoors, on a 5-inch phone, often without signal. Everything follows from that. (Prototype: `#field`; screen map in PORTAL_SCREEN_INVENTORY §4.)

| Rule | What it means |
|---|---|
| **Five tabs, one job each** | Today · Groups · Report (centre button) · Sent · Me. Drafts, outbox, sent history and returned reports live together under *Sent*; notifications appear as cards on *Today*. No menus, no dashboards, no figures. |
| **Today is a to-do list** | Order: reports sent back for correction (with the reviewer's comment and *Fix and send again*) → unfinished draft (*Continue*) → **New report** → tasks due today/tomorrow (tick to finish) and planned visits (*Check in*). Nothing else. |
| **One question group per step** | A report form shows one step at a time with *Step n / N* and a progress bar. Questions that do not apply are skipped (e.g. meeting not held → no attendance, savings or photo). The last step is *Check and send*: every answer with *Change*. |
| **Tap, don't type** | Choices are big buttons (Yes/No, options, the user's own groups and projects). Numbers use − / + steppers with a numeric keypad. Free text only where nothing else works, and short (≤ 300 characters). |
| **Clear errors** | *Next* checks only the current step: "Please answer this" under the missing question. Optional questions say "(optional)". |
| **Always saved** | Every answer is saved on the phone as it is given. Closing a form keeps the draft. *Send* with no signal puts the report in *Waiting for signal*; it goes automatically when signal returns, and the user is told. |
| **Status in plain words** | Top bar: *Synced 08:12* / *n waiting* / *No signal* (tap to sync; §6.2). Report status: *Waiting* · *With APM* · *Accepted* · *Sent back*. |
| **Fixing a returned report** | Opens the same form with the answers filled in and the reviewer's comment on top, at the step the comment is about (e.g. the photo step). Sending again creates a new version linked to the original (§3). |
| **Touch and type** | ≥ 52 px buttons (≥ 56 px tab bar and answer buttons), 16 px+ text, light display by default (outdoor glare), dark available. Telugu and English; the choice is kept per user. |
| **Privacy** | Group names, sizes and status only. No member names, phone, Aadhaar or bank numbers on the phone. PIN lock on open; *Forgot PIN* → APM reset (§4). |
| **Configuration, not code** | Report types, steps, questions and "skip if" rules come from published form versions (forms engine); the prototype's four forms are samples. Which tabs and report types a user gets follows their permissions and assignments: a district without an SHG registry offers only the reports that need no group. |
| **Who gets it** | Permission `field.app.use`: CRPs and IFC Anchors (primary), APMs and District Coordinators (secondary). PD, DPM, District Admin, State Admin and Super Admin can open it to preview and support field staff. Partners and Module Admins do not get it. |

### 6.1 From the phone to the review queue (25-Nov-2026)

A report sent from the field app goes straight into the portal's **Approvals** queue. There is no separate inbox for field reports. (Prototype: send from `#field`, review in `#approvals`.)

| Step | Phone (field app) | Portal (Approvals) | Workflow state (`field_report`, DATABASE_DESIGN §7) |
|---|---|---|---|
| Saved, no signal | *Waiting* (outbox) | Not shown: the report is still on the phone | none yet (local only) |
| Sent | *With APM* | Row with a **Field app** tag, the sender, mandal · group and days waiting; counted in the Approvals badge and the dashboard *Needs your action* card | `submitted` → `under_review` |
| Reviewer opens it | (no change) | Review panel: every answer as the sender saw it, evidence (photo, location), history, comment box with ready-made reasons | `under_review` |
| Returned | *Sent back* card on Today, with the reviewer's comment and *Fix and send again* | Status *Returned*. A return needs a one-line comment; the reviewer cannot send one back without it | `correction_required` |
| Sent again | *With APM* · *sent again* | Back in the queue as **version n**, with "You asked: …" above the answers | new version linked to the original → `submitted` |
| Verified | *Accepted* | Status *Verified*; the figures count as verified on the trust ladder | `verified` (→ `approved` → `closed` where the workflow needs it) |

- **Who reviews what:** the queue is filtered by the reviewer's geography, not by role name. A role with mandal scope (APM) sees reports from its own mandal; district roles (PD, DPM, District Coordinator, Module Admin) see the whole district. Verify and return need the verify right on field reports (ROLE_PERMISSION_MATRIX: `V`). State Admin and District Admin can open a report but not verify or return it.
- **Never your own:** a submitter cannot verify or return their own report (`wf.transition` RPC, ROLE_PERMISSION_MATRIX §4).
- **Every change is logged:** sent, returned (with the comment), sent again (version) and verified, with who and when. The review panel shows this history, and it is written to the audit trail. Events `field_report.submitted`, `field_report.returned` and `field_report.verified` feed notifications and the Report Verification Assistant (PLATFORM_CONTROL_INTEGRATIONS_AI §3), which only *suggests*; a person decides.
- **Getting it back to the phone:** the next sync pulls returned reports and status changes (§3). Push notification is in-app only until WhatsApp/SMS is approved (DESIGN_DIRECTION, notifications).
- **Prototype limits:** the queue holds one district's sample field reports next to the older sample approvals. Sync is simulated inside the page (§6.2), with switches on *Me* for "no signal" and "mobile data". There is no server, device ID or real upload.

### 6.2 Sync status on the phone (25-Nov-2026)

The phone keeps its own copy of every report's status. The server copy is what the portal shows. They meet only at a sync, so the phone and the reviewer each always know what the other has seen. (Prototype: `#field`. Use the switches on *Me* to try no signal and mobile data.)

| What | How it works |
|---|---|
| **When it syncs** | When the app is unlocked, when signal returns, right after *Send*, when the Wi-Fi or photo setting changes, and when the user taps the status in the top bar, *Sync now* on *Sent*, or *Sync now* on *Me*. The live app also syncs in the background about every 15 minutes while open, and again when it comes back to the foreground. |
| **What one sync does** | (1) Push reports waiting on the phone (idempotent `client_uuid`, §3). (2) Upload photos, unless *Upload photos only on Wi-Fi* is on and the phone is on mobile data. (3) Pull status changes made in the portal (*Sent back* with the comment, *Accepted*) and new tasks or form versions. (4) Record the time and what moved. |
| **Top bar** | One tappable status: *Synced 08:12* (green) · *n waiting* (amber: reports or photos not yet on the server) · *No signal* (amber) · *Synced 22 Nov 07:52* (amber, when the last sync is older than the district's stale threshold, 24 h by default; §6.4). |
| **After a sync** | A short message says only what changed: "Synced: 1 sent · 1 sent back", or "Synced: up to date". With no signal: "No signal. Will sync when there is signal." |
| **Photos on mobile data** | The report goes now and the photo follows on Wi-Fi. The confirmation says so, and the report shows *Photo waits for Wi-Fi* under *Sent*. The reviewer sees "Photo still on the phone (waits for Wi-Fi)" instead of the photo. |
| **Not synced for too long** | When the last sync is older than the district's stale threshold (§6.4), *Today* shows a "Not synced since …" card at the top with *Sync now*. This tells the user that reviews and returned reports may be missing. |
| **Me → Sync** | Last synced · reports waiting to send · photos waiting for Wi-Fi · *Sync now* · the last five syncs and what each moved. Support staff ask for this screen first when a CRP says something is missing. |
| **What the reviewer sees** | Approvals tags a returned report with "not yet on the phone" until the sender's phone syncs. The review panel then says "Their phone has it". The report history records "Phone received the return", and photo uploads that come later. |
| **Server side** | Each sync writes `field.sync_log` (device, time, pushed, pulled, failures). The portal's Sync Monitor (§6.3) lists devices that have not synced within the stale threshold, so APMs can call those CRPs. |

### 6.3 Sync monitor in the portal (25-Nov-2026)

*Field ops → Sync monitor* (prototype: `#syncmon`) has one row per field phone (CRPs and IFC Anchors). It shows only what the server knows, which is what each phone reported at its last sync. Work on a phone with no signal is not visible until that phone syncs, and the page says so.

| Part | What it shows |
|---|---|
| **Scope** | Built from the viewer's geography, not their role name. APM: own mandal. PD, DPM, District Admin: the district. State Admin and Super Admin: the district selected in the switcher. Permission `field.sync.monitor`. Module Admin, District Coordinator, Partner, CRP and IFC Anchor do not get it. |
| **Summary** | Phones · not synced within the threshold (including phones that never synced) · photos still on phones · returns not yet seen by the sender. The menu item shows a count of phones not synced for the threshold or longer. |
| **Filters** | All · Not synced *threshold*+ · Photos still on phone · Returns not yet seen · Last sync failed, each with a count, plus search by name, mandal or device. The oldest sync is listed first, so the problems are at the top. |
| **Row** | Person and role · device ID · app version (an *update* tag if it is behind) · mandal · last sync time and how long ago · status (*OK*, *Needs a sync*, *Last sync failed*, *Not synced threshold+*, *Never synced*) · photos on the phone · returns not yet seen. |
| **Log** | The last five syncs for that phone from `field.sync_log`: time and what moved, or the failure reason. For a phone that never synced: "check the app is installed and the user has logged in once". |
| **Remind** | Shown only on rows that need attention. Sends an in-app reminder ("Please open the field app where there is signal so it can sync") and writes it to the audit trail. The page says the reminder reaches the phone only at its next sync, so the reviewer should phone the person if it is urgent. Phone numbers come from the staff record and are not shown here. |
| **Linked from** | Approvals: a returned report tagged "not yet on the phone" links to the monitor. |
| **Data** | `field.sync_log` plus per-device state: last sync, app version, photos pending upload, returns not yet pulled. No location, battery or other device data is collected for the monitor. |

Prototype: the prototype's own phone (CRP 25 · Seethampeta in Manyam) is live and changes as you use `#field`. Every other row is deterministic sample data.

### 6.4 Stale-sync threshold per district (25-Nov-2026)

How long a phone may go without syncing before it counts as "not synced" is a setting, not code. Districts differ: in tribal mandals with poor coverage, two or three days can be normal.

| | |
|---|---|
| **Setting** | `core.settings` key `field.sync.stale_hours` (DATABASE_DESIGN §7.1). Allowed values: 12 h · 24 h · 2 days · 3 days · 7 days. Any other value is rejected (server-side Zod and a database check). |
| **Platform default** | 24 h. Only the Platform Super Admin can change it (permission `field.sync.platform_default`). |
| **District override** | PD, District Admin and Super Admin can set a value for their district or go back to the platform default (permission `field.sync.configure`). A district's own value always beats the platform default. A State Admin or District Admin gets this right only through `core.delegation_policies`. |
| **Where it is edited** | At the top of the Sync monitor (§6.3). Everyone else sees the value, who set it and when, read-only ("Set by the PD or District Admin"). |
| **What it drives** | The Sync monitor's *Not synced …+* count, filter, row status and menu badge, plus the field app's amber top bar and "Not synced since …" card on *Today*. All labels show the current value (e.g. "Not synced 2 days+"). |
| **Audit** | Every change records the old value, new value, who and when (`audit.events`). The page shows the last change. |

## 7. Slice 1 as built (30-Nov-2026, local only)

Step A has started: the field app runs **inside the portal** at `/f/{district}` (module `fieldapp`, modules/fieldapp/README.md;
OPEN_DECISIONS #260–#273). What it implements of §2–§6, and what it does not yet:

| Part | Built in slice 1 | Not yet |
|---|---|---|
| Install (§1) | Web app manifest (`/f/manifest.webmanifest`: standalone, scope and start `/f/`, icons from the brand mark), install button where the browser offers it, Android / iPhone hints | Store app (step B) |
| Offline (§2) | The user's own working set (projects and units they may update, no names of people) inside the pages the service worker keeps; the outbox in IndexedDB. **Wiring (30-Nov-2026):** also the user's places (from their assignments), visit subjects (IFC clusters, CHC centres, project units), the published field-report forms and the user's open tasks, rendered into the kept pages | Institutions as subjects (#341), photos offline; encryption at rest (#263) |
| Sync (§3) | Items with a `client_uuid` made on the phone, replayed in order through `POST /f/api/sync` into the security-invoker `portal.*` functions (idempotent: a replay returns the existing row); refusals kept as *needs attention* with the server's message, never dropped; temporary failures retried with back-off; `field.sync_log` per item and per sync (DATABASE_DESIGN §8.2) | Pull of returned reports, tasks and form versions; evidence upload |
| What works offline now | **Project / entrepreneur updates** (`portal.proj_record_event`: progress, problem, next stage); **since the wiring (30-Nov-2026): visits** (`portal.field_save_visit`), **field reports sent** (`portal.field_save_report` with `p_submit`; with a task id the database closes the form task) and **Mark done** of a task without a form (`portal.work_mark_done`), all idempotent on `client_uuid` and feature-detected by the capability check | Report drafts kept across closing the app (#342), the returned-report loop |
| Device security (§4) | Sign-out clears the outbox and every field-app cache, after warning about unsent items; cached pages cleared when a page lands on the sign-in page; automatic syncs never keep an idle session alive | PIN / biometric lock, device binding, remote wipe (#264) |
| Low bandwidth (§5) | Text-first screens, 48 px+ targets, plain links, small pages; Telugu and English | Photos on Wi-Fi only (no photos yet) |
| Screens (§6) | Today · Update · Sent · Me, the status line (§6.2: *Synced 08:12* · *n waiting* · *No signal* · amber when older than the threshold · *n need attention*), *Not synced since …* card. **Wiring:** *Record a visit* and *Send a report* (the shared `FormRenderer`, `layout="steps"`: Step n / N, Next checks the step, *Check and send*) as quick actions on Today, and the **My tasks** card (Mark done; *Send the report* for a form task, which carries the task id) | *Groups* tab and the centre *Report* button, returned-report loop (§6.1) |
| Sync monitor (§6.3) | `/d/{district}/field-sync`: one row per phone in the viewer's geography (APM mandal; PD, DPM, District Admin district; State and Super Admin any), never-synced field users, the phone's counts at its last sync, refusals in 7 days, last five syncs, status filter | Remind, photos and returns columns, update tag (#270) |
| Threshold (§6.4) | `core.settings field.sync.stale_hours` (seeded 24, database check 12/24/48/72/168, district override wins), shown read-only | The editor and `field.sync.configure` (#266) |

The service worker (`apps/portal/public/sw.js`) is verified only under `next dev`; production behaviour is a release check
(#271). Background Sync only wakes an open app (#265).

**What the phone can do after the Wave 3 wiring (30-Nov-2026, local only).** Four outbox kinds, each a security-invoker
`portal.*` function idempotent on the phone's `client_uuid` (`apps/portal/src/lib/fieldapp/registry.ts`, OPEN_DECISIONS #273):

| On the phone | Sent to | Permission | Notes |
|---|---|---|---|
| Record an update | `portal.proj_record_event` | `proj.event.create` | As slice 1 |
| Record a visit (`/f/{d}/visit`) | `portal.field_save_visit` | `field.visit.create` | A subject (IFC cluster, CHC centre, project unit) or a place from the user's assignments; purpose; a short note; the day. **Location only after the consent tick** (owner decision #244: `Permissions-Policy: geolocation=(self)` on `/f` and `/f/*` only); the reading is taken on the phone and queued with the visit (works without signal); *Approximate* is rounded to 0.01° on the phone and in the database, *Exact* makes the row restricted |
| Send a report (`/f/{d}/report`) | `portal.field_save_report` (`p_submit`) | `field.report.create` | Forms of purpose `field_report` the user may send; the month and the place, then the questions one step at a time. `?task=<id>` (from *Send the report*) fixes the form and the month and carries the task id: on send the database closes the task (`work.complete_from_report`, #246); its refusal keeps the report on the phone as *needs attention* (#343) |
| Mark done (Today → My tasks) | `portal.work_mark_done` | `work.task.mine` | Only tasks without a form and not from a milestone; the replay returns *already received* (`work.tasks.done_client_uuid`, #340) |

The pages read nothing from the query string on the server (the service worker keeps one copy per path), so `?task=` is read
on the phone. Everything is checked again by the database (RLS, the field and task guards). e2e: `apps/portal/e2e/field-app.spec.ts`
(visit with location, report in steps and Mark done saved offline, sent once when signal returns, forced replay of all three =
*already received*, the office sees each once).
