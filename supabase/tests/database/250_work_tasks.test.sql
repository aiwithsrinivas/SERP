-- Tasks slice 1 (DATABASE_DESIGN §8.1.1; CORE_FOUNDATION §14.7; ADR-18): structure, configuration, and the RLS matrix
-- role x own/other district x action for tasks, watchers, manual reminders, Escalate now and acknowledgements through the
-- portal.work_* functions: owners and watchers see their tasks, supervisors by geography, PD and admins the district; who
-- may create, change, reassign, cancel; the guards (status rules, owner must hold a role, closed stays closed); the logs
-- are append-only. No district, mandal or role literal: pilots and units come from configuration (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

select tests.create_user('dc_a');    select tests.assign('dc_a', 'district_coordinator', tests.id('A'), tests.id('M1'));
select tests.create_user('apm2_a');  select tests.assign('apm2_a', 'apm', tests.id('A'), tests.id('M2'));
select tests.create_user('crp2_a');  select tests.assign('crp2_a', 'crp', tests.id('A'), tests.id('V2'));
select tests.create_user('dpm_b');   select tests.assign('dpm_b', 'dpm', tests.id('B'));
select tests.create_user('ma_a');    select tests.assign('ma_a', 'module_admin', tests.id('A'));

create or replace function tests.wk_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.wk_today()
returns date language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Kolkata')::date $$;
create or replace function tests.wk_row(p_id uuid)
returns work.tasks language sql stable security definer set search_path = ''
as $$ select * from work.tasks where id = p_id $$;
create or replace function tests.wk_rv(p_id uuid)
returns integer language sql stable security definer set search_path = ''
as $$ select row_version from work.tasks where id = p_id $$;
create or replace function tests.wk_events(p_id uuid, p_kind text)
returns bigint language sql stable security definer set search_path = ''
as $$ select count(*) from work.task_events where task_id = p_id and kind = p_kind $$;

-- Security invoker wrappers: they run as the role under test.
create or replace function tests.wk_save(p_district uuid, p_title text, p_geo uuid, p_owner uuid, p_due date default null, p_id uuid default null,
                                         p_rv integer default null)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.work_save_task(tests.wk_dcode(p_district), p_id, p_rv, p_title, null, 'Details', coalesce(p_due, tests.wk_today() + 5),
        'normal', p_geo, null, p_owner) $$;
create or replace function tests.wk_status(p_district uuid, p_id uuid, p_status text, p_note text default null, p_reason text default null,
                                           p_rv integer default null)
returns uuid language sql volatile set search_path = ''
as $$ select portal.work_set_status(tests.wk_dcode(p_district), p_id, p_rv, p_status, p_note, p_reason) $$;
create or replace function tests.wk_count(p_district uuid, p_scope text)
returns bigint language sql stable set search_path = ''
as $$ select count(*) from portal.work_tasks(tests.wk_dcode(p_district), p_scope, null) $$;
create or replace function tests.wk_sees(p_district uuid, p_id uuid)
returns boolean language sql stable set search_path = ''
as $$ select exists (select 1 from portal.work_tasks(tests.wk_dcode(p_district), null, p_id)) $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== structure =================================================================================
select has_table('work', t, format('work.%s exists', t))
  from unnest(array['reminder_rules', 'task_templates', 'tasks', 'task_watchers', 'task_reminders', 'task_escalations', 'task_events']) t;
select is((select count(*) from pg_tables where schemaname = 'work' and not rowsecurity), 0::bigint, 'RLS is enabled on every work table');
select is((select count(*) from pg_policies where schemaname = 'work' and cmd = 'SELECT'), 7::bigint, 'a select policy on each of the seven tables');
select is((select count(*) from pg_policies where schemaname = 'work' and cmd in ('DELETE', 'ALL')), 0::bigint, 'no delete policy in work');
select is((select count(*) from information_schema.role_table_grants where table_schema = 'work' and grantee in ('anon', 'authenticated')
            and privilege_type in ('DELETE', 'TRUNCATE')), 0::bigint, 'no delete or truncate grant on work tables');
select is((select count(*) from information_schema.role_table_grants where table_schema = 'work' and grantee = 'anon'), 0::bigint, 'anon has no grant in work');
select ok(not has_table_privilege('authenticated', 'work.task_events', 'insert') and not has_table_privilege('authenticated', 'work.task_events', 'update'),
  'users cannot write the task history');
select ok(not has_table_privilege('authenticated', 'work.task_escalations', 'insert'), 'users cannot insert escalation levels directly');
select ok(not has_table_privilege('authenticated', 'work.task_reminders', 'update'), 'the reminder log is append-only for users');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'portal' and p.proname like 'work\_%'),
  22::bigint, 'twenty-two portal.work_* functions (incl. work_mark_done, wiring 20261130800000)');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'work\_%' and p.prosecdef), 0::bigint, 'every portal.work_* function is SECURITY INVOKER');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'work\_%' and has_function_privilege('anon', p.oid, 'execute')),
  0::bigint, 'anon cannot call any portal.work_* function');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'work\_%' and p.proname <> 'work_run_due'
              and not has_function_privilege('authenticated', p.oid, 'execute')),
  0::bigint, 'signed-in users can call every portal.work_* function but the job (RLS decides)');
