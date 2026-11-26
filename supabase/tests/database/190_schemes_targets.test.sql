-- Scheme catalogue, district programmes and targets slice 1 (DATABASE_DESIGN §14.1.3): catalogue columns and their seed,
-- proj.programme_districts (enabling is delegated: programme.enable), proj.targets (delegated target.set; trust ladder
-- reported -> verified by another person; place / period / unit fixed after insert), achievement computed (never typed)
-- from aggregate figures and the unit-count hook, the state master written only by the Super Admin (or a delegated
-- State Admin), and the portal.scheme_* / portal.target_* functions. RLS matrix role x own/other district x mandal x
-- action. No district, mandal, programme or role literal in assertions: pilots and users come from tests.setup_cast,
-- programmes from the registry by order.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.sch_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;

-- n-th programme (registry order) whose measure indicator has the given unit.
create or replace function tests.sch_prog(p_n integer, p_unit text default 'count')
returns text language sql stable security definer set search_path = ''
as $$
  select p.code from proj.programmes p join config.indicators i on i.code = p.measure_indicator_code
   where i.unit = p_unit and p.deleted_at is null
   order by p.category_code, p.sort_order, p.code offset p_n - 1 limit 1
$$;
create or replace function tests.sch_measure(p_code text)
returns text language sql stable security definer set search_path = ''
as $$ select p.measure_indicator_code from proj.programmes p where p.code = p_code $$;
create or replace function tests.sch_target(p_id uuid)
returns proj.targets language sql stable security definer set search_path = ''
as $$ select t from proj.targets t where t.id = p_id $$;
create or replace function tests.sch_pd_rv(p_district uuid, p_code text)
returns integer language sql stable security definer set search_path = ''
as $$ select pd.row_version from proj.programme_districts pd join proj.programmes p on p.id = pd.programme_id
       where pd.district_id = p_district and p.code = p_code $$;
create or replace function tests.sch_prog_rv(p_code text)
returns integer language sql stable security definer set search_path = ''
as $$ select p.row_version from proj.programmes p where p.code = p_code $$;
create or replace function tests.sch_fy()
returns text language sql stable security definer set search_path = ''
as $$ select proj.financial_year_of((now() at time zone 'Asia/Kolkata')::date) $$;
-- Programmes of a district with a reference figure of their measure indicator (owner view, for comparisons).
create or replace function tests.sch_ref_programmes(p_district uuid)
returns bigint language sql stable security definer set search_path = ''
as $$ select count(distinct r.programme_id) from proj.aggregate_reports r join proj.programmes p on p.id = r.programme_id
       where r.district_id = p_district and r.indicator_code = p.measure_indicator_code and r.trust_level = 'reference' $$;

-- Security invoker wrappers: they run as the role under test.
create or replace function tests.sch_enable(p_district uuid, p_code text, p_status text default 'enabled')
returns text language sql volatile set search_path = ''
as $$ select portal.scheme_set_district(tests.sch_dcode(p_district), p_code, p_status, null, null, 'test', tests.sch_pd_rv(p_district, p_code)) $$;
create or replace function tests.sch_set(p_district uuid, p_code text, p_geo uuid, p_value numeric, p_quarter integer default null,
                                         p_fy text default null)
returns uuid language sql volatile set search_path = ''
as $$ select portal.target_save(tests.sch_dcode(p_district), p_code, p_geo, coalesce(p_fy, tests.sch_fy()), p_quarter, p_value,
                                'Action plan letter (test)', null, null, null) $$;
create or replace function tests.sch_change(p_district uuid, p_id uuid, p_value numeric)
returns uuid language sql volatile set search_path = ''
as $$ select portal.target_save(tests.sch_dcode(p_district), null, null, null, null, p_value, 'Revised letter (test)', null, p_id,
                                (tests.sch_target(p_id)).row_version) $$;
