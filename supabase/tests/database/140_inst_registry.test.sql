-- Institution Registry slice 1 (DATABASE_DESIGN §4.5): structure, the RLS matrix role x own/other district x action over
-- inst.* through the portal.inst_* functions, the rule triggers (type hierarchy, same district, geography flag, place level,
-- completeness), the trust ladder (verify permission, never one's own change, back to reported on change), registrations,
-- history and the overview. No district, mandal or role literal: pilots and units come from configuration (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;

-- Wrappers run as the role under test (security invoker).
create or replace function tests.isave(p_district uuid, p_id uuid, p_type text, p_unit uuid, p_name text, p_code text default null,
                                       p_parent uuid default null, p_details text default null, p_name_te text default null,
                                       p_formed date default null, p_row_version integer default null, p_status text default 'active')
returns uuid language sql volatile set search_path = ''
as $$
  select saved_id from portal.inst_save(tests.dcode(p_district), p_id, p_row_version, p_type, p_unit, p_code, p_name, p_name_te,
                                        p_formed, p_status, p_parent, p_details)
$$;
create or replace function tests.iget(p_district uuid, p_id uuid)
returns jsonb language sql stable set search_path = ''
as $$ select portal.inst_get(tests.dcode(p_district), p_id) $$;
create or replace function tests.icount(p_district uuid, p_type text)
returns bigint language sql stable set search_path = ''
as $$ select count(*) from portal.inst_list(tests.dcode(p_district), p_type, null, null, null, null, null, 200, 0) $$;
create or replace function tests.iverify(p_district uuid, p_item text, p_id uuid, p_action text default 'verify')
returns text language sql volatile set search_path = ''
as $$ select portal.inst_verify(tests.dcode(p_district), p_item, p_id, p_action) $$;
create or replace function tests.ireg(p_district uuid, p_inst uuid, p_id uuid, p_type text, p_number text, p_registered date default null,
                                      p_remove boolean default false)
returns uuid language sql volatile set search_path = ''
as $$
  select portal.inst_save_registration(tests.dcode(p_district), p_inst, p_id, null, p_type, 'Registrar', p_number, p_registered,
                                       null, 'unknown', null, p_remove)
$$;
create or replace function tests.today_ist()
returns date language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Kolkata')::date $$;
grant execute on all functions in schema tests to authenticated, anon;

-- Extra roles of the matrix (scoped like the cast: district, mandal M1).
select tests.create_user('mod_a');  select tests.assign('mod_a', 'module_admin', tests.id('A'));
select tests.create_user('dc_a');   select tests.assign('dc_a', 'district_coordinator', tests.id('A'), tests.id('M1'));
select tests.create_user('ifc_a');  select tests.assign('ifc_a', 'ifc_anchor', tests.id('A'), tests.id('M1'));

-- ===== structure ================================================================================
select tables_are('inst', array['institution_types', 'institutions', 'institution_links', 'registrations', 'shg_details', 'fpo_details'],
  'inst tables (pilot depth: no persons, memberships, office bearers, documents, bank accounts or meetings)');
select is((select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'inst' and c.relkind = 'r' and not c.relrowsecurity), 0::bigint, 'RLS is enabled on every inst table');
select policies_are('inst', 'institution_types', array['institution_types_select', 'institution_types_insert', 'institution_types_update']);
select policies_are('inst', 'institutions', array['institutions_select', 'institutions_insert', 'institutions_update']);
select policies_are('inst', 'institution_links', array['institution_links_select', 'institution_links_insert', 'institution_links_update']);
select policies_are('inst', 'registrations', array['registrations_select', 'registrations_insert', 'registrations_update']);
select policies_are('inst', 'shg_details', array['shg_details_select', 'shg_details_insert', 'shg_details_update']);
select policies_are('inst', 'fpo_details', array['fpo_details_select', 'fpo_details_insert', 'fpo_details_update']);
select is((select count(*) from pg_policies where schemaname in ('inst', 'exchange') and cmd in ('DELETE', 'ALL')), 0::bigint,
  'no DELETE (or ALL) policy in inst or exchange: deletes are soft');
select is((select count(*) from pg_policies where schemaname in ('inst', 'exchange') and 'authenticated' = any (roles)
            and coalesce(qual, '') || coalesce(with_check, '') not like '%authz.%'), 0::bigint,
  'every inst and exchange policy goes through an authz.* function');
select is((select count(*) from information_schema.role_table_grants where table_schema in ('inst', 'exchange')
            and grantee in ('anon', 'authenticated') and privilege_type in ('DELETE', 'TRUNCATE')), 0::bigint,
  'no DELETE or TRUNCATE grant on inst or exchange');
select ok(not has_schema_privilege('anon', 'inst', 'usage'), 'anon has no access to schema inst');
select ok(not has_schema_privilege('anon', 'exchange', 'usage'), 'anon has no access to schema exchange');
select is((select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname in ('inst', 'exchange') and c.relkind = 'r' and obj_description(c.oid, 'pg_class') is null), 0::bigint,
  'every inst and exchange table has COMMENT ON');
select is((select count(*) from pg_attribute a join pg_class c on c.oid = a.attrelid join pg_namespace n on n.oid = c.relnamespace
            where n.nspname in ('inst', 'exchange') and c.relkind = 'r' and a.attnum > 0 and not a.attisdropped
              and col_description(c.oid, a.attnum) is null), 0::bigint, 'every inst and exchange column has COMMENT ON');
select is((select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'inst' and c.relkind = 'r'
              and not exists (select 1 from pg_trigger t join pg_proc p on p.oid = t.tgfoid
                               where t.tgrelid = c.oid and p.proname = 'tg_row_change' and not t.tgisinternal)), 0::bigint,
  'every inst table has the audit trigger');
select is((select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'inst' and c.relkind = 'r' and c.relname <> 'institution_types'
              and not exists (select 1 from pg_trigger t join pg_proc p on p.oid = t.tgfoid
                               where t.tgrelid = c.oid and p.proname = 'tg_set_geo_path' and not t.tgisinternal)), 0::bigint,
  'every inst district table has the geo_path trigger');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'portal' and p.proname like 'inst\_%'),
  12::bigint, 'twelve portal.inst_* functions (eleven of slice 1 + inst_link_options, migration 20261127400100)');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'inst\_%' and p.prosecdef), 0::bigint,
  'every portal.inst_* function is SECURITY INVOKER (RLS decides every row)');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where (n.nspname = 'inst' or (n.nspname = 'portal' and p.proname like 'inst\_%'))
              and not coalesce(p.proconfig, '{}') @> array['search_path=""']), 0::bigint, 'every inst function pins search_path');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'inst\_%' and has_function_privilege('anon', p.oid, 'execute')), 0::bigint,
  'anon cannot call any portal.inst_* function');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'inst\_%' and not has_function_privilege('authenticated', p.oid, 'execute')), 0::bigint,
  'signed-in users can call every portal.inst_* function (RLS decides)');
