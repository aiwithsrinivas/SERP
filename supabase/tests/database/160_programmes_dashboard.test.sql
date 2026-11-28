-- PD dashboard slice 1 (DATABASE_DESIGN §14.1.1): config.indicators, config.dashboards(+widgets), proj.programmes,
-- proj.aggregate_reports and the portal.dashboard_* / portal.aggregate_* functions. Structure; the SERP reference load
-- (State + the second pilot only, never the first); RLS matrix role x own/other district x action (read, create,
-- verify, change); trust ladder and separation of duties in the guard; the role default dashboard chosen by permission;
-- which figure a tile shows (precedence, alternatives, drill-through id). No district, mandal or role literal in
-- assertions: pilots and users come from configuration (tests.setup_cast), counts of the reference load from the seed.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.fig_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;

create or replace function tests.fig_rv(p_id uuid)
returns integer language sql stable security definer set search_path = ''
as $$ select r.row_version from proj.aggregate_reports r where r.id = p_id $$;

create or replace function tests.fig_row(p_id uuid)
returns proj.aggregate_reports language sql stable security definer set search_path = ''
as $$ select r from proj.aggregate_reports r where r.id = p_id $$;

create or replace function tests.ref_id(p_district uuid, p_indicator text, p_programme text default null)
returns uuid language sql stable security definer set search_path = ''
as $$
  select r.id from proj.aggregate_reports r left join proj.programmes p on p.id = r.programme_id
   where r.district_id is not distinct from p_district and r.indicator_code = p_indicator
     and p.code is not distinct from p_programme and r.trust_level = 'reference'
   order by r.source_system limit 1
$$;

-- Security invoker wrappers: they run as the role under test.
create or replace function tests.fig_create(p_district uuid, p_indicator text, p_programme text, p_sector text,
                                            p_value numeric, p_target numeric, p_achieved numeric,
                                            p_as_of date default current_date, p_note text default 'DRDA MIS export (test)')
returns uuid language sql volatile set search_path = ''
as $$
  select portal.aggregate_create(tests.fig_dcode(p_district), p_indicator, p_programme, p_sector, p_value, p_target,
                                 p_achieved, p_as_of, 'Test period', p_note, null)
$$;
create or replace function tests.fig_verify(p_district uuid, p_id uuid)
returns text language sql volatile set search_path = ''
as $$ select portal.aggregate_verify(tests.fig_dcode(p_district), p_id, tests.fig_rv(p_id)) $$;
create or replace function tests.visible(p_district uuid)
returns bigint language sql stable set search_path = ''
as $$ select count(*) from proj.aggregate_reports r where r.district_id is not distinct from p_district $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== structure ================================================================================
select has_table('config', 'indicators', 'config.indicators exists');
select has_table('config', 'dashboards', 'config.dashboards exists');
select has_table('config', 'dashboard_widgets', 'config.dashboard_widgets exists');
select has_table('proj', 'programmes', 'proj.programmes exists');
select has_table('proj', 'aggregate_reports', 'proj.aggregate_reports exists');
select is(
  (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('config', 'proj') and c.relkind = 'r' and not c.relrowsecurity),
  0::bigint, 'RLS is enabled on every config / proj table');
select is(
  (select count(*) from pg_policies where schemaname in ('config', 'proj') and cmd in ('DELETE', 'ALL')),
  0::bigint, 'no DELETE (or ALL) policy: deletes are soft');
select is(
  (select count(*) from (select c.relname, p.cmd from pg_class c join pg_namespace n on n.oid = c.relnamespace
                           cross join (values ('SELECT'), ('INSERT'), ('UPDATE')) as p(cmd)
                          where n.nspname in ('config', 'proj') and c.relkind = 'r'
                            and not exists (select 1 from pg_policies x where x.schemaname = n.nspname and x.tablename = c.relname
                                              and x.cmd = p.cmd and 'authenticated' = any (x.roles))) m),
  0::bigint, 'every config / proj table has select, insert and update policies for authenticated');