create or replace function tests.sch_verify(p_district uuid, p_id uuid)
returns text language sql volatile set search_path = ''
as $$ select portal.target_verify(tests.sch_dcode(p_district), p_id, (tests.sch_target(p_id)).row_version) $$;
create or replace function tests.sch_targets_seen(p_district uuid)
returns bigint language sql stable set search_path = ''
as $$ select count(*) from proj.targets t where t.district_id = p_district $$;
create or replace function tests.sch_can(p_district uuid, p_key text)
returns boolean language sql stable set search_path = ''
as $$ select (portal.scheme_overview(tests.sch_dcode(p_district)) -> 'can' ->> p_key)::boolean $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== structure ================================================================================
select has_table('proj', 'programme_districts', 'proj.programme_districts exists');
select has_table('proj', 'targets', 'proj.targets exists');
select columns_are('proj', 'targets', array['id', 'district_id', 'geo_unit_id', 'geo_path', 'programme_id', 'financial_year', 'quarter',
  'target_value', 'unit', 'source_note_en', 'source_note_te', 'verified_by', 'verified_at', 'record_status', 'trust_level', 'data_class',
  'source_system', 'source_record_id', 'import_batch_id', 'created_at', 'created_by', 'updated_at', 'updated_by', 'row_version', 'deleted_at'],
  'proj.targets has the standard columns (DATABASE_DESIGN §2) and no achievement column');
select has_column('proj', 'programmes', 'stages', 'programmes.stages added');
select has_column('proj', 'programmes', 'measure_indicator_code', 'programmes.measure_indicator_code added');
select has_column('proj', 'programmes', 'eligibility_summary_te', 'programmes.eligibility_summary_te added');
select policies_are('proj', 'programme_districts', array['programme_districts_select', 'programme_districts_insert', 'programme_districts_update']);
select policies_are('proj', 'targets', array['targets_select', 'targets_insert', 'targets_update']);
select ok((select bool_and(c.relrowsecurity) from pg_class c where c.oid in ('proj.programme_districts'::regclass, 'proj.targets'::regclass)),
  'RLS is enabled on both new tables');
select ok(exists (select 1 from pg_trigger t join pg_proc p on p.oid = t.tgfoid where t.tgrelid = 'proj.targets'::regclass and p.proname = 'tg_set_geo_path'),
  'targets has the geo_path trigger');
select ok(exists (select 1 from pg_trigger t join pg_proc p on p.oid = t.tgfoid where t.tgrelid = 'proj.targets'::regclass and p.proname = 'tg_trust_verify_guard'),
  'targets uses the shared trust guard');
select is(
  (select count(*) from pg_class c where c.oid in ('proj.programme_districts'::regclass, 'proj.targets'::regclass)
      and not exists (select 1 from pg_trigger t join pg_proc p on p.oid = t.tgfoid where t.tgrelid = c.oid and p.proname = 'tg_row_change')),
  0::bigint, 'both new tables have the audit trigger');
select ok(exists (select 1 from pg_trigger t join pg_proc p on p.oid = t.tgfoid where t.tgrelid = 'proj.programmes'::regclass and p.proname = 'tg_programme_guard'),
  'programmes has the catalogue guard');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'portal' and (p.proname like 'scheme\_%' or p.proname like 'target\_%')),
  8::bigint, 'eight portal.scheme_* / target_* functions');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where ((n.nspname = 'portal' and (p.proname like 'scheme\_%' or p.proname like 'target\_%'))
           or (n.nspname = 'proj' and p.proname in ('programme_achievement', 'programme_unit_counts')))
      and p.prosecdef),
  0::bigint, 'the portal functions, the achievement function and the unit-count hook are SECURITY INVOKER');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'portal' and (p.proname like 'scheme\_%' or p.proname like 'target\_%')
      and (has_function_privilege('anon', p.oid, 'execute') or not has_function_privilege('authenticated', p.oid, 'execute'))),
  0::bigint, 'anon cannot call them; signed-in users can (RLS decides)');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where ((n.nspname = 'portal' and (p.proname like 'scheme\_%' or p.proname like 'target\_%')) or n.nspname = 'proj')
      and not coalesce(p.proconfig, '{}') @> array['search_path=""']),
  0::bigint, 'every new function pins search_path');

-- ===== helpers ==================================================================================
select ok(proj.valid_financial_year('2026-27') and proj.valid_financial_year('2099-00'), 'valid financial years');
select ok(not proj.valid_financial_year('2026-28') and not proj.valid_financial_year('2026') and not proj.valid_financial_year(null),
  'invalid financial years are refused');
