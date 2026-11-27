-- Editable figures (migration 20261129100000; DATABASE_DESIGN §14.1.1, OPEN_DECISIONS #160-#165): an update is a new
-- reported row that the tiles show at once (latest as-of; on the same date a district entry before a SERP capture), a
-- reported row can be corrected in place or withdrawn with a reason by holders of proj.aggregate.create, reference rows
-- stay read-only, a verified row is corrected by a new row, and nobody verifies a figure they recorded or corrected.
-- History of a key. RLS matrix role x own/other district x action (correct, withdraw, history). No district, mandal or
-- role literal: pilots and users come from tests.setup_cast, programmes from the registry by order.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.fc_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.fc_today()
returns date language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Kolkata')::date $$;
create or replace function tests.fc_row(p_id uuid)
returns proj.aggregate_reports language sql stable security definer set search_path = ''
as $$ select r from proj.aggregate_reports r where r.id = p_id $$;
create or replace function tests.fc_rv(p_id uuid)
returns integer language sql stable security definer set search_path = ''
as $$ select r.row_version from proj.aggregate_reports r where r.id = p_id $$;
-- First programme of the registry whose measure indicator is a pair (strategic targets) and that has a reference figure in p_district.
create or replace function tests.fc_prog(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$
  select p.code from proj.programmes p join config.indicators i on i.code = p.measure_indicator_code and i.shape = 'pair'
   where p.deleted_at is null
     and exists (select 1 from proj.aggregate_reports r where r.programme_id = p.id and r.district_id = p_district
                   and r.indicator_code = i.code and r.trust_level = 'reference')
   order by p.category_code, p.sort_order, p.code limit 1
$$;
create or replace function tests.fc_measure(p_code text)
returns text language sql stable security definer set search_path = ''
as $$ select p.measure_indicator_code from proj.programmes p where p.code = p_code $$;
create or replace function tests.fc_ref(p_district uuid, p_indicator text, p_programme text default null)
returns uuid language sql stable security definer set search_path = ''
as $$
  select r.id from proj.aggregate_reports r left join proj.programmes p on p.id = r.programme_id
   where r.district_id = p_district and r.indicator_code = p_indicator and p.code is not distinct from p_programme
     and r.trust_level = 'reference'
   order by r.source_system limit 1
$$;
-- A count indicator without breakdown that is aggregate-only (no register method).
create or replace function tests.fc_count_indicator()
returns text language sql stable security definer set search_path = ''
as $$ select i.code from config.indicators i where i.unit = 'count' and i.shape = 'value' and i.dimension = 'none'
       and i.method = 'aggregate' and i.deleted_at is null order by i.category_code, i.sort_order, i.code limit 1 $$;

-- Security invoker wrappers: they run as the role under test.
create or replace function tests.fc_create(p_district uuid, p_indicator text, p_programme text, p_value numeric,
                                           p_target numeric, p_achieved numeric, p_as_of date default null)
returns uuid language sql volatile set search_path = ''
as $$
  select portal.aggregate_create(tests.fc_dcode(p_district), p_indicator, p_programme, null, p_value, p_target, p_achieved,
                                 coalesce(p_as_of, tests.fc_today()), null, 'DRDA MIS (test)', null)
$$;
create or replace function tests.fc_correct(p_district uuid, p_id uuid, p_value numeric, p_target numeric, p_achieved numeric,
                                            p_as_of date default null, p_note text default 'DRDA MIS, corrected (test)',
                                            p_rv integer default null)
returns text language sql volatile set search_path = ''
as $$
  select portal.aggregate_correct(tests.fc_dcode(p_district), p_id, coalesce(p_rv, tests.fc_rv(p_id)), p_value, p_target,
                                  p_achieved, coalesce(p_as_of, tests.fc_today()), 'Corrected period', p_note, null)
$$;
create or replace function tests.fc_withdraw(p_district uuid, p_id uuid, p_reason text)
returns text language sql volatile set search_path = ''
as $$ select portal.aggregate_withdraw(tests.fc_dcode(p_district), p_id, tests.fc_rv(p_id), p_reason) $$;
create or replace function tests.fc_verify(p_district uuid, p_id uuid)
returns text language sql volatile set search_path = ''
as $$ select portal.aggregate_verify(tests.fc_dcode(p_district), p_id, tests.fc_rv(p_id)) $$;
create or replace function tests.fc_shown(p_district uuid, p_indicator text, p_programme text default null)
returns uuid language sql stable set search_path = ''
as $$ select v.report_id from portal.dashboard_values(tests.fc_dcode(p_district)) v
       where v.scope = 'district' and v.indicator_code = p_indicator and v.programme_code is not distinct from p_programme $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== structure ================================================================================
select has_column('proj', 'aggregate_reports', 'corrected_by', 'aggregate_reports.corrected_by added');
select has_column('proj', 'aggregate_reports', 'withdrawn_reason', 'aggregate_reports.withdrawn_reason added');
select policies_are('proj', 'aggregate_reports',
  array['aggregate_reports_select', 'aggregate_reports_insert', 'aggregate_reports_update', 'aggregate_reports_update_correct'],
  'aggregate_reports: select, insert, update (verify) and update (correct / withdraw) policies; no delete');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'portal' and p.proname in ('aggregate_history', 'aggregate_correct', 'aggregate_withdraw')
      and not p.prosecdef and coalesce(p.proconfig, '{}') @> array['search_path=""']
      and not has_function_privilege('anon', p.oid, 'execute') and has_function_privilege('authenticated', p.oid, 'execute')),
  3::bigint, 'three new portal functions: security invoker, pinned search_path, signed-in only');
