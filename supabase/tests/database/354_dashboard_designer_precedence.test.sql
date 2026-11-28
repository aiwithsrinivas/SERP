-- Dashboard designer: which layout a district's viewers get (DATABASE_DESIGN §14.1.5, portal.dashboard_home): the published
-- version of the district variant beats the state template; a variant without a published version, an inactive variant
-- or another district's variant never applies; no layout at all = config.dashboard_widgets as before (the role default
-- dashboard itself is still chosen by its view permission and priority, never a role name).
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
create or replace function tests.dd_draft(p_layout uuid)
returns uuid language sql stable security definer set search_path = ''
as $$ select v.id from config.dashboard_layout_versions v where v.layout_id = p_layout and v.status = 'draft' and v.deleted_at is null $$;
create or replace function tests.dd_rv(p_version uuid)
returns integer language sql stable security definer set search_path = ''
as $$ select v.row_version from config.dashboard_layout_versions v where v.id = p_version $$;
create or replace function tests.dd_home(p_district uuid)
returns jsonb language sql stable security invoker set search_path = ''
as $$ select portal.dashboard_home(tests.dd_code(p_district)) -> 'dashboard' $$;
create or replace function tests.dd_kinds(p_dashboard jsonb)
returns text[] language sql immutable set search_path = ''
as $$ select array_agg(w ->> 'kind' order by o) from jsonb_array_elements(p_dashboard -> 'widgets') with ordinality as x(w, o) $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== before any designer change ==================================================================
select tests.authenticate_as('pd_a');
select is(tests.dd_home(tests.id('A')) #>> '{layout,scope}', 'state', 'PD A: the state template');
select is(tests.dd_home(tests.id('A')) #>> '{layout,version_no}', '1', 'version 1');
select is(tests.dd_kinds(tests.dd_home(tests.id('A'))),
          array['kpi', 'kpi', 'kpi', 'kpi', 'kpi', 'targets_board', 'livelihood_sectors', 'entrepreneur_split', 'credit_linkages', 'fnhw'],
          'the ten widgets of today, in today''s order');
select is(tests.dd_home(tests.id('A')) #>> '{widgets,0,size}', 'small', 'with their size');
select is(portal.dashboard_home(tests.dd_code(tests.id('A'))) #>> '{can,design}', 'false', 'PD A: no designer');
select tests.clear_authentication();

-- ===== a variant with only version 1 (a copy) and an open draft ===================================
select tests.authenticate_as('da_a');
select is(portal.dashboard_home(tests.dd_code(tests.id('A'))) #>> '{can,design}', 'true', 'DA A: may open the designer');
select isnt(portal.dashboard_design_create_variant(tests.dd_code(tests.id('A')), 'district_overview'), null, 'variant of A');
select isnt(portal.dashboard_design_add_widget(tests.dd_code(tests.id('A')), tests.dd_draft(tests.dd_variant(tests.id('A'))), 'text_note', 'large', null, null,
              null, null, null, 'Review', null, 'Monthly review on the 5th.', 'ప్రతి నెల 5న సమీక్ష.'), null, 'a note in the draft');
select tests.clear_authentication();

select tests.authenticate_as('pd_a');
select is(tests.dd_home(tests.id('A')) #>> '{layout,scope}', 'district', 'PD A: the variant (version 1, a copy)');
select is(tests.dd_kinds(tests.dd_home(tests.id('A'))), tests.dd_kinds((select jsonb_build_object('widgets', config.dashboard_widgets_json(v.id))
            from config.dashboard_layout_versions v where v.layout_id = tests.dd_state_layout() and v.status = 'published')),
          'which looks exactly like the state template');
select ok(not (tests.dd_kinds(tests.dd_home(tests.id('A'))) @> array['text_note']), 'the draft is not shown to viewers');
select tests.clear_authentication();

-- ===== publish the draft ==========================================================================
select tests.authenticate_as('da_a');
select is(portal.dashboard_design_publish(tests.dd_code(tests.id('A')), tests.dd_draft(tests.dd_variant(tests.id('A'))),
            tests.dd_rv(tests.dd_draft(tests.dd_variant(tests.id('A')))), null), 2, 'version 2 published');
select tests.clear_authentication();

select tests.authenticate_as('pd_a');
select is(tests.dd_home(tests.id('A')) #>> '{layout,version_no}', '2', 'PD A: version 2 at once');
select is((tests.dd_kinds(tests.dd_home(tests.id('A'))))[11], 'text_note', 'with the note');
select is(tests.dd_home(tests.id('A')) #>> '{widgets,10,body_te}', 'ప్రతి నెల 5న సమీక్ష.', 'in both languages');
select tests.clear_authentication();

select tests.authenticate_as('pd_b');
select is(tests.dd_home(tests.id('B')) #>> '{layout,scope}', 'state', 'PD B: still the state template (A''s variant never applies to B)');
select is(jsonb_array_length(tests.dd_home(tests.id('B')) -> 'widgets'), 10, 'ten widgets');
select tests.clear_authentication();

-- ===== a new state template version changes B, not A ==============================================
select tests.authenticate_as('state');
select isnt(portal.dashboard_design_start_draft(tests.dd_code(tests.id('B')), tests.dd_state_layout()), null, 'State Admin opens a state draft');
select lives_ok(format($$select portal.dashboard_design_remove_widget(%L, w.id) from config.dashboard_layout_widgets w
                         where w.version_id = %L and w.kind = 'fnhw'$$, tests.dd_code(tests.id('B')), tests.dd_draft(tests.dd_state_layout())),
                'removes the FNHW table');
select is(portal.dashboard_design_publish(tests.dd_code(tests.id('B')), tests.dd_draft(tests.dd_state_layout()),
            tests.dd_rv(tests.dd_draft(tests.dd_state_layout())), 'Without FNHW'), 2, 'state template version 2');
select tests.clear_authentication();

select tests.authenticate_as('pd_b');
select is(jsonb_array_length(tests.dd_home(tests.id('B')) -> 'widgets'), 9, 'PD B: the new state template (nine widgets)');
select is(tests.dd_home(tests.id('B')) #>> '{layout,version_no}', '2', 'its version 2');
select tests.clear_authentication();
select tests.authenticate_as('pd_a');
select is(jsonb_array_length(tests.dd_home(tests.id('A')) -> 'widgets'), 11, 'PD A: the district variant still wins (eleven widgets)');
select tests.clear_authentication();

-- ===== an inactive variant falls back to the state template =======================================
update config.dashboard_layouts set record_status = 'inactive' where id = tests.dd_variant(tests.id('A'));
select tests.authenticate_as('pd_a');
select is(tests.dd_home(tests.id('A')) #>> '{layout,scope}', 'state', 'PD A: inactive variant -> state template');
select tests.clear_authentication();

-- ===== no layout at all: config.dashboard_widgets as before =======================================
update config.dashboard_layouts set deleted_at = now() where dashboard_id = (select id from config.dashboards where key = 'district_overview');
select tests.authenticate_as('pd_a');
select is(tests.dd_home(tests.id('A')) -> 'layout', 'null'::jsonb, 'PD A: no layout');
select is(jsonb_array_length(tests.dd_home(tests.id('A')) -> 'widgets'), 10, 'the configured widgets as before');
select tests.clear_authentication();

-- ===== the dashboard is still chosen by permission =================================================
select tests.authenticate_as('dpm_a');
select is(tests.dd_home(tests.id('A')), 'null'::jsonb, 'DPM A: no home dashboard (no dashboard.district.view), whatever the layouts');
select tests.clear_authentication();

select * from finish();
rollback;
