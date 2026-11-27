# Module `fieldapp`: the installable field app (slice 1)

MOBILE_ARCHITECTURE §1 step A, §3, §6; ADR-09; DATABASE_DESIGN §8 (`field.sync_log`); ROLE_PERMISSION_MATRIX §3.

A mobile-first PWA **inside the portal** (same origin, same session, same RLS; no new sign-in) with an offline outbox, the
phone's sync status, and the portal's Sync monitor.

| Part | Where |
|---|---|
| Manifest (sidebar entries, permissions) | `modules/fieldapp/manifest.ts`: *Open the field app* (`fieldapp.use`, `/d/{d}/field` → `/f/{d}`), *Sync monitor* (`fieldapp.sync.monitor`, `/d/{d}/field-sync`) |
| Phone screens | `apps/portal/src/app/(field-app)/f/[district]/`: Today, Update (record an update), Sent (sync status), Me (language, install, phone id, sign out); `/f` start page, `/f/offline` fallback |
| Manifest file | `GET /f/manifest.webmanifest` (scope and start URL `/f/`, standalone, icons in `public/fa-icons`, made by `scripts/gen-fieldapp-icons.mjs` from the brand mark) |
| Service worker | `apps/portal/public/sw.js` (hand-written; registered with scope `/f/`; headers in `next.config.ts`) |
| Outbox | `apps/portal/src/lib/fieldapp/outbox.ts` (logic), `idb.ts` (IndexedDB), `browser.ts` (transport, worker helpers), `components/fieldapp/fa-provider.tsx` (when to sync) |
| **Kind registry** | `apps/portal/src/lib/fieldapp/registry.ts`: one entry per kind of offline action |
| Sync route | `POST /f/api/sync` (`app/(field-app)/f/api/sync/route.ts`), `GET /f/api/capabilities` |
| Server | `apps/portal/src/server/fieldapp.ts` (capabilities, working set, applier, monitor reads) |
| Database | `supabase/migrations/20261130300000_field_sync_log.sql`, `20261130300100_portal_fieldapp_rpc.sql`; pgTAP `270_field_sync_log.test.sql` |
| Tests | Vitest `apps/portal/test/fieldapp-outbox.test.ts`; Playwright `apps/portal/e2e/field-app.spec.ts` |

## How sync works

1. The phone saves an action in IndexedDB (`serp-fieldapp` → `outbox`) with a `client_uuid` made on the phone, the account
   (`userId`), district, kind and payload. It works with no signal.
2. When there is signal (app opened, `online` event, right after Save, the status tapped / *Sync now*, back in the
   foreground, every minute for items whose back-off is over, a 15-minute check-in, Background Sync where available) the
   outbox sends that account's queued items, oldest first, in batches of 20 to `POST /f/api/sync`.
3. The route checks origin, session, district and `fieldapp.use`, then calls, per item, the **security-invoker portal function
   of its kind** with the user's session. Those functions are idempotent on `p_client_uuid`: a replay returns the existing
   row (`duplicate`), never a second one.
4. Each result: `applied` / `duplicate` → *Sent*; `conflict` (the record changed meanwhile, e.g. the stage moved) or
   `rejected` (no permission, not found, invalid) → kept on the phone as **needs attention** with the server's message, until
   the user retries or removes it; `retry` (server trouble) → stays queued with a back-off (30 s doubling to 30 min).
5. The route writes every item and one `sync_run` row (the phone's counts) to `field.sync_log` through
   `portal.fieldapp_log_sync`. The Sync monitor reads it through `portal.fieldapp_sync_monitor`.

Automatic syncs send `x-fa-background: 1`; the proxy then does not count them as user activity (an open phone never keeps an
idle session alive), and for `/f/api/*` it answers 401 JSON instead of a redirect, so the phone keeps its outbox and asks to
sign in. Sign-out clears the account's outbox and every `fa-*` cache **only after** the user confirmed that unsent items will
be lost.

## Kinds of offline action (wired 30-Nov-2026, OPEN_DECISIONS #273)

| Kind | Phone screen | Function (security invoker, idempotent on `p_client_uuid`) | Permission |
|---|---|---|---|
| `proj_event` | Update (`/f/{d}/update`) | `portal.proj_record_event` | `proj.event.create` |
| `field_visit` | Record a visit (`/f/{d}/visit`, `components/fieldapp/fa-visit-form.tsx`) | `portal.field_save_visit` | `field.visit.create` |
| `field_report` | Send a report (`/f/{d}/report`, `fa-report-form.tsx`: the field slice's `FormRenderer`, `layout="steps"`) | `portal.field_save_report` with `p_submit` | `field.report.create` |
| `task_done` | My tasks card on Today (`fa-tasks.tsx`) | `portal.work_mark_done` | `work.task.mine` |

- **Capabilities** stay server-side: a kind is offered only when its entry is enabled, its function is in the portal RPC
  catalogue (`@serp/db`) and installed, and the user holds the permission in the district. *My tasks* appears when
  `portal.work_tasks` exists (`OPTIONAL_FUNCTIONS.tasks`); the card lists the user's own open tasks (owner or group), soonest
  first: *Mark done* for a task without a form, *Send the report* (→ `/f/{d}/report?task=<id>`) for a form task, a note for a
  milestone task, and what the phone already queued for the task (from the outbox). *All my tasks in the portal* →
  `/d/{d}/tasks`.
- **Data on the page** (kept by the service worker, no names of people): places from the user's own active assignments,
  visit subjects (IFC clusters, CHC centres, project units, `portal.field_subject_options`), forms of purpose
  `field_report` (`portal.field_forms`), the user's open tasks (`portal.work_tasks`, scope mine). Server helpers
  `phonePlaces`, `phoneSubjects`, `phoneForms`, `phoneTasks` in `server/fieldapp.ts`; client-safe types in
  `lib/fieldapp/field-options.ts`.
- **The query string** (`?task=`, `?form=`) is read on the phone, never on the server: the service worker keeps one copy per
  path.
- **Location** (owner decision #244): `Permissions-Policy: geolocation=(self)` for `/f` and `/f/*` only (`next.config.ts`);
  the visit asks for the position only after the consent tick; *Approximate* is rounded to 0.01° on the phone
  (`roundLocation`) and again in the database; the reading is queued with the visit, so it works without signal.
- **Messages**: section `fieldApp` in `lib/client-messages.ts` sends `fieldApp`, `forms` and `field` (purposes) to the
  browser.
- **Adding a kind**: a security-invoker `portal.*` function idempotent on `p_client_uuid` (a known key by the same user
  returns the existing row, `duplicate = true`), its catalogue entry, a registry entry (`payload` Zod schema, `toArgs` with
  every catalogue argument as a string or null, `interpret`), the screen calling `useFieldApp().save('<kind>', payload)`, the
  label under `fieldApp.kinds` (te + en). The outbox, sync route, log and monitor need no change.
- **Tests**: Vitest `fieldapp-outbox.test.ts` (every kind maps to a user function with `p_client_uuid`, argument sets equal
  the catalogue's); Playwright `field-app.spec.ts` (Permissions-Policy on `/f` vs the portal; visit with location, report in
  steps and Mark done saved offline, sent once, forced replay of all three = *already received*, the office sees each once).

## Not built yet

PIN lock, device binding and remote wipe (§4), encryption of the browser store (#263), photos and evidence upload from the
phone, pulling returned reports (*Fix and send again*), report drafts kept across closing the app (#342), institutions as
visit subjects (#341), the Remind button and the threshold editor (#266, #270). See OPEN_DECISIONS #260–#274, #340–#343.