select ok(not (select p.prosecdef from pg_proc p where p.oid = 'proj.aggregate_check_values(text, uuid, text, numeric, numeric, numeric)'::regprocedure),
  'the value check is security invoker');

-- ===== an update is a new reported row, shown at once =============================================
select tests.authenticate_as('da_a');
select tests.remember('C1', tests.fc_create(tests.id('A'), tests.fc_count_indicator(), null, 100, null, null));
select is((tests.fc_row(tests.id('C1'))).trust_level, 'reported'::core.trust_level, 'District Admin A: the figure is reported');
select is(tests.fc_shown(tests.id('A'), tests.fc_count_indicator()), tests.id('C1'), 'and the tile shows it at once');

-- ===== correct in place (reported only, proj.aggregate.create) ===================================
select is(tests.fc_correct(tests.id('A'), tests.id('C1'), 110, null, null), 'corrected', 'District Admin A corrects their reported figure');
select is((tests.fc_row(tests.id('C1'))).value, 110::numeric, 'the value is corrected in place');
select is((tests.fc_row(tests.id('C1'))).corrected_by, tests.uid('da_a'), 'corrected_by from the session');
select ok((tests.fc_row(tests.id('C1'))).corrected_at is not null, 'corrected_at stamped');
select is((tests.fc_row(tests.id('C1'))).source_note_en, 'DRDA MIS, corrected (test)', 'the source note is corrected too');
select is((tests.fc_row(tests.id('C1'))).trust_level, 'reported'::core.trust_level, 'and it stays reported');
select throws_ok(format($$select tests.fc_correct(tests.id('A'), tests.id('C1'), 111, null, null, null, 'x (test)', %s)$$,
                        (tests.fc_rv(tests.id('C1')) - 1)), '40001', null, 'a stale row version is refused');
select throws_ok($$select tests.fc_correct(tests.id('A'), tests.id('C1'), -1, null, null)$$, '22023', null, 'no negative value');
select throws_ok($$select tests.fc_correct(tests.id('A'), tests.id('C1'), 10.5, null, null)$$, '22023', null, 'a count stays whole');
select throws_ok($$select tests.fc_correct(tests.id('A'), tests.id('C1'), 5, 5, 1)$$, '22023', null, 'the shape stays the indicator''s');
select throws_ok($$select tests.fc_correct(tests.id('A'), tests.id('C1'), 5, null, null, tests.fc_today() + 2)$$, '22023', null,
  'no future as-of date (IST)');
select throws_ok($$select tests.fc_correct(tests.id('A'), tests.id('C1'), 5, null, null, null, '  ')$$, '22023', null, 'the source stays required');
select throws_ok($$update proj.aggregate_reports set indicator_code = 'cbo.vo_count' where id = tests.id('C1')$$, '42501', null,
  'guard: the indicator never changes');
select throws_ok($$update proj.aggregate_reports set captured_on = captured_on - 1 where id = tests.id('C1')$$, '42501', null,
  'guard: the capture date never changes');
