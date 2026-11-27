-- Field app slice 1 (DATABASE_DESIGN §8; MOBILE_ARCHITECTURE §3, §6.2-§6.4): field.sync_log and the portal.fieldapp_*
-- functions as a role x district x action matrix. Writing: only holders of fieldapp.use, only as themselves, only in a
-- district where they hold it; the log is append-only. Reading: own rows; fieldapp.sync.monitor inside the holder's
-- geography (APM: own mandal; PD, DPM, District Admin: the district; State Admin and Super Admin: any district); never
-- across districts. The monitor lists phones and the field users who never synced; the stale threshold is a setting
-- (platform default, district override, allowed values only). Capabilities detect installed functions by name.
-- No district, mandal or role literal: pilots and units come from configuration (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

select tests.create_user('crp2_a');  select tests.assign('crp2_a', 'crp', tests.id('A'), tests.id('V2'));
select tests.create_user('crp3_a');  select tests.assign('crp3_a', 'crp', tests.id('A'), tests.id('V1'));
select tests.create_user('ifc_a');   select tests.assign('ifc_a', 'ifc_anchor', tests.id('A'), tests.id('M1'));
select tests.create_user('crp_b');   select tests.assign('crp_b', 'crp', tests.id('B'), tests.id('VB1'));
select tests.create_user('dpm_b');   select tests.assign('dpm_b', 'dpm', tests.id('B'));
select tests.create_user('mod_a');   select tests.assign('mod_a', 'module_admin', tests.id('A'));
select tests.create_user('dc_a');    select tests.assign('dc_a', 'district_coordinator', tests.id('A'), tests.id('M1'));

create or replace function tests.fa_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.fa_dev(p_n integer)
returns uuid language sql immutable set search_path = ''
as $$ select ('00000000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid $$;
-- Security invoker wrappers: they run as the role under test.
create or replace function tests.fa_log(p_district uuid, p_device uuid, p_entries jsonb)
returns integer language sql volatile set search_path = ''
as $$ select portal.fieldapp_log_sync(tests.fa_dcode(p_district), p_device, '1.0.0', p_entries) $$;
create or replace function tests.fa_item(p_status text, p_message text default null)
returns jsonb language sql volatile set search_path = ''
as $$ select jsonb_build_object('kind', 'proj_event', 'client_uuid', gen_random_uuid(), 'status', p_status, 'message', p_message,
                                'queued_at', '2026-11-30T08:00:00+05:30', 'attempts', 1) $$;
create or replace function tests.fa_run(p_pending integer default 0, p_attention integer default 0)
returns jsonb language sql immutable set search_path = ''
as $$ select jsonb_build_object('kind', 'sync_run', 'status', 'applied',
                                'details', jsonb_build_object('pushed', 1, 'failed', 0, 'pending', p_pending, 'attention', p_attention)) $$;
create or replace function tests.fa_seen(p_device uuid)
returns bigint language sql stable set search_path = ''
as $$ select count(*) from field.sync_log where device_id = p_device $$;
create or replace function tests.fa_monitor(p_district uuid)
returns setof record language sql stable set search_path = ''
as $$ select user_id, device_id, stale, field_staff from portal.fieldapp_sync_monitor(tests.fa_dcode(p_district)) $$;
create or replace function tests.fa_monitor_has(p_district uuid, p_user uuid, p_device uuid)
returns boolean language sql stable set search_path = ''
as $$ select exists (select 1 from portal.fieldapp_sync_monitor(tests.fa_dcode(p_district)) m
                      where m.user_id = p_user and m.device_id is not distinct from p_device) $$;
create or replace function tests.fa_monitor_stale(p_district uuid, p_device uuid)
returns boolean language sql stable set search_path = ''
as $$ select m.stale from portal.fieldapp_sync_monitor(tests.fa_dcode(p_district)) m where m.device_id = p_device $$;
create or replace function tests.fa_caps(p_district uuid, p_functions jsonb)
returns jsonb language sql stable set search_path = ''
as $$ select portal.fieldapp_capabilities(tests.fa_dcode(p_district), p_functions) $$;
create or replace function tests.fa_owner_row(p_device uuid)
returns field.sync_log language sql stable security definer set search_path = ''
as $$ select * from field.sync_log where device_id = p_device order by received_at desc limit 1 $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== structure =================================================================================
select has_table('field', 'sync_log', 'field.sync_log exists');
select ok((select relrowsecurity from pg_class where oid = 'field.sync_log'::regclass), 'RLS is enabled on field.sync_log');
select policies_are('field', 'sync_log', array['sync_log_select', 'sync_log_insert'], 'select and insert policies only (append-only)');
select ok(not has_table_privilege('authenticated', 'field.sync_log', 'UPDATE'), 'signed-in users hold no UPDATE on the log');
select ok(not has_table_privilege('authenticated', 'field.sync_log', 'DELETE'), 'nor DELETE');
select ok(not has_table_privilege('anon', 'field.sync_log', 'SELECT'), 'anon holds nothing');
select ok(obj_description('field.sync_log'::regclass, 'pg_class') is not null, 'the table is commented');
select is((select count(*)::int from information_schema.columns c where c.table_schema = 'field' and c.table_name = 'sync_log'
            and col_description('field.sync_log'::regclass, c.ordinal_position::int) is null), 0, 'every column is commented');
select ok(exists (select 1 from pg_trigger where tgrelid = 'field.sync_log'::regclass and tgname = 'sync_log_90_audit'), 'audit trigger');
select ok(exists (select 1 from pg_trigger where tgrelid = 'field.sync_log'::regclass and tgname = 'sync_log_05_geo_path'), 'geo_path trigger');
select is(core.setting('field.sync.stale_hours', null), '24'::jsonb, 'the stale-sync threshold is seeded: platform default 24 h');

-- ===== writing ===================================================================================
select tests.authenticate_as('crp_a');
select is(tests.fa_log(tests.id('A'), tests.fa_dev(1),
  jsonb_build_array(tests.fa_item('applied'), tests.fa_item('duplicate'), tests.fa_item('conflict', 'events: stages are recorded in order'),
                    tests.fa_run(0, 1))), 4, 'CRP A logs one sync of their phone: three items and the run');
select is(tests.fa_seen(tests.fa_dev(1)), 4::bigint, 'and reads their own rows back');
select is((tests.fa_owner_row(tests.fa_dev(1))).user_id, tests.uid('crp_a'), 'rows carry the session user');
select is((tests.fa_owner_row(tests.fa_dev(1))).geo_unit_id, tests.id('V1'), 'and the user''s working place (their village)');
select is((tests.fa_owner_row(tests.fa_dev(1))).source_system, 'field_app', 'source field_app');
select ok((tests.fa_owner_row(tests.fa_dev(1))).received_at > now() - interval '1 minute', 'received_at is the server time');
select is((select details from field.sync_log where device_id = tests.fa_dev(1) and kind = 'sync_run'),
  '{"pushed": 1, "failed": 0, "pending": 0, "attention": 1}'::jsonb, 'the run keeps the phone''s counts (numbers only)');
select is((select server_message from field.sync_log where device_id = tests.fa_dev(1) and status = 'conflict'),
  'events: stages are recorded in order', 'a conflict keeps the server message');
select lives_ok($$insert into field.sync_log (district_id, geo_unit_id, user_id, device_id, kind, client_uuid, status)
  values (tests.id('A'), tests.id('V1'), tests.uid('crp2_a'), tests.fa_dev(2), 'proj_event', gen_random_uuid(), 'applied')$$,
  'a direct insert naming another user ...');
select is((tests.fa_owner_row(tests.fa_dev(2))).user_id, tests.uid('crp_a'), '... is stamped with the session user (no forging)');
select throws_ok($$update field.sync_log set status = 'applied' where device_id = tests.fa_dev(1)$$, '42501', null, 'the log is never changed');
select throws_ok($$delete from field.sync_log where device_id = tests.fa_dev(1)$$, '42501', null, 'nor deleted');
select throws_ok($$select tests.fa_log(tests.id('B'), tests.fa_dev(1), jsonb_build_array(tests.fa_run()))$$, '42501', null,
  'CRP A cannot log a sync in district B');
select throws_ok($$select tests.fa_log(tests.id('A'), tests.fa_dev(1), jsonb_build_array(tests.fa_item('bogus')))$$, '23514', null,
  'an unknown status is refused');
select throws_ok($$select tests.fa_log(tests.id('A'), tests.fa_dev(1), jsonb_build_array(jsonb_build_object('kind', 'proj_event', 'status', 'applied')))$$,
  '23514', null, 'an item without its client_uuid is refused');
select throws_ok($$select tests.fa_log(tests.id('A'), tests.fa_dev(1), '[]'::jsonb)$$, '22023', null, 'an empty sync is refused');
select throws_ok($$select tests.fa_log(tests.id('A'), tests.fa_dev(1), (select jsonb_agg(tests.fa_item('applied')) from generate_series(1, 61)))$$,
  '22023', null, 'more than 60 entries are refused');
select throws_ok($$select portal.fieldapp_log_sync(tests.fa_dcode(tests.id('A')), null, null, jsonb_build_array(tests.fa_run()))$$,
  '22023', null, 'a sync without a device id is refused');

select tests.authenticate_as('crp2_a');
select lives_ok($$select tests.fa_log(tests.id('A'), tests.fa_dev(3), jsonb_build_array(tests.fa_item('applied'), tests.fa_run()))$$,
  'CRP A2 (other mandal) logs their phone');
select is(tests.fa_seen(tests.fa_dev(1)), 0::bigint, 'and does not see CRP A''s rows');
select tests.authenticate_as('ifc_a');
select lives_ok($$select tests.fa_log(tests.id('A'), tests.fa_dev(4), jsonb_build_array(tests.fa_run()))$$, 'IFC Anchor logs');
select tests.authenticate_as('crp_b');
select lives_ok($$select tests.fa_log(tests.id('B'), tests.fa_dev(5), jsonb_build_array(tests.fa_item('rejected', 'no permission'), tests.fa_run()))$$,
  'CRP B logs in district B');
select throws_ok($$select tests.fa_log(tests.id('A'), tests.fa_dev(5), jsonb_build_array(tests.fa_run()))$$, '42501', null,
  'but not in district A');
select tests.authenticate_as('dpm_a');
select lives_ok($$select tests.fa_log(tests.id('A'), tests.fa_dev(6), jsonb_build_array(tests.fa_run()))$$, 'DPM A may preview the app and log');

-- Roles without fieldapp.use (ROLE_PERMISSION_MATRIX §3: partners, module admins, content editors) and inactive accounts.
select tests.authenticate_as('partner_a');
select throws_ok($$select tests.fa_log(tests.id('A'), tests.fa_dev(7), jsonb_build_array(tests.fa_run()))$$, '42501', null, 'partner: no field app');
select tests.authenticate_as('mod_a');
select throws_ok($$select tests.fa_log(tests.id('A'), tests.fa_dev(7), jsonb_build_array(tests.fa_run()))$$, '42501', null, 'module admin: no field app');
select tests.authenticate_as('ce_a');
select throws_ok($$select tests.fa_log(tests.id('A'), tests.fa_dev(7), jsonb_build_array(tests.fa_run()))$$, '42501', null, 'content editor: no field app');
select tests.authenticate_as('suspended_a');
select throws_ok($$select tests.fa_log(tests.id('A'), tests.fa_dev(7), jsonb_build_array(tests.fa_run()))$$, '42501', null, 'suspended account: nothing');
select tests.authenticate_as('ended_a');
select throws_ok($$select tests.fa_log(tests.id('A'), tests.fa_dev(7), jsonb_build_array(tests.fa_run()))$$, '42501', null, 'ended assignment: nothing');

-- ===== reading: own rows, geography, district =====================================================
select tests.authenticate_as('apm_a');
select is(tests.fa_seen(tests.fa_dev(1)), 4::bigint, 'APM A (mandal M1) sees the phone of the CRP in their mandal');
select is(tests.fa_seen(tests.fa_dev(3)), 0::bigint, 'but not the phone of the CRP in mandal M2');
select tests.authenticate_as('dc_a');
select is(tests.fa_seen(tests.fa_dev(1)), 0::bigint, 'District Coordinator (no fieldapp.sync.monitor) sees no other phone');
select tests.authenticate_as('dpm_a');
select is(tests.fa_seen(tests.fa_dev(1)) + tests.fa_seen(tests.fa_dev(3)), 6::bigint, 'DPM A sees every phone of district A');
select is(tests.fa_seen(tests.fa_dev(5)), 0::bigint, 'but none of district B');
select tests.authenticate_as('pd_a');
select is(tests.fa_seen(tests.fa_dev(3)), 2::bigint, 'PD A sees the district');
select tests.authenticate_as('da_a');
select is(tests.fa_seen(tests.fa_dev(3)), 2::bigint, 'District Admin A sees the district');
select tests.authenticate_as('pd_b');
select is(tests.fa_seen(tests.fa_dev(1)), 0::bigint, 'PD B sees nothing of district A');
select is(tests.fa_seen(tests.fa_dev(5)), 2::bigint, 'and their own district''s phones');
select tests.authenticate_as('state');
select is(tests.fa_seen(tests.fa_dev(1)) + tests.fa_seen(tests.fa_dev(5)), 6::bigint, 'State Admin sees every district');
select tests.authenticate_as('super');
select is(tests.fa_seen(tests.fa_dev(3)), 2::bigint, 'Super Admin sees everything');
select tests.authenticate_as('ce_a');
select is(tests.fa_seen(tests.fa_dev(1)), 0::bigint, 'content editor sees nothing');
select tests.authenticate_as('nobody');
select is(tests.fa_seen(tests.fa_dev(1)), 0::bigint, 'a user without an assignment sees nothing');

-- ===== device log ================================================================================
select tests.authenticate_as('crp_a');
select is((select count(*) from portal.fieldapp_device_log(tests.fa_dcode(tests.id('A')), tests.fa_dev(1), 3)), 3::bigint,
  'the device log is limited and newest first');
select tests.authenticate_as('crp2_a');
select is((select count(*) from portal.fieldapp_device_log(tests.fa_dcode(tests.id('A')), tests.fa_dev(1), null)), 0::bigint,
  'another CRP reads nothing of that phone');

-- ===== sync monitor ==============================================================================
select tests.authenticate_as('apm_a');
select ok(tests.fa_monitor_has(tests.id('A'), tests.uid('crp_a'), tests.fa_dev(1)), 'APM A: the monitor lists the CRP''s phone in their mandal');
select ok(not tests.fa_monitor_has(tests.id('A'), tests.uid('crp2_a'), tests.fa_dev(3)), 'not the phone in mandal M2');
select ok(tests.fa_monitor_has(tests.id('A'), tests.uid('crp3_a'), null), 'a CRP of their mandal who never synced is listed (no device)');
select ok(not tests.fa_monitor_has(tests.id('A'), tests.uid('crp2_a'), null), 'one of mandal M2 is not');
select is((select m.last_attention from portal.fieldapp_sync_monitor(tests.fa_dcode(tests.id('A'))) m where m.device_id = tests.fa_dev(1)), 1,
  'the phone''s own count of items needing attention at its last sync');
select is((select m.conflicts_7d from portal.fieldapp_sync_monitor(tests.fa_dcode(tests.id('A'))) m where m.device_id = tests.fa_dev(1)), 1::bigint,
  'and the conflicts logged in the last 7 days');
select is((select m.place_name_en from portal.fieldapp_sync_monitor(tests.fa_dcode(tests.id('A'))) m where m.device_id = tests.fa_dev(1)),
  (select g.name_en from geo.geo_units g where g.id = tests.id('V1')), 'with the working place');
select ok(not tests.fa_monitor_stale(tests.id('A'), tests.fa_dev(1)), 'a phone synced just now is not stale');
select is((select jsonb_array_length(m.recent) from portal.fieldapp_sync_monitor(tests.fa_dcode(tests.id('A'))) m where m.device_id = tests.fa_dev(1)), 4,
  'the recent log rows (up to five) come with the row');
select tests.authenticate_as('dpm_a');
select ok(tests.fa_monitor_has(tests.id('A'), tests.uid('crp2_a'), tests.fa_dev(3)), 'DPM A: every phone of the district');
select ok(tests.fa_monitor_has(tests.id('A'), tests.uid('dpm_a'), tests.fa_dev(6)), 'including a supervisor''s preview phone');
select ok(not tests.fa_monitor_has(tests.id('A'), tests.uid('apm_a'), null), 'a supervisor who never opened the app is not "never synced"');
select ok(tests.fa_monitor_has(tests.id('A'), tests.uid('dc_a'), null), 'a District Coordinator (app user, no monitor right) who never synced is');
select ok(not tests.fa_monitor_has(tests.id('A'), tests.uid('crp_b'), tests.fa_dev(5)), 'nothing of district B');
select throws_ok($$select * from tests.fa_monitor(tests.id('B')) as m(user_id uuid, device_id uuid, stale boolean, field_staff boolean)$$, '42501', null,
  'DPM A cannot open district B''s monitor');
select tests.authenticate_as('crp_a');
select throws_ok($$select * from tests.fa_monitor(tests.id('A')) as m(user_id uuid, device_id uuid, stale boolean, field_staff boolean)$$, '42501', null,
  'CRP: no sync monitor');
select tests.authenticate_as('dc_a');
select throws_ok($$select * from tests.fa_monitor(tests.id('A')) as m(user_id uuid, device_id uuid, stale boolean, field_staff boolean)$$, '42501', null,
  'District Coordinator: no sync monitor');
select tests.authenticate_as('mod_a');
select throws_ok($$select * from tests.fa_monitor(tests.id('A')) as m(user_id uuid, device_id uuid, stale boolean, field_staff boolean)$$, '42501', null,
  'Module Admin: no sync monitor');
select tests.authenticate_as('state');
select ok(tests.fa_monitor_has(tests.id('B'), tests.uid('crp_b'), tests.fa_dev(5)), 'State Admin opens any district''s monitor');

-- ===== stale threshold: platform default, district override, allowed values =======================
select tests.clear_authentication();
insert into field.sync_log (district_id, geo_unit_id, user_id, device_id, kind, status, received_at)
values (tests.id('A'), tests.id('V2'), tests.uid('crp2_a'), tests.fa_dev(8), 'sync_run', 'applied', now() - interval '30 hours');
select tests.authenticate_as('dpm_a');
select ok(tests.fa_monitor_stale(tests.id('A'), tests.fa_dev(8)), 'a phone last synced 30 h ago is stale at the 24 h default');
select is(portal.fieldapp_settings(tests.fa_dcode(tests.id('A'))) ->> 'source', 'platform', 'the threshold comes from the platform default');
select tests.clear_authentication();
insert into core.settings (key, district_id, value) values ('field.sync.stale_hours', tests.id('A'), '48');
select tests.authenticate_as('dpm_a');
select ok(not tests.fa_monitor_stale(tests.id('A'), tests.fa_dev(8)), 'with the district override 48 h it is not');
select is((portal.fieldapp_settings(tests.fa_dcode(tests.id('A'))) ->> 'stale_hours')::int, 48, 'the district value wins');
select is(portal.fieldapp_settings(tests.fa_dcode(tests.id('A'))) ->> 'source', 'district', 'and says so');
select tests.authenticate_as('dpm_b');
select is((portal.fieldapp_settings(tests.fa_dcode(tests.id('B'))) ->> 'stale_hours')::int, 24, 'district B keeps the platform default');
select tests.clear_authentication();
select throws_ok($$insert into core.settings (key, district_id, value) values ('field.sync.stale_hours', tests.id('B'), '36')$$, '22023', null,
  'a value other than 12, 24, 48, 72 or 168 hours is refused by the database');
select throws_ok($$update core.settings set value = '"24"' where key = 'field.sync.stale_hours' and district_id is null$$, '22023', null,
  'and so is a text value');
select tests.authenticate_as('pd_a');
select lives_ok($$update core.settings set value = '72' where key = 'field.sync.stale_hours' and district_id = tests.id('A')$$,
  'PD A changes the district value (delegated settings.write:field.sync.stale_hours, OPEN_DECISIONS #316) ...');
select is((portal.fieldapp_settings(tests.fa_dcode(tests.id('A'))) ->> 'stale_hours')::int, 72,
  '... and the new value applies (the settings registry validates it: 12, 24, 48, 72 or 168)');

-- ===== capabilities (feature detection) ===========================================================
select tests.authenticate_as('crp_a');
select is(tests.fa_caps(tests.id('A'), '["proj_record_event", "fieldapp_no_such_function"]') -> 'functions',
  '{"proj_record_event": true, "fieldapp_no_such_function": false}'::jsonb, 'installed functions are detected by name, missing ones are false');
select is((tests.fa_caps(tests.id('A'), null) ->> 'can_use')::boolean, true, 'CRP may use the field app');
select is((tests.fa_caps(tests.id('A'), null) ->> 'can_monitor')::boolean, false, 'but not the monitor');
select is((tests.fa_caps(tests.id('A'), null) ->> 'user_id')::uuid, tests.uid('crp_a'), 'the app learns whose outbox it may send');
select is((tests.fa_caps(tests.id('A'), null) ->> 'stale_hours')::int, 72, 'and the district threshold');
select throws_ok('select tests.fa_caps(tests.id(''B''), null)', '42501', null, 'not in another district (it is not even visible)');
select throws_ok($$select tests.fa_caps(tests.id('A'), '["DROP TABLE"]')$$, '22023', null, 'only lower-case function names');
select throws_ok($$select tests.fa_caps(tests.id('A'), '{"a": 1}')$$, '22023', null, 'the list is an array');
select tests.authenticate_as('apm_a');
select is((tests.fa_caps(tests.id('A'), null) ->> 'can_monitor')::boolean, true, 'APM may open the monitor (own mandal)');
select tests.authenticate_as('partner_a');
select throws_ok('select tests.fa_caps(tests.id(''A''), null)', '42501', null, 'partner: no field app (the district is not even visible)');

select * from finish();
rollback;
