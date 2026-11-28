-- Dashboard designer: widget settings are checked by the database (config.dashboard_widget_problem, the widget guard)
-- against the catalogue and the live registries: allowed indicators only (shape, breakdown), programme and sub-indicator
-- rules, settings keys and values, sizes, title and note text, and the per-layout limits. The portal checks the same rules
-- with Zod first (apps/portal/test/dashboard-design.test.ts). Indicator and programme codes are registry data.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.dd_code(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.dd_draft(p_district uuid)
returns uuid language sql stable security definer set search_path = ''
as $$ select v.id from config.dashboard_layout_versions v join config.dashboard_layouts l on l.id = v.layout_id
       where l.district_id = p_district and v.status = 'draft' and v.deleted_at is null $$;
-- An indicator of the registry by shape and breakdown (no literal codes for these checks).
create or replace function tests.dd_ind(p_shape text, p_dimension text)
returns text language sql stable security definer set search_path = ''
as $$ select i.code from config.indicators i where i.shape = p_shape and i.dimension = p_dimension and i.deleted_at is null
       and i.record_status = 'active' order by i.category_code, i.sort_order, i.code limit 1 $$;
create or replace function tests.dd_ind2(p_shape text, p_dimension text)
returns text language sql stable security definer set search_path = ''
as $$ select i.code from config.indicators i where i.shape = p_shape and i.dimension = p_dimension and i.deleted_at is null
       and i.record_status = 'active' order by i.category_code, i.sort_order, i.code offset 1 limit 1 $$;
create or replace function tests.dd_prog()
returns text language sql stable security definer set search_path = ''
as $$ select p.code from proj.programmes p where p.deleted_at is null order by p.category_code, p.sort_order limit 1 $$;
create or replace function tests.dd_cat()
returns text language sql stable security definer set search_path = ''
as $$ select p.category_code from proj.programmes p where p.deleted_at is null order by p.category_code limit 1 $$;
create or replace function tests.dd_p(p_kind text, p_size text, p_ind text, p_of text, p_subs text[], p_prog text, p_settings jsonb,
                                      p_title text, p_body text)
returns text language sql stable security definer set search_path = ''
as $$ select config.dashboard_widget_problem(p_kind, p_size, p_ind, p_of, p_subs, p_prog, p_settings, p_title, null, p_body, null) $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== the check function =========================================================================
select is(tests.dd_p('kpi', 'small', tests.dd_ind('value', 'none'), null, '{}', null, '{}', null, null), null, 'a KPI over a value indicator: valid');
select is(tests.dd_p('kpi', 'small', tests.dd_ind('pair', 'none'), null, '{}', null, '{}', null, null), null, 'a KPI over a pair indicator: valid');
select is(tests.dd_p('nope', 'small', null, null, '{}', null, '{}', null, null), 'kind', 'unknown kind');
select is(tests.dd_p('targets_board', 'small', tests.dd_ind('pair', 'programme'), null, '{}', null, jsonb_build_object('programme_categories', jsonb_build_array(tests.dd_cat())), null, null),
          'size', 'a size the kind does not take');
select is(tests.dd_p('kpi', 'huge', tests.dd_ind('value', 'none'), null, '{}', null, '{}', null, null), 'size', 'not a size at all');
select is(tests.dd_p('kpi', 'small', null, null, '{}', null, '{}', null, null), 'indicator_required', 'a KPI needs an indicator');
select is(tests.dd_p('kpi', 'small', 'no.such_indicator', null, '{}', null, '{}', null, null), 'indicator_unknown', 'only registry indicators');
select is(tests.dd_p('livelihood_sectors', 'large', tests.dd_ind('value', 'none'), null, '{}', null, '{}', null, null), 'indicator_shape',
          'the sector table needs a target/achieved (pair) indicator');
select is(tests.dd_p('kpi', 'small', tests.dd_ind('pair', 'sector'), null, '{}', null, '{}', null, null), 'indicator_dimension',
          'a KPI never shows a sector breakdown');
select is(tests.dd_p('kpi', 'small', tests.dd_ind('pair', 'programme'), null, '{}', null, '{}', null, null), 'programme_required',
          'a KPI over a programme indicator names the programme');
select is(tests.dd_p('kpi', 'small', tests.dd_ind('pair', 'programme'), null, '{}', 'no.such_programme', '{}', null, null), 'programme_unknown',
          'only registry programmes');
select is(tests.dd_p('kpi', 'small', tests.dd_ind('pair', 'programme'), null, '{}', tests.dd_prog(), '{}', null, null), null, 'with its programme: valid');
select is(tests.dd_p('kpi', 'small', tests.dd_ind('value', 'none'), null, '{}', tests.dd_prog(), '{}', null, null), 'programme_not_allowed',
          'no programme on an indicator without that breakdown');
select is(tests.dd_p('kpi', 'small', tests.dd_ind('value', 'none'), tests.dd_ind2('value', 'none'), '{}', null, '{}', null, null), null,
          'a KPI with a progress denominator: valid');
select is(tests.dd_p('kpi', 'small', tests.dd_ind('value', 'none'), tests.dd_ind('pair', 'programme'), '{}', null, '{}', null, null), 'of_unknown',
          'the denominator has no breakdown');
select is(tests.dd_p('fnhw', 'large', tests.dd_ind('value', 'none'), tests.dd_ind2('value', 'none'), '{}', null, '{}', null, null), 'of_not_allowed',
          'only kinds with a progress bar take a denominator');
select is(tests.dd_p('kpi', 'small', tests.dd_ind('value', 'none'), null,
                     (select array_agg(i.code) from (select code from config.indicators where dimension = 'none' order by code limit 5) i), null, '{}', null, null),
          'sub_count', 'a KPI lists at most four smaller figures');
select is(tests.dd_p('kpi', 'small', tests.dd_ind('value', 'none'), null, array[tests.dd_ind2('value', 'none'), tests.dd_ind2('value', 'none')], null, '{}', null, null),
          'sub_duplicate', 'no figure twice');
select is(tests.dd_p('kpi', 'small', tests.dd_ind('value', 'none'), null, array['no.such_indicator'], null, '{}', null, null), 'sub_unknown',
          'sub-indicators from the registry only');
select is(tests.dd_p('fnhw', 'large', tests.dd_ind('value', 'none'), null, array[tests.dd_ind('pair', 'sector')], null, '{}', null, null), 'sub_dimension',
          'a table of indicators lists indicators without breakdown');
select is(tests.dd_p('kpi', 'small', tests.dd_ind('value', 'none'), null, '{}', null, '{"colour":"red"}', null, null), 'setting_unknown',
          'only the kind''s settings keys');
select is(tests.dd_p('targets_board', 'large', tests.dd_ind('pair', 'programme'), null, '{}', null, '{}', null, null), 'setting_required',
          'the board needs its programme categories');
select is(tests.dd_p('targets_board', 'large', tests.dd_ind('pair', 'programme'), null, '{}', null, '{"programme_categories":["no.such_category"]}', null, null),
          'setting_value', 'programme categories from the registry only');
select is(tests.dd_p('targets_board', 'large', tests.dd_ind('pair', 'programme'), null, '{}', null,
                     jsonb_build_object('programme_categories', jsonb_build_array(tests.dd_cat()), 'limit', 0), null, null), 'setting_value', 'limit 0');
select is(tests.dd_p('targets_board', 'large', tests.dd_ind('pair', 'programme'), null, '{}', null,
                     jsonb_build_object('programme_categories', jsonb_build_array(tests.dd_cat()), 'limit', 51), null, null), 'setting_value', 'limit 51');
select is(tests.dd_p('targets_board', 'large', tests.dd_ind('pair', 'programme'), null, '{}', null,
                     jsonb_build_object('programme_categories', jsonb_build_array(tests.dd_cat()), 'limit', 2.5), null, null), 'setting_value', 'limit 2.5');
select is(tests.dd_p('targets_board', 'medium', tests.dd_ind('pair', 'programme'), null, '{}', null,
                     jsonb_build_object('programme_categories', jsonb_build_array(tests.dd_cat()), 'limit', 12), null, null), null, 'a valid board');
select is(tests.dd_p('entrepreneur_split', 'large', tests.dd_ind('value', 'none'), null, '{}', null,
                     jsonb_build_object('sector_indicator', tests.dd_ind('value', 'none')), null, null), 'setting_value',
          'the sector breakdown names an indicator with breakdown sector');
select is(tests.dd_p('indicator_table', 'large', null, null, array[tests.dd_ind('value', 'none')], null, '{}', null, null), 'title_required',
          'a table of indicators has its own title');
select is(tests.dd_p('indicator_table', 'large', null, null, '{}', null, '{}', 'Mine', null), 'sub_count', 'and at least one indicator');
select is(tests.dd_p('indicator_table', 'large', tests.dd_ind('value', 'none'), null, array[tests.dd_ind2('value', 'none')], null, '{}', 'Mine', null),
          'indicator_not_allowed', 'its indicators are the rows, not a main indicator');
select is(tests.dd_p('kpi', 'small', tests.dd_ind('value', 'none'), null, '{}', null, '{}', 'My title', null), 'title_not_allowed',
          'a KPI takes its title from the registry');
select is(tests.dd_p('text_note', 'medium', null, null, '{}', null, '{}', 'Note', null), 'body_required', 'a note needs its English text');
select is(tests.dd_p('text_note', 'medium', null, null, '{}', null, '{}', null, 'Text'), null, 'a note without a title: valid');
select is(tests.dd_p('fnhw', 'large', tests.dd_ind('value', 'none'), null, '{}', null, '{}', null, 'Text'), 'body_not_allowed', 'only a note has a body');

-- A retired indicator is no longer offered or accepted.
update config.indicators set record_status = 'inactive' where code = tests.dd_ind2('value', 'none');
select is(tests.dd_p('kpi', 'small', (select code from config.indicators where record_status = 'inactive' order by updated_at desc limit 1), null, '{}', null, '{}', null, null),
          'indicator_unknown', 'an inactive indicator is refused');
update config.indicators set record_status = 'active' where record_status = 'inactive';

-- ===== through the portal functions and the guard =================================================
select tests.authenticate_as('da_a');
select isnt(portal.dashboard_design_create_variant(tests.dd_code(tests.id('A')), 'district_overview'), null, 'variant of A');
select throws_like(format($$select portal.dashboard_design_add_widget(%L, %L, 'kpi', 'small', %L, null, null, null, null, null, null, null, null)$$,
                          tests.dd_code(tests.id('A')), tests.dd_draft(tests.id('A')), tests.dd_ind('pair', 'sector')),
                   '%(indicator_dimension)%', 'add_widget refuses with the problem code');
select throws_like(format($$select portal.dashboard_design_add_widget(%L, %L, 'targets_board', null, %L, null, null, null, %L, null, null, null, null)$$,
                          tests.dd_code(tests.id('A')), tests.dd_draft(tests.id('A')), tests.dd_ind('pair', 'programme'),
                          jsonb_build_object('programme_categories', jsonb_build_array(tests.dd_cat()))),
                   '%(too_many)%', 'one strategic-targets board per layout');
select throws_like(format($$select portal.dashboard_design_add_widget(%L, %L, 'kpi', null, %L, null, '{"a":1}', null, null, null, null, null, null)$$,
                          tests.dd_code(tests.id('A')), tests.dd_draft(tests.id('A')), tests.dd_ind('value', 'none')),
                   '%(sub_unknown)%', 'sub-indicators arrive as a JSON array of codes');
select isnt(portal.dashboard_design_add_widget(tests.dd_code(tests.id('A')), tests.dd_draft(tests.id('A')), 'indicator_table', 'medium', null, null,
              jsonb_build_array(tests.dd_ind('value', 'none'), tests.dd_ind2('value', 'none')), null, null, '  Own table  ', 'పట్టిక', null, null), null,
            'a valid table of indicators is added');
select is((select title_en from config.dashboard_layout_widgets where version_id = tests.dd_draft(tests.id('A')) and kind = 'indicator_table'), 'Own table',
          'titles are trimmed');
select throws_like(format($$update config.dashboard_layout_widgets set size = 'small' where version_id = %L and kind = 'indicator_table'$$, tests.dd_draft(tests.id('A'))),
                   '%(size)%', 'the guard checks a direct update too');
select throws_ok(format($$select portal.dashboard_design_update_widget(%L, w.id, w.row_version + 1, 'large', null, null, %L, null, '{}', 'T', null, null, null)
                         from config.dashboard_layout_widgets w where w.version_id = %L and w.kind = 'indicator_table'$$,
                        tests.dd_code(tests.id('A')), jsonb_build_array(tests.dd_ind('value', 'none')), tests.dd_draft(tests.id('A'))),
                 '40001', null, 'a stale row version: 40001');
select lives_ok(format($$select portal.dashboard_design_update_widget(%L, w.id, w.row_version, 'large', null, null, %L, null, '{}', 'T', null, null, null)
                        from config.dashboard_layout_widgets w where w.version_id = %L and w.kind = 'indicator_table'$$,
                       tests.dd_code(tests.id('A')), jsonb_build_array(tests.dd_ind('value', 'none')), tests.dd_draft(tests.id('A'))),
                'update_widget: size, indicators and title changed');
-- 40 widgets at most on a version (the draft has 11 now).
select lives_ok(format($$select portal.dashboard_design_add_widget(%L, %L, 'text_note', null, null, null, null, null, null, null, null, 'n' || g, null)
                         from generate_series(1, 29) g$$, tests.dd_code(tests.id('A')), tests.dd_draft(tests.id('A'))), '29 notes: 40 widgets');
select throws_like(format($$select portal.dashboard_design_add_widget(%L, %L, 'text_note', null, null, null, null, null, null, null, null, 'one more', null)$$,
                          tests.dd_code(tests.id('A')), tests.dd_draft(tests.id('A'))), '%(too_many_widgets)%', 'the 41st is refused');
select tests.clear_authentication();

select * from finish();
rollback;
