-- CHC slice 1 (DATABASE_DESIGN §14.4.1): tables, RLS matrix role x own/other district x action through the
-- portal.chc_* functions, APM limited to their mandal, the trust guard (reported -> verified, separation of duties,
-- edit resets), child rows following their centre, rate periods, hire charges, removal with a reason and the history.
-- No district, mandal or role literal: pilots and units come from configuration (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

select tests.create_user('anchor_a'); select tests.assign('anchor_a', 'ifc_anchor', tests.id('A'), tests.id('M1'));
select tests.create_user('dc_a');     select tests.assign('dc_a', 'district_coordinator', tests.id('A'), tests.id('M1'));
select tests.create_user('ma_a');     select tests.assign('ma_a', 'module_admin', tests.id('A'));
select tests.create_user('dpm_b');    select tests.assign('dpm_b', 'dpm', tests.id('B'));

create or replace function tests.dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.today()
returns date language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Kolkata')::date $$;

-- Short wrappers (security invoker: they run as the role under test).
create or replace function tests.save_centre(p_district uuid, p_id uuid, p_name text, p_unit uuid, p_row_version integer default null)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.chc_save_centre(tests.dcode(p_district), p_id, p_row_version, p_name, null, p_unit, 'fpo',
        tests.today() - 400, tests.today() - 420, 7, 'Formed by resolution 1', 'operational', null) $$;
create or replace function tests.save_equipment(p_district uuid, p_id uuid, p_centre uuid, p_label text, p_working boolean, p_reason text default null)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.chc_save_equipment(tests.dcode(p_district), p_id, null, p_centre, 'tractor', p_label, 'Make', 'Model',
        '45 HP', 'ap35 x 0001', 650000, tests.today() - 300, 'good', p_working, p_reason, null) $$;
create or replace function tests.save_rate(p_district uuid, p_centre uuid, p_rate numeric, p_from date, p_to date default null)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.chc_save_rate(tests.dcode(p_district), null, null, p_centre, 'tractor', 'hour', p_rate, 1000,
        p_from, p_to, 'Committee resolution 2') $$;
create or replace function tests.save_hire(p_district uuid, p_centre uuid, p_equipment uuid, p_date date, p_qty numeric,
                                           p_charges numeric default null, p_received numeric default null, p_village uuid default null)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.chc_save_hire(tests.dcode(p_district), null, null, p_centre, p_equipment, p_date, p_qty, 'hour',
        null, p_charges, p_received, 'Test hirer', p_village, 'completed', null) $$;
create or replace function tests.chc_verify(p_district uuid, p_type text, p_id uuid)
returns text language sql volatile set search_path = ''
as $$ select portal.chc_verify(tests.dcode(p_district), p_type, p_id) $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== structure ================================================================================
select has_table('chc', 'centres', 'chc.centres exists');
select has_table('chc', 'equipment', 'chc.equipment exists');
select has_table('chc', 'rate_cards', 'chc.rate_cards exists');
select has_table('chc', 'bookings', 'chc.bookings exists');
select has_table('chc', 'maintenance', 'chc.maintenance exists');
select is((select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'chc' and c.relkind = 'r' and not c.relrowsecurity), 0::bigint, 'RLS is enabled on every chc table');
select is((select count(*) from pg_policies where schemaname = 'chc' and cmd in ('DELETE', 'ALL')), 0::bigint, 'no delete policy in chc');
select is((select count(*) from pg_policies where schemaname = 'chc' and permissive = 'PERMISSIVE'), 15::bigint, 'select, insert and update policy on each of the five tables (plus the restrictive module policies, pgTAP 332)');
select ok(not has_schema_privilege('anon', 'chc', 'usage'), 'anon has no access to schema chc');
select is((select count(*) from information_schema.role_table_grants where table_schema = 'chc' and grantee in ('anon', 'authenticated')
            and privilege_type in ('DELETE', 'TRUNCATE')), 0::bigint, 'no delete or truncate grant on chc tables');
select is((select count(*) from information_schema.columns where table_schema = 'chc'
            and column_name ~ '(phone|mobile|aadhaar|aadhar|bank|account_no|ifsc)'), 0::bigint, 'no phone, Aadhaar or bank column in chc');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'portal' and p.proname like 'chc\_%'),
  14::bigint, 'fourteen portal.chc_* functions');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'chc\_%' and p.prosecdef), 0::bigint, 'every portal.chc_* function is SECURITY INVOKER');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'chc\_%' and has_function_privilege('anon', p.oid, 'execute')),
  0::bigint, 'anon cannot call any portal.chc_* function');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'chc\_%' and not has_function_privilege('authenticated', p.oid, 'execute')),
  0::bigint, 'signed-in users can call every portal.chc_* function (RLS decides)');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where (n.nspname = 'chc' or (n.nspname = 'portal' and p.proname like 'chc\_%') or p.proname = 'tg_trust_verify_guard')
              and not coalesce(p.proconfig, '{}') @> array['search_path=""']), 0::bigint, 'every chc function pins search_path');