select ok(not has_function_privilege('authenticated', 'portal.work_run_due(timestamptz)', 'execute'), 'signed-in users cannot run the job through the portal');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where (n.nspname = 'work' or (n.nspname = 'portal' and p.proname like 'work\_%') or p.proname = 'work_task_party')
              and not coalesce(p.proconfig, '{}') @> array['search_path=""']), 0::bigint, 'every work function pins search_path');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'work' and p.proname like 'tg\_%guard' and p.prosecdef), 0::bigint,
  'the guards are security invoker (they tell a signed-in user from the platform by current_user)');
select is((select count(*) from information_schema.columns where table_schema = 'work'
            and column_name ~ '(phone|mobile|aadhaar|aadhar|bank|account_no|ifsc|member_name|person_name)'), 0::bigint,
  'no phone, Aadhaar, bank or member-name column in work');
select is((select count(*) from iam.permissions where module_key = 'work'), 9::bigint, 'nine work permission codes are seeded');
select ok(exists (select 1 from core.modules where key = 'work'), 'module work is registered');
select is((select count(*) from core.delegation_policies where capability in ('reminder_rules.override', 'task_templates.manage') and district_id is null),
  4::bigint, 'reminder-rule override and template delegation are seeded for two roles each');
select ok(exists (select 1 from pg_trigger where tgname = 'milestones_95_work_tasks' and tgrelid = 'proj.milestones'::regclass),
  'reaching a milestone closes its task (trigger on proj.milestones)');
select is((select count(*) from iam.role_permissions rp join iam.roles r on r.id = rp.role_id
            where r.key in ('content_editor', 'partner_user', 'viewer') and rp.permission_code like 'work.%'), 0::bigint,
  'the website editor, partner users and viewers hold no task permission');

-- ===== configuration ============================================================================
select is((select count(*) from work.reminder_rules where district_id is null), 1::bigint, 'one platform default rule set');
select is((select before_days from work.reminder_rules where district_id is null), array[2, 1, 0], 'default reminders 2, 1 and 0 days before');
select is((select jsonb_array_length(ladder) from work.reminder_rules where district_id is null), 3, 'default ladder has three levels');
select is((select ack_hold_days from work.reminder_rules where district_id is null), 2, 'acknowledge hold 2 days (CORE_FOUNDATION §14.7.1)');
select is((select channels from work.reminder_rules where district_id is null), array['inapp'], 'only in-app by default (no provider, #39)');
select is((select count(*) from work.task_templates where is_example and not enabled and district_id is null), 2::bigint,
  'two configuration examples, disabled and without district');
select is((select count(*) from work.task_templates where district_id is not null), 0::bigint, 'no district template is seeded');
select is((select count(*) from work.tasks), 0::bigint, 'no task is seeded');
select throws_ok($$insert into work.task_templates (district_id, code, title_en, recurrence, owner_rule, enabled, is_example)
  values (null, 'x.y', 'X', '{"freq":"monthly","day":5}', '{"kind":"group","permission":"work.task.mine"}', true, true)$$,
  '23514', null, 'a platform example can never be enabled');
