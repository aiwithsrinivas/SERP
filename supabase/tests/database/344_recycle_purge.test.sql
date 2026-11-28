-- Permanent deletion from the recycle bin (DATABASE_DESIGN §11.2; OPEN_DECISIONS #390-#393): "Delete permanently" is the
-- Super Admin's only, with the typed confirmation, and is refused while any row still refers to the record (never a silent
-- cascade). The retention job core.recycle_purge_due(p_now) deletes rows older than recycle_bin.retention_days, children
-- first, keeps referred-to rows, and is idempotent for a fixed p_now. The schedule migration is a no-op without pg_cron
-- (PGlite). Pilots come from configuration.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.rp_code(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.rp_exists(p_table text, p_id uuid)
returns boolean language plpgsql stable security definer set search_path = ''
as $$
declare v boolean;
begin
  if p_table not in ('content.products', 'chc.equipment', 'chc.bookings') then raise exception 'rp_exists: % not allowed', p_table; end if;
  execute format('select exists (select 1 from %s t where t.id = $1)', p_table) into v using p_id;
  return v;
end;
$$;
create or replace function tests.rp_category()
returns text language sql stable security definer set search_path = ''
as $$ select core.setting('public_site.product_categories', null) -> 0 ->> 'key' $$;
create or replace function tests.rp_product(p_slug text, p_deleted_at timestamptz)
returns uuid language plpgsql volatile security definer set search_path = ''
as $$
declare v uuid;
begin
  insert into content.products (district_id, slug, category, name_en, status, source_system)
  values (tests.id('A'), p_slug, tests.rp_category(), 'Purge ' || p_slug, 'draft', 'test') returning id into v;
  if p_deleted_at is not null then update content.products set deleted_at = p_deleted_at where id = v; end if;
  return v;
end;
$$;
grant execute on all functions in schema tests to authenticated, anon;

-- A fixed clock for the job.
create temporary table rp_clock as select timestamptz '2026-12-31 21:00:00+00' as t;
grant select on rp_clock to authenticated, service_role;

-- CHC: equipment with a hire entry, both deleted long ago; a centre to hold them.
insert into chc.centres (id, district_id, geo_unit_id, name_en) values (tests.remember('pC', gen_random_uuid()), tests.id('A'), tests.id('V1'), 'Purge centre');
insert into chc.equipment (id, centre_id, district_id, equipment_type, label)
values (tests.remember('pE', gen_random_uuid()), tests.id('pC'), tests.id('A'), 'tractor', 'Purge tractor'),
       (tests.remember('pE2', gen_random_uuid()), tests.id('pC'), tests.id('A'), 'tiller', 'Purge tiller');
insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, charges)
values (tests.remember('pH', gen_random_uuid()), tests.id('pC'), tests.id('pE'), tests.id('A'), date '2026-10-01', 1, 'hour', 100),
       (tests.remember('pHlive', gen_random_uuid()), tests.id('pC'), tests.id('pE2'), tests.id('A'), date '2026-10-02', 1, 'hour', 100);
update chc.bookings set deleted_at = (select t from rp_clock) - interval '40 days' where id = tests.id('pH');
update chc.equipment set deleted_at = (select t from rp_clock) - interval '40 days' where id in (tests.id('pE'), tests.id('pE2'));

-- Products: one past the retention, one inside it, one live.
select tests.remember('pOld', tests.rp_product('purge-old', (select t from rp_clock) - interval '31 days'));
select tests.remember('pNew', tests.rp_product('purge-new', (select t from rp_clock) - interval '10 days'));
select tests.remember('pLive', tests.rp_product('purge-live', null));
select tests.remember('pManual', tests.rp_product('purge-manual', now() - interval '1 day'));

-- ===== manual purge ===============================================================================
select tests.authenticate_as('da_a');
select throws_ok($$select portal.recycle_purge(tests.rp_code(tests.id('A')), 'content.products', tests.id('pManual'), left(tests.id('pManual')::text, 8))$$,
  '42501', null, 'DA A: permanent deletion is the Super Admin''s only');
select tests.clear_authentication();
select tests.authenticate_as('state');
select throws_ok($$select portal.recycle_purge(tests.rp_code(tests.id('A')), 'content.products', tests.id('pManual'), left(tests.id('pManual')::text, 8))$$,
  '42501', null, 'State Admin: refused');
select tests.clear_authentication();

select tests.authenticate_as('super');
select throws_ok($$select portal.recycle_purge(tests.rp_code(tests.id('A')), 'content.products', tests.id('pManual'), 'wrong')$$,
  '22023', null, 'a wrong typed confirmation is refused');
select throws_ok($$select portal.recycle_purge(tests.rp_code(tests.id('A')), 'content.products', tests.id('pLive'), left(tests.id('pLive')::text, 8))$$,
  '22023', null, 'a live record cannot be purged');
select throws_ok($$select portal.recycle_purge(tests.rp_code(tests.id('B')), 'content.products', tests.id('pManual'), left(tests.id('pManual')::text, 8))$$,
  'P0002', null, 'the record must belong to the district of the page');
