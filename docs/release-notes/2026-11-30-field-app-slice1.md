# Release note: Field app slice 1 — the installable phone app with an offline outbox, and the Sync monitor

- **Date:** 30-Nov-2026
- **Environment:** local only (PGlite stand-in, ADR-20/22; `next dev`). Not deployed; no remote migration has run. The project
  owner releases it (push → Vercel → `supabase db push`).
- **Hosted steps needed at release:**
  1. Apply `20261130300000_field_sync_log.sql` and `20261130300100_portal_fieldapp_rpc.sql` (expand only: schema `field`
     created if missing, table `field.sync_log`, five `portal.fieldapp_*` functions, one check constraint on
     `core.settings` for the key `field.sync.stale_hours`). Schema `field` is **not** added to the exposed API schemas.
  2. Re-run the seeds (`00_platform_catalogue.sql`, idempotent): module `fieldapp`, permissions `fieldapp.use` and
     `fieldapp.sync.monitor` in the role templates, setting `field.sync.stale_hours` = 24.
  3. Nothing else: no new environment variable. The service worker is a static file (`/sw.js`) served by the portal.

## What is in this release

**For field staff (CRP, IFC Anchor; APM and District Coordinator may use it too)**
- **The field app** at `/f/{district}` on the portal's own address: same sign-in, same rights, installable on Android
  (Chrome *Install app*) and iPhone (*Add to Home Screen*). Four tabs: **Today · Update · Sent · Me**. Light, big buttons,
  Telugu and English.
- **Record an update offline** for a project or an entrepreneur (progress, problem, next stage). It is saved on the phone
  with its own id and sent when there is signal: on its own when signal returns, after Save, on *Sync now*, every minute
  for waiting items and on a 15-minute check-in. Sending twice never makes a second copy.
- **Sync status** on every screen (*Synced 08:12* · *n waiting* · *No signal* · *n need attention*) and the **Sent** tab:
  needs attention (with the office's message, *Try again* / *Remove from phone*), waiting, sent (kept 30 days), last syncs.
- **Sign out** clears the app's data on the phone, and warns first when something is not sent yet.
- KB: `docs/kb/field-app.{en,te}.md` (`helpKey: fieldapp.app`, `fieldapp.monitor`).

**For supervisors (APM: own mandal; PD, DPM, District Admin: the district; State and Super Admin: any district)**
- **Field ops → Sync monitor** (`/d/{district}/field-sync`): one card per phone, problems first: not synced within the
  district threshold (24 h by default), never synced, last sync failed, needs attention on the phone; app version, last five
  syncs; filters, search, cards / table. Read-only threshold with its source.
- **Field ops → Open the field app** for everyone who may use it.

**Who may do it (ROLE_PERMISSION_MATRIX §3)**
- `fieldapp.use`: CRP, IFC Anchor, APM, District Coordinator, DPM, PD, District Admin, State Admin (Super Admin always).
  Not Module Admin, Partner, website editor or viewer.
- `fieldapp.sync.monitor`: APM, DPM, PD, District Admin, State Admin. Rows by geography in the database (RLS).

**Security**
- No new sign-in, same session, same RLS. The sync route checks the origin (CSRF), session, district and permission, and
  calls only the security-invoker portal functions registered for each kind.
- Automatic syncs do not count as activity, so an open phone never keeps an idle session alive; an ended session gets a
  401 and the phone keeps its outbox.
- The service worker controls `/f/` only, never caches `/f/api/*` or the staff portal, keeps only the user's own pages, and
  is cleared at sign-out and when a page lands on the sign-in page. Strict CSP on `/sw.js`.
- The phone's store (IndexedDB) is **not encrypted** by the app (OPEN_DECISIONS #263) and there is **no PIN lock** yet
  (#264): only the user's own working items, no names of people.

## Tests (actual results on this branch)
- pgTAP `270_field_sync_log.test.sql`: role × district × action matrix for `field.sync_log` and the functions.
- Vitest `fieldapp-outbox.test.ts` (outbox on fake-indexeddb, registry) and the updated `manifests-nav.test.ts`.
- Playwright `field-app.spec.ts` with offline emulation; screenshots in `.local/portal-shots/field-app/`.
- See the branch report for the exact commands and counts.

## Not verified / known limits
- The service worker was exercised only under `next dev` (network-first assets). In `next dev` a page **opened while
  offline** is served from the cache but does not hydrate (the dev client waits for its HMR socket); recording offline in an
  already-open page works. Production behaviour (cache-first hashed assets, hydration from cache) is **not verified**.
- Background Sync only wakes an open app; with the app closed, waiting items go when it is opened.
- Not built: PIN lock, device binding, remote wipe, photos, visits, field reports and task completion (registered as
  disabled kinds for the next slices), pulling returned reports, the Remind button, the threshold editor.
