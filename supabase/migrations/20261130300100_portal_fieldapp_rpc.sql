-- Module: fieldapp · Field app slice 1, staff and phone surface (DATABASE_DESIGN §8; MOBILE_ARCHITECTURE §6.2-§6.4).
-- Security-invoker functions in schema portal, callable by signed-in users only. RLS on field.sync_log and the
-- authz.* checks decide every row; nothing here widens access.
--   fieldapp_capabilities  what the field app may offer this user in this district (feature detection, no guessing)
--   fieldapp_log_sync      the sync route's record of one sync: item outcomes + the phone's counts (append-only)
--   fieldapp_settings      the effective stale-sync threshold and where it comes from
--   fieldapp_sync_monitor  one row per phone (and per field user who never synced) for the portal's Sync monitor
--   fieldapp_device_log    recent log rows of one phone

create function portal.fieldapp_capabilities(p_district_code text, p_functions jsonb)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.sync_district_id(p_district_code);
  v_names    text[];
  v_found    jsonb;
begin
  if p_functions is not null and jsonb_typeof(p_functions) <> 'array' then
    raise exception using errcode = '22023', message = 'fieldapp: the function list is an array of names';
  end if;
  select coalesce(array_agg(x), '{}') into v_names
    from (select jsonb_array_elements_text(coalesce(p_functions, '[]'::jsonb)) as x) s;
  if cardinality(v_names) > 30 or exists (select 1 from unnest(v_names) n where n !~ '^[a-z][a-z0-9_]{0,62}$') then
    raise exception using errcode = '22023', message = 'fieldapp: at most 30 lower-case function names';
  end if;
  select coalesce(jsonb_object_agg(n, exists (
           select 1 from pg_catalog.pg_proc p join pg_catalog.pg_namespace ns on ns.oid = p.pronamespace
            where ns.nspname = 'portal' and p.proname = n)), '{}'::jsonb)
    into v_found
    from unnest(v_names) n;
  return jsonb_build_object(
    'user_id', auth.uid(),
    'district_id', v_district,
    'can_use', authz.can('fieldapp.use', v_district, authz.geo_path_of(field.sync_scope_unit(v_district))),
    'can_monitor', authz.can_reach('fieldapp.sync.monitor', v_district, null),
    'stale_hours', field.sync_stale_hours(v_district),
    'functions', v_found);
end;
$$;

comment on function portal.fieldapp_capabilities(text, jsonb) is 'Feature detection for the field app (MOBILE_ARCHITECTURE §6): the caller''s user id, whether they may use the field app in the district (fieldapp.use over their working place) and open the Sync monitor (fieldapp.sync.monitor anywhere in the district), the effective stale-sync threshold, and for each requested function name whether a function of that name exists in schema portal (so the app offers visits, reports or tasks only once their functions are installed). Security invoker.';

create function portal.fieldapp_log_sync(p_district_code text, p_device_id uuid, p_app_version text, p_entries jsonb)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.sync_district_id(p_district_code);
  v_unit     uuid := field.sync_scope_unit(v_district);
  v_entry    jsonb;
  v_details  jsonb;
  v_n        integer := 0;
