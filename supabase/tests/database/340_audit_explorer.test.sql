-- Audit explorer read surface (DATABASE_DESIGN §11.1; OPEN_DECISIONS #380-#386; migration 20261201300000_audit_explorer.sql):
-- audit.events keeps no user grant; portal.audit_* (security invoker) over audit.explore (security definer) apply
-- audit.event.read like authz.can(). The matrix role x district x action: the District Admin and PD read their own district
-- only, never another district's or a platform event; the State Admin may read every district but no platform event; the
-- Super Admin reads everything; a geography-scoped reader sees only events whose row lies inside the scope; everyone else
-- (DPM, APM, CRP, ended assignment, no assignment, anon) is refused. Filters (IST dates, module, record type, action, actor,
-- record id), keyset pagination, the event detail and the audited, capped export. Pilots come from configuration.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.au_code(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.au_today()
returns date language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Kolkata')::date $$;
-- Ids of the fixture events a caller sees in a district page (default: the last 7 IST days).
create or replace function tests.au_seen(p_district uuid, p_all boolean default false, p_days integer default 7)
returns text[] language sql volatile set search_path = ''
as $$
  select coalesce(array_agg(f.key order by f.key), '{}'::text[])
    from portal.audit_events(tests.au_code(p_district), p_all, tests.au_today() - p_days, tests.au_today(), 'test', null, null, null, null, null, 200) e
    join tests.fixture f on f.id = e.id and f.key like 'ev%'
$$;
grant execute on all functions in schema tests to authenticated, anon;

-- A reader whose audit.event.read covers one mandal only (no such role is seeded; built here as configuration).
insert into iam.roles (key, name_en, level) values ('test_geo_auditor', 'Test mandal auditor', 40);
insert into iam.role_permissions (role_id, permission_code) values (tests.role_id('test_geo_auditor'), 'audit.event.read'),
  (tests.role_id('test_geo_auditor'), 'core.district.read');
select tests.create_user('geo_auditor');
select tests.assign('geo_auditor', 'test_geo_auditor', tests.id('A'), tests.id('M1'));

-- Fixture events, written as the database owner (like the row trigger): district A without and with geography, district B,
-- a platform event without a district, and an old one in A.
insert into audit.events (id, at, actor_user_id, district_id, action, entity_type, entity_id, before, after) values
  (tests.remember('evA', gen_random_uuid()), now() - interval '5 minutes', tests.uid('dpm_a'), tests.id('A'), 'update', 'test.rows', 'rec-a',
   '{"name_en": "Old name"}', '{"name_en": "New name"}'),
  (tests.remember('evA_m1', gen_random_uuid()), now() - interval '4 minutes', null, tests.id('A'), 'insert', 'test.geo_rows', 'rec-m1',
   null, jsonb_build_object('name_en', 'Group in M1', 'geo_path', tests.path(tests.id('V1'))::text)),
  (tests.remember('evA_m2', gen_random_uuid()), now() - interval '3 minutes', null, tests.id('A'), 'insert', 'test.geo_rows', 'rec-m2',
   null, jsonb_build_object('name_en', 'Group in M2', 'geo_path', tests.path(tests.id('V2'))::text)),
  (tests.remember('evB', gen_random_uuid()), now() - interval '2 minutes', tests.uid('da_b'), tests.id('B'), 'update', 'test.rows', 'rec-b',
   '{"name_en": "B old"}', '{"name_en": "B new"}'),
  (tests.remember('evP', gen_random_uuid()), now() - interval '1 minute', tests.uid('super'), null, 'update', 'test.roles', 'rec-p',
   '{"name_en": "x"}', '{"name_en": "y"}'),
  (tests.remember('evA_other', gen_random_uuid()), now() - interval '6 minutes', null, tests.id('A'), 'update', 'other.rows', 'rec-o', null, '{"x": 2}'),
  (tests.remember('evOld', gen_random_uuid()), now() - interval '40 days', null, tests.id('A'), 'delete', 'test.rows', 'rec-old',
   '{"code": "old"}', null);

-- ===== structure =================================================================================
select has_function('portal', 'audit_events', array['text', 'boolean', 'date', 'date', 'text', 'text', 'uuid', 'text', 'timestamp with time zone', 'uuid', 'integer'],
  'portal.audit_events exists');
select has_function('portal', 'audit_event', array['text', 'boolean', 'uuid'], 'portal.audit_event exists');
select has_function('portal', 'audit_export', array['text', 'boolean', 'date', 'date', 'text', 'text', 'uuid', 'text'], 'portal.audit_export exists');
select has_function('portal', 'audit_scope', array['text'], 'portal.audit_scope exists');
select is((select prosecdef from pg_proc where oid = 'portal.audit_events(text, boolean, date, date, text, text, uuid, text, timestamptz, uuid, integer)'::regprocedure),
  false, 'portal.audit_events is security invoker');
select is((select prosecdef from pg_proc where oid = 'audit.explore(uuid, boolean, timestamptz, timestamptz, text, text, uuid, text, uuid, timestamptz, uuid, integer)'::regprocedure),
  true, 'audit.explore is the security-definer reader');
select ok(not has_table_privilege('authenticated', 'audit.events', 'select'), 'audit.events: still no select grant for signed-in users');
select ok(not has_table_privilege('anon', 'audit.events', 'select'), 'audit.events: no select grant for anon');
select ok(not has_function_privilege('anon', 'portal.audit_events(text, boolean, date, date, text, text, uuid, text, timestamptz, uuid, integer)', 'execute'),
  'anon may not call portal.audit_events');
select ok(not has_function_privilege('anon', 'audit.explore(uuid, boolean, timestamptz, timestamptz, text, text, uuid, text, uuid, timestamptz, uuid, integer)', 'execute'),
  'anon may not call audit.explore');
select ok(not exists (select 1 from unnest((select proargnames from pg_proc where oid = 'audit.explore(uuid, boolean, timestamptz, timestamptz, text, text, uuid, text, uuid, timestamptz, uuid, integer)'::regprocedure)) n
                       where n in ('ip_hash', 'user_agent')), 'the explorer never returns ip_hash or user_agent');

-- ===== the matrix: role x district ================================================================
select tests.authenticate_as('da_a');
select is(tests.au_seen(tests.id('A')), array['evA', 'evA_m1', 'evA_m2'], 'DA A: every event of district A, nothing else');
select throws_ok($$select * from portal.audit_events(tests.au_code(tests.id('B')), false, tests.au_today() - 7, tests.au_today(), null, null, null, null, null, null, 50)$$,
  '42501', null, 'DA A: district B is refused');
select throws_ok($$select * from portal.audit_events(tests.au_code(tests.id('A')), true, tests.au_today() - 7, tests.au_today(), null, null, null, null, null, null, 50)$$,
  '42501', null, 'DA A: every district at once is refused (not state-wide)');
select is((select count(*) from portal.audit_event(tests.au_code(tests.id('A')), false, tests.id('evB'))), 0::bigint, 'DA A: the detail of a B event is not found');
select is((select count(*) from portal.audit_event(tests.au_code(tests.id('A')), false, tests.id('evP'))), 0::bigint, 'DA A: the detail of a platform event is not found');
select is((select entity_id from portal.audit_event(tests.au_code(tests.id('A')), false, tests.id('evA'))), 'rec-a', 'DA A: the detail of an A event');
select is((portal.audit_scope(tests.au_code(tests.id('A'))) ->> 'district'), 'district', 'DA A: reading mode district');
select is((portal.audit_scope(tests.au_code(tests.id('A'))) ->> 'all_districts'), null, 'DA A: no cross-district mode');
select tests.clear_authentication();

select tests.authenticate_as('da_b');
select is(tests.au_seen(tests.id('B')), array['evB'], 'DA B: only the B event');
select tests.clear_authentication();

select tests.authenticate_as('pd_a');
select is(tests.au_seen(tests.id('A')), array['evA', 'evA_m1', 'evA_m2'], 'PD A (audit.event.read, ROLE_PERMISSION_MATRIX): district A events');
select throws_ok($$select * from portal.audit_events(tests.au_code(tests.id('B')), false, tests.au_today() - 7, tests.au_today(), null, null, null, null, null, null, 50)$$,
  '42501', null, 'PD A: district B is refused');
select tests.clear_authentication();

select tests.authenticate_as('state');
select is(tests.au_seen(tests.id('A')), array['evA', 'evA_m1', 'evA_m2'], 'State Admin: district A page');
select is(tests.au_seen(tests.id('B')), array['evB'], 'State Admin: district B page');
select is(tests.au_seen(tests.id('A'), true), array['evA', 'evA_m1', 'evA_m2', 'evB'], 'State Admin: every district, but no platform event');
select is((portal.audit_scope(tests.au_code(tests.id('A'))) ->> 'all_districts'), 'state', 'State Admin: cross-district mode state');
select tests.clear_authentication();

select tests.authenticate_as('super');
select is(tests.au_seen(tests.id('A'), true), array['evA', 'evA_m1', 'evA_m2', 'evB', 'evP'], 'Super Admin: everything, platform events included');
select is(tests.au_seen(tests.id('A')), array['evA', 'evA_m1', 'evA_m2'], 'Super Admin: the district page shows that district');
select is((portal.audit_scope(tests.au_code(tests.id('A'))) ->> 'all_districts'), 'platform', 'Super Admin: platform mode');
select tests.clear_authentication();

select tests.authenticate_as('geo_auditor');
select is(tests.au_seen(tests.id('A')), array['evA_m1'], 'mandal-scoped reader: only the event whose row lies in the mandal');
select is((portal.audit_scope(tests.au_code(tests.id('A'))) ->> 'district'), 'geography', 'mandal-scoped reader: geography mode');
select is((select count(*) from portal.audit_event(tests.au_code(tests.id('A')), false, tests.id('evA'))), 0::bigint,
  'mandal-scoped reader: an event without geography is hidden');
select tests.clear_authentication();

select tests.authenticate_as('dpm_a');
select throws_ok($$select * from portal.audit_events(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), null, null, null, null, null, null, 50)$$,
  '42501', null, 'DPM A: no audit.event.read');
select is((portal.audit_scope(tests.au_code(tests.id('A'))) ->> 'district'), null, 'DPM A: no reading mode');
select tests.clear_authentication();
select tests.authenticate_as('apm_a');
select throws_ok($$select * from portal.audit_events(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), null, null, null, null, null, null, 50)$$,
  '42501', null, 'APM A: refused');
