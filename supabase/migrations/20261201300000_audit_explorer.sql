-- Module: audit · The Audit explorer read surface (DATABASE_DESIGN §11.1; PLATFORM_CONTROL_INTEGRATIONS_AI §1.1 "Complete audit";
-- SECURITY_DESIGN §1; GOVERNMENT_COMPLIANCE §3; OPEN_DECISIONS #380-#386).
--
-- audit.events keeps NO grant to anon or authenticated (§11). Staff read it only through the security-definer helpers below,
-- which apply the permission audit.event.read exactly like authz.can():
--   * the Super Admin (platform.full_control) reads everything, including platform events without a district;
--   * a holder of audit.event.read in a district reads that district's events only; when the holder's scope is a geography
--     (not the whole district), only events whose row carries a geo_path inside that scope (events without one are hidden);
--   * a state-wide holder (scope row without a district, e.g. the State Admin) may ask for every district at once; platform
--     events without a district stay with the Super Admin.
-- Values are masked on the way out by configuration (core.settings audit.masked_fields), on top of the redaction the row
-- trigger already applies (contacts, tokens, coordinates). ip_hash and user_agent are never returned.
-- The export is capped (core.settings audit.export.max_rows) and is itself written to the audit log (action 'export').
-- Keyset pagination on (at, id); dates are IST calendar days. Additive only: new functions and settings catalogue rows.

-- ---------------------------------------------------------------------------------------------
-- Settings catalogue entries (values are seeded from supabase/seed/data/settings.json)
-- ---------------------------------------------------------------------------------------------
insert into config.setting_definitions (key, module_key, sort_order, value_type, allowed_values, min_value, max_value, max_length,
  nullable, unit_en, unit_te, district_override, district_permission, editable_in_portal, label_en, label_te, help_en, help_te, source_note_en)
values
  ('audit.masked_fields', 'audit', 10, 'json', null, null, null, null, false, null, null,
   false, null, true,
   'Masked fields in the audit log', 'ఆడిట్ లాగ్‌లో దాచే ఫీల్డ్‌లు',
   'Columns whose values the Audit explorer and its export show as [masked]: an object of record type (schema.table, schema.* or * for every type) to a list of column names. Platform-wide; set by the Super Admin.',
   'ఆడిట్ ఎక్స్‌ప్లోరర్ మరియు దాని ఎగుమతిలో [masked]గా చూపే కాలమ్‌లు: రికార్డ్ రకం (schema.table, schema.* లేదా అన్నింటికీ *) నుండి కాలమ్ పేర్ల జాబితా. అన్ని జిల్లాలకు ఒకటే; సూపర్ అడ్మిన్ నిర్ణయిస్తారు.',
   'DATABASE_DESIGN §11.1; SECURITY_DESIGN §6; OPEN_DECISIONS #382'),
  ('audit.export.max_rows', 'audit', 20, 'integer', null, 100, 50000, null, false, 'events', 'ఈవెంట్‌లు',
   false, null, true,
   'Largest audit export', 'గరిష్ఠ ఆడిట్ ఎగుమతి',
   'Most events one CSV export of the Audit explorer contains (newest first). Every export is itself written to the audit log.',
   'ఆడిట్ ఎక్స్‌ప్లోరర్ ఒక CSV ఎగుమతిలో గరిష్ఠంగా ఎన్ని ఈవెంట్‌లు (కొత్తవి ముందు). ప్రతి ఎగుమతి ఆడిట్ లాగ్‌లో నమోదవుతుంది.',
   'DATABASE_DESIGN §11.1; OPEN_DECISIONS #384')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------
-- Helpers (schema audit; not exposed)
-- ---------------------------------------------------------------------------------------------
create function audit.mask(p_config jsonb, p_entity_type text, p_data jsonb)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_cols text[];
  v_col  text;
  v_out  jsonb := p_data;
begin
  if p_data is null or jsonb_typeof(p_data) <> 'object' or p_config is null or jsonb_typeof(p_config) <> 'object' then
    return p_data;
  end if;
  select coalesce(array_agg(distinct c.col), '{}'::text[]) into v_cols
    from unnest(array['*', split_part(coalesce(p_entity_type, ''), '.', 1) || '.*', coalesce(p_entity_type, '')]) as k(key)
    cross join lateral jsonb_array_elements_text(
      case when jsonb_typeof(p_config -> k.key) = 'array' then p_config -> k.key else '[]'::jsonb end) as c(col);
  foreach v_col in array v_cols loop
    if v_out ? v_col and (v_out -> v_col) <> 'null'::jsonb then
      v_out := jsonb_set(v_out, array[v_col], '"[masked]"'::jsonb);
    end if;
  end loop;
  return v_out;
end;
$$;

comment on function audit.mask(jsonb, text, jsonb) is 'Replaces the values of configured columns with "[masked]" (DATABASE_DESIGN §11.1). p_config is core.settings audit.masked_fields: {"*": [...], "schema.*": [...], "schema.table": [...]}; null values stay null. Pure.';

create function audit.event_geo_path(p_before jsonb, p_after jsonb)
returns extensions.ltree
language sql
immutable
set search_path = ''
as $$
  select case when x.p ~ '^[A-Za-z0-9_]+(\.[A-Za-z0-9_]+)*$' then x.p::extensions.ltree end
    from (select coalesce(p_after ->> 'geo_path', p_before ->> 'geo_path') as p) x;
$$;

comment on function audit.event_geo_path(jsonb, jsonb) is 'The geo_path the changed row carried (after, else before), or null when the event has none or it is not a valid path. Used to keep geography-scoped readers inside their scope.';

-- Who may read which events. Returns null (no access) or the reading mode.
create function audit.reader_mode(p_district_id uuid, p_all boolean)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    return null;
  end if;
  if coalesce(p_all, false) then
    if authz.has_full_control() then return 'platform'; end if;
    if authz.can('audit.event.read', null, null) then return 'state'; end if;
    return null;
  end if;
  if p_district_id is null or not authz.can_reach('audit.event.read', p_district_id, null) then
    return null;
  end if;
  return case when authz.can('audit.event.read', p_district_id, null) then 'district' else 'geography' end;
end;
$$;

comment on function audit.reader_mode(uuid, boolean) is 'Reading mode of the signed-in user for the Audit explorer: platform (Super Admin, every district and platform events), state (state-wide audit.event.read, every district), district (audit.event.read over the whole district), geography (audit.event.read over part of the district: events with a geo_path inside the scope only), or null (no access).';

create function audit.explore(
  p_district_id uuid, p_all boolean, p_from timestamptz, p_to timestamptz, p_entity text, p_action text, p_actor uuid,
  p_record text, p_event_id uuid, p_before_at timestamptz, p_before_id uuid, p_limit integer)
returns table (id uuid, at timestamptz, district_id uuid, district_code text, action text, entity_type text, entity_id text,
               actor_user_id uuid, actor_name text, actor_role_keys text[], before jsonb, after jsonb, request_id text)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_mode  text := audit.reader_mode(p_district_id, p_all);
  v_all   boolean := coalesce(p_all, false);
  v_cfg   jsonb := coalesce(core.setting('audit.masked_fields'), '{}'::jsonb);
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 50000);
  v_uid   uuid := auth.uid();