select lives_ok($$update proj.aggregate_reports set withdrawn_by = tests.uid('pd_a') where id = tests.id('C1')$$,
  'a stray withdrawn_by is ignored');
select is((tests.fc_row(tests.id('C1'))).withdrawn_by, null, 'and not stored (the guard keeps the old value)');

select tests.authenticate_as('pd_a');
select throws_ok($$select tests.fc_correct(tests.id('A'), tests.id('C1'), 120, null, null)$$, '42501', null,
  'PD A (verify, no create) cannot correct');
select throws_ok($$update proj.aggregate_reports set value = 120 where id = tests.id('C1')$$, '42501', null,
  'nor by a direct update (the guard asks for proj.aggregate.create)');
select tests.authenticate_as('apm_a');
select throws_ok($$select tests.fc_correct(tests.id('A'), tests.id('C1'), 120, null, null)$$, '42501', null, 'APM A cannot correct');
select tests.authenticate_as('crp_a');
select throws_ok($$select tests.fc_correct(tests.id('A'), tests.id('C1'), 120, null, null)$$, '42501', null, 'CRP cannot correct');
select tests.authenticate_as('da_b');
select throws_ok($$select tests.fc_correct(tests.id('A'), tests.id('C1'), 120, null, null)$$, '42501', null,
  'District Admin B cannot correct A''s figure');
select lives_ok($$update proj.aggregate_reports set value = 120 where id = tests.id('C1')$$, 'a direct update from B is filtered out by RLS');
select is((tests.fc_row(tests.id('C1'))).value, 110::numeric, 'and changes nothing');

-- ===== separation of duties: the person who corrected cannot verify ==============================
select tests.authenticate_as('dpm_a');
select is(tests.fc_correct(tests.id('A'), tests.id('C1'), 115, null, null), 'corrected', 'DPM A corrects the District Admin''s figure');
select throws_ok($$select tests.fc_verify(tests.id('A'), tests.id('C1'))$$, '42501', null, 'DPM A cannot verify a figure they corrected');
select throws_ok($$update proj.aggregate_reports set value = 116, trust_level = 'verified' where id = tests.id('C1')$$, '42501', null,
  'guard: correct and verify in one step is refused');
select tests.authenticate_as('da_a');
select throws_ok($$select tests.fc_verify(tests.id('A'), tests.id('C1'))$$, '42501', null, 'the creator cannot verify (no permission either)');
select tests.authenticate_as('pd_a');
select is(tests.fc_verify(tests.id('A'), tests.id('C1')), 'verified', 'PD A (neither creator nor corrector) verifies');
select is((tests.fc_row(tests.id('C1'))).corrected_by, tests.uid('dpm_a'), 'verifying keeps the corrector');
select tests.authenticate_as('da_a');
select throws_ok($$select tests.fc_correct(tests.id('A'), tests.id('C1'), 200, null, null)$$, '22023', null,
  'a verified figure is not corrected in place');
select tests.authenticate_as('dpm_a');
select throws_ok($$update proj.aggregate_reports set value = 200 where id = tests.id('C1')$$, '42501', null,
  'guard: not by a direct update either (record a new figure)');

-- ===== a new district entry beats an earlier verified one (same day); the verified one becomes an alternative =====
-- One transaction has one now(): age C1 by an hour (as the owner, triggers off) so 'newer' means what it does in real use.
select tests.clear_authentication();
set local session_replication_role = replica;
update proj.aggregate_reports set created_at = created_at - interval '1 hour' where id = tests.id('C1');
set local session_replication_role = origin;
select tests.authenticate_as('da_a');
select tests.remember('C2', tests.fc_create(tests.id('A'), tests.fc_count_indicator(), null, 130, null, null));
select is(tests.fc_shown(tests.id('A'), tests.fc_count_indicator()), tests.id('C2'), 'the newer reported entry is shown');
select is((select alternatives #>> '{0,report_id}' from portal.dashboard_values(tests.fc_dcode(tests.id('A')))
            where scope = 'district' and indicator_code = tests.fc_count_indicator()), tests.id('C1')::text,
  'the verified figure is kept as the alternative');
select is((select count(*) from portal.aggregate_history(tests.fc_dcode(tests.id('A')), tests.id('C2'))), 2::bigint,
  'history: both rows of the key');