begin
  if p_device_id is null then
    raise exception using errcode = '22023', message = 'fieldapp: the device id is missing';
  end if;
  if p_entries is null or jsonb_typeof(p_entries) <> 'array' or jsonb_array_length(p_entries) = 0 or jsonb_array_length(p_entries) > 60 then
    raise exception using errcode = '22023', message = 'fieldapp: between 1 and 60 log entries';
  end if;
  if not authz.can('fieldapp.use', v_district, authz.geo_path_of(v_unit)) then
    raise exception using errcode = '42501', message = 'fieldapp: using the field app needs fieldapp.use';
  end if;
  for v_entry in select e from jsonb_array_elements(p_entries) e loop
    if jsonb_typeof(v_entry) <> 'object' then
      raise exception using errcode = '22023', message = 'fieldapp: a log entry is an object';
    end if;
    v_details := '{}'::jsonb;
    if v_entry ->> 'kind' = 'sync_run' then
      select coalesce(jsonb_object_agg(k, (v_entry -> 'details' ->> k)::integer), '{}'::jsonb) into v_details
        from unnest(array['pushed', 'failed', 'pending', 'attention']) k
       where jsonb_typeof(v_entry -> 'details' -> k) = 'number' and (v_entry -> 'details' ->> k) ~ '^[0-9]{1,6}$';
    end if;
    insert into field.sync_log (district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message,
                                result_ref, queued_at_device, attempts, details)
    values (v_district, v_unit, auth.uid(), p_device_id, nullif(btrim(p_app_version), ''), v_entry ->> 'kind',
            (v_entry ->> 'client_uuid')::uuid, v_entry ->> 'status', left(nullif(btrim(v_entry ->> 'message'), ''), 500),
            (v_entry ->> 'result_ref')::uuid,
            case when (v_entry ->> 'queued_at') ~ '^\d{4}-\d{2}-\d{2}T' then (v_entry ->> 'queued_at')::timestamptz end,
            case when (v_entry ->> 'attempts') ~ '^[0-9]{1,4}$' then (v_entry ->> 'attempts')::integer end,
            v_details);
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;

comment on function portal.fieldapp_log_sync(text, uuid, text, jsonb) is 'Writes the sync route''s record of one sync into field.sync_log (append-only): 1-60 entries, each {kind, client_uuid, status, message, result_ref, queued_at, attempts}, plus at most one {kind: "sync_run", status: "applied", details: {pushed, failed, pending, attention}} with the phone''s counts. User, time and working place come from the session; needs fieldapp.use. Returns the number of rows written. Security invoker.';

create function portal.fieldapp_settings(p_district_code text)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.sync_district_id(p_district_code);
  v_row      record;
begin
  select s.updated_at into v_row from core.settings s
   where s.key = 'field.sync.stale_hours' and s.district_id = v_district and s.deleted_at is null;
  return jsonb_build_object(
    'stale_hours', field.sync_stale_hours(v_district),
    'source', case when v_row.updated_at is null then 'platform' else 'district' end,
    'updated_at', v_row.updated_at);
end;
$$;

comment on function portal.fieldapp_settings(text) is 'The effective stale-sync threshold of a district (MOBILE_ARCHITECTURE §6.4): hours, source (district override or platform default) and when the district value was last changed. Security invoker.';

create function portal.fieldapp_sync_monitor(p_district_code text)
returns table (user_id uuid, full_name text, roles_en text, roles_te text, place_name_en text, place_name_te text, field_staff boolean,
               device_id uuid, app_version text, first_sync_at timestamptz, last_sync_at timestamptz, last_pushed integer,
               last_failed integer, last_pending integer, last_attention integer, conflicts_7d bigint, rejected_7d bigint,
               applied_7d bigint, stale boolean, recent jsonb)
language plpgsql
stable
security invoker
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_district uuid := field.sync_district_id(p_district_code);
  v_hours    integer := field.sync_stale_hours(v_district);