begin
  if v_mode is null then
    raise exception using errcode = '42501', message = 'audit: reading the audit log needs audit.event.read for this district';
  end if;
  if p_from is null or p_to is null or p_from >= p_to then
    raise exception using errcode = '22023', message = 'audit: give a date range that ends after it starts';
  end if;
  if p_entity is not null and p_entity !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)?$' then
    raise exception using errcode = '22023', message = 'audit: unknown record type';
  end if;
  if p_action is not null and p_action !~ '^[a-z][a-z_]*$' then
    raise exception using errcode = '22023', message = 'audit: unknown action';
  end if;
  if (p_before_at is null) <> (p_before_id is null) then
    raise exception using errcode = '22023', message = 'audit: the page cursor needs both its time and id';
  end if;

  return query
    select e.id, e.at, e.district_id, d.code, e.action, e.entity_type, e.entity_id, e.actor_user_id,
           case when e.actor_user_id is not null and (e.actor_user_id = v_uid or authz.can_read_profile(e.actor_user_id))
                then p.full_name end,
           e.actor_role_keys,
           audit.mask(v_cfg, e.entity_type, e.before),
           audit.mask(v_cfg, e.entity_type, e.after),
           e.request_id
      from audit.events e
      left join core.districts d on d.id = e.district_id
      left join iam.profiles p on p.id = e.actor_user_id
     where e.at >= p_from and e.at < p_to
       and (case when v_all then (e.district_id is not null or v_mode = 'platform') else e.district_id = p_district_id end)
       and (v_mode <> 'geography' or authz.can('audit.event.read', e.district_id, audit.event_geo_path(e.before, e.after)))
       and (p_entity is null or e.entity_type = p_entity
            or (position('.' in p_entity) = 0 and split_part(e.entity_type, '.', 1) = p_entity))
       and (p_action is null or e.action = p_action)
       and (p_actor is null or e.actor_user_id = p_actor)
       and (p_record is null or e.entity_id = p_record)
       and (p_event_id is null or e.id = p_event_id)
       and (p_before_at is null or (e.at, e.id) < (p_before_at, p_before_id))
     order by e.at desc, e.id desc
     limit v_limit;