select throws_ok($$insert into work.task_templates (district_id, code, title_en, recurrence, owner_rule, is_example)
  values (null, 'x.z', 'X', '{"freq":"monthly","day":40}', '{"kind":"group","permission":"work.task.mine"}', true)$$,
  '23514', null, 'a recurrence is checked (day 1-31)');
select ok(work.valid_ladder((select ladder from work.reminder_rules where district_id is null)), 'the default ladder is valid');
select ok(not work.valid_ladder('[{"level": 2, "after_days": 1, "targets": [{"kind": "project_owner"}]}]'), 'ladder levels start at 1');
select ok(not work.valid_ladder('[{"level": 1, "after_days": 1, "targets": [{"kind": "person", "name": "x"}]}]'), 'a ladder target is never a name');

-- ===== create: who may, where ====================================================================
select tests.authenticate_as('apm_a');
select tests.remember('T1', tests.wk_save(tests.id('A'), 'Village task', tests.id('V1'), tests.uid('crp_a')));
select ok(tests.id('T1') is not null, 'APM A creates a task in a village of their mandal for the CRP there');
select is((tests.wk_row(tests.id('T1'))).source_type, 'manual', 'it is a manual task');
select is((tests.wk_row(tests.id('T1'))).status, 'open', 'it starts open');
select is((tests.wk_row(tests.id('T1'))).trust_level::text, 'reported', 'and reported');
select throws_ok($$select tests.wk_save(tests.id('A'), 'Other mandal', tests.id('V2'), tests.uid('crp2_a'))$$, '22023', null,
  'APM A cannot create a task in another mandal (the guard sees only places in their scope)');
select throws_ok($$select tests.wk_save(tests.id('A'), 'Past', tests.id('V1'), tests.uid('crp_a'), tests.wk_today() - 1)$$, '22023', null,
  'a new task is not due in the past');
select throws_ok($$select tests.wk_save(tests.id('A'), 'Editor', tests.id('V1'), tests.uid('ce_a'))$$, '23514', null,
  'the owner must hold a role with tasks in the district (the website editor does not)');
select throws_ok($$select tests.wk_save(tests.id('B'), 'Other district', tests.id('VB1'), tests.uid('apm_a'))$$, '42501', null,
  'APM A cannot create a task in district B');
select throws_ok($$insert into work.tasks (district_id, geo_unit_id, source_type, source_id, title_en, owner_user_id, due_on)
  values (tests.id('A'), tests.id('V1'), 'milestone', gen_random_uuid(), 'X', tests.uid('crp_a'), current_date + 3)$$, '42501', null,
  'users create only manual tasks; the other sources are written by the platform');

select tests.authenticate_as('dpm_a');
select tests.remember('T2', tests.wk_save(tests.id('A'), 'District task', tests.id('DA'), tests.uid('apm_a')));
select ok(tests.id('T2') is not null, 'DPM A creates a district-level task for the APM');
select tests.remember('T3', tests.wk_save(tests.id('A'), 'My own task', null, null));
select is((tests.wk_row(tests.id('T3'))).owner_user_id, tests.uid('dpm_a'), 'without an owner the creator owns it');
select is((tests.wk_row(tests.id('T3'))).geo_unit_id, tests.id('DA'), 'without a place it is district-wide');

select tests.authenticate_as('pd_a');
select tests.remember('T4', tests.wk_save(tests.id('A'), 'PD task', tests.id('M2'), tests.uid('apm2_a')));
select ok(tests.id('T4') is not null, 'the PD creates tasks (matrix R C)');

select tests.authenticate_as('crp_a');
select throws_ok($$select tests.wk_save(tests.id('A'), 'CRP task', tests.id('V1'), null)$$, '42501', null, 'a CRP cannot create tasks (matrix R U, own)');

select tests.authenticate_as('dpm_b');
select tests.remember('TB', tests.wk_save(tests.id('B'), 'B task', tests.id('VB1'), tests.uid('dpm_b')));
select ok(tests.id('TB') is not null, 'DPM B creates a task in district B');

