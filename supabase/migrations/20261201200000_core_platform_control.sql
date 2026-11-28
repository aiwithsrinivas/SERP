-- Module: platform-control · Platform Control: district lifecycle, module lifecycle per district, feature flags and
-- maintenance mode (PLATFORM_CONTROL_INTEGRATIONS_AI §1.1, §1.2, §6; DATABASE_DESIGN §3.5; ADR-11, ADR-26;
-- OPEN_DECISIONS #365-#379).
--
-- 1. core.districts: who changed the status, when and why; when the district was onboarded. A guard keeps the LGD code
--    fixed and leaves status and onboarding to the Platform Super Admin (platform.district.manage).
-- 2. core.district_modules: the lifecycle rules enabled -> disabled (hidden, data kept) -> archived (read-only) with
--    dependency checks (core.modules.depends_on); core modules are always on. No row still means enabled.
-- 3. core.module_status / authz.module_writable: the effective status of a module in a district, and whether its rows
--    may be written there (enabled and not in read-only maintenance). Used as RESTRICTIVE insert / update policies on the
--    pattern tables of two modules (market, chc); the other modules follow by OPEN_DECISIONS #370.
-- 4. core.feature_flags: boolean flags, a global row plus optional district rows; core.feature_enabled resolves them.
-- 5. Maintenance mode: settings platform.maintenance.* (config.setting_definitions; values in core.settings);
--    core.maintenance_mode takes the stronger of the platform and district values.
-- 6. Settings definition platform.onboarding.default_modules (the modules a newly onboarded district starts with).
-- Additive only (expand): new columns, triggers, functions, policies and one new table; nothing dropped or narrowed.

-- ---------------------------------------------------------------------------------------------
-- 1. District lifecycle columns and guard
-- ---------------------------------------------------------------------------------------------
alter table core.districts
  add column status_reason     text check (status_reason is null or length(btrim(status_reason)) between 3 and 500),
  add column status_changed_at timestamptz,
  add column status_changed_by uuid references auth.users (id) on delete set null,
  add column onboarded_at      timestamptz,
  add column onboarded_by      uuid references auth.users (id) on delete set null;

comment on column core.districts.status_reason is 'Why the status was last changed (3-500 characters; required with every status change made in the portal).';
comment on column core.districts.status_changed_at is 'When the status was last changed (set by the guard trigger).';
comment on column core.districts.status_changed_by is 'auth.users id that last changed the status (set by the guard trigger).';
comment on column core.districts.onboarded_at is 'When the Super Admin onboarded the district (default modules written); null = registered from LGD only.';
comment on column core.districts.onboarded_by is 'auth.users id that onboarded the district.';

create function core.tg_districts_platform_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  -- Seeds and system jobs (no session user) are not stopped; every portal or API write is.
  if v_uid is null then
    return new;
  end if;
  if new.lgd_code is distinct from old.lgd_code then
    raise exception using errcode = '42501', message = 'districts: the LGD code cannot be changed once set';
  end if;
  if new.status is distinct from old.status then
    if not authz.can('platform.district.manage', null, null) then
      raise exception using errcode = '42501', message = 'districts: only the Platform Super Admin changes the status of a district';
    end if;
    if new.status_reason is null then
      raise exception using errcode = '22023', message = 'districts: a status change needs a reason';
    end if;
    new.status_changed_at := now();
    new.status_changed_by := v_uid;
  elsif new.status_changed_at is distinct from old.status_changed_at or new.status_changed_by is distinct from old.status_changed_by then
    raise exception using errcode = '42501', message = 'districts: the status stamp is set only with a status change';
  end if;
  if (new.onboarded_at is distinct from old.onboarded_at or new.onboarded_by is distinct from old.onboarded_by)
     and not authz.can('platform.district.manage', null, null) then
    raise exception using errcode = '42501', message = 'districts: only the Platform Super Admin onboards a district';
  end if;
  return new;
end;
$$;

comment on function core.tg_districts_platform_guard() is 'core.districts guard (DATABASE_DESIGN §3.5): the LGD code never changes; status changes and onboarding need platform.district.manage, a status change also a reason (stamped with who and when). Rows written without a session user (seeds, jobs) pass.';
revoke execute on function core.tg_districts_platform_guard() from public;

create trigger districts_20_platform_guard before update on core.districts
  for each row execute function core.tg_districts_platform_guard();

-- Branding and contact keys the portal edits (forms, never raw JSON). Other keys are kept as they are.
create function core.district_profile_problem(p_kind text, p_value jsonb)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  e record;
  v_max integer;
  s text;
begin
  if p_value is null or jsonb_typeof(p_value) <> 'object' then
    return 'type';
  end if;
  for e in select * from jsonb_each(p_value) loop
    if jsonb_typeof(e.value) = 'null' then
      continue;
    end if;
    if jsonb_typeof(e.value) <> 'string' then
      return 'type:' || e.key;
    end if;
    s := e.value #>> '{}';
    if p_kind = 'branding' then
      v_max := case e.key when 'accent' then 20 when 'tagline_en' then 160 when 'tagline_te' then 320 end;
      if v_max is null then return 'unknown:' || e.key; end if;
      if e.key = 'accent' and s not in ('forest', 'mango', 'river', 'terra', 'plum') then return 'allowed:accent'; end if;
    elsif p_kind = 'contact' then
      v_max := case e.key when 'address_en' then 300 when 'address_te' then 600 when 'phone' then 20 when 'email' then 254
                          when 'hours_en' then 120 when 'hours_te' then 240 end;
      if v_max is null then return 'unknown:' || e.key; end if;
      if e.key = 'phone' and s !~ '^[0-9 +()-]{3,20}$' then return 'format:phone'; end if;
      if e.key = 'email' and s !~ '^[^@[:space:]]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$' then return 'format:email'; end if;
    else
      return 'kind';
    end if;
    if length(btrim(s)) = 0 then return 'required:' || e.key; end if;
    if length(s) > v_max then return 'length:' || e.key; end if;
  end loop;
  return null;
end;
$$;

comment on function core.district_profile_problem(text, jsonb) is 'Checks the branding (accent, tagline_en, tagline_te) or contact (address_en/te, phone, email, hours_en/te) keys the portal edits: null = valid, else type | unknown:<key> | allowed:<key> | format:<key> | required:<key> | length:<key>. JSON null removes a key.';
revoke execute on function core.district_profile_problem(text, jsonb) from public;
grant execute on function core.district_profile_problem(text, jsonb) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- 2./3. Module lifecycle per district
-- ---------------------------------------------------------------------------------------------
create function core.module_status(p_module_key text, p_district_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
           when m.key is null then null
           when m.is_core then 'enabled'
           when m.record_status <> 'active' or m.deleted_at is not null then 'disabled'
           else coalesce((select dm.status from core.district_modules dm
                           where dm.district_id = p_district_id and dm.module_key = m.key and dm.deleted_at is null), 'enabled')
         end
    from (select 1) one
    left join core.modules m on m.key = p_module_key;
$$;

comment on function core.module_status(text, uuid) is 'Effective status of a module in a district (DATABASE_DESIGN §3.5): enabled | disabled | archived; null for an unknown key. Core modules are always enabled; a module switched off in the registry (record_status) is disabled everywhere; no district row = enabled.';
revoke execute on function core.module_status(text, uuid) from public;
grant execute on function core.module_status(text, uuid) to authenticated, service_role;

create function core.tg_district_modules_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  m        core.modules%rowtype;
  v_status text := case when new.deleted_at is null then new.status else 'enabled' end;
  v_key    text;
begin
  if tg_op = 'UPDATE' and (new.district_id is distinct from old.district_id or new.module_key is distinct from old.module_key) then
    raise exception using errcode = '22023', message = 'modules: the district and module of a row cannot change';
  end if;
  select * into m from core.modules x where x.key = new.module_key;
  if m.is_core and v_status <> 'enabled' then
    raise exception using errcode = '23514', message = format('modules: %s is a core module and is always on', new.module_key);
  end if;
  if v_status = 'enabled' then
    select d into v_key
      from unnest(m.depends_on) d
     where core.module_status(d, new.district_id) is distinct from 'enabled'
     order by d limit 1;
    if v_key is not null then
      raise exception using errcode = '23514',
        message = format('modules: %s needs %s, which is not enabled in this district', new.module_key, v_key);
    end if;
  else
    select x.key into v_key
      from core.modules x
     where new.module_key = any (x.depends_on)
       and x.key <> new.module_key
       and core.module_status(x.key, new.district_id) = any (
             case when v_status = 'disabled' then array['enabled', 'archived'] else array['enabled'] end)
     order by x.key limit 1;
    if v_key is not null then
      raise exception using errcode = '23514',
        message = format('modules: %s is needed by %s, which is still on in this district', new.module_key, v_key);
    end if;
  end if;
  return new;
end;
$$;

comment on function core.tg_district_modules_guard() is 'core.district_modules guard (DATABASE_DESIGN §3.5): core modules stay enabled; enabling needs every depends_on module enabled; archiving is refused while a module that needs it is enabled, disabling while one is enabled or archived. A soft-deleted row counts as enabled.';
revoke execute on function core.tg_district_modules_guard() from public;

create trigger district_modules_20_guard before insert or update on core.district_modules
  for each row execute function core.tg_district_modules_guard();

-- ---------------------------------------------------------------------------------------------
-- 5. Maintenance mode (values in core.settings; definitions below)
-- ---------------------------------------------------------------------------------------------
create function core.maintenance_mode(p_district_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((
    select v.mode
      from (select s.value #>> '{}' as mode
              from core.settings s
             where s.key = 'platform.maintenance.mode' and s.deleted_at is null
               and (s.district_id is null or (p_district_id is not null and s.district_id = p_district_id))) v
     where v.mode in ('off', 'banner', 'read_only')
     order by case v.mode when 'read_only' then 3 when 'banner' then 2 else 1 end desc
     limit 1), 'off');
$$;

comment on function core.maintenance_mode(uuid) is 'Maintenance mode in force for a district (DATABASE_DESIGN §3.5): the stronger of the platform value and the district value of platform.maintenance.mode (read_only > banner > off); off when neither is set.';
revoke execute on function core.maintenance_mode(uuid) from public;
grant execute on function core.maintenance_mode(uuid) to authenticated, service_role;

create function authz.maintenance_blocks_writes(p_district_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select core.maintenance_mode(p_district_id) = 'read_only' and not authz.has_full_control();
$$;

comment on function authz.maintenance_blocks_writes(uuid) is 'True while read-only maintenance is in force for the district and the caller is not the Platform Super Admin.';
revoke execute on function authz.maintenance_blocks_writes(uuid) from public;
grant execute on function authz.maintenance_blocks_writes(uuid) to authenticated, service_role;

create function authz.module_writable(p_module_key text, p_district_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(core.module_status(p_module_key, p_district_id) = 'enabled', false)
     and not authz.maintenance_blocks_writes(p_district_id);
$$;

comment on function authz.module_writable(text, uuid) is 'Whether rows of a module may be written in a district (ADR-26): the module is enabled there (not disabled, not archived) and no read-only maintenance applies to the caller. Used as a restrictive insert / update policy on module tables.';
revoke execute on function authz.module_writable(text, uuid) from public;
grant execute on function authz.module_writable(text, uuid) to authenticated, service_role;

-- Restrictive policies on the pattern tables (they AND with the existing permissive policies; reads are unchanged).
create policy lots_module_ins on mkt.lots as restrictive for insert to authenticated
  with check (authz.module_writable('market', district_id));
create policy lots_module_upd on mkt.lots as restrictive for update to authenticated
  using (true) with check (authz.module_writable('market', district_id));
create policy lot_producers_module_ins on mkt.lot_producers as restrictive for insert to authenticated
  with check (authz.module_writable('market', district_id));
create policy lot_producers_module_upd on mkt.lot_producers as restrictive for update to authenticated
  using (true) with check (authz.module_writable('market', district_id));
create policy buyers_module_ins on mkt.buyers as restrictive for insert to authenticated
  with check (authz.module_writable('market', district_id));
create policy buyers_module_upd on mkt.buyers as restrictive for update to authenticated
  using (true) with check (authz.module_writable('market', district_id));
create policy enquiries_module_ins on mkt.enquiries as restrictive for insert to authenticated
  with check (authz.module_writable('market', district_id));
create policy enquiries_module_upd on mkt.enquiries as restrictive for update to authenticated
  using (true) with check (authz.module_writable('market', district_id));
create policy lot_matches_module_ins on mkt.lot_matches as restrictive for insert to authenticated
  with check (authz.module_writable('market', district_id));
create policy lot_matches_module_upd on mkt.lot_matches as restrictive for update to authenticated
  using (true) with check (authz.module_writable('market', district_id));

create policy centres_module_ins on chc.centres as restrictive for insert to authenticated
  with check (authz.module_writable('chc', district_id));
create policy centres_module_upd on chc.centres as restrictive for update to authenticated
  using (true) with check (authz.module_writable('chc', district_id));
create policy equipment_module_ins on chc.equipment as restrictive for insert to authenticated
  with check (authz.module_writable('chc', district_id));
create policy equipment_module_upd on chc.equipment as restrictive for update to authenticated
  using (true) with check (authz.module_writable('chc', district_id));
create policy rate_cards_module_ins on chc.rate_cards as restrictive for insert to authenticated
  with check (authz.module_writable('chc', district_id));
create policy rate_cards_module_upd on chc.rate_cards as restrictive for update to authenticated
  using (true) with check (authz.module_writable('chc', district_id));
create policy bookings_module_ins on chc.bookings as restrictive for insert to authenticated
  with check (authz.module_writable('chc', district_id));
create policy bookings_module_upd on chc.bookings as restrictive for update to authenticated
  using (true) with check (authz.module_writable('chc', district_id));
create policy maintenance_module_ins on chc.maintenance as restrictive for insert to authenticated
  with check (authz.module_writable('chc', district_id));
create policy maintenance_module_upd on chc.maintenance as restrictive for update to authenticated
  using (true) with check (authz.module_writable('chc', district_id));

-- ---------------------------------------------------------------------------------------------
-- 4. Feature flags
-- ---------------------------------------------------------------------------------------------
create table core.feature_flags (
  id                uuid primary key default gen_random_uuid(),
  key               text not null check (key ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'),
  district_id       uuid references core.districts (id),
  module_key        text check (module_key is null or module_key ~ '^[a-z][a-z0-9-]*$'),
  enabled           boolean not null default false,
  name_en           text check (name_en is null or length(btrim(name_en)) between 1 and 160),
  name_te           text check (name_te is null or length(name_te) <= 300),
  description_en    text check (description_en is null or length(description_en) <= 1000),
  description_te    text check (description_te is null or length(description_te) <= 2000),
  district_override boolean not null default true,
  reason            text check (reason is null or length(btrim(reason)) between 3 and 500),
  record_status     text not null default 'active' check (record_status in ('active', 'inactive')),
  source_system     text not null default 'platform',
  source_record_id  text,
  created_at        timestamptz not null default now(),
  created_by        uuid references auth.users (id) on delete set null,
  updated_at        timestamptz not null default now(),
  updated_by        uuid references auth.users (id) on delete set null,
  row_version       integer not null default 1,
  deleted_at        timestamptz,
  constraint feature_flags_key_district_uniq unique nulls not distinct (key, district_id),
  constraint feature_flags_global_described check (district_id is not null or (name_en is not null and module_key is not null)),
  constraint feature_flags_district_bare check (
    district_id is null or (module_key is null and name_en is null and name_te is null and description_en is null and description_te is null))
);

comment on table core.feature_flags is 'Feature flags (DATABASE_DESIGN §3.5; PLATFORM_CONTROL_INTEGRATIONS_AI §1.2): one global row per key (name, description, default) and optional district rows that override it where the flag allows. Boolean only. Configuration, written by the Super Admin with a reason; resolved by core.feature_enabled.';
comment on column core.feature_flags.id is 'Row id.';
comment on column core.feature_flags.key is 'Dotted flag key, owned by a module, e.g. fieldapp.install_hint.';
comment on column core.feature_flags.district_id is 'null = the global row (the default for every district); a value = that district''s override.';
comment on column core.feature_flags.module_key is 'Module that owns the flag (core.modules.key); global row only.';
comment on column core.feature_flags.enabled is 'On or off (global default, or this district''s value).';
comment on column core.feature_flags.name_en is 'Name of the flag on the Feature flags screen (English); global row only.';
comment on column core.feature_flags.name_te is 'Name of the flag in Telugu (working translation); global row only; null = the English name.';
comment on column core.feature_flags.description_en is 'What switching the flag changes, in plain English; global row only.';
comment on column core.feature_flags.description_te is 'What switching the flag changes, in Telugu; global row only.';
comment on column core.feature_flags.district_override is 'Global row: true when a district may have its own value; false = the global value applies everywhere.';
comment on column core.feature_flags.reason is 'Why the value was last set (required with every change made by a user).';
comment on column core.feature_flags.record_status is 'active | inactive. An inactive global row turns the flag off everywhere (kill switch).';
comment on column core.feature_flags.source_system is 'Origin of the row: platform (migrations) or portal.';
comment on column core.feature_flags.source_record_id is 'Id in the source, when imported.';
comment on column core.feature_flags.created_at is 'When the row was created.';
comment on column core.feature_flags.created_by is 'auth.users id that created the row; null for migrations and system processes.';
comment on column core.feature_flags.updated_at is 'When the row was last changed.';
comment on column core.feature_flags.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column core.feature_flags.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column core.feature_flags.deleted_at is 'Soft-delete time: a deleted district row means the district follows the global value again.';

create index feature_flags_district_idx on core.feature_flags (district_id) where district_id is not null;
create unique index feature_flags_source_idx on core.feature_flags (source_system, source_record_id) where source_record_id is not null;

create function core.tg_feature_flags_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and (new.key is distinct from old.key or new.district_id is distinct from old.district_id) then
    raise exception using errcode = '22023', message = 'flags: the key and district of a flag row cannot change';
  end if;
  if new.district_id is not null and new.deleted_at is null and not exists (
       select 1 from core.feature_flags g
        where g.key = new.key and g.district_id is null and g.deleted_at is null and g.district_override) then
    raise exception using errcode = '23514', message = format('flags: %s has no global row that allows a district value', new.key);
  end if;
  if (select auth.uid()) is not null and new.reason is null then
    raise exception using errcode = '22023', message = 'flags: a change needs a reason';
  end if;
  return new;
end;
$$;

comment on function core.tg_feature_flags_guard() is 'core.feature_flags guard: key and district are fixed after insert; a district row needs a live global row with district_override; a user''s write needs a reason.';
revoke execute on function core.tg_feature_flags_guard() from public;

create trigger feature_flags_10_housekeeping before insert or update on core.feature_flags
  for each row execute function core.tg_row_housekeeping();
create trigger feature_flags_20_guard before insert or update on core.feature_flags
  for each row execute function core.tg_feature_flags_guard();
create trigger feature_flags_90_audit after insert or update or delete on core.feature_flags
  for each row execute function audit.tg_row_change('id', 'district_id', '');

alter table core.feature_flags enable row level security;
create policy feature_flags_select on core.feature_flags for select to authenticated
  using ((district_id is null and authz.is_member()) or (district_id is not null and authz.can_reach('core.district.read', district_id, null)));
create policy feature_flags_insert on core.feature_flags for insert to authenticated
  with check (authz.can('platform.feature_flag.manage', null, null));
create policy feature_flags_update on core.feature_flags for update to authenticated
  using (authz.can('platform.feature_flag.manage', null, null))
  with check (authz.can('platform.feature_flag.manage', null, null));

grant select, insert, update on core.feature_flags to authenticated;
grant all on core.feature_flags to service_role;

create function core.feature_enabled(p_key text, p_district_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((
    select case
             when g.record_status <> 'active' then false
             when g.district_override and p_district_id is not null then coalesce(
               (select o.enabled from core.feature_flags o
                 where o.key = g.key and o.district_id = p_district_id and o.deleted_at is null), g.enabled)
             else g.enabled
           end
      from core.feature_flags g
     where g.key = p_key and g.district_id is null and g.deleted_at is null), false);
$$;

comment on function core.feature_enabled(text, uuid) is 'Whether a feature flag is on for a district (DATABASE_DESIGN §3.5): unknown or deleted flag = off; an inactive global row = off everywhere; else the district row when the flag allows overrides, else the global value.';
revoke execute on function core.feature_enabled(text, uuid) from public;
grant execute on function core.feature_enabled(text, uuid) to authenticated, service_role;

-- Seeded flags (configuration; insert-if-missing so a Super Admin edit is never reverted). Telugu: working translation.
insert into core.feature_flags (key, district_id, module_key, enabled, district_override, name_en, name_te, description_en, description_te, reason)
values ('fieldapp.install_hint', null, 'fieldapp', true, true,
        'Install hint in the field app', 'ఫీల్డ్ యాప్‌లో ఇన్‌స్టాల్ సూచన',
        'Shows how to install the field app on the phone (the browser''s install prompt or "Add to home screen") on the field app''s Settings page. Switch off where the phones are set up centrally.',
        'ఫీల్డ్ యాప్ సెట్టింగ్‌ల పేజీలో ఫోన్‌లో యాప్‌ను ఎలా ఇన్‌స్టాల్ చేయాలో చూపుతుంది. ఫోన్‌లను కేంద్రంగా సిద్ధం చేసే చోట ఆఫ్ చేయండి.',
        'Seeded default (Wave 4 platform control): the hint was always shown before flags existed.')
on conflict (key, district_id) do nothing;

-- ---------------------------------------------------------------------------------------------
-- 5./6. Settings definitions (values: supabase/seed/data/settings.json)
-- ---------------------------------------------------------------------------------------------
insert into config.setting_definitions (key, module_key, sort_order, value_type, allowed_values, min_value, max_value, max_length,
  nullable, unit_en, unit_te, district_override, district_permission, editable_in_portal, label_en, label_te, help_en, help_te, source_note_en)
values
  ('platform.maintenance.mode', 'platform-control', 10, 'enum', '["off","banner","read_only"]'::jsonb, null, null, 20, false, null, null,
   true, null, true,
   'Maintenance mode', 'నిర్వహణ మోడ్',
   'off: normal work. banner: a maintenance notice on every portal page. read_only: the notice, and nobody except the Super Admin can save changes. The stronger of the platform and district values applies.',
   'off: సాధారణ పని. banner: ప్రతి పోర్టల్ పేజీలో నిర్వహణ సూచన. read_only: సూచనతో పాటు సూపర్ అడ్మిన్ తప్ప ఎవరూ మార్పులు సేవ్ చేయలేరు.',
   'PLATFORM_CONTROL_INTEGRATIONS_AI §1.2; ADR-26; OPEN_DECISIONS #371'),
  ('platform.maintenance.message_en', 'platform-control', 20, 'text', null, null, null, 300, true, null, null,
   true, null, true,
   'Maintenance notice (English)', 'నిర్వహణ సూచన (ఇంగ్లీష్)',
   'Text of the maintenance banner in English, e.g. when the work ends. Not set: a standard notice is shown.',
   'ఇంగ్లీష్‌లో నిర్వహణ బ్యానర్ పాఠ్యం. ఖాళీ అయితే ప్రామాణిక సూచన చూపబడుతుంది.',
   'ADR-26'),
  ('platform.maintenance.message_te', 'platform-control', 30, 'text', null, null, null, 600, true, null, null,
   true, null, true,
   'Maintenance notice (Telugu)', 'నిర్వహణ సూచన (తెలుగు)',
   'Text of the maintenance banner in Telugu. Not set: the English text, else a standard notice.',
   'తెలుగులో నిర్వహణ బ్యానర్ పాఠ్యం. ఖాళీ అయితే ఇంగ్లీష్ పాఠ్యం, లేదా ప్రామాణిక సూచన.',
   'ADR-26'),
  ('platform.onboarding.default_modules', 'platform-control', 40, 'json', null, null, null, null, false, null, null,
   false, null, true,
   'Modules of a newly onboarded district', 'కొత్తగా చేర్చిన జిల్లా మాడ్యూల్‌లు',
   'JSON list of module keys switched on when a district is onboarded (their dependencies are added). Every other non-core module starts disabled. Core modules are always on.',
   'జిల్లాను చేర్చినప్పుడు ఆన్ చేసే మాడ్యూల్ కీల జాబితా (JSON). మిగతావి ఆఫ్‌లో మొదలవుతాయి.',
   'DATABASE_DESIGN §3.5; OPEN_DECISIONS #368')
on conflict (key) do nothing;