select tests.clear_authentication();
select tests.authenticate_as('crp_a');
select throws_ok($$select * from portal.audit_events(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), null, null, null, null, null, null, 50)$$,
  '42501', null, 'CRP A: refused');
select tests.clear_authentication();
select tests.authenticate_as('ended_a');
select throws_ok($$select * from portal.audit_events(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), null, null, null, null, null, null, 50)$$,
  '42501', null, 'ended PD assignment: refused');
select tests.clear_authentication();
select tests.authenticate_as('nobody');
select throws_ok($$select * from portal.audit_events(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), null, null, null, null, null, null, 50)$$,
  '42501', null, 'no assignment: refused');
select throws_ok($$select * from audit.explore(tests.id('A'), false, now() - interval '1 day', now(), null, null, null, null, null, null, null, 50)$$,
  '42501', null, 'no assignment: the definer reader refuses too');
select tests.clear_authentication();

-- ===== filters, dates and pages (DA A) ===========================================================
select tests.authenticate_as('da_a');
select is(tests.au_seen(tests.id('A'), false, 60), array['evA', 'evA_m1', 'evA_m2', 'evOld'], 'a 60-day range includes the old event');
select throws_ok($$select * from portal.audit_events(tests.au_code(tests.id('A')), false, tests.au_today() - 500, tests.au_today(), null, null, null, null, null, null, 50)$$,
  '22023', null, 'a range over 400 days is refused');