select is(proj.financial_year_of(date '2026-11-28'), '2026-27', 'November is in the year that started in April');
select is(proj.financial_year_of(date '2027-03-31'), '2026-27', 'March closes the year');
select is(proj.financial_year_of(date '2027-04-01'), '2027-28', 'April opens the next year');
select is(proj.period_bounds('2026-27', null), daterange('2026-04-01', '2027-04-01', '[)'), 'year bounds');
select is(proj.period_bounds('2026-27', 3), daterange('2026-10-01', '2027-01-01', '[)'), 'Q3 = October to December');
select is(proj.period_bounds('2026-27', 4), daterange('2027-01-01', '2027-04-01', '[)'), 'Q4 = January to March');
select is(proj.period_bounds('2026-27', 5), null::daterange, 'no fifth quarter');
select ok(not proj.valid_stages('[{"code":"a","name_en":"A"},{"code":"a","name_en":"B"}]'::jsonb), 'stage codes are unique');
select ok(not proj.valid_stages('[{"code":"a","name_en":"A","colour":"red"}]'::jsonb), 'stages carry only known keys');
select ok(proj.valid_stages('[]'::jsonb), 'no stages is valid (not set)');

-- ===== seeded catalogue (SCHEME_CATALOGUE only; nothing invented) ==============================
select is((select count(*) from proj.programmes where measure_indicator_code is null), 0::bigint,
  'every seeded programme has its measure indicator (from schemes.json)');
select is((select count(*) from proj.programmes p join config.indicators i on i.code = p.measure_indicator_code where i.dimension <> 'programme'), 0::bigint,
  'every measure is broken down by programme');
select is((select count(*) from proj.programmes where jsonb_array_length(stages) = 0), 0::bigint, 'every seeded programme has its stage pipeline');
select is((select count(*) from proj.programmes where category_code like 'strategic\_target.%' and jsonb_array_length(stages) = 2), 51::bigint,
  '51 strategic targets have the TA pipeline (2 stages)');
select is((select count(*) from proj.programmes where category_code = 'credit.fund_source' and jsonb_array_length(stages) = 3), 13::bigint,
  '13 fund lines have the CR pipeline (3 stages)');
select is((select count(*) from proj.programmes where sector_code is not null or beneficiary_type is not null or funding_source_en is not null
            or eligibility_summary_en is not null or eligibility_summary_te is not null or facts_source_en is not null), 0::bigint,
  'no sector, beneficiary type, funding source or eligibility is seeded (not in SCHEME_CATALOGUE)');
select is((select count(*) from proj.programme_districts), 0::bigint, 'no district runs a scheme until someone enables it');
select is((select count(*) from proj.targets), 0::bigint, 'no target is pre-filled');
select is((select count(*) from core.delegation_policies d where d.capability = 'programme.enable' and d.district_id is null and d.effect = 'allow'), 2::bigint,
  'programme.enable delegated to two roles (State Admin, District Admin)');
select is((select count(*) from core.delegation_policies d where d.capability = 'target.set' and d.district_id is null and d.effect = 'allow'), 4::bigint,
  'target.set delegated to four roles');
select is((select count(*) from core.delegation_policies d where d.capability = 'programme.catalogue.manage'), 0::bigint,
  'the catalogue is not delegated by default (Super Admin only)');

-- ===== enabling a scheme (delegated programme.enable) ===========================================
select tests.authenticate_as('da_a');
select is(tests.sch_enable(tests.id('A'), tests.sch_prog(1)), 'enabled', 'DA A enables a scheme for A (permission + delegation)');
select is(tests.sch_enable(tests.id('A'), tests.sch_prog(2)), 'enabled', 'DA A enables a second scheme');
select is(tests.sch_enable(tests.id('A'), tests.sch_prog(1, 'inr_crore')), 'enabled', 'DA A enables a fund line');
select throws_ok($$select tests.sch_enable(tests.id('B'), tests.sch_prog(1))$$, '42501', null, 'DA A cannot enable in B');
select throws_ok($$select portal.scheme_set_district(tests.sch_dcode(tests.id('A')), tests.sch_prog(1), 'enabled', null, null, null, null)$$,
  '40001', null, 'a stale (missing) row version is refused once the row exists');