select is((select array_agg(h.id) from portal.aggregate_history(tests.fc_dcode(tests.id('A')), tests.id('C2')) h),
  array[tests.id('C2'), tests.id('C1')], 'newest first');
select is((select h.corrected_by_name || '/' || h.verified_by_name from portal.aggregate_history(tests.fc_dcode(tests.id('A')), tests.id('C1')) h
            where h.id = tests.id('C1')), 'dpm_a/pd_a', 'history names the corrector and the verifier');
select is((select h.created_by_me from portal.aggregate_history(tests.fc_dcode(tests.id('A')), tests.id('C1')) h where h.id = tests.id('C2')),
  true, 'created_by_me in the history');

-- ===== withdraw with a reason ======================================================================
select throws_ok($$select tests.fc_withdraw(tests.id('A'), tests.id('C2'), ' ')$$, '22023', null, 'withdrawing needs a reason');
select throws_ok($$select tests.fc_withdraw(tests.id('A'), tests.id('C1'), 'Wrong month (test)')$$, '42501', null,
  'District Admin A (no verify) cannot withdraw a verified figure');
select is(tests.fc_withdraw(tests.id('A'), tests.id('C2'), 'Typed into the wrong indicator (test)'), 'withdrawn',
  'District Admin A withdraws their reported figure');
select is((tests.fc_row(tests.id('C2'))).record_status, 'inactive', 'record_status inactive');
select is((tests.fc_row(tests.id('C2'))).withdrawn_by, tests.uid('da_a'), 'withdrawn_by from the session');
select is(tests.fc_shown(tests.id('A'), tests.fc_count_indicator()), tests.id('C1'), 'the tile falls back to the verified figure');
select is((select count(*) from portal.aggregate_reports(tests.fc_dcode(tests.id('A')), 'district', null) where id = tests.id('C2')), 0::bigint,
  'the figures list leaves the withdrawn row out');
select is((select count(*) from portal.aggregate_reports(tests.fc_dcode(tests.id('A')), null, tests.id('C2'))), 1::bigint,
  'it stays reachable by id');
select is((select h.record_status || '/' || h.withdrawn_reason from portal.aggregate_history(tests.fc_dcode(tests.id('A')), tests.id('C1')) h
            where h.id = tests.id('C2')), 'inactive/Typed into the wrong indicator (test)', 'and in the history, with its reason');
select throws_ok($$select tests.fc_correct(tests.id('A'), tests.id('C2'), 1, null, null)$$, '22023', null, 'a withdrawn figure is not corrected');
select throws_ok($$select tests.fc_withdraw(tests.id('A'), tests.id('C2'), 'Again (test)')$$, '22023', null, 'nor withdrawn twice');
select tests.authenticate_as('dpm_a');
select throws_ok($$update proj.aggregate_reports set record_status = 'active' where id = tests.id('C2')$$, '42501', null,
  'guard: a withdrawn figure stays withdrawn');
select tests.authenticate_as('pd_a');
select is(tests.fc_withdraw(tests.id('A'), tests.id('C1'), 'Superseded by the district MIS (test)'), 'withdrawn',
  'PD A (verify) withdraws a verified figure');
select is(tests.fc_shown(tests.id('A'), tests.fc_count_indicator()), null, 'no figure left to show: the tile is empty again');
select tests.authenticate_as('apm_a');
select is((select count(*) from portal.aggregate_history(tests.fc_dcode(tests.id('A')), tests.id('C1'))), 0::bigint,
  'APM A (mandal scope) reads no district history');
select tests.authenticate_as('da_b');
select is((select count(*) from portal.aggregate_history(tests.fc_dcode(tests.id('A')), tests.id('C1'))), 0::bigint,
  'District Admin B reads no history of A');

-- ===== reference rows stay read-only; an update over a reference figure wins by date ==============
select tests.authenticate_as('da_b');
select tests.remember('REFB', tests.fc_ref(tests.id('B'), tests.fc_measure(tests.fc_prog(tests.id('B'))), tests.fc_prog(tests.id('B'))));
select ok(tests.id('REFB') is not null, 'the second pilot has a reference figure for the first pair programme');
select throws_ok($$select tests.fc_correct(tests.id('B'), tests.id('REFB'), null, 10, 5)$$, '22023', null,
  'a reference figure is not corrected');
