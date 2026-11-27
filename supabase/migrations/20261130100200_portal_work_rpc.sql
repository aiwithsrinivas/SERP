-- Module: work · Staff functions for tasks, templates and reminder rules (DATABASE_DESIGN §8.1.1).
-- Production calls them with supabase-js `.schema('portal').rpc(...)` under the user's session; the local stand-in calls the
-- same functions in PGlite with the same claims (ADR-22). The schema work stays unexposed.
-- Every portal function is SECURITY INVOKER: RLS and the guards of work.* decide every row and step (Escalate now and the
-- report contract are security-definer work.* functions with their own permission checks). Inputs are validated here as well
-- as in the portal's Zod schemas; no SQL is built from input. Dates are IST. The in-app inbox ("my reminders and
-- escalations") is portal.work_inbox: no email or SMS provider exists (OPEN_DECISIONS #39).

create function work.district_id(p_district_code text)
returns uuid
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_id uuid;
begin
  select d.id into v_id from core.districts d where d.code = p_district_code and d.deleted_at is null;
  if v_id is null then
    raise exception using errcode = '42501', message = 'tasks: district not found in your scope';
  end if;
  return v_id;
end;
$$;

comment on function work.district_id(text) is 'District id for a code the caller can see (security invoker: core.districts RLS); 42501 otherwise.';

-- Display name of a person when the caller may read the profile (or it is the caller).
create function work.person_name(p_user_id uuid)
returns text
language sql
stable
security invoker
set search_path = ''
as $$
  select case when p_user_id is null then null
              when p_user_id = auth.uid() or authz.can_read_profile(p_user_id) then (select pf.full_name from iam.profiles pf where pf.id = p_user_id)
         end;
$$;

comment on function work.person_name(uuid) is 'Full name of a person for task screens: only for the caller themselves or when the caller may read the profile (authz.can_read_profile); otherwise null (the screen says "someone"). Security invoker.';

-- =============================================================================================
-- Reads
-- =============================================================================================
create function portal.work_overview(p_district_code text)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (
    select x.id, x.code, x.name_en, x.name_te, x.status from core.districts x where x.code = p_district_code and x.deleted_at is null
  ),
  t as (select (now() at time zone 'Asia/Kolkata')::date as today),
  mine as (
    select k.*
      from work.tasks k join d on k.district_id = d.id
     where k.deleted_at is null and k.status in ('open', 'in_progress', 'blocked')
       and authz.work_task_party(k.id, k.district_id, k.geo_path, k.owner_user_id, k.owner_permission) = 'owner'
  )
  select jsonb_build_object(
    'district', jsonb_build_object('id', d.id, 'code', d.code, 'name_en', d.name_en, 'name_te', d.name_te, 'status', d.status),
    'today', t.today,
    'district_unit_id', (select g.id from geo.geo_units g where g.district_id = d.id and g.level = 'district' and g.deleted_at is null limit 1),
    'mine', jsonb_build_object(
      'open', (select count(*) from mine),
      'overdue', (select count(*) from mine m where m.due_on < t.today and m.status <> 'blocked'),
      'today', (select count(*) from mine m where m.due_on = t.today and m.status <> 'blocked'),
      'week', (select count(*) from mine m where m.due_on > t.today and m.due_on <= t.today + 7 and m.status <> 'blocked'),
      'blocked', (select count(*) from mine m where m.status = 'blocked'),
      'escalated_to_me', (select count(*) from work.task_escalations e join work.tasks k on k.id = e.task_id
                           where e.district_id = d.id and auth.uid() = any (e.target_user_ids) and e.acknowledged_at is null
                             and k.status in ('open', 'in_progress', 'blocked') and k.deleted_at is null)),
    'can', jsonb_build_object(
      'read', authz.can_reach('work.task.read', d.id, null),
      'create', authz.can_reach('work.task.create', d.id, null),
      'update', authz.can_reach('work.task.update', d.id, null),
      'assign', authz.can_reach('work.task.assign', d.id, null),
      'templates', authz.can('work.template.manage', d.id, null) and authz.delegated('task_templates.manage', d.id),
      'templates_read', authz.can_reach('work.task.read', d.id, null) or authz.can_reach('work.template.manage', d.id, null),
      'rules', authz.can('work.reminder_rule.manage', d.id, null) and authz.delegated('reminder_rules.override', d.id),
      'rules_read', authz.can_reach('work.reminder_rule.manage', d.id, null)))
    from d cross join t;
$$;

comment on function portal.work_overview(text) is 'Tasks header of a district: today (IST), the district unit, the caller''s own open tasks by bucket (overdue, due today, this week, blocked) and unacknowledged escalations to them, and can flags (read the team board, create, update, assign; manage templates and reminder rules with their delegation). null = district not visible. Security invoker.';

