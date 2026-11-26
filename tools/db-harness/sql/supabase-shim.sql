-- TEST-ONLY Supabase shim for PGlite. NEVER copy this into supabase/migrations.
-- Real Supabase (hosted or `supabase start`) already provides every object below. This file recreates the
-- minimum the migrations and tests rely on, with the same names and semantics:
--   * roles anon, authenticated (no RLS bypass) and service_role (BYPASSRLS)
--   * schema auth with auth.users and auth.uid() / auth.role() / auth.jwt() reading the
--     request.jwt.claims GUC exactly as PostgREST sets it
--   * schema extensions (where Supabase installs extensions)
-- Search path mirrors Supabase's default for the postgres role.

create role anon nologin noinherit;
create role authenticated nologin noinherit;
create role service_role nologin noinherit bypassrls;
grant anon, authenticated, service_role to postgres;

create schema if not exists extensions;
grant usage on schema extensions to anon, authenticated, service_role;

create schema auth;
grant usage on schema auth to anon, authenticated, service_role;

create table auth.users (
  instance_id        uuid,
  id                 uuid primary key,
  aud                varchar(255),
  role               varchar(255),
  email              varchar(255) unique,
  encrypted_password varchar(255),
  email_confirmed_at timestamptz,
  phone              text unique,
  raw_app_meta_data  jsonb,
  raw_user_meta_data jsonb,
  is_sso_user        boolean not null default false,
  created_at         timestamptz default now(),
  updated_at         timestamptz default now(),
  deleted_at         timestamptz
);

create function auth.uid() returns uuid
language sql stable
as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim.sub', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')
  )::uuid
$$;

create function auth.role() returns text
language sql stable
as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim.role', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role')
  )::text
$$;

create function auth.jwt() returns jsonb
language sql stable
as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim', true), ''),
    nullif(current_setting('request.jwt.claims', true), '')
  )::jsonb
$$;

grant execute on function auth.uid(), auth.role(), auth.jwt() to anon, authenticated, service_role;

alter role postgres set search_path = "$user", public, extensions;
set search_path = "$user", public, extensions;