-- ===== read: owners, watchers, supervisors by geography, district =================================
select tests.authenticate_as('crp_a');
select ok(tests.wk_sees(tests.id('A'), tests.id('T1')), 'CRP A sees the task they own');
select ok(not tests.wk_sees(tests.id('A'), tests.id('T2')), 'CRP A does not see another person''s task');
select is(tests.wk_count(tests.id('A'), 'mine'), 1::bigint, 'CRP A: one task on My tasks');
select is(tests.wk_count(tests.id('A'), 'team'), 1::bigint, 'CRP A: no team board beyond their own');
select is((select my_part from portal.work_tasks(tests.wk_dcode(tests.id('A')), null, tests.id('T1'))), 'owner', 'their part is owner');

select tests.authenticate_as('apm_a');
select ok(tests.wk_sees(tests.id('A'), tests.id('T1')), 'APM A sees the village task of their mandal (supervisor by geography)');
select ok(tests.wk_sees(tests.id('A'), tests.id('T2')), 'APM A sees the district task they own');
select ok(not tests.wk_sees(tests.id('A'), tests.id('T4')), 'APM A does not see a task of another mandal');
select is(tests.wk_count(tests.id('A'), 'mine'), 1::bigint, 'APM A: one task they are part of');

select tests.authenticate_as('apm2_a');
select ok(not tests.wk_sees(tests.id('A'), tests.id('T1')), 'APM of mandal 2 does not see the mandal-1 village task');
select ok(not tests.wk_sees(tests.id('A'), tests.id('T2')), 'nor the district-level task owned by someone else');
select ok(tests.wk_sees(tests.id('A'), tests.id('T4')), 'but sees their own');

select tests.authenticate_as('dc_a');
select ok(tests.wk_sees(tests.id('A'), tests.id('T1')), 'the District Coordinator of mandal 1 sees the village task');

select tests.authenticate_as('pd_a');
select is(tests.wk_count(tests.id('A'), 'team'), 4::bigint, 'the PD sees every task of the district');
select ok(not tests.wk_sees(tests.id('A'), tests.id('TB')), 'not a task of district B');
select tests.authenticate_as('da_a');
select is(tests.wk_count(tests.id('A'), 'team'), 4::bigint, 'the District Admin sees every task of the district');
select tests.authenticate_as('ma_a');
select is(tests.wk_count(tests.id('A'), 'team'), 4::bigint, 'the Module Admin sees the district (D)');
select tests.authenticate_as('state');
select is(tests.wk_count(tests.id('A'), 'team') + tests.wk_count(tests.id('B'), 'team'), 5::bigint, 'the State Admin reads every district (S)');
select tests.authenticate_as('da_b');
select is(tests.wk_count(tests.id('B'), 'team'), 1::bigint, 'District Admin B sees district B''s task');
select is((select count(*) from work.tasks where district_id = tests.id('A')), 0::bigint, 'and nothing of district A, even directly');
select ok(portal.work_overview(tests.wk_dcode(tests.id('A'))) is null, 'district A is not visible to District Admin B');

select tests.authenticate_as('ce_a');
select is((select count(*) from work.tasks), 0::bigint, 'the website editor sees no task');
select tests.authenticate_as('partner_a');
select is((select count(*) from work.tasks), 0::bigint, 'a partner user sees no task');
select tests.authenticate_as('ended_a');
select is((select count(*) from work.tasks), 0::bigint, 'an ended assignment sees no task');
select tests.authenticate_as('future_a');
select is((select count(*) from work.tasks), 0::bigint, 'a future assignment sees no task');
select tests.authenticate_as('suspended_a');
select is((select count(*) from work.tasks), 0::bigint, 'a suspended account sees no task');
select tests.authenticate_anon();
select throws_ok($$select count(*) from work.tasks$$, '42501', null, 'anon cannot read tasks');

-- ===== update: owner status, supervisor edits, reassign, cancel ===================================
select tests.authenticate_as('crp_a');
select lives_ok($$select tests.wk_status(tests.id('A'), tests.id('T1'), 'in_progress', 'Started the visit')$$, 'the owner starts the task');
select is((tests.wk_row(tests.id('T1'))).status, 'in_progress', 'in progress');
select throws_ok($$select tests.wk_status(tests.id('A'), tests.id('T1'), 'blocked', null, null)$$, '22023', null, 'blocked needs a reason');
select lives_ok($$select tests.wk_status(tests.id('A'), tests.id('T1'), 'blocked', null, 'Group did not meet')$$, 'blocked with a reason');
select ok((tests.wk_row(tests.id('T1'))).blocked_since is not null, 'blocked_since is set');
select throws_ok($$select tests.wk_save(tests.id('A'), 'Renamed by CRP', tests.id('V1'), null, null, tests.id('T1'))$$, '42501', null,
  'the owner cannot change the title or due date (supervisor only)');
