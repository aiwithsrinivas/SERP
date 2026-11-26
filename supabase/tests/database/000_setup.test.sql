-- Test helpers shared by every pgTAP file (runs first; not rolled back, like other Supabase test helpers).
-- Helpers create fixtures as the session user (postgres, bypasses RLS) and switch the request identity the
-- way PostgREST does (role + request.jwt.claims). No district, mandal or role literal is hard-coded:
-- pilots are picked from configuration (status = 'pilot', ordered by LGD code) and units from LGD order.

create extension if not exists pgtap with schema extensions;

create schema if not exists tests;
grant usage on schema tests to anon, authenticated, service_role;

create table if not exists tests.fixture (
  key text primary key,
  id  uuid not null
);
grant select on tests.fixture to anon, authenticated, service_role;

create or replace function tests.id(p_key text)
returns uuid
language sql stable security definer set search_path = ''
as $$ select f.id from tests.fixture f where f.key = p_key $$;

create or replace function tests.uid(p_key text)
returns uuid
language sql stable security definer set search_path = ''
as $$ select f.id from tests.fixture f where f.key = 'user:' || p_key $$;

create or replace function tests.remember(p_key text, p_id uuid)
returns uuid
language sql security definer set search_path = ''
as $$
  insert into tests.fixture (key, id) values (p_key, p_id)
  on conflict (key) do update set id = excluded.id
  returning id
$$;

-- n-th pilot district (1-based) by LGD code.
create or replace function tests.pilot(p_n integer)
returns uuid
language sql stable security definer set search_path = ''
as $$
  select d.id from core.districts d where d.status = 'pilot' order by d.lgd_code offset p_n - 1 limit 1
$$;

create or replace function tests.district_unit(p_district uuid)
returns uuid
language sql stable security definer set search_path = ''
as $$
  select g.id from geo.geo_units g where g.district_id = p_district and g.level = 'district' and g.valid_to is null
$$;

-- n-th child (1-based, LGD order) of a unit at a level.
create or replace function tests.child(p_parent uuid, p_level text, p_n integer default 1)
returns uuid
language sql stable security definer set search_path = ''
as $$
  select g.id from geo.geo_units g
   where g.parent_id = p_parent and g.level = p_level and g.valid_to is null
   order by g.lgd_code, g.code offset p_n - 1 limit 1
$$;

create or replace function tests.path(p_unit uuid)
returns extensions.ltree
language sql stable security definer set search_path = ''
as $$ select g.path from geo.geo_units g where g.id = p_unit $$;

-- Number of current units at or below a unit (subtree size), counted as the session owner.
create or replace function tests.subtree_count(p_unit uuid)
returns bigint
language sql stable security definer set search_path = ''
as $$
  select count(*) from geo.geo_units g
   where g.path operator(extensions.<@) (select u.path from geo.geo_units u where u.id = p_unit)
     and g.valid_to is null and g.deleted_at is null
$$;

create or replace function tests.role_id(p_key text)
returns uuid
language sql stable security definer set search_path = ''
as $$ select r.id from iam.roles r where r.key = p_key and r.district_id is null $$;

create or replace function tests.create_user(p_key text)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  v_id uuid := gen_random_uuid();
begin
  insert into auth.users (id, email, aud, role, raw_user_meta_data)
  values (v_id, p_key || '@test.invalid', 'authenticated', 'authenticated', jsonb_build_object('full_name', p_key));
  perform tests.remember('user:' || p_key, v_id);
  return v_id;
end;
$$;

create or replace function tests.assign(
  p_user_key  text,
  p_role_key  text,
  p_district  uuid,
  p_scope     uuid default null,
  p_valid_from date default current_date,
  p_valid_to  date default null,
  p_modules   text[] default null
)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  v_id uuid;
begin
  insert into iam.user_assignments (user_id, role_id, district_id, scope_geo_unit_id, valid_from, valid_to, module_keys)
  values (tests.uid(p_user_key), tests.role_id(p_role_key), p_district, p_scope, p_valid_from, p_valid_to, p_modules)
  returning id into v_id;
  perform tests.remember('assignment:' || p_user_key, v_id);
  return v_id;
end;
$$;

-- Switch the request identity exactly like PostgREST: role + request.jwt.claims (transaction-local).
-- Supabase Auth puts the assurance level in the JWT: aal1 after a password sign-in, aal2 after a verified TOTP
-- challenge. The RLS matrix runs as fully verified sessions (aal2); 090_mfa_aal tests the aal1 case (ADR-23).
create or replace function tests.authenticate_as(p_user_key text, p_aal text default 'aal2')
returns void
language plpgsql set search_path = ''
as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', tests.uid(p_user_key), 'role', 'authenticated', 'aal', p_aal)::text, true);
  perform set_config('role', 'authenticated', true);