select is(tests.sch_can(tests.id('A'), 'enable'), true, 'overview: DA A may enable');
select is(tests.sch_can(tests.id('A'), 'targets_verify'), false, 'overview: DA A does not verify targets');
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.sch_enable(tests.id('A'), tests.sch_prog(3))$$, '42501', null, 'PD A cannot enable (matrix R A; OPEN_DECISIONS #122)');
select is(tests.sch_can(tests.id('A'), 'enable'), false, 'overview: PD A may not enable');
select tests.authenticate_as('dpm_a');
select throws_ok($$select tests.sch_enable(tests.id('A'), tests.sch_prog(3))$$, '42501', null, 'DPM A cannot enable');
with u as (update proj.programme_districts set status = 'disabled' returning 1)
select is(count(*)::int, 0, 'DPM A cannot change district scheme rows directly') from u;
select tests.authenticate_as('state');
select is(tests.sch_enable(tests.id('B'), tests.sch_prog(1)), 'enabled', 'State Admin enables a scheme for B');
select tests.authenticate_as('apm_a');
select is((select count(*) from proj.programme_districts where district_id = tests.id('A')), 3::bigint, 'APM A (mandal scope) sees which schemes A runs');
select is((select count(*) from proj.programme_districts where district_id = tests.id('B')), 0::bigint, 'APM A does not see B');
select tests.authenticate_as('crp_a');
select is((select count(*) from proj.programme_districts), 3::bigint, 'CRP A (village scope) sees A''s schemes');
select tests.authenticate_as('partner_a');
select is((select count(*) from proj.programme_districts), 0::bigint, 'partner: nothing');
select tests.authenticate_as('da_b');
select is((select count(*) from proj.programme_districts), 1::bigint, 'DA B sees only B''s scheme');
select is((select count(*) from portal.scheme_catalogue(tests.sch_dcode(tests.id('B')), null) where district_status = 'enabled'), 1::bigint,
  'scheme_catalogue shows B''s one enabled scheme');
select is((select count(*) from portal.scheme_catalogue(tests.sch_dcode(tests.id('B')), null)), (select count(*) from proj.programmes)::bigint,
  'scheme_catalogue lists the whole catalogue');

-- A district exception (deny) wins over the all-district allow.
select tests.clear_authentication();
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('programme.enable', tests.role_id('district_admin'), tests.id('A'), 'deny', 'test: state runs A''s schemes');
select tests.authenticate_as('da_a');
select throws_ok($$select tests.sch_enable(tests.id('A'), tests.sch_prog(1), 'disabled')$$, '42501', null, 'DA A: a deny for A overrides the allow');
select tests.authenticate_as('da_b');
select is(tests.sch_enable(tests.id('B'), tests.sch_prog(1), 'disabled'), 'disabled', 'DA B: the deny for A does not apply in B');
select is(tests.sch_enable(tests.id('B'), tests.sch_prog(1), 'enabled'), 'enabled', 'DA B re-enables');

