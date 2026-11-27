-- IFC slice 1 (DATABASE_DESIGN §14.5.1): tables, RLS matrix role x own/other district x action through the
-- portal.ifc_* functions, APM limited to clusters of their mandal, the trust guard on achievements, plan vs achievement
-- (all and verified only), one LSC per cluster, areas, removal rules, cascade and history. Counts only: no household
-- records exist. No district, mandal or role literal (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

select tests.create_user('anchor_a'); select tests.assign('anchor_a', 'ifc_anchor', tests.id('A'), tests.id('M1'));
select tests.create_user('dc_a');     select tests.assign('dc_a', 'district_coordinator', tests.id('A'), tests.id('M1'));

create or replace function tests.dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.today()
returns date language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Kolkata')::date $$;
create or replace function tests.qstart()
returns date language sql stable set search_path = ''
as $$ select date_trunc('quarter', (now() at time zone 'Asia/Kolkata')::date)::date $$;

create or replace function tests.save_cluster(p_district uuid, p_id uuid, p_code text, p_mandal uuid, p_phase text default 'I')
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.ifc_save_cluster(tests.dcode(p_district), p_id, null, p_code, 'Cluster ' || p_code, null, p_phase,
        p_mandal, 300, 120, tests.today() - 5, 'Cluster register', null) $$;
create or replace function tests.save_line(p_district uuid, p_cluster uuid, p_activity text, p_month date, p_target numeric)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.ifc_save_plan_line(tests.dcode(p_district), null, null, p_cluster, p_activity, null, 'agri',
        'Test fund line', p_month, p_target, 'households') $$;
create or replace function tests.save_achievement(p_district uuid, p_line uuid, p_value numeric, p_date date default null)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.ifc_save_achievement(tests.dcode(p_district), null, null, p_line, coalesce(p_date, tests.today()),
        p_value, 'CRP monthly report', null) $$;
create or replace function tests.ifc_verify(p_district uuid, p_type text, p_id uuid)
returns text language sql volatile set search_path = ''
as $$ select portal.ifc_verify(tests.dcode(p_district), p_type, p_id) $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== structure ================================================================================
select has_table('ifc', 'clusters', 'ifc.clusters exists');
select has_table('ifc', 'cluster_areas', 'ifc.cluster_areas exists');
select has_table('ifc', 'plan_lines', 'ifc.plan_lines exists');
select has_table('ifc', 'achievements', 'ifc.achievements exists');
select has_table('ifc', 'lscs', 'ifc.lscs exists');
select has_table('ifc', 'lsc_services', 'ifc.lsc_services exists');
select hasnt_table('ifc', 'households', 'no household register in slice 1 (OPEN_DECISIONS #10: counts only)');
select is((select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'ifc' and c.relkind = 'r' and not c.relrowsecurity), 0::bigint, 'RLS is enabled on every ifc table');
select is((select count(*) from pg_policies where schemaname = 'ifc' and cmd in ('DELETE', 'ALL')), 0::bigint, 'no delete policy in ifc');
select is((select count(*) from pg_policies where schemaname = 'ifc'), 18::bigint, 'select, insert and update policy on each of the six tables');
select ok(not has_schema_privilege('anon', 'ifc', 'usage'), 'anon has no access to schema ifc');
select is((select count(*) from information_schema.columns where table_schema = 'ifc'
            and column_name ~ '(phone|mobile|aadhaar|aadhar|bank|account_no|ifsc)'), 0::bigint, 'no phone, Aadhaar or bank column in ifc');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'portal' and p.proname like 'ifc\_%'),
  16::bigint, 'sixteen portal.ifc_* functions');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'ifc\_%' and p.prosecdef), 0::bigint, 'every portal.ifc_* function is SECURITY INVOKER');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'ifc\_%' and has_function_privilege('anon', p.oid, 'execute')),
  0::bigint, 'anon cannot call any portal.ifc_* function');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where (n.nspname = 'ifc' or (n.nspname = 'portal' and p.proname like 'ifc\_%'))
              and not coalesce(p.proconfig, '{}') @> array['search_path=""']), 0::bigint, 'every ifc function pins search_path');
select is((select array_agg(p.proname::text order by p.proname) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'ifc' and p.prosecdef),
  array['cluster_history', 'exchange_commit', 'exchange_rollback', 'exchange_stage', 'tg_cluster_cascade', 'tg_inherit_cluster'],
  'security definer only for the history reader, the Data Exchange target functions (pgTAP 282) and the triggers');
select is((select count(*) from iam.permissions where code like 'ifc.%'), 4::bigint, 'four ifc permission codes are seeded');

