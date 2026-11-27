-- Tasks slice 1: the jobs (DATABASE_DESIGN §8.1.1; CORE_FOUNDATION §14.7.1) with a fixed p_now: the template generator
-- (each holder and group owners, one task per period, idempotent), reminders before / on / after the due date with the Sunday
-- shift, the escalation ladder (levels, targets from permission scopes and assignments, nobody twice, acknowledge hold,
-- blocked too long, waiting tasks), milestone tasks from the project spine, and the closing contract for the field-reports
-- slice (work.complete_from_report). Calendar dates are fixed in 2027 for the calendar checks; checks that depend on a guard
-- using the real day are relative to now(). No district, mandal or role literal (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

select tests.create_user('apm2_a'); select tests.assign('apm2_a', 'apm', tests.id('A'), tests.id('M2'));
select tests.create_user('ma_a');   select tests.assign('ma_a', 'module_admin', tests.id('A'));
select tests.create_user('apm_b');  select tests.assign('apm_b', 'apm', tests.id('B'), tests.id('MB1'));
select tests.create_user('crp_b');  select tests.assign('crp_b', 'crp', tests.id('B'), tests.id('VB1'));
select tests.create_user('dpm_b');  select tests.assign('dpm_b', 'dpm', tests.id('B'));

create or replace function tests.wj_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.wj_today()
returns date language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Kolkata')::date $$;
create or replace function tests.wj_task(p_template uuid, p_owner uuid)
returns uuid language sql stable security definer set search_path = ''
as $$ select id from work.tasks where source_type = 'template' and source_id = p_template and owner_user_id is not distinct from p_owner limit 1 $$;
create or replace function tests.wj_row(p_id uuid)
returns work.tasks language sql stable security definer set search_path = ''
as $$ select * from work.tasks where id = p_id $$;
create or replace function tests.wj_reminders(p_id uuid)
returns bigint language sql stable security definer set search_path = ''
as $$ select count(*) from work.task_reminders where task_id = p_id $$;
create or replace function tests.wj_reminder_on(p_id uuid, p_on date)
returns text language sql stable security definer set search_path = ''
as $$ select string_agg(kind || ':' || coalesce(offset_days::text, ''), ',' order by offset_days) from work.task_reminders where task_id = p_id and on_date = p_on $$;
create or replace function tests.wj_levels(p_id uuid)
returns integer[] language sql stable security definer set search_path = ''
as $$ select coalesce(array_agg(level order by level), '{}') from work.task_escalations where task_id = p_id $$;
create or replace function tests.wj_targets(p_id uuid, p_level integer)
returns uuid[] language sql stable security definer set search_path = ''
as $$ select target_user_ids from work.task_escalations where task_id = p_id and level = p_level $$;
create or replace function tests.wj_esc(p_id uuid, p_level integer)
returns uuid language sql stable security definer set search_path = ''
as $$ select id from work.task_escalations where task_id = p_id and level = p_level $$;
create or replace function tests.wj_ptype(p_code text)
returns uuid language sql stable security definer set search_path = ''
as $$ select id from proj.project_types where code = p_code and status = 'published' order by version desc limit 1 $$;
create or replace function tests.wj_milestone(p_project uuid, p_code text)
returns uuid language sql stable security definer set search_path = ''
as $$ select id from proj.milestones where project_id = p_project and code = p_code and unit_id is null $$;
create or replace function tests.wj_ms_task(p_milestone uuid)
returns work.tasks language sql stable security definer set search_path = ''
as $$ select * from work.tasks where source_type = 'milestone' and source_id = p_milestone $$;
create or replace function tests.wj_owner_assignment(p_project uuid)
returns proj.assignments language sql stable security definer set search_path = ''
as $$ select * from proj.assignments where project_id = p_project and role = 'owner' and deleted_at is null order by valid_from desc limit 1 $$;
-- Security invoker wrappers (run as the role under test).
create or replace function tests.wj_run(p_now timestamptz)
returns jsonb language sql volatile set search_path = ''
as $$ select work.run_due(p_now) $$;
create or replace function tests.wj_tpl(p_district uuid, p_code text, p_freq text, p_day integer, p_weekday integer, p_lead integer,
                                        p_kind text, p_perm text, p_form text default null, p_from date default '2027-03-01')
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.work_save_template(tests.wj_dcode(p_district), null, null, p_code, 'Report ' || p_code, null, null, null,
        p_freq, p_day, p_weekday, null, p_lead, p_kind, p_perm, p_form, 'normal', null,
        (select id from geo.geo_units where district_id = p_district and level = 'district'), p_from, null, null) $$;
create or replace function tests.wj_save(p_district uuid, p_title text, p_geo uuid, p_owner uuid, p_due date)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.work_save_task(tests.wj_dcode(p_district), null, null, p_title, null, null, p_due, 'normal', p_geo, null, p_owner) $$;
grant execute on all functions in schema tests to authenticated, anon, service_role;

-- ===== calendar helpers (pure) =====================================================================
select is((select period_key || ' ' || due_on from work.period_of('{"freq":"weekly","weekday":5}', '2027-03-03')), '2027-W09 2027-03-05',
  'weekly on Friday: the week of 3 Mar 2027 is 2027-W09, due Friday 5 Mar');
select is((select array_agg(due_on order by due_on) from work.occurrences('{"freq":"monthly","day":31}', '2027-02-01', 3, false)),
  array['2027-02-28', '2027-03-31', '2027-04-30']::date[], 'monthly on the 31st is clamped to the last day of the month');
select is((select array_agg(due_on order by due_on) from work.occurrences('{"freq":"monthly","day":31}', '2027-02-01', 3, true)),
  array['2027-02-27', '2027-03-31', '2027-04-30']::date[], 'with the Sunday shift 28 Feb 2027 (a Sunday) becomes Saturday 27 Feb');
select is((select count(*) from work.occurrences('{"freq":"once","on":"2027-03-10"}', '2027-03-11', 5, true)), 0::bigint, 'a once template has no later occurrence');
select is(work.shift_sunday('2027-03-07', false), '2027-03-07'::date, 'no shift when the rule is off');

-- ===== who may run the job ===========================================================================
select tests.authenticate_as('dpm_a');
select throws_ok($$select tests.wj_run(now())$$, '42501', null, 'a DPM cannot run the task job');
select throws_ok($$select portal.work_run_due(now())$$, '42501', null, 'nor through the portal route''s function');
select tests.authenticate_anon();
select throws_ok($$select work.run_due(now())$$, '42501', null, 'anon cannot run the job');
select tests.authenticate_as('super');
select lives_ok($$select tests.wj_run(now())$$, 'the Super Admin may run it');
select tests.authenticate_service();
select is((tests.wj_run('2027-03-03 10:00+05:30') ->> 'today'), '2027-03-03', 'the service role runs it for the IST day of p_now');

-- ===== generator =================================================================================
select tests.authenticate_as('pd_a');
select tests.remember('W', tests.wj_tpl(tests.id('A'), 'field.weekly_report', 'weekly', null, 5, 3, 'each_holder', 'work.escalation.receive', 'field.weekly_report'));
select tests.remember('G', tests.wj_tpl(tests.id('A'), 'field.group_return', 'monthly', 10, null, 10, 'group', 'work.task.create'));
select tests.authenticate_service();
select is((tests.wj_run('2027-03-03 10:00+05:30') ->> 'template_tasks')::int, 0, 'disabled templates create nothing');
select tests.authenticate_as('pd_a');
select portal.work_set_template_enabled(tests.wj_dcode(tests.id('A')), tests.id('W'), true);
select portal.work_set_template_enabled(tests.wj_dcode(tests.id('A')), tests.id('G'), true);
select tests.authenticate_service();
select is((tests.wj_run('2027-03-01 10:00+05:30') ->> 'template_tasks')::int, 1,
  'before the weekly lead window only the monthly group task appears (lead 10 days; nothing before valid_from)');
select is((tests.wj_run('2027-03-03 10:00+05:30') ->> 'template_tasks')::int, 3, 'within the lead days: one weekly task per holder of the owner permission');
select is((tests.wj_run('2027-03-03 18:00+05:30') ->> 'template_tasks')::int, 0, 'running again the same day creates nothing (idempotent)');
select tests.remember('TD', tests.wj_task(tests.id('W'), tests.uid('dpm_a')));
select tests.remember('TA', tests.wj_task(tests.id('W'), tests.uid('apm_a')));
select tests.remember('TA2', tests.wj_task(tests.id('W'), tests.uid('apm2_a')));
select tests.remember('TG', tests.wj_task(tests.id('G'), null));
select is((tests.wj_row(tests.id('TA'))).due_on, '2027-03-05'::date, 'due on the Friday');
select is((tests.wj_row(tests.id('TA'))).period_key, '2027-W09', 'period 2027-W09');
select is((tests.wj_row(tests.id('TA'))).geo_unit_id, tests.id('M1'), 'the APM''s task lies in their mandal (their scope root)');
select is((tests.wj_row(tests.id('TD'))).geo_unit_id, tests.id('DA'), 'the DPM''s task is district-wide');
select is((tests.wj_row(tests.id('TA'))).form_key, 'field.weekly_report', 'the form key comes from the template');
select is((tests.wj_row(tests.id('TG'))).owner_permission, 'work.task.create', 'the group task is owned by holders of a permission');
select is((tests.wj_row(tests.id('TG'))).due_on, '2027-03-10'::date, 'due on the 10th');
select ok(tests.wj_task(tests.id('W'), tests.uid('crp_a')) is null, 'a CRP holds no receive permission: no task');
select tests.authenticate_as('apm2_a');
select is((select my_part from portal.work_tasks(tests.wj_dcode(tests.id('A')), null, tests.id('TG'))), 'owner',
  'the district-level group task is on every holder''s board (APM of mandal 2)');
select tests.authenticate_as('apm_a');
select is((select my_part from portal.work_tasks(tests.wj_dcode(tests.id('A')), null, tests.id('TG'))), 'owner', 'and on the APM of mandal 1''s');
select tests.authenticate_as('crp_a');
select is((select count(*) from portal.work_tasks(tests.wj_dcode(tests.id('A')), 'mine', null)), 0::bigint, 'a CRP sees none of these');

-- ===== reminders ================================================================================
select is(tests.wj_reminder_on(tests.id('TA'), '2027-03-03'), 'before:2', 'two days before: a reminder');
select tests.authenticate_service();
select tests.wj_run('2027-03-04 10:00+05:30');
select tests.wj_run('2027-03-04 11:00+05:30');
select is(tests.wj_reminder_on(tests.id('TA'), '2027-03-04'), 'before:1', 'one day before (once, though the job ran twice)');
select tests.wj_run('2027-03-05 10:00+05:30');
select is(tests.wj_reminder_on(tests.id('TA'), '2027-03-05'), 'due:0', 'on the due day');
select tests.wj_run('2027-03-06 10:00+05:30');
select is(tests.wj_reminder_on(tests.id('TA'), '2027-03-06'), 'overdue:-1', 'every day while overdue');
select tests.wj_run('2027-03-07 10:00+05:30');
select ok(tests.wj_reminder_on(tests.id('TA'), '2027-03-07') is null, 'nothing on a Sunday (holiday shift)');
select tests.wj_run('2027-03-08 10:00+05:30');
select is(tests.wj_reminder_on(tests.id('TA'), '2027-03-08'), 'overdue:-3', 'overdue again on Monday');
select is(tests.wj_reminder_on(tests.id('TG'), '2027-03-08'), 'before:2', 'the group task is reminded two days before its 10 Mar due date');

-- ===== escalation ladder ==========================================================================
select is(tests.wj_levels(tests.id('TA')), array[1, 2], 'one level a day at most: level 1 on day 1 overdue, level 2 on day 3');
select is((select on_date from work.task_escalations where task_id = tests.id('TA') and level = 1), '2027-03-06'::date, 'level 1 the first day overdue');
select is((select reason from work.task_escalations where task_id = tests.id('TA') and level = 1), 'overdue', 'reason overdue');
select is(tests.wj_targets(tests.id('TA'), 1), array[tests.uid('dpm_a')],
  'the APM''s task goes to the nearest other holder of work.escalation.receive (district-wide DPM), never the owner');
select is(tests.wj_targets(tests.id('TA2'), 1), array[tests.uid('dpm_a')], 'the other APM''s task too');
select is(tests.wj_targets(tests.id('TA'), 2), '{}'::uuid[], 'level 2: nobody twice in a ladder, so nobody is left (logged so the gap shows)');
select is(tests.wj_targets(tests.id('TD'), 1), '{}'::uuid[], 'the DPM''s own district task has no nearer supervisor at level 1');
select tests.wj_run('2027-03-12 10:00+05:30');
select ok(tests.uid('pd_a') = any (tests.wj_targets(tests.id('TA'), 3)), 'level 3 after 7 days goes to the district head (work.escalation.top)');
select ok(not tests.uid('ended_a') = any (tests.wj_targets(tests.id('TA'), 3)) and not tests.uid('suspended_a') = any (tests.wj_targets(tests.id('TA'), 3)),
  'never to an ended assignment or a suspended account');
select tests.wj_run('2027-03-20 10:00+05:30');
select is(tests.wj_levels(tests.id('TA')), array[1, 2, 3], 'the ladder stops at the top');
select tests.authenticate_as('pd_a');
select is((select count(*) from portal.work_inbox(tests.wj_dcode(tests.id('A'))) where kind = 'escalation' and not acknowledged) >= 1, true,
  'the PD finds the escalation in the inbox');

-- ===== the field-reports contract =================================================================
select tests.authenticate_as('crp_a');
select throws_ok($$select work.complete_from_report(tests.id('TA'), gen_random_uuid(), 'field.weekly_report')$$, '42501', null,
  'a person who neither owns nor supervises the task cannot close it with a report');
select tests.authenticate_as('apm_a');
select throws_ok($$select portal.work_set_status(tests.wj_dcode(tests.id('A')), tests.id('TA'), null, 'done', null, null)$$, '22023', null,
  'a form task is not marked done by hand');
select throws_ok($$select work.complete_from_report(tests.id('TA'), gen_random_uuid(), 'field.other_form')$$, '22023', null,
  'a report of another form does not close it');
select tests.remember('R1', gen_random_uuid());
select is(work.complete_from_report(tests.id('TA'), tests.id('R1'), 'field.weekly_report'), 'closed', 'the owner''s report closes the task');
select is((tests.wj_row(tests.id('TA'))).completed_by_ref, 'field.reports:' || tests.id('R1')::text, 'the task keeps the report that closed it');
select is((tests.wj_row(tests.id('TA'))).completed_by, tests.uid('apm_a'), 'and who sent it');
select is(work.complete_from_report(tests.id('TA'), tests.id('R1'), 'field.weekly_report'), 'already_closed', 'the same report again: idempotent');
select throws_ok($$select work.complete_from_report(tests.id('TA'), gen_random_uuid(), null)$$, '22023', null, 'another report cannot close it again');
select throws_ok($$select work.complete_from_report(tests.id('TG'), gen_random_uuid(), null)$$, '22023', null, 'a task without a form is not closed by a report');
select tests.authenticate_service();
select is(work.complete_from_report(tests.id('TA2'), gen_random_uuid(), null), 'closed', 'the service role (the report job) may close it too');
select tests.wj_run('2027-03-22 10:00+05:30');
select ok(tests.wj_reminder_on(tests.id('TA'), '2027-03-22') is null, 'a done task is no longer reminded');
select ok(tests.wj_reminder_on(tests.id('TD'), '2027-03-22') is not null, 'an open one still is');

-- ===== acknowledge hold, blocked too long, waiting (district B, real dates) =======================
select tests.authenticate_as('super');
insert into work.reminder_rules (district_id, ladder, blocked_days, ack_hold_days)
values (tests.id('B'), '[{"level": 1, "after_days": 1, "targets": [{"kind": "nearest", "permission": "work.escalation.receive"}]},
                         {"level": 2, "after_days": 2, "targets": [{"kind": "district", "permission": "work.escalation.top"}]}]', 3, 5);
select tests.authenticate_as('dpm_b');
select tests.remember('H', tests.wj_save(tests.id('B'), 'Hold test', tests.id('VB1'), tests.uid('crp_b'), tests.wj_today()));
select tests.remember('BL', tests.wj_save(tests.id('B'), 'Blocked test', tests.id('VB1'), tests.uid('crp_b'), tests.wj_today() + 30));
select tests.remember('W1', tests.wj_save(tests.id('B'), 'Predecessor', tests.id('VB1'), tests.uid('crp_b'), tests.wj_today() + 30));
select tests.remember('W2', tests.wj_save(tests.id('B'), 'Waits', tests.id('VB1'), tests.uid('crp_b'), tests.wj_today()));
update work.tasks set waits_for_task_id = tests.id('W1') where id = tests.id('W2');
select tests.authenticate_as('crp_b');
select portal.work_set_status(tests.wj_dcode(tests.id('B')), tests.id('BL'), null, 'blocked', null, 'Bank holiday week');
select tests.authenticate_service();
select tests.wj_run(now() + interval '1 day');
select is(tests.wj_targets(tests.id('H'), 1), array[tests.uid('apm_b')], 'district B''s own ladder: level 1 to the APM of the mandal');
select is(tests.wj_levels(tests.id('W2')), '{}'::integer[], 'a waiting task does not escalate');
select is(tests.wj_reminders(tests.id('W2')), 0::bigint, 'nor is it reminded');
select tests.authenticate_as('apm_b');
select portal.work_acknowledge(tests.wj_dcode(tests.id('B')), tests.wj_esc(tests.id('H'), 1), 'On it');
select tests.authenticate_service();
select tests.wj_run(now() + interval '2 days');
select is(tests.wj_levels(tests.id('H')), array[1], 'after the acknowledgement the next level is held (ack_hold_days)');
select tests.wj_run(now() + interval '4 days');
select is(tests.wj_levels(tests.id('H')), array[1], 'still held on day 4 (hold 5 days)');
select tests.wj_run(now() + interval '5 days');
select is(tests.wj_levels(tests.id('H')), array[1, 2], 'and reached once the hold is over');
select is(tests.wj_targets(tests.id('H'), 2), array[tests.uid('pd_b')], 'level 2 to district B''s head');
select is(tests.wj_levels(tests.id('BL')), array[1, 2], 'a task blocked beyond blocked_days escalates though not overdue (one level a day)');
select is((select reason from work.task_escalations where task_id = tests.id('BL') and level = 1), 'blocked', 'with reason blocked');
select is((select on_date from work.task_escalations where task_id = tests.id('BL') and level = 1), tests.wj_today() + 4,
  'the first day beyond the threshold (blocked 4 days, threshold 3)');

-- ===== milestone tasks from the project spine ======================================================
select tests.authenticate_as('dpm_a');
select tests.remember('P', (select saved_id from portal.proj_save_project(tests.wj_dcode(tests.id('A')), null, null,
  tests.wj_ptype('generic.facility_project'), null, 'Milestone test project', null, tests.id('DA'), null, null, null,
  tests.wj_today() - 20, null, '{}', tests.uid('dpm_a'))));
select tests.authenticate_service();
select is((tests.wj_run(now()) -> 'milestone_tasks' ->> 'created')::int, 3, 'one task per planned milestone of the project with an owner');
select is((tests.wj_run(now()) -> 'milestone_tasks' ->> 'created')::int, 0, 'idempotent');
select tests.remember('MD', tests.wj_milestone(tests.id('P'), 'dpr_approved'));
select tests.remember('MF', tests.wj_milestone(tests.id('P'), 'funds_released'));
select is((tests.wj_ms_task(tests.id('MD'))).owner_user_id, tests.uid('dpm_a'), 'owned by the project''s owner');
select is((tests.wj_ms_task(tests.id('MD'))).project_id, tests.id('P'), 'linked to the project');
select is((tests.wj_ms_task(tests.id('MD'))).due_on, tests.wj_today() - 13, 'due on the planned date (start + 7)');
select is((tests.wj_ms_task(tests.id('MD'))).title_en, 'DPR approved', 'titled with the milestone');
select tests.authenticate_as('dpm_a');
select throws_ok(format($$select portal.work_set_status(%L, %L, null, 'done', null, null)$$, tests.wj_dcode(tests.id('A')), (tests.wj_ms_task(tests.id('MD'))).id),
  '22023', null, 'a milestone task is not marked done by hand');
select lives_ok($$select portal.proj_record_event(tests.wj_dcode(tests.id('A')), tests.id('P'), null, null, 'status_change', 'funds_released',
  null, null, null, null, null, null)$$, 'the DPM records the move to Funds released (accepted)');
select is((tests.wj_ms_task(tests.id('MF'))).status, 'done', 'the reached milestone''s task closes at once');
select is((tests.wj_ms_task(tests.id('MF'))).completed_by_ref, 'proj.milestones:' || tests.id('MF')::text, 'closed by the milestone');
select is((tests.wj_ms_task(tests.id('MD'))).status, 'open', 'a milestone not yet reached keeps its task open');
-- A new owner takes over: the open milestone tasks follow on the next run.
select portal.proj_save_assignment(tests.wj_dcode(tests.id('A')), (tests.wj_owner_assignment(tests.id('P'))).id,
  (tests.wj_owner_assignment(tests.id('P'))).row_version, tests.id('P'), null, null, tests.uid('dpm_a'), 'owner',
  (tests.wj_owner_assignment(tests.id('P'))).valid_from, tests.wj_today(), null);
select portal.proj_save_assignment(tests.wj_dcode(tests.id('A')), null, null, tests.id('P'), null, null, tests.uid('ma_a'), 'owner',
  tests.wj_today(), null, null);
select tests.authenticate_service();
select is((tests.wj_run(now()) -> 'milestone_tasks' ->> 'updated')::int, 2, 'the two open milestone tasks move to the new owner');
select is((tests.wj_ms_task(tests.id('MD'))).owner_user_id, tests.uid('ma_a'), 'the Module Admin owns them now');
select is((tests.wj_ms_task(tests.id('MF'))).owner_user_id, tests.uid('dpm_a'), 'a closed task keeps its owner');
select is((select count(*) from work.task_events e where e.task_id = (tests.wj_ms_task(tests.id('MD'))).id and e.kind = 'assigned'), 1::bigint,
  'the hand-over is in the task history');

select * from finish();
rollback;