select throws_ok($$select tests.fc_withdraw(tests.id('B'), tests.id('REFB'), 'Not ours (test)')$$, '42501', null,
  'nor withdrawn by a District Admin');
select lives_ok($$update proj.aggregate_reports set target_value = 1 where id = tests.id('REFB')$$, 'a direct update is filtered out by RLS');
select is((tests.fc_row(tests.id('REFB'))).trust_level, 'reference'::core.trust_level, 'and the reference row is unchanged');
select tests.authenticate_as('pd_b');
select throws_ok($$select tests.fc_withdraw(tests.id('B'), tests.id('REFB'), 'Not ours (test)')$$, '22023', null,
  'a verifier cannot withdraw a reference figure either');
select throws_ok($$update proj.aggregate_reports set record_status = 'inactive', withdrawn_reason = 'x (test)' where id = tests.id('REFB')$$, '42501', null,
  'guard: reference rows are read-only');

select tests.authenticate_as('da_b');
select tests.remember('UB', tests.fc_create(tests.id('B'), tests.fc_measure(tests.fc_prog(tests.id('B'))), tests.fc_prog(tests.id('B')), null, 50, 20));
select is(tests.fc_shown(tests.id('B'), tests.fc_measure(tests.fc_prog(tests.id('B'))), tests.fc_prog(tests.id('B'))), tests.id('UB'),
  'District Admin B updates a board figure: the new reported row is shown');
select ok((select alternatives @> '[{"trust_level": "reference"}]'::jsonb from portal.dashboard_values(tests.fc_dcode(tests.id('B')))
            where scope = 'district' and programme_code = tests.fc_prog(tests.id('B'))
              and indicator_code = tests.fc_measure(tests.fc_prog(tests.id('B')))),
  'with the SERP reference as an alternative (kept as history)');
select is((select a.report_id from proj.programme_achievement(tests.id('B'), null, null) a
             join proj.programmes p on p.id = a.programme_id where p.code = tests.fc_prog(tests.id('B')) and a.geo_unit_id is null),
  tests.id('UB'), 'scheme achievement uses the same order');
select is((select count(*) from portal.aggregate_history(tests.fc_dcode(tests.id('B')), tests.id('UB'))), 2::bigint,
  'history of the key: the reference row and the update');

-- A SERP capture dated today does not hide the district entry of the same day.
select tests.clear_authentication();
insert into proj.aggregate_reports (district_id, indicator_code, programme_id, target_value, achieved_value, unit, as_of, captured_on,
                                    source_note_en, trust_level, source_system, source_record_id)
select tests.id('B'), tests.fc_measure(tests.fc_prog(tests.id('B'))), p.id, 60, 30, 'count', tests.fc_today(), tests.fc_today(),
       'SERP dashboard capture (test, same day)', 'reference', 'serp_pd_dashboard', 'test:same-day'
  from proj.programmes p where p.code = tests.fc_prog(tests.id('B'));
select tests.authenticate_as('pd_b');
select is(tests.fc_shown(tests.id('B'), tests.fc_measure(tests.fc_prog(tests.id('B'))), tests.fc_prog(tests.id('B'))), tests.id('UB'),
  'same as-of date: the district entry is shown before the SERP capture');

-- An older as-of date does not jump ahead of a newer figure.
select tests.authenticate_as('da_b');
select tests.remember('OLD', tests.fc_create(tests.id('B'), tests.fc_measure(tests.fc_prog(tests.id('B'))), tests.fc_prog(tests.id('B')), null, 1, 1,
                                              tests.fc_today() - 400));
select is(tests.fc_shown(tests.id('B'), tests.fc_measure(tests.fc_prog(tests.id('B'))), tests.fc_prog(tests.id('B'))), tests.id('UB'),
  'a back-dated entry stays behind the latest as-of date');

-- ===== audit ======================================================================================
select tests.clear_authentication();
select ok(exists (select 1 from audit.events where entity_type = 'proj.aggregate_reports' and entity_id = tests.id('C1')::text
                                               and action = 'update' and (after ->> 'value')::numeric = 115),
  'the correction is in the audit log (every version is kept)');
select ok(exists (select 1 from audit.events where entity_type = 'proj.aggregate_reports' and entity_id = tests.id('C2')::text
                                               and action = 'update' and after ->> 'record_status' = 'inactive'),
  'the withdrawal is in the audit log');

select * from finish();
rollback;