select throws_ok($$select tests.wk_status(tests.id('A'), tests.id('T1'), 'cancelled', 'No longer needed')$$, '42501', null,
  'the owner cannot cancel a task');
select throws_ok($$select tests.wk_status(tests.id('A'), tests.id('T1'), 'in_progress', null, null, 1)$$, '40001', null,
  'a stale row version is refused');
select throws_ok($$update work.tasks set trust_level = 'verified' where id = tests.id('T1')$$, '42501', null, 'the trust level is not changed by users');

select tests.authenticate_as('apm_a');
select lives_ok($$select tests.wk_save(tests.id('A'), 'Village task (renamed)', tests.id('V1'), null, tests.wk_today() + 6, tests.id('T1'))$$,
  'APM A (supervisor) changes the title and due date');
select is((tests.wk_row(tests.id('T1'))).due_on, tests.wk_today() + 6, 'the due date moved');
select is(tests.wk_events(tests.id('T1'), 'due'), 1::bigint, 'the history records the due-date change');

select tests.authenticate_as('apm2_a');
select throws_ok($$select tests.wk_save(tests.id('A'), 'Hijack', tests.id('V1'), null, null, tests.id('T1'))$$, 'P0002', null,
  'APM of mandal 2 cannot even find the task');

select tests.authenticate_as('pd_a');
select throws_ok($$select portal.work_assign(tests.wk_dcode(tests.id('A')), tests.id('T1'), null, tests.uid('apm_a'))$$, '42501', null,
  'the PD cannot reassign (matrix R C)');
select tests.authenticate_as('dpm_a');
select throws_ok($$select portal.work_assign(tests.wk_dcode(tests.id('A')), tests.id('T3'), null, tests.uid('ce_a'))$$, '23514', null,
  'the new owner must hold a role with tasks');
select lives_ok($$select portal.work_assign(tests.wk_dcode(tests.id('A')), tests.id('T3'), null, tests.uid('apm_a'))$$, 'DPM A reassigns their task to APM A');
select is((tests.wk_row(tests.id('T3'))).owner_user_id, tests.uid('apm_a'), 'the APM owns it now');
select is(tests.wk_events(tests.id('T3'), 'assigned'), 1::bigint, 'the history records the reassignment');
select throws_ok($$select tests.wk_status(tests.id('A'), tests.id('T3'), 'cancelled', null)$$, '22023', null, 'cancelling needs a note');
select lives_ok($$select tests.wk_status(tests.id('A'), tests.id('T3'), 'cancelled', 'Duplicate of another task')$$, 'a supervisor cancels with a note');
select tests.authenticate_as('apm_a');
select throws_ok($$select tests.wk_status(tests.id('A'), tests.id('T3'), 'open', null)$$, '22023', null, 'a closed task cannot be reopened');
select lives_ok($$select tests.wk_status(tests.id('A'), tests.id('T2'), 'done', 'Sent the list')$$, 'the owner marks their task done');
select is((tests.wk_row(tests.id('T2'))).completed_by, tests.uid('apm_a'), 'done is stamped with the person');
select ok((tests.wk_row(tests.id('T2'))).completed_at is not null, 'and the time');
select is((select note from work.task_events where task_id = tests.id('T2') and kind = 'status' and to_value = 'done'), 'Sent the list',
  'the note is kept in the history');

-- ===== watchers ==================================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('T5', tests.wk_save(tests.id('A'), 'Watched task', tests.id('DA'), tests.uid('dpm_a')));
select lives_ok($$select portal.work_add_watcher(tests.wk_dcode(tests.id('A')), tests.id('T5'), tests.uid('crp2_a'), 'Named in the letter')$$,
  'DPM A adds a CRP of mandal 2 as watcher');