end;
$$;

comment on function audit.explore(uuid, boolean, timestamptz, timestamptz, text, text, uuid, text, uuid, timestamptz, uuid, integer) is 'Security definer (audit.events has no user grants). Events the signed-in user may read (audit.reader_mode: one district, or every district for state-wide readers; platform events for the Super Admin only; geography-scoped readers see events whose row geo_path is inside their scope), filtered by time range, record type (schema or schema.table), action, actor, record id or event id, newest first, keyset after (p_before_at, p_before_id). before/after masked by audit.masked_fields; actor names only when the caller may read the profile. 42501 without access, 22023 on bad filters.';

create function audit.ist_range(p_from date, p_to date)
returns table (from_at timestamptz, to_at timestamptz)
language plpgsql
immutable
set search_path = ''
as $$
begin
  if p_from is null or p_to is null or p_to < p_from then
    raise exception using errcode = '22023', message = 'audit: give a date range that ends after it starts';
  end if;
  if p_to - p_from > 400 then
    raise exception using errcode = '22023', message = 'audit: the date range is longer than 400 days';
  end if;
  return query select (p_from::timestamp at time zone 'Asia/Kolkata'), ((p_to + 1)::timestamp at time zone 'Asia/Kolkata');
end;
$$;

comment on function audit.ist_range(date, date) is 'The half-open time range [from 00:00 IST, day after to 00:00 IST) of two IST calendar dates; at most 400 days (22023 otherwise).';

create function audit.export_events(
  p_district_id uuid, p_all boolean, p_from date, p_to date, p_entity text, p_action text, p_actor uuid, p_record text)
