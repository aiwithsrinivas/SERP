# Release note: Tasks slice 1: one task model, reminders and escalation (Wave 3)

- **Date:** 30-Nov-2026
- **Environment:** local only (PGlite stand-in, ADR-20/22). Not deployed; no remote migration has run. The project owner
  releases it after the Wave 3 merge (push → Vercel → `supabase db push` with the three new migrations and the regenerated
  seed).
- **Hosted steps needed at release:** apply `20261130100000_work_tasks.sql`, `20261130100100_work_jobs.sql` and
  `20261130100200_portal_work_rpc.sql`, then the regenerated `supabase/seed/00_platform_catalogue.sql` (module `work`, 9
  permission codes, role bundles, 4 delegation rows). No exposed-schema change: `work` stays unexposed; the functions are in the
  already exposed `portal` schema. **Schedule the task job** (OPEN_DECISIONS #225): pg_cron
  (`select cron.schedule('work-run-due', '30 0 * * *', $$select work.run_due(now())$$);`) or a Vercel cron on `/api/jobs/work`
  with `CRON_SECRET` / `SERP_JOBS_SECRET` set as a server-only variable. Until then no template task, reminder or escalation is
  created on the live system.

## What is in this release

**For DRDA staff (what it means)**
- **My tasks** (menu *Field ops*): your tasks, your group's tasks, the tasks you watch and the ones escalated to you, in
  Overdue · Due today · This week · Later · Waiting · Blocked · Done. *Escalated to you* with **Acknowledge**, and the latest
  reminders: the in-app inbox (no email or SMS yet, #39).
- **Task record**: start, blocked (with a reason), done (with a note); supervisors also change the date or place, reassign, add
  watchers, **Remind owner**, **Escalate now** and cancel (with a note). The history shows every change, reminder and escalation.
- **Team board** for supervisors: by owner (workload), by mandal or by due date, with the escalation queue.
- **Task templates** (the reporting calendar): monthly / weekly / once, owner by a permission in an area, a form whose report
  closes the task; two configuration examples to copy; a preview of the next occurrences; switch on / off.
- **Reminder rules**: the platform default, the values in force, the ladder, and the district's settings within the Super
  Admin's delegation (reminder days, daily overdue reminder, Sunday shift, channels).
- **Project milestones** with an owner become tasks for that owner and close when the milestone is reached.
- KB article: `docs/kb/tasks.{en,te}.md` (`helpKey: tasks.my-tasks`, `tasks.board`, `tasks.templates`, `tasks.rules`).

**For administrators**
- New permission codes `work.task.mine/read/create/update/assign`, `work.template.manage`, `work.reminder_rule.manage`,
  `work.escalation.receive/top` in the role bundles (ROLE_PERMISSION_MATRIX §3 "Tasks, reminders and escalation").
- New delegable capability `task_templates.manage` (seeded allow: PD, District Admin) and the seeded
  `reminder_rules.override` (PD, District Admin; fields: reminder days, overdue reminders, Sunday shift, channels in-app / email).
- Configuration seeded by migration (Super Admin owns it afterwards): the platform reminder rule set (2 / 1 / 0 days, daily
  overdue, Sunday shift, ladder 1 / 3 / 7 days, blocked 5, acknowledge hold 2, in-app; the ladder days and blocked threshold are
  proposals, #224) and two disabled configuration examples (#222). No official template, no task.

**For developers**
- Schema `work` (DATABASE_DESIGN §8.1.1): `reminder_rules`, `task_templates`, `tasks`, `task_watchers`, `task_reminders`,
  `task_escalations`, `task_events`; standard columns, RLS via `authz.*` (incl. `authz.work_task_party`), security-invoker
  guards, audit + geo_path triggers, `COMMENT ON` everything.
- Jobs: `work.run_due(p_now)` (generator, milestone sync, reminders, ladder), idempotent per day; `work.escalate_now`; trigger
  `milestones_95_work_tasks` on `proj.milestones`.
- **Contract for the field-reports slice:** `work.complete_from_report(p_task_id, p_report_id, p_form_key)` (see
  `modules/work/README.md`).
- 21 security-invoker `portal.work_*` functions (`@serp/db/work`), the service-only `portal.work_run_due`, the route
  `/api/jobs/work` (POST or GET, bearer secret, 503 when unset) and `LocalStack.serviceRpc` for the local stand-in.

## Tests (actual results on this branch)

- pgTAP: `250_work_tasks` 170 passed, `251_work_jobs` 80 passed; the full suite 33 files passed.
- Vitest: portal 13 files / 230 tests passed (incl. `work-forms.test.ts`).
- `rls-lint` PASS (0 violations); demo pack `demo:check` ok and its test passed.
- Playwright on the local stand-in (ports 3221/3222): `e2e/tasks.spec.ts` 6 passed (two role flows + axe and screenshots desktop / phone × en / te; earlier runs failed on fixes made since: an axe label mismatch, the edit screen of a closed task, a click before hydration). Directly affected specs: `projects.spec.ts` 6 passed; `shell.spec.ts` 4 passed after the rail fix (the collapsed rail hid *Expand menu* once the menu was taller than the window). The full portal suite is run by the lead at merge.

## Known limits

Not built: circular, visit, due-diligence, fund-rule, document and assignment task sources (allowed values only), checklist
editing, comments and attachments, a district holiday calendar (#226), email / SMS and the digest, the state roll-up,
`integ.event_outbox` events (#229), partner tasks (#231), the *My tasks* card on the district home and the phone tab (#232).
Telugu strings and the Telugu KB are a working translation pending native-speaker review.