select ok((select p.prosecdef from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'inst' and p.proname = 'record_history'),
  'inst.record_history is security definer (reads audit.events)');
select ok(not (select p.prosecdef from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'inst' and p.proname = 'tg_trust_guard'),
  'the trust guard is security invoker (current_user tells API statements from the import functions)');
select is((select count(*) from inst.institution_types), 7::bigint, 'seven institution types are configured');
select results_eq($$select code from inst.institution_types order by sort_order$$,
  $$values ('zs'), ('ms'), ('clf'), ('vo'), ('shg'), ('fpo'), ('fpg')$$, 'pyramid order ZS, MS, CLF, VO, SHG, then FPO and FPG');
select is((select parent_types from inst.institution_types where code = 'shg'), '[{"type": "vo", "link_kind": "member_of"}]'::jsonb,
  'an SHG federates into a VO');
select ok((select parent_types @> '[{"type": "ms", "link_kind": "promoted_by"}]' from inst.institution_types where code = 'fpo'),
  'an FPO is promoted by an MS (a relationship, not federation)');
select is((select count(*) from information_schema.columns where table_schema = 'inst'
            and column_name ~ '(account|ifsc|aadhaar|phone|mobile)'), 0::bigint, 'no bank account, Aadhaar or phone column in inst');

-- ===== DPM builds a small federation in district A =================================================
select tests.authenticate_as('dpm_a');
select tests.remember('ZS', tests.isave(tests.id('A'), null, 'zs', tests.id('DA'), 'Test ZS', 'ZS-T1'));
select tests.remember('MS1', tests.isave(tests.id('A'), null, 'ms', tests.id('M1'), 'Test MS one', 'MS-T1', tests.id('ZS')));
select tests.remember('MS2', tests.isave(tests.id('A'), null, 'ms', tests.id('M2'), 'Test MS two', 'MS-T2', tests.id('ZS')));
select tests.remember('VO1', tests.isave(tests.id('A'), null, 'vo', tests.id('V1'), 'Test VO one', 'VO-T1', tests.id('MS1')));
select tests.remember('VO2', tests.isave(tests.id('A'), null, 'vo', tests.id('V2'), 'Test VO two', 'VO-T2', tests.id('MS2')));
select tests.remember('SHG1', tests.isave(tests.id('A'), null, 'shg', tests.id('V1'), 'Test SHG one', null, tests.id('VO1'),
  json_build_object('members_count', 12, 'members_as_of', tests.today_ist())::text));