select is(
  (select count(*) from information_schema.role_table_grants
    where table_schema in ('config', 'proj') and grantee = 'anon'),
  0::bigint, 'anon has no privilege on any config / proj table');
select is(
  (select count(*) from information_schema.role_table_grants
    where table_schema in ('config', 'proj') and grantee = 'authenticated' and privilege_type in ('DELETE', 'TRUNCATE')),
  0::bigint, 'authenticated has no DELETE or TRUNCATE');
select is(
  (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('config', 'proj') and c.relkind = 'r'
      and not exists (select 1 from pg_trigger t join pg_proc p on p.oid = t.tgfoid
                       where t.tgrelid = c.oid and p.proname = 'tg_row_change')),
  0::bigint, 'every config / proj table has the audit trigger');
select ok(exists (select 1 from pg_trigger t join pg_proc p on p.oid = t.tgfoid
                   where t.tgrelid = 'proj.aggregate_reports'::regclass and p.proname = 'tg_set_geo_path'),
  'proj.aggregate_reports has the geo_path trigger');
select is(
  (select count(*) from pg_attribute a join pg_class c on c.oid = a.attrelid join pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('config', 'proj') and c.relkind = 'r' and a.attnum > 0 and not a.attisdropped
      and col_description(c.oid, a.attnum) is null),
  0::bigint, 'every config / proj column has COMMENT ON');
select ok(not (select attnotnull from pg_attribute where attrelid = 'proj.aggregate_reports'::regclass and attname = 'district_id'),
  'aggregate_reports.district_id is nullable (null = state-wide figure)');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'portal' and (p.proname like 'dashboard\_%' or p.proname like 'aggregate\_%')
      and p.proname not like 'dashboard\_design\_%'), -- the designer's own functions are counted in 350
  11::bigint, 'eleven portal.dashboard_* / aggregate_* functions (three added by 20261129100000: history, correct, withdraw)');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'portal' and (p.proname like 'dashboard\_%' or p.proname like 'aggregate\_%') and p.prosecdef),
  0::bigint, 'every new portal function is SECURITY INVOKER (RLS decides every row)');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where ((n.nspname = 'portal' and (p.proname like 'dashboard\_%' or p.proname like 'aggregate\_%')) or n.nspname = 'proj')
      and not coalesce(p.proconfig, '{}') @> array['search_path=""']),
  0::bigint, 'every new function pins search_path');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'portal' and (p.proname like 'dashboard\_%' or p.proname like 'aggregate\_%')
      and has_function_privilege('anon', p.oid, 'execute')),
  0::bigint, 'anon cannot call any of them');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'portal' and (p.proname like 'dashboard\_%' or p.proname like 'aggregate\_%')
      and not has_function_privilege('authenticated', p.oid, 'execute')),
  0::bigint, 'signed-in users can call every one of them (RLS decides)');
select ok((select p.prosecdef from pg_proc p where p.oid = 'proj.tg_aggregate_guard()'::regprocedure), 'the guard trigger is security definer');
select ok(not (select p.prosecdef from pg_proc p where p.oid = 'proj.register_indicator_values(uuid)'::regprocedure),
  'register_indicator_values is security invoker (register RLS applies once plugged in)');
select is((select count(*) from proj.register_indicator_values(tests.id('A'))), 0::bigint, 'register values: none while dashboard.register_counts.enabled is off (platform default; 170_register_links tests it on)');

-- ===== seeded registries and the SERP reference load ============================================
select is((select count(*) from config.indicators where deleted_at is null), 91::bigint, '91 indicators seeded');
select ok((select bool_and(name_te is not null and definition_en is not null) from config.indicators), 'every indicator has a Telugu name and a definition');
select ok((select bool_and(target_label_en is not null and achieved_label_te is not null) from config.indicators where shape = 'pair'),
  'pair indicators have target and achieved labels');