-- ===== who may create =============================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('K1', tests.save_cluster(tests.id('A'), null, 'IFC-T-01', tests.id('M1')));
select tests.remember('K2', tests.save_cluster(tests.id('A'), null, 'IFC-T-02', tests.id('M2'), 'II'));
select throws_ok($$select tests.save_cluster(tests.id('A'), null, 'ifc-t-01', tests.id('M2'))$$, '23505', null, 'cluster codes are unique per district (any case)');
select throws_ok($$select tests.save_cluster(tests.id('A'), null, 'IFC-T-03', tests.id('V1'))$$, '22023', null, 'the primary area must be a mandal');
select throws_ok($$select saved_id from portal.ifc_save_cluster(tests.dcode(tests.id('A')), null, null, 'IFC-T-04', 'No date', null, 'I',
  tests.id('M1'), 300, 50, null, null, null)$$, '22023', null, 'a covered count needs its date and source');
select throws_ok($$select saved_id from portal.ifc_save_cluster(tests.dcode(tests.id('A')), null, null, 'IFC-T-05', 'Phase', null, 'IV',
  tests.id('M1'), null, null, null, null, null)$$, '22023', null, 'the phase is I, II or III');
select tests.authenticate_as('anchor_a');
select lives_ok($$select tests.save_cluster(tests.id('A'), null, 'IFC-T-06', tests.id('M1'))$$, 'IFC Anchor A: registers a cluster in own mandal');
select tests.authenticate_as('apm_a');
select throws_ok($$select tests.save_cluster(tests.id('A'), null, 'IFC-T-07', tests.id('M1'))$$, '42501', null, 'APM A: cannot register a cluster');
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.save_cluster(tests.id('A'), null, 'IFC-T-08', tests.id('M1'))$$, '42501', null, 'PD A: cannot register a cluster');
select tests.authenticate_as('da_a');
select throws_ok($$select tests.save_cluster(tests.id('A'), null, 'IFC-T-09', tests.id('M1'))$$, '42501', null, 'District Admin A: cannot register a cluster');
select tests.authenticate_as('crp_a');
select throws_ok($$select tests.save_cluster(tests.id('A'), null, 'IFC-T-10', tests.id('M1'))$$, '42501', null, 'CRP A: cannot register a cluster');
select tests.authenticate_as('da_b');
select throws_ok($$select tests.save_cluster(tests.id('A'), null, 'IFC-T-11', tests.id('M1'))$$, '42501', null, 'District Admin B: district A is not in scope');

