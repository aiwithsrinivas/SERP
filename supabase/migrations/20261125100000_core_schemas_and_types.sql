-- Module: core · Foundation schemas, extensions, shared types and the row-housekeeping trigger.
-- Source of truth: docs/DATABASE_DESIGN.md §1 (schema layout), §2 (standard columns), §3.2 (Phase 1 tables).
-- Supabase-compatible: extensions live in schema `extensions`; auth.uid() comes from Supabase Auth.

create schema if not exists extensions;
create extension if not exists ltree with schema extensions;

create schema if not exists core;
create schema if not exists geo;
create schema if not exists iam;
create schema if not exists authz;
create schema if not exists audit;

comment on schema core is 'Platform core: district registry, domains, modules, delegation policies (DATABASE_DESIGN §1). Exposed through the API under RLS.';
comment on schema geo is 'Geography master: one hierarchy of geo_units per district with ltree paths (DATABASE_DESIGN §3, ADR-06). Exposed through the API under RLS.';
comment on schema iam is 'Identity and access: profiles, roles, permissions, role bundles, user assignments (DATABASE_DESIGN §3, ADR-05). Exposed through the API under RLS (restricted).';
comment on schema authz is 'Security-definer helper functions and the derived scope table used by every RLS policy. NOT exposed through the API (SECURITY_DESIGN §2).';
comment on schema audit is 'Append-only audit trail (DATABASE_DESIGN §11). NOT exposed through the API; read via RPC only.';

-- Trust ladder (ADR-08): reference -> reported -> verified -> approved -> published.
create type core.trust_level as enum ('reference', 'reported', 'verified', 'approved', 'published');
comment on type core.trust_level is 'Trust ladder for every figure and record (ADR-08). Public sites read only published data.';

-- Data classification (SECURITY_DESIGN §6).
create type core.data_class as enum ('public', 'internal', 'restricted', 'sensitive');
comment on type core.data_class is 'Data classification of a row (SECURITY_DESIGN §6): public | internal | restricted | sensitive.';

-- Housekeeping for the standard columns (DATABASE_DESIGN §2):
-- created_at/created_by are fixed at insert, updated_at/updated_by/row_version change on every update.
-- The actor is always taken from the session (auth.uid()); clients cannot forge it. A null actor means a
-- system process (migration, seed, scheduled job).
create function core.tg_row_housekeeping()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    new.created_at := now();
    new.created_by := auth.uid();
    new.updated_at := new.created_at;
    new.updated_by := new.created_by;
    new.row_version := 1;
  else
    new.created_at := old.created_at;
    new.created_by := old.created_by;
    new.updated_at := now();
    new.updated_by := auth.uid();
    new.row_version := old.row_version + 1;
  end if;
  return new;
end;
$$;

comment on function core.tg_row_housekeeping() is 'BEFORE INSERT/UPDATE trigger maintaining created_*/updated_*/row_version (DATABASE_DESIGN §2). Optimistic locking: callers update with "where row_version = <expected>".';