-- ===== setting targets (delegated target.set) ==================================================
select tests.authenticate_as('dpm_a');
select is(tests.sch_can(tests.id('A'), 'targets_set'), true, 'overview: DPM A may set targets');
select lives_ok($$select tests.remember('t_district', tests.sch_set(tests.id('A'), tests.sch_prog(1), null, 120))$$, 'DPM A sets a district target');
select lives_ok($$select tests.remember('t_m1', tests.sch_set(tests.id('A'), tests.sch_prog(1), tests.id('M1'), 40))$$, 'DPM A sets a target for mandal M1');
select lives_ok($$select tests.remember('t_m2', tests.sch_set(tests.id('A'), tests.sch_prog(1), tests.id('M2'), 30))$$, 'DPM A sets a target for mandal M2');
select lives_ok($$select tests.remember('t_q3', tests.sch_set(tests.id('A'), tests.sch_prog(1), null, 35, 3))$$, 'DPM A sets a quarter target');
select is((tests.sch_target(tests.id('t_district'))).trust_level::text, 'reported', 'a new target starts reported');
select is((tests.sch_target(tests.id('t_district'))).unit, 'count', 'unit copied from the measure indicator');
select is((tests.sch_target(tests.id('t_m1'))).geo_path, tests.path(tests.id('M1')), 'geo_path set from the mandal');
select is((tests.sch_target(tests.id('t_district'))).created_by, tests.uid('dpm_a'), 'created_by from the session');
select throws_ok($$select tests.sch_set(tests.id('A'), tests.sch_prog(1), null, 99)$$, '23505', null, 'one live target per place and period');
select throws_ok($$select tests.sch_set(tests.id('A'), tests.sch_prog(3), null, 10)$$, '22023', null, 'a scheme not enabled for A cannot get a target');
select throws_ok($$select tests.sch_set(tests.id('A'), tests.sch_prog(2), null, 1.5)$$, '22023', null, 'a count target is whole');
select throws_ok($$select tests.sch_set(tests.id('A'), tests.sch_prog(2), null, -1)$$, '22023', null, 'a target is zero or more');
select throws_ok($$select tests.sch_set(tests.id('A'), tests.sch_prog(2), tests.id('MB1'), 5)$$, '22023', null, 'a mandal of another district is refused');
select throws_ok($$select tests.sch_set(tests.id('A'), tests.sch_prog(2), tests.id('V1'), 5)$$, '22023', null, 'a village is not a target place');
select throws_ok($$select tests.sch_set(tests.id('A'), tests.sch_prog(2), null, 5, null, '2026-28')$$, '22023', null, 'an invalid financial year is refused');
select throws_ok($$select portal.target_save(tests.sch_dcode(tests.id('A')), tests.sch_prog(2), null, tests.sch_fy(), null, 5, ' ', null, null, null)$$,
  '22023', null, 'a target needs its source');
select lives_ok($$select tests.remember('t_crore', tests.sch_set(tests.id('A'), tests.sch_prog(1, 'inr_crore'), null, 12.5))$$, 'an amount target may have decimals');
select is((tests.sch_target(tests.id('t_crore'))).unit, 'inr_crore', 'fund line target in crore');
select throws_ok($$select tests.sch_set(tests.id('B'), tests.sch_prog(1), null, 5)$$, '42501', null, 'DPM A cannot set targets in B');
select throws_ok($$insert into proj.targets (district_id, programme_id, financial_year, target_value, unit, source_note_en, trust_level)
                   select tests.id('A'), p.id, tests.sch_fy(), 5, 'count', 'x', 'verified' from proj.programmes p where p.code = tests.sch_prog(2)$$,
  '42501', null, 'a direct insert cannot start as verified (trust guard)');

select tests.authenticate_as('apm_a');
select throws_ok($$select tests.sch_set(tests.id('A'), tests.sch_prog(2), tests.id('M1'), 5)$$, '42501', null, 'APM A (no proj.target.set) cannot set a target');
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.sch_set(tests.id('A'), tests.sch_prog(2), null, 5)$$, '42501', null, 'PD A (verify only) cannot set a target');
select tests.authenticate_as('da_a');
select lives_ok($$select tests.remember('t_da', tests.sch_set(tests.id('A'), tests.sch_prog(2), null, 7))$$, 'DA A sets a target (delegated)');
select tests.authenticate_as('state');
select lives_ok($$select tests.sch_set(tests.id('B'), tests.sch_prog(1), null, 50)$$, 'State Admin sets a target for B');

-- ===== reading targets: district rows and one's own mandal ======================================
select tests.authenticate_as('apm_a');
select is(tests.sch_targets_seen(tests.id('A')), 5::bigint, 'APM A (M1) reads district-level targets and M1, not M2');
select ok(not exists (select 1 from proj.targets where id = tests.id('t_m2')), 'APM A cannot read M2''s target');
select tests.authenticate_as('crp_a');
select is(tests.sch_targets_seen(tests.id('A')), 5::bigint, 'CRP A (village in M1) reads the same');
select tests.authenticate_as('pd_a');
select is(tests.sch_targets_seen(tests.id('A')), 6::bigint, 'PD A reads every target of A');
select is(tests.sch_targets_seen(tests.id('B')), 0::bigint, 'PD A reads none of B');
select is((select count(*) from portal.scheme_targets(tests.sch_dcode(tests.id('A')), tests.sch_prog(1), tests.sch_fy(), null)), 4::bigint,
  'scheme_targets: four targets of the first scheme this year');
