-- Dashboard designer (DATABASE_DESIGN §14.1.5; migrations 20261201400000 / 20261201400100): structure, the seeded
-- version 1, and the RLS matrix role x district x action over config.dashboard_layouts / _versions / _widgets and the
-- portal.dashboard_design_* functions. No district literal: pilots come from the configuration (tests.pilot).
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.dd_code(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.dd_state_layout()
returns uuid language sql stable security definer set search_path = ''
as $$ select l.id from config.dashboard_layouts l join config.dashboards d on d.id = l.dashboard_id
       where d.key = 'district_overview' and l.district_id is null and l.deleted_at is null $$;
create or replace function tests.dd_variant(p_district uuid)
returns uuid language sql stable security definer set search_path = ''
as $$ select l.id from config.dashboard_layouts l join config.dashboards d on d.id = l.dashboard_id
       where d.key = 'district_overview' and l.district_id = p_district and l.deleted_at is null $$;
create or replace function tests.dd_version(p_layout uuid, p_status text)
returns uuid language sql stable security definer set search_path = ''
as $$ select v.id from config.dashboard_layout_versions v where v.layout_id = p_layout and v.status = p_status and v.deleted_at is null $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== structure ==================================================================================
select has_table('config', 'dashboard_widget_kinds', 'widget catalogue exists');
select has_table('config', 'dashboard_layouts', 'layouts exist');
select has_table('config', 'dashboard_layout_versions', 'layout versions exist');
select has_table('config', 'dashboard_layout_widgets', 'layout widgets exist');
select is((select bool_and(c.relrowsecurity) from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'config' and c.relname in ('dashboard_widget_kinds', 'dashboard_layouts', 'dashboard_layout_versions', 'dashboard_layout_widgets')),
          true, 'RLS on every designer table');
select is((select count(*) from pg_policies where schemaname = 'config' and tablename like 'dashboard\_layout%' and cmd = 'DELETE'), 0::bigint,
          'no delete policy (removals are soft)');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'dashboard\_design\_%'), 14::bigint, 'fourteen portal.dashboard_design_* functions');
select is((select bool_or(p.prosecdef) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'dashboard\_design\_%'), false, 'every designer function is security invoker');
select is((select prosecdef from pg_proc where oid = 'portal.dashboard_home(text)'::regprocedure), false, 'dashboard_home stays security invoker');
select is((select array_agg(code order by sort_order) from config.dashboard_widget_kinds),
          array['kpi', 'targets_board', 'livelihood_sectors', 'entrepreneur_split', 'credit_linkages', 'fnhw', 'indicator_table', 'text_note'],
          'the widget catalogue: today''s six kinds, a table of indicators and a text note');
select is((select count(*) from config.dashboard_widget_kinds where name_te is null), 0::bigint, 'every kind has a Telugu name');
select is((select count(*) from iam.permissions where code = 'dashboard.layout.manage'), 1::bigint, 'permission dashboard.layout.manage is seeded');
select is((select array_agg(r.key order by r.key) from iam.role_permissions rp join iam.roles r on r.id = rp.role_id
            where rp.permission_code = 'dashboard.layout.manage' and rp.deleted_at is null and r.district_id is null),
          array['district_admin', 'state_admin'], 'held by the District Admin and State Admin templates');

-- ===== version 1 = the District overview as configured ============================================
select isnt(tests.dd_state_layout(), null, 'the District overview has a state template');
select is((select count(*) from config.dashboard_layout_versions where layout_id = tests.dd_state_layout()), 1::bigint, 'one version');
select is((select status || ':' || version_no from config.dashboard_layout_versions where layout_id = tests.dd_state_layout()), 'published:1',
          'version 1, published');
select is((select array_agg(w.kind || '|' || coalesce(w.indicator_code, '') || '|' || coalesce(w.programme_code, '') order by w.seq)
             from config.dashboard_layout_widgets w where w.version_id = tests.dd_version(tests.dd_state_layout(), 'published')),
          (select array_agg(w.kind || '|' || coalesce(w.indicator_code, '') || '|' || coalesce(w.programme_code, '') order by w.seq)
             from config.dashboard_widgets w join config.dashboards d on d.id = w.dashboard_id where d.key = 'district_overview'),
          'its widgets are config.dashboard_widgets in the same order');
select is((select array_agg(distinct w.kind || ':' || w.size order by w.kind || ':' || w.size)
             from config.dashboard_layout_widgets w where w.version_id = tests.dd_version(tests.dd_state_layout(), 'published')),
          array['credit_linkages:large', 'entrepreneur_split:large', 'fnhw:large', 'kpi:small', 'livelihood_sectors:large', 'targets_board:large'],
          'at the default sizes: KPI tiles small, tables full width (today''s look)');
select is(config.dashboard_seed_layouts(), 0, 'the layout seed is insert-if-missing');
select is((select count(*) from config.dashboard_layouts l join config.dashboards d on d.id = l.dashboard_id where d.placement = 'page'), 0::bigint,
          'section pages (placement page) have no layout');

-- ===== the District Admin of A ====================================================================
select tests.authenticate_as('da_a');
select is((select count(*) from portal.dashboard_design_overview(tests.dd_code(tests.id('A')))), 2::bigint, 'DA A: state template + district row');
select is((select can_edit from portal.dashboard_design_overview(tests.dd_code(tests.id('A'))) where scope = 'state'), false,
          'DA A: the state template is read-only');
select is((select can_edit from portal.dashboard_design_overview(tests.dd_code(tests.id('A'))) where scope = 'district'), true,
          'DA A: may start the district variant');
select is((select in_use from portal.dashboard_design_overview(tests.dd_code(tests.id('A'))) where scope = 'state'), true,
          'DA A: viewers see the state template now');