select throws_ok($$select * from portal.audit_events(tests.au_code(tests.id('A')), false, tests.au_today(), tests.au_today() - 1, null, null, null, null, null, null, 50)$$,
  '22023', null, 'a range that ends before it starts is refused');
select is((select array_agg(f.key order by f.key) from portal.audit_events(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), 'other', null, null, null, null, null, 50) e
             join tests.fixture f on f.id = e.id), array['evA_other'], 'module filter (schema) other');
select is((select array_agg(f.key order by f.key) from portal.audit_events(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), 'test.rows', null, null, null, null, null, 50) e
             join tests.fixture f on f.id = e.id), array['evA'], 'record type filter test.rows');
select is((select array_agg(f.key order by f.key) from portal.audit_events(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), 'test', 'insert', null, null, null, null, 50) e
             join tests.fixture f on f.id = e.id), array['evA_m1', 'evA_m2'], 'action filter insert');
select is((select array_agg(f.key order by f.key) from portal.audit_events(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), 'test', null, tests.uid('dpm_a'), null, null, null, 50) e
             join tests.fixture f on f.id = e.id), array['evA'], 'actor filter');
select is((select array_agg(f.key order by f.key) from portal.audit_events(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), null, null, null, 'rec-m2', null, null, 50) e
             join tests.fixture f on f.id = e.id), array['evA_m2'], 'record id filter');
