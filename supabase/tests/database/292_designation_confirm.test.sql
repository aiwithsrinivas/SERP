-- Designation → role template confirmation (OPEN_DECISIONS #209; DATABASE_DESIGN §7.3; migration 20261130500100):
-- the Super Admin confirms or changes a suggestion and the row records who and when; a State Admin may only once the
-- Super Admin delegates designation.confirm; others never; only state templates without platform.* permissions may be
-- suggested; a delegated confirmer changes nothing but the suggestion.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.dg_version(p_code text)
returns integer language sql stable security definer set search_path = ''
as $$ select g.row_version from config.designations g where g.code = p_code $$;
grant execute on all functions in schema tests to authenticated, anon;

-- Two designations picked from configuration (organogram order), no literal codes.
create temporary table dg on commit drop as
  select g.code, row_number() over (order by g.sort_order, g.code) as n from config.designations g where g.deleted_at is null;
grant select on dg to authenticated;
create or replace function tests.dg(p_n integer)
returns text language sql stable set search_path = ''
as $$ select code from pg_temp.dg where n = p_n $$;
grant execute on function tests.dg(integer) to authenticated;

select has_function('portal', 'designation_confirm', array['text', 'text', 'integer'], 'portal.designation_confirm exists');
select is((select prosecdef from pg_proc where oid = 'portal.designation_confirm(text, text, integer)'::regprocedure), false,
          'portal.designation_confirm is security invoker');
select is((select count(*) from config.designations where suggestion_status = 'confirmed'), 0::bigint, 'nothing is confirmed by the migration');

-- ===== who may confirm ===========================================================================
select tests.authenticate_as('pd_a');
select ok((select count(*) from portal.designations_list()) >= 31, 'PD A (member): lists the designations');
select is((select bool_or(can_confirm) from portal.designations_list()), false, 'PD A: may not confirm');
select throws_ok(format($$select portal.designation_confirm(%L, 'dpm', %s)$$, tests.dg(2), tests.dg_version(tests.dg(2))),
                 '42501', null, 'PD A: refused');
select tests.clear_authentication();

select tests.authenticate_as('da_a');
select throws_ok(format($$select portal.designation_confirm(%L, 'dpm', %s)$$, tests.dg(2), tests.dg_version(tests.dg(2))),
                 '42501', null, 'DA A: refused');
select tests.clear_authentication();

select tests.authenticate_as('state');
select is((select bool_or(can_confirm) from portal.designations_list()), false, 'State Admin: not until delegated');
select throws_ok(format($$select portal.designation_confirm(%L, 'dpm', %s)$$, tests.dg(2), tests.dg_version(tests.dg(2))),
                 '42501', null, 'State Admin: refused without designation.confirm');
select tests.clear_authentication();

-- ===== the Super Admin ===========================================================================
select tests.authenticate_as('super');
select is((select bool_and(can_confirm) from portal.designations_list()), true, 'Super Admin: may confirm');
select ok((select count(*) from portal.designation_role_options()) >= 10, 'role options: the state templates');
select is((select count(*) from portal.designation_role_options() where key = 'platform_super_admin'), 0::bigint,
          'role options: never a template with platform.* permissions');
select throws_ok(format($$select portal.designation_confirm(%L, 'platform_super_admin', %s)$$, tests.dg(1), tests.dg_version(tests.dg(1))),
                 '22023', null, 'Super Admin: the Super Admin template cannot be suggested');
select throws_ok(format($$select portal.designation_confirm(%L, 'no_such_role', %s)$$, tests.dg(1), tests.dg_version(tests.dg(1))),
                 '22023', null, 'unknown role template');
select throws_ok($$select portal.designation_confirm('no_such_designation', null, 1)$$, 'P0002', null, 'unknown designation');
select throws_ok(format($$select portal.designation_confirm(%L, null, %s)$$, tests.dg(1), tests.dg_version(tests.dg(1)) + 5),
                 '40001', null, 'stale version');
select is(portal.designation_confirm(tests.dg(1), (select suggested_role_key from config.designations where code = tests.dg(1)),
          tests.dg_version(tests.dg(1))), tests.dg_version(tests.dg(1)) + 1, 'Super Admin: confirms the suggestion as it is');
select is((select suggestion_status from config.designations where code = tests.dg(1)), 'confirmed', 'status: confirmed');
select is((select suggestion_confirmed_by from config.designations where code = tests.dg(1)), tests.uid('super'), 'who confirmed');
select ok((select suggestion_confirmed_at is not null from config.designations where code = tests.dg(1)), 'when');
select is(portal.designation_confirm(tests.dg(3), '', tests.dg_version(tests.dg(3))), tests.dg_version(tests.dg(3)) + 1,
          'Super Admin: changes a suggestion to "no portal role"');
select is((select suggested_role_key from config.designations where code = tests.dg(3)), null, 'no role suggested');
select is((select confirmed_by from portal.designations_list() where code = tests.dg(1)), 'super', 'list: the confirmer''s name');
select tests.clear_authentication();
select ok(exists (select 1 from audit.events e where e.entity_type = 'config.designations' and e.entity_id = tests.dg(1)
                    and e.action = 'update' and e.actor_user_id = tests.uid('super')), 'the confirmation is audited');

-- ===== a delegated State Admin ===================================================================
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('designation.confirm', tests.role_id('state_admin'), null, 'allow', 'test: the State confirms designations');
select tests.authenticate_as('state');
select is((select bool_and(can_confirm) from portal.designations_list()), true, 'State Admin: may confirm once delegated');
select is(portal.designation_confirm(tests.dg(2), 'dpm', tests.dg_version(tests.dg(2))), tests.dg_version(tests.dg(2)) + 1,
          'State Admin: changes and confirms a suggestion');
select is((select suggestion_confirmed_by from config.designations where code = tests.dg(2)), tests.uid('state'), 'who: the State Admin');
select throws_ok(format($$update config.designations set name_en = 'Renamed' where code = %L$$, tests.dg(2)),
                 '42501', null, 'State Admin: cannot rename a designation (Super Admin only)');
select tests.clear_authentication();

select tests.authenticate_as('da_a');
select throws_ok(format($$select portal.designation_confirm(%L, 'dpm', %s)$$, tests.dg(4), tests.dg_version(tests.dg(4))),
                 '42501', null, 'DA A: still refused (no config.designation.manage)');
select tests.clear_authentication();

select tests.authenticate_as('super');
select lives_ok(format($$update config.designations set short_en = short_en where code = %L$$, tests.dg(2)), 'Super Admin: edits anything');
select tests.clear_authentication();

select * from finish();
rollback;
