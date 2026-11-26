-- Module: audit · Append-only audit trail and the generic row-change trigger (DATABASE_DESIGN §11).
-- audit.events is partitioned by month, has no update/delete path, and is not exposed through the API.

create table audit.events (
  id              uuid        not null default gen_random_uuid(),
  at              timestamptz not null default now(),
  actor_user_id   uuid,
  actor_role_keys text[],
  district_id     uuid,
  action          text        not null check (action ~ '^[a-z][a-z_]*$'),
  entity_type     text        not null,
  entity_id       text,
  before          jsonb,
  after           jsonb,
  request_id      text,
  ip_hash         text,
  user_agent      text,
  primary key (id, at)
) partition by range (at);

comment on table audit.events is 'Append-only audit trail of row changes and privileged actions (DATABASE_DESIGN §11). Partitioned by month; no update or delete; read only through RPCs.';
comment on column audit.events.id is 'Event id.';
comment on column audit.events.at is 'When the change happened (partition key).';
comment on column audit.events.actor_user_id is 'auth.users id of the actor; null for system processes (migrations, seeds, jobs).';
comment on column audit.events.actor_role_keys is 'Role keys the actor held at the time (from iam.user_assignments).';
comment on column audit.events.district_id is 'District the changed row belongs to, when it has one.';
comment on column audit.events.action is 'insert | update | delete for row changes; login | export | import_commit | role_grant | publish | privileged_* for app events.';
comment on column audit.events.entity_type is 'schema.table of the changed row, or the app-level entity type.';
comment on column audit.events.entity_id is 'Primary key of the changed row as text (composite keys joined with ":").';
comment on column audit.events.before is 'Changed columns before the change (full row on delete). Sensitive columns redacted.';
comment on column audit.events.after is 'Changed columns after the change (full row on insert). Sensitive columns redacted.';
comment on column audit.events.request_id is 'x-request-id header of the API request, when present.';
comment on column audit.events.ip_hash is 'SHA-256 of the first x-forwarded-for address, when present (never the raw IP).';
comment on column audit.events.user_agent is 'User-agent header (truncated to 500 characters), when present.';

create index events_at_idx on audit.events (at);
create index events_entity_idx on audit.events (entity_type, entity_id);
create index events_district_idx on audit.events (district_id, at);

-- Catch-all partition so a missing monthly partition never loses an event.
create table audit.events_default partition of audit.events default;
comment on table audit.events_default is 'Default partition of audit.events for rows outside the monthly partitions.';
alter table audit.events_default enable row level security;

create function audit.ensure_month_partitions(p_from date, p_months integer)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_month date;
  v_name  text;
begin
  for i in 0 .. greatest(p_months, 1) - 1 loop
    v_month := (date_trunc('month', p_from) + make_interval(months => i))::date;
    v_name  := format('events_%s', to_char(v_month, 'YYYY_MM'));
    if to_regclass(format('audit.%I', v_name)) is null then
      execute format(
        'create table audit.%I partition of audit.events for values from (%L) to (%L)',
        v_name, v_month, (v_month + interval '1 month')::date
      );
      execute format('comment on table audit.%I is %L', v_name,
        format('Monthly partition of audit.events for %s.', to_char(v_month, 'YYYY-MM')));
      execute format('alter table audit.%I enable row level security', v_name);
    end if;
  end loop;
end;
$$;

comment on function audit.ensure_month_partitions(date, integer) is 'Creates monthly partitions of audit.events from p_from for p_months months. Run ahead of time by a scheduled job (pg_cron, Phase 7).';
revoke execute on function audit.ensure_month_partitions(date, integer) from public;

select audit.ensure_month_partitions(current_date, 3);

-- Append-only guard: no row of audit.events can be updated or deleted (retention drops whole partitions).
create function audit.tg_events_append_only()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception using
    errcode = '42501',
    message = 'audit.events is append-only: update and delete are not allowed';
end;
$$;

comment on function audit.tg_events_append_only() is 'Rejects UPDATE and DELETE on audit.events.';

create trigger events_append_only
  before update or delete on audit.events
  for each row execute function audit.tg_events_append_only();