end;
$$;

-- Become the server-only invitation job (service_role, no user), as an Edge Function with the secret key would.
create or replace function tests.authenticate_service()
returns void
language plpgsql set search_path = ''
as $$
begin
  perform set_config('request.jwt.claims', json_build_object('role', 'service_role')::text, true);
  perform set_config('role', 'service_role', true);
end;
$$;

create or replace function tests.authenticate_anon()
returns void
language plpgsql set search_path = ''
as $$
begin
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  perform set_config('role', 'anon', true);
end;
$$;

create or replace function tests.clear_authentication()
returns void
language plpgsql set search_path = ''
as $$
begin
  perform set_config('role', 'none', true);
  perform set_config('request.jwt.claims', '', true);
end;
$$;

-- Counts as the session owner (bypasses RLS), so assertions compare what a role sees with the whole catalogue
-- instead of a hard-coded number that changes whenever a module adds rows.
create or replace function tests.owner_count(p_table text)
returns bigint
language plpgsql stable security definer set search_path = ''
as $$
declare v bigint;
begin
  if p_table not in ('core.modules', 'iam.permissions', 'iam.roles') then raise exception 'owner_count: % not allowed', p_table; end if;
  execute format('select count(*) from %s', p_table) into v;
  return v;
end;
$$;

create or replace function tests.owner_bundle_size(p_role_key text)
returns bigint
language sql stable security definer set search_path = ''
as $$
  select count(*) from iam.role_permissions rp join iam.roles r on r.id = rp.role_id
   where r.key = p_role_key and r.district_id is null and rp.deleted_at is null
$$;

grant execute on all functions in schema tests to anon, authenticated, service_role;

-- The standard cast: pilot A and B, mandals M1/M2 of A, villages V1 (in M1) and V2 (in M2), and one user
-- per role/scope used by the RLS matrix. Call inside each test transaction (rolled back afterwards).
create or replace function tests.setup_cast()
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_a uuid := tests.remember('A', tests.pilot(1));
  v_b uuid := tests.remember('B', tests.pilot(2));
  v_m1 uuid := tests.remember('M1', tests.child(tests.district_unit(v_a), 'mandal', 1));
  v_m2 uuid := tests.remember('M2', tests.child(tests.district_unit(v_a), 'mandal', 2));
begin
  perform tests.remember('DA', tests.district_unit(v_a));
  perform tests.remember('DB', tests.district_unit(v_b));
  perform tests.remember('V1', tests.child(v_m1, 'village', 1));
  perform tests.remember('V2', tests.child(v_m2, 'village', 1));
  perform tests.remember('MB1', tests.child(tests.district_unit(v_b), 'mandal', 1));
  perform tests.remember('VB1', tests.child(tests.id('MB1'), 'village', 1));

  perform tests.create_user('super');       perform tests.assign('super', 'platform_super_admin', null);
  perform tests.create_user('state');       perform tests.assign('state', 'state_admin', null);
  perform tests.create_user('da_a');        perform tests.assign('da_a', 'district_admin', v_a);
  perform tests.create_user('pd_a');        perform tests.assign('pd_a', 'project_director', v_a);
  perform tests.create_user('dpm_a');       perform tests.assign('dpm_a', 'dpm', v_a);
  perform tests.create_user('apm_a');       perform tests.assign('apm_a', 'apm', v_a, v_m1);
  perform tests.create_user('crp_a');       perform tests.assign('crp_a', 'crp', v_a, tests.id('V1'));
  perform tests.create_user('ce_a');        perform tests.assign('ce_a', 'content_editor', v_a);
  perform tests.create_user('partner_a');   perform tests.assign('partner_a', 'partner_user', v_a);
  perform tests.create_user('da_b');        perform tests.assign('da_b', 'district_admin', v_b);
  perform tests.create_user('pd_b');        perform tests.assign('pd_b', 'project_director', v_b);
  perform tests.create_user('ended_a');     perform tests.assign('ended_a', 'project_director', v_a, null, current_date - 30, current_date);
  perform tests.create_user('future_a');    perform tests.assign('future_a', 'project_director', v_a, null, current_date + 1, null);
  perform tests.create_user('suspended_a'); perform tests.assign('suspended_a', 'project_director', v_a);
  update iam.profiles set status = 'suspended' where id = tests.uid('suspended_a');
  perform tests.create_user('nobody');
end;
$$;

revoke execute on function tests.setup_cast() from anon, authenticated, service_role;

select plan(3);
select has_schema('tests', 'test helper schema exists');
select has_function('extensions', 'plan', array['integer'], 'pgTAP is installed in schema extensions');
select ok(tests.pilot(1) is not null and tests.pilot(2) is not null, 'two pilot districts are configured');
select * from finish();
