# Release note: Wave 3 wiring — reports close their tasks, the phone records visits, sends reports and marks tasks done

- **Date:** 30-Nov-2026
- **Environment:** local only (PGlite stand-in, ADR-20/22; `next dev`). Not deployed; no remote migration has run. The project
  owner releases it with the rest of Wave 3 (push → Vercel → `supabase db push`).
- **Hosted steps needed at release** (after the six Wave 3 slices' migrations):
  1. Apply `20261130800000_field_work_links.sql` (expand only: two foreign keys added NOT VALID then validated, two partial
     indexes, two triggers, one nullable column `work.tasks.done_client_uuid` with a partial unique index, three new
     functions, one corrected trigger function). Validation fails only if a report or visit already names a task id that
     does not exist; none can on a fresh Wave 3 database.
  2. Apply `20261130800100_work_schedule.sql`: on Supabase (pg_cron available) it creates the extension if needed and the
     daily job `work-run-due` at 00:30 UTC (06:00 IST). Check with `select jobname, schedule, command from cron.job;` (one row).
     Do **not** also configure the Vercel cron route `/api/jobs/work`.
  3. No seed, permission or environment change. No exposed-schema change.

## What is in this release

**For field staff (CRP, IFC Anchor, APM, District Coordinator)**
- **Record a visit** on the phone (Today → *Record a visit*): what you visited (an IFC cluster, CHC centre or project unit) or
  just the place, why, a short note and the day. **Your location only if you tick the consent box**; approximate (about 1 km)
  by default, exact if you choose it. Works without signal and is sent when there is signal.
- **Send a report** on the phone (Today → *Send a report*): the form, the month and the place, then one step at a time with
  *Check and send*. Works without signal.
- **My tasks** on Today: your open tasks, soonest first. *Mark done* for a task without a form; *Send the report* for a task
  that a report completes — sending the report closes the task by itself.
- Sending twice never makes a second visit, report or closing; the phone says *Already received earlier*.
- KB: `docs/kb/field-app.{en,te}.md` sections 7–9 (`helpKey: fieldapp.app`).

**For supervisors and the office**
- A report sent with its task now **closes the task** (it did not after the merge: the hook looked for the wrong function
  signature). A returned report reopens nothing; the corrected version leaves the task closed by the same report.
- A report or visit can name only a task of **its own district**.
- **The task job runs every day at 06:00 IST** on the hosted database (owner decision; reminders, escalations, template and
  milestone tasks appear from the first run).

**Owner decisions recorded (28-Nov-2026)**
- **#244 Location in the field app only:** `Permissions-Policy: geolocation=(self)` for `/f` and `/f/*`; the staff portal keeps
  `geolocation=()`.
- **#225 Scheduling:** pg_cron, daily 06:00 IST; the Vercel cron route stays a documented, disabled alternative.

**For developers**
- Migration `20261130800000_field_work_links.sql`: `reports_task_fk` / `visits_task_fk` → `work.tasks (id)`, partial indexes,
  `field.tg_task_link` + `field.task_in_district`, `field.tg_report_task` calling `work.complete_from_report(uuid, uuid, text)`
  with the report's form key, `work.tasks.done_client_uuid`, `work.record_done_receipt`, `portal.work_mark_done` (all with
  `COMMENT ON`). DATABASE_DESIGN §8.1.1 and §8.2 updated.
- Field app registry (`apps/portal/src/lib/fieldapp/registry.ts`): `field_visit`, `field_report`, `task_done` enabled against
  `portal.field_save_visit`, `portal.field_save_report` (`p_submit`) and `portal.work_mark_done`; Zod payloads, `toArgs` with
  every catalogue argument, `interpret` (duplicate = already received). `work_mark_done` added to the `@serp/db` catalogue
  with `markedDoneSchema`. *My tasks* detects `portal.work_tasks`. App version 0.2.0.
- Phone screens `/f/{d}/visit`, `/f/{d}/report` (the field slice's `FormRenderer`, `layout="steps"`), `FaTasks` on Today;
  `?task=` is read on the phone (the service worker keeps one copy per path). Client messages: `fieldApp` section now sends
  `fieldApp`, `forms` and `field`.
- `globals.css`: the three collapsed-rail rule sets appended by the field-app, field-reports and tasks slices are one rule set
  after the phone media query (values and cascade position unchanged, OPEN_DECISIONS #274).
- pgTAP `261_field_reports`: the task-hook section uses the real tasks function (its stub clashed with it); `250_work_tasks`
  counts 22 `portal.work_*` functions.
- New open decisions #340–#343 (receipt column, what the phone offers, report drafts, a report whose task cannot be closed).

## Tests (actual results on this branch)

See the branch report for the exact commands and counts: pgTAP `310_field_work_links`, `311_work_mark_done`,
`312_work_schedule` (new) and the full suite; Vitest `fieldapp-outbox.test.ts`; Playwright `field-app.spec.ts` (new tests:
Permissions-Policy on `/f` vs the portal; visit with location, report in steps and Mark done saved offline, sent once when
signal returns, a forced replay of all three = *already received*, the office sees each once), `field.spec.ts`,
`tasks.spec.ts`, `shell.spec.ts`, `access.spec.ts`.

## Not verified / known limits

- No e2e of a **form task** closed from the phone: form tasks come only from templates through the job, which the e2e server
  cannot run (no job secret). The database contract is covered end to end by pgTAP `310`.
- pg_cron scheduling is verified only as a no-op locally (PGlite has no pg_cron); the hosted job is a release check.
- Not built: report drafts kept after closing the page (#342), institutions as visit subjects (#341), photos from the phone,
  pulling returned reports, demo tasks / visits / reports in `tools/demo-data` (next step).
- Telugu strings are a working translation pending native-speaker review.