select tests.authenticate_as('ce_a');
select is(tests.sch_targets_seen(tests.id('A')), 0::bigint, 'website editor: no targets');
select tests.authenticate_as('partner_a');
select is(tests.sch_targets_seen(tests.id('A')), 0::bigint, 'partner: no targets');
select tests.authenticate_as('ended_a');
select is(tests.sch_targets_seen(tests.id('A')), 0::bigint, 'ended assignment: no targets');
select tests.authenticate_anon();
select throws_ok($$select count(*) from proj.targets$$, '42501', null, 'anon cannot read targets');
select throws_ok($$select portal.scheme_overview('x')$$, '42501', null, 'anon cannot call the scheme functions');

-- ===== verifying: a different person ============================================================
select tests.authenticate_as('dpm_a');
select throws_ok($$select tests.sch_verify(tests.id('A'), tests.id('t_district'))$$, '42501', null, 'DPM A cannot verify a target they set');
select ok((select last_changed_by_me from portal.scheme_targets(tests.sch_dcode(tests.id('A')), null, null, tests.id('t_district'))),
  'scheme_targets tells the setter it is theirs');
select tests.authenticate_as('da_a');
select throws_ok($$select tests.sch_verify(tests.id('A'), tests.id('t_district'))$$, '42501', null, 'DA A (no verify) cannot verify');
select tests.authenticate_as('pd_a');
select throws_ok($$update proj.targets set target_value = 1 where id = tests.id('t_district')$$, '42501', null,
  'PD A (verifier) cannot change a value');
select throws_ok($$select portal.target_verify(tests.sch_dcode(tests.id('A')), tests.id('t_district'), 999)$$, '40001', null, 'a stale row version is refused');
select is(tests.sch_verify(tests.id('A'), tests.id('t_district')), 'verified', 'PD A verifies the DPM''s target');
select is((tests.sch_target(tests.id('t_district'))).verified_by, tests.uid('pd_a'), 'verified_by from the session');
select ok((tests.sch_target(tests.id('t_district'))).verified_at is not null, 'verified_at stamped');
select throws_ok($$select tests.sch_verify(tests.id('A'), tests.id('t_district'))$$, '22023', null, 'only a reported target can be verified');
select tests.authenticate_as('dpm_a');
select is(tests.sch_change(tests.id('A'), tests.id('t_district'), 125), tests.id('t_district'), 'DPM A changes the verified target');
select is((tests.sch_target(tests.id('t_district'))).trust_level::text, 'reported', 'the change puts it back to reported');
select ok((tests.sch_target(tests.id('t_district'))).verified_by is null, 'and clears the verification');
select is((tests.sch_target(tests.id('t_district'))).target_value, 125::numeric, 'new value kept');
select throws_ok($$update proj.targets set financial_year = '2030-31' where id = tests.id('t_district')$$, '42501', null,
  'the period of a target cannot change');
select throws_ok($$update proj.targets set geo_unit_id = tests.id('M2') where id = tests.id('t_district')$$, '42501', null,
  'the place of a target cannot change');
select tests.authenticate_as('da_a');
select throws_ok($$select tests.sch_verify(tests.id('A'), tests.id('t_m1'))$$, '42501', null, 'DA A still cannot verify');
select tests.authenticate_as('pd_a');
select is(tests.sch_verify(tests.id('A'), tests.id('t_district')), 'verified', 'PD A verifies the changed target');
select is(tests.sch_verify(tests.id('A'), tests.id('t_da')), 'verified', 'PD A verifies the DA''s target');
select tests.authenticate_as('dpm_a');
select throws_ok($$select tests.sch_verify(tests.id('A'), tests.id('t_crore'))$$, '42501', null, 'DPM A cannot verify its own fund-line target either');

-- A district deny of target.set stops the DPM in A only.
select tests.clear_authentication();
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('target.set', tests.role_id('dpm'), tests.id('A'), 'deny', 'test: the state sets A''s targets');
select tests.authenticate_as('dpm_a');
select is(tests.sch_can(tests.id('A'), 'targets_set'), false, 'overview: DPM A no longer sets targets');
select throws_ok($$select tests.sch_change(tests.id('A'), tests.id('t_m1'), 41)$$, '42501', null, 'DPM A cannot change a target under the deny');
select throws_ok($$update proj.targets set target_value = 41 where id = tests.id('t_m1')$$, '42501', null,
  'nor directly (the DPM still verifies, but values need the delegation)');
