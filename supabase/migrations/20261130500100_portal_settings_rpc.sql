-- Module: platform-control · Portal functions of the Settings screens (DATABASE_DESIGN §7.1-§7.3; ADR-11, ADR-22).
-- Settings (district values, platform defaults, reset to default, history), designations (list, confirm / change the
-- suggested role template) and delegation (overview, add / change / remove for the Super Admin). Reads and writes are
-- security invoker, so RLS decides (core.settings: authz.can_write_setting; config.designations:
-- authz.can_confirm_designations; core.delegation_policies: platform.delegation.manage); history reads audit.events
-- through a security-definer helper with an explicit check, like inst.record_history. Errors: 42501 not allowed,
-- 22023 invalid, 40001 someone else saved first, P0002 not found.

-- ---------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------
create function portal.settings_district(p_district_code text)
returns uuid
language sql
stable
security invoker
set search_path = ''
as $$
  select d.id from core.districts d where d.code = p_district_code and d.deleted_at is null;
$$;

comment on function portal.settings_district(text) is 'District id for a code the caller can see (core.districts RLS); null otherwise.';

-- Roles holding an effective allow for a capability in a district (district row wins over the all-district row), for the
-- "who may change this" line. Role names only (no people), so security definer is safe.
create function core.delegated_roles(p_capability text, p_district_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object('key', r.key, 'name_en', r.name_en, 'name_te', r.name_te, 'level', r.level)
                            order by r.level desc, r.key), '[]'::jsonb)
    from (
      select distinct on (d.grantee_role_id) d.grantee_role_id, d.effect
        from core.delegation_policies d
       where d.capability = p_capability
         and d.deleted_at is null
         and (d.district_id is null or d.district_id = p_district_id)
         and (d.valid_from is null or d.valid_from <= current_date)
         and (d.valid_to is null or d.valid_to > current_date)
       order by d.grantee_role_id, (d.district_id is not null) desc
    ) x
    join iam.roles r on r.id = x.grantee_role_id
   where x.effect = 'allow' and authz.is_member();
$$;

comment on function core.delegated_roles(text, uuid) is 'Role templates with an effective allow for a capability in a district (district exception wins), as [{key, name_en, name_te, level}]. Members only; role names only.';