select is((select count(*) from proj.programmes where category_code = 'strategic_target.farm'), 34::bigint, '34 farm strategic targets (data)');
select is((select count(*) from proj.programmes where category_code = 'strategic_target.nonfarm'), 17::bigint, '17 non-farm strategic targets (data)');
select is((select count(*) from proj.programmes where category_code = 'credit.fund_source'), 13::bigint, '13 credit fund lines (data)');
select is((select count(*) from config.dashboards where placement = 'home'), 1::bigint, 'one role default dashboard in slice 1');
select is((select count(*) from config.dashboards where placement = 'page'), 1::bigint, 'and one configured section page (full targets board)');
select is((select count(*) from config.dashboard_widgets w join config.dashboards d on d.id = w.dashboard_id where d.placement = 'home'), 10::bigint, 'ten widgets on it');
select is((select view_permission from config.dashboards where placement = 'home'), 'dashboard.district.view', 'chosen by a permission code, not a role');
select is(
  (select count(*) from config.dashboard_widgets w where w.indicator_code is not null
      and not exists (select 1 from config.indicators i where i.code = w.indicator_code)),
  0::bigint, 'every widget indicator is in the registry');

select is((select count(*) from proj.aggregate_reports where district_id is null), 145::bigint, 'state reference figures: 145 rows');
select is((select count(*) from proj.aggregate_reports where district_id = tests.id('B')), 98::bigint, 'second pilot reference figures: 98 rows');
select is((select count(*) from proj.aggregate_reports where district_id = tests.id('A')), 0::bigint,
  'first pilot: no reference figures (its dashboard waits for DRDA data)');
select is((select count(*) from proj.aggregate_reports where district_id is not null and district_id not in (tests.id('B'))), 0::bigint,
  'no other district gets a reference figure (Dist-X is never loaded)');
select is((select count(*) from proj.aggregate_reports where trust_level <> 'reference'), 0::bigint, 'every seeded figure is trust_level reference');
select is((select count(*) from proj.aggregate_reports where captured_on <> date '2026-11-24' or as_of <> date '2026-11-24'), 0::bigint,
  'every seeded figure is dated to the capture (24-Nov-2026)');
select is((select count(*) from proj.aggregate_reports where source_system not in ('serp_pd_dashboard', 'serp_public_site')
                                                         or source_record_id is null or length(source_note_en) < 20), 0::bigint,
  'every seeded figure carries its source system, a stable source id and a source note');
select is((select count(*) from proj.aggregate_reports where indicator_code = 'cbo.shg_count' and district_id is null), 2::bigint,
  'state SHGs: both SERP values are kept (dashboard and public site)');
select is((select count(distinct value) from proj.aggregate_reports where indicator_code = 'cbo.shg_count' and district_id is null), 2::bigint,
  'and they differ');
select is((select count(*) from proj.aggregate_reports where quality_flag = 'sources_disagree'), 8::bigint, '8 rows flagged sources_disagree');
select is((select count(*) from proj.aggregate_reports where quality_flag = 'needs_reconciliation'), 3::bigint, '3 rows flagged needs_reconciliation');
select is((select count(*) from proj.aggregate_reports r join config.indicators i on i.code = r.indicator_code where r.unit <> i.unit), 0::bigint,
  'every figure carries its indicator''s unit');
select is((select count(*) from proj.aggregate_reports r join proj.programmes p on p.id = r.programme_id
            where p.category_code = 'strategic_target.farm' and r.district_id = tests.id('B')), 34::bigint,
  'every farm strategic target has a figure for the second pilot');