-- Generic row-change trigger. Arguments:
--   tg_argv[0] = primary-key column(s), comma separated (e.g. 'id' or 'role_id,permission_code')
--   tg_argv[1] = column holding the district id ('' when the table has none)
--   tg_argv[2] = columns to redact, comma separated ('' for none)
-- Updates that change nothing except housekeeping columns are not logged.
create function audit.tg_row_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_pk           text[] := string_to_array(tg_argv[0], ',');
  v_district_col text   := nullif(tg_argv[1], '');
  v_redact       text[] := coalesce(string_to_array(nullif(tg_argv[2], ''), ','), '{}'::text[]);
  v_ignore       text[] := array['updated_at', 'updated_by', 'row_version'];
  v_old          jsonb;
  v_new          jsonb;
  v_row          jsonb;
  v_before       jsonb;
  v_after        jsonb;
  v_col          text;
  v_entity       text;
  v_district     uuid;
  v_uid          uuid := auth.uid();
  v_headers      jsonb;
begin
  if tg_op in ('UPDATE', 'DELETE') then v_old := to_jsonb(old); end if;
  if tg_op in ('INSERT', 'UPDATE') then v_new := to_jsonb(new); end if;
  v_row := coalesce(v_new, v_old);

  if tg_op = 'UPDATE' then
    select jsonb_object_agg(e.key, v_old -> e.key), jsonb_object_agg(e.key, e.value)
      into v_before, v_after
      from jsonb_each(v_new) as e
     where (v_old -> e.key) is distinct from e.value
       and e.key <> all (v_ignore);
    if v_after is null then
      return null; -- housekeeping-only update: nothing to log
    end if;
  else
    v_before := v_old;
    v_after  := v_new;
  end if;

  foreach v_col in array v_redact loop
    if v_before ? v_col then v_before := jsonb_set(v_before, array[v_col], '"[redacted]"'::jsonb); end if;
    if v_after  ? v_col then v_after  := jsonb_set(v_after,  array[v_col], '"[redacted]"'::jsonb); end if;
  end loop;

  select string_agg(v_row ->> k, ':' order by ord) into v_entity
    from unnest(v_pk) with ordinality as t(k, ord);

  if v_district_col is not null then
    v_district := (v_row ->> v_district_col)::uuid;
  end if;

  begin
    v_headers := nullif(current_setting('request.headers', true), '')::jsonb;
  exception when others then
    v_headers := null;
  end;

  insert into audit.events (
    actor_user_id, actor_role_keys, district_id, action, entity_type, entity_id,
    before, after, request_id, ip_hash, user_agent
  ) values (
    v_uid,
    case when v_uid is null then null else iam.role_keys_of(v_uid) end,
    v_district,
    lower(tg_op),
    tg_table_schema || '.' || tg_table_name,
    v_entity,
    v_before,
    v_after,
    v_headers ->> 'x-request-id',
    case when v_headers ? 'x-forwarded-for'
         then encode(sha256(convert_to(trim(split_part(v_headers ->> 'x-forwarded-for', ',', 1)), 'UTF8')), 'hex')
    end,
    left(v_headers ->> 'user-agent', 500)
  );
  return null;
end;
$$;

comment on function audit.tg_row_change() is 'Generic AFTER INSERT/UPDATE/DELETE trigger writing audit.events (DATABASE_DESIGN §11). Args: pk columns, district column, redacted columns.';
revoke execute on function audit.tg_row_change() from public;

-- App-level events (login, export, import_commit, publish, privileged_*) written by server actions.
create function audit.log_event(
  p_action      text,
  p_entity_type text,
  p_entity_id   text default null,
  p_district_id uuid default null,
  p_details     jsonb default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception using errcode = '42501', message = 'audit.log_event requires a signed-in user';
  end if;
  if p_action in ('insert', 'update', 'delete') then
    raise exception using errcode = '22023', message = 'row-change actions are written by the audit trigger only';
  end if;
  insert into audit.events (actor_user_id, actor_role_keys, district_id, action, entity_type, entity_id, after)
  values (v_uid, iam.role_keys_of(v_uid), p_district_id, p_action, p_entity_type, p_entity_id, p_details);
end;
$$;

comment on function audit.log_event(text, text, text, uuid, jsonb) is 'Writes an app-level audit event (login, export, import_commit, publish, privileged_*) for the signed-in user.';

-- Grants: nobody but the owner and service_role touches audit tables directly.
alter table audit.events enable row level security;
revoke all on audit.events from public;
revoke all on schema audit from public;
grant usage on schema audit to authenticated, service_role;
grant select on audit.events to service_role;
revoke execute on function audit.log_event(text, text, text, uuid, jsonb) from public;
grant execute on function audit.log_event(text, text, text, uuid, jsonb) to authenticated;
