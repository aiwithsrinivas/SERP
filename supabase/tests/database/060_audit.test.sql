-- Audit trail: the generic trigger writes insert/update/delete rows with actor, district and a diff;
-- housekeeping-only updates are not logged; audit.events is append-only and not readable by users.
begin;
select no_plan();
select tests.setup_cast();

create temporary table audit_mark on commit drop as select now() as t0;

-- Insert by a signed-in user is attributed to them.
select tests.authenticate_as('state');
insert into geo.geo_units (district_id, level, parent_id, code, name_en, source_system)
values (tests.id('A'), 'habitation', tests.id('V1'), 'h_audit', 'Audit habitation', 'manual');
select tests.clear_authentication();

select is(
  (select count(*) from audit.events where entity_type = 'geo.geo_units' and action = 'insert'
      and after ->> 'code' = 'h_audit'),
  1::bigint, 'insert writes one audit event');
select is(
  (select actor_user_id from audit.events where entity_type = 'geo.geo_units' and action = 'insert' and after ->> 'code' = 'h_audit'),
  tests.uid('state'), 'the actor is the signed-in user (auth.uid())');
select is(
  (select district_id from audit.events where entity_type = 'geo.geo_units' and action = 'insert' and after ->> 'code' = 'h_audit'),
  tests.id('A'), 'the event carries the row''s district');
select ok(
  (select 'state_admin' = any (actor_role_keys) from audit.events where entity_type = 'geo.geo_units' and action = 'insert' and after ->> 'code' = 'h_audit'),
  'the actor''s role keys are recorded');
select is(
  (select created_by from geo.geo_units where code = 'h_audit'), tests.uid('state'),
  'created_by comes from the session, not the client');

-- Update logs only the changed columns.
select tests.authenticate_as('state');
update geo.geo_units set name_te = 'ఆడిట్' where code = 'h_audit';
select tests.clear_authentication();
select is(
  (select after from audit.events where entity_type = 'geo.geo_units' and action = 'update' and entity_id = (select id::text from geo.geo_units where code = 'h_audit')),
  '{"name_te": "ఆడిట్"}'::jsonb, 'update logs only the changed column (after)');
select is(
  (select before from audit.events where entity_type = 'geo.geo_units' and action = 'update' and entity_id = (select id::text from geo.geo_units where code = 'h_audit')),
  '{"name_te": null}'::jsonb, 'update logs the previous value (before)');
select is((select row_version from geo.geo_units where code = 'h_audit'), 2, 'row_version increments on update');
select is((select updated_by from geo.geo_units where code = 'h_audit'), tests.uid('state'), 'updated_by comes from the session');

-- A no-op update writes nothing.
update geo.geo_units set name_te = name_te where code = 'h_audit';
select is(
  (select count(*) from audit.events where entity_type = 'geo.geo_units' and action = 'update' and entity_id = (select id::text from geo.geo_units where code = 'h_audit')),
  1::bigint, 'a no-op update is not logged');

-- Delete (system purge) logs the full row.
delete from core.district_modules where district_id = tests.id('A');
insert into core.district_modules (district_id, module_key) values (tests.id('A'), 'audit');
delete from core.district_modules where district_id = tests.id('A') and module_key = 'audit';
select is(
  (select count(*) from audit.events where entity_type = 'core.district_modules' and action = 'delete' and before ->> 'module_key' = 'audit'
      and at >= (select t0 from audit_mark)),
  1::bigint, 'delete logs the removed row');

-- Composite keys and tables without a district.
select is(
  (select count(*) from audit.events where entity_type = 'iam.user_assignments' and action = 'insert'
      and entity_id = tests.id('assignment:pd_a')::text),
  1::bigint, 'assignments are audited (role grants)');
select ok(
  exists (select 1 from audit.events where entity_type = 'iam.role_permissions' and entity_id like '%:geo.unit.read'),
  'composite keys are recorded as "role_id:permission_code"');

-- Append-only.
select throws_ok($$update audit.events set action = 'tampered'$$, '42501', null, 'audit events cannot be updated');
select throws_ok($$delete from audit.events$$, '42501', null, 'audit events cannot be deleted');

-- Not readable by API roles; log_event for app-level actions.
select tests.authenticate_as('super');
select throws_ok($$select count(*) from audit.events$$, '42501', null, 'even the Super Admin reads audit only through RPCs');
select lives_ok($$select audit.log_event('export', 'geo.geo_units', null, tests.id('A'), '{"rows": 10}'::jsonb)$$, 'signed-in user can log an app-level event');
select throws_ok($$select audit.log_event('update', 'geo.geo_units')$$, '22023', null, 'row-change actions cannot be forged through log_event');
select tests.authenticate_anon();
select throws_ok($$select audit.log_event('export', 'x')$$, '42501', null, 'anon cannot write audit events');
select tests.clear_authentication();
select is(
  (select actor_user_id from audit.events where action = 'export' and entity_type = 'geo.geo_units' and at >= (select t0 from audit_mark)),
  tests.uid('super'), 'log_event records the caller as actor');

-- Seeds were audited as system changes (no actor).
select ok(
  exists (select 1 from audit.events where entity_type = 'core.districts' and action = 'insert' and actor_user_id is null),
  'seeded rows are audited with a null (system) actor');

select * from finish();
rollback;