select is((select array_agg(p.proname::text order by p.proname) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'chc' and p.prosecdef),
  array['centre_history', 'exchange_commit', 'exchange_rollback', 'exchange_stage', 'tg_centre_cascade', 'tg_equipment_unit_ref', 'tg_inherit_centre'],
  'security definer only for the history reader, the Data Exchange target functions (pgTAP 281) and the triggers');
select ok(not has_function_privilege('anon', 'chc.centre_history(uuid)', 'execute'), 'anon cannot read CHC history');
select is((select count(*) from iam.permissions where code like 'chc.%'), 4::bigint, 'four chc permission codes are seeded');
select ok(exists (select 1 from core.modules where key = 'chc'), 'module chc is registered');

-- ===== who may create =============================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('C1', tests.save_centre(tests.id('A'), null, 'Centre one', tests.id('V1')));
select tests.remember('C2', tests.save_centre(tests.id('A'), null, 'Centre two', tests.id('M2')));
select is((select trust_level from portal.chc_centres(tests.dcode(tests.id('A')), tests.id('C1'))), 'reported', 'DPM A: a new centre is reported');
select is((select mandal_id from portal.chc_centres(tests.dcode(tests.id('A')), tests.id('C1'))), tests.id('M1'), 'a village centre is listed under its mandal');
select throws_ok($$select tests.save_centre(tests.id('B'), null, 'Other district', tests.id('MB1'))$$, '42501', null, 'DPM A: cannot create in B (district not in scope)');
select throws_ok($$select tests.save_centre(tests.id('A'), null, 'Bad place', tests.id('MB1'))$$, '22023', null, 'DPM A: a place of another district is refused');
select throws_ok($$select tests.save_centre(tests.id('A'), null, 'No place', null)$$, '22023', null, 'a centre needs a location');
select throws_ok($$select saved_id from portal.chc_save_centre(tests.dcode(tests.id('A')), null, null, 'Future', null, tests.id('M1'), null,
  tests.today() + 3, null, null, null, 'operational', null)$$, '22023', null, 'an opening date in the future is refused');

select tests.authenticate_as('apm_a');
select throws_ok($$select tests.save_centre(tests.id('A'), null, 'APM centre', tests.id('M1'))$$, '42501', null, 'APM A: cannot register a centre (no chc.centre.create)');
select tests.authenticate_as('anchor_a');
select lives_ok($$select tests.remember('C3', tests.save_centre(tests.id('A'), null, 'Anchor centre', tests.id('M1')))$$, 'IFC Anchor A: registers a centre in own mandal');
select throws_ok($$select tests.save_centre(tests.id('A'), null, 'Anchor elsewhere', tests.id('M2'))$$, '22023', null, 'IFC Anchor A: not outside own mandal (the place is not in scope)');
select tests.authenticate_as('ma_a');
select lives_ok($$select tests.save_centre(tests.id('A'), null, 'Module admin centre', tests.id('M2'))$$, 'Module Admin A: registers a centre');
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.save_centre(tests.id('A'), null, 'PD centre', tests.id('M1'))$$, '42501', null, 'PD A: cannot register a centre');
select tests.authenticate_as('da_a');
select throws_ok($$select tests.save_centre(tests.id('A'), null, 'DA centre', tests.id('M1'))$$, '42501', null, 'District Admin A: cannot register a centre');
select tests.authenticate_as('state');
select throws_ok($$select tests.save_centre(tests.id('A'), null, 'State centre', tests.id('M1'))$$, '42501', null, 'State Admin: cannot register a centre');
select tests.authenticate_as('dc_a');
select throws_ok($$select tests.save_centre(tests.id('A'), null, 'DC centre', tests.id('M1'))$$, '42501', null, 'District Coordinator A: cannot register a centre');
select tests.authenticate_as('crp_a');
select throws_ok($$select tests.save_centre(tests.id('A'), null, 'CRP centre', tests.id('V1'))$$, '42501', null, 'CRP A: cannot register a centre');
select tests.authenticate_as('super');
select lives_ok($$select tests.save_centre(tests.id('B'), null, 'Super centre in B', tests.id('MB1'))$$, 'Super Admin: registers a centre in any district');