create function portal.work_tasks(p_district_code text, p_scope text, p_id uuid)
returns table (
  id uuid, title_en text, title_te text, description text, source_type text, source_id uuid, period_key text, project_id uuid,
  project_code text, project_name_en text, project_name_te text, owner_user_id uuid, owner_name text, owner_permission text,
  my_part text, due_on date, letter_due date, priority text, status text, blocked_reason text, blocked_since timestamptz,
  status_note text, checklist jsonb, form_key text, waits_for_task_id uuid, waiting boolean, completed_at timestamptz,
  completed_by_name text, completed_by_ref text, geo_unit_id uuid, place_level text, place_name_en text, place_name_te text,
  mandal_id uuid, mandal_name_en text, mandal_name_te text, days_overdue integer, bucket text, escalation_level integer,
  escalation_open boolean, escalated_to_me boolean, last_reminded_on date, template_code text, can_status boolean,
  can_update boolean, can_assign boolean, row_version integer, created_at timestamptz, created_by_name text, updated_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (select x.id from core.districts x where x.code = p_district_code and x.deleted_at is null),
  t as (select (now() at time zone 'Asia/Kolkata')::date as today),
  k as (
    select k.*, authz.work_task_party(k.id, k.district_id, k.geo_path, k.owner_user_id, k.owner_permission) as part,
           exists (select 1 from work.tasks w where w.id = k.waits_for_task_id and w.status not in ('done', 'cancelled')) as is_waiting
      from work.tasks k join d on k.district_id = d.id cross join t
     where k.deleted_at is null
       and (p_id is null or k.id = p_id)
       and (p_id is not null or k.status not in ('done', 'cancelled') or coalesce(k.completed_at, k.updated_at) >= (t.today - 14)::timestamptz)
  ),
  e as (
    select x.task_id, max(x.level) as level,
           bool_or(x.acknowledged_at is null and x.level = (select max(y.level) from work.task_escalations y where y.task_id = x.task_id)) as open_level,
           bool_or(x.acknowledged_at is null and auth.uid() = any (x.target_user_ids)) as to_me
      from work.task_escalations x join k on k.id = x.task_id
     group by x.task_id
  )
  select k.id, k.title_en, k.title_te, k.description, k.source_type, k.source_id, k.period_key, k.project_id, p.code, p.name_en, p.name_te,
         k.owner_user_id, work.person_name(k.owner_user_id), k.owner_permission, k.part, k.due_on, k.letter_due, k.priority, k.status,
         k.blocked_reason, k.blocked_since, k.status_note, k.checklist, k.form_key, k.waits_for_task_id, k.is_waiting, k.completed_at,
         work.person_name(k.completed_by), k.completed_by_ref, k.geo_unit_id, g.level, g.name_en, g.name_te, mg.id, mg.name_en, mg.name_te,
         case when k.status in ('open', 'in_progress', 'blocked') and k.due_on < t.today then t.today - k.due_on else 0 end,
         case when k.status in ('done', 'cancelled') then 'done'
              when k.status = 'blocked' then 'blocked'
              when k.is_waiting then 'waiting'
              when k.due_on < t.today then 'overdue'
              when k.due_on = t.today then 'today'
              when k.due_on <= t.today + 7 then 'week'
              else 'later' end,
         coalesce(e.level, 0), coalesce(e.open_level, false), coalesce(e.to_me, false),
         (select max(r.on_date) from work.task_reminders r where r.task_id = k.id),
         tpl.code,
         k.status in ('open', 'in_progress', 'blocked') and (k.part = 'owner' or authz.can('work.task.update', k.district_id, k.geo_path)),
         k.status in ('open', 'in_progress', 'blocked') and authz.can('work.task.update', k.district_id, k.geo_path),
         k.status in ('open', 'in_progress', 'blocked') and authz.can('work.task.assign', k.district_id, k.geo_path),
         k.row_version, k.created_at, work.person_name(k.created_by), k.updated_at
    from k
    cross join t
    left join e on e.task_id = k.id
    left join proj.projects p on p.id = k.project_id
    left join geo.geo_units g on g.id = k.geo_unit_id
    left join geo.geo_units mg on mg.id = proj.mandal_of(k.district_id, k.geo_path)
    left join work.task_templates tpl on k.source_type = 'template' and tpl.id = k.source_id
   where p_id is not null
      or (coalesce(p_scope, 'mine') = 'mine' and k.part is not null)
      or p_scope = 'team'
   order by case when k.status in ('done', 'cancelled') then 1 else 0 end, k.due_on, k.created_at
   limit 2000;
$$;

comment on function portal.work_tasks(text, text, uuid) is 'Tasks of a district the caller can see (RLS: owners, group members, watchers and escalation targets see theirs; work.task.read over the place): scope mine = those the caller is part of, team = all visible (supervisor board), or one by id. Closed tasks only for 14 days in the lists. With project, owner (name when readable), place and mandal, days overdue, board bucket (overdue, today, week, later, waiting, blocked, done), escalation level and whether it is open or to the caller, last reminder and what the caller may do. At most 2000 rows. Security invoker.';

create function portal.work_task_history(p_district_code text, p_task_id uuid)
returns table (at timestamptz, kind text, level integer, from_value text, to_value text, from_name text, to_name text, note text,
               actor_name text, by_platform boolean, target_names text[], escalation_id uuid, reason text, acknowledged_at timestamptz,
               acknowledged_by_name text, can_acknowledge boolean)
language sql
stable
security invoker
set search_path = ''
as $$
  with k as (
    select k.id from work.tasks k join core.districts d on d.id = k.district_id
     where d.code = p_district_code and k.id = p_task_id and k.deleted_at is null
  )
  select * from (
    select ev.at, ev.kind, null::integer, ev.from_value, ev.to_value,
           case when ev.from_value like 'user:%' then work.person_name(substr(ev.from_value, 6)::uuid) end,
           case when ev.to_value like 'user:%' then work.person_name(substr(ev.to_value, 6)::uuid) end,
           ev.note, work.person_name(ev.actor_user_id), ev.actor_user_id is null, null::text[], null::uuid, null::text, null::timestamptz, null::text, false
      from work.task_events ev join k on k.id = ev.task_id
     where ev.kind not in ('escalated', 'acknowledged')
    union all
    select r.created_at, 'reminder_' || r.kind, null::integer, null, r.offset_days::text, null, null, r.note, work.person_name(r.sent_by),
           r.sent_by is null, null::text[], null::uuid, null, null::timestamptz, null, false
      from work.task_reminders r join k on k.id = r.task_id
     where r.kind <> 'manual'
    union all
    select x.created_at, 'escalation', x.level, null, null, null, null, x.note, work.person_name(x.escalated_by), x.escalated_by is null,
           (select array_agg(work.person_name(u) order by u) from unnest(x.target_user_ids) u), x.id, x.reason,
           x.acknowledged_at, work.person_name(x.acknowledged_by), x.acknowledged_at is null and auth.uid() = any (x.target_user_ids)
      from work.task_escalations x join k on k.id = x.task_id
  ) h(at, kind, level, from_value, to_value, from_name, to_name, note, actor_name, by_platform, target_names, escalation_id, reason, acknowledged_at,
      acknowledged_by_name, can_acknowledge)
   order by h.at desc, h.kind
   limit 500;
$$;

comment on function portal.work_task_history(text, uuid) is 'History of one task, newest first: its events (created, status with note, reassigned, due date, edits, watchers, manual reminders), the reminders the job sent (reminder_before | reminder_due | reminder_overdue with the offset) and the escalation levels with their targets, reason and acknowledgement (can_acknowledge for a target who has not yet). Names only when readable (null otherwise; by_platform = written by the jobs, not a person). Security invoker.';

create function portal.work_watchers(p_district_code text, p_task_id uuid)
returns table (id uuid, user_id uuid, name text, note text, created_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select w.id, w.user_id, work.person_name(w.user_id), w.note, w.created_at
    from work.task_watchers w join core.districts d on d.id = w.district_id
   where d.code = p_district_code and w.task_id = p_task_id and w.deleted_at is null
   order by w.created_at;
$$;

comment on function portal.work_watchers(text, uuid) is 'Current watchers of a task (name when readable). Security invoker.';

create function portal.work_inbox(p_district_code text)
returns table (kind text, task_id uuid, title_en text, title_te text, due_on date, status text, on_date date, level integer, reason text,
               escalation_id uuid, acknowledged boolean, note text, owner_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (select x.id from core.districts x where x.code = p_district_code and x.deleted_at is null),
  t as (select (now() at time zone 'Asia/Kolkata')::date as today)
  select * from (
    select 'escalation'::text, k.id, k.title_en, k.title_te, k.due_on, k.status, e.on_date, e.level, e.reason, e.id, e.acknowledged_at is not null,
           e.note, work.person_name(k.owner_user_id)
      from work.task_escalations e join work.tasks k on k.id = e.task_id join d on e.district_id = d.id cross join t
     where auth.uid() = any (e.target_user_ids) and k.deleted_at is null
       and (e.acknowledged_at is null or e.on_date >= t.today - 14) and k.status in ('open', 'in_progress', 'blocked')
    union all
    select distinct on (k.id) 'reminder'::text, k.id, k.title_en, k.title_te, k.due_on, k.status, r.on_date, null::integer, r.kind, null::uuid,
           false, r.note, work.person_name(k.owner_user_id)
      from work.task_reminders r join work.tasks k on k.id = r.task_id join d on r.district_id = d.id cross join t
     where r.on_date >= t.today - 2 and k.deleted_at is null and k.status in ('open', 'in_progress', 'blocked')
       and authz.work_task_party(k.id, k.district_id, k.geo_path, k.owner_user_id, k.owner_permission) = 'owner'
  ) i(kind, task_id, title_en, title_te, due_on, status, on_date, level, reason, escalation_id, acknowledged, note, owner_name)
   order by (i.kind = 'escalation' and not i.acknowledged) desc, i.on_date desc, i.due_on
   limit 200;
$$;

comment on function portal.work_inbox(text) is 'The in-app inbox (no email or SMS provider exists, OPEN_DECISIONS #39): escalations to the caller (open ones, and acknowledged ones of the last 14 days) and the latest reminder of the last three days on each open task the caller owns (person or group). Unacknowledged escalations first. Security invoker.';

-- =============================================================================================
-- Task writes
-- =============================================================================================
create function portal.work_save_task(
  p_district_code text, p_id uuid, p_row_version integer, p_title_en text, p_title_te text, p_description text, p_due_on date,
  p_priority text, p_geo_unit_id uuid, p_project_id uuid, p_owner_user_id uuid)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := work.district_id(p_district_code);
  v_old      record;
  v_geo      uuid := p_geo_unit_id;
begin
  if nullif(btrim(coalesce(p_title_en, '')), '') is null then
    raise exception using errcode = '22023', message = 'tasks: a title is needed';
  end if;
  if p_due_on is null then
    raise exception using errcode = '22023', message = 'tasks: a due date is needed';
  end if;
  if coalesce(p_priority, 'normal') not in ('low', 'normal', 'high', 'urgent') then
    raise exception using errcode = '22023', message = 'tasks: unknown priority';
  end if;
  if p_id is null then
    if v_geo is null and p_project_id is not null then
      select p.geo_unit_id into v_geo from proj.projects p where p.id = p_project_id and p.district_id = v_district and p.deleted_at is null;
    end if;
    if v_geo is null then
      select g.id into v_geo from geo.geo_units g where g.district_id = v_district and g.level = 'district' and g.deleted_at is null limit 1;
    end if;
    return query
      insert into work.tasks as k (district_id, geo_unit_id, source_type, project_id, title_en, title_te, description, owner_user_id, due_on, priority)
      values (v_district, v_geo, 'manual', p_project_id, btrim(p_title_en), nullif(btrim(p_title_te), ''), nullif(btrim(p_description), ''),
              coalesce(p_owner_user_id, auth.uid()), p_due_on, coalesce(p_priority, 'normal'))
      returning k.id;
    return;
  end if;
  select k.row_version, k.district_id into v_old from work.tasks k where k.id = p_id and k.deleted_at is null;
  if not found or v_old.district_id <> v_district then
    raise exception using errcode = 'P0002', message = 'tasks: task not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'tasks: someone else changed this task; reload it';
  end if;
  return query
    update work.tasks as k
       set title_en = btrim(p_title_en), title_te = nullif(btrim(p_title_te), ''), description = nullif(btrim(p_description), ''),
           due_on = p_due_on, priority = coalesce(p_priority, k.priority), geo_unit_id = coalesce(v_geo, k.geo_unit_id)
     where k.id = p_id
    returning k.id;
  if not found then
    raise exception using errcode = '42501', message = 'tasks: you cannot change this task';
  end if;
end;
$$;

comment on function portal.work_save_task(text, uuid, integer, text, text, text, date, text, uuid, uuid, uuid) is 'Creates (id null) a manual task (place: the given one, else the project''s, else the district; owner: the given person, else the caller; work.task.create over the place) or changes its title, description, due date, priority and place (work.task.update; the guard decides). row_version mismatch = 40001. Security invoker.';

create function portal.work_set_status(p_district_code text, p_id uuid, p_row_version integer, p_status text, p_note text, p_blocked_reason text)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := work.district_id(p_district_code);
  v_old      record;
begin
  if p_status is null or p_status not in ('open', 'in_progress', 'blocked', 'done', 'cancelled') then
    raise exception using errcode = '22023', message = 'tasks: unknown status';
  end if;
  select k.row_version, k.district_id, k.status into v_old from work.tasks k where k.id = p_id and k.deleted_at is null;
  if not found or v_old.district_id <> v_district then
    raise exception using errcode = 'P0002', message = 'tasks: task not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'tasks: someone else changed this task; reload it';
  end if;
  if v_old.status = p_status and p_status <> 'blocked' then
    raise exception using errcode = '22023', message = 'tasks: the task already has this status';
  end if;
  update work.tasks as k
     set status = p_status, status_note = nullif(btrim(p_note), ''),
         blocked_reason = case when p_status = 'blocked' then nullif(btrim(p_blocked_reason), '') else null end
   where k.id = p_id;
  if not found then
    raise exception using errcode = '42501', message = 'tasks: you cannot change this task';
  end if;
  return p_id;
end;
$$;

comment on function portal.work_set_status(text, uuid, integer, text, text, text) is 'Moves a task to in progress, blocked (with a reason), done or cancelled (supervisors, with a note), with an optional note kept in the history. The owner (or group member) or a work.task.update holder; the guard refuses a form task (closed by its report), a milestone task (closed by the milestone) and reopening a closed one. row_version mismatch = 40001. Security invoker.';

create function portal.work_assign(p_district_code text, p_id uuid, p_row_version integer, p_owner_user_id uuid)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := work.district_id(p_district_code);
  v_old      record;
begin
  if p_owner_user_id is null then
    raise exception using errcode = '22023', message = 'tasks: pick a person';
  end if;
  select k.row_version, k.district_id into v_old from work.tasks k where k.id = p_id and k.deleted_at is null;
  if not found or v_old.district_id <> v_district then
    raise exception using errcode = 'P0002', message = 'tasks: task not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'tasks: someone else changed this task; reload it';
  end if;
  update work.tasks as k set owner_user_id = p_owner_user_id, owner_permission = null where k.id = p_id;
  if not found then
    raise exception using errcode = '42501', message = 'tasks: you cannot reassign this task';
  end if;
  return p_id;
end;
$$;

comment on function portal.work_assign(text, uuid, integer, uuid) is 'Gives a task to another person (work.task.assign over its place; the new owner must hold work.task.mine in the district). One owner per task. Security invoker.';

create function portal.work_add_watcher(p_district_code text, p_task_id uuid, p_user_id uuid, p_note text)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := work.district_id(p_district_code);
  v_id       uuid;
begin
  if not exists (select 1 from work.tasks k where k.id = p_task_id and k.district_id = v_district and k.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'tasks: task not found in your scope';
  end if;
  if p_user_id is null then
    raise exception using errcode = '22023', message = 'tasks: pick a person';
  end if;
  insert into work.task_watchers (task_id, user_id, district_id, note) values (p_task_id, p_user_id, v_district, nullif(btrim(p_note), ''))
  returning id into v_id;
  return v_id;
end;
$$;

comment on function portal.work_add_watcher(text, uuid, uuid, text) is 'Adds a watcher to a task (work.task.update over its place; the person holds work.task.mine in the district; once per person, 23505). Security invoker.';

create function portal.work_remove_watcher(p_district_code text, p_id uuid)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := work.district_id(p_district_code);
begin
  update work.task_watchers w set deleted_at = now() where w.id = p_id and w.district_id = v_district and w.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'tasks: watcher not found in your scope';
  end if;
  return p_id;
end;
$$;

comment on function portal.work_remove_watcher(text, uuid) is 'Removes a watcher (deleted_at; the history keeps it). work.task.update (RLS). Security invoker.';

create function portal.work_remind(p_district_code text, p_task_id uuid, p_note text)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := work.district_id(p_district_code);
  v_id       uuid;
begin
  if not exists (select 1 from work.tasks k where k.id = p_task_id and k.district_id = v_district and k.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'tasks: task not found in your scope';
  end if;
  insert into work.task_reminders (task_id, kind, on_date, district_id, note)
  values (p_task_id, 'manual', (now() at time zone 'Asia/Kolkata')::date, v_district, nullif(btrim(p_note), ''))
  returning id into v_id;
  return v_id;
end;
$$;

comment on function portal.work_remind(text, uuid, text) is 'Remind owner (CORE_FOUNDATION §14.7.1 "Manual actions"): logs an in-app reminder with the sender and an optional message on an open task. work.task.update over its place (RLS). Security invoker.';

create function portal.work_escalate(p_district_code text, p_task_id uuid, p_note text)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := work.district_id(p_district_code);
begin
  if not exists (select 1 from work.tasks k where k.id = p_task_id and k.district_id = v_district and k.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'tasks: task not found in your scope';
  end if;
  return work.escalate_now(p_task_id, p_note);
end;
$$;

comment on function portal.work_escalate(text, uuid, text) is 'Escalate now: one level up the task''s ladder today (work.escalate_now checks work.task.update and the ladder). Security invoker.';

create function portal.work_acknowledge(p_district_code text, p_escalation_id uuid, p_note text)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := work.district_id(p_district_code);
begin
  update work.task_escalations e set ack_note = nullif(btrim(p_note), ''), acknowledged_at = now()
   where e.id = p_escalation_id and e.district_id = v_district and e.acknowledged_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'tasks: escalation not found or already acknowledged';
  end if;
  return p_escalation_id;
end;
$$;

comment on function portal.work_acknowledge(text, uuid, text) is 'Acknowledges an escalation (only a person it was escalated to, RLS; stamped by the guard); the owner sees it in the history and the next level is held for the rule''s ack_hold_days. Security invoker.';

-- =============================================================================================
-- Templates
-- =============================================================================================
create function portal.work_templates(p_district_code text, p_id uuid)
returns table (id uuid, is_example boolean, code text, title_en text, title_te text, description_en text, description_te text,
               recurrence jsonb, freq text, lead_days integer, owner_kind text, owner_permission text, form_key text, priority text,
               reminder_before_days integer[], enabled boolean, valid_from date, valid_to date, geo_unit_id uuid, place_level text,
               place_name_en text, place_name_te text, note_en text, open_tasks bigint, next_due date, row_version integer,
               updated_at timestamptz, updated_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (select x.id from core.districts x where x.code = p_district_code and x.deleted_at is null),
  t as (select (now() at time zone 'Asia/Kolkata')::date as today)
  select tp.id, tp.is_example, tp.code, tp.title_en, tp.title_te, tp.description_en, tp.description_te, tp.recurrence, tp.recurrence ->> 'freq',
         tp.lead_days, tp.owner_rule ->> 'kind', tp.owner_rule ->> 'permission', tp.form_key, tp.priority, tp.reminder_before_days, tp.enabled,
         tp.valid_from, tp.valid_to, tp.geo_unit_id, g.level, g.name_en, g.name_te, tp.note_en,
         (select count(*) from work.tasks k where k.source_type = 'template' and k.source_id = tp.id and k.deleted_at is null
             and k.status in ('open', 'in_progress', 'blocked')),
         (select o.due_on from work.occurrences(tp.recurrence, t.today, 1,
                   coalesce((select r.holiday_shift from work.rule_for(coalesce(tp.district_id, d.id)) r), false)) o limit 1),
         tp.row_version, tp.updated_at, work.person_name(tp.updated_by)
    from work.task_templates tp
    cross join d
    cross join t
    left join geo.geo_units g on g.id = tp.geo_unit_id
   where tp.deleted_at is null and (tp.district_id = d.id or tp.district_id is null) and (p_id is null or tp.id = p_id)
   order by tp.is_example, tp.enabled desc, tp.title_en;
$$;

comment on function portal.work_templates(text, uuid) is 'Task templates of a district and the platform examples (read-only, to copy), or one by id: recurrence, owner rule, form key, reminder offsets, place, whether enabled, its open tasks and the next due date (Sunday shift of the district''s rules). Security invoker.';

create function portal.work_save_template(
  p_district_code text, p_id uuid, p_row_version integer, p_code text, p_title_en text, p_title_te text, p_description_en text,
  p_description_te text, p_freq text, p_day integer, p_weekday integer, p_on date, p_lead_days integer, p_owner_kind text,
  p_owner_permission text, p_form_key text, p_priority text, p_reminder_before_days text, p_geo_unit_id uuid, p_valid_from date,
  p_valid_to date, p_note_en text)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := work.district_id(p_district_code);
  v_rec      jsonb;
  v_owner    jsonb;
  v_offsets  integer[];
  v_old      record;
begin
  v_rec := case p_freq
             when 'monthly' then jsonb_build_object('freq', 'monthly', 'day', p_day)
             when 'weekly' then jsonb_build_object('freq', 'weekly', 'weekday', p_weekday)
             when 'once' then jsonb_build_object('freq', 'once', 'on', to_char(p_on, 'YYYY-MM-DD'))
           end;
  if v_rec is null or not work.valid_recurrence(v_rec) then
    raise exception using errcode = '22023', message = 'task templates: the recurrence is not valid';
  end if;
  v_owner := jsonb_build_object('kind', p_owner_kind, 'permission', p_owner_permission);
  if not work.valid_owner_rule(v_owner) then
    raise exception using errcode = '22023', message = 'task templates: the owner rule is not valid';
  end if;
  if nullif(btrim(coalesce(p_reminder_before_days, '')), '') is not null then
    if p_reminder_before_days !~ '^\s*[0-9]{1,2}(\s*,\s*[0-9]{1,2}){0,5}\s*$' then
      raise exception using errcode = '22023', message = 'task templates: reminder days must be numbers separated by commas';
    end if;
    select array_agg(x::int order by x::int desc) into v_offsets from regexp_split_to_table(btrim(p_reminder_before_days), '\s*,\s*') x;
  end if;
  if p_id is null then
    return query
      insert into work.task_templates as tp (district_id, geo_unit_id, code, title_en, title_te, description_en, description_te, recurrence,
                                             lead_days, owner_rule, form_key, priority, reminder_before_days, enabled, valid_from, valid_to, note_en)
      values (v_district, p_geo_unit_id, btrim(p_code), btrim(p_title_en), nullif(btrim(p_title_te), ''), nullif(btrim(p_description_en), ''),
              nullif(btrim(p_description_te), ''), v_rec, coalesce(p_lead_days, 5), v_owner, nullif(btrim(p_form_key), ''),
              coalesce(p_priority, 'normal'), v_offsets, false, p_valid_from, p_valid_to, nullif(btrim(p_note_en), ''))
      returning tp.id;
    return;
  end if;
  select tp.row_version, tp.district_id into v_old from work.task_templates tp where tp.id = p_id and tp.deleted_at is null;
  if not found or v_old.district_id is distinct from v_district then
    raise exception using errcode = 'P0002', message = 'task templates: template not found in your district';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'task templates: someone else changed this template; reload it';
  end if;
  return query
    update work.task_templates as tp
       set geo_unit_id = p_geo_unit_id, title_en = btrim(p_title_en), title_te = nullif(btrim(p_title_te), ''),
           description_en = nullif(btrim(p_description_en), ''), description_te = nullif(btrim(p_description_te), ''), recurrence = v_rec,
           lead_days = coalesce(p_lead_days, tp.lead_days), owner_rule = v_owner, form_key = nullif(btrim(p_form_key), ''),
           priority = coalesce(p_priority, tp.priority), reminder_before_days = v_offsets, valid_from = p_valid_from, valid_to = p_valid_to,
           note_en = nullif(btrim(p_note_en), '')
     where tp.id = p_id
    returning tp.id;
  if not found then
    raise exception using errcode = '42501', message = 'task templates: you cannot change this template';
  end if;
end;
$$;

comment on function portal.work_save_template(text, uuid, integer, text, text, text, text, text, text, integer, integer, date, integer, text, text, text, text, text, uuid, date, date, text) is 'Creates (id null; starts disabled) or changes a district task template: code (fixed), titles, recurrence (monthly day / weekly weekday / once date), lead days, owner rule (each holder or group of a permission), form key, priority, reminder days ("2,1,0"), place and validity. work.template.manage + delegated task_templates.manage (RLS); the guard checks the place and permission. Changes apply to tasks created afterwards. row_version mismatch = 40001. Security invoker.';

create function portal.work_set_template_enabled(p_district_code text, p_id uuid, p_enabled boolean)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := work.district_id(p_district_code);
begin
  update work.task_templates tp set enabled = coalesce(p_enabled, false)
   where tp.id = p_id and tp.district_id = v_district and tp.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'task templates: template not found in your district';
  end if;
  return p_id;
end;
$$;

comment on function portal.work_set_template_enabled(text, uuid, boolean) is 'Switches a district template on (the job creates its tasks from the next run) or off (no new tasks; existing ones stay). work.template.manage + delegation (RLS). Security invoker.';

create function portal.work_template_preview(p_district_code text, p_id uuid, p_count integer)
returns table (period_key text, due_on date, created_on date)
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (select x.id from core.districts x where x.code = p_district_code and x.deleted_at is null),
  tp as (select tp.* from work.task_templates tp cross join d where tp.id = p_id and tp.deleted_at is null and (tp.district_id = d.id or tp.district_id is null))
  select o.period_key, o.due_on, greatest(o.due_on - tp.lead_days, (now() at time zone 'Asia/Kolkata')::date)
    from tp cross join d
    cross join lateral work.occurrences(tp.recurrence, greatest(coalesce(tp.valid_from, (now() at time zone 'Asia/Kolkata')::date),
                                                                (now() at time zone 'Asia/Kolkata')::date),
                                        least(greatest(coalesce(p_count, 6), 1), 12),
                                        coalesce((select r.holiday_shift from work.rule_for(coalesce(tp.district_id, d.id)) r), false)) o
   where tp.valid_to is null or o.due_on < tp.valid_to;
$$;

comment on function portal.work_template_preview(text, uuid, integer) is 'Next occurrences of a template (at most 12, default 6): period, due date (Sunday shift of the district''s rules) and the day its task will be created (lead days). Security invoker.';

create function portal.work_permission_options(p_district_code text)
returns table (code text, module_key text, description text, role_names text[])
language sql
stable
security invoker
set search_path = ''
as $$
  select p.code, p.module_key, p.description,
         coalesce((select array_agg(distinct r.name_en order by r.name_en)
                     from iam.role_permissions rp join iam.roles r on r.id = rp.role_id
                     join core.districts d on d.code = p_district_code
                    where rp.permission_code = p.code and (r.district_id is null or r.district_id = d.id)), '{}'::text[])
    from iam.permissions p
   where p.code not like 'platform.%'
   order by p.code;
$$;

comment on function portal.work_permission_options(text) is 'Permission codes a template''s owner rule can name (platform.* left out), with the role templates and district roles that hold each (as far as the caller can see roles): the picker shows who would own the tasks without the code checking a role name. Security invoker.';

-- =============================================================================================
-- Reminder rules
-- =============================================================================================
create function portal.work_reminder_rules(p_district_code text)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (select x.id from core.districts x where x.code = p_district_code and x.deleted_at is null),
  pl as (select r.* from work.reminder_rules r where r.district_id is null and r.deleted_at is null),
  dr as (select r.* from work.reminder_rules r join d on r.district_id = d.id where r.deleted_at is null),
  ef as (select e.* from d cross join lateral work.rule_for(d.id) e)
  select jsonb_build_object(
    'platform', (select jsonb_build_object('before_days', to_jsonb(pl.before_days), 'overdue_daily', pl.overdue_daily, 'holiday_shift', pl.holiday_shift,
                                           'ladder', pl.ladder, 'blocked_days', pl.blocked_days, 'ack_hold_days', pl.ack_hold_days,
                                           'channels', to_jsonb(pl.channels), 'note', pl.note) from pl),
    'district', (select jsonb_build_object('before_days', to_jsonb(dr.before_days), 'overdue_daily', dr.overdue_daily, 'holiday_shift', dr.holiday_shift,
                                           'ladder', dr.ladder, 'blocked_days', dr.blocked_days, 'ack_hold_days', dr.ack_hold_days,
                                           'channels', to_jsonb(dr.channels), 'note', dr.note, 'row_version', dr.row_version,
                                           'updated_at', dr.updated_at, 'updated_by_name', work.person_name(dr.updated_by)) from dr),
    'effective', (select jsonb_build_object('before_days', to_jsonb(ef.before_days), 'overdue_daily', ef.overdue_daily, 'holiday_shift', ef.holiday_shift,
                                            'ladder', ef.ladder, 'blocked_days', ef.blocked_days, 'ack_hold_days', ef.ack_hold_days,
                                            'channels', to_jsonb(ef.channels)) from ef),
    'limits', case when authz.can('work.reminder_rule.manage', d.id, null) and authz.delegated('reminder_rules.override', d.id)
                   then work.override_limits(d.id) else jsonb_build_object('fields', '[]'::jsonb, 'channels', '[]'::jsonb) end)
    from d;
$$;

comment on function portal.work_reminder_rules(text) is 'Reminder and escalation rules of a district: the platform default (read-only here), the district override (null fields inherit), the effective values, and the fields and channels the caller may set (work.reminder_rule.manage + delegated reminder_rules.override, limited by limits.fields / limits.channels). null = district not visible. Security invoker.';

create function portal.work_save_reminder_rule(p_district_code text, p_row_version integer, p_before_days text, p_overdue_daily text,
                                               p_holiday_shift text, p_channels text, p_note text)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := work.district_id(p_district_code);
  v_before   integer[];
  v_channels text[];
  v_old      record;
  v_id       uuid;
  v_bool     text[] := array['true', 'false'];
begin
  if p_before_days is not null then
    if btrim(p_before_days) = '' then
      v_before := '{}'::integer[];
    elsif p_before_days !~ '^\s*[0-9]{1,2}(\s*,\s*[0-9]{1,2}){0,5}\s*$' then
      raise exception using errcode = '22023', message = 'reminder rules: reminder days must be numbers separated by commas';
    else
      select array_agg(x::int order by x::int desc) into v_before from regexp_split_to_table(btrim(p_before_days), '\s*,\s*') x;
    end if;
  end if;
  if (p_overdue_daily is not null and p_overdue_daily <> all (v_bool)) or (p_holiday_shift is not null and p_holiday_shift <> all (v_bool)) then
    raise exception using errcode = '22023', message = 'reminder rules: yes or no expected';
  end if;
  if p_channels is not null then
    select array_agg(distinct btrim(x)) into v_channels from regexp_split_to_table(p_channels, ',') x where btrim(x) <> '';
    if v_channels is null then
      raise exception using errcode = '22023', message = 'reminder rules: choose at least one channel';
    end if;
  end if;
  select r.id, r.row_version into v_old from work.reminder_rules r where r.district_id = v_district and r.deleted_at is null;
  if not found then
    insert into work.reminder_rules (district_id, before_days, overdue_daily, holiday_shift, channels, note)
    values (v_district, v_before, p_overdue_daily::boolean, p_holiday_shift::boolean, v_channels, nullif(btrim(p_note), ''))
    returning id into v_id;
    return v_id;
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'reminder rules: someone else changed the rules; reload them';
  end if;
  update work.reminder_rules r
     set before_days = v_before, overdue_daily = p_overdue_daily::boolean, holiday_shift = p_holiday_shift::boolean, channels = v_channels,
         note = nullif(btrim(p_note), '')
   where r.id = v_old.id
  returning r.id into v_id;
  if v_id is null then
    raise exception using errcode = '42501', message = 'reminder rules: you cannot change the rules of this district';
  end if;
  return v_id;
end;
$$;

comment on function portal.work_save_reminder_rule(text, integer, text, text, text, text, text) is 'Sets the district override of the delegated fields: reminder days before the due date ("2,1,0"; empty = none), daily overdue reminders, Sunday shift (true / false) and channels ("inapp,email"); null = inherit the platform default. The guard allows only the fields and channels of the caller''s delegation (reminder_rules.override); the ladder, blocked threshold and acknowledge hold stay with the Super Admin. row_version mismatch = 40001. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Grants: signed-in users and service jobs only (functions are created with PUBLIC execute by default).
-- ---------------------------------------------------------------------------------------------
revoke execute on function
  work.district_id(text), work.person_name(uuid),
  portal.work_overview(text), portal.work_tasks(text, text, uuid), portal.work_task_history(text, uuid), portal.work_watchers(text, uuid),
  portal.work_inbox(text), portal.work_save_task(text, uuid, integer, text, text, text, date, text, uuid, uuid, uuid),
  portal.work_set_status(text, uuid, integer, text, text, text), portal.work_assign(text, uuid, integer, uuid),
  portal.work_add_watcher(text, uuid, uuid, text), portal.work_remove_watcher(text, uuid), portal.work_remind(text, uuid, text),
  portal.work_escalate(text, uuid, text), portal.work_acknowledge(text, uuid, text), portal.work_templates(text, uuid),
  portal.work_save_template(text, uuid, integer, text, text, text, text, text, text, integer, integer, date, integer, text, text, text, text, text, uuid, date, date, text),
  portal.work_set_template_enabled(text, uuid, boolean), portal.work_template_preview(text, uuid, integer),
  portal.work_permission_options(text), portal.work_reminder_rules(text),
  portal.work_save_reminder_rule(text, integer, text, text, text, text, text)
  from public;
grant execute on function
  work.district_id(text), work.person_name(uuid),
  portal.work_overview(text), portal.work_tasks(text, text, uuid), portal.work_task_history(text, uuid), portal.work_watchers(text, uuid),
  portal.work_inbox(text), portal.work_save_task(text, uuid, integer, text, text, text, date, text, uuid, uuid, uuid),
  portal.work_set_status(text, uuid, integer, text, text, text), portal.work_assign(text, uuid, integer, uuid),
  portal.work_add_watcher(text, uuid, uuid, text), portal.work_remove_watcher(text, uuid), portal.work_remind(text, uuid, text),
  portal.work_escalate(text, uuid, text), portal.work_acknowledge(text, uuid, text), portal.work_templates(text, uuid),
  portal.work_save_template(text, uuid, integer, text, text, text, text, text, text, integer, integer, date, integer, text, text, text, text, text, uuid, date, date, text),
  portal.work_set_template_enabled(text, uuid, boolean), portal.work_template_preview(text, uuid, integer),
  portal.work_permission_options(text), portal.work_reminder_rules(text),
  portal.work_save_reminder_rule(text, integer, text, text, text, text, text)
  to authenticated, service_role;

-- The job through the portal's protected route (POST /api/jobs/work, server-only secret; not scheduled, OPEN_DECISIONS #225).
create function portal.work_run_due(p_now timestamptz)
returns jsonb
language sql
volatile
security invoker
set search_path = ''
as $$ select work.run_due(coalesce(p_now, now())) $$;

comment on function portal.work_run_due(timestamptz) is 'Runs the task job (work.run_due) for the IST day of p_now (null = now). Service role only: called by the portal''s protected route POST /api/jobs/work with a server-only secret, or by pg_cron once the lead schedules it (OPEN_DECISIONS #225). Security invoker.';

revoke execute on function portal.work_run_due(timestamptz) from public, authenticated, anon;
grant execute on function portal.work_run_due(timestamptz) to service_role;