select throws_ok($$select portal.work_add_watcher(tests.wk_dcode(tests.id('A')), tests.id('T5'), tests.uid('crp2_a'), null)$$, '23505', null,
  'a person watches a task once');
select throws_ok($$select portal.work_add_watcher(tests.wk_dcode(tests.id('A')), tests.id('T5'), tests.uid('ce_a'), null)$$, '23514', null,
  'a watcher must hold a role with tasks');
select tests.authenticate_as('crp2_a');
select ok(tests.wk_sees(tests.id('A'), tests.id('T5')), 'the watcher sees the task');
select is((select my_part from portal.work_tasks(tests.wk_dcode(tests.id('A')), null, tests.id('T5'))), 'watcher', 'as watcher');
select is((select count(*) from portal.work_watchers(tests.wk_dcode(tests.id('A')), tests.id('T5'))), 1::bigint, 'and its watchers');
select throws_ok($$select tests.wk_status(tests.id('A'), tests.id('T5'), 'in_progress')$$, '42501', null, 'a watcher does not change the task');
select throws_ok($$select portal.work_add_watcher(tests.wk_dcode(tests.id('A')), tests.id('T5'), tests.uid('crp_a'), null)$$, '42501', null,
  'a CRP cannot add watchers');
select tests.authenticate_as('dpm_a');
select lives_ok($$select portal.work_remove_watcher(tests.wk_dcode(tests.id('A')),
  (select id from portal.work_watchers(tests.wk_dcode(tests.id('A')), tests.id('T5'))))$$, 'DPM A removes the watcher');
select tests.authenticate_as('crp2_a');
select ok(not tests.wk_sees(tests.id('A'), tests.id('T5')), 'a removed watcher no longer sees the task');

-- ===== manual reminder, Escalate now, acknowledge ================================================
select tests.authenticate_as('crp_a');
select throws_ok($$select portal.work_remind(tests.wk_dcode(tests.id('A')), tests.id('T1'), 'Please')$$, '42501', null, 'a CRP cannot press Remind owner');
select throws_ok($$select portal.work_escalate(tests.wk_dcode(tests.id('A')), tests.id('T1'), null)$$, '42501', null, 'nor Escalate now');
select throws_ok($$insert into work.task_events (task_id, kind) values (tests.id('T1'), 'created')$$, '42501', null, 'nor write the history');
select tests.authenticate_as('apm_a');
select lives_ok($$select portal.work_remind(tests.wk_dcode(tests.id('A')), tests.id('T1'), 'Please send the visit note')$$, 'APM A reminds the owner');
select is((select kind || ':' || coalesce(note, '') from work.task_reminders where task_id = tests.id('T1')), 'manual:Please send the visit note',
  'the manual reminder is logged with its message');
select is((select sent_by from work.task_reminders where task_id = tests.id('T1')), tests.uid('apm_a'), 'and the sender');
select is(tests.wk_events(tests.id('T1'), 'reminded'), 1::bigint, 'and shows in the history');
select throws_ok($$update work.task_reminders set note = 'x' where task_id = tests.id('T1')$$, '42501', null, 'the reminder log cannot be changed');
select tests.authenticate_as('dpm_a');
select tests.remember('E1', portal.work_escalate(tests.wk_dcode(tests.id('A')), tests.id('T1'), 'Blocked for a week'));
select is((select level from work.task_escalations where id = tests.id('E1')), 1, 'Escalate now reaches level 1');
select is((select reason from work.task_escalations where id = tests.id('E1')), 'manual', 'reason manual');
select is((select target_user_ids from work.task_escalations where id = tests.id('E1')), array[tests.uid('apm_a')],
  'level 1 goes to the nearest supervisor of the place (the APM of the mandal), never the owner');
select throws_ok($$select portal.work_escalate(tests.wk_dcode(tests.id('A')), tests.id('T1'), null)$$, '22023', null,
  'one level a day: a second Escalate now the same day is refused');
select tests.authenticate_as('crp_a');
select throws_ok($$select portal.work_acknowledge(tests.wk_dcode(tests.id('A')), tests.id('E1'), 'ok')$$, 'P0002', null,
  'the owner cannot acknowledge an escalation');
