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

## Registering the visit, report and task handlers after the merge (for the lead)

The kinds `field_visit`, `field_report` and `task_done` are typed stubs, **disabled**, in `lib/fieldapp/registry.ts`. Nothing
else in the outbox, sync route, log or monitor needs to change. For each:

1. Make sure the slice's function is **security invoker** and **idempotent on a `p_client_uuid` argument** (a known
   `client_uuid` by the same author returns the existing row, as `portal.proj_record_event` does), and add it to the portal
   RPC catalogue in `@serp/db` (`portalRpc`).
2. In the registry entry set `rpc` (the real function name; the current names `field_save_visit`, `field_submit_report`,
   `work_complete_task` are placeholders), `permission` (the real permission code the phone needs), `payload` (a Zod schema
   of what the phone saves; reuse the slice's form schema), `toArgs` (payload → RPC arguments, all strings or null,
   including `p_client_uuid: clientUuid`) and `interpret` (result → `{ duplicate, ref, state }`), then `enabled: true`.
3. The capability check (`GET /f/api/capabilities`, `fieldCapabilities()`) then offers the kind only when the function exists
   in the database **and** the user holds the permission in the district: nothing is guessed on the phone.
4. Add the phone screen that saves the kind (e.g. the shared form renderer in `components/field/*`) with
   `useFieldApp().save('<kind>', payload)`; the *Sent* tab, status bar, log and monitor pick it up by themselves. Add the
   kind's label under `fieldApp.kinds` (te + en) if it changes.
5. *My tasks* on Today appears automatically once `portal.work_my_tasks` exists (`OPTIONAL_FUNCTIONS.tasks`); point the card
   at the tasks screen's route if it is not `/d/{d}/tasks`.

## Not in this slice

PIN lock, device binding and remote wipe (§4), encryption of the browser store (#263), photos and evidence upload, pulling
returned reports, the Remind button and the threshold editor (#266, #270). See OPEN_DECISIONS #260–#273.