select tests.authenticate_as('state');
select is(tests.sch_change(tests.id('A'), tests.id('t_m1'), 41), tests.id('t_m1'), 'the State Admin still sets A''s targets');

-- ===== achievement: computed, never typed ======================================================
select tests.authenticate_as('dpm_a');
select is((select count(*) from portal.scheme_achievement(tests.sch_dcode(tests.id('A')), null, tests.sch_fy(), null)), 0::bigint,
  'A has no figures yet: no achievement (nothing borrowed)');
select lives_ok($$select tests.remember('fig', portal.aggregate_create(tests.sch_dcode(tests.id('A')), tests.sch_measure(tests.sch_prog(1)),
                    tests.sch_prog(1), null, null, 200, 87, (now() at time zone 'Asia/Kolkata')::date, 'Test period', 'DRDA MIS (test)', null))$$,
  'DPM A records a reported figure of the scheme''s measure');
select is((select achieved_value from portal.scheme_achievement(tests.sch_dcode(tests.id('A')), tests.sch_prog(1), tests.sch_fy(), null)),
  87::numeric, 'achievement = achieved value of the figure');
select is((select method || ':' || trust_level from portal.scheme_achievement(tests.sch_dcode(tests.id('A')), tests.sch_prog(1), tests.sch_fy(), null)),
  'aggregate:reported', 'method aggregate, trust reported');
select is((select report_id from portal.scheme_achievement(tests.sch_dcode(tests.id('A')), tests.sch_prog(1), tests.sch_fy(), null)),
  tests.id('fig'), 'drill-through to the source figure');
select is((select count(*) from portal.scheme_achievement(tests.sch_dcode(tests.id('A')), tests.sch_prog(1), '2020-21', null)), 0::bigint,
  'a figure outside the period does not count');
select is((select count(*) from portal.scheme_achievement(tests.sch_dcode(tests.id('A')), tests.sch_prog(1), 'bad', null)), 0::bigint,
  'an invalid period returns nothing');
select tests.authenticate_as('apm_a');
select is((select count(*) from portal.scheme_achievement(tests.sch_dcode(tests.id('A')), null, null, null)), 0::bigint,
  'APM A (no district-wide figure read) gets no district achievement');
select tests.authenticate_as('pd_b');
select is((select count(*) from portal.scheme_achievement(tests.sch_dcode(tests.id('B')), null, null, null)), tests.sch_ref_programmes(tests.id('B')),
  'PD B: achievement for every programme with a SERP reference figure of its measure');
select is((select count(*) from portal.scheme_achievement(tests.sch_dcode(tests.id('B')), null, null, null) where trust_level <> 'reference'), 0::bigint,
  'and it is marked reference');
select is((select count(*) from proj.programme_unit_counts(tests.id('A'), null, null)), 0::bigint, 'the unit-count hook returns nothing before the spine merge');

-- A programme counted from units ignores aggregates (until the hook returns units).
select tests.clear_authentication();
update proj.programme_districts pd set achievement_source = 'units'
  from proj.programmes p where p.id = pd.programme_id and p.code = tests.sch_prog(1) and pd.district_id = tests.id('A');
select tests.authenticate_as('dpm_a');
select is((select count(*) from portal.scheme_achievement(tests.sch_dcode(tests.id('A')), tests.sch_prog(1), null, null)), 0::bigint,
  'achievement_source units: figures are not used, units only');

-- ===== the state master =========================================================================
select tests.authenticate_as('state');
select is(tests.sch_can(tests.id('A'), 'manage_catalogue'), false, 'overview: the State Admin does not manage the catalogue until delegated');
select throws_ok($$select portal.scheme_catalogue_save(tests.sch_prog(2), tests.sch_prog_rv(tests.sch_prog(2)), null, 'Renamed', null, null, null, null,
                     null, null, null, null, null, tests.sch_measure(tests.sch_prog(2)))$$, '42501', null, 'State Admin cannot edit the catalogue (not delegated)');