-- ===== who sees what ==============================================================================
select tests.authenticate_as('pd_a');
select is((select count(*) from portal.ifc_clusters(tests.dcode(tests.id('A')), null)), 3::bigint, 'PD A: sees every cluster of A');
select is((select (portal.ifc_overview(tests.dcode(tests.id('A')), null) #>> '{clusters,phase_ii}')::int), 1, 'overview: clusters by phase');
select is((select (portal.ifc_overview(tests.dcode(tests.id('A')), null) #>> '{clusters,covered_households}')::int), 360, 'overview: covered households (counts)');
select is((select (portal.ifc_overview(tests.dcode(tests.id('A')), null) #>> '{lsc,not_started}')::int), 3, 'overview: clusters without an LSC count as not started');
select is((select jsonb_array_length(portal.ifc_overview(tests.dcode(tests.id('A')), null) -> 'by_mandal')), 2, 'overview: clusters in two mandals');
select tests.authenticate_as('apm_a');
select is((select array_agg(cluster_code order by cluster_code) from portal.ifc_clusters(tests.dcode(tests.id('A')), null)),
  array['IFC-T-01', 'IFC-T-06'], 'APM A: sees the clusters of own mandal only');
select tests.authenticate_as('crp_a');
select is((select count(*) from portal.ifc_clusters(tests.dcode(tests.id('A')), null)), 0::bigint, 'CRP A (village scope): a mandal-level cluster is not visible');
select tests.authenticate_as('state');
select is((select count(*) from portal.ifc_clusters(tests.dcode(tests.id('A')), null)), 3::bigint, 'State Admin: reads clusters of A');
select tests.authenticate_as('partner_a');
select is(portal.ifc_overview(tests.dcode(tests.id('A')), null), null, 'partner: no overview');
select tests.authenticate_as('pd_b');
select is((select count(*) from portal.ifc_clusters(tests.dcode(tests.id('A')), null)), 0::bigint, 'PD B: sees no cluster of A');
select tests.authenticate_anon();
select throws_ok($$select count(*) from ifc.clusters$$, '42501', null, 'anon: no access to ifc tables');

-- ===== action plan, achievements, verification ====================================================
select tests.authenticate_as('dpm_a');
select tests.remember('L1', tests.save_line(tests.id('A'), tests.id('K1'), 'Kitchen gardens', tests.qstart(), 40));
select tests.remember('L2', tests.save_line(tests.id('A'), tests.id('K1'), 'Kitchen gardens', (tests.qstart() + interval '1 month')::date, 60));
select tests.remember('L3', tests.save_line(tests.id('A'), tests.id('K2'), 'Goat units', tests.qstart(), 10));
select throws_ok($$select tests.save_line(tests.id('A'), tests.id('K1'), 'kitchen gardens', tests.qstart(), 5)$$, '23505', null, 'one line per activity x month x funding source');
select is((select period_month from ifc.plan_lines where id = (select saved_id from portal.ifc_save_plan_line(tests.dcode(tests.id('A')), tests.id('L1'), null,
  tests.id('K1'), 'Kitchen gardens', null, 'agri', 'Test fund line', tests.qstart() + 9, 40, 'households'))), tests.qstart(),
  'the month is stored as its first day');
select tests.authenticate_as('apm_a');
select tests.remember('A1', tests.save_achievement(tests.id('A'), tests.id('L1'), 30));
select throws_ok($$select tests.save_achievement(tests.id('A'), tests.id('L3'), 5)$$, 'P0002', null, 'APM A: no entries for a cluster of another mandal');
select throws_ok($$select tests.save_achievement(tests.id('A'), tests.id('L1'), 5, tests.today() + 1)$$, '22023', null, 'an achievement in the future is refused');
select throws_ok($$select saved_id from portal.ifc_save_achievement(tests.dcode(tests.id('A')), null, null, tests.id('L1'), tests.today(), 5, ' ', null)$$,
  '22023', null, 'an achievement needs its source');
select throws_ok($$select tests.save_achievement(tests.id('A'), tests.id('L1'), 0)$$, '22023', null, 'an achievement is more than zero');
select throws_ok($$select tests.ifc_verify(tests.id('A'), 'achievement', tests.id('A1'))$$, '42501', null, 'APM A: cannot verify own entry');
select tests.authenticate_as('anchor_a');
select throws_ok($$select tests.ifc_verify(tests.id('A'), 'achievement', tests.id('A1'))$$, '42501', null, 'IFC Anchor A: has no verify permission');
select tests.authenticate_as('dpm_a');
select tests.remember('A2', tests.save_achievement(tests.id('A'), tests.id('L2'), 90));
select is((select achieved from portal.ifc_plan(tests.dcode(tests.id('A')), tests.id('K1'), tests.qstart(), null) where id = tests.id('L1')),
  30::numeric, 'plan: achieved so far');
select is((select quarter_progress from portal.ifc_clusters(tests.dcode(tests.id('A')), tests.id('K1'))), 0.875::numeric,
  'progress = average of achieved / target per line, capped at 100% (30/40 and 90/60 -> 0.75 and 1)');
select is((select quarter_progress_verified from portal.ifc_clusters(tests.dcode(tests.id('A')), tests.id('K1'))), 0::numeric,
  'verified progress stays 0 until entries are verified');
select is(tests.ifc_verify(tests.id('A'), 'achievement', tests.id('A1')), 'verified', 'DPM A: verifies the APM''s entry');
select tests.authenticate_as('pd_a');
select is(tests.ifc_verify(tests.id('A'), 'achievement', tests.id('A2')), 'verified', 'PD A: verifies the DPM''s entry');
select is((select quarter_progress_verified from portal.ifc_clusters(tests.dcode(tests.id('A')), tests.id('K1'))), 0.875::numeric,
  'verified progress counts verified entries');
select is((select achieved_verified from portal.ifc_plan(tests.dcode(tests.id('A')), tests.id('K1'), null, null) where id = tests.id('L1')),
  30::numeric, 'plan: achieved (verified only)');
select is(((portal.ifc_overview(tests.dcode(tests.id('A')), null) -> 'progress') -> 0 ->> 'progress')::numeric, 0.875::numeric,
  'overview: plan vs achievement per cluster');
select tests.authenticate_as('apm_a');
select lives_ok($$select saved_id from portal.ifc_save_achievement(tests.dcode(tests.id('A')), tests.id('A1'), null, tests.id('L1'), tests.today(), 32,
  'CRP monthly report (corrected)', null)$$, 'APM A: corrects own verified entry');
select is((select trust_level::text from ifc.achievements where id = tests.id('A1')), 'reported', 'the correction is reported again');
select tests.authenticate_as('da_a');
select throws_ok($$select tests.ifc_verify(tests.id('A'), 'achievement', tests.id('A1'))$$, '42501', null, 'District Admin A: cannot verify');
select tests.authenticate_as('dc_a');
select throws_ok($$select tests.ifc_verify(tests.id('A'), 'achievement', tests.id('A1'))$$, '42501', null, 'District Coordinator A: cannot verify');
select lives_ok($$select tests.save_achievement(tests.id('A'), tests.id('L1'), 1)$$, 'District Coordinator A: records achievements in own mandal');

-- ===== LSC, service log, areas =====================================================================
select tests.authenticate_as('dpm_a');
select throws_ok($$select saved_id from portal.ifc_save_lsc(tests.dcode(tests.id('A')), null, null, tests.id('K1'), 'LSC one', null, 'operational',
  'inputs,advisory', tests.id('V1'), 'VO building', null)$$, '22023', null, 'an operational LSC needs its opening date');
select tests.remember('S1', (select saved_id from portal.ifc_save_lsc(tests.dcode(tests.id('A')), null, null, tests.id('K1'), 'LSC one', null,
  'premises_identified', 'advisory, inputs ,advisory', tests.id('V1'), 'VO building', null)));
select is((select services from portal.ifc_lsc(tests.dcode(tests.id('A')), tests.id('K1'))), array['advisory', 'inputs'], 'services are cleaned and de-duplicated');
select throws_ok($$select saved_id from portal.ifc_save_lsc(tests.dcode(tests.id('A')), null, null, tests.id('K1'), 'Second LSC', null, 'not_started',
  null, null, null, null)$$, '23505', null, 'one LSC per cluster');
select is((select (portal.ifc_overview(tests.dcode(tests.id('A')), null) #>> '{lsc,premises_identified}')::int), 1, 'overview: LSC by status');
select tests.remember('SV1', (select saved_id from portal.ifc_save_lsc_service(tests.dcode(tests.id('A')), null, null, tests.id('S1'), 'advisory',
  tests.today(), 25, null, 'Crop advisory meeting')));
select is((select households_served from portal.ifc_lsc(tests.dcode(tests.id('A')), tests.id('K1'))), 25::bigint, 'LSC: households served (a count)');
select tests.remember('AR1', portal.ifc_add_area(tests.dcode(tests.id('A')), tests.id('K1'), tests.id('V1')));
select throws_ok($$select portal.ifc_add_area(tests.dcode(tests.id('A')), tests.id('K1'), tests.id('V1'))$$, '23505', null, 'an area is listed once');
select throws_ok($$select portal.ifc_add_area(tests.dcode(tests.id('A')), tests.id('K1'), tests.id('VB1'))$$, '22023', null, 'an area of another district is refused');
select is((select level from portal.ifc_areas(tests.dcode(tests.id('A')), tests.id('K1'))), 'village', 'areas: the village is listed');
select is((select geo_path from ifc.cluster_areas where id = tests.id('AR1')), tests.path(tests.id('M1')), 'an area row follows the cluster''s mandal for RLS');

-- ===== removal, cascade, history ==================================================================
select throws_ok($$select portal.ifc_remove(tests.dcode(tests.id('A')), 'plan_line', tests.id('L1'), 'Wrong line')$$, '22023', null,
  'a plan line with achievements cannot be removed');
select ok(portal.ifc_remove(tests.dcode(tests.id('A')), 'area', tests.id('AR1'), 'Village belongs to another cluster'), 'DPM A: removes an area with a reason');
select is((select count(*) from portal.ifc_areas(tests.dcode(tests.id('A')), tests.id('K1'))), 0::bigint, 'the removed area is gone');
select is((select note from portal.ifc_history(tests.dcode(tests.id('A')), tests.id('K1')) where event = 'removed'), 'Village belongs to another cluster',
  'history: removal with its reason');
select ok(exists (select 1 from portal.ifc_history(tests.dcode(tests.id('A')), tests.id('K1')) where event = 'verified' and item_type = 'achievement'),
  'history: verifications');
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.ifc_remove(tests.dcode(tests.id('A')), 'achievement', tests.id('A1'), 'PD removes')$$, '42501', null, 'PD A: cannot remove entries');
select tests.authenticate_as('dpm_a');
select lives_ok($$select saved_id from portal.ifc_save_cluster(tests.dcode(tests.id('A')), tests.id('K1'), null, 'IFC-T-01', 'Cluster IFC-T-01', null, 'I',
  tests.id('M2'), 300, 120, tests.today() - 5, 'Cluster register', null)$$, 'DPM A: moves a cluster to another primary mandal');
select is((select count(*) from ifc.achievements where cluster_id = tests.id('K1') and geo_path = tests.path(tests.id('M2'))),
  (select count(*) from ifc.achievements where cluster_id = tests.id('K1')), 'every achievement follows');
select is((select geo_path from ifc.lsc_services where id = tests.id('SV1')), tests.path(tests.id('M2')), 'the service log follows');
select tests.authenticate_as('apm_a');
select is((select count(*) from portal.ifc_achievements(tests.dcode(tests.id('A')), tests.id('K1'))), 0::bigint, 'APM A: the moved cluster left their scope');
select is((select count(*) from portal.ifc_history(tests.dcode(tests.id('A')), tests.id('K1'))), 0::bigint, 'APM A: and its history');

select tests.clear_authentication();
select * from finish();
rollback;
