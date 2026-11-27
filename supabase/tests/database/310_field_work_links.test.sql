-- Wave 3 wiring across the field and work modules (OPEN_DECISIONS #246; DATABASE_DESIGN §8.1.1, §8.2): the task foreign
-- keys of field.reports and field.visits, the same-district rule, and the report -> task contract end to end through the
-- real functions: sending a report with a task id closes the form task (work.complete_from_report, as the reporter); a
-- draft closes nothing; a returned report reopens nothing; the corrected version sent again leaves the task closed by the
-- same report; an offline replay (same client_uuid) changes nothing; a report cannot close a task of another form, a task
-- without a form, someone else's task or a task of another district.
-- No district, mandal or role literal: pilots and units come from configuration (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

select tests.create_user('crp_b'); select tests.assign('crp_b', 'crp', tests.id('B'), tests.id('VB1'));

create or replace function tests.fw_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.fw_version(p_key text)
returns uuid language sql stable security definer set search_path = ''
as $$ select v.id from config.form_versions v where v.form_key = p_key and v.status = 'published' order by v.version desc limit 1 $$;
create or replace function tests.fw_month()
returns date language sql stable set search_path = ''
as $$ select date_trunc('month', (now() at time zone 'Asia/Kolkata'))::date $$;
-- Platform inserts (as the template job / milestone sync would create tasks).
create or replace function tests.fw_task(p_district uuid, p_geo uuid, p_owner uuid, p_form text)
returns uuid language sql volatile security definer set search_path = ''
as $$ insert into work.tasks (district_id, geo_unit_id, source_type, source_id, period_key, title_en, owner_user_id, due_on, form_key)
      values (p_district, p_geo, case when p_form is null then 'manual' else 'template' end,
              case when p_form is null then null else gen_random_uuid() end,
              case when p_form is null then null else to_char((now() at time zone 'Asia/Kolkata'), 'YYYY-MM') end,
              'Wiring task', p_owner, (now() at time zone 'Asia/Kolkata')::date + 3, p_form) returning id $$;
create or replace function tests.fw_taskrow(p_id uuid)
returns work.tasks language sql stable security definer set search_path = ''
as $$ select * from work.tasks where id = p_id $$;
create or replace function tests.fw_done_events(p_id uuid)
returns bigint language sql stable security definer set search_path = ''
as $$ select count(*) from work.task_events where task_id = p_id and kind = 'status' and to_value = 'done' $$;
create or replace function tests.fw_report(p_id uuid)
returns field.reports language sql stable security definer set search_path = ''
as $$ select * from field.reports where id = p_id $$;
-- Security invoker wrappers: they run as the role under test.
create or replace function tests.fw_send(p_district uuid, p_id uuid, p_form text, p_geo uuid, p_answers jsonb, p_submit boolean, p_task uuid,
                                         p_client uuid default null)
returns uuid language sql volatile set search_path = ''
as $$ select report_id from portal.field_save_report(tests.fw_dcode(p_district), p_id, null, tests.fw_version(p_form), p_geo, null, null,
        tests.fw_month(), (tests.fw_month() + interval '1 month - 1 day')::date, p_answers, p_submit, p_task, null, 'field_app', p_client) $$;
create or replace function tests.fw_dup(p_district uuid, p_form text, p_geo uuid, p_answers jsonb, p_task uuid, p_client uuid)
returns boolean language sql volatile set search_path = ''
as $$ select duplicate from portal.field_save_report(tests.fw_dcode(p_district), null, null, tests.fw_version(p_form), p_geo, null, null,
        tests.fw_month(), (tests.fw_month() + interval '1 month - 1 day')::date, p_answers, true, p_task, null, 'field_app', p_client) $$;
create or replace function tests.fw_visit(p_district uuid, p_geo uuid, p_task uuid)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.field_save_visit(tests.fw_dcode(p_district), null, null, p_geo, null, null, null, 'monitoring', 'Met the group',
        false, null, null, null, null, p_task, 'field_app', null) $$;
create or replace function tests.fw_review(p_district uuid, p_id uuid, p_decision text, p_note text default null)
returns text language sql volatile set search_path = ''
as $$ select portal.field_review_report(tests.fw_dcode(p_district), p_id, p_decision, p_note) $$;
grant execute on all functions in schema tests to authenticated, anon;

create temporary table fw (k text primary key, v jsonb);
insert into fw values
  ('ok', '{"meeting_held": true, "groups_met": 2, "members_present": 23, "savings_collected": 1500, "topics": ["savings_credit"], "overall": "good", "follow_up_needed": false}'),
  ('ok2', '{"meeting_held": true, "groups_met": 3, "members_present": 30, "savings_collected": 2000, "topics": ["livelihoods"], "overall": "good", "follow_up_needed": false}');
grant select on fw to authenticated;

-- ===== structure ===================================================================================
select fk_ok('field', 'reports', 'task_id', 'work', 'tasks', 'id');
select fk_ok('field', 'visits', 'task_id', 'work', 'tasks', 'id');
select ok((select convalidated from pg_constraint where conname = 'reports_task_fk'), 'reports_task_fk is validated');
select ok((select convalidated from pg_constraint where conname = 'visits_task_fk'), 'visits_task_fk is validated');
select has_index('field', 'reports', 'reports_task_idx', 'partial index on field.reports.task_id');
select has_index('field', 'visits', 'visits_task_idx', 'partial index on field.visits.task_id');
select has_trigger('field', 'reports', 'reports_12_task_link', 'same-district trigger on reports');
select has_trigger('field', 'visits', 'visits_12_task_link', 'same-district trigger on visits');
select ok(to_regprocedure('work.complete_from_report(uuid,uuid,text)') is not null, 'the tasks slice''s closing function is installed');
select ok(to_regprocedure('work.complete_from_report(uuid,uuid)') is null, 'and no two-argument variant (the hook calls the published signature)');
select ok(obj_description('field.reports'::regclass, 'pg_class') is not null and col_description('field.reports'::regclass,
  (select attnum from pg_attribute where attrelid = 'field.reports'::regclass and attname = 'task_id')) like '%reports_task_fk%',
  'task_id comment names the foreign key');

-- ===== fixtures ====================================================================================
select tests.remember('TF', tests.fw_task(tests.id('A'), tests.id('V1'), tests.uid('crp_a'), 'field.visit_note_sample'));
select tests.remember('TF2', tests.fw_task(tests.id('A'), tests.id('V1'), tests.uid('crp_a'), 'field.visit_note_sample'));
select tests.remember('TIFC', tests.fw_task(tests.id('A'), tests.id('V1'), tests.uid('crp_a'), 'field.ifc_summary_sample'));
select tests.remember('TM', tests.fw_task(tests.id('A'), tests.id('V1'), tests.uid('crp_a'), null));
select tests.remember('TO', tests.fw_task(tests.id('A'), tests.id('V1'), tests.uid('apm_a'), 'field.visit_note_sample'));
select tests.remember('TB', tests.fw_task(tests.id('B'), tests.id('VB1'), tests.uid('crp_b'), 'field.visit_note_sample'));

-- ===== foreign key and district ====================================================================
select tests.authenticate_as('crp_a');
select throws_ok($$select tests.fw_send(tests.id('A'), null, 'field.visit_note_sample', tests.id('V1'), (select v from fw where k = 'ok'), false,
  '00000000-0000-4000-8000-000000000310')$$, '23503', null, 'a report cannot name a task that does not exist');
select throws_ok($$select tests.fw_send(tests.id('A'), null, 'field.visit_note_sample', tests.id('V1'), (select v from fw where k = 'ok'), true,
  tests.id('TB'))$$, '23503', 'field: the task is not a task of this district', 'nor a task of another district');
select throws_ok($$select tests.fw_visit(tests.id('A'), tests.id('V1'), tests.id('TB'))$$, '23503', 'field: the task is not a task of this district',
  'a visit cannot name a task of another district');
select throws_ok($$select tests.fw_visit(tests.id('A'), tests.id('V1'), '00000000-0000-4000-8000-000000000311')$$, '23503', null,
  'nor a task that does not exist');
select tests.remember('VIS', tests.fw_visit(tests.id('A'), tests.id('V1'), tests.id('TM')));
select is((select task_id from portal.field_visits(tests.fw_dcode(tests.id('A')), tests.id('VIS'))), tests.id('TM'), 'a visit links a task of its district');
select tests.clear_authentication();
select is((tests.fw_taskrow(tests.id('TM'))).status, 'open', 'linking a visit does not close the task');

-- ===== a draft closes nothing; sending closes the form task =========================================
select tests.authenticate_as('crp_a');
select tests.remember('R1', tests.fw_send(tests.id('A'), null, 'field.visit_note_sample', tests.id('V1'), (select v from fw where k = 'ok'), false,
  tests.id('TF'), '00000000-0000-4000-8000-0000000003a1'));
select tests.clear_authentication();
select is((tests.fw_taskrow(tests.id('TF'))).status, 'open', 'a draft with the task id closes nothing');
select tests.authenticate_as('crp_a');
select lives_ok($$select tests.fw_send(tests.id('A'), tests.id('R1'), 'field.visit_note_sample', tests.id('V1'), (select v from fw where k = 'ok'), true,
  null)$$, 'CRP A sends the draft (the task id stays on the report)');
select tests.clear_authentication();
select is((tests.fw_report(tests.id('R1'))).task_id, tests.id('TF'), 'the report keeps its task');
select is((tests.fw_taskrow(tests.id('TF'))).status, 'done', 'sending the report closed the task');
select is((tests.fw_taskrow(tests.id('TF'))).completed_by_ref, 'field.reports:' || tests.id('R1')::text, 'closed by this report');
select is((tests.fw_taskrow(tests.id('TF'))).completed_by, tests.uid('crp_a'), 'closed as the reporter');
select is(tests.fw_done_events(tests.id('TF')), 1::bigint, 'one done event in the task history');

-- New report sent at once from the phone (client_uuid), and its offline replay.
select tests.authenticate_as('crp_a');
select is(tests.fw_dup(tests.id('A'), 'field.visit_note_sample', tests.id('V1'), (select v from fw where k = 'ok2'), tests.id('TF2'),
  '00000000-0000-4000-8000-0000000003a2'), false, 'phone: report with a task id sent (first time)');
select is(tests.fw_dup(tests.id('A'), 'field.visit_note_sample', tests.id('V1'), (select v from fw where k = 'ok2'), tests.id('TF2'),
  '00000000-0000-4000-8000-0000000003a2'), true, 'phone: the replay is a duplicate');
select tests.clear_authentication();
select is((select count(*) from field.reports where client_uuid = '00000000-0000-4000-8000-0000000003a2'), 1::bigint, 'one report only');
select is((tests.fw_taskrow(tests.id('TF2'))).status, 'done', 'the task is done');
select is(tests.fw_done_events(tests.id('TF2')), 1::bigint, 'and closed once (the replay changed nothing)');

-- ===== a return reopens nothing; the correction sent again leaves the task as it is ===================
select tests.authenticate_as('pd_a');
select is(tests.fw_review(tests.id('A'), tests.id('R1'), 'return', 'Please check the savings figure'), 'returned', 'PD returns the report');
select tests.clear_authentication();
select is((tests.fw_report(tests.id('R1'))).status, 'returned', 'the report is returned');
select is((tests.fw_taskrow(tests.id('TF'))).status, 'done', 'the task stays done (a return reopens nothing)');
select tests.authenticate_as('crp_a');
select lives_ok($$select tests.fw_send(tests.id('A'), tests.id('R1'), 'field.visit_note_sample', tests.id('V1'), (select v from fw where k = 'ok2'), true,
  null)$$, 'CRP A sends the corrected version');
select tests.clear_authentication();
select is((tests.fw_report(tests.id('R1'))).version, 2, 'version 2');
select is((tests.fw_taskrow(tests.id('TF'))).completed_by_ref, 'field.reports:' || tests.id('R1')::text, 'still closed by the same report');
select is(tests.fw_done_events(tests.id('TF')), 1::bigint, 'no second closing');

-- ===== what a report cannot close (the send is refused, nothing is half-saved) =====================
select tests.authenticate_as('crp_a');
select throws_ok($$select tests.fw_send(tests.id('A'), null, 'field.visit_note_sample', tests.id('V1'), (select v from fw where k = 'ok'), true,
  tests.id('TM'))$$, '22023', 'tasks: this task is not done by sending a form', 'a task without a form is not closed by a report');
select throws_ok($$select tests.fw_send(tests.id('A'), null, 'field.visit_note_sample', tests.id('V1'), (select v from fw where k = 'ok'), true,
  tests.id('TIFC'))$$, '22023', 'tasks: the report is of another form', 'a task of another form is not closed');
select throws_ok($$select tests.fw_send(tests.id('A'), null, 'field.visit_note_sample', tests.id('V1'), (select v from fw where k = 'ok'), true,
  tests.id('TO'))$$, '42501', 'tasks: this report cannot close the task', 'someone else''s task is not closed by CRP A');
select throws_ok($$select tests.fw_send(tests.id('A'), null, 'field.visit_note_sample', tests.id('V1'), (select v from fw where k = 'ok'), true,
  tests.id('TF'))$$, '22023', 'tasks: the task is already done', 'a task closed by another report is not closed twice');
select tests.clear_authentication();
select is((select count(*) from field.reports where task_id in (tests.id('TM'), tests.id('TIFC'), tests.id('TO'))), 0::bigint,
  'no report was saved by the refused sends');
select is((tests.fw_taskrow(tests.id('TO'))).status, 'open', 'the other person''s task is still open');

-- District B never sees or touches district A's tasks through a report.
select tests.authenticate_as('crp_b');
select throws_ok($$select tests.fw_send(tests.id('B'), null, 'field.visit_note_sample', tests.id('VB1'), (select v from fw where k = 'ok'), true,
  tests.id('TF2'))$$, '23503', 'field: the task is not a task of this district', 'CRP B cannot attach district A''s task');
select lives_ok($$select tests.fw_send(tests.id('B'), null, 'field.visit_note_sample', tests.id('VB1'), (select v from fw where k = 'ok'), true,
  tests.id('TB'))$$, 'CRP B sends a report for their own task');
select tests.clear_authentication();
select is((tests.fw_taskrow(tests.id('TB'))).status, 'done', 'district B''s task closed by its own report');

select * from finish();
rollback;
