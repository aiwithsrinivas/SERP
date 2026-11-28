-- Module: platform-control · Portal functions of the Platform Control screens (DATABASE_DESIGN §3.5; ADR-11, ADR-22,
-- ADR-26; OPEN_DECISIONS #365-#379): districts (list, record, names, branding and contact, status with a reason, domains),
-- onboarding from the LGD district list, modules (registry, per-district lifecycle), the module states the shell uses,
-- feature flags and maintenance mode. Every function is security invoker, so RLS decides every row; the explicit checks
-- below only turn "nothing visible" into a clear refusal. Errors: 42501 not allowed, 22023 invalid, 23514 dependency or
-- core module, 23505 hostname taken, 40001 someone else saved first, P0002 not found.

-- ---------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------
create function portal.platform_require(p_permission text)
returns void
language plpgsql
stable
security invoker
set search_path = ''
as $$
begin
  if not authz.can(p_permission, null, null) then
    raise exception using errcode = '42501', message = 'platform: only the Platform Super Admin may do this';
  end if;
end;
$$;

comment on function portal.platform_require(text) is 'Refuses (42501) unless the caller holds a state-wide platform permission (the Super Admin holds every one).';

-- Effective status of every module in a district, with the counts the lists show. Security invoker over RLS-visible rows.
create function portal.platform_district_module_counts(p_district_id uuid)
returns table (enabled_count integer, off_count integer)
language sql
stable
security invoker
set search_path = ''
as $$
  select count(*) filter (where core.module_status(m.key, p_district_id) = 'enabled')::integer,
         count(*) filter (where core.module_status(m.key, p_district_id) <> 'enabled')::integer
    from core.modules m
   where not m.is_core and m.deleted_at is null;
$$;

comment on function portal.platform_district_module_counts(uuid) is 'Non-core modules enabled / not enabled (disabled or archived) in a district.';

-- ---------------------------------------------------------------------------------------------
-- Districts
-- ---------------------------------------------------------------------------------------------
create function portal.platform_overview()
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
begin
  perform portal.platform_require('platform.district.manage');
  return jsonb_build_object(
    'districts', (select coalesce(jsonb_object_agg(x.status, x.n), '{}'::jsonb)
                    from (select d.status, count(*) as n from core.districts d where d.deleted_at is null group by d.status) x),
    'onboarded', (select count(*) from core.districts d where d.deleted_at is null and d.onboarded_at is not null),
    'modules', (select count(*) from core.modules m where m.deleted_at is null),
    'flags', (select count(*) from core.feature_flags f where f.district_id is null and f.deleted_at is null),
    'flags_on', (select count(*) from core.feature_flags f where f.district_id is null and f.deleted_at is null
                   and f.enabled and f.record_status = 'active'),
    'maintenance', core.maintenance_mode(null),
    'maintenance_districts', (select count(*) from core.settings s
                               where s.key = 'platform.maintenance.mode' and s.district_id is not null and s.deleted_at is null
                                 and s.value #>> '{}' in ('banner', 'read_only'))
  );
end;
$$;

comment on function portal.platform_overview() is 'Platform Control overview: districts per status, onboarded count, modules, flags (on), platform maintenance mode and districts with their own maintenance. Needs platform.district.manage.';

create function portal.platform_districts()
returns table (
  id uuid, code text, name_en text, name_te text, lgd_code text, status text, default_locale text, onboarded boolean,
  onboarded_at timestamptz, status_reason text, status_changed_at timestamptz, domains_total integer, domains_active integer,
  primary_hostname text, modules_enabled integer, modules_off integer, maintenance text, row_version integer
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
begin
  perform portal.platform_require('platform.district.manage');
  return query
  select d.id, d.code, d.name_en, d.name_te, d.lgd_code, d.status, d.default_locale, d.onboarded_at is not null,
         d.onboarded_at, d.status_reason, d.status_changed_at,
         (select count(*)::integer from core.district_domains x where x.district_id = d.id and x.deleted_at is null),
         (select count(*)::integer from core.district_domains x where x.district_id = d.id and x.deleted_at is null and x.status = 'active'),
         (select x.hostname from core.district_domains x where x.district_id = d.id and x.deleted_at is null and x.is_primary),
         c.enabled_count, c.off_count, core.maintenance_mode(d.id), d.row_version
    from core.districts d
    cross join lateral portal.platform_district_module_counts(d.id) c
   where d.deleted_at is null
   order by (d.status in ('pilot', 'live')) desc, d.name_en;
end;
$$;

comment on function portal.platform_districts() is 'Platform Control → Districts: every district with status, onboarding, domains (total, active, primary), module counts and maintenance in force. Needs platform.district.manage.';

create function portal.platform_district(p_district_code text)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  d core.districts%rowtype;
begin
  perform portal.platform_require('platform.district.manage');
  select * into d from core.districts x where x.code = p_district_code and x.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'platform: unknown district';
  end if;
  return jsonb_build_object(
    'id', d.id, 'code', d.code, 'name_en', d.name_en, 'name_te', d.name_te, 'lgd_code', d.lgd_code, 'status', d.status,
    'status_reason', d.status_reason, 'status_changed_at', d.status_changed_at,
    'status_changed_by', (select p.full_name from iam.profiles p where p.id = d.status_changed_by),
    'onboarded_at', d.onboarded_at, 'onboarded_by', (select p.full_name from iam.profiles p where p.id = d.onboarded_by),
    'branding', d.branding, 'contact', d.contact, 'default_locale', d.default_locale, 'source_system', d.source_system,
    'row_version', d.row_version, 'updated_at', d.updated_at,
    'maintenance', core.maintenance_mode(d.id),
    'domains', coalesce((select jsonb_agg(jsonb_build_object('hostname', x.hostname, 'is_primary', x.is_primary, 'status', x.status,
                                                            'row_version', x.row_version, 'updated_at', x.updated_at)
                                          order by x.is_primary desc, x.hostname)
                           from core.district_domains x where x.district_id = d.id and x.deleted_at is null), '[]'::jsonb),
    'modules', (select jsonb_build_object('enabled', c.enabled_count, 'off', c.off_count) from portal.platform_district_module_counts(d.id) c)
  );
end;
$$;

comment on function portal.platform_district(text) is 'Platform Control → district record: names, LGD code, status with reason and stamp, onboarding, branding, contact, locale, domains and module counts. Needs platform.district.manage.';

create function portal.platform_district_save(
  p_district_code text, p_row_version integer, p_name_en text, p_name_te text, p_default_locale text, p_branding text, p_contact text
)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  d         core.districts%rowtype;
  v_branding jsonb;
  v_contact  jsonb;
  v_problem  text;
  v_version  integer;
begin
  perform portal.platform_require('platform.district.manage');
  select * into d from core.districts x where x.code = p_district_code and x.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'platform: unknown district';
  end if;
  if p_row_version is distinct from d.row_version then
    raise exception using errcode = '40001', message = 'platform: someone else changed this district first';
  end if;
  if p_name_en is null or length(btrim(p_name_en)) not between 2 and 120 then
    raise exception using errcode = '22023', message = 'platform: the English name must be 2-120 characters';
  end if;
  if p_name_te is not null and length(p_name_te) > 200 then
    raise exception using errcode = '22023', message = 'platform: the Telugu name is too long';
  end if;
  if p_default_locale is null or p_default_locale not in ('te', 'en') then
    raise exception using errcode = '22023', message = 'platform: the default language must be te or en';
  end if;
  begin
    v_branding := coalesce(p_branding, '{}')::jsonb;
    v_contact := coalesce(p_contact, '{}')::jsonb;
  exception when others then
    raise exception using errcode = '22023', message = 'platform: branding and contact must be JSON objects';
  end;
  v_problem := coalesce(core.district_profile_problem('branding', v_branding), core.district_profile_problem('contact', v_contact));
  if v_problem is not null then
    raise exception using errcode = '22023', message = format('platform: the branding or contact value is not valid (%s)', v_problem);
  end if;
  -- Only the known keys change; JSON null removes a key; keys the form does not know are kept.
  update core.districts x
     set name_en = btrim(p_name_en),
         name_te = nullif(btrim(p_name_te), ''),
         default_locale = p_default_locale,
         branding = jsonb_strip_nulls((x.branding - array(select jsonb_object_keys(v_branding))) || v_branding),
         contact = jsonb_strip_nulls((x.contact - array(select jsonb_object_keys(v_contact))) || v_contact)
   where x.id = d.id and x.row_version = p_row_version
  returning x.row_version into v_version;
  if v_version is null then
    raise exception using errcode = '40001', message = 'platform: someone else changed this district first';
  end if;
  return v_version;
end;
$$;

comment on function portal.platform_district_save(text, integer, text, text, text, text, text) is 'Super Admin: district names, default language and the known branding / contact keys (JSON text of {key: string|null}; core.district_profile_problem). Unknown keys already stored are kept. Audited by the core.districts trigger. Security invoker.';

create function portal.platform_district_status(
  p_district_code text, p_row_version integer, p_status text, p_reason text, p_confirm text
)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  d         core.districts%rowtype;
  v_version integer;
begin
  perform portal.platform_require('platform.district.manage');
  select * into d from core.districts x where x.code = p_district_code and x.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'platform: unknown district';
  end if;
  if p_status is null or p_status not in ('planned', 'onboarding', 'pilot', 'live', 'suspended') then
    raise exception using errcode = '22023', message = 'platform: unknown status';
  end if;
  if p_status = d.status then
    raise exception using errcode = '22023', message = 'platform: the district already has this status';
  end if;
  if p_reason is null or length(btrim(p_reason)) not between 3 and 500 then
    raise exception using errcode = '22023', message = 'platform: a reason of 3-500 characters is required';
  end if;
  if p_status = 'suspended' and p_confirm is distinct from d.code then
    raise exception using errcode = '22023', message = 'platform: type the district code to confirm the suspension';
  end if;
  if p_row_version is distinct from d.row_version then
    raise exception using errcode = '40001', message = 'platform: someone else changed this district first';
  end if;
  update core.districts x set status = p_status, status_reason = btrim(p_reason)
   where x.id = d.id and x.row_version = p_row_version
  returning x.row_version into v_version;
  if v_version is null then
    raise exception using errcode = '40001', message = 'platform: someone else changed this district first';
  end if;
  return v_version;
end;
$$;

comment on function portal.platform_district_status(text, integer, text, text, text) is 'Super Admin: changes a district''s status with a reason (suspended also needs the district code typed as p_confirm). The public site serves only pilot and live districts. Audited. Security invoker.';

create function portal.platform_domain_save(
  p_district_code text, p_hostname text, p_row_version integer, p_is_primary boolean, p_status text
)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid;
  v_host     text := lower(btrim(coalesce(p_hostname, '')));
  r          core.district_domains%rowtype;
  v_version  integer;
begin
  perform portal.platform_require('platform.district.manage');
  select x.id into v_district from core.districts x where x.code = p_district_code and x.deleted_at is null;
  if v_district is null then
    raise exception using errcode = 'P0002', message = 'platform: unknown district';
  end if;
  if length(v_host) not between 4 and 253
     or v_host !~ '^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$' then
    raise exception using errcode = '22023', message = 'platform: not a valid hostname';
  end if;
  if p_status is null or p_status not in ('pending', 'active', 'disabled') then
    raise exception using errcode = '22023', message = 'platform: unknown domain status';
  end if;
  select * into r from core.district_domains x where x.hostname = v_host;
  if found and r.district_id <> v_district then
    raise exception using errcode = '23505', message = 'platform: this hostname belongs to another district';
  end if;
  if coalesce(p_is_primary, false) then
    update core.district_domains x set is_primary = false
     where x.district_id = v_district and x.is_primary and x.hostname <> v_host;
  end if;
  if r.hostname is not null then
    if p_row_version is distinct from r.row_version then
      raise exception using errcode = '40001', message = 'platform: someone else changed this domain first';
    end if;
    update core.district_domains x
       set is_primary = coalesce(p_is_primary, false), status = p_status, deleted_at = null
     where x.hostname = v_host and x.row_version = p_row_version
    returning x.row_version into v_version;
    if v_version is null then
      raise exception using errcode = '40001', message = 'platform: someone else changed this domain first';
    end if;
  else
    if p_row_version is not null then
      raise exception using errcode = '40001', message = 'platform: someone else changed this domain first';
    end if;
    insert into core.district_domains (hostname, district_id, is_primary, status)
    values (v_host, v_district, coalesce(p_is_primary, false), p_status)
    returning row_version into v_version;
  end if;
  return v_version;
end;
$$;

comment on function portal.platform_domain_save(text, text, integer, boolean, text) is 'Super Admin: adds a hostname to a district or changes its status (pending | active | disabled) and primary flag. Configuration only: no DNS or hosting change is made. RLS: core.domain.manage (the Super Admin). Audited. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Onboarding
-- ---------------------------------------------------------------------------------------------
create function portal.platform_onboard_options()
returns table (id uuid, code text, name_en text, name_te text, lgd_code text, status text, mandals integer, villages integer)
language plpgsql
stable
security invoker
set search_path = ''
as $$
begin
  perform portal.platform_require('platform.district.manage');
  return query
  select d.id, d.code, d.name_en, d.name_te, d.lgd_code, d.status,
         (select count(*)::integer from geo.geo_units g where g.district_id = d.id and g.level = 'mandal' and g.valid_to is null and g.deleted_at is null),
         (select count(*)::integer from geo.geo_units g where g.district_id = d.id and g.level = 'village' and g.valid_to is null and g.deleted_at is null)
    from core.districts d
   where d.deleted_at is null and d.status = 'planned' and d.onboarded_at is null
     and exists (select 1 from geo.geo_units g where g.district_id = d.id and g.level = 'district' and g.valid_to is null and g.deleted_at is null)
   order by d.name_en;
end;
$$;

comment on function portal.platform_onboard_options() is 'Districts of the LGD list (a district unit in geo.geo_units) that are registered as planned and not onboarded yet, with their mandal and village counts. Needs platform.district.manage.';

create function portal.platform_onboard(p_district_code text, p_name_te text, p_default_locale text, p_modules text)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  d          core.districts%rowtype;
  v_list     jsonb;
  v_on       text[];
  v_added    text[];
  v_left     text[];
  v_key      text;
  v_progress boolean;
  v_written  integer := 0;
begin
  perform portal.platform_require('platform.district.manage');
  select * into d from core.districts x where x.code = p_district_code and x.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'platform: unknown district';
  end if;
  if d.status <> 'planned' or d.onboarded_at is not null then
    raise exception using errcode = '22023', message = 'platform: only a planned district that is not onboarded yet can be onboarded';
  end if;
  if p_default_locale is null or p_default_locale not in ('te', 'en') then
    raise exception using errcode = '22023', message = 'platform: the default language must be te or en';
  end if;
  if p_name_te is not null and length(p_name_te) > 200 then
    raise exception using errcode = '22023', message = 'platform: the Telugu name is too long';
  end if;
  begin
    v_list := coalesce(p_modules::jsonb, core.setting('platform.onboarding.default_modules', null), '[]'::jsonb);
  exception when others then
    raise exception using errcode = '22023', message = 'platform: the module list must be a JSON array of module keys';
  end;
  if jsonb_typeof(v_list) <> 'array' then
    raise exception using errcode = '22023', message = 'platform: the module list must be a JSON array of module keys';
  end if;
  select array_agg(distinct e) into v_on from jsonb_array_elements_text(v_list) e;
  v_on := coalesce(v_on, '{}');
  if exists (select 1 from unnest(v_on) k where not exists (select 1 from core.modules m where m.key = k and m.deleted_at is null)) then
    raise exception using errcode = '22023', message = 'platform: the module list names an unknown module';
  end if;
  -- Close the list over dependencies (a module never starts without what it needs).
  loop
    select array_agg(distinct dep) into v_added
      from core.modules m, unnest(m.depends_on) dep
     where m.key = any (v_on) and not (dep = any (v_on));
    exit when v_added is null;
    v_on := v_on || v_added;
  end loop;

  update core.districts x
     set name_te = coalesce(nullif(btrim(p_name_te), ''), x.name_te), default_locale = p_default_locale,
         onboarded_at = now(), onboarded_by = (select auth.uid())
   where x.id = d.id;

  -- Enabled rows first, each after the modules it needs; then the rest disabled, each after the modules that need it. So
  -- every row passes the lifecycle guard (district_modules_20_guard), even over rows left from an earlier configuration.
  select array_agg(m.key) into v_left from core.modules m
   where not m.is_core and m.deleted_at is null and m.key = any (v_on);
  v_left := coalesce(v_left, '{}');
  loop
    v_progress := false;
    foreach v_key in array v_left loop
      if not exists (select 1 from core.modules y, unnest(y.depends_on) dep
                      where y.key = v_key and dep = any (v_left) and dep <> v_key) then
        insert into core.district_modules (district_id, module_key, status) values (d.id, v_key, 'enabled')
        on conflict (district_id, module_key) do update set status = 'enabled', deleted_at = null;
        v_written := v_written + 1;
        v_left := array_remove(v_left, v_key);
        v_progress := true;
      end if;
    end loop;
    exit when not v_progress or cardinality(v_left) = 0;
  end loop;
  if cardinality(v_left) > 0 then
    raise exception using errcode = '23514', message = 'platform: the module dependencies form a cycle';
  end if;

  select array_agg(m.key) into v_left from core.modules m
   where not m.is_core and m.deleted_at is null and not (m.key = any (v_on));
  v_left := coalesce(v_left, '{}');
  loop
    v_progress := false;
    foreach v_key in array v_left loop
      if not exists (select 1 from core.modules y
                      where v_key = any (y.depends_on) and y.key = any (v_left) and y.key <> v_key) then
        insert into core.district_modules (district_id, module_key, status) values (d.id, v_key, 'disabled')
        on conflict (district_id, module_key) do update set status = 'disabled', deleted_at = null;
        v_written := v_written + 1;
        v_left := array_remove(v_left, v_key);
        v_progress := true;
      end if;
    end loop;
    exit when not v_progress or cardinality(v_left) = 0;
  end loop;
  if cardinality(v_left) > 0 then
    raise exception using errcode = '23514', message = 'platform: the module dependencies form a cycle';
  end if;
  return v_written;
end;
$$;

comment on function portal.platform_onboard(text, text, text, text) is 'Super Admin: onboards a planned district from the LGD list. Keeps it planned (nothing public until pilot or live), sets the Telugu name and default language, and writes a core.district_modules row for every non-core module: enabled for p_modules (JSON array; null = setting platform.onboarding.default_modules) plus their dependencies, disabled for the rest. Returns the rows written. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Modules
-- ---------------------------------------------------------------------------------------------
create function portal.platform_modules()
returns table (
  key text, name_en text, name_te text, kind text, is_core boolean, depends_on text[], required_by text[], version text,
  record_status text, districts_enabled integer, districts_disabled integer, districts_archived integer
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
begin
  if not (authz.can('platform.module.manage', null, null) or authz.can_anywhere('core.module.enable')) then
    raise exception using errcode = '42501', message = 'platform: you are not allowed to see the module registry';
  end if;
  return query
  select m.key, m.name_en, m.name_te, m.kind, m.is_core, m.depends_on,
         coalesce((select array_agg(x.key order by x.key) from core.modules x where m.key = any (x.depends_on) and x.deleted_at is null), '{}'),
         m.version, m.record_status,
         (select count(*)::integer from core.districts d where d.deleted_at is null and core.module_status(m.key, d.id) = 'enabled'),
         (select count(*)::integer from core.districts d where d.deleted_at is null and core.module_status(m.key, d.id) = 'disabled'),
         (select count(*)::integer from core.districts d where d.deleted_at is null and core.module_status(m.key, d.id) = 'archived')
    from core.modules m
   where m.deleted_at is null
   order by m.is_core desc, m.kind, m.key;
end;
$$;

comment on function portal.platform_modules() is 'Module registry (from the manifests; read-only metadata): kind, core, dependencies both ways, version and how many districts run each module (over the districts the caller can see). Needs platform.module.manage or core.module.enable.';

create function portal.district_modules(p_district_code text)
returns table (
  module_key text, name_en text, name_te text, kind text, is_core boolean, depends_on text[], required_by text[],
  missing text[], status text, has_row boolean, row_version integer, updated_at timestamptz, updated_by_name text,
  can_manage boolean
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_district uuid := portal.settings_district(p_district_code);
  v_manage   boolean;
begin
  if v_district is null or not (authz.can('platform.module.manage', null, null) or authz.can_reach('core.module.enable', v_district, null)) then
    raise exception using errcode = '42501', message = 'platform: you are not allowed to see the modules of this district';
  end if;
  v_manage := authz.can('core.module.enable', v_district, null) and authz.delegated('module.enable', v_district);
  return query
  select m.key, m.name_en, m.name_te, m.kind, m.is_core, m.depends_on,
         coalesce((select array_agg(x.key order by x.key) from core.modules x
                    where m.key = any (x.depends_on) and x.deleted_at is null
                      and core.module_status(x.key, v_district) in ('enabled', 'archived')), '{}'),
         coalesce((select array_agg(dep order by dep) from unnest(m.depends_on) dep
                    where core.module_status(dep, v_district) is distinct from 'enabled'), '{}'),
         core.module_status(m.key, v_district),
         dm.id is not null and dm.deleted_at is null, dm.row_version, dm.updated_at,
         (select p.full_name from iam.profiles p where p.id = dm.updated_by),
         v_manage and not m.is_core
    from core.modules m
    left join core.district_modules dm on dm.module_key = m.key and dm.district_id = v_district
   where m.deleted_at is null
   order by m.is_core desc, m.kind, m.key;
end;
$$;

comment on function portal.district_modules(text) is 'Modules of one district: effective status, what each needs and what needs it here, the row version and who changed it, and whether the caller may change it (core.module.enable + delegated module.enable; the Super Admin always). Security invoker.';

create function portal.district_module_set(p_district_code text, p_module_key text, p_status text, p_row_version integer, p_confirm text)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := portal.settings_district(p_district_code);
  m          core.modules%rowtype;
  r          core.district_modules%rowtype;
  v_version  integer;
begin
  if v_district is null then
    raise exception using errcode = '42501', message = 'platform: you are not allowed to change the modules of this district';
  end if;
  if p_status is null or p_status not in ('enabled', 'disabled', 'archived') then
    raise exception using errcode = '22023', message = 'platform: unknown module status';
  end if;
  select * into m from core.modules x where x.key = p_module_key and x.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'platform: unknown module';
  end if;
  if m.is_core then
    raise exception using errcode = '23514', message = format('modules: %s is a core module and is always on', m.key);
  end if;
  if not (authz.can('core.module.enable', v_district, null) and authz.delegated('module.enable', v_district)) then
    raise exception using errcode = '42501', message = 'platform: you are not allowed to change the modules of this district';
  end if;
  if p_status = 'archived' and p_confirm is distinct from m.key then
    raise exception using errcode = '22023', message = 'platform: type the module key to confirm archiving';
  end if;
  select * into r from core.district_modules x where x.district_id = v_district and x.module_key = m.key;
  if found then
    if p_row_version is distinct from r.row_version then
      raise exception using errcode = '40001', message = 'platform: someone else changed this module first';
    end if;
    update core.district_modules x set status = p_status, deleted_at = null
     where x.id = r.id and x.row_version = p_row_version
    returning x.row_version into v_version;
    if v_version is null then
      raise exception using errcode = '40001', message = 'platform: someone else changed this module first';
    end if;
  else
    if p_row_version is not null then
      raise exception using errcode = '40001', message = 'platform: someone else changed this module first';
    end if;
    insert into core.district_modules (district_id, module_key, status) values (v_district, m.key, p_status)
    returning row_version into v_version;
  end if;
  return v_version;
end;
$$;

comment on function portal.district_module_set(text, text, text, integer, text) is 'Enables, disables (hidden, data kept) or archives (read-only; type the module key as p_confirm) a module in a district. Needs core.module.enable + delegated module.enable (the Super Admin always); the lifecycle guard checks dependencies and core modules. Audited. Security invoker.';

create function portal.module_states(p_district_code text)
returns table (module_key text, status text)
language sql
stable
security invoker
set search_path = ''
as $$
  select m.key, core.module_status(m.key, d.id)
    from core.districts d
    join core.modules m on m.deleted_at is null
   where d.id = portal.settings_district(p_district_code);
$$;

comment on function portal.module_states(text) is 'Effective status of every module in a district the caller can see (the portal shell hides disabled modules and refuses their routes); empty for a district the caller cannot see. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Feature flags
-- ---------------------------------------------------------------------------------------------
create function portal.platform_flags(p_district_code text)
returns table (
  key text, module_key text, module_name_en text, module_name_te text, name_en text, name_te text, description_en text,
  description_te text, record_status text, district_override boolean, global_enabled boolean, global_row_version integer,
  global_reason text, global_updated_at timestamptz, global_updated_by text, district_enabled boolean, district_row_version integer,
  district_reason text, district_updated_at timestamptz, district_updated_by text, effective boolean
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_district uuid := portal.settings_district(p_district_code);
begin
  perform portal.platform_require('platform.feature_flag.manage');
  if v_district is null then
    raise exception using errcode = 'P0002', message = 'platform: unknown district';
  end if;
  return query
  select g.key, g.module_key, m.name_en, m.name_te, g.name_en, g.name_te, g.description_en, g.description_te, g.record_status,
         g.district_override, g.enabled, g.row_version, g.reason, g.updated_at,
         (select p.full_name from iam.profiles p where p.id = g.updated_by),
         case when o.deleted_at is null then o.enabled end,
         case when o.deleted_at is null then o.row_version end,
         case when o.deleted_at is null then o.reason end,
         case when o.deleted_at is null then o.updated_at end,
         case when o.deleted_at is null then (select p.full_name from iam.profiles p where p.id = o.updated_by) end,
         core.feature_enabled(g.key, v_district)
    from core.feature_flags g
    left join core.modules m on m.key = g.module_key
    left join core.feature_flags o on o.key = g.key and o.district_id = v_district
   where g.district_id is null and g.deleted_at is null
   order by g.module_key, g.key;
end;
$$;

comment on function portal.platform_flags(text) is 'Feature flags screen: every flag with its global value and reason, this district''s own value (if any) and the value in force here. Needs platform.feature_flag.manage.';

create function portal.platform_flag_set(
  p_district_code text, p_key text, p_scope text, p_enabled boolean, p_reason text, p_row_version integer
)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := portal.settings_district(p_district_code);
  g          core.feature_flags%rowtype;
  r          core.feature_flags%rowtype;
  v_version  integer;
begin
  perform portal.platform_require('platform.feature_flag.manage');
  if v_district is null then
    raise exception using errcode = 'P0002', message = 'platform: unknown district';
  end if;
  if p_scope is null or p_scope not in ('platform', 'district') then
    raise exception using errcode = '22023', message = 'platform: scope must be platform or district';
  end if;
  if p_enabled is null then
    raise exception using errcode = '22023', message = 'platform: on or off is required';
  end if;
  if p_reason is null or length(btrim(p_reason)) not between 3 and 500 then
    raise exception using errcode = '22023', message = 'platform: a reason of 3-500 characters is required';
  end if;
  select * into g from core.feature_flags x where x.key = p_key and x.district_id is null and x.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'platform: unknown flag';
  end if;
  if p_scope = 'platform' then
    if p_row_version is distinct from g.row_version then
      raise exception using errcode = '40001', message = 'platform: someone else changed this flag first';
    end if;
    update core.feature_flags x set enabled = p_enabled, reason = btrim(p_reason)
     where x.id = g.id and x.row_version = p_row_version
    returning x.row_version into v_version;
  else
    if not g.district_override then
      raise exception using errcode = '23514', message = 'platform: this flag is the same in every district';
    end if;
    select * into r from core.feature_flags x where x.key = p_key and x.district_id = v_district;
    if found then
      if p_row_version is distinct from (case when r.deleted_at is null then r.row_version end) then
        raise exception using errcode = '40001', message = 'platform: someone else changed this flag first';
      end if;
      update core.feature_flags x set enabled = p_enabled, reason = btrim(p_reason), deleted_at = null
       where x.id = r.id
      returning x.row_version into v_version;
    else
      if p_row_version is not null then
        raise exception using errcode = '40001', message = 'platform: someone else changed this flag first';
      end if;
      insert into core.feature_flags (key, district_id, enabled, reason, source_system)
      values (p_key, v_district, p_enabled, btrim(p_reason), 'portal')
      returning row_version into v_version;
    end if;
  end if;
  if v_version is null then
    raise exception using errcode = '40001', message = 'platform: someone else changed this flag first';
  end if;
  return v_version;
end;
$$;

comment on function portal.platform_flag_set(text, text, text, boolean, text, integer) is 'Super Admin: sets a flag on or off globally (scope platform) or for this district (scope district, where the flag allows it), always with a reason; p_row_version is the version read (null for a new district value). Audited. Security invoker.';

create function portal.platform_flag_reset(p_district_code text, p_key text, p_reason text, p_row_version integer)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := portal.settings_district(p_district_code);
begin
  perform portal.platform_require('platform.feature_flag.manage');
  if v_district is null then
    raise exception using errcode = 'P0002', message = 'platform: unknown district';
  end if;
  if p_reason is null or length(btrim(p_reason)) not between 3 and 500 then
    raise exception using errcode = '22023', message = 'platform: a reason of 3-500 characters is required';
  end if;
  update core.feature_flags x set deleted_at = now(), reason = btrim(p_reason)
   where x.key = p_key and x.district_id = v_district and x.deleted_at is null and x.row_version = p_row_version;
  if not found then
    raise exception using errcode = '40001', message = 'platform: someone else changed this flag first';
  end if;
  return true;
end;
$$;

comment on function portal.platform_flag_reset(text, text, text, integer) is 'Super Admin: removes this district''s own value of a flag (soft delete, with a reason), so the global value applies again. Audited. Security invoker.';

create function portal.feature_enabled(p_district_code text, p_key text)
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$
  select coalesce((select core.feature_enabled(p_key, d.id) from (select portal.settings_district(p_district_code) as id) d
                    where d.id is not null), false);
$$;

comment on function portal.feature_enabled(text, text) is 'Whether a feature flag is on in a district the caller can see (core.feature_enabled); false for a district the caller cannot see. The server helper featureEnabled(key, district) calls this.';

-- ---------------------------------------------------------------------------------------------
-- Maintenance mode
-- ---------------------------------------------------------------------------------------------
create function portal.maintenance_status(p_district_code text)
returns table (mode text, message_en text, message_te text, read_only_for_me boolean)
language sql
stable
security invoker
set search_path = ''
as $$
  select core.maintenance_mode(d.id),
         core.setting('platform.maintenance.message_en', d.id) #>> '{}',
         core.setting('platform.maintenance.message_te', d.id) #>> '{}',
         authz.maintenance_blocks_writes(d.id)
    from (select portal.settings_district(p_district_code) as id) d
   where d.id is not null;
$$;

comment on function portal.maintenance_status(text) is 'Maintenance in force for a district the caller can see: mode (off | banner | read_only), the notice text (district value, else platform) and whether the caller''s writes are refused. Security invoker.';

create function portal.platform_maintenance()
returns table (
  scope text, district_code text, district_name_en text, district_name_te text, mode text, message_en text, message_te text,
  updated_at timestamptz, updated_by text
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
begin
  perform portal.platform_require('platform.maintenance.manage');
  return query
  with rows as (
    select s.district_id, s.key, s.value, s.updated_at, s.updated_by
      from core.settings s
     where s.key in ('platform.maintenance.mode', 'platform.maintenance.message_en', 'platform.maintenance.message_te')
       and s.deleted_at is null
  ), scopes as (
    select distinct r.district_id from rows r
    union select null::uuid
  )
  select case when sc.district_id is null then 'platform' else 'district' end,
         d.code, d.name_en, d.name_te,
         coalesce((select r.value #>> '{}' from rows r where r.district_id is not distinct from sc.district_id and r.key = 'platform.maintenance.mode'), 'off'),
         (select r.value #>> '{}' from rows r where r.district_id is not distinct from sc.district_id and r.key = 'platform.maintenance.message_en'),
         (select r.value #>> '{}' from rows r where r.district_id is not distinct from sc.district_id and r.key = 'platform.maintenance.message_te'),
         (select max(r.updated_at) from rows r where r.district_id is not distinct from sc.district_id),
         (select p.full_name from rows r join iam.profiles p on p.id = r.updated_by
           where r.district_id is not distinct from sc.district_id order by r.updated_at desc limit 1)
    from scopes sc
    left join core.districts d on d.id = sc.district_id
   order by (sc.district_id is not null), d.name_en;
end;
$$;

comment on function portal.platform_maintenance() is 'Maintenance screen: the platform value and every district with its own maintenance setting (mode and notice). Needs platform.maintenance.manage.';

create function portal.platform_maintenance_set(
  p_district_code text, p_scope text, p_mode text, p_message_en text, p_message_te text
)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid;
  v_target   uuid;
  v_key      text;
  v_value    jsonb;
begin
  perform portal.platform_require('platform.maintenance.manage');
  if p_scope is null or p_scope not in ('platform', 'district') then
    raise exception using errcode = '22023', message = 'platform: scope must be platform or district';
  end if;
  if p_mode is null or p_mode not in ('off', 'banner', 'read_only') then
    raise exception using errcode = '22023', message = 'platform: unknown maintenance mode';
  end if;
  if p_scope = 'district' then
    v_district := portal.settings_district(p_district_code);
    if v_district is null then
      raise exception using errcode = 'P0002', message = 'platform: unknown district';
    end if;
    v_target := v_district;
  end if;
  foreach v_key in array array['platform.maintenance.mode', 'platform.maintenance.message_en', 'platform.maintenance.message_te'] loop
    v_value := case v_key
                 when 'platform.maintenance.mode' then to_jsonb(p_mode)
                 when 'platform.maintenance.message_en' then coalesce(to_jsonb(nullif(btrim(p_message_en), '')), 'null'::jsonb)
                 else coalesce(to_jsonb(nullif(btrim(p_message_te), '')), 'null'::jsonb)
               end;
    if core.setting_value_problem(v_key, v_value) is not null then
      raise exception using errcode = '22023', message = format('platform: the maintenance value is not valid (%s)', core.setting_value_problem(v_key, v_value));
    end if;
    update core.settings s set value = v_value, deleted_at = null
     where s.key = v_key and s.district_id is not distinct from v_target;
    if not found then
      insert into core.settings (key, district_id, value, description)
      values (v_key, v_target, v_value, case when v_target is null then null else 'District maintenance set in Platform Control.' end);
    end if;
  end loop;
  return true;
end;
$$;

comment on function portal.platform_maintenance_set(text, text, text, text, text) is 'Super Admin: sets the platform maintenance (scope platform) or one district''s (scope district): mode off | banner | read_only and the notice in English and Telugu. RLS: authz.can_write_setting; values checked against config.setting_definitions. Audited by the core.settings trigger. Security invoker.';

create function portal.platform_maintenance_clear(p_district_code text)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := portal.settings_district(p_district_code);
begin
  perform portal.platform_require('platform.maintenance.manage');
  if v_district is null then
    raise exception using errcode = 'P0002', message = 'platform: unknown district';
  end if;
  update core.settings s set deleted_at = now()
   where s.district_id = v_district and s.deleted_at is null
     and s.key in ('platform.maintenance.mode', 'platform.maintenance.message_en', 'platform.maintenance.message_te');
  return true;
end;
$$;

comment on function portal.platform_maintenance_clear(text) is 'Super Admin: removes one district''s own maintenance values (soft delete); the platform value applies again. Audited. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Grants: signed-in users and service jobs only (functions are created with PUBLIC execute by default).
-- ---------------------------------------------------------------------------------------------
revoke execute on function
  portal.platform_require(text), portal.platform_district_module_counts(uuid), portal.platform_overview(), portal.platform_districts(),
  portal.platform_district(text), portal.platform_district_save(text, integer, text, text, text, text, text),
  portal.platform_district_status(text, integer, text, text, text), portal.platform_domain_save(text, text, integer, boolean, text),
  portal.platform_onboard_options(), portal.platform_onboard(text, text, text, text), portal.platform_modules(),
  portal.district_modules(text), portal.district_module_set(text, text, text, integer, text), portal.module_states(text),
  portal.platform_flags(text), portal.platform_flag_set(text, text, text, boolean, text, integer),
  portal.platform_flag_reset(text, text, text, integer), portal.feature_enabled(text, text), portal.maintenance_status(text),
  portal.platform_maintenance(), portal.platform_maintenance_set(text, text, text, text, text), portal.platform_maintenance_clear(text)
  from public;
grant execute on function
  portal.platform_require(text), portal.platform_district_module_counts(uuid), portal.platform_overview(), portal.platform_districts(),
  portal.platform_district(text), portal.platform_district_save(text, integer, text, text, text, text, text),
  portal.platform_district_status(text, integer, text, text, text), portal.platform_domain_save(text, text, integer, boolean, text),
  portal.platform_onboard_options(), portal.platform_onboard(text, text, text, text), portal.platform_modules(),
  portal.district_modules(text), portal.district_module_set(text, text, text, integer, text), portal.module_states(text),
  portal.platform_flags(text), portal.platform_flag_set(text, text, text, boolean, text, integer),
  portal.platform_flag_reset(text, text, text, integer), portal.feature_enabled(text, text), portal.maintenance_status(text),
  portal.platform_maintenance(), portal.platform_maintenance_set(text, text, text, text, text), portal.platform_maintenance_clear(text)
  to authenticated, service_role;