-- ===== RLS matrix: read =========================================================================
select tests.authenticate_as('pd_b');
select is(tests.visible(tests.id('B')), 98::bigint, 'PD B reads B''s figures');
select is(tests.visible(null), 145::bigint, 'PD B reads the state reference figures');
select tests.authenticate_as('pd_a');
select is(tests.visible(tests.id('B')), 0::bigint, 'PD A does not read B''s figures');
select is(tests.visible(null), 145::bigint, 'PD A reads the state reference figures (context)');
select tests.authenticate_as('state');
select is(tests.visible(tests.id('B')), 98::bigint, 'State Admin reads B''s figures');
select tests.authenticate_as('super');
select is(tests.visible(tests.id('B')) + tests.visible(null), 243::bigint, 'Super Admin reads everything');
select tests.authenticate_as('dpm_a');
select is(tests.visible(tests.id('B')), 0::bigint, 'DPM A does not read B');
select tests.authenticate_as('apm_a');
select is(tests.visible(tests.id('B')), 0::bigint, 'APM A does not read B');
select tests.authenticate_as('da_b');
select is(tests.visible(tests.id('B')), 98::bigint, 'District Admin B reads B');
select tests.authenticate_as('crp_a');
select is(tests.visible(null), 0::bigint, 'CRP (no proj.aggregate.read): no figures, not even state');
select tests.authenticate_as('ce_a');
select is(tests.visible(null), 0::bigint, 'website editor: no figures');
select tests.authenticate_as('partner_a');
select is(tests.visible(null), 0::bigint, 'partner: no figures');
select tests.authenticate_as('ended_a');
select is(tests.visible(null), 0::bigint, 'ended assignment: no figures');
select tests.authenticate_as('future_a');
select is(tests.visible(null), 0::bigint, 'future assignment: no figures');
select tests.authenticate_as('suspended_a');
select is(tests.visible(null), 0::bigint, 'suspended user: no figures');
select tests.authenticate_as('nobody');
select is(tests.visible(null), 0::bigint, 'user without assignment: no figures');
select is((select count(*) from portal.dashboard_indicators()), 0::bigint, 'non-member: no indicator registry');
select tests.authenticate_as('pd_b', 'aal1');
select is(tests.visible(tests.id('B')), 98::bigint, 'PD B at aal1 still reads (two-step optional for the PD template, OPEN_DECISIONS #45)');
select tests.authenticate_anon();
select throws_ok($$select count(*) from proj.aggregate_reports$$, '42501', null, 'anon cannot read figures');
select throws_ok($$select portal.dashboard_home('x')$$, '42501', null, 'anon cannot call the dashboard');