select throws_ok($$select portal.recycle_purge(tests.rp_code(tests.id('A')), 'chc.equipment', tests.id('pE'), left(tests.id('pE')::text, 8))$$,
  '23503', null, 'equipment with a hire entry is refused (foreign key), even though the entry is deleted too');
select ok(tests.rp_exists('chc.equipment', tests.id('pE')), 'the refused purge deleted nothing');
select ok(tests.rp_exists('chc.bookings', tests.id('pH')), 'and nothing cascaded');
select is(portal.recycle_purge(tests.rp_code(tests.id('A')), 'content.products', tests.id('pManual'), left(tests.id('pManual')::text, 8)), 'purged',
  'Super Admin: purges a deleted product with the typed confirmation');
select tests.clear_authentication();
select ok(not tests.rp_exists('content.products', tests.id('pManual')), 'the row is gone');
select ok(exists (select 1 from audit.events where action = 'recycle_purged' and entity_id = tests.id('pManual')::text and actor_user_id = tests.uid('super')),
  'the purge is in the audit log');
select ok(exists (select 1 from audit.events where action = 'delete' and entity_type = 'content.products' and entity_id = tests.id('pManual')::text
                    and before ->> 'slug' = 'purge-manual'), 'the deleted row is kept in full in the audit log');

-- ===== the retention job ==========================================================================
select tests.authenticate_as('da_a');
select throws_ok($$select core.recycle_purge_due((select t from rp_clock))$$, '42501', null, 'DA A: cannot run the purge job');
select tests.clear_authentication();
select ok(not has_function_privilege('anon', 'core.recycle_purge_due(timestamptz)', 'execute'), 'anon cannot run the purge job');

-- First run (no signed-in user, as pg_cron): the hire entry goes, then the tractor it blocked (children first, repeated
-- pass); the tiller is kept while its live hire entry refers to it; the 10-day product stays; the 31-day one goes.
create temporary table rp_runs (n integer, result jsonb);
insert into rp_runs select 1, core.recycle_purge_due((select t from rp_clock));
select ok(not tests.rp_exists('chc.bookings', tests.id('pH')), 'job: the old deleted hire entry is purged');
select ok(not tests.rp_exists('chc.equipment', tests.id('pE')), 'job: then its equipment (no longer referred to)');
select ok(tests.rp_exists('chc.equipment', tests.id('pE2')), 'job: equipment a live hire entry refers to is kept');
select ok(not tests.rp_exists('content.products', tests.id('pOld')), 'job: a product deleted 31 days ago is purged');
select ok(tests.rp_exists('content.products', tests.id('pNew')), 'job: a product deleted 10 days ago is kept');
select ok(tests.rp_exists('content.products', tests.id('pLive')), 'job: live rows are never touched');
select ok(((select result from rp_runs where n = 1) ->> 'purged')::integer >= 3, 'job: reports what it purged');
select ok(((select result from rp_runs where n = 1) -> 'kept' ->> 'chc.equipment')::integer >= 1, 'job: reports what it kept');

-- Second run with the same clock: nothing new (idempotent).
insert into rp_runs select 2, core.recycle_purge_due((select t from rp_clock));
select is(((select result from rp_runs where n = 2) ->> 'purged')::integer, 0, 'job: a second run with the same p_now purges nothing');
select ok(tests.rp_exists('content.products', tests.id('pNew')) and tests.rp_exists('chc.equipment', tests.id('pE2')), 'job: and keeps the same rows');
select ok(exists (select 1 from audit.events where action = 'recycle_purge_run' and actor_user_id is null), 'job: a run is in the audit log');

-- The retention is configuration: 7 days makes the 10-day product due.
update core.settings set value = '7'::jsonb where key = 'recycle_bin.retention_days' and district_id is null;
insert into rp_runs select 3, core.recycle_purge_due((select t from rp_clock));
select ok(not tests.rp_exists('content.products', tests.id('pNew')), 'job: a shorter retention (setting) purges the 10-day product');
select throws_ok($$update core.settings set value = '3'::jsonb where key = 'recycle_bin.retention_days' and district_id is null$$,
  '22023', null, 'the retention cannot be set below 7 days (settings registry)');

-- The Super Admin may run it too.
select tests.authenticate_as('super');
select lives_ok($$select core.recycle_purge_due((select t from rp_clock))$$, 'Super Admin: may run the job');
select tests.clear_authentication();

-- ===== the schedule =============================================================================
select ok(true, 'the schedule migration (20261201300200) applied without error');
select case when exists (select 1 from pg_available_extensions where name = 'pg_cron') then
  ok(exists (select 1 from pg_namespace where nspname = 'cron'), 'pg_cron available: the cron schema exists')
else
  ok(not exists (select 1 from pg_namespace where nspname = 'cron'), 'pg_cron not available: no cron schema was created (no-op)')
end;
select has_function('core', 'recycle_purge_due', array['timestamp with time zone'], 'the scheduled command''s function exists');

select * from finish();
rollback;