-- ===== who sees what ==============================================================================
select tests.authenticate_as('dpm_a');
select is((select count(*) from portal.chc_centres(tests.dcode(tests.id('A')), null)), 4::bigint, 'DPM A: sees every centre of A');
select tests.authenticate_as('pd_a');
select is((select count(*) from portal.chc_centres(tests.dcode(tests.id('A')), null)), 4::bigint, 'PD A: sees every centre of A');
select is((select count(*) from portal.chc_centres(tests.dcode(tests.id('B')), null)), 0::bigint, 'PD A: sees no centre of B');
select is(portal.chc_overview(tests.dcode(tests.id('B'))), null, 'PD A: no overview of B');
select tests.authenticate_as('da_a');
select is((select count(*) from portal.chc_centres(tests.dcode(tests.id('A')), null)), 4::bigint, 'District Admin A: reads every centre of A');
select tests.authenticate_as('state');
select is((select count(*) from portal.chc_centres(tests.dcode(tests.id('A')), null)), 4::bigint, 'State Admin: reads centres of A');
select is((select count(*) from portal.chc_centres(tests.dcode(tests.id('B')), null)), 1::bigint, 'State Admin: reads centres of B');
select tests.authenticate_as('apm_a');
select is((select array_agg(name_en order by name_en) from portal.chc_centres(tests.dcode(tests.id('A')), null)),
  array['Anchor centre', 'Centre one'], 'APM A: sees only the centres of own mandal');