-- ===== role default dashboard (by permission) ==================================================
select tests.authenticate_as('pd_b');
select is(portal.dashboard_home(tests.fig_dcode(tests.id('B'))) #>> '{dashboard,key}', 'district_overview', 'PD B: District overview');
select is(jsonb_array_length(portal.dashboard_home(tests.fig_dcode(tests.id('B'))) #> '{dashboard,widgets}'), 10, 'PD B: ten widgets in order');
select is(portal.dashboard_home(tests.fig_dcode(tests.id('B'))) #>> '{dashboard,widgets,0,kind}', 'kpi', 'first widget is a KPI tile');
select is(portal.dashboard_home(tests.fig_dcode(tests.id('B'))) #>> '{can,figures_verify}', 'true', 'PD B may verify');
select is(portal.dashboard_home(tests.fig_dcode(tests.id('B'))) #>> '{can,figures_create}', 'false', 'PD B may not record figures');
select is(portal.dashboard_home(tests.fig_dcode(tests.id('A'))), null, 'PD B: no home of A');
select tests.authenticate_as('pd_a');
select is(portal.dashboard_home(tests.fig_dcode(tests.id('A'))) #>> '{dashboard,key}', 'district_overview', 'PD A: the same template');
select tests.authenticate_as('state');
select is(portal.dashboard_home(tests.fig_dcode(tests.id('B'))) #>> '{dashboard,key}', 'district_overview', 'State Admin: District overview');
select tests.authenticate_as('super');
select is(portal.dashboard_home(tests.fig_dcode(tests.id('A'))) #>> '{dashboard,key}', 'district_overview', 'Super Admin: District overview');
select tests.authenticate_as('dpm_a');
select is(portal.dashboard_home(tests.fig_dcode(tests.id('A'))) -> 'dashboard', 'null'::jsonb, 'DPM A: no PD template (empty state)');
select is(portal.dashboard_home(tests.fig_dcode(tests.id('A'))) #>> '{can,figures_create}', 'true', 'DPM A may record figures');
select tests.authenticate_as('da_a');
select is(portal.dashboard_home(tests.fig_dcode(tests.id('A'))) #>> '{dashboard,key}', 'district_overview', 'District Admin A: the District overview (dashboard.district.view since 29-Nov-2026, OPEN_DECISIONS #161), to update its figures');
select tests.authenticate_as('crp_a');
select is(portal.dashboard_home(tests.fig_dcode(tests.id('A'))) -> 'dashboard', 'null'::jsonb, 'CRP: no PD template');
select is(portal.dashboard_home(tests.fig_dcode(tests.id('A'))) #>> '{can,figures_read}', 'false', 'CRP may not read figures');
select is(portal.dashboard_page(tests.fig_dcode(tests.id('A')), 'targets_page'), null, 'CRP: no targets page');
select tests.authenticate_as('dpm_a');
select is(portal.dashboard_page(tests.fig_dcode(tests.id('A')), 'targets_page') ->> 'key', 'strategic_targets',
  'DPM A: the configured targets page (a page is never a home)');
select is(portal.dashboard_page(tests.fig_dcode(tests.id('A')), 'district_overview'), null, 'a home template is not served as a page');
select is(portal.dashboard_page(tests.fig_dcode(tests.id('B')), 'targets_page'), null, 'DPM A: no page of B');

-- ===== which figure a tile shows =================================================================
select tests.authenticate_as('pd_b');
select is((select count(*) from portal.dashboard_values(tests.fig_dcode(tests.id('B'))) where scope = 'district'), 98::bigint,
  'PD B: one resolved figure per key of B');
select is((select count(*) from portal.dashboard_values(tests.fig_dcode(tests.id('B'))) where scope = 'state'), 141::bigint,
  'PD B: state keys resolved once each (4 keys have two SERP sources)');
select is((select source_system from portal.dashboard_values(tests.fig_dcode(tests.id('B'))) where scope = 'state' and indicator_code = 'cbo.shg_count'),
  'serp_pd_dashboard', 'state SHGs: the dashboard value is shown');
select is((select jsonb_array_length(alternatives) from portal.dashboard_values(tests.fig_dcode(tests.id('B'))) where scope = 'state' and indicator_code = 'cbo.shg_count'),
  1, 'and the public-site value comes with it as an alternative');
select is((select alternatives #>> '{0,source_system}' from portal.dashboard_values(tests.fig_dcode(tests.id('B'))) where scope = 'state' and indicator_code = 'cbo.shg_count'),
  'serp_public_site', 'alternative source named');
select is((select report_id from portal.dashboard_values(tests.fig_dcode(tests.id('B'))) where scope = 'district' and indicator_code = 'targets.strategic' and programme_code = 'farm.mini_dairy_units'),
  tests.ref_id(tests.id('B'), 'targets.strategic', 'farm.mini_dairy_units'), 'drill-through: the tile names its source row');
select is((select trust_level from portal.dashboard_values(tests.fig_dcode(tests.id('B'))) where scope = 'district' and indicator_code = 'cbo.shg_count'),
  'reference', 'B SHGs: reference');
select tests.authenticate_as('pd_a');
select is((select count(*) from portal.dashboard_values(tests.fig_dcode(tests.id('A'))) where scope = 'district'), 0::bigint,
  'PD A: no district figure (awaiting DRDA data)');
select is((select count(*) from portal.dashboard_values(tests.fig_dcode(tests.id('B')))), 0::bigint, 'PD A: nothing for B');
select is((select count(*) from portal.dashboard_indicators()), 91::bigint, 'members read the indicator registry');
select is((select count(*) from portal.dashboard_programmes()), 66::bigint, 'members read the programme registry');

-- ===== record a reported figure (create) =========================================================
select tests.authenticate_as('dpm_a');
select tests.remember('FIG1', tests.fig_create(tests.id('A'), 'targets.strategic', 'farm.mini_dairy_units', null, null, 40, 12));
select is((tests.fig_row(tests.id('FIG1'))).trust_level, 'reported'::core.trust_level, 'DPM A: a new figure is reported');
select is((tests.fig_row(tests.id('FIG1'))).source_system, 'portal', 'source_system portal');
select is((tests.fig_row(tests.id('FIG1'))).created_by, tests.uid('dpm_a'), 'creator from the session');
select is((tests.fig_row(tests.id('FIG1'))).unit, 'count', 'unit from the indicator');
select is((select created_by_me from portal.aggregate_reports(tests.fig_dcode(tests.id('A')), null, tests.id('FIG1'))), true, 'created_by_me for the creator');
select throws_ok($$select tests.fig_create(tests.id('B'), 'targets.strategic', 'farm.mini_dairy_units', null, null, 1, 1)$$, '42501', null,
  'DPM A cannot record a figure for B');
select throws_ok($$select tests.fig_create(tests.id('A'), 'targets.strategic', 'farm.mini_dairy_units', null, 5, null, null)$$, '22023', null,
  'shape: a pair indicator needs target and achieved');
select throws_ok($$select tests.fig_create(tests.id('A'), 'targets.strategic', null, null, null, 5, 1)$$, '22023', null,
  'dimension: a programme is required');
select throws_ok($$select tests.fig_create(tests.id('A'), 'cbo.shg_count', null, null, 10.5, null, null)$$, '22023', null, 'a count is whole');
select throws_ok($$select tests.fig_create(tests.id('A'), 'cbo.frs_registration_pct', null, null, 101, null, null)$$, '22023', null, '% at most 100');
select throws_ok($$select tests.fig_create(tests.id('A'), 'cbo.shg_count', null, null, -1, null, null)$$, '22023', null, 'no negative value');
select throws_ok($$select tests.fig_create(tests.id('A'), 'cbo.shg_count', null, null, 1, null, null, current_date + 2)$$, '22023', null, 'no future as-of date');
select throws_ok($$select tests.fig_create(tests.id('A'), 'cbo.shg_count', null, null, 1, null, null, current_date, '  ')$$, '22023', null, 'the source is required');
select throws_ok($$select tests.fig_create(tests.id('A'), 'nope.code', null, null, 1, null, null)$$, '22023', null, 'unknown indicator');
select throws_ok($$select tests.fig_create(tests.id('A'), 'targets.strategic', 'farm.nope', null, null, 1, 1)$$, '22023', null, 'unknown programme');
select throws_ok($$insert into proj.aggregate_reports (district_id, indicator_code, value, unit, as_of, captured_on, source_note_en, trust_level)
                   values (tests.id('A'), 'cbo.shg_count', 1, 'count', current_date, current_date, 'x', 'reference')$$, '42501', null,
  'guard: staff cannot insert a reference figure');
select throws_ok($$insert into proj.aggregate_reports (district_id, indicator_code, value, unit, as_of, captured_on, source_note_en, trust_level)
                   values (tests.id('A'), 'cbo.shg_count', 1, 'count', current_date, current_date, 'x', 'verified')$$, '42501', null,
  'guard: staff cannot insert a verified figure');
select throws_ok($$insert into proj.aggregate_reports (district_id, indicator_code, value, unit, as_of, captured_on, source_note_en, source_system)
                   values (tests.id('A'), 'cbo.shg_count', 1, 'count', current_date, current_date, 'x', 'serp_pd_dashboard')$$, '42501', null,
  'guard: staff cannot claim a SERP source');
select throws_ok($$insert into proj.aggregate_reports (district_id, indicator_code, value, unit, as_of, captured_on, source_note_en)
                   values (null, 'cbo.shg_count', 1, 'count', current_date, current_date, 'x')$$, '42501', null,
  'RLS: a district user cannot write a state figure');
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.fig_create(tests.id('A'), 'cbo.shg_count', null, null, 1, null, null)$$, '42501', null, 'PD A cannot record figures');
select tests.authenticate_as('apm_a');
select throws_ok($$select tests.fig_create(tests.id('A'), 'cbo.shg_count', null, null, 1, null, null)$$, '42501', null, 'APM A cannot record figures');
select tests.authenticate_as('crp_a');
select throws_ok($$select tests.fig_create(tests.id('A'), 'cbo.shg_count', null, null, 1, null, null)$$, '42501', null, 'CRP cannot record figures');
select tests.authenticate_as('da_a');
select tests.remember('FIG2', tests.fig_create(tests.id('A'), 'cbo.shg_count', null, null, 120, null, null));
select ok(tests.id('FIG2') is not null, 'District Admin A records a figure');
select tests.authenticate_as('state');
select tests.remember('FIGB', tests.fig_create(tests.id('B'), 'cbo.shg_count', null, null, 20001, null, null));
select ok(tests.id('FIGB') is not null, 'State Admin records a figure for B');
select lives_ok($$insert into proj.aggregate_reports (district_id, indicator_code, value, unit, as_of, captured_on, source_note_en)
                  values (null, 'cbo.zs_count', 28, 'count', current_date, current_date, 'State MIS (test)')$$,
  'State Admin may write a state figure');

-- ===== verify (reported -> verified), separation of duties =======================================
select tests.authenticate_as('dpm_a');
select throws_ok($$select tests.fig_verify(tests.id('A'), tests.id('FIG1'))$$, '42501', null, 'DPM A cannot verify their own figure');
select throws_ok($$update proj.aggregate_reports set trust_level = 'verified' where id = tests.id('FIG1')$$, '42501', null,
  'guard: not by a direct update either');
select tests.authenticate_as('apm_a');
select throws_ok($$select tests.fig_verify(tests.id('A'), tests.id('FIG1'))$$, '42501', null, 'APM A cannot verify (no permission / not in scope)');
select tests.authenticate_as('da_a');
select throws_ok($$select tests.fig_verify(tests.id('A'), tests.id('FIG1'))$$, '42501', null, 'District Admin A cannot verify (no proj.aggregate.verify)');
select tests.authenticate_as('pd_b');
select throws_ok($$select tests.fig_verify(tests.id('A'), tests.id('FIG1'))$$, '42501', null, 'PD B cannot verify A''s figure');
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.aggregate_verify(tests.fig_dcode(tests.id('A')), tests.id('FIG1'), 999)$$, '40001', null,
  'stale row version: someone changed it first');
select throws_ok($$update proj.aggregate_reports set value = 41 where id = tests.id('FIG1')$$, '42501', null,
  'guard: a recorded figure cannot be changed');
select throws_ok($$update proj.aggregate_reports set trust_level = 'published' where id = tests.id('FIG1')$$, '42501', null,
  'guard: only reported -> verified');
select is(tests.fig_verify(tests.id('A'), tests.id('FIG1')), 'verified', 'PD A verifies the DPM''s figure');
select is((tests.fig_row(tests.id('FIG1'))).verified_by, tests.uid('pd_a'), 'verifier from the session');
select ok((tests.fig_row(tests.id('FIG1'))).verified_at is not null, 'verified_at stamped');
select throws_ok($$select tests.fig_verify(tests.id('A'), tests.id('FIG1'))$$, '22023', null, 'a verified figure cannot be verified again');
select is((select verified_by_name from portal.aggregate_reports(tests.fig_dcode(tests.id('A')), null, tests.id('FIG1'))), 'pd_a',
  'the screen names the verifier');
select is((select count(*) from portal.dashboard_values(tests.fig_dcode(tests.id('A'))) where scope = 'district' and trust_level = 'verified'), 1::bigint,
  'PD A dashboard: the verified figure appears');
select is((select report_id from portal.dashboard_values(tests.fig_dcode(tests.id('A'))) where scope = 'district' and programme_code = 'farm.mini_dairy_units'),
  tests.id('FIG1'), 'drill-through to the verified row');
select is((select trust_level from portal.dashboard_values(tests.fig_dcode(tests.id('A'))) where scope = 'district' and indicator_code = 'cbo.shg_count'),
  'reported', 'a reported figure shows with its level until verified');

-- Reference rows are read-only, even for the Super Admin.
select tests.authenticate_as('super');
select throws_ok(format('update proj.aggregate_reports set value = 1 where id = %L', tests.ref_id(tests.id('B'), 'cbo.shg_count')), '42501', null,
  'Super Admin cannot change a reference figure');
select throws_ok(format('update proj.aggregate_reports set trust_level = %L where id = %L', 'verified', tests.ref_id(tests.id('B'), 'cbo.shg_count')), '42501', null,
  'nor verify one (reference stays reference)');
select tests.authenticate_as('pd_b');
select throws_ok($$select tests.fig_verify(tests.id('B'), tests.ref_id(tests.id('B'), 'cbo.shg_count'))$$, '22023', null, 'PD B: a reference figure is not verified here');

-- Precedence: a newer district figure (reported) is shown before the reference, with the reference as an alternative;
-- once verified it stays first.
select is((select report_id from portal.dashboard_values(tests.fig_dcode(tests.id('B'))) where scope = 'district' and indicator_code = 'cbo.shg_count'),
  tests.id('FIGB'), 'B SHGs: the newer reported figure is shown');
select is((select alternatives #>> '{0,trust_level}' from portal.dashboard_values(tests.fig_dcode(tests.id('B'))) where scope = 'district' and indicator_code = 'cbo.shg_count'),
  'reference', 'with the SERP reference as the alternative');
select is(tests.fig_verify(tests.id('B'), tests.id('FIGB')), 'verified', 'PD B verifies the State Admin''s figure');
select is((select trust_level from portal.dashboard_values(tests.fig_dcode(tests.id('B'))) where scope = 'district' and indicator_code = 'cbo.shg_count'),
  'verified', 'B SHGs: verified figure shown');

-- Platform registries: members read, only the Super Admin writes.
select tests.authenticate_as('state');
select throws_ok($$insert into config.indicators (code, category_code, name_en, unit) values ('x.y', 'cbo', 'X', 'count')$$, '42501', null,
  'State Admin cannot add an indicator yet (Super Admin only until the registry screen)');
select lives_ok($$update proj.programmes set name_te = 'పరీక్ష' where code = 'farm.dairy_units'$$, 'an update without the right is filtered out');
select is((select name_te from proj.programmes where code = 'farm.dairy_units'), null, 'and changes nothing');
select tests.authenticate_as('super');
select lives_ok($$update config.indicators set name_te = name_te || '' where code = 'cbo.shg_count'$$, 'Super Admin may change the registry');

-- ===== audit ======================================================================================
select tests.clear_authentication();
select ok(exists (select 1 from audit.events where entity_type = 'proj.aggregate_reports' and entity_id = tests.id('FIG1')::text
                                               and action = 'update' and after ->> 'trust_level' = 'verified'),
  'verification is in the audit log');
select ok(exists (select 1 from audit.events where entity_type = 'proj.aggregate_reports' and entity_id = tests.id('FIG1')::text and action = 'insert'),
  'recording is in the audit log');

select * from finish();
rollback;