select throws_ok(format($$select portal.dashboard_design_start_draft(%L, %L)$$, tests.dd_code(tests.id('A')), tests.dd_state_layout()),
                 '42501', null, 'DA A: cannot open a draft of the state template');
select throws_ok(format($$insert into config.dashboard_layouts (dashboard_id, district_id) select id, null from config.dashboards where key = 'district_overview'$$),
                 '42501', null, 'DA A: RLS refuses a state template row');
select isnt(portal.dashboard_design_create_variant(tests.dd_code(tests.id('A')), 'district_overview'), null, 'DA A: creates the variant of A');
select is((select count(*) from config.dashboard_layout_versions where layout_id = tests.dd_variant(tests.id('A')) and status = 'draft'), 1::bigint,
          'DA A: sees its draft');
select throws_ok(format($$select portal.dashboard_design_overview(%L)$$, tests.dd_code(tests.id('B'))), '42501', null, 'DA A: B refused');
select throws_ok(format($$select portal.dashboard_design_create_variant(%L, 'district_overview')$$, tests.dd_code(tests.id('B'))),
                 '42501', null, 'DA A: cannot create a variant of B');
select tests.clear_authentication();

-- ===== readers ====================================================================================
select tests.authenticate_as('pd_a');
select throws_ok(format($$select * from portal.dashboard_design_overview(%L)$$, tests.dd_code(tests.id('A'))), '42501', null,
                 'PD A: no designer (no dashboard.layout.manage)');
select is((select count(*) from config.dashboard_layout_widgets where version_id = tests.dd_version(tests.dd_state_layout(), 'published')), 10::bigint,
          'PD A: reads the published state template (the home is drawn from it)');
select is((select count(*) from config.dashboard_layout_versions where layout_id = tests.dd_variant(tests.id('A')) and status = 'published'), 1::bigint,
          'PD A: reads the published variant of A');
select is((select count(*) from config.dashboard_layout_versions where layout_id = tests.dd_variant(tests.id('A')) and status = 'draft'), 0::bigint,
          'PD A: never a draft');
select is((select count(*) from config.dashboard_layout_widgets where version_id = tests.dd_version(tests.dd_variant(tests.id('A')), 'draft')), 0::bigint,
          'PD A: nor its widgets');
select throws_ok(format($$insert into config.dashboard_layout_widgets (version_id, seq, kind, size, body_en) values (%L, 500, 'text_note', 'medium', 'x')$$,
                        tests.dd_version(tests.dd_variant(tests.id('A')), 'draft')), '42501', null, 'PD A: RLS refuses a widget');
select tests.clear_authentication();

select tests.authenticate_as('dpm_a');
select throws_ok(format($$select portal.dashboard_design_create_variant(%L, 'district_overview')$$, tests.dd_code(tests.id('A'))), '42501', null,
                 'DPM A: cannot design');
select throws_ok(format($$select portal.dashboard_design_add_widget(%L, %L, 'text_note', null, null, null, null, null, null, null, null, 'x', null)$$,
                        tests.dd_code(tests.id('A')), tests.dd_version(tests.dd_variant(tests.id('A')), 'draft')), '42501', null,
                 'DPM A: cannot add a widget to the draft');
select is((select count(*) from config.dashboard_layout_versions where layout_id = tests.dd_variant(tests.id('A')) and status = 'draft'), 0::bigint,
          'DPM A: does not see the draft');
select tests.clear_authentication();

select tests.authenticate_as('crp_a');
select is((select count(*) from config.dashboard_layout_widgets where version_id = tests.dd_version(tests.dd_state_layout(), 'published')), 10::bigint,
          'CRP A (member): reads the published state template');
select tests.clear_authentication();

select tests.authenticate_as('pd_b');
select is((select count(*) from config.dashboard_layout_versions where layout_id = tests.dd_variant(tests.id('A'))), 0::bigint,
          'PD B: nothing of A''s variant, not even the published version');
select is((select count(*) from config.dashboard_layouts where district_id = tests.id('A')), 0::bigint, 'PD B: not A''s layout row');
select tests.clear_authentication();

select tests.authenticate_as('da_b');
select is((select count(*) from config.dashboard_layout_versions where layout_id = tests.dd_variant(tests.id('A'))), 0::bigint,
          'DA B: nothing of A''s variant');
select throws_ok(format($$select portal.dashboard_design_start_draft(%L, %L)$$, tests.dd_code(tests.id('B')), tests.dd_variant(tests.id('A'))),
                 'P0002', null, 'DA B: A''s layout is not found from B');
select tests.clear_authentication();

-- ===== state level ================================================================================
select tests.authenticate_as('state');
select is((select bool_and(can_edit) from portal.dashboard_design_overview(tests.dd_code(tests.id('B')))), true,
          'State Admin: may change the state template and B''s variant');
select isnt(portal.dashboard_design_start_draft(tests.dd_code(tests.id('B')), tests.dd_state_layout()), null, 'State Admin: opens a draft of the state template');
select is((select count(*) from config.dashboard_layout_versions where layout_id = tests.dd_variant(tests.id('A')) and status = 'draft'), 1::bigint,
          'State Admin: sees A''s draft (state scope)');
select tests.clear_authentication();

select tests.authenticate_as('super');
select is((select count(*) from config.dashboard_layout_versions where status = 'draft'), 2::bigint, 'Super Admin: sees every draft');
select tests.clear_authentication();

select tests.authenticate_as('nobody');
select is((select count(*) from config.dashboard_layout_widgets), 0::bigint, 'no assignment: nothing');
select throws_ok(format($$select * from portal.dashboard_design_overview(%L)$$, tests.dd_code(tests.id('A'))), '42501', null, 'no assignment: refused');
select tests.clear_authentication();

select * from finish();
rollback;
