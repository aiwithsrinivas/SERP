-- The field app's "Mark done" (OPEN_DECISIONS #273; DATABASE_DESIGN §8.1.1): portal.work_mark_done as a role x district x
-- action matrix. Idempotent on the phone's client_uuid (a replay returns the task as already received, one history entry);
-- the same key from another user is refused; the owner (or a supervisor with work.task.update) closes a task without a
-- form; a form task closes only from its report and a milestone task only from its milestone; already done or cancelled
-- tasks are refused; another district's task is never found; the receipt column is not writable by users.
-- No district, mandal or role literal: pilots and units come from configuration (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

select tests.create_user('crp2_a'); select tests.assign('crp2_a', 'crp', tests.id('A'), tests.id('V1'));
select tests.create_user('crp_b');  select tests.assign('crp_b', 'crp', tests.id('B'), tests.id('VB1'));

create or replace function tests.md_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.md_task(p_district uuid, p_geo uuid, p_owner uuid, p_form text default null, p_status text default 'open')
returns uuid language sql volatile security definer set search_path = ''
as $$ insert into work.tasks (district_id, geo_unit_id, source_type, source_id, period_key, title_en, owner_user_id, due_on, form_key, status,
                              status_note)
      values (p_district, p_geo, case when p_form is null then 'manual' else 'template' end,
              case when p_form is null then null else gen_random_uuid() end,
              case when p_form is null then null else to_char((now() at time zone 'Asia/Kolkata'), 'YYYY-MM') end,
              'Phone task', p_owner, (now() at time zone 'Asia/Kolkata')::date + 2, p_form, p_status,
              case when p_status = 'cancelled' then 'Not needed' end) returning id $$;
create or replace function tests.md_row(p_id uuid)
returns work.tasks language sql stable security definer set search_path = ''
as $$ select * from work.tasks where id = p_id $$;
create or replace function tests.md_done_events(p_id uuid)
returns bigint language sql stable security definer set search_path = ''
as $$ select count(*) from work.task_events where task_id = p_id and kind = 'status' and to_value = 'done' $$;
-- Security invoker wrapper: runs as the role under test.
create or replace function tests.md_done(p_district uuid, p_id uuid, p_client uuid, p_note text default null)
returns boolean language sql volatile set search_path = ''
as $$ select duplicate from portal.work_mark_done(tests.md_dcode(p_district), p_id, p_note, p_client) $$;
grant execute on all functions in schema tests to authenticated, anon;

select has_function('portal', 'work_mark_done', array['text', 'uuid', 'text', 'uuid'], 'portal.work_mark_done exists');
select is((select prosecdef from pg_proc where oid = 'portal.work_mark_done(text,uuid,text,uuid)'::regprocedure), false, 'and is security invoker');
select has_column('work', 'tasks', 'done_client_uuid', 'work.tasks.done_client_uuid exists');
select has_index('work', 'tasks', 'tasks_done_client_uuid_idx', 'unique partial index on the receipt');
select ok(col_description('work.tasks'::regclass, (select attnum from pg_attribute where attrelid = 'work.tasks'::regclass and attname = 'done_client_uuid')) is not null,
  'the receipt column has a comment');

select tests.remember('T1', tests.md_task(tests.id('A'), tests.id('V1'), tests.uid('crp_a')));
select tests.remember('T2', tests.md_task(tests.id('A'), tests.id('V1'), tests.uid('crp_a')));
select tests.remember('T3', tests.md_task(tests.id('A'), tests.id('V1'), tests.uid('crp_a')));
select tests.remember('TF', tests.md_task(tests.id('A'), tests.id('V1'), tests.uid('crp_a'), 'field.visit_note_sample'));
select tests.remember('TX', tests.md_task(tests.id('A'), tests.id('V1'), tests.uid('crp_a'), null, 'cancelled'));
select tests.remember('T4', tests.md_task(tests.id('A'), tests.id('V1'), tests.uid('crp2_a')));
select tests.remember('TA', tests.md_task(tests.id('A'), tests.id('V1'), tests.uid('apm_a')));
select tests.remember('TB', tests.md_task(tests.id('B'), tests.id('VB1'), tests.uid('crp_b')));

-- ===== the owner marks done from the phone, and the phone replays =================================
select tests.authenticate_as('crp_a');
select is(tests.md_done(tests.id('A'), tests.id('T1'), '00000000-0000-4000-8000-0000000003b1', 'Done at the meeting'), false,
  'CRP A: marks their task done (first time)');
select is(tests.md_done(tests.id('A'), tests.id('T1'), '00000000-0000-4000-8000-0000000003b1', 'Done at the meeting'), true,
  'the replay with the same client_uuid is a duplicate');
select tests.clear_authentication();
select is((tests.md_row(tests.id('T1'))).status, 'done', 'the task is done');
select is((tests.md_row(tests.id('T1'))).completed_by, tests.uid('crp_a'), 'done by the owner');
select is((tests.md_row(tests.id('T1'))).done_client_uuid, '00000000-0000-4000-8000-0000000003b1'::uuid, 'the receipt is kept');
select is((tests.md_row(tests.id('T1'))).status_note, 'Done at the meeting', 'with the note');
select is(tests.md_done_events(tests.id('T1')), 1::bigint, 'one done event (the replay changed nothing)');

-- Without a client_uuid (the portal could call it too): no receipt, still checked.
select tests.authenticate_as('crp_a');
select is(tests.md_done(tests.id('A'), tests.id('T2'), null), false, 'marked done without a receipt');
select tests.clear_authentication();
select is((tests.md_row(tests.id('T2'))).done_client_uuid, null, 'no receipt stored');

-- ===== refusals ====================================================================================
select tests.authenticate_as('crp_a');
select throws_ok($$select tests.md_done(tests.id('A'), tests.id('T1'), '00000000-0000-4000-8000-0000000003b2')$$, '22023',
  'tasks: the task is already done', 'a new key for a task already done: refused (needs attention on the phone)');
select throws_ok($$select tests.md_done(tests.id('A'), tests.id('TF'), '00000000-0000-4000-8000-0000000003b3')$$, '22023',
  'tasks: this task is done by sending its form', 'a form task is closed only by its report');
select throws_ok($$select tests.md_done(tests.id('A'), tests.id('TX'), '00000000-0000-4000-8000-0000000003b4')$$, '22023',
  'tasks: the task was cancelled', 'a cancelled task is not done');
select throws_ok($$select tests.md_done(tests.id('A'), tests.id('TA'), '00000000-0000-4000-8000-0000000003b5')$$, 'P0002', null,
  'CRP A: another person''s task is not found (RLS)');
select throws_ok($$select tests.md_done(tests.id('A'), tests.id('TB'), '00000000-0000-4000-8000-0000000003b6')$$, 'P0002', null,
  'CRP A: a task of another district is never found');
select throws_ok($$select tests.md_done(tests.id('B'), tests.id('TB'), '00000000-0000-4000-8000-0000000003b7')$$, null, null,
  'CRP A: not in district B at all');
select throws_ok($$select work.record_done_receipt(tests.id('T3'), '00000000-0000-4000-8000-0000000003b8')$$, '42501', null,
  'the receipt cannot be written for a task the caller did not just close');
select throws_ok($$update work.tasks set done_client_uuid = '00000000-0000-4000-8000-0000000003b9' where id = tests.id('T3')$$, '42501', null,
  'nor written directly (the task guard)');
select tests.clear_authentication();
select is((tests.md_row(tests.id('TF'))).status, 'open', 'the form task is still open');
select is((tests.md_row(tests.id('T3'))).done_client_uuid, null, 'T3 has no receipt');

-- The same client_uuid from another user is refused, not taken as theirs.
select tests.authenticate_as('crp2_a');
select throws_ok($$select tests.md_done(tests.id('A'), tests.id('T4'), '00000000-0000-4000-8000-0000000003b1')$$, '23505', null,
  'another user''s key is refused (unique receipt), even for their own task');
select tests.clear_authentication();
select is((tests.md_row(tests.id('T4'))).status, 'open', 'and their task stays open (nothing half-done)');

-- A supervisor with work.task.update over the place closes a task of their area.
select tests.authenticate_as('apm_a');
select is(tests.md_done(tests.id('A'), tests.id('T3'), '00000000-0000-4000-8000-0000000003ba'), false, 'APM A closes a task in their mandal');
select tests.clear_authentication();
select is((tests.md_row(tests.id('T3'))).completed_by, tests.uid('apm_a'), 'done by the APM');

-- District B: their own task only.
select tests.authenticate_as('crp_b');
select is(tests.md_done(tests.id('B'), tests.id('TB'), '00000000-0000-4000-8000-0000000003bb'), false, 'CRP B marks their own task done');
select throws_ok($$select tests.md_done(tests.id('B'), tests.id('T1'), '00000000-0000-4000-8000-0000000003b1')$$, null, null,
  'CRP B cannot replay district A''s receipt');
select tests.clear_authentication();
select is((tests.md_row(tests.id('TA'))).status, 'open', 'APM A''s own task untouched');

select * from finish();
rollback;