select throws_ok($$select * from portal.audit_events(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), 'x;drop', null, null, null, null, null, 50)$$,
  '22023', null, 'a malformed record type is refused');

-- Keyset: three pages of one, newest first, no overlap, same order as one page of three.
create temporary table au_pages (n integer, id uuid, at timestamptz) on commit drop;
grant all on au_pages to authenticated;
insert into au_pages select 1, e.id, e.at
  from portal.audit_events(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), 'test.geo_rows', null, null, null, null, null, 1) e;
insert into au_pages select 2, e.id, e.at
  from portal.audit_events(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), 'test.geo_rows', null, null, null,
                           (select at from au_pages where n = 1), (select id from au_pages where n = 1), 1) e;
insert into au_pages select 3, e.id, e.at
  from portal.audit_events(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), 'test.geo_rows', null, null, null,
                           (select at from au_pages where n = 2), (select id from au_pages where n = 2), 1) e;
select is((select array_agg(id order by n) from au_pages), array[tests.id('evA_m2'), tests.id('evA_m1')], 'keyset pages: newest first, each event once, then nothing');
select is((select count(*) from au_pages where n = 3), 0::bigint, 'the page after the last is empty');
select throws_ok($$select * from portal.audit_events(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), null, null, null, null, now(), null, 50)$$,
  '22023', null, 'a cursor needs both its time and id');

-- Actor names: shown when the caller may read the profile.
select is((select actor_name from portal.audit_event(tests.au_code(tests.id('A')), false, tests.id('evA'))), 'dpm_a', 'DA A: the actor''s name (profile in scope)');

-- ===== the export is capped and audited ==========================================================
select is((select count(*) from portal.audit_export(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), 'test', null, null, null)
            e join tests.fixture f on f.id = e.id), 3::bigint, 'DA A: the export has the three A events');
select tests.clear_authentication();
select is((select count(*) from audit.events where action = 'export' and entity_type = 'audit.events' and actor_user_id = tests.uid('da_a')
             and district_id = tests.id('A') and (after ->> 'all_districts')::boolean = false), 1::bigint, 'the export itself is in the audit log');
select is((select (after ->> 'rows')::integer >= 3 from audit.events where action = 'export' and actor_user_id = tests.uid('da_a')), true,
  'the export event records the number of rows');
insert into audit.events (district_id, action, entity_type, entity_id, after)
select tests.id('A'), 'update', 'test.bulk', 'bulk-' || g, '{"x": 1}' from generate_series(1, 105) g;
update core.settings set value = '100'::jsonb where key = 'audit.export.max_rows' and district_id is null;
select tests.authenticate_as('da_a');
select is((select count(*) from portal.audit_export(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), 'test', null, null, null)),
  100::bigint, 'the export stops at audit.export.max_rows');
select tests.clear_authentication();
select is((select (after ->> 'capped')::boolean from audit.events where action = 'export' and actor_user_id = tests.uid('da_a') and (after ->> 'cap')::integer = 100),
  true, 'a capped export is recorded as capped');
select tests.authenticate_as('dpm_a');
select throws_ok($$select * from portal.audit_export(tests.au_code(tests.id('A')), false, tests.au_today() - 7, tests.au_today(), 'test', null, null, null)$$,
  '42501', null, 'DPM A: no export');
select tests.clear_authentication();

select * from finish();
rollback;