-- ---------------------------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------------------------
create function portal.settings_list(p_district_code text)
returns table (
  key text, module_key text, module_name_en text, defined boolean, value_type text, allowed_values jsonb, min_value numeric,
  max_value numeric, max_length integer, nullable boolean, unit_en text, unit_te text, label_en text, label_te text,
  help_en text, help_te text, district_override boolean, editable boolean, sort_order integer, district_permission text,
  platform_value jsonb, platform_row_version integer, platform_updated_at timestamptz, platform_updated_by text,
  district_value jsonb, district_overridden boolean, district_row_version integer, district_updated_at timestamptz,
  district_updated_by text, effective_value jsonb, can_write_platform boolean, can_write_district boolean, delegated_roles jsonb
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_district uuid := portal.settings_district(p_district_code);
begin
  if v_district is null or not authz.can_reach('core.setting.read', v_district, null) then
    raise exception using errcode = '42501', message = 'settings: you are not allowed to see the settings of this district';
  end if;
  return query
  with keys as (
    select s.key from core.settings s where s.district_id is null and s.deleted_at is null
    union
    select d.key from config.setting_definitions d where d.deleted_at is null and d.record_status = 'active'
  )
  select k.key,
         coalesce(d.module_key, split_part(k.key, '.', 1)),
         m.name_en,
         d.key is not null,
         coalesce(d.value_type, 'json'),
         d.allowed_values, d.min_value, d.max_value, d.max_length, coalesce(d.nullable, false),
         d.unit_en, d.unit_te, coalesce(d.label_en, k.key), d.label_te, coalesce(d.help_en, p.description), d.help_te,
         coalesce(d.district_override, false), coalesce(d.editable_in_portal, false), coalesce(d.sort_order, 1000),
         d.district_permission,
         p.value, p.row_version, p.updated_at,
         (select pr.full_name from iam.profiles pr where pr.id = p.updated_by),
         case when o.deleted_at is null then o.value end,
         o.id is not null and o.deleted_at is null,
         o.row_version,
         case when o.id is not null then o.updated_at end,
         case when o.id is not null then (select pr.full_name from iam.profiles pr where pr.id = o.updated_by) end,
         core.setting(k.key, v_district),
         authz.can_write_setting(k.key, null),
         coalesce(d.district_override, false) and authz.can_write_setting(k.key, v_district),
         case when coalesce(d.district_override, false) and d.district_permission is not null
              then core.delegated_roles('settings.write:' || k.key, v_district) else '[]'::jsonb end
    from keys k
    left join config.setting_definitions d on d.key = k.key and d.deleted_at is null and d.record_status = 'active'
    left join core.modules m on m.key = coalesce(d.module_key, split_part(k.key, '.', 1))
    left join core.settings p on p.key = k.key and p.district_id is null and p.deleted_at is null
    left join core.settings o on o.key = k.key and o.district_id = v_district
   order by coalesce(d.module_key, split_part(k.key, '.', 1)), coalesce(d.sort_order, 1000), k.key;
end;
$$;

comment on function portal.settings_list(text) is 'Settings screen: every key (seeded platform rows and catalogued definitions) with its definition, platform default, this district''s value (override or not), effective value, whether the caller may write the platform row and the district row (authz.can_write_setting) and which roles hold settings.write:<key> here. Needs core.setting.read in the district. Security invoker.';

create function portal.settings_save(p_district_code text, p_key text, p_scope text, p_value text, p_row_version integer)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := portal.settings_district(p_district_code);
  v_def      config.setting_definitions%rowtype;
  v_target   uuid;
  v_value    jsonb;
  v_problem  text;
  v_row      core.settings%rowtype;
  v_version  integer;
begin
  if v_district is null then
    raise exception using errcode = '42501', message = 'settings: you are not allowed to change the settings of this district';
  end if;
  if p_scope is null or p_scope not in ('district', 'platform') then
    raise exception using errcode = '22023', message = 'settings: scope must be district or platform';
  end if;
  select * into v_def from config.setting_definitions d where d.key = p_key and d.deleted_at is null and d.record_status = 'active';
  if not found then
    raise exception using errcode = '22023', message = 'settings: this setting is not described in the catalogue';
  end if;
  if not v_def.editable_in_portal then
    raise exception using errcode = '42501', message = 'settings: this setting is not changed in the portal';
  end if;
  if p_scope = 'district' and not v_def.district_override then
    raise exception using errcode = '42501', message = 'settings: this setting is platform-wide only';
  end if;
  v_target := case when p_scope = 'district' then v_district end;
  if not authz.can_write_setting(p_key, v_target) then
    raise exception using errcode = '42501', message = 'settings: you are not allowed to change this setting';
  end if;
  begin
    v_value := p_value::jsonb;
  exception when others then
    raise exception using errcode = '22023', message = 'settings: the value is not valid';
  end;
  v_problem := core.setting_value_problem(p_key, v_value);
  if v_problem is not null then
    raise exception using errcode = '22023', message = format('settings: the value is not valid (%s)', v_problem);
  end if;

  select * into v_row from core.settings s where s.key = p_key and s.district_id is not distinct from v_target;
  if found then
    if p_row_version is distinct from v_row.row_version then
      raise exception using errcode = '40001', message = 'settings: someone else changed this setting first';
    end if;
    update core.settings s set value = v_value, deleted_at = null
     where s.id = v_row.id and s.row_version = p_row_version
    returning s.row_version into v_version;
    if v_version is null then
      raise exception using errcode = '40001', message = 'settings: someone else changed this setting first';
    end if;
  else
    if p_row_version is not null then
      raise exception using errcode = '40001', message = 'settings: someone else changed this setting first';
    end if;
    insert into core.settings (key, district_id, value, description)
    values (p_key, v_target, v_value, case when v_target is null then v_def.help_en else 'District override set in Settings.' end)
    returning row_version into v_version;
  end if;
  return v_version;
end;
$$;

comment on function portal.settings_save(text, text, text, text, integer) is 'Sets the platform default (scope platform) or this district''s value (scope district) of a catalogued setting. p_value is JSON text checked against the definition (core.setting_value_problem); p_row_version is the version read (null for a new district value). RLS: authz.can_write_setting. Audited by the core.settings trigger. Security invoker.';

create function portal.settings_reset(p_district_code text, p_key text, p_row_version integer)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := portal.settings_district(p_district_code);
  v_row      core.settings%rowtype;
begin
  if v_district is null or not authz.can_write_setting(p_key, v_district) then
    raise exception using errcode = '42501', message = 'settings: you are not allowed to change this setting';
  end if;
  select * into v_row from core.settings s where s.key = p_key and s.district_id = v_district and s.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'settings: this district has no own value for the setting';
  end if;
  if p_row_version is distinct from v_row.row_version then
    raise exception using errcode = '40001', message = 'settings: someone else changed this setting first';
  end if;
  update core.settings s set deleted_at = now() where s.id = v_row.id and s.row_version = p_row_version;
  if not found then
    raise exception using errcode = '40001', message = 'settings: someone else changed this setting first';
  end if;
  return true;
end;
$$;

comment on function portal.settings_reset(text, text, integer) is 'Reset to default: removes this district''s own value (soft delete), so core.setting() returns the platform default again. RLS: authz.can_write_setting. Audited. Security invoker.';

create function core.setting_history(p_district_id uuid, p_key text)
returns table (at timestamptz, scope text, event text, before_value jsonb, after_value jsonb, actor_name text)
language sql
stable
security definer
set search_path = ''
as $$
  with srows as (
    select s.id, s.district_id from core.settings s
     where s.key = p_key and (s.district_id is null or s.district_id = p_district_id)
       and authz.can_reach('core.setting.read', p_district_id, null)
  )
  select e.at,
         case when r.district_id is null then 'platform' else 'district' end,
         case when e.action = 'insert' then 'set'
              when e.after ? 'deleted_at' and e.after ->> 'deleted_at' is not null then 'reset'
              else 'changed' end,
         case when e.action = 'insert' then null else e.before -> 'value' end,
         case when e.action = 'insert' then e.after -> 'value'
              when e.after ? 'deleted_at' and e.after ->> 'deleted_at' is not null then null
              when e.after ? 'value' then e.after -> 'value'
              else (select s.value from core.settings s where s.id = r.id) end,
         case when e.actor_user_id = auth.uid() or authz.can_read_profile(e.actor_user_id)
              then (select p.full_name from iam.profiles p where p.id = e.actor_user_id) end
    from srows r
    join audit.events e on e.entity_type = 'core.settings' and e.entity_id = r.id::text
   where e.action in ('insert', 'update')
   order by e.at desc
   limit 100;
$$;

comment on function core.setting_history(uuid, text) is 'Security definer (audit.events has no user grants). Changes of one setting: its platform row and the district''s row (set, changed, reset), with old and new value, only when the caller holds core.setting.read in the district. Actor names only when the caller may read the profile or is the actor. Latest 100.';

create function portal.settings_history(p_district_code text, p_key text)
returns table (at timestamptz, scope text, event text, before_value jsonb, after_value jsonb, actor_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select h.* from core.setting_history(portal.settings_district(p_district_code), p_key) h;
$$;

comment on function portal.settings_history(text, text) is 'Change history of a setting for the Settings screen (wrapper over core.setting_history). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Designations (OPEN_DECISIONS #209)
-- ---------------------------------------------------------------------------------------------
-- A role template may be suggested when it is a state template and bundles no platform.* permission.
create function config.suggestible_role(p_role_key text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from iam.roles r
     where r.key = p_role_key and r.district_id is null and r.deleted_at is null
       and not exists (select 1 from iam.role_permissions rp where rp.role_id = r.id and rp.permission_code like 'platform.%')
  );
$$;

comment on function config.suggestible_role(text) is 'True for a state role template (district_id null) that bundles no platform.* permission: the only roles a designation may suggest.';

create function portal.designations_list()
returns table (
  code text, name_en text, name_te text, short_en text, office text, work_level text, description_en text,
  suggested_role_key text, role_name_en text, role_name_te text, suggestion_status text, confirmed_at timestamptz,
  confirmed_by text, row_version integer, sort_order integer, can_confirm boolean
)
language sql
stable
security invoker
set search_path = ''
as $$
  select g.code, g.name_en, g.name_te, g.short_en, g.office, g.work_level, g.description_en, g.suggested_role_key,
         r.name_en, r.name_te, g.suggestion_status, g.suggestion_confirmed_at,
         (select p.full_name from iam.profiles p where p.id = g.suggestion_confirmed_by),
         g.row_version, g.sort_order, authz.can_confirm_designations()
    from config.designations g
    left join iam.roles r on r.key = g.suggested_role_key and r.district_id is null and r.deleted_at is null
   where g.deleted_at is null and g.record_status = 'active'
   order by g.sort_order, g.code;
$$;

comment on function portal.designations_list() is 'Designations with the suggested role template, its status (to_confirm | confirmed), who confirmed and when, and whether the caller may confirm (authz.can_confirm_designations). Members only (RLS). Security invoker.';

create function portal.designation_role_options()
returns table (key text, name_en text, name_te text, level integer)
language sql
stable
security invoker
set search_path = ''
as $$
  select r.key, r.name_en, r.name_te, r.level
    from iam.roles r
   where r.district_id is null and r.deleted_at is null and config.suggestible_role(r.key)
   order by r.level desc, r.key;
$$;

comment on function portal.designation_role_options() is 'Role templates a designation may suggest (state templates without platform.* permissions), highest level first. Security invoker.';

create function portal.designation_confirm(p_code text, p_role_key text, p_row_version integer)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_role    text := nullif(btrim(coalesce(p_role_key, '')), '');
  v_version integer;
begin
  if not authz.can_confirm_designations() then
    raise exception using errcode = '42501', message = 'designations: you are not allowed to confirm suggestions';
  end if;
  if v_role is not null and not config.suggestible_role(v_role) then
    raise exception using errcode = '22023', message = 'designations: this role template cannot be suggested';
  end if;
  if not exists (select 1 from config.designations g where g.code = p_code and g.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'designations: unknown designation';
  end if;
  update config.designations g
     set suggested_role_key = v_role, suggestion_status = 'confirmed',
         suggestion_confirmed_by = auth.uid(), suggestion_confirmed_at = now()
   where g.code = p_code and g.row_version = p_row_version and g.deleted_at is null
  returning g.row_version into v_version;
  if v_version is null then
    raise exception using errcode = '40001', message = 'designations: someone else changed this designation first';
  end if;
  return v_version;
end;
$$;

comment on function portal.designation_confirm(text, text, integer) is 'Confirms the role template suggested for a designation, or changes it (empty = no portal role) and confirms; records who and when. Super Admin, or config.designation.manage + delegated designation.confirm. Audited. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Delegation (DATABASE_DESIGN §7.2): read for core.delegation.read; write for platform.delegation.manage
-- ---------------------------------------------------------------------------------------------
create function core.capability_name(p_capability text)
returns table (name_en text, name_te text, kind text, module_key text)
language sql
stable
security definer
set search_path = ''
as $$
  select c.name_en, c.name_te, 'capability'::text, c.module_key
    from config.delegable_capabilities c where c.code = p_capability and c.deleted_at is null
  union all
  select d.label_en, d.label_te, 'setting'::text, d.module_key
    from config.setting_definitions d
   where p_capability like 'settings.write:%' and d.key = substr(p_capability, length('settings.write:') + 1) and d.deleted_at is null
  limit 1;
$$;

comment on function core.capability_name(text) is 'te + en name of a delegable capability: from config.delegable_capabilities, or the setting label for settings.write:<key>.';

create function portal.delegation_overview(p_district_code text)
returns table (
  id uuid, capability text, capability_name_en text, capability_name_te text, capability_kind text, module_key text,
  grantee_role_id uuid, role_key text, role_name_en text, role_name_te text, role_level integer, scope text, effect text,
  limits jsonb, valid_from date, valid_to date, in_force boolean, overridden boolean, reason text, updated_at timestamptz,
  row_version integer, can_manage boolean
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_district uuid := portal.settings_district(p_district_code);
begin
  if v_district is null or not authz.can_reach('core.delegation.read', v_district, null) then
    raise exception using errcode = '42501', message = 'delegation: you are not allowed to see the delegation policies';
  end if;
  return query
  select d.id, d.capability, n.name_en, n.name_te, coalesce(n.kind, 'unknown'), n.module_key,
         d.grantee_role_id, r.key, r.name_en, r.name_te, r.level,
         case when d.district_id is null then 'all' else 'district' end,
         d.effect, d.limits, d.valid_from, d.valid_to,
         (d.valid_from is null or d.valid_from <= current_date) and (d.valid_to is null or d.valid_to > current_date),
         d.district_id is null and exists (
           select 1 from core.delegation_policies x
            where x.capability = d.capability and x.grantee_role_id = d.grantee_role_id and x.district_id = v_district
              and x.deleted_at is null),
         d.reason, d.updated_at, d.row_version,
         authz.can('platform.delegation.manage', null, null)
    from core.delegation_policies d
    join iam.roles r on r.id = d.grantee_role_id
    left join lateral core.capability_name(d.capability) n on true
   where d.deleted_at is null and (d.district_id is null or d.district_id = v_district)
   order by d.capability, r.level desc, r.key, (d.district_id is not null);
end;
$$;

comment on function portal.delegation_overview(text) is 'Delegation screen: the rows that apply in a district (all-district rows and this district''s exceptions; RLS authz.can_read_delegation), with capability and role names, whether the row is in force, whether an all-district row is overridden here, and whether the caller may manage (platform.delegation.manage). Needs core.delegation.read in the district. Security invoker.';

create function portal.delegation_options()
returns table (kind text, code text, id uuid, name_en text, name_te text, level integer)
language sql
stable
security invoker
set search_path = ''
as $$
  select 'capability'::text, c.code, null::uuid, c.name_en, c.name_te, c.sort_order
    from config.delegable_capabilities c where c.deleted_at is null and c.record_status = 'active'
  union all
  select 'capability', 'settings.write:' || d.key, null, d.label_en, d.label_te, 1000 + d.sort_order
    from config.setting_definitions d
   where d.deleted_at is null and d.record_status = 'active' and d.district_override and d.district_permission is not null
     and d.editable_in_portal
  union all
  select 'role', r.key, r.id, r.name_en, r.name_te, r.level
    from iam.roles r
   where r.district_id is null and r.deleted_at is null
     and not exists (select 1 from iam.role_permissions rp where rp.role_id = r.id and rp.permission_code = 'platform.full_control')
   order by 1, 6, 2;
$$;

comment on function portal.delegation_options() is 'Choices for a new delegation row: delegable capabilities (catalogue + settings.write:<key> of district-overridable settings) and role templates (not the Super Admin, whom nothing restricts). Security invoker.';

create function core.delegable_capability(p_capability text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from config.delegable_capabilities c where c.code = p_capability and c.deleted_at is null and c.record_status = 'active')
      or exists (select 1 from config.setting_definitions d
                  where p_capability = 'settings.write:' || d.key and d.deleted_at is null and d.record_status = 'active'
                    and d.district_override and d.district_permission is not null and d.editable_in_portal);
$$;

comment on function core.delegable_capability(text) is 'True for a capability the Delegation screen may add: one of config.delegable_capabilities or settings.write:<key> of a district-overridable setting.';

create function portal.delegation_save(
  p_district_code text, p_id uuid, p_row_version integer, p_capability text, p_role_id uuid, p_scope text, p_effect text, p_reason text)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := portal.settings_district(p_district_code);
  v_target   uuid;
  v_reason   text := nullif(btrim(coalesce(p_reason, '')), '');
  v_row      core.delegation_policies%rowtype;
  v_id       uuid;
begin
  if v_district is null or not authz.can('platform.delegation.manage', null, null) then
    raise exception using errcode = '42501', message = 'delegation: only the Super Admin changes delegation policies';
  end if;
  if p_effect is null or p_effect not in ('allow', 'request', 'deny') then
    raise exception using errcode = '22023', message = 'delegation: effect must be allow, request or deny';
  end if;
  if v_reason is null or length(v_reason) > 500 then
    raise exception using errcode = '22023', message = 'delegation: a reason is required (up to 500 characters)';
  end if;

  if p_id is not null then
    update core.delegation_policies d set effect = p_effect, reason = v_reason
     where d.id = p_id and d.row_version = p_row_version and d.deleted_at is null
       and (d.district_id is null or d.district_id = v_district)
    returning d.id into v_id;
    if v_id is null then
      if exists (select 1 from core.delegation_policies d where d.id = p_id and d.deleted_at is null) then
        raise exception using errcode = '40001', message = 'delegation: someone else changed this row first';
      end if;
      raise exception using errcode = 'P0002', message = 'delegation: unknown row';
    end if;
    return v_id;
  end if;

  if p_scope is null or p_scope not in ('all', 'district') then
    raise exception using errcode = '22023', message = 'delegation: scope must be all or district';
  end if;
  if p_capability is null or not core.delegable_capability(p_capability) then
    raise exception using errcode = '22023', message = 'delegation: unknown capability';
  end if;
  if p_role_id is null or not exists (
       select 1 from iam.roles r where r.id = p_role_id and r.district_id is null and r.deleted_at is null
          and not exists (select 1 from iam.role_permissions rp where rp.role_id = r.id and rp.permission_code = 'platform.full_control')) then
    raise exception using errcode = '22023', message = 'delegation: unknown role template';
  end if;
  v_target := case when p_scope = 'district' then v_district end;
  select * into v_row from core.delegation_policies d
   where d.capability = p_capability and d.grantee_role_id = p_role_id and d.district_id is not distinct from v_target;
  if found and v_row.deleted_at is null then
    raise exception using errcode = '23505', message = 'delegation: this role already has a row for the capability here; change it instead';
  elsif found then
    update core.delegation_policies d
       set effect = p_effect, reason = v_reason, limits = '{}'::jsonb, valid_from = null, valid_to = null, deleted_at = null
     where d.id = v_row.id
    returning d.id into v_id;
  else
    insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, limits, reason)
    values (p_capability, p_role_id, v_target, p_effect, '{}'::jsonb, v_reason)
    returning id into v_id;
  end if;
  return v_id;
end;
$$;

comment on function portal.delegation_save(text, uuid, integer, text, uuid, text, text, text) is 'Super Admin (platform.delegation.manage): changes the effect and reason of a row (p_id + p_row_version), or adds a row for a capability and role template in every district (scope all) or as an exception for this district (scope district), with no limits. A reason is required. RLS on core.delegation_policies; audited. Security invoker.';

create function portal.delegation_remove(p_district_code text, p_id uuid, p_row_version integer, p_reason text)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := portal.settings_district(p_district_code);
  v_reason   text := nullif(btrim(coalesce(p_reason, '')), '');
begin
  if v_district is null or not authz.can('platform.delegation.manage', null, null) then
    raise exception using errcode = '42501', message = 'delegation: only the Super Admin changes delegation policies';
  end if;
  if v_reason is null or length(v_reason) > 500 then
    raise exception using errcode = '22023', message = 'delegation: a reason is required (up to 500 characters)';
  end if;
  update core.delegation_policies d set deleted_at = now(), reason = v_reason
   where d.id = p_id and d.row_version = p_row_version and d.deleted_at is null
     and (d.district_id is null or d.district_id = v_district);
  if not found then
    raise exception using errcode = '40001', message = 'delegation: someone else changed this row first';
  end if;
  return true;
end;
$$;

comment on function portal.delegation_remove(text, uuid, integer, text) is 'Super Admin: removes a delegation row (soft delete) with a reason; the power goes back to the Super Admin (or to the all-district row when a district exception is removed). Audited. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Grants: signed-in users and service jobs only (functions are created with PUBLIC execute by default).
-- ---------------------------------------------------------------------------------------------
revoke execute on function
  portal.settings_district(text), core.delegated_roles(text, uuid), portal.settings_list(text),
  portal.settings_save(text, text, text, text, integer), portal.settings_reset(text, text, integer),
  core.setting_history(uuid, text), portal.settings_history(text, text), config.suggestible_role(text),
  portal.designations_list(), portal.designation_role_options(), portal.designation_confirm(text, text, integer),
  core.capability_name(text), portal.delegation_overview(text), portal.delegation_options(), core.delegable_capability(text),
  portal.delegation_save(text, uuid, integer, text, uuid, text, text, text), portal.delegation_remove(text, uuid, integer, text)
  from public;
grant execute on function
  portal.settings_district(text), core.delegated_roles(text, uuid), portal.settings_list(text),
  portal.settings_save(text, text, text, text, integer), portal.settings_reset(text, text, integer),
  core.setting_history(uuid, text), portal.settings_history(text, text), config.suggestible_role(text),
  portal.designations_list(), portal.designation_role_options(), portal.designation_confirm(text, text, integer),
  core.capability_name(text), portal.delegation_overview(text), portal.delegation_options(), core.delegable_capability(text),
  portal.delegation_save(text, uuid, integer, text, uuid, text, text, text), portal.delegation_remove(text, uuid, integer, text)
  to authenticated, service_role;