begin
  if not authz.can_reach('fieldapp.sync.monitor', v_district, null) then
    raise exception using errcode = '42501', message = 'fieldapp: the sync monitor needs fieldapp.sync.monitor';
  end if;
  return query
  with logs as (
    select l.* from field.sync_log l where l.district_id = v_district and l.deleted_at is null
       and authz.can('fieldapp.sync.monitor', l.district_id, l.geo_path)
  ),
  devices as (
    select l.user_id, l.device_id, min(l.received_at) as first_at, max(l.received_at) as last_at,
           count(*) filter (where l.status = 'conflict' and l.received_at > now() - interval '7 days') as conflicts,
           count(*) filter (where l.status = 'rejected' and l.received_at > now() - interval '7 days') as rejected,
           count(*) filter (where l.status in ('applied', 'duplicate') and l.kind <> 'sync_run' and l.received_at > now() - interval '7 days') as applied
      from logs l group by l.user_id, l.device_id
  ),
  last_run as (
    select distinct on (l.user_id, l.device_id) l.user_id, l.device_id, l.details, l.app_version, l.geo_unit_id
      from logs l where l.kind = 'sync_run' order by l.user_id, l.device_id, l.received_at desc
  ),
  recent as (
    select r.user_id, r.device_id,
           jsonb_agg(jsonb_build_object('at', r.received_at, 'kind', r.kind, 'status', r.status, 'message', r.server_message,
                                        'details', r.details) order by r.received_at desc) as items
      from (select l.*, row_number() over (partition by l.user_id, l.device_id order by l.received_at desc) as rn from logs l) r
     where r.rn <= 5
     group by r.user_id, r.device_id
  ),
  people as (select * from field.sync_people(v_district))
  select d.user_id, p.full_name, p.roles_en, p.roles_te,
         coalesce(g.name_en, p.place_name_en), coalesce(g.name_te, p.place_name_te), coalesce(p.field_staff, false),
         d.device_id, lr.app_version, d.first_at, d.last_at,
         (lr.details ->> 'pushed')::integer, (lr.details ->> 'failed')::integer, (lr.details ->> 'pending')::integer,
         (lr.details ->> 'attention')::integer, d.conflicts, d.rejected, d.applied,
         d.last_at < now() - make_interval(hours => v_hours), coalesce(rc.items, '[]'::jsonb)
    from devices d
    left join last_run lr on lr.user_id = d.user_id and lr.device_id = d.device_id
    left join recent rc on rc.user_id = d.user_id and rc.device_id = d.device_id
    left join people p on p.user_id = d.user_id
    left join geo.geo_units g on g.id = lr.geo_unit_id
  union all
  select p.user_id, p.full_name, p.roles_en, p.roles_te, p.place_name_en, p.place_name_te, p.field_staff,
         null, null, null, null, null, null, null, null, 0, 0, 0, true, '[]'::jsonb
    from people p
   where p.field_staff and not exists (select 1 from devices d where d.user_id = p.user_id);
end;
$$;

comment on function portal.fieldapp_sync_monitor(text) is 'Sync monitor (MOBILE_ARCHITECTURE §6.3): one row per phone (user + device) from field.sync_log inside the caller''s geography: last sync, the phone''s own counts at its last sync (pushed, failed, still waiting, needing attention), app version, conflicts / rejections / applied items in the last 7 days, stale = last sync older than the district''s threshold, and the last five log rows; plus one row (device null, stale) for each field user the caller monitors who never synced. Needs fieldapp.sync.monitor. Security invoker.';

create function portal.fieldapp_device_log(p_district_code text, p_device_id uuid, p_limit integer)
returns table (received_at timestamptz, kind text, client_uuid uuid, status text, server_message text, result_ref uuid, attempts integer,
               details jsonb, app_version text)
language sql
stable
security invoker
set search_path = ''
as $$
  select l.received_at, l.kind, l.client_uuid, l.status, l.server_message, l.result_ref, l.attempts, l.details, l.app_version
    from field.sync_log l
   where l.district_id = field.sync_district_id(p_district_code)
     and l.device_id = p_device_id
     and l.deleted_at is null
   order by l.received_at desc, l.id
   limit least(greatest(coalesce(p_limit, 20), 1), 100);
$$;

comment on function portal.fieldapp_device_log(text, uuid, integer) is 'Recent sync log rows of one phone (newest first, 1-100, default 20) that the caller may read: their own, or inside their geography with fieldapp.sync.monitor. Security invoker.';

revoke execute on function portal.fieldapp_capabilities(text, jsonb), portal.fieldapp_log_sync(text, uuid, text, jsonb),
  portal.fieldapp_settings(text), portal.fieldapp_sync_monitor(text), portal.fieldapp_device_log(text, uuid, integer) from public;
grant execute on function portal.fieldapp_capabilities(text, jsonb), portal.fieldapp_log_sync(text, uuid, text, jsonb),
  portal.fieldapp_settings(text), portal.fieldapp_sync_monitor(text), portal.fieldapp_device_log(text, uuid, integer) to authenticated;