select is((select (portal.chc_overview(tests.dcode(tests.id('A'))) #>> '{centres,total}')::int), 2, 'APM A: overview counts own mandal only');
select is((select portal.chc_overview(tests.dcode(tests.id('A'))) #>> '{can,create_district}'), 'false', 'APM A: no district-wide create');
select tests.authenticate_as('crp_a');
select is((select array_agg(name_en) from portal.chc_centres(tests.dcode(tests.id('A')), null)), array['Centre one'], 'CRP A: sees the centre in own village only');
select tests.authenticate_as('partner_a');
select is((select count(*) from portal.chc_centres(tests.dcode(tests.id('A')), null)), 0::bigint, 'partner: sees no centre');
select is(portal.chc_overview(tests.dcode(tests.id('A'))), null, 'partner: no overview');
select tests.authenticate_as('ce_a');
select is((select count(*) from portal.chc_centres(tests.dcode(tests.id('A')), null)), 0::bigint, 'public website editor: sees no centre');
select tests.authenticate_as('da_b');
select is((select count(*) from portal.chc_centres(tests.dcode(tests.id('A')), null)), 0::bigint, 'District Admin B: sees no centre of A');
select tests.authenticate_as('dpm_b');
select throws_ok($$select tests.save_equipment(tests.id('A'), null, tests.id('C1'), 'Cross district', true)$$, '42501', null, 'DPM B: cannot add to a centre of A');
select tests.authenticate_as('ended_a');
select is((select count(*) from portal.chc_centres(tests.dcode(tests.id('A')), null)), 0::bigint, 'ended assignment: sees nothing');
select tests.authenticate_as('future_a');
select is((select count(*) from portal.chc_centres(tests.dcode(tests.id('A')), null)), 0::bigint, 'future assignment: sees nothing');
select tests.authenticate_anon();
select throws_ok($$select count(*) from chc.centres$$, '42501', null, 'anon: no access to chc tables');

-- ===== registers and the trust guard ==============================================================
select tests.authenticate_as('dpm_a');
select tests.remember('E1', tests.save_equipment(tests.id('A'), null, tests.id('C1'), 'Tractor 1', true));
select tests.remember('E2', tests.save_equipment(tests.id('A'), null, tests.id('C1'), 'Tractor 2', false, 'repair_pending'));
select tests.remember('E3', tests.save_equipment(tests.id('A'), null, tests.id('C2'), 'Tractor 3', true));
select throws_ok($$select tests.save_equipment(tests.id('A'), null, tests.id('C1'), 'No reason', false)$$, '22023', null, 'not working needs a reason');
select is((select not_working_reason from portal.chc_equipment(tests.dcode(tests.id('A')), tests.id('C1')) where id = tests.id('E1')), null, 'working: no reason');
select is((select registration_no from portal.chc_equipment(tests.dcode(tests.id('A')), tests.id('C1')) where id = tests.id('E1')), 'AP35 X 0001', 'registration stored in capitals');
select is((select geo_path from chc.equipment where id = tests.id('E1')), tests.path(tests.id('V1')), 'equipment inherits the centre''s geography');
select throws_ok($$insert into chc.equipment (centre_id, district_id, equipment_type, label, is_working) values (tests.id('C1'), tests.id('A'), 'tractor', 'x', false)$$,
  '23514', null, 'table rule: not working needs a reason');
select throws_ok($$insert into chc.equipment (centre_id, district_id, equipment_type, label, trust_level) values (tests.id('C1'), tests.id('A'), 'tractor', 'x', 'verified')$$,
  '42501', null, 'a user cannot insert a verified entry');
select throws_ok($$select tests.chc_verify(tests.id('A'), 'equipment', tests.id('E1'))$$, '42501', null, 'DPM A: cannot verify own entry (separation of duties)');

select tests.authenticate_as('apm_a');
select is(tests.chc_verify(tests.id('A'), 'equipment', tests.id('E1')), 'verified', 'APM A: verifies an entry of own mandal entered by the DPM');
select is((select verified_by from chc.equipment where id = tests.id('E1')), tests.uid('apm_a'), 'verifier stamped from the session');
select throws_ok($$select tests.chc_verify(tests.id('A'), 'equipment', tests.id('E1'))$$, '22023', null, 'an entry is verified once');
select throws_ok($$select tests.chc_verify(tests.id('A'), 'equipment', tests.id('E3'))$$, 'P0002', null, 'APM A: entries of another mandal are not found');
select is((select count(*) from portal.chc_equipment(tests.dcode(tests.id('A')), tests.id('C2'))), 0::bigint, 'APM A: no equipment of another mandal');
select throws_ok($$select tests.save_equipment(tests.id('A'), null, tests.id('C2'), 'APM elsewhere', true)$$, 'P0002', null, 'APM A: cannot add to a centre of another mandal');
select lives_ok($$select tests.save_equipment(tests.id('A'), null, tests.id('C1'), 'APM sprayer', true)$$, 'APM A: keeps the register of own mandal (chc.centre.update)');

select tests.authenticate_as('pd_a');
select is(tests.chc_verify(tests.id('A'), 'centre', tests.id('C1')), 'verified', 'PD A: verifies a centre');
select throws_ok($$select tests.save_equipment(tests.id('A'), tests.id('E2'), tests.id('C1'), 'PD edit', true)$$, '42501', null, 'PD A: cannot change registers');
select throws_ok($$update chc.equipment set label = 'Sneaky', trust_level = 'verified' where id = tests.id('E2')$$, '42501', null,
  'guard: verifying cannot carry an edit (PD has no update permission)');
select tests.authenticate_as('da_a');
select throws_ok($$select tests.chc_verify(tests.id('A'), 'equipment', tests.id('E2'))$$, '42501', null, 'District Admin A: cannot verify');
select throws_ok($$select tests.save_equipment(tests.id('A'), tests.id('E2'), tests.id('C1'), 'DA edit', true)$$, '42501', null, 'District Admin A: cannot change registers');
select tests.authenticate_as('dc_a');
select throws_ok($$select tests.chc_verify(tests.id('A'), 'equipment', tests.id('E2'))$$, '42501', null, 'District Coordinator A: cannot verify');

select tests.authenticate_as('dpm_a');
select throws_ok($$update chc.equipment set trust_level = 'approved' where id = tests.id('E2')$$, '42501', null, 'other trust levels are not reachable');
select lives_ok($$select tests.save_equipment(tests.id('A'), tests.id('E1'), tests.id('C1'), 'Tractor 1 (renamed)', true)$$, 'DPM A: edits a verified implement');
select is((select trust_level::text from chc.equipment where id = tests.id('E1')), 'reported', 'an edit puts a verified entry back to reported');
select is((select verified_at from chc.equipment where id = tests.id('E1')), null, 'and clears the verification stamp');
select throws_ok($$select saved_id from portal.chc_save_equipment(tests.dcode(tests.id('A')), tests.id('E1'), 1, tests.id('C1'), 'tractor', 'Stale',
  null, null, null, null, null, null, null, true, null, null)$$, '40001', null, 'a stale row version is refused');

-- Rates: a new rate closes the open-ended earlier one; overlaps are refused.
select tests.remember('R1', tests.save_rate(tests.id('A'), tests.id('C1'), 800, tests.today() - 200));
select tests.remember('R2', tests.save_rate(tests.id('A'), tests.id('C1'), 900, tests.today() - 30));
select is((select effective_to from chc.rate_cards where id = tests.id('R1')), tests.today() - 31, 'the earlier open-ended rate ends the day before the new one');
select is((select in_force from portal.chc_rates(tests.dcode(tests.id('A')), tests.id('C1')) where id = tests.id('R2')), true, 'the new rate is in force');
select throws_ok($$select tests.save_rate(tests.id('A'), tests.id('C1'), 950, tests.today() - 100, tests.today() - 50)$$, '22023', null, 'overlapping rate periods are refused');
select throws_ok($$select tests.save_rate(tests.id('A'), tests.id('C1'), 0, tests.today())$$, '22023', null, 'a rate must be more than zero');

-- Hires: the rate in force prices the hire; charges and amount received; minimal hirer data.
select tests.remember('H1', tests.save_hire(tests.id('A'), tests.id('C1'), tests.id('E1'), tests.today(), 2.5, null, 2000, tests.id('V1')));
select is((select charges from chc.bookings where id = tests.id('H1')), 2250.00::numeric, 'charges = quantity x the rate in force');
select is((select rate from chc.bookings where id = tests.id('H1')), 900.00::numeric, 'the rate in force is recorded');
select tests.remember('H2', tests.save_hire(tests.id('A'), tests.id('C1'), tests.id('E1'), tests.today() - 400, 1, 500, 500));
select throws_ok($$select tests.save_hire(tests.id('A'), tests.id('C1'), tests.id('E1'), tests.today() + 1, 1, 500, 500)$$, '22023', null, 'a hire in the future is refused');
select throws_ok($$select tests.save_hire(tests.id('A'), tests.id('C1'), tests.id('E3'), tests.today(), 1, 500, 500)$$, '22023', null, 'an implement of another centre is refused');
select throws_ok($$select tests.save_hire(tests.id('A'), tests.id('C1'), tests.id('E1'), tests.today(), 1, 500, 500, tests.id('VB1'))$$, '22023', null, 'a village of another district is refused');
select throws_ok($$insert into chc.bookings (centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, charges) values
  (tests.id('C1'), tests.id('E3'), tests.id('A'), tests.today(), 1, 'hour', 1)$$, '23514', null, 'trigger: the implement must belong to the centre');
select is((select village_name_en from portal.chc_hires(tests.dcode(tests.id('A')), tests.id('C1')) where id = tests.id('H1')),
  (select name_en from geo.geo_units where id = tests.id('V1')), 'the hire shows the hirer''s village');
select tests.clear_authentication();
select is((select count(*) from audit.events where entity_type = 'chc.bookings' and entity_id = tests.id('H1')::text
            and after ->> 'requester_name' = '[redacted]'), 1::bigint, 'the hirer''s name is redacted in the audit log');
select tests.authenticate_as('dpm_a');
select is((select (portal.chc_overview(tests.dcode(tests.id('A'))) #>> '{hires,month,revenue}')::numeric), 2000::numeric, 'overview: revenue this month');
select is((select (portal.chc_overview(tests.dcode(tests.id('A'))) #>> '{hires,month,count}')::int), 1, 'overview: hires this month (the old hire is not counted)');
select is((select (portal.chc_overview(tests.dcode(tests.id('A'))) #>> '{equipment,not_working}')::int), 1, 'overview: one implement not working');
select is((select portal.chc_overview(tests.dcode(tests.id('A'))) #>> '{not_working_reasons,0,reason}'), 'repair_pending', 'overview: the reason is counted');
select is((select revenue_month from portal.chc_centres(tests.dcode(tests.id('A')), tests.id('C1'))), 2000::numeric, 'centre list: revenue this month');

-- Maintenance: downtime from the dates.
select tests.remember('MT1', (select saved_id from portal.chc_save_maintenance(tests.dcode(tests.id('A')), null, null,
  tests.id('C1'), tests.id('E2'), 'repair', tests.today() - 10, tests.today() - 4, null, 3500, 'Clutch plate replaced', 'Local workshop')));
select is((select downtime_days from portal.chc_maintenance(tests.dcode(tests.id('A')), tests.id('C1')) where id = tests.id('MT1')),
  6.0::numeric, 'downtime defaults to completed - started');
select throws_ok($$select saved_id from portal.chc_save_maintenance(tests.dcode(tests.id('A')), null, null, tests.id('C1'), tests.id('E2'), 'repair',
  tests.today() - 2, tests.today() - 5, null, null, 'Backwards', null)$$, '22023', null, 'work cannot end before it starts');

-- Removal with a reason, and the history.
select throws_ok($$select portal.chc_remove(tests.dcode(tests.id('A')), 'hire', tests.id('H2'), '  ')$$, '22023', null, 'removing needs a reason');
select ok(portal.chc_remove(tests.dcode(tests.id('A')), 'hire', tests.id('H2'), 'Entered twice'), 'DPM A: removes a wrong hire with a reason');
select is((select count(*) from portal.chc_hires(tests.dcode(tests.id('A')), tests.id('C1')) where id = tests.id('H2')), 0::bigint, 'the removed hire is gone from the log');
select throws_ok($$select portal.chc_remove(tests.dcode(tests.id('A')), 'centre', tests.id('C1'), 'No')$$, '22023', null, 'a centre is closed, not removed');
select is((select note from portal.chc_history(tests.dcode(tests.id('A')), tests.id('C1')) where event = 'removed' and item_id = tests.id('H2')),
  'Entered twice', 'history: the removal with its reason');
select ok(exists (select 1 from portal.chc_history(tests.dcode(tests.id('A')), tests.id('C1')) where event = 'verified' and item_type = 'centre'
  and actor_name = 'pd_a'), 'history: the PD''s verification of the centre');
select ok(exists (select 1 from portal.chc_history(tests.dcode(tests.id('A')), tests.id('C1')) where event = 'edited' and 'label' = any (fields)),
  'history: an edit lists the changed columns');
select is((select count(*) from portal.chc_history(tests.dcode(tests.id('A')), tests.id('C1')) where note like '%Test hirer%'
             or array_to_string(fields, ',') like '%Test hirer%'), 0::bigint, 'history never shows values');
select tests.authenticate_as('apm_a');
select is((select count(*) from portal.chc_history(tests.dcode(tests.id('A')), tests.id('C2'))), 0::bigint, 'APM A: no history of a centre in another mandal');
select throws_ok($$select portal.chc_remove(tests.dcode(tests.id('A')), 'equipment', tests.id('E3'), 'Not mine')$$, 'P0002', null, 'APM A: cannot remove outside own mandal');
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.chc_remove(tests.dcode(tests.id('A')), 'equipment', tests.id('E2'), 'PD removes')$$, '42501', null, 'PD A: cannot remove entries');

-- A centre that moves takes its registers along (RLS follows).
select tests.authenticate_as('dpm_a');
select lives_ok($$select tests.save_centre(tests.id('A'), tests.id('C1'), 'Centre one', tests.id('M2'))$$, 'DPM A: moves a centre to another mandal');
select is((select geo_path from chc.equipment where id = tests.id('E2')), tests.path(tests.id('M2')), 'its equipment follows');
select is((select trust_level::text from chc.centres where id = tests.id('C1')), 'reported', 'the moved centre is reported again');
select tests.authenticate_as('apm_a');
select is((select count(*) from portal.chc_equipment(tests.dcode(tests.id('A')), tests.id('C1'))), 0::bigint, 'APM A: the moved centre''s equipment left their scope');

select tests.clear_authentication();
select * from finish();
rollback;
