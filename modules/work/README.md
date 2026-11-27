# Module `work`: one task model, reminders and escalation

Slice 1, 30-Nov-2026 (local only). Design: DATABASE_DESIGN §8.1 and **§8.1.1 (as migrated)**, CORE_FOUNDATION §14.7, ADR-18.
Permissions: ROLE_PERMISSION_MATRIX §3 "Tasks, reminders and escalation". KB: `docs/kb/tasks.{en,te}.md`
(`helpKey: tasks.my-tasks`, `tasks.board`, `tasks.templates`, `tasks.rules`). Release note:
`docs/release-notes/2026-11-30-tasks-slice1.md`.

## What it is

Every task of the platform lives in `work.tasks`: manual tasks, tasks from recurring **templates** (the reporting calendar) and
tasks from **project milestones**; circular, visit, due-diligence, fund-rule, document and assignment tasks are allowed values
for later slices. One owner per task (a person, or a group = the holders of a permission over the task's place), watchers,
in-app reminders and an escalation ladder configured in `work.reminder_rules` (platform default + delegated district override).

| Part | Where |
|---|---|
| Manifest | `modules/work/manifest.ts` (nav *My tasks*, permission `work.task.mine`) |
| Migrations | `supabase/migrations/20261130100000_work_tasks.sql`, `20261130100100_work_jobs.sql`, `20261130100200_portal_work_rpc.sql` |
| Client-safe types | `@serp/db/work` (`packages/db/src/work.ts`: RPC catalogue, Zod schemas, vocabulary) |
| Portal | `apps/portal/src/app/(app)/d/[district]/tasks/**`, `components/work/*`, `server/work.ts`, `lib/work-forms.ts`, `lib/work-view.ts`, `app/actions/work.ts` |
| Job route | `apps/portal/src/app/api/jobs/work/route.ts` + `server/jobs.ts` |
| Tests | pgTAP `supabase/tests/database/250_work_tasks.test.sql`, `251_work_jobs.test.sql`; Vitest `apps/portal/test/work-forms.test.ts`; Playwright `apps/portal/e2e/tasks.spec.ts` |

## Screens (`/d/{district}/tasks`)

My tasks (KPIs, *Escalated to you* with Acknowledge, reminders, cards by bucket) · Team board (`/board?by=owner|mandal|bucket`,
escalation queue) · task record (`/{id}`: status moves, reassign, watchers, Remind owner, Escalate now, history) and edit · New
task · Templates (`/templates`, `/templates/new?from=<example>`, `/templates/{id}` with the preview of next occurrences and on /
off) · Reminder rules (`/rules`). Every button comes from the database's can flags (`portal.work_overview.can`, the row's
`can_status` / `can_update` / `can_assign`); RLS and the guards decide again.

## The job

`work.run_due(p_now timestamptz default now())` (security definer; service role or Super Admin) runs, for the IST day of
`p_now`: template generator → milestone-task sync → reminders → escalation ladder, and returns the counts as JSON. It is
idempotent per day (unique indexes on tasks per template / period / owner and per milestone, reminders per task / offset / day /
channel, escalations per task / level / day), so it can run hourly. Tests call it with a fixed `p_now`.

**Not scheduled** (OPEN_DECISIONS #225). At release, choose one:

1. **pg_cron** (hosted database):
   `select cron.schedule('work-run-due', '30 0 * * *', $$select work.run_due(now())$$);` (06:00 IST).
2. **Vercel cron** → `/api/jobs/work` (GET, as Vercel cron calls it; POST works too for other schedulers) with header
   `Authorization: Bearer <secret>`. Set `CRON_SECRET` (Vercel cron sends it as the bearer token) or `SERP_JOBS_SECRET`, 32+
   characters, server-only, in the portal's Vercel project, and add `"crons": [{ "path": "/api/jobs/work", "schedule": "30 0 * * *" }]`
   to `apps/portal/vercel.json`. The route calls `portal.work_run_due` with the secret key (Supabase) or as `service_role` in the
   local stand-in. Without a secret the route answers 503; a wrong one 401.

## Contract: closing a task from a field report (for the field-reports slice)

```sql
work.complete_from_report(p_task_id uuid, p_report_id uuid, p_form_key text default null) returns text
```

- Call it **in the same transaction** as the report's submission, as the submitting user (or as the service role from a job).
  Security definer with its own checks; granted to `authenticated` and `service_role`.
- Checks, in order: the task exists (`P0002`); the caller owns it (person or group) or holds `work.task.update` over its place
  (`42501`); the task has a `form_key` (`22023`); when `p_form_key` is given it equals the task's (`22023`); the task is not
  cancelled (`22023`) and not done by another report (`22023`).
- Effect: `status = 'done'`, `completed_by_ref = 'field.reports:<report id>'`, `completed_by` = the caller, `completed_at = now()`;
  the history gets a status event. Returns `closed`, or `already_closed` when the same report closed it before (idempotent).
- A returned report reopens nothing (the correction is tracked on the report, DATABASE_DESIGN §7 `field_report`). A task with a
  `form_key` cannot be marked done by hand (the guard refuses it); a supervisor can still cancel it with a note.
- `field.reports.task_id` should reference `work.tasks(id)`; the form keys in `work.task_templates.form_key` / `work.tasks.form_key`
  are text until the forms registry exists (then a foreign key, OPEN_DECISIONS #233).

## Milestone tasks

The job creates one task per open milestone with a planned date whose unit, leg or project has a current owner assignment
(`proj.assignments`, role owner) holding `work.task.mine`; due = planned date. A new owner or plan updates the open task;
`work.tg_milestone_reached` (trigger on `proj.milestones`) closes it with `completed_by_ref = 'proj.milestones:<id>'` as soon as
an accepted event reaches the milestone. The demo data pack (`tools/demo-data`) is unchanged and still passes; it adds no tasks
(running the job after loading it creates milestone tasks for demo projects that have owners).

## Notifications

In-app only (no email or SMS provider is approved, OPEN_DECISIONS #39): `portal.work_inbox` (escalations to me, latest reminders
on my tasks) and the history on the task record. `integ.event_outbox` does not exist yet; `task.*` events are a next step
(OPEN_DECISIONS #229).