with u as (update proj.programmes set name_en = 'x' returning 1)
select is(count(*)::int, 0, 'State Admin cannot write programmes directly') from u;
select tests.authenticate_as('da_a');
with u as (update proj.programmes set name_en = 'x' returning 1)
select is(count(*)::int, 0, 'DA A cannot write programmes') from u;
select tests.authenticate_as('super');
select is(tests.sch_can(tests.id('A'), 'manage_catalogue'), true, 'overview: the Super Admin manages the catalogue');
select is(portal.scheme_catalogue_save(tests.sch_prog(2), tests.sch_prog_rv(tests.sch_prog(2)), null, 'Test name', null, null, true, 'livestock',
            'household', 'State (test)', 'Test eligibility', null, 'Test letter', tests.sch_measure(tests.sch_prog(2))), tests.sch_prog(2),
  'Super Admin changes a programme''s catalogue facts');
select is((select sector_code || '/' || beneficiary_type from proj.programmes where code = tests.sch_prog(2)), 'livestock/household', 'facts stored');
select throws_ok($$select portal.scheme_catalogue_save(tests.sch_prog(2), tests.sch_prog_rv(tests.sch_prog(2)), null, 'Test name', null, null, true, 'livestock',
                     null, null, null, null, null, tests.sch_measure(tests.sch_prog(2)))$$, '22023', null, 'a fact needs its source note');
select throws_ok($$select portal.scheme_catalogue_save(tests.sch_prog(2), 1, null, 'Test name', null, null, true, null,
                     null, null, null, null, null, null)$$, '40001', null, 'a stale row version is refused');
select throws_ok($$select portal.scheme_catalogue_save(tests.sch_prog(2), tests.sch_prog_rv(tests.sch_prog(2)), null, 'Test name', null, null, true, null,
                     null, null, null, null, null, 'cbo.shg_count')$$, '22023', null, 'the measure must be broken down by programme');
select throws_ok($$update proj.programmes set code = 'test.renamed' where code = tests.sch_prog(2)$$, '42501', null, 'a programme code is permanent');
select is(portal.scheme_catalogue_save('test.new_scheme', null, 'strategic_target.farm', 'Test new scheme', null, null, false, null, null, null, null,
            null, null, null), 'test.new_scheme', 'Super Admin adds a scheme (data, not code)');
select throws_ok($$select portal.scheme_catalogue_save('test.new_scheme', null, 'strategic_target.farm', 'Dup', null, null, false, null, null, null, null,
                     null, null, null)$$, '23505', null, 'codes are unique');
select tests.authenticate_as('da_a');
select throws_ok($$select tests.sch_enable(tests.id('A'), 'test.new_scheme')$$, '42501', null, 'still denied for DA A in A (district deny)');
select tests.authenticate_as('state');
select is(tests.sch_enable(tests.id('A'), 'test.new_scheme'), 'enabled', 'the State Admin enables the new scheme for A');
select tests.authenticate_as('state');
select throws_ok($$select tests.sch_set(tests.id('A'), 'test.new_scheme', null, 5)$$, '22023', null, 'a scheme without a measure cannot get a target');

-- Delegating the catalogue to the State Admin.
select tests.clear_authentication();
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('programme.catalogue.manage', tests.role_id('state_admin'), null, 'allow', 'test: delegated by the Super Admin');
select tests.authenticate_as('state');
select is(tests.sch_can(tests.id('A'), 'manage_catalogue'), true, 'overview: delegated State Admin manages the catalogue');
select is(portal.scheme_catalogue_save('test.new_scheme', tests.sch_prog_rv('test.new_scheme'), null, 'Test new scheme', null, null, false, null, null,
            null, null, null, null, tests.sch_measure(tests.sch_prog(1))), 'test.new_scheme', 'the delegated State Admin sets its measure');
select lives_ok($$select tests.sch_set(tests.id('A'), 'test.new_scheme', null, 5)$$, 'now it can get a target');
select tests.authenticate_as('da_a');
select throws_ok($$select portal.scheme_catalogue_save('test.other', null, 'strategic_target.farm', 'x', null, null, false, null, null, null, null,
                     null, null, null)$$, '42501', null, 'District Admin never writes the state master');

select * from finish();
rollback;
