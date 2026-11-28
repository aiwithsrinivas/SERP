-- Dashboard designer: versions (DATABASE_DESIGN §14.1.5). A variant starts with version 1 = a published copy of the state
-- template and draft 2; widgets change only in a draft; publishing supersedes the version before; published and
-- superseded versions never change; a discarded draft's number is not reused; a restore copies an earlier version into
-- a new published one; every step is audited.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.dd_code(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.dd_variant(p_district uuid)
returns uuid language sql stable security definer set search_path = ''
as $$ select l.id from config.dashboard_layouts l join config.dashboards d on d.id = l.dashboard_id
       where d.key = 'district_overview' and l.district_id = p_district and l.deleted_at is null $$;
create or replace function tests.dd_v(p_layout uuid, p_no integer)
returns uuid language sql stable security definer set search_path = ''
as $$ select v.id from config.dashboard_layout_versions v where v.layout_id = p_layout and v.version_no = p_no $$;
create or replace function tests.dd_status(p_layout uuid, p_no integer)
returns text language sql stable security definer set search_path = ''
as $$ select v.status || case when v.deleted_at is not null then ':discarded' else '' end
        from config.dashboard_layout_versions v where v.layout_id = p_layout and v.version_no = p_no $$;
create or replace function tests.dd_rv(p_version uuid)
returns integer language sql stable security definer set search_path = ''
as $$ select v.row_version from config.dashboard_layout_versions v where v.id = p_version $$;
create or replace function tests.dd_kinds(p_version uuid)
returns text[] language sql stable security definer set search_path = ''
as $$ select array_agg(w.kind || ':' || w.size || ':' || coalesce(w.indicator_code, '') order by w.seq)
        from config.dashboard_layout_widgets w where w.version_id = p_version and w.deleted_at is null $$;
create or replace function tests.dd_first_widget(p_version uuid)
returns uuid language sql stable security definer set search_path = ''
as $$ select w.id from config.dashboard_layout_widgets w where w.version_id = p_version and w.deleted_at is null order by w.seq limit 1 $$;
grant execute on all functions in schema tests to authenticated, anon;

select tests.authenticate_as('da_a');
select isnt(portal.dashboard_design_create_variant(tests.dd_code(tests.id('A')), 'district_overview'), null, 'variant of A created');
select is(tests.dd_status(tests.dd_variant(tests.id('A')), 1), 'published', 'version 1 is published at once (no visible change)');
select is(tests.dd_status(tests.dd_variant(tests.id('A')), 2), 'draft', 'version 2 is the draft');
select is(tests.dd_kinds(tests.dd_v(tests.dd_variant(tests.id('A')), 1)), tests.dd_kinds(tests.dd_v(tests.dd_variant(tests.id('A')), 2)),
          'the draft starts as a copy of version 1');
select throws_ok(format($$select portal.dashboard_design_create_variant(%L, 'district_overview')$$, tests.dd_code(tests.id('A'))),
                 '22023', null, 'one variant per dashboard and district');
select is(portal.dashboard_design_start_draft(tests.dd_code(tests.id('A')), tests.dd_variant(tests.id('A'))), tests.dd_v(tests.dd_variant(tests.id('A')), 2),
          'start_draft opens the existing draft (one per layout)');

-- ===== a published version is fixed ===============================================================
select throws_ok(format($$update config.dashboard_layout_widgets set size = 'large' where id = %L$$, tests.dd_first_widget(tests.dd_v(tests.dd_variant(tests.id('A')), 1))),
                 '42501', null, 'a widget of a published version cannot change');
select throws_ok(format($$update config.dashboard_layout_widgets set deleted_at = now() where id = %L$$, tests.dd_first_widget(tests.dd_v(tests.dd_variant(tests.id('A')), 1))),
                 '42501', null, 'nor be removed');
select throws_ok(format($$insert into config.dashboard_layout_widgets (version_id, seq, kind, size, body_en) values (%L, 900, 'text_note', 'medium', 'x')$$,
                        tests.dd_v(tests.dd_variant(tests.id('A')), 1)), '42501', null, 'nor get a new widget');
select throws_ok(format($$select portal.dashboard_design_add_widget(%L, %L, 'text_note', null, null, null, null, null, null, null, null, 'x', null)$$,
                        tests.dd_code(tests.id('A')), tests.dd_v(tests.dd_variant(tests.id('A')), 1)), '22023', null, 'add_widget: not a draft');
select throws_ok(format($$update config.dashboard_layout_versions set change_note = 'rewritten' where id = %L$$, tests.dd_v(tests.dd_variant(tests.id('A')), 1)),
                 '42501', null, 'a published version''s note is fixed');
select throws_ok(format($$update config.dashboard_layout_versions set version_no = 7 where id = %L$$, tests.dd_v(tests.dd_variant(tests.id('A')), 2)),
                 '22023', null, 'the number of a version is fixed');
select throws_ok(format($$insert into config.dashboard_layout_versions (layout_id, status) values (%L, 'published')$$, tests.dd_variant(tests.id('A'))),
                 '22023', null, 'a version starts as a draft');

-- ===== edit the draft, publish ====================================================================
select isnt(portal.dashboard_design_add_widget(tests.dd_code(tests.id('A')), tests.dd_v(tests.dd_variant(tests.id('A')), 2), 'text_note', null, null, null,
              null, null, null, 'Note', 'గమనిక', 'District review on Friday', null), null, 'a note is added to the draft');
select is((tests.dd_kinds(tests.dd_v(tests.dd_variant(tests.id('A')), 2)))[11], 'text_note:medium:', 'at the end, at the kind''s default size');
select is(portal.dashboard_design_move_widget(tests.dd_code(tests.id('A')),
            (select w.id from config.dashboard_layout_widgets w where w.version_id = tests.dd_v(tests.dd_variant(tests.id('A')), 2) and w.kind = 'text_note'), 'up'),
          100, 'moved up one place (swapped with the FNHW table)');
select is((tests.dd_kinds(tests.dd_v(tests.dd_variant(tests.id('A')), 2)))[10:11], array['text_note:medium:', 'fnhw:large:fnhw.total_registered'], 'new order');
select is(portal.dashboard_design_move_widget(tests.dd_code(tests.id('A')), tests.dd_first_widget(tests.dd_v(tests.dd_variant(tests.id('A')), 2)), 'up'),
          10, 'the first widget stays first');
select throws_ok(format($$select portal.dashboard_design_publish(%L, %L, %s, null)$$, tests.dd_code(tests.id('A')), tests.dd_v(tests.dd_variant(tests.id('A')), 2),
                        tests.dd_rv(tests.dd_v(tests.dd_variant(tests.id('A')), 2)) + 5), '40001', null, 'publish with a stale row version: 40001');
select is(portal.dashboard_design_publish(tests.dd_code(tests.id('A')), tests.dd_v(tests.dd_variant(tests.id('A')), 2),
            tests.dd_rv(tests.dd_v(tests.dd_variant(tests.id('A')), 2)), 'Added a note'), 2, 'version 2 published');
select is(tests.dd_status(tests.dd_variant(tests.id('A')), 1), 'superseded', 'version 1 superseded');
select is((select published_by from config.dashboard_layout_versions where id = tests.dd_v(tests.dd_variant(tests.id('A')), 2)), tests.uid('da_a'),
          'published_by from the session');
select throws_ok(format($$update config.dashboard_layout_versions set status = 'published' where id = %L$$, tests.dd_v(tests.dd_variant(tests.id('A')), 1)),
                 '22023', null, 'a superseded version cannot be published again directly');
select throws_ok(format($$update config.dashboard_layout_versions set status = 'draft' where id = %L$$, tests.dd_v(tests.dd_variant(tests.id('A')), 2)),
                 '22023', null, 'a published version cannot go back to draft');
select throws_ok(format($$update config.dashboard_layout_versions set deleted_at = now() where id = %L$$, tests.dd_v(tests.dd_variant(tests.id('A')), 2)),
                 '42501', null, 'a published version cannot be discarded');

-- ===== discard a draft; numbers are not reused ===================================================
select isnt(portal.dashboard_design_start_draft(tests.dd_code(tests.id('A')), tests.dd_variant(tests.id('A'))), null, 'a new draft opens');
select is(tests.dd_status(tests.dd_variant(tests.id('A')), 3), 'draft', 'as version 3');
select throws_ok(format($$select portal.dashboard_design_restore(%L, %L)$$, tests.dd_code(tests.id('A')), tests.dd_v(tests.dd_variant(tests.id('A')), 1)),
                 '22023', null, 'restore refused while a draft is open');
select lives_ok(format($$select portal.dashboard_design_discard(%L, %L, %s)$$, tests.dd_code(tests.id('A')), tests.dd_v(tests.dd_variant(tests.id('A')), 3),
                       tests.dd_rv(tests.dd_v(tests.dd_variant(tests.id('A')), 3))), 'draft 3 discarded');
select is(tests.dd_status(tests.dd_variant(tests.id('A')), 3), 'draft:discarded', 'kept, marked discarded');
select throws_ok(format($$select portal.dashboard_design_add_widget(%L, %L, 'text_note', null, null, null, null, null, null, null, null, 'x', null)$$,
                        tests.dd_code(tests.id('A')), tests.dd_v(tests.dd_variant(tests.id('A')), 3)), 'P0002', null, 'a discarded draft takes no widget');

-- ===== restore version 1 ==========================================================================
select throws_ok(format($$select portal.dashboard_design_restore(%L, %L)$$, tests.dd_code(tests.id('A')), tests.dd_v(tests.dd_variant(tests.id('A')), 2)),
                 '22023', null, 'the current version is not "restored"');
select is(portal.dashboard_design_restore(tests.dd_code(tests.id('A')), tests.dd_v(tests.dd_variant(tests.id('A')), 1)), 4, 'restoring version 1 publishes version 4');
select is(tests.dd_status(tests.dd_variant(tests.id('A')), 4), 'published', 'version 4 published');
select is(tests.dd_status(tests.dd_variant(tests.id('A')), 2), 'superseded', 'version 2 superseded');
select is(tests.dd_kinds(tests.dd_v(tests.dd_variant(tests.id('A')), 4)), tests.dd_kinds(tests.dd_v(tests.dd_variant(tests.id('A')), 1)),
          'version 4 has exactly the widgets of version 1');
select is((select based_on_version_id from config.dashboard_layout_versions where id = tests.dd_v(tests.dd_variant(tests.id('A')), 4)),
          tests.dd_v(tests.dd_variant(tests.id('A')), 1), 'and names it as its origin');
select is((select count(*) from config.dashboard_layout_versions where layout_id = tests.dd_variant(tests.id('A'))), 4::bigint,
          'history is never rewritten: four versions');
select is(jsonb_array_length(portal.dashboard_design_layout(tests.dd_code(tests.id('A')), tests.dd_variant(tests.id('A'))) -> 'versions'), 3,
          'the history lists the three live versions (the discarded draft is left out)');
select tests.clear_authentication();

-- ===== an empty draft is not published ===========================================================
select tests.authenticate_as('state');
select throws_ok(format($$select portal.dashboard_design_start_draft(%L, %L)$$, tests.dd_code(tests.id('B')), tests.dd_variant(tests.id('A'))),
                 'P0002', null, 'a layout is opened from its own district''s screens only');
select isnt(portal.dashboard_design_start_draft(tests.dd_code(tests.id('A')), tests.dd_variant(tests.id('A'))), null, 'State Admin opens draft 5 of A');
select lives_ok(format($$select portal.dashboard_design_remove_widget(%L, w.id) from config.dashboard_layout_widgets w where w.version_id = %L and w.deleted_at is null$$,
                       tests.dd_code(tests.id('A')), tests.dd_v(tests.dd_variant(tests.id('A')), 5)), 'every widget removed from the draft');
select throws_ok(format($$select portal.dashboard_design_publish(%L, %L, %s, null)$$, tests.dd_code(tests.id('A')), tests.dd_v(tests.dd_variant(tests.id('A')), 5),
                        tests.dd_rv(tests.dd_v(tests.dd_variant(tests.id('A')), 5))), '22023', null, 'an empty draft is not published');
select tests.clear_authentication();

-- ===== audited ===================================================================================
select ok((select count(*) from audit.events where entity_type = 'config.dashboard_layout_versions' and district_id = tests.id('A')) >= 8,
          'version steps are in the audit log with their district');
select ok((select count(*) from audit.events where entity_type = 'config.dashboard_layout_widgets' and actor_user_id = tests.uid('da_a')) >= 20,
          'widget changes are in the audit log with the actor');

select * from finish();
rollback;
