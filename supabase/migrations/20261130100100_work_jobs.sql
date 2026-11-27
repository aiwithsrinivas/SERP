-- Module: work · The jobs of the task model as idempotent SQL functions (CORE_FOUNDATION §14.7.1 "Jobs"; DATABASE_DESIGN
-- §8.1.1): the template generator, the milestone-task sync, reminders and the escalation ladder, all behind work.run_due(p_now),
-- plus "Escalate now", the closing contract for the field-reports slice (work.complete_from_report) and the trigger that
-- closes a milestone's task when the milestone is reached.
-- No scheduler is created here (no pg_cron, no hosted schedule): the lead schedules work.run_due later, through pg_cron or the
-- portal's protected route POST /api/jobs/work (OPEN_DECISIONS #225). Every function is safe to run again for the same day:
-- the unique indexes on work.tasks, work.task_reminders and work.task_escalations make repeated runs write nothing new.
-- Dates are IST (district-local time for every pilot district).

-- ---------------------------------------------------------------------------------------------
-- Rules and calendar helpers
-- ---------------------------------------------------------------------------------------------
create function work.rule_for(p_district_id uuid)
returns table (before_days integer[], overdue_daily boolean, holiday_shift boolean, ladder jsonb, blocked_days integer,
               ack_hold_days integer, channels text[], digest_time time, quiet_start time, quiet_end time, has_override boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(d.before_days, p.before_days), coalesce(d.overdue_daily, p.overdue_daily), coalesce(d.holiday_shift, p.holiday_shift),
         coalesce(d.ladder, p.ladder), coalesce(d.blocked_days, p.blocked_days), coalesce(d.ack_hold_days, p.ack_hold_days),
         coalesce(d.channels, p.channels), coalesce(d.digest_time, p.digest_time), coalesce(d.quiet_start, p.quiet_start),
         coalesce(d.quiet_end, p.quiet_end), d.id is not null
    from work.reminder_rules p
    left join work.reminder_rules d on d.district_id = p_district_id and d.deleted_at is null and d.record_status = 'active'
   where p.district_id is null and p.deleted_at is null
   limit 1;
$$;

comment on function work.rule_for(uuid) is 'Effective reminder and escalation rules of a district: each field of the district override, or the platform default where the override leaves it empty (nothing is copied). has_override = the district has an override row.';

create function work.shift_sunday(p_day date, p_shift boolean)
returns date
language sql
immutable
set search_path = ''
as $$ select case when p_shift and extract(isodow from p_day) = 7 then p_day - 1 else p_day end $$;

comment on function work.shift_sunday(date, boolean) is 'The working day before when p_day is a Sunday and the shift is on (district holidays need a calendar, OPEN_DECISIONS #226).';

-- The period of a recurrence that contains a day, and its (unshifted) due date.
create function work.period_of(p_recurrence jsonb, p_anchor date)
returns table (period_key text, due_on date)
language sql
immutable
set search_path = ''
as $$
  select case p_recurrence ->> 'freq'
           when 'monthly' then to_char(date_trunc('month', p_anchor), 'YYYY-MM')
           when 'weekly' then to_char(p_anchor - (extract(isodow from p_anchor)::int - 1), 'IYYY-"W"IW')
           else 'once' end,
         case p_recurrence ->> 'freq'
           when 'monthly' then (date_trunc('month', p_anchor)::date
                                + (least((p_recurrence ->> 'day')::int,
                                         extract(day from (date_trunc('month', p_anchor) + interval '1 month' - interval '1 day'))::int) - 1))
           when 'weekly' then p_anchor - (extract(isodow from p_anchor)::int - 1) + ((p_recurrence ->> 'weekday')::int - 1)
           else (p_recurrence ->> 'on')::date end;
$$;

comment on function work.period_of(jsonb, date) is 'The period (YYYY-MM, ISO week YYYY-Www, or once) of a recurrence that contains the day, with its due date before any Sunday shift: monthly on day N (clamped to the month''s last day), weekly on an ISO weekday, once on its date.';

create function work.occurrences(p_recurrence jsonb, p_from date, p_count integer, p_shift boolean)
returns table (period_key text, due_on date)
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_anchor date := p_from;
  v_n      integer := 0;
  v_guard  integer := 0;
  v_p      record;
  v_due    date;
begin
  if p_recurrence ->> 'freq' = 'once' then
    v_due := work.shift_sunday((p_recurrence ->> 'on')::date, p_shift);
    if v_due >= p_from then
      period_key := 'once'; due_on := v_due; return next;
    end if;
    return;
  end if;
  while v_n < least(greatest(p_count, 0), 24) and v_guard < 60 loop
    v_guard := v_guard + 1;
    select * into v_p from work.period_of(p_recurrence, v_anchor);
    v_due := work.shift_sunday(v_p.due_on, p_shift);
    if v_due >= p_from then
      period_key := v_p.period_key; due_on := v_due; v_n := v_n + 1;
      return next;
    end if;
    v_anchor := case p_recurrence ->> 'freq' when 'monthly' then (date_trunc('month', v_anchor) + interval '1 month')::date else v_anchor + 7 end;
  end loop;
end;
$$;

comment on function work.occurrences(jsonb, date, integer, boolean) is 'The next due dates of a recurrence from a day on (at most 24), with the Sunday shift applied: the "preview next occurrences" of the template screen.';

-- ---------------------------------------------------------------------------------------------
-- Ladder targets (never names: assignments and permission scopes)
-- ---------------------------------------------------------------------------------------------
create function work.ladder_targets(p_task_id uuid, p_level integer, p_today date)
returns uuid[]
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_task    record;
  v_spec    jsonb;
  v_target  jsonb;
  v_exclude uuid[];
  v_ids     uuid[];
  v_dpath   extensions.ltree;
begin
  select t.id, t.district_id, t.geo_path, t.owner_user_id, t.project_id into v_task from work.tasks t where t.id = p_task_id;
  if not found then
    return null;
  end if;
  select r.ladder -> (p_level - 1) into v_spec from work.rule_for(v_task.district_id) r;
  if v_spec is null then
    return null; -- beyond the top of the ladder
  end if;
  select coalesce(array_agg(distinct x), '{}'::uuid[]) into v_exclude
    from work.task_escalations e, unnest(e.target_user_ids) x where e.task_id = p_task_id;
  if v_task.owner_user_id is not null then
    v_exclude := v_exclude || v_task.owner_user_id;
  end if;
  select g.path into v_dpath from geo.geo_units g where g.district_id = v_task.district_id and g.level = 'district' and g.deleted_at is null limit 1;

  for v_target in select e.value from jsonb_array_elements(v_spec -> 'targets') e loop
    v_ids := null;
    if v_target ->> 'kind' = 'project_owner' then
      if v_task.project_id is not null then
        select array_agg(distinct a.assignee_user_id) into v_ids
          from proj.assignments a
         where a.project_id = v_task.project_id and a.role = 'owner' and a.deleted_at is null and a.leg_id is null and a.unit_id is null
           and a.valid_from <= p_today and (a.valid_to is null or a.valid_to > p_today)
           and a.assignee_user_id <> all (v_exclude);
      end if;
    elsif v_target ->> 'kind' = 'nearest' then
      with h as (
        select s.user_id, coalesce(extensions.nlevel(s.scope_path), 0) as depth
          from authz.user_scopes s
         where s.permission_code = v_target ->> 'permission' and s.district_id = v_task.district_id
           and (s.valid_from is null or s.valid_from <= p_today) and (s.valid_to is null or s.valid_to > p_today)
           and (s.scope_path is null or v_task.geo_path operator(extensions.<@) s.scope_path)
           and s.user_id <> all (v_exclude)
      )
      select array_agg(distinct h.user_id) into v_ids from h where h.depth = (select max(x.depth) from h x);
    elsif v_target ->> 'kind' = 'district' then
      select array_agg(distinct s.user_id) into v_ids
        from authz.user_scopes s
       where s.permission_code = v_target ->> 'permission' and s.district_id = v_task.district_id
         and (s.valid_from is null or s.valid_from <= p_today) and (s.valid_to is null or s.valid_to > p_today)
         and (s.scope_path is null or s.scope_path operator(extensions.=) v_dpath)
         and s.user_id <> all (v_exclude);
    end if;
    if v_ids is not null and cardinality(v_ids) > 0 then
      return (select array_agg(x order by x) from unnest(v_ids) x);
    end if;
  end loop;
  return '{}'::uuid[];
end;
$$;

comment on function work.ladder_targets(uuid, integer, date) is 'People a task escalates to at a level, from the district''s effective ladder: the targets of the level are tried in order (project_owner = current owner assignment of the project; nearest = holders of the permission whose scope covers the task''s place, narrowest first; district = district-wide holders) until one gives people. Nobody appears twice in a ladder and the owner is never a target. null = beyond the top; empty = nobody found (logged so the gap shows).';

-- ---------------------------------------------------------------------------------------------
-- 1. Generator: tasks of the current period from enabled district templates
-- ---------------------------------------------------------------------------------------------
create function work.generate_from_templates(p_today date)
returns integer
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_tpl     record;
  v_cand    record;
  v_due     date;
  v_shift   boolean;
  v_n       integer;
  v_total   integer := 0;
begin
  for v_tpl in
    select t.* from work.task_templates t
     where t.enabled and t.district_id is not null and t.deleted_at is null and t.record_status = 'active'
     order by t.district_id, t.code
  loop
    select r.holiday_shift into v_shift from work.rule_for(v_tpl.district_id) r;
    for v_cand in
      select distinct p.period_key, p.due_on
        from unnest(array[p_today - 7, p_today, p_today + v_tpl.lead_days]) a(anchor), work.period_of(v_tpl.recurrence, a.anchor) p
    loop
      v_due := work.shift_sunday(v_cand.due_on, coalesce(v_shift, false));
      continue when v_due - v_tpl.lead_days > p_today or v_due < p_today - 7;
      continue when v_tpl.valid_from is not null and v_due < v_tpl.valid_from;
      continue when v_tpl.valid_to is not null and v_due >= v_tpl.valid_to;
      if v_tpl.owner_rule ->> 'kind' = 'group' then
        insert into work.tasks (district_id, geo_unit_id, source_type, source_id, period_key, title_en, title_te, description, owner_permission,
                                due_on, priority, form_key, source_system)
        values (v_tpl.district_id, v_tpl.geo_unit_id, 'template', v_tpl.id, v_cand.period_key, v_tpl.title_en, v_tpl.title_te, v_tpl.description_en,
                v_tpl.owner_rule ->> 'permission', v_due, v_tpl.priority, v_tpl.form_key, 'platform')
        on conflict do nothing;
      else
        insert into work.tasks (district_id, geo_unit_id, source_type, source_id, period_key, title_en, title_te, description, owner_user_id,
                                due_on, priority, form_key, source_system)
        select v_tpl.district_id, h.geo_unit_id, 'template', v_tpl.id, v_cand.period_key, v_tpl.title_en, v_tpl.title_te, v_tpl.description_en,
               h.user_id, v_due, v_tpl.priority, v_tpl.form_key, 'platform'
          from (
            select distinct on (s.user_id) s.user_id, coalesce(g.id, v_tpl.geo_unit_id) as geo_unit_id
              from authz.user_scopes s
              left join geo.geo_units g on s.scope_path is not null and g.path operator(extensions.=) s.scope_path and g.district_id = v_tpl.district_id
                                       and g.deleted_at is null and s.scope_path operator(extensions.<@) v_tpl.geo_path
             where s.permission_code = v_tpl.owner_rule ->> 'permission' and s.district_id = v_tpl.district_id
               and (s.valid_from is null or s.valid_from <= p_today) and (s.valid_to is null or s.valid_to > p_today)
               and (s.scope_path is null or s.scope_path operator(extensions.<@) v_tpl.geo_path or v_tpl.geo_path operator(extensions.<@) s.scope_path)
             order by s.user_id, extensions.nlevel(s.scope_path) desc nulls last
          ) h
        on conflict do nothing;
      end if;
      get diagnostics v_n = row_count;
      v_total := v_total + v_n;
    end loop;
  end loop;
  return v_total;
end;
$$;

comment on function work.generate_from_templates(date) is 'Creates the tasks of enabled district templates whose (Sunday-shifted) due date falls within lead_days ahead of the day, catching up seven days back: one per period and owner (each holder of the owner permission in the template''s geography, on their own scope root inside it; or one group task). Idempotent (unique index per template, period and owner). Returns the number created.';

-- ---------------------------------------------------------------------------------------------
-- 2. Milestone tasks: one task per open, planned milestone that has an owner; closed when it is reached
-- ---------------------------------------------------------------------------------------------
create function work.sync_milestone_tasks(p_today date)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_m       record;
  v_owner   uuid;
  v_task    record;
  v_created integer := 0;
  v_updated integer := 0;
  v_closed  integer := 0;
begin
  for v_m in
    select m.id, m.project_id, m.unit_id, m.leg_id, m.district_id, m.geo_unit_id, m.name_en, m.name_te, m.planned_on
      from proj.milestones m
      join proj.projects p on p.id = m.project_id and p.deleted_at is null and p.canonical_status not in ('closed', 'cancelled')
     where m.deleted_at is null and m.actual_on is null and m.planned_on is not null
  loop
    select a.assignee_user_id into v_owner
      from proj.assignments a
     where a.project_id = v_m.project_id and a.role = 'owner' and a.deleted_at is null
       and a.valid_from <= p_today and (a.valid_to is null or a.valid_to > p_today)
       and ((a.unit_id is not distinct from v_m.unit_id and a.leg_id is not distinct from v_m.leg_id)
            or (a.unit_id is null and a.leg_id is not distinct from v_m.leg_id)
            or (a.unit_id is null and a.leg_id is null))
     order by (v_m.unit_id is not null and a.unit_id is not distinct from v_m.unit_id) desc,
              (v_m.leg_id is not null and a.leg_id is not distinct from v_m.leg_id) desc, a.valid_from desc
     limit 1;
    continue when v_owner is null or not work.holds(v_owner, 'work.task.mine', v_m.district_id, null);
    select t.id, t.status, t.owner_user_id, t.due_on into v_task
      from work.tasks t where t.source_type = 'milestone' and t.source_id = v_m.id and t.deleted_at is null;
    if not found then
      insert into work.tasks (district_id, geo_unit_id, source_type, source_id, project_id, title_en, title_te, owner_user_id, due_on, source_system)
      values (v_m.district_id, v_m.geo_unit_id, 'milestone', v_m.id, v_m.project_id, v_m.name_en, v_m.name_te, v_owner, v_m.planned_on, 'platform')
      on conflict do nothing;
      v_created := v_created + 1;
    elsif v_task.status in ('open', 'in_progress', 'blocked')
          and (v_task.owner_user_id is distinct from v_owner or v_task.due_on is distinct from v_m.planned_on) then
      update work.tasks set owner_user_id = v_owner, owner_permission = null, due_on = v_m.planned_on where id = v_task.id;
      v_updated := v_updated + 1;
    end if;
  end loop;
  -- Reached milestones whose task is still open (normally closed at once by work.tg_milestone_reached).
  update work.tasks t
     set status = 'done', completed_by_ref = 'proj.milestones:' || m.id::text
    from proj.milestones m
   where t.source_type = 'milestone' and t.source_id = m.id and t.deleted_at is null and t.status in ('open', 'in_progress', 'blocked')
     and m.actual_on is not null;
  get diagnostics v_closed = row_count;
  return jsonb_build_object('created', v_created, 'updated', v_updated, 'closed', v_closed);
end;
$$;

comment on function work.sync_milestone_tasks(date) is 'Milestone tasks (CORE_FOUNDATION §14.7 "generated from milestones"): one task per open milestone with a planned date whose project, leg or unit has a current owner assignment (unit owner, else leg owner, else project owner) holding work.task.mine; due = planned date. A changed owner or plan updates the open task; a reached milestone closes it (proj.milestones:<id>). Idempotent.';

create function work.tg_milestone_reached()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.actual_on is not null and old.actual_on is null then
    update work.tasks
       set status = 'done', completed_by_ref = 'proj.milestones:' || new.id::text
     where source_type = 'milestone' and source_id = new.id and deleted_at is null and status in ('open', 'in_progress', 'blocked');
  end if;
  return null;
end;
$$;

comment on function work.tg_milestone_reached() is 'AFTER UPDATE OF actual_on on proj.milestones: when a milestone is reached (an accepted event), its open task closes with completed_by_ref proj.milestones:<id>. A backward correction does not reopen it.';

create trigger milestones_95_work_tasks after update of actual_on on proj.milestones
  for each row execute function work.tg_milestone_reached();

-- ---------------------------------------------------------------------------------------------
-- 3. Reminders (in-app): before the due date, on it, and daily while overdue
-- ---------------------------------------------------------------------------------------------
create function work.send_reminders(p_today date)
returns integer
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_n   integer;
  v_dow integer := extract(isodow from p_today)::int;
begin
  with t as (
    select t.id, t.due_on, coalesce(tpl.reminder_before_days, r.before_days) as offs, r.overdue_daily, r.holiday_shift
      from work.tasks t
      left join work.task_templates tpl on t.source_type = 'template' and tpl.id = t.source_id
      cross join lateral work.rule_for(t.district_id) r
     where t.status in ('open', 'in_progress') and t.deleted_at is null and t.record_status = 'active'
       and 'inapp' = any (r.channels)
       and not exists (select 1 from work.tasks w where w.id = t.waits_for_task_id and w.status not in ('done', 'cancelled'))
  ), due as (
    select t.id, case when o = 0 then 'due' else 'before' end as kind, o as offset_days
      from t, unnest(t.offs) o
     where p_today <= t.due_on
       and ((t.due_on - o = p_today and not (t.holiday_shift and v_dow = 7))
            or (t.holiday_shift and v_dow = 6 and t.due_on - o = p_today + 1))
    union all
    select t.id, 'overdue', -(p_today - t.due_on)
      from t
     where t.overdue_daily and p_today > t.due_on and not (t.holiday_shift and v_dow = 7)
  )
  insert into work.task_reminders (task_id, kind, offset_days, on_date, channel, source_system)
  select d.id, d.kind, d.offset_days, p_today, 'inapp', 'platform' from due d
  on conflict do nothing;
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;

comment on function work.send_reminders(date) is 'Writes the day''s in-app reminders (work.task_reminders) for open and in-progress tasks that are not waiting: each offset before the due date (the template''s or the rule set''s; 0 = due today), and one a day while overdue; with the Sunday shift a Sunday reminder comes on Saturday and nothing is sent on Sunday. Only when the effective channels include inapp. Idempotent per task, offset, day and channel. Returns the number written.';

-- ---------------------------------------------------------------------------------------------
-- 4. Escalation ladder: overdue (or blocked too long) tasks go up one level a day at most
-- ---------------------------------------------------------------------------------------------
create function work.escalate_due(p_today date)
returns integer
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_t       record;
  v_last    record;
  v_spec    jsonb;
  v_next    integer;
  v_after   integer;
  v_over    integer;
  v_blk     integer;
  v_reason  text;
  v_targets uuid[];
  v_n       integer;
  v_total   integer := 0;
begin
  for v_t in
    select t.id, t.district_id, t.due_on, t.status, t.blocked_since, r.ladder, r.blocked_days, r.ack_hold_days
      from work.tasks t
      cross join lateral work.rule_for(t.district_id) r
     where t.status in ('open', 'in_progress', 'blocked') and t.deleted_at is null and t.record_status = 'active'
       and not exists (select 1 from work.tasks w where w.id = t.waits_for_task_id and w.status not in ('done', 'cancelled'))
       and (t.due_on < p_today or t.status = 'blocked')
  loop
    continue when exists (select 1 from work.task_escalations e where e.task_id = v_t.id and e.on_date = p_today);
    select max(e.level) as level,
           (array_agg(e.acknowledged_at order by e.level desc))[1] as ack_at
      into v_last from work.task_escalations e where e.task_id = v_t.id;
    v_next := coalesce(v_last.level, 0) + 1;
    v_spec := v_t.ladder -> (v_next - 1);
    continue when v_spec is null;
    if v_last.ack_at is not null and (v_last.ack_at at time zone 'Asia/Kolkata')::date + v_t.ack_hold_days > p_today then
      continue;
    end if;
    v_after := (v_spec ->> 'after_days')::int;
    v_over := p_today - v_t.due_on;
    v_blk := case when v_t.status = 'blocked' then (p_today - (v_t.blocked_since at time zone 'Asia/Kolkata')::date) - v_t.blocked_days end;
    if v_blk is not null and v_blk > 0 and v_blk >= v_after and (v_over <= 0 or v_blk > v_over) then
      v_reason := 'blocked';
    elsif v_over > 0 and v_over >= v_after then
      v_reason := 'overdue';
    else
      continue;
    end if;
    v_targets := coalesce(work.ladder_targets(v_t.id, v_next, p_today), '{}'::uuid[]);
    insert into work.task_escalations (task_id, level, on_date, reason, target_user_ids, source_system)
    values (v_t.id, v_next, p_today, v_reason, v_targets, 'platform')
    on conflict do nothing;
    get diagnostics v_n = row_count;
    v_total := v_total + v_n;
  end loop;
  return v_total;
end;
$$;

comment on function work.escalate_due(date) is 'Escalation ladder (CORE_FOUNDATION §14.7.1): for each open, in-progress or blocked task that is not waiting, the next level is reached when the days overdue, or the days blocked beyond blocked_days, reach the level''s after_days; at most one level per task and day; an acknowledged level holds the next one for ack_hold_days; targets from work.ladder_targets. Done and cancelled tasks stop everything. Idempotent per task, level and day. Returns the number of levels reached.';

-- ---------------------------------------------------------------------------------------------
-- The job entry point
-- ---------------------------------------------------------------------------------------------
create function work.run_due(p_now timestamptz default now())
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_today date := (p_now at time zone 'Asia/Kolkata')::date;
  v_gen   integer;
  v_ms    jsonb;
  v_rem   integer;
  v_esc   integer;
begin
  if auth.uid() is not null and not authz.has_full_control() then
    raise exception using errcode = '42501', message = 'tasks: the task job runs as the service (or the Super Admin)';
  end if;
  v_gen := work.generate_from_templates(v_today);
  v_ms := work.sync_milestone_tasks(v_today);
  v_rem := work.send_reminders(v_today);
  v_esc := work.escalate_due(v_today);
  return jsonb_build_object('today', v_today, 'template_tasks', v_gen, 'milestone_tasks', v_ms, 'reminders', v_rem, 'escalations', v_esc);
end;
$$;

comment on function work.run_due(timestamptz) is 'The task job (CORE_FOUNDATION §14.7.1 "Jobs"): for the IST day of p_now, creates template tasks, syncs milestone tasks, writes reminders and reaches escalation levels, in that order; returns the counts. Idempotent per day: run it as often as you like. Runs as the service role (or the Super Admin); not scheduled here: pg_cron or POST /api/jobs/work (OPEN_DECISIONS #225). Tests pass a fixed p_now.';

-- ---------------------------------------------------------------------------------------------
-- Escalate now (manual, one level up) and the closing contract for the field-reports slice
-- ---------------------------------------------------------------------------------------------
create function work.escalate_now(p_task_id uuid, p_note text)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_task    record;
  v_today   date := (now() at time zone 'Asia/Kolkata')::date;
  v_level   integer;
  v_targets uuid[];
  v_id      uuid;
begin
  select t.id, t.district_id, t.geo_path, t.status into v_task from work.tasks t where t.id = p_task_id and t.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'tasks: task not found in your scope';
  end if;
  if not authz.can('work.task.update', v_task.district_id, v_task.geo_path) then
    raise exception using errcode = '42501', message = 'tasks: you cannot escalate this task';
  end if;
  if v_task.status in ('done', 'cancelled') then
    raise exception using errcode = '22023', message = 'tasks: the task is closed';
  end if;
  if exists (select 1 from work.task_escalations e where e.task_id = p_task_id and e.on_date = v_today) then
    raise exception using errcode = '22023', message = 'tasks: the task was already escalated today';
  end if;
  select coalesce(max(e.level), 0) + 1 into v_level from work.task_escalations e where e.task_id = p_task_id;
  v_targets := work.ladder_targets(p_task_id, v_level, v_today);
  if v_targets is null then
    raise exception using errcode = '22023', message = 'tasks: the task is already at the top of the ladder';
  end if;
  insert into work.task_escalations (task_id, level, on_date, reason, target_user_ids, escalated_by, note, source_system)
  values (p_task_id, v_level, v_today, 'manual', v_targets, auth.uid(), nullif(btrim(p_note), ''), 'portal')
  returning id into v_id;
  return v_id;
end;
$$;

comment on function work.escalate_now(uuid, text) is 'Escalate now (CORE_FOUNDATION §14.7.1 "Manual actions"): jumps the task one level up its ladder today, logged with the actor and note. Needs work.task.update over the task''s place; refused for a closed task, at the top of the ladder, or when the task was already escalated today (one level a day, like the job).';

create function work.complete_from_report(p_task_id uuid, p_report_id uuid, p_form_key text default null)
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_task record;
  v_ref  text := 'field.reports:' || p_report_id::text;
begin
  if p_task_id is null or p_report_id is null then
    raise exception using errcode = '22023', message = 'tasks: a task and a report are needed';
  end if;
  select t.id, t.district_id, t.geo_path, t.owner_user_id, t.owner_permission, t.status, t.form_key, t.completed_by_ref
    into v_task from work.tasks t where t.id = p_task_id and t.deleted_at is null for update;
  if not found then
    raise exception using errcode = 'P0002', message = 'tasks: task not found';
  end if;
  if auth.uid() is not null
     and coalesce(authz.work_task_party(v_task.id, v_task.district_id, v_task.geo_path, v_task.owner_user_id, v_task.owner_permission), '') <> 'owner'
     and not authz.can('work.task.update', v_task.district_id, v_task.geo_path) then
    raise exception using errcode = '42501', message = 'tasks: this report cannot close the task';
  end if;
  if v_task.form_key is null then
    raise exception using errcode = '22023', message = 'tasks: this task is not done by sending a form';
  end if;
  if p_form_key is not null and p_form_key <> v_task.form_key then
    raise exception using errcode = '22023', message = 'tasks: the report is of another form';
  end if;
  if v_task.status = 'done' then
    if v_task.completed_by_ref = v_ref then
      return 'already_closed';
    end if;
    raise exception using errcode = '22023', message = 'tasks: the task is already done';
  end if;
  if v_task.status = 'cancelled' then
    raise exception using errcode = '22023', message = 'tasks: the task was cancelled';
  end if;
  update work.tasks
     set status = 'done', completed_by_ref = v_ref, completed_by = auth.uid(), completed_at = now(), status_note = null
   where id = p_task_id;
  return 'closed';
end;
$$;

comment on function work.complete_from_report(uuid, uuid, text) is 'Contract for the field-reports slice (DATABASE_DESIGN §8.1 "Field link"): closes a task that has a form_key when the matching report is submitted. Call it in the same transaction as the report''s submission, as the submitting user (or the service role). Checks: the task exists (P0002), the caller owns it (person or group) or holds work.task.update over its place (42501), it has a form_key and, when given, the report''s form key matches (22023), it is not cancelled or done by another report (22023). Sets done, completed_by_ref = field.reports:<report id>, completed_by = the caller. Idempotent: the same report again returns already_closed; otherwise returns closed. A returned report reopens nothing.';

-- ---------------------------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------------------------
revoke execute on function work.rule_for(uuid), work.shift_sunday(date, boolean), work.period_of(jsonb, date),
  work.occurrences(jsonb, date, integer, boolean), work.ladder_targets(uuid, integer, date), work.generate_from_templates(date),
  work.sync_milestone_tasks(date), work.tg_milestone_reached(), work.send_reminders(date), work.escalate_due(date),
  work.run_due(timestamptz), work.escalate_now(uuid, text), work.complete_from_report(uuid, uuid, text) from public;
grant execute on function work.rule_for(uuid), work.shift_sunday(date, boolean), work.period_of(jsonb, date),
  work.occurrences(jsonb, date, integer, boolean), work.escalate_now(uuid, text), work.complete_from_report(uuid, uuid, text)
  to authenticated, service_role;
grant execute on function work.ladder_targets(uuid, integer, date), work.generate_from_templates(date), work.sync_milestone_tasks(date),
  work.send_reminders(date), work.escalate_due(date) to service_role;
grant execute on function work.run_due(timestamptz) to authenticated, service_role;