returns table (id uuid, at timestamptz, district_id uuid, district_code text, action text, entity_type text, entity_id text,
               actor_user_id uuid, actor_name text, actor_role_keys text[], before jsonb, after jsonb, request_id text)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_cap  integer := least(greatest(coalesce((core.setting('audit.export.max_rows') #>> '{}')::integer, 5000), 1), 50000);
  v_from timestamptz;
  v_to   timestamptz;
  v_n    integer;
begin
  select r.from_at, r.to_at into v_from, v_to from audit.ist_range(p_from, p_to) r;
  return query
    select x.* from audit.explore(p_district_id, p_all, v_from, v_to, p_entity, p_action, p_actor, p_record, null, null, null, v_cap) x;
  get diagnostics v_n = row_count;
  perform audit.log_event('export', 'audit.events', null, case when coalesce(p_all, false) then null else p_district_id end,
    jsonb_build_object('rows', v_n, 'cap', v_cap, 'capped', v_n >= v_cap, 'all_districts', coalesce(p_all, false),
                       'from', p_from, 'to', p_to, 'entity', p_entity, 'action', p_action, 'actor', p_actor, 'record', p_record));
  return;
end;
$$;

comment on function audit.export_events(uuid, boolean, date, date, text, text, uuid, text) is 'Security definer. The filtered events of audit.explore for a CSV export (IST dates), at most core.settings audit.export.max_rows (newest first), and an app event ''export'' on audit.events with the filters and the number of rows (the export is itself audited).';

-- ---------------------------------------------------------------------------------------------
-- Portal functions (security invoker; the district comes from core.districts RLS)
-- ---------------------------------------------------------------------------------------------
create function portal.audit_district(p_district_code text)
returns uuid
language sql
stable
security invoker
set search_path = ''
as $$
  select d.id from core.districts d where d.code = p_district_code and d.deleted_at is null;
$$;

comment on function portal.audit_district(text) is 'District id for a code the caller can see (core.districts RLS); null otherwise.';

create function portal.audit_scope(p_district_code text)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select jsonb_build_object(
    'district', audit.reader_mode(portal.audit_district(p_district_code), false),
    'all_districts', audit.reader_mode(null, true),
    'export_max_rows', coalesce((core.setting('audit.export.max_rows') #>> '{}')::integer, 5000));
$$;

comment on function portal.audit_scope(text) is 'What the caller may read in the Audit explorer: the reading mode in this district (district | geography | null), across districts (platform | state | null) and the export cap. Security invoker.';

create function portal.audit_events(
  p_district_code text, p_all boolean, p_from date, p_to date, p_entity text, p_action text, p_actor uuid, p_record text,
  p_before_at timestamptz, p_before_id uuid, p_limit integer)
returns table (id uuid, at timestamptz, district_id uuid, district_code text, action text, entity_type text, entity_id text,
               actor_user_id uuid, actor_name text, actor_role_keys text[], before jsonb, after jsonb, request_id text)
language sql
stable
security invoker
set search_path = ''
as $$
  select x.*
    from audit.ist_range(p_from, p_to) r
    cross join lateral audit.explore(portal.audit_district(p_district_code), p_all, r.from_at, r.to_at, nullif(btrim(p_entity), ''),
                                     nullif(btrim(p_action), ''), p_actor, nullif(btrim(p_record), ''), null, p_before_at, p_before_id,
                                     least(greatest(coalesce(p_limit, 50), 1), 200)) x;
$$;

comment on function portal.audit_events(text, boolean, date, date, text, text, uuid, text, timestamptz, uuid, integer) is 'One page (at most 200, default 50) of the Audit explorer: events of the district (or every district with p_all for state-wide readers) between two IST dates, filtered and masked by audit.explore; the next page starts before the last row''s (at, id). Security invoker.';

create function portal.audit_event(p_district_code text, p_all boolean, p_id uuid)
returns table (id uuid, at timestamptz, district_id uuid, district_code text, action text, entity_type text, entity_id text,
               actor_user_id uuid, actor_name text, actor_role_keys text[], before jsonb, after jsonb, request_id text)
language sql
stable
security invoker
set search_path = ''
as $$
  select x.* from audit.explore(portal.audit_district(p_district_code), p_all, '-infinity'::timestamptz, 'infinity'::timestamptz,
                                null, null, null, null, p_id, null, null, 1) x
   where p_id is not null;
$$;

comment on function portal.audit_event(text, boolean, uuid) is 'One event of the Audit explorer by id (masked), only when the caller may read it under the same rules as the list; no row otherwise. Security invoker.';

create function portal.audit_export(
  p_district_code text, p_all boolean, p_from date, p_to date, p_entity text, p_action text, p_actor uuid, p_record text)
returns table (id uuid, at timestamptz, district_id uuid, district_code text, action text, entity_type text, entity_id text,
               actor_user_id uuid, actor_name text, actor_role_keys text[], before jsonb, after jsonb, request_id text)
language sql
volatile
security invoker
set search_path = ''
as $$
  select x.* from audit.export_events(portal.audit_district(p_district_code), p_all, p_from, p_to, nullif(btrim(p_entity), ''),
                                      nullif(btrim(p_action), ''), p_actor, nullif(btrim(p_record), '')) x;
$$;

comment on function portal.audit_export(text, boolean, date, date, text, text, uuid, text) is 'The filtered events for the CSV export (capped by audit.export.max_rows, masked); writes the ''export'' audit event. Security invoker over audit.export_events.';

create function portal.audit_entity_types()
returns table (entity_type text, module text)
language sql
stable
security invoker
set search_path = ''
as $$
  select distinct n.nspname || '.' || c.relname, n.nspname::text
    from pg_catalog.pg_trigger t
    join pg_catalog.pg_class c on c.oid = t.tgrelid
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
   where t.tgfoid = 'audit.tg_row_change()'::regprocedure and not t.tgisinternal
   order by 1;
$$;

comment on function portal.audit_entity_types() is 'Record types the audit trigger writes (every table with audit.tg_row_change), with their schema (module filter of the Audit explorer). Catalogue data only; no rows of audit.events.';

-- ---------------------------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------------------------
revoke execute on function
  audit.mask(jsonb, text, jsonb), audit.event_geo_path(jsonb, jsonb), audit.reader_mode(uuid, boolean),
  audit.explore(uuid, boolean, timestamptz, timestamptz, text, text, uuid, text, uuid, timestamptz, uuid, integer),
  audit.ist_range(date, date), audit.export_events(uuid, boolean, date, date, text, text, uuid, text),
  portal.audit_district(text), portal.audit_scope(text),
  portal.audit_events(text, boolean, date, date, text, text, uuid, text, timestamptz, uuid, integer),
  portal.audit_event(text, boolean, uuid), portal.audit_export(text, boolean, date, date, text, text, uuid, text),
  portal.audit_entity_types()
  from public;
grant execute on function
  audit.mask(jsonb, text, jsonb), audit.event_geo_path(jsonb, jsonb), audit.reader_mode(uuid, boolean),
  audit.explore(uuid, boolean, timestamptz, timestamptz, text, text, uuid, text, uuid, timestamptz, uuid, integer),
  audit.ist_range(date, date), audit.export_events(uuid, boolean, date, date, text, text, uuid, text),
  portal.audit_district(text), portal.audit_scope(text),
  portal.audit_events(text, boolean, date, date, text, text, uuid, text, timestamptz, uuid, integer),
  portal.audit_event(text, boolean, uuid), portal.audit_export(text, boolean, date, date, text, text, uuid, text),
  portal.audit_entity_types()
  to authenticated, service_role;