select tests.authenticate_as('apm_a');
select is((select count(*) from portal.work_inbox(tests.wk_dcode(tests.id('A'))) where kind = 'escalation' and not acknowledged), 1::bigint,
  'the escalation is in the APM''s inbox');
select is((portal.work_overview(tests.wk_dcode(tests.id('A'))) #>> '{mine,escalated_to_me}')::int, 1, 'and counted as escalated to them');
select ok((select can_acknowledge from portal.work_task_history(tests.wk_dcode(tests.id('A')), tests.id('T1')) where kind = 'escalation'),
  'the history offers the target Acknowledge');
select lives_ok($$select portal.work_acknowledge(tests.wk_dcode(tests.id('A')), tests.id('E1'), 'Will visit on Friday')$$, 'the APM acknowledges it');
select is((select acknowledged_by from work.task_escalations where id = tests.id('E1')), tests.uid('apm_a'), 'stamped with the APM');
select throws_ok($$select portal.work_acknowledge(tests.wk_dcode(tests.id('A')), tests.id('E1'), 'again')$$, 'P0002', null, 'acknowledged once');
select throws_ok($$update work.task_escalations set target_user_ids = '{}' where id = tests.id('E1')$$, '42501', null,
  'the escalation itself cannot be changed');
select tests.authenticate_as('crp_a');
select is((select count(*) from portal.work_task_history(tests.wk_dcode(tests.id('A')), tests.id('T1')) where kind = 'escalation' and acknowledged_at is not null),
  1::bigint, 'the owner sees the acknowledgement in the history');
select tests.authenticate_as('pd_b');
select is((select count(*) from work.task_escalations), 0::bigint, 'PD B sees no escalation of district A');
select is((select count(*) from work.task_events where task_id = tests.id('T1')), 0::bigint, 'nor its history');

-- ===== templates: manage + delegation ===========================================================
select tests.clear_authentication();
create or replace function tests.wk_touch_examples()
returns bigint language sql volatile set search_path = ''
as $$ with u as (update work.task_templates set title_en = 'x' where is_example returning 1) select count(*) from u $$;
grant execute on function tests.wk_touch_examples() to authenticated;
create or replace function tests.wk_tpl(p_district uuid, p_code text, p_kind text default 'each_holder', p_perm text default 'work.task.mine')
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.work_save_template(tests.wk_dcode(p_district), null, null, p_code, 'Monthly report', null, null, null,
        'monthly', 5, null, null, 5, p_kind, p_perm, null, 'normal', '2, 1', (select id from geo.geo_units where district_id = p_district and level = 'district'),
        null, null, null) $$;
grant execute on function tests.wk_tpl(uuid, text, text, text) to authenticated;
select tests.authenticate_as('pd_a');
select tests.remember('TPL', tests.wk_tpl(tests.id('A'), 'field.monthly_report'));
select ok(tests.id('TPL') is not null, 'the PD creates a district template (work.template.manage + delegated task_templates.manage)');
select ok(not (select enabled from work.task_templates where id = tests.id('TPL')), 'a new template starts disabled');
select is((select reminder_before_days from work.task_templates where id = tests.id('TPL')), array[2, 1], 'its reminder days');
select throws_ok($$select tests.wk_tpl(tests.id('A'), 'field.bad_perm', 'group', 'no.such.permission')$$, '22023', null,
  'the owner rule must name a catalogued permission');
select lives_ok($$select portal.work_set_template_enabled(tests.wk_dcode(tests.id('A')), tests.id('TPL'), true)$$, 'the PD switches it on');
select is((select count(*) from portal.work_template_preview(tests.wk_dcode(tests.id('A')), tests.id('TPL'), 3)), 3::bigint, 'preview: next three occurrences');
select ok((select bool_and(extract(isodow from due_on) <> 7) from portal.work_template_preview(tests.wk_dcode(tests.id('A')), tests.id('TPL'), 12)),
  'with the Sunday shift no due date falls on a Sunday');
select is(tests.wk_touch_examples(), 0::bigint, 'the PD cannot change a platform example (RLS: no row)');
select tests.authenticate_as('dpm_a');
select throws_ok($$select tests.wk_tpl(tests.id('A'), 'field.dpm_template')$$, '42501', null, 'a DPM cannot manage templates');
select is((select count(*) from portal.work_templates(tests.wk_dcode(tests.id('A')), null)), 3::bigint, 'but reads them: one district template and two examples');
select tests.authenticate_as('crp_a');
select is((select count(*) from work.task_templates where district_id is not null), 0::bigint, 'a CRP does not read district templates');
select tests.authenticate_as('pd_b');
select throws_ok($$select tests.wk_tpl(tests.id('A'), 'field.other')$$, '42501', null, 'PD B cannot add a template in district A');
-- A district-specific deny takes the delegated power away in district A only.
select tests.authenticate_as('super');
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('task_templates.manage', tests.role_id('project_director'), tests.id('A'), 'deny', 'test: the State keeps district A''s calendar');
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.wk_tpl(tests.id('A'), 'field.after_deny')$$, '42501', null, 'with a district deny the PD of A cannot add templates');
select tests.authenticate_as('pd_b');
select ok(tests.wk_tpl(tests.id('B'), 'field.b_report') is not null, 'the deny does not leak to district B');

-- ===== reminder rules: platform default, district override within the delegation ==================
select tests.clear_authentication();
create or replace function tests.wk_rule(p_district uuid, p_before text, p_overdue text, p_shift text, p_channels text)
returns uuid language sql volatile set search_path = ''
as $$ select portal.work_save_reminder_rule(tests.wk_dcode(p_district), null, p_before, p_overdue, p_shift, p_channels, 'test') $$;
grant execute on function tests.wk_rule(uuid, text, text, text, text) to authenticated;
select tests.authenticate_as('pd_a');
select is((portal.work_reminder_rules(tests.wk_dcode(tests.id('A'))) -> 'limits' -> 'fields') @> '["before_days","overdue_daily","holiday_shift","channels"]', true,
  'the PD may set the four delegated fields');
select ok(not (portal.work_reminder_rules(tests.wk_dcode(tests.id('A'))) -> 'limits' -> 'fields') ? 'ladder', 'but not the ladder');
select lives_ok($$select tests.wk_rule(tests.id('A'), '3, 1', null, null, 'inapp,email')$$, 'the PD sets reminder days and channels for district A');
select is((select before_days from work.rule_for(tests.id('A'))), array[3, 1], 'effective reminder days of A');
select is((select ladder from work.rule_for(tests.id('A'))), (select ladder from work.reminder_rules where district_id is null),
  'the ladder is inherited from the platform default');
select is((select before_days from work.rule_for(tests.id('B'))), array[2, 1, 0], 'district B keeps the default');
select throws_ok($$select tests.wk_rule(tests.id('A'), null, null, null, 'inapp,sms')$$, '42501', null, 'SMS stays with the Super Admin');
select throws_ok($$update work.reminder_rules set blocked_days = 9 where district_id = tests.id('A')$$, '42501', null,
  'the blocked threshold stays with the Super Admin');
select throws_ok($$update work.reminder_rules set ack_hold_days = 0 where district_id = tests.id('A')$$, '42501', null,
  'so does the acknowledge hold');
update work.reminder_rules set note = 'changed by a PD' where district_id is null;
select tests.authenticate_as('super');
select isnt((select note from work.reminder_rules where district_id is null), 'changed by a PD', 'the PD cannot change the platform default (RLS)');
select tests.authenticate_as('dpm_a');
select throws_ok($$select tests.wk_rule(tests.id('A'), '1', null, null, null)$$, '42501', null, 'a DPM cannot set reminder rules');
select ok((portal.work_reminder_rules(tests.wk_dcode(tests.id('A'))) -> 'platform') is not null, 'every member reads the platform default');
select tests.authenticate_as('super');
select lives_ok($$update work.reminder_rules set blocked_days = 7 where district_id = tests.id('A')$$, 'the Super Admin may set any field of an override');
select tests.authenticate_as('da_b');
select throws_ok($$select tests.wk_rule(tests.id('A'), '1', null, null, null)$$, '42501', null, 'District Admin B cannot set district A''s rules');
select lives_ok($$select tests.wk_rule(tests.id('B'), '1', 'false', null, null)$$, 'but sets district B''s');

select * from finish();
rollback;