select tests.remember('FPO1', tests.isave(tests.id('A'), null, 'fpo', tests.id('M1'), 'Test FPO one', 'FPO-T1', tests.id('MS1'),
  json_build_object('legal_form', 'producer_company', 'shareholders_count', 500, 'women_shareholders_count', 300,
                    'shareholders_as_of', tests.today_ist(), 'commodities', json_build_array('millets', ' '))::text));
select is(tests.icount(tests.id('A'), 'ms'), 2::bigint, 'DPM A: two MS in the list');
select is(tests.iget(tests.id('A'), tests.id('SHG1')) ->> 'trust_level', 'reported', 'a new record is reported');
select is(tests.iget(tests.id('A'), tests.id('SHG1')) #>> '{parents,0,id}', tests.id('VO1')::text, 'the SHG is a member of its VO');
select is(tests.iget(tests.id('A'), tests.id('SHG1')) #>> '{details,members_count}', '12', 'SHG member count stored with its date');
select is(tests.iget(tests.id('A'), tests.id('FPO1')) #>> '{parents,0,link_kind}', 'promoted_by', 'the FPO is promoted by the MS');
select is(tests.iget(tests.id('A'), tests.id('FPO1')) #>> '{fpo,commodities}', '["millets"]', 'empty commodities are dropped');
select is((tests.iget(tests.id('A'), tests.id('MS1')) -> 'children' ->> 'vo')::int, 1, 'MS one has one member VO');

-- Place and type rules.
select throws_ok($$select tests.isave(tests.id('A'), null, 'shg', tests.id('DA'), 'SHG at district level')$$, '22023', null,
  'an SHG cannot be placed at district level');
select throws_ok($$select tests.isave(tests.id('A'), null, 'ms', tests.id('V1'), 'MS in a village')$$, '22023', null,
  'an MS is placed at mandal level');
select throws_ok($$select tests.isave(tests.id('A'), null, 'shg', tests.id('VB1'), 'SHG in another district')$$, '22023', null,
  'a place of another district is refused');
select throws_ok($$select tests.isave(tests.id('A'), null, 'shg', tests.id('V1'), 'SHG under an MS', null, tests.id('MS1'))$$, '22023', null,
  'an SHG cannot have an MS as parent (type configuration)');
select throws_ok($$select tests.isave(tests.id('A'), null, 'zs', tests.id('DA'), 'ZS with parent', null, tests.id('MS1'))$$, '22023', null,
  'a ZS has no parent');
select throws_ok($$select tests.isave(tests.id('A'), null, 'vo', tests.id('V1'), 'Duplicate code VO', 'vo-t1')$$, '23505', null,
  'official codes are unique per district and type (case-insensitive)');
select throws_ok($$select tests.isave(tests.id('A'), null, 'shg', tests.id('V1'), 'Future SHG', null, null, null, null, current_date + 30)$$, '22023', null,
  'the formation date cannot be in the future');
select throws_ok($$select tests.isave(tests.id('A'), null, 'shg', tests.id('V1'), 'Count without date', null, null, '{"members_count": 10}')$$, '23514', null,
  'a member count needs its as-of date');
select throws_ok($$select tests.isave(tests.id('A'), null, 'nope', tests.id('V1'), 'Unknown type')$$, '22023', null, 'unknown type is refused');

-- Geography mismatch is flagged, not blocked.
select tests.remember('SHG2', tests.isave(tests.id('A'), null, 'shg', tests.id('V2'), 'Test SHG two', 'SHG-T2', tests.id('VO1')));
select is((select geo_mismatch from inst.institution_links where child_id = tests.id('SHG2')), true,
  'an SHG outside its VO''s geography is flagged (geo_mismatch)');
select is((select geo_mismatch from inst.institution_links where child_id = tests.id('SHG1')), false, 'an SHG inside its VO''s village is not flagged');
select is((portal.inst_overview(tests.dcode(tests.id('A'))) #>> '{flags,geo_mismatch}')::int, 1, 'overview: one geography mismatch');
-- Re-federation keeps history.
select tests.isave(tests.id('A'), tests.id('SHG2'), 'shg', tests.id('V2'), 'Test SHG two', 'SHG-T2', tests.id('VO2'));
select is((select count(*) from portal.inst_links(tests.dcode(tests.id('A')), tests.id('SHG2')) where direction = 'parent'), 2::bigint,
  're-federation: the old link is kept');
select is((select other_id from portal.inst_links(tests.dcode(tests.id('A')), tests.id('SHG2')) where is_current and direction = 'parent'),
  tests.id('VO2'), 're-federation: the new VO is the current parent');
select is((select valid_to from inst.institution_links where child_id = tests.id('SHG2') and parent_id = tests.id('VO1')), tests.today_ist(),
  're-federation: the old link ended today');
select is((portal.inst_overview(tests.dcode(tests.id('A'))) #>> '{flags,geo_mismatch}')::int, 0, 'overview: no current mismatch after re-federation');

-- Completeness (SHG rules: name_te, official_code, formed_on, geo_lowest, parent, details).
select is((tests.iget(tests.id('A'), tests.id('SHG1')) ->> 'profile_completeness')::int, 50, 'SHG one: 3 of 6 rules (place, parent, details) = 50%');
select tests.isave(tests.id('A'), tests.id('SHG1'), 'shg', tests.id('V1'), 'Test SHG one', 'SHG-T1', tests.id('VO1'),
  json_build_object('members_count', 12, 'members_as_of', tests.today_ist())::text, 'పరీక్ష సంఘం', tests.today_ist() - 400);
select is((tests.iget(tests.id('A'), tests.id('SHG1')) ->> 'profile_completeness')::int, 100, 'SHG one: all rules met = 100%');
select is((tests.iget(tests.id('A'), tests.id('VO1')) ->> 'profile_completeness')::int, 50, 'VO one: code, place and parent of 6 = 50%');
select tests.ireg(tests.id('A'), tests.id('VO1'), null, 'societies', 'SOC/1');
select is((tests.iget(tests.id('A'), tests.id('VO1')) ->> 'profile_completeness')::int, 67, 'VO one: a registration raises completeness (4 of 6)');
select throws_ok($$select tests.isave(tests.id('A'), tests.id('SHG1'), 'shg', tests.id('V1'), 'Stale edit', 'SHG-T1', tests.id('VO1'), null, null, null, 1)$$,
  '40001', null, 'an edit with an old row_version is refused (someone else saved first)');

-- Registrations.
select tests.remember('REG1', tests.ireg(tests.id('A'), tests.id('FPO1'), null, 'gst', '37ABCDE1234F1Z5'));
select throws_ok($$select tests.ireg(tests.id('A'), tests.id('SHG1'), null, 'gst', 'X')$$, '22023', null, 'an SHG holds no registration types');
select throws_ok($$select tests.ireg(tests.id('A'), tests.id('VO1'), null, 'gst', 'X')$$, '22023', null, 'a VO cannot hold a GST registration');
select throws_ok($$select tests.ireg(tests.id('A'), tests.id('FPO1'), null, 'fssai', 'X', current_date + 10)$$, '22023', null,
  'a registration date cannot be in the future');
select throws_ok($$select tests.ireg(tests.id('A'), tests.id('FPO1'), null, 'gst', 'again')$$, '23505', null, 'one live registration per type');

-- ===== trust ladder ==============================================================================
select throws_ok($$select tests.iverify(tests.id('A'), 'institution', tests.id('SHG1'))$$, '42501', null,
  'DPM A cannot verify their own change (separation of duties)');
select tests.authenticate_as('pd_a');
select is(tests.iverify(tests.id('A'), 'institution', tests.id('SHG1')), 'verified', 'PD A verifies the SHG');
select is(tests.iget(tests.id('A'), tests.id('SHG1')) ->> 'verified_by_name', 'pd_a', 'who verified is shown');
select is((select trust_level::text from inst.shg_details where institution_id = tests.id('SHG1')), 'verified', 'the SHG details are verified with it');
select throws_ok($$select tests.iverify(tests.id('A'), 'institution', tests.id('SHG1'))$$, '22023', null, 'verifying twice is refused');
select throws_ok($$select tests.isave(tests.id('A'), tests.id('SHG1'), 'shg', tests.id('V1'), 'PD edit', 'SHG-T1', tests.id('VO1'))$$, '42501', null,
  'PD A cannot edit (no inst.institution.update)');
select throws_ok($$select tests.isave(tests.id('A'), null, 'shg', tests.id('V1'), 'PD SHG')$$, '42501', null, 'PD A cannot add records');
select throws_ok($$update inst.institutions set trust_level = 'published' where id = tests.id('SHG1')$$, '42501', null,
  'approved and published are not used in this slice');
select is(tests.iverify(tests.id('A'), 'registration', tests.id('REG1')), 'verified', 'PD A verifies a registration');
select tests.authenticate_as('dpm_a');
select tests.isave(tests.id('A'), tests.id('SHG1'), 'shg', tests.id('V1'), 'Test SHG one', 'SHG-T1', tests.id('VO1'),
  json_build_object('members_count', 13, 'members_as_of', tests.today_ist())::text, 'పరీక్ష సంఘం', tests.today_ist() - 400);
select is(tests.iget(tests.id('A'), tests.id('SHG1')) ->> 'trust_level', 'reported', 'a details change sends a verified record back to reported');
select tests.ireg(tests.id('A'), tests.id('FPO1'), tests.id('REG1'), 'gst', '37ABCDE1234F1Z6');
select is((select trust_level from portal.inst_registrations(tests.dcode(tests.id('A')), tests.id('FPO1'))), 'reported',
  'a changed registration goes back to reported');
select tests.authenticate_as('pd_a');
select is(tests.iverify(tests.id('A'), 'institution', tests.id('VO1')), 'verified', 'PD A verifies VO one');
select tests.authenticate_as('dpm_a');
select tests.isave(tests.id('A'), tests.id('VO1'), 'vo', tests.id('V1'), 'Test VO one renamed', 'VO-T1', tests.id('MS1'));
select is(tests.iget(tests.id('A'), tests.id('VO1')) ->> 'trust_level', 'reported', 'a profile change sends a verified record back to reported');
select is(tests.iget(tests.id('A'), tests.id('VO1')) ->> 'verified_by_name', null, 'and clears who verified it');
select tests.authenticate_as('apm_a');
select is(tests.iverify(tests.id('A'), 'institution', tests.id('VO1')), 'verified', 'APM A verifies a VO of their mandal');
select is(tests.iverify(tests.id('A'), 'institution', tests.id('VO1'), 'unverify'), 'reported', 'APM A can take a verification back');
select throws_ok($$select tests.iverify(tests.id('A'), 'institution', tests.id('VO2'))$$, 'P0002', null, 'APM A cannot verify outside their mandal (not visible)');

-- ===== RLS matrix: who sees and changes what ===================================================
select tests.authenticate_as('apm_a');
select is(tests.icount(tests.id('A'), 'vo'), 1::bigint, 'APM A: only the VO of their mandal');
select is(tests.icount(tests.id('A'), 'ms'), 1::bigint, 'APM A: the MS of their mandal (federation chain)');
select is(tests.icount(tests.id('A'), 'zs'), 1::bigint, 'APM A: the ZS above their mandal (read only)');
select is(tests.icount(tests.id('A'), 'shg'), 1::bigint, 'APM A: only the SHG of their mandal');
select isnt(tests.isave(tests.id('A'), null, 'shg', tests.id('V1'), 'APM SHG', 'SHG-APM', tests.id('VO1')), null, 'APM A adds an SHG in their mandal');
select throws_ok($$select tests.isave(tests.id('A'), null, 'shg', tests.id('V2'), 'APM SHG elsewhere')$$, '22023', null,
  'APM A cannot place a record outside their mandal');
select throws_ok($$select tests.isave(tests.id('A'), tests.id('ZS'), 'zs', tests.id('DA'), 'Renamed ZS', 'ZS-T1')$$, '42501', null,
  'APM A cannot edit the district-level ZS');
select is(tests.iget(tests.id('A'), tests.id('VO2')), null, 'APM A: a VO of another mandal is not found');
select is(portal.inst_overview(tests.dcode(tests.id('A'))) #>> '{can,create_district}', 'false', 'APM A: no district-wide create');

select tests.authenticate_as('crp_a');
select is(tests.icount(tests.id('A'), 'shg'), 2::bigint, 'CRP A: the SHGs of their village');
select is(tests.icount(tests.id('A'), 'vo'), 1::bigint, 'CRP A: the VO of their village');
select isnt(tests.isave(tests.id('A'), null, 'shg', tests.id('V1'), 'CRP SHG', null, tests.id('VO1')), null, 'CRP A adds an SHG in their village');
select throws_ok($$select tests.iverify(tests.id('A'), 'institution', tests.id('SHG1'))$$, '42501', null, 'CRP A cannot verify');

select tests.authenticate_as('ifc_a');
select is(tests.icount(tests.id('A'), 'shg'), 3::bigint, 'IFC anchor A: reads the SHGs of their mandal');
select throws_ok($$select tests.isave(tests.id('A'), null, 'shg', tests.id('V1'), 'Anchor SHG')$$, '42501', null, 'IFC anchor A cannot add');

select tests.authenticate_as('dc_a');
select isnt(tests.isave(tests.id('A'), null, 'vo', tests.id('V1'), 'DC VO'), null, 'District Coordinator A adds in their mandal');
select throws_ok($$select tests.iverify(tests.id('A'), 'institution', tests.id('SHG1'))$$, '42501', null, 'District Coordinator A cannot verify');

select tests.authenticate_as('mod_a');
select isnt(tests.isave(tests.id('A'), null, 'fpg', tests.id('V2'), 'Module FPG', null, tests.id('FPO1')), null,
  'Module Admin A adds an FPG under an FPO');
select is(tests.icount(tests.id('A'), 'vo'), 3::bigint, 'Module Admin A: every VO of the district');

select tests.authenticate_as('da_a');
select isnt(tests.isave(tests.id('A'), null, 'clf', tests.id('M2'), 'DA CLF', null, tests.id('MS2')), null, 'District Admin A adds a CLF');
select throws_ok($$select tests.iverify(tests.id('A'), 'institution', tests.id('SHG2'))$$, '42501', null, 'District Admin A cannot verify');

select tests.authenticate_as('state');
select is(tests.icount(tests.id('A'), 'shg'), 4::bigint, 'State Admin: reads district A');
select throws_ok($$select tests.isave(tests.id('A'), null, 'shg', tests.id('V1'), 'State SHG')$$, '42501', null, 'State Admin cannot add');

select tests.authenticate_as('da_b');
select is(tests.icount(tests.id('A'), 'shg'), 0::bigint, 'District Admin B: nothing of district A');
select is(tests.iget(tests.id('A'), tests.id('SHG1')), null, 'District Admin B: an A record by id is not found');
select is(portal.inst_overview(tests.dcode(tests.id('A'))), null, 'District Admin B: no overview of A');
select throws_ok($$select tests.isave(tests.id('A'), null, 'shg', tests.id('V1'), 'B into A')$$, '42501', null, 'District Admin B cannot add to A');
select tests.remember('SHGB', tests.isave(tests.id('B'), null, 'shg', tests.id('VB1'), 'B SHG', 'SHG-T1'));
select is(tests.icount(tests.id('B'), 'shg'), 1::bigint, 'the same official code is allowed in another district');
select throws_ok($$select tests.isave(tests.id('B'), tests.id('SHGB'), 'shg', tests.id('VB1'), 'B SHG', 'SHG-T1', tests.id('VO1'))$$, '22023', null,
  'District Admin B cannot link to a VO of district A');
select is((select count(*) from portal.inst_history(tests.dcode(tests.id('A')), tests.id('SHG1'))), 0::bigint, 'District Admin B: no history of A');

select tests.authenticate_as('pd_b');
select is(tests.icount(tests.id('A'), 'vo'), 0::bigint, 'PD B: nothing of district A');

select tests.authenticate_as('ce_a');
select is(tests.icount(tests.id('A'), 'shg'), 0::bigint, 'website editor A: no institution permission, nothing visible');
select throws_ok($$select tests.isave(tests.id('A'), null, 'shg', tests.id('V1'), 'Editor SHG')$$, '42501', null, 'website editor A cannot add');
select tests.authenticate_as('partner_a');
select is(tests.icount(tests.id('A'), 'shg'), 0::bigint, 'partner: nothing');
select is(portal.inst_overview(tests.dcode(tests.id('A'))), null, 'partner: no overview');
select tests.authenticate_as('ended_a');
select is(tests.icount(tests.id('A'), 'shg'), 0::bigint, 'ended assignment: nothing');
select tests.authenticate_as('future_a');
select is(tests.icount(tests.id('A'), 'shg'), 0::bigint, 'assignment not started yet: nothing');
select tests.authenticate_as('nobody');
select is(tests.icount(tests.id('A'), 'shg'), 0::bigint, 'no assignment: nothing');
select is((select count(*) from portal.inst_types()), 0::bigint, 'no assignment: not even the type configuration');

select tests.authenticate_as('super');
select is(tests.icount(tests.id('A'), 'shg'), 4::bigint, 'Super Admin: everything');
select throws_ok($$insert into inst.institution_links (district_id, parent_id, child_id, link_kind) values (tests.id('B'), tests.id('VO1'), tests.id('SHGB'), 'member_of')$$,
  '23514', null, 'a cross-district link is rejected by the database');
select throws_ok($$insert into inst.institution_links (district_id, parent_id, child_id, link_kind) values (tests.id('A'), tests.id('MS1'), tests.id('SHG1'), 'member_of')$$,
  '23514', null, 'a link the type configuration does not allow is rejected (SHG member of MS)');
select throws_ok($$insert into inst.institution_links (district_id, parent_id, child_id, link_kind) values (tests.id('A'), tests.id('VO2'), tests.id('SHG1'), 'member_of')$$,
  '23505', null, 'one current federation link per institution');
select throws_ok($$update inst.institutions set type_code = 'vo' where id = tests.id('SHG1')$$, '22023', null, 'the type of a record is fixed');
select throws_ok($$update inst.institution_links set parent_id = tests.id('VO2') where child_id = tests.id('SHG1') and valid_to is null$$, '22023', null,
  'a link''s parent is fixed (close it and open a new one)');

-- ===== lists, options, overview and history =================================================
select tests.authenticate_as('dpm_a');
select is((select count(*) from portal.inst_list(tests.dcode(tests.id('A')), 'shg', tests.id('M1'), null, null, null, null, 50, 0)), 3::bigint,
  'list filter by mandal');
select is((select count(*) from portal.inst_list(tests.dcode(tests.id('A')), 'shg', null, null, null, null, 'SHG one', 50, 0)), 1::bigint,
  'list search by name');
select is((select count(*) from portal.inst_list(tests.dcode(tests.id('A')), 'shg', null, null, null, null, '%', 50, 0)), 0::bigint,
  'list search escapes LIKE wildcards');
select is((select count(*) from portal.inst_list(tests.dcode(tests.id('A')), 'shg', null, null, 'complete', null, null, 50, 0)), 1::bigint,
  'list filter: complete profiles');
select is((select total_count from portal.inst_list(tests.dcode(tests.id('A')), 'shg', null, null, null, null, null, 1, 0)), 4::bigint,
  'list pages carry the total count');
select is((select members_count from portal.inst_list(tests.dcode(tests.id('A')), 'shg', null, null, null, null, 'SHG one', 50, 0)), 13,
  'list shows the member count');
select is((select contains_place from portal.inst_parent_options(tests.dcode(tests.id('A')), 'shg', tests.id('V1'), null) limit 1), true,
  'parent options: VOs whose place contains the village come first');
select is((select contains_place from portal.inst_parent_options(tests.dcode(tests.id('A')), 'shg', tests.id('V1'), null) where id = tests.id('VO2')), false,
  'parent options: a VO of another village is offered after them');
select is((select count(*) from portal.inst_parent_options(tests.dcode(tests.id('A')), 'shg', null, null) where type_code <> 'vo'), 0::bigint,
  'parent options of an SHG are VOs only');
select is((select count(*) from portal.inst_parent_options(tests.dcode(tests.id('A')), 'fpo', null, null) where link_kind <> 'promoted_by'), 0::bigint,
  'parent options of an FPO are promoters');
select is((portal.inst_overview(tests.dcode(tests.id('A'))) -> 'members' ->> 'shg_members')::int, 13, 'overview: SHG members as reported');
select is((portal.inst_overview(tests.dcode(tests.id('A'))) -> 'members' ->> 'fpo_shareholders')::int, 500, 'overview: FPO shareholders as reported');
select is((select (t ->> 'total')::int from jsonb_array_elements(portal.inst_overview(tests.dcode(tests.id('A'))) -> 'types') t where t ->> 'type_code' = 'shg'),
  4, 'overview: SHG total');
select is((select (m -> 'counts' ->> 'shg')::int from jsonb_array_elements(portal.inst_overview(tests.dcode(tests.id('A'))) -> 'mandals') m
            where m ->> 'id' = tests.id('M1')::text), 3, 'overview: SHGs in mandal one');
select is((portal.inst_overview(tests.dcode(tests.id('A'))) -> 'district_level' -> 'counts' ->> 'zs')::int, 1, 'overview: the ZS is at district level');
select is((portal.inst_overview(tests.dcode(tests.id('A'))) ->> 'threshold')::int, 70, 'overview: completeness threshold from core.settings');
select ok((portal.inst_overview(tests.dcode(tests.id('A'))) #>> '{flags,no_code}')::int > 0, 'overview: records without an official code are flagged');
-- Events of one transaction share a timestamp (audit uses now()), so "first" is the function's own order (newest first).
select is((select h.event from portal.inst_history(tests.dcode(tests.id('A')), tests.id('SHG1'))
             with ordinality as h(at, entity, entity_id, event, fields, actor_name, n)
            where h.entity = 'institution' order by h.n desc limit 1), 'created', 'history: created first (listed last, newest first)');
select ok(not exists (select 1 from portal.inst_history(tests.dcode(tests.id('A')), tests.id('SHG1')) h
                       where h.at < (select min(c.at) from portal.inst_history(tests.dcode(tests.id('A')), tests.id('SHG1')) c where c.event = 'created')),
  'history: nothing happened before the creation');
select ok(exists (select 1 from portal.inst_history(tests.dcode(tests.id('A')), tests.id('SHG1')) where event = 'verified' and actor_name = 'pd_a'),
  'history: who verified');
select ok(exists (select 1 from portal.inst_history(tests.dcode(tests.id('A')), tests.id('SHG1')) where event = 'edited' and 'name_te' = any (fields)),
  'history: edited fields are named');
select tests.authenticate_as('apm_a');
select ok((select count(*) from portal.inst_history(tests.dcode(tests.id('A')), tests.id('SHG1'))) > 0, 'APM A reads the history of an SHG in their mandal');
select is((select count(*) from portal.inst_history(tests.dcode(tests.id('A')), tests.id('SHG2'))), 0::bigint, 'APM A: no history outside their mandal');

-- Removing a registration is a soft delete.
select tests.authenticate_as('dpm_a');
select tests.ireg(tests.id('A'), tests.id('FPO1'), tests.id('REG1'), 'gst', null, null, true);
select is((select count(*) from portal.inst_registrations(tests.dcode(tests.id('A')), tests.id('FPO1'))), 0::bigint, 'a removed registration leaves the list');
select tests.clear_authentication();
select isnt((select deleted_at from inst.registrations where id = tests.id('REG1')), null, 'and is soft-deleted (kept for audit)');

select * from finish();
rollback;
