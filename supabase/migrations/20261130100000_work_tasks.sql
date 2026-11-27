-- Module: work · One task model: tasks, recurring templates, watchers, reminder rules, reminders, escalations and the task
-- history (ADR-18; CORE_FOUNDATION §14.7; DATABASE_DESIGN §8.1, as migrated in §8.1.1).
-- Standard columns (§2) on every district table, RLS through authz.*, no delete policy or grant (soft delete; the logs are
-- append-only), geo_path + inherit + guard + housekeeping + audit triggers and COMMENT ON everything.
-- The schema work stays NOT exposed through the API: staff use the security-invoker portal.work_* functions (third migration
-- of this slice); the jobs (generator, reminders, escalation ladder) are security-definer work.* functions run by the service
-- role (second migration). No owner, ladder target or reminder recipient is a person's name or a role name: owners come from
-- assignments (proj.assignments, iam.user_assignments) or from a permission code over a geography scope (configuration).
-- Rows written by the platform itself (the jobs, the milestone trigger, work.complete_from_report) are recognised by the
-- guards because they run as the function owner, not as `authenticated`: the guards are SECURITY INVOKER and read
-- current_user (a signed-in user calling portal.* runs as authenticated).
-- Additive only: a new schema, tables, functions, policies; nothing existing is changed.

create schema if not exists work;
comment on schema work is 'Tasks from every source (manual, templates, project milestones; circulars, visits, due diligence, fund rules and documents in later slices), task templates and the reporting calendar, watchers, reminder rules, the reminder and escalation logs and the task history (DATABASE_DESIGN §8.1). Not exposed through the API; staff use portal.work_* functions, jobs use work.run_due.';
revoke all on schema work from public;
grant usage on schema work to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Shape validators (immutable: they only inspect the jsonb given; used by check constraints)
-- ---------------------------------------------------------------------------------------------
create function work.valid_recurrence(p jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select jsonb_typeof(p) = 'object' and case p ->> 'freq'
    when 'monthly' then jsonb_typeof(p -> 'day') = 'number' and (p ->> 'day') ~ '^[0-9]+$' and (p ->> 'day')::int between 1 and 31
    when 'weekly' then jsonb_typeof(p -> 'weekday') = 'number' and (p ->> 'weekday') ~ '^[0-9]$' and (p ->> 'weekday')::int between 1 and 7
    when 'once' then jsonb_typeof(p -> 'on') = 'string' and (p ->> 'on') ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
    else false end
$$;

comment on function work.valid_recurrence(jsonb) is 'Shape of a template recurrence: {"freq":"monthly","day":1-31} (clamped to the month''s last day) | {"freq":"weekly","weekday":1-7 (ISO, 1 = Monday)} | {"freq":"once","on":"YYYY-MM-DD"}.';

create function work.valid_owner_rule(p jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select jsonb_typeof(p) = 'object'
     and p ->> 'kind' in ('each_holder', 'group')
     and coalesce(p ->> 'permission', '') ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'
     and (select count(*) from jsonb_object_keys(p)) = 2
$$;

comment on function work.valid_owner_rule(jsonb) is 'Shape of a template owner rule: {"kind":"each_holder","permission":"<code>"} = one task per person who currently holds the permission in the district within the template''s geography; {"kind":"group","permission":"<code>"} = one shared task owned by everyone who holds it over the task''s place. A permission code, never a name or a role name.';

create function work.valid_ladder(p jsonb)
returns boolean
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_level jsonb;
  v_t     jsonb;
  v_n     integer := 0;
  v_after integer := -1;
begin
  if jsonb_typeof(p) is distinct from 'array' or jsonb_array_length(p) > 10 then
    return false;
  end if;
  for v_level in select e.value from jsonb_array_elements(p) e loop
    v_n := v_n + 1;
    if jsonb_typeof(v_level) <> 'object' or (v_level ->> 'level') is distinct from v_n::text
       or coalesce(v_level ->> 'after_days', '') !~ '^[0-9]{1,3}$' or (v_level ->> 'after_days')::int < v_after
       or jsonb_typeof(v_level -> 'targets') is distinct from 'array' or jsonb_array_length(v_level -> 'targets') = 0 then
      return false;
    end if;
    v_after := (v_level ->> 'after_days')::int;
    for v_t in select e.value from jsonb_array_elements(v_level -> 'targets') e loop
      if jsonb_typeof(v_t) <> 'object' then return false; end if;
      if v_t ->> 'kind' = 'project_owner' then
        continue;
      elsif v_t ->> 'kind' in ('nearest', 'district') and coalesce(v_t ->> 'permission', '') ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$' then
        continue;
      end if;
      return false;
    end loop;
  end loop;
  return true;
end;
$$;

comment on function work.valid_ladder(jsonb) is 'Shape of an escalation ladder: levels 1..n in order, each {"level":n,"after_days":N (not decreasing),"targets":[...]}; a target is {"kind":"project_owner"} (the current owner assignment of the task''s project, leg or unit), {"kind":"nearest","permission":"<code>"} (holders of the permission whose scope covers the task''s place, the narrowest scope first) or {"kind":"district","permission":"<code>"} (district-wide holders). Targets are tried in order until one resolves to people.';

-- ---------------------------------------------------------------------------------------------
-- work.reminder_rules: one platform default + optional district override (CORE_FOUNDATION §14.7.1)
-- ---------------------------------------------------------------------------------------------
create table work.reminder_rules (
  id               uuid primary key default gen_random_uuid(),
  district_id      uuid references core.districts (id),
  before_days      integer[] check (before_days is null or (cardinality(before_days) between 0 and 6 and 0 <= all (before_days) and 30 >= all (before_days))),
  overdue_daily    boolean,
  holiday_shift    boolean,
  ladder           jsonb check (ladder is null or work.valid_ladder(ladder)),
  blocked_days     integer check (blocked_days is null or blocked_days between 1 and 60),
  ack_hold_days    integer check (ack_hold_days is null or ack_hold_days between 0 and 30),
  channels         text[] check (channels is null or (cardinality(channels) between 1 and 4
                                                      and channels <@ array['inapp', 'email', 'sms', 'whatsapp'])),
  digest_time      time,
  quiet_start      time,
  quiet_end        time,
  note             text check (note is null or length(note) <= 1000),
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system    text not null default 'portal',
  source_record_id text,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz,
  constraint reminder_rules_district_uniq unique nulls not distinct (district_id),
  constraint reminder_rules_platform_complete check (district_id is not null or (
    before_days is not null and overdue_daily is not null and holiday_shift is not null and ladder is not null
    and blocked_days is not null and ack_hold_days is not null and channels is not null))
);

comment on table work.reminder_rules is 'Reminder and escalation rule set (CORE_FOUNDATION §14.7.1; DATABASE_DESIGN §8.1): the platform default (district_id null, every field set, Super Admin only) and at most one override per district, whose null fields inherit the default (nothing is copied). Which fields a district may change comes from core.delegation_policies capability reminder_rules.override (limits.fields, limits.channels); the ladder, blocked threshold, acknowledge hold and SMS / WhatsApp stay with the Super Admin. work.effective_rule() resolves the values.';
comment on column work.reminder_rules.district_id is 'null = the platform default (one row); a value = that district''s override.';
comment on column work.reminder_rules.before_days is 'Reminder offsets in days before the due date (e.g. {2,1,0}; 0 = on the due day). A task template may carry its own offsets.';
comment on column work.reminder_rules.overdue_daily is 'true = one reminder every day while a task is overdue.';
comment on column work.reminder_rules.holiday_shift is 'true = a reminder or a template due date that falls on a Sunday moves to the working day before (Saturday); no overdue reminder is sent on a Sunday. District holidays need a calendar (not built).';
comment on column work.reminder_rules.ladder is 'Escalation ladder (work.valid_ladder): levels with after N days overdue (or blocked beyond blocked_days) and their targets, resolved from assignments and permission scopes, never names.';
comment on column work.reminder_rules.blocked_days is 'A task blocked for more than this many days escalates like an overdue one (days beyond the threshold count against after_days).';
comment on column work.reminder_rules.ack_hold_days is 'Days the next level is held after the person a task was escalated to acknowledges it (CORE_FOUNDATION: default 2).';
comment on column work.reminder_rules.channels is 'Channels: inapp | email | sms | whatsapp. Only in-app delivery exists (no email or SMS provider is approved, OPEN_DECISIONS #39); SMS and WhatsApp may be set only by the Super Admin.';
comment on column work.reminder_rules.digest_time is 'Time of the daily digest (IST) once a digest channel exists.';
comment on column work.reminder_rules.quiet_start is 'Start of quiet hours (IST): nothing is sent; it joins the morning digest. Applies once a push channel exists.';
comment on column work.reminder_rules.quiet_end is 'End of quiet hours (IST).';
comment on column work.reminder_rules.note is 'Why the rule set or override exists.';

-- ---------------------------------------------------------------------------------------------
-- work.task_templates: recurring definitions and the reporting calendar
-- ---------------------------------------------------------------------------------------------
create table work.task_templates (
  id                   uuid primary key default gen_random_uuid(),
  district_id          uuid references core.districts (id),
  geo_unit_id          uuid references geo.geo_units (id),
  geo_path             extensions.ltree,
  code                 text not null check (code ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$' and length(code) <= 80),
  title_en             text not null check (length(btrim(title_en)) between 1 and 200),
  title_te             text check (title_te is null or length(title_te) <= 300),
  description_en       text check (description_en is null or length(description_en) <= 2000),
  description_te       text check (description_te is null or length(description_te) <= 3000),
  recurrence           jsonb not null check (work.valid_recurrence(recurrence)),
  lead_days            integer not null default 5 check (lead_days between 0 and 60),
  owner_rule           jsonb not null check (work.valid_owner_rule(owner_rule)),
  form_key             text check (form_key is null or (form_key ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$' and length(form_key) <= 120)),
  priority             text not null default 'normal' check (priority in ('low', 'normal', 'high', 'urgent')),
  reminder_before_days integer[] check (reminder_before_days is null or (cardinality(reminder_before_days) between 0 and 6
                                        and 0 <= all (reminder_before_days) and 30 >= all (reminder_before_days))),
  enabled              boolean not null default false,
  valid_from           date,
  valid_to             date,
  is_example           boolean not null default false,
  note_en              text check (note_en is null or length(note_en) <= 1000),
  record_status        text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level          core.trust_level not null default 'reported',
  data_class           core.data_class not null default 'internal',
  source_system        text not null default 'portal',
  source_record_id     text,
  import_batch_id      uuid,
  created_at           timestamptz not null default now(),
  created_by           uuid references auth.users (id) on delete set null,
  updated_at           timestamptz not null default now(),
  updated_by           uuid references auth.users (id) on delete set null,
  row_version          integer not null default 1,
  deleted_at           timestamptz,
  constraint task_templates_period check (valid_to is null or valid_from is null or valid_to > valid_from),
  constraint task_templates_example_platform check (is_example = (district_id is null)),
  constraint task_templates_example_disabled check (district_id is not null or not enabled),
  constraint task_templates_place check (district_id is null or geo_unit_id is not null)
);

comment on table work.task_templates is 'Recurring task definitions and the reporting calendar (DATABASE_DESIGN §8.1): title, recurrence, owner rule (a permission code over the template''s geography, never a name), optional form_key when the task is done by sending a form, district scope. The job work.run_due creates the work.tasks rows of the current period (idempotent). district_id null = a platform configuration example (always disabled, is_example); a district copies it to use it. Nothing official is seeded (OPEN_DECISIONS #222).';
comment on column work.task_templates.district_id is 'District the template runs in; null = a platform example that is never run.';
comment on column work.task_templates.geo_unit_id is 'Geography the template covers (the district unit, a mandal or a village); its tasks lie inside it. Required for a district template.';
comment on column work.task_templates.code is 'Stable code, unique per district (e.g. field.monthly_visit).';
comment on column work.task_templates.title_en is 'Task title in English (copied to each task).';
comment on column work.task_templates.title_te is 'Task title in Telugu.';
comment on column work.task_templates.description_en is 'What the task asks for.';
comment on column work.task_templates.description_te is 'Telugu description.';
comment on column work.task_templates.recurrence is 'When tasks fall due (work.valid_recurrence): monthly on day N, weekly on an ISO weekday, or once on a date.';
comment on column work.task_templates.lead_days is 'Days before the due date on which the task is created (it then shows under This week / Later).';
comment on column work.task_templates.owner_rule is 'Who owns the tasks (work.valid_owner_rule): each holder of a permission, or the group of holders.';
comment on column work.task_templates.form_key is 'Key of the form whose submitted report closes the task (forms registry of the field-reports slice; not a foreign key yet). null = closed by hand.';
comment on column work.task_templates.priority is 'low | normal | high | urgent (copied to each task).';
comment on column work.task_templates.reminder_before_days is 'Reminder offsets of this task type (overrides the rule set''s before_days); null = the rule set''s.';
comment on column work.task_templates.enabled is 'true = the job creates tasks from it. Platform examples are always disabled; a new district template starts disabled.';
comment on column work.task_templates.valid_from is 'First due date the template covers (inclusive); null = no start limit.';
comment on column work.task_templates.valid_to is 'Due dates from this day on are not created (exclusive); null = open-ended.';
comment on column work.task_templates.is_example is 'true = a platform configuration example (district_id null), shown read-only so a district can copy it.';
comment on column work.task_templates.note_en is 'Source or reason (e.g. the document that names the reporting date).';

create unique index task_templates_code_idx on work.task_templates (coalesce(district_id, '00000000-0000-0000-0000-000000000000'::uuid), code)
  where deleted_at is null;
create index task_templates_district_idx on work.task_templates (district_id);
create index task_templates_geo_path_gist on work.task_templates using gist (geo_path);
create unique index task_templates_source_idx on work.task_templates (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- work.tasks: every task
-- ---------------------------------------------------------------------------------------------
create table work.tasks (
  id                uuid primary key default gen_random_uuid(),
  district_id       uuid not null references core.districts (id),
  geo_unit_id       uuid not null references geo.geo_units (id),
  geo_path          extensions.ltree,
  source_type       text not null default 'manual' check (source_type in ('template', 'milestone', 'circular', 'visit_plan', 'visit_followup',
                                                                     'visit_review', 'due_diligence', 'fund_rule', 'document', 'assignment', 'manual')),
  source_id         uuid,
  period_key        text check (period_key is null or period_key ~ '^([0-9]{4}-[0-9]{2}|[0-9]{4}-W[0-9]{2}|once)$'),
  project_id        uuid references proj.projects (id),
  title_en          text not null check (length(btrim(title_en)) between 1 and 200),
  title_te          text check (title_te is null or length(title_te) <= 300),
  description       text check (description is null or length(description) <= 4000),
  owner_user_id     uuid references auth.users (id),
  owner_permission  text check (owner_permission is null or owner_permission ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'),
  due_on            date not null,
  letter_due        date,
  priority          text not null default 'normal' check (priority in ('low', 'normal', 'high', 'urgent')),
  status            text not null default 'open' check (status in ('open', 'in_progress', 'blocked', 'done', 'cancelled')),
  blocked_reason    text check (blocked_reason is null or length(blocked_reason) <= 1000),
  blocked_since     timestamptz,
  status_note       text check (status_note is null or length(status_note) <= 1000),
  checklist         jsonb not null default '[]'::jsonb check (jsonb_typeof(checklist) = 'array' and jsonb_array_length(checklist) <= 50),
  form_key          text check (form_key is null or (form_key ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$' and length(form_key) <= 120)),
  waits_for_task_id uuid references work.tasks (id),
  completed_at      timestamptz,
  completed_by      uuid references auth.users (id) on delete set null,
  completed_by_ref  text check (completed_by_ref is null or completed_by_ref ~ '^[a-z_]+\.[a-z_]+:[0-9a-f-]{36}$'),
  record_status     text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level       core.trust_level not null default 'reported',
  data_class        core.data_class not null default 'internal',
  source_system     text not null default 'portal',
  source_record_id  text,
  import_batch_id   uuid,
  created_at        timestamptz not null default now(),
  created_by        uuid references auth.users (id) on delete set null,
  updated_at        timestamptz not null default now(),
  updated_by        uuid references auth.users (id) on delete set null,
  row_version       integer not null default 1,
  deleted_at        timestamptz,
  constraint tasks_one_owner check (num_nonnulls(owner_user_id, owner_permission) = 1),
  constraint tasks_blocked_reason check (status <> 'blocked' or nullif(btrim(coalesce(blocked_reason, '')), '') is not null),
  constraint tasks_done_stamped check (status <> 'done' or completed_at is not null),
  constraint tasks_source_id check ((source_type = 'manual') = (source_id is null)),
  constraint tasks_period check ((source_type = 'template') = (period_key is not null)),
  constraint tasks_not_self_waiting check (waits_for_task_id is distinct from id)
);

comment on table work.tasks is 'Every task of the platform (ADR-18; DATABASE_DESIGN §8.1; CORE_FOUNDATION §14.7): manual, from a template (one per period and owner), from a project milestone (one per milestone, closed when it is reached), and later from circulars, visits, due diligence, fund rules and documents. One owner: a person, or a group = holders of a permission over the task''s place (e.g. "APMs (all mandals)"). RLS: owners and watchers see their tasks, supervisors by geography (work.task.read), PD and admins the district.';
comment on column work.tasks.geo_unit_id is 'Place of the task (required): the district unit, a mandal or a village; from the project or milestone when the task has one. Drives RLS.';
comment on column work.tasks.source_type is 'Where the task comes from: template | milestone | circular | visit_plan | visit_followup | visit_review | due_diligence | fund_rule | document | assignment | manual. Users create manual tasks; the other sources are written by the platform (jobs, triggers, confirm screens of later slices).';
comment on column work.tasks.source_id is 'Id of the source row (template, milestone, circular action item, visit, ...); null only for manual tasks. Fixed.';
comment on column work.tasks.period_key is 'Period of a template task (YYYY-MM, YYYY-Www or once): with source_id and the owner, one task per period (idempotent generator).';
comment on column work.tasks.project_id is 'Project the task belongs to; null for district and field tasks. Fixed.';
comment on column work.tasks.title_en is 'Title in English.';
comment on column work.tasks.title_te is 'Title in Telugu.';
comment on column work.tasks.description is 'Details (plain text).';
comment on column work.tasks.owner_user_id is 'The owner (a person who holds a current role in the district); null when a group owns it.';
comment on column work.tasks.owner_permission is 'Group owner: everyone who holds this permission code over the task''s place owns it (shown on each of their boards); null when a person owns it.';
comment on column work.tasks.due_on is 'Working due date (IST date).';
comment on column work.tasks.letter_due is 'A circular''s original deadline, kept for audit when the working due date differs (circular slice).';
comment on column work.tasks.priority is 'low | normal | high | urgent.';
comment on column work.tasks.status is 'open | in_progress | blocked (reason) | done | cancelled. Done and cancelled are final.';
comment on column work.tasks.blocked_reason is 'Why the task is blocked (required while blocked).';
comment on column work.tasks.blocked_since is 'When the task became blocked (set by the guard): the base of the blocked-too-long escalation.';
comment on column work.tasks.status_note is 'Note given with the latest status change (also kept in work.task_events).';
comment on column work.tasks.checklist is 'Checklist items [{"text":..., "done":true|false}] (at most 50).';
comment on column work.tasks.form_key is 'Form whose submitted report closes the task (work.complete_from_report, called by the field-reports slice); such a task is not marked done by hand.';
comment on column work.tasks.waits_for_task_id is 'Predecessor: while it is not done the task is waiting and neither reminds nor escalates.';
comment on column work.tasks.completed_at is 'When the task was done.';
comment on column work.tasks.completed_by is 'Who marked it done (null for the platform).';
comment on column work.tasks.completed_by_ref is 'What closed it when not a person by hand: field.reports:<id> (the report that completed it) or proj.milestones:<id> (milestone reached).';

create index tasks_district_idx on work.tasks (district_id);
create index tasks_geo_path_gist on work.tasks using gist (geo_path);
create index tasks_owner_idx on work.tasks (owner_user_id) where owner_user_id is not null and deleted_at is null;
create index tasks_open_due_idx on work.tasks (district_id, due_on) where status in ('open', 'in_progress', 'blocked') and deleted_at is null;
create index tasks_project_idx on work.tasks (project_id) where project_id is not null;
create unique index tasks_template_period_idx on work.tasks (source_id, period_key, coalesce(owner_user_id, '00000000-0000-0000-0000-000000000000'::uuid),
  coalesce(owner_permission, '')) where source_type = 'template' and deleted_at is null;
create unique index tasks_milestone_idx on work.tasks (source_id) where source_type = 'milestone' and deleted_at is null;
create unique index tasks_source_idx on work.tasks (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- Children of a task: watchers, reminders, escalations, history
-- ---------------------------------------------------------------------------------------------
create table work.task_watchers (
  id               uuid primary key default gen_random_uuid(),
  task_id          uuid not null references work.tasks (id),
  user_id          uuid not null references auth.users (id),
  note             text check (note is null or length(note) <= 300),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'reported',
  data_class       core.data_class not null default 'internal',
  source_system    text not null default 'portal',
  source_record_id text,
  import_batch_id  uuid,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz
);

comment on table work.task_watchers is 'People informed about a task without owning it (DATABASE_DESIGN §8.1), e.g. the other roles a circular names. They see the task and its history; they do not change it. Removing a watcher = deleted_at (history stays).';
comment on column work.task_watchers.task_id is 'The task (fixed).';
comment on column work.task_watchers.user_id is 'The watcher (holds a current role in the district; fixed).';
comment on column work.task_watchers.note is 'Why the person watches (e.g. "named in the letter").';

create unique index task_watchers_current_idx on work.task_watchers (task_id, user_id) where deleted_at is null;
create index task_watchers_user_idx on work.task_watchers (user_id) where deleted_at is null;
create index task_watchers_district_idx on work.task_watchers (district_id);
create index task_watchers_geo_path_gist on work.task_watchers using gist (geo_path);
create unique index task_watchers_source_idx on work.task_watchers (source_system, source_record_id) where source_record_id is not null;

create table work.task_reminders (
  id                uuid primary key default gen_random_uuid(),
  task_id           uuid not null references work.tasks (id),
  kind              text not null check (kind in ('before', 'due', 'overdue', 'manual')),
  offset_days       integer check (offset_days is null or offset_days between -3650 and 30),
  on_date           date not null,
  channel           text not null default 'inapp' check (channel in ('inapp', 'email', 'sms', 'whatsapp')),
  recipient_user_id uuid references auth.users (id),
  sent_by           uuid references auth.users (id) on delete set null,
  note              text check (note is null or length(note) <= 500),
  district_id       uuid not null references core.districts (id),
  geo_unit_id       uuid references geo.geo_units (id),
  geo_path          extensions.ltree,
  record_status     text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level       core.trust_level not null default 'reported',
  data_class        core.data_class not null default 'internal',
  source_system     text not null default 'platform',
  source_record_id  text,
  import_batch_id   uuid,
  created_at        timestamptz not null default now(),
  created_by        uuid references auth.users (id) on delete set null,
  updated_at        timestamptz not null default now(),
  updated_by        uuid references auth.users (id) on delete set null,
  row_version       integer not null default 1,
  deleted_at        timestamptz,
  constraint task_reminders_offset check ((kind = 'manual') = (offset_days is null))
);

comment on table work.task_reminders is 'Append-only log of reminders (DATABASE_DESIGN §8.1): before the due date, on it, every day while overdue (the job) and "Remind owner" (manual, logged with the sender). Idempotent per task, offset, day and channel. In-app only for now (OPEN_DECISIONS #39): the reminder is shown in the owner''s inbox; nothing leaves the platform.';
comment on column work.task_reminders.task_id is 'The task (fixed).';
comment on column work.task_reminders.kind is 'before (offset days before due) | due (on the due day) | overdue (offset = minus days overdue) | manual (Remind owner).';
comment on column work.task_reminders.offset_days is 'Days before the due date (negative = days overdue); null for a manual reminder.';
comment on column work.task_reminders.on_date is 'IST day the reminder was sent.';
comment on column work.task_reminders.channel is 'Channel: inapp (the only one built) | email | sms | whatsapp.';
comment on column work.task_reminders.recipient_user_id is 'The person reminded; null = the task''s owner (person or group) at that time.';
comment on column work.task_reminders.sent_by is 'Who pressed Remind owner (manual); null for the job.';
comment on column work.task_reminders.note is 'Message with a manual reminder.';

create unique index task_reminders_once_idx on work.task_reminders (task_id, offset_days, on_date, channel) where kind <> 'manual';
create index task_reminders_task_idx on work.task_reminders (task_id, on_date);
create index task_reminders_district_idx on work.task_reminders (district_id);
create index task_reminders_geo_path_gist on work.task_reminders using gist (geo_path);
create unique index task_reminders_source_idx on work.task_reminders (source_system, source_record_id) where source_record_id is not null;

create table work.task_escalations (
  id               uuid primary key default gen_random_uuid(),
  task_id          uuid not null references work.tasks (id),
  level            integer not null check (level between 1 and 10),
  on_date          date not null,
  reason           text not null check (reason in ('overdue', 'blocked', 'manual')),
  target_user_ids  uuid[] not null default '{}'::uuid[],
  escalated_by     uuid references auth.users (id) on delete set null,
  note             text check (note is null or length(note) <= 500),
  acknowledged_by  uuid references auth.users (id) on delete set null,
  acknowledged_at  timestamptz,
  ack_note         text check (ack_note is null or length(ack_note) <= 500),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'reported',
  data_class       core.data_class not null default 'internal',
  source_system    text not null default 'platform',
  source_record_id text,
  import_batch_id  uuid,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz,
  constraint task_escalations_ack check ((acknowledged_by is null) = (acknowledged_at is null))
);

comment on table work.task_escalations is 'Append-only escalation levels (DATABASE_DESIGN §8.1; CORE_FOUNDATION §14.7.1): task, level, reason (overdue, blocked too long, or Escalate now), the people it went to (resolved from assignments and permission scopes; nobody twice in one ladder) and the acknowledgement. Idempotent per task, level and day; a level is reached once. Only the acknowledgement is ever written afterwards, by one of the targets.';
comment on column work.task_escalations.task_id is 'The task (fixed).';
comment on column work.task_escalations.level is 'Ladder level reached (1 = first step up).';
comment on column work.task_escalations.on_date is 'IST day the level was reached.';
comment on column work.task_escalations.reason is 'overdue | blocked (beyond the blocked threshold) | manual (Escalate now, jumps one level).';
comment on column work.task_escalations.target_user_ids is 'People the task was escalated to (auth.users ids). Empty when the ladder resolved nobody (logged so the gap shows).';
comment on column work.task_escalations.escalated_by is 'Who pressed Escalate now (manual); null for the job.';
comment on column work.task_escalations.note is 'Message with a manual escalation.';
comment on column work.task_escalations.acknowledged_by is 'Target who acknowledged it; the next level is then held for the rule''s ack_hold_days.';
comment on column work.task_escalations.acknowledged_at is 'When it was acknowledged.';
comment on column work.task_escalations.ack_note is 'Note with the acknowledgement (shown to the owner).';

create unique index task_escalations_once_idx on work.task_escalations (task_id, level, on_date);
create index task_escalations_task_idx on work.task_escalations (task_id, level);
create index task_escalations_targets_gin on work.task_escalations using gin (target_user_ids);
create index task_escalations_district_idx on work.task_escalations (district_id);
create index task_escalations_geo_path_gist on work.task_escalations using gist (geo_path);
create unique index task_escalations_source_idx on work.task_escalations (source_system, source_record_id) where source_record_id is not null;

create table work.task_events (
  id               uuid primary key default gen_random_uuid(),
  task_id          uuid not null references work.tasks (id),
  kind             text not null check (kind in ('created', 'status', 'assigned', 'due', 'edited', 'watcher', 'reminded', 'escalated', 'acknowledged')),
  from_value       text check (from_value is null or length(from_value) <= 300),
  to_value         text check (to_value is null or length(to_value) <= 300),
  note             text check (note is null or length(note) <= 1000),
  actor_user_id    uuid references auth.users (id) on delete set null,
  at               timestamptz not null default now(),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'reported',
  data_class       core.data_class not null default 'internal',
  source_system    text not null default 'platform',
  source_record_id text,
  import_batch_id  uuid,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz
);

comment on table work.task_events is 'Append-only history of a task (DATABASE_DESIGN §8.1.1): created, status changes with their note, reassignment, due-date and other edits, watchers, manual reminders, escalations and acknowledgements. Written only by the platform''s triggers (no insert or update right for users); the source of task.* events once integ.event_outbox exists (OPEN_DECISIONS #229).';
comment on column work.task_events.task_id is 'The task.';
comment on column work.task_events.kind is 'created | status | assigned | due | edited | watcher | reminded (manual) | escalated | acknowledged.';
comment on column work.task_events.from_value is 'Value before (status, owner as user:<id> / group:<permission>, due date).';
comment on column work.task_events.to_value is 'Value after.';
comment on column work.task_events.note is 'Note given with the change (status note, blocked reason, closing reference).';
comment on column work.task_events.actor_user_id is 'Who made the change; null for the platform (jobs, milestone reached, report).';
comment on column work.task_events.at is 'When it happened.';

create index task_events_task_idx on work.task_events (task_id, at);
create index task_events_district_idx on work.task_events (district_id);
create index task_events_geo_path_gist on work.task_events using gist (geo_path);
create unique index task_events_source_idx on work.task_events (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- Helpers used by RLS and the guards (security definer: they read scopes and delegation rows)
-- ---------------------------------------------------------------------------------------------
-- The caller's part in a task: owner (the person, or a holder of the group permission over the place), watcher, or
-- escalation target; null otherwise. Only for members of the district who use My tasks (work.task.mine).
create function authz.work_task_party(p_task_id uuid, p_district_id uuid, p_geo_path extensions.ltree, p_owner_user_id uuid,
                                      p_owner_permission text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
           when not authz.can_reach('work.task.mine', p_district_id, null) then null
           when p_owner_user_id = (select auth.uid()) then 'owner'
           when p_owner_permission is not null and authz.can_reach(p_owner_permission, p_district_id, p_geo_path) then 'owner'
           when exists (select 1 from work.task_watchers w
                         where w.task_id = p_task_id and w.user_id = (select auth.uid()) and w.deleted_at is null) then 'watcher'
           when exists (select 1 from work.task_escalations e
                         where e.task_id = p_task_id and (select auth.uid()) = any (e.target_user_ids)) then 'target'
         end;
$$;

comment on function authz.work_task_party(uuid, uuid, extensions.ltree, uuid, text) is 'The signed-in user''s part in a task: owner (owner_user_id, or holds the group''s owner_permission with a scope that reaches the task''s place: a district-level group task is on every holder''s board), watcher, escalation target, or null. Needs work.task.mine in the district. Used by the work.* policies (owners and watchers see their tasks; owners update status).';

-- Does a person hold a permission in a district today (any scope reaching the path; null path = anywhere in it)?
create function work.holds(p_user_id uuid, p_permission text, p_district_id uuid, p_path extensions.ltree)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from authz.user_scopes s
     where s.user_id = p_user_id and s.permission_code = p_permission
       and (s.district_id is null or s.district_id = p_district_id)
       and (s.valid_from is null or s.valid_from <= (now() at time zone 'Asia/Kolkata')::date)
       and (s.valid_to is null or s.valid_to > (now() at time zone 'Asia/Kolkata')::date)
       and (p_path is null or s.scope_path is null or p_path operator(extensions.<@) s.scope_path or s.scope_path operator(extensions.<@) p_path));
$$;

comment on function work.holds(uuid, text, uuid, extensions.ltree) is 'True when the person holds the permission today in the district with a scope that reaches the path (either way; null path = any scope in the district). Used to check task owners and watchers.';

create function work.permission_exists(p_code text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$ select exists (select 1 from iam.permissions p where p.code = p_code) $$;

comment on function work.permission_exists(text) is 'True when the permission code is in the catalogue (owner rules, group owners, ladder targets).';


-- Fields of a district override the caller may set and the channels they may choose (DATABASE_DESIGN §7.2 rule 5: limits
-- narrow an allow). The Super Admin may set everything; otherwise the union over the caller's roles of the effective
-- allow rows of capability reminder_rules.override (district row wins over the all-district row per role). SMS and
-- WhatsApp are never delegated.
create function work.override_limits(p_district_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_fields   jsonb;
  v_channels jsonb;
begin
  if authz.has_full_control() then
    return jsonb_build_object(
      'fields', to_jsonb(array['before_days', 'overdue_daily', 'holiday_shift', 'channels', 'ladder', 'blocked_days', 'ack_hold_days',
                               'digest_time', 'quiet_start', 'quiet_end']),
      'channels', to_jsonb(array['inapp', 'email', 'sms', 'whatsapp']));
  end if;
  with x as (
    select distinct on (d.grantee_role_id) d.effect, d.limits
      from core.delegation_policies d
     where d.capability = 'reminder_rules.override' and d.deleted_at is null
       and (d.district_id is null or d.district_id = p_district_id)
       and (d.valid_from is null or d.valid_from <= current_date)
       and (d.valid_to is null or d.valid_to > current_date)
       and d.grantee_role_id in (
             select a.role_id from iam.user_assignments a
              where a.user_id = (select auth.uid()) and a.deleted_at is null
                and a.valid_from <= current_date and (a.valid_to is null or a.valid_to > current_date)
                and (a.district_id is null or a.district_id = p_district_id))
     order by d.grantee_role_id, (d.district_id is not null) desc
  ), allow as (select x.limits from x where x.effect = 'allow')
  select coalesce((select jsonb_agg(distinct f.value)
                     from allow a, jsonb_array_elements_text(coalesce(a.limits -> 'fields', '[]'::jsonb)) f(value)
                    where f.value in ('before_days', 'overdue_daily', 'holiday_shift', 'channels', 'digest_time', 'quiet_start', 'quiet_end')), '[]'::jsonb),
         coalesce((select jsonb_agg(distinct c.value)
                     from allow a, jsonb_array_elements_text(coalesce(a.limits -> 'channels', '["inapp"]'::jsonb)) c(value)
                    where c.value in ('inapp', 'email')), '[]'::jsonb)
    into v_fields, v_channels;
  return jsonb_build_object('fields', v_fields, 'channels', v_channels);
end;
$$;

comment on function work.override_limits(uuid) is 'What the signed-in user may set in the district''s reminder-rule override: {"fields":[...],"channels":[...]} from the effective allow rows of reminder_rules.override for their roles (limits.fields; limits.channels, default in-app only). The ladder, blocked threshold and acknowledge hold, and SMS / WhatsApp, are never delegated; the Super Admin may set everything.';

-- ---------------------------------------------------------------------------------------------
-- Guards (SECURITY INVOKER: current_user tells a signed-in user (authenticated) from the platform's own functions)
-- ---------------------------------------------------------------------------------------------
create function work.tg_rule_guard()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_sys    boolean := current_user not in ('authenticated', 'anon') or auth.uid() is null;
  v_limits jsonb;
  v_col    text;
begin
  if tg_op = 'UPDATE' and new.district_id is distinct from old.district_id then
    raise exception using errcode = '42501', message = 'reminder rules: the district of a rule set is fixed';
  end if;
  if new.channels is not null and cardinality(new.channels) <> (select count(distinct c) from unnest(new.channels) c) then
    raise exception using errcode = '22023', message = 'reminder rules: a channel is listed twice';
  end if;
  if new.before_days is not null and cardinality(new.before_days) <> (select count(distinct b) from unnest(new.before_days) b) then
    raise exception using errcode = '22023', message = 'reminder rules: a reminder day is listed twice';
  end if;
  if v_sys or authz.has_full_control() then
    return new;
  end if;
  if new.district_id is null then
    raise exception using errcode = '42501', message = 'reminder rules: the platform default is set by the Super Admin';
  end if;
  v_limits := work.override_limits(new.district_id);
  foreach v_col in array array['before_days', 'overdue_daily', 'holiday_shift', 'channels', 'ladder', 'blocked_days', 'ack_hold_days',
                               'digest_time', 'quiet_start', 'quiet_end'] loop
    if ((tg_op = 'INSERT' and to_jsonb(new) -> v_col <> 'null'::jsonb)
        or (tg_op = 'UPDATE' and to_jsonb(new) -> v_col is distinct from to_jsonb(old) -> v_col))
       and not (v_limits -> 'fields') ? v_col then
      raise exception using errcode = '42501', message = format('reminder rules: %s is set by the Super Admin', v_col);
    end if;
  end loop;
  if new.channels is not null and exists (select 1 from unnest(new.channels) c where not (v_limits -> 'channels') ? c) then
    raise exception using errcode = '42501', message = 'reminder rules: this channel is set by the Super Admin';
  end if;
  return new;
end;
$$;

comment on function work.tg_rule_guard() is 'BEFORE INSERT/UPDATE on work.reminder_rules: the district is fixed; no channel or day twice; a signed-in user other than the Super Admin writes only a district override and only the fields and channels work.override_limits allows (delegation reminder_rules.override); the platform default is the Super Admin''s.';

create function work.tg_template_guard()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_sys   boolean := current_user not in ('authenticated', 'anon') or auth.uid() is null;
  v_level text;
begin
  if tg_op = 'UPDATE' and (new.district_id is distinct from old.district_id or new.is_example is distinct from old.is_example
                           or new.code is distinct from old.code) then
    raise exception using errcode = '42501', message = 'task templates: the district and code of a template are fixed';
  end if;
  if new.district_id is not null and (tg_op = 'INSERT' or new.geo_unit_id is distinct from old.geo_unit_id) then
    select g.level into v_level from geo.geo_units g
     where g.id = new.geo_unit_id and g.district_id = new.district_id and g.valid_to is null and g.deleted_at is null;
    if v_level is null or v_level not in ('district', 'mandal', 'village') then
      raise exception using errcode = '22023', message = 'task templates: the place must be the district, or a current mandal or village of it';
    end if;
  end if;
  if v_sys then
    return new;
  end if;
  if new.district_id is null and not authz.has_full_control() then
    raise exception using errcode = '42501', message = 'task templates: platform examples are kept by the Super Admin';
  end if;
  if (tg_op = 'INSERT' or new.owner_rule is distinct from old.owner_rule) and not work.permission_exists(new.owner_rule ->> 'permission') then
    raise exception using errcode = '22023', message = 'task templates: unknown permission in the owner rule';
  end if;
  return new;
end;
$$;

comment on function work.tg_template_guard() is 'BEFORE INSERT/UPDATE on work.task_templates: district, code and the example flag are fixed; a district template covers the district or a current mandal / village of it; the owner rule names a catalogued permission; platform examples are the Super Admin''s.';

create function work.tg_task_guard()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_uid     uuid := auth.uid();
  v_sys     boolean := current_user not in ('authenticated', 'anon') or auth.uid() is null;
  v_today   date := (now() at time zone 'Asia/Kolkata')::date;
  v_level   text;
  v_upd     boolean;
  v_asg     boolean;
  v_owner   boolean;
  v_changed text[];
  v_allowed text[] := array['updated_at', 'updated_by', 'row_version', 'completed_at', 'completed_by', 'blocked_since'];
  v_bad     text;
begin
  if tg_op = 'UPDATE' and (new.district_id is distinct from old.district_id or new.source_type is distinct from old.source_type
                           or new.source_id is distinct from old.source_id or new.period_key is distinct from old.period_key
                           or new.project_id is distinct from old.project_id) then
    raise exception using errcode = '42501', message = 'tasks: the district, source and project of a task are fixed';
  end if;
  if tg_op = 'INSERT' and new.project_id is not null and not v_sys then
    if not exists (select 1 from proj.projects p where p.id = new.project_id and p.district_id = new.district_id and p.deleted_at is null) then
      raise exception using errcode = '23503', message = 'tasks: project not found in this district';
    end if;
  end if;
  if tg_op = 'INSERT' or new.geo_unit_id is distinct from old.geo_unit_id then
    select g.level into v_level from geo.geo_units g
     where g.id = new.geo_unit_id and g.district_id = new.district_id and g.valid_to is null and g.deleted_at is null;
    if v_level is null then
      raise exception using errcode = '22023', message = 'tasks: the place must be a current place of this district';
    end if;
  end if;
  if new.waits_for_task_id is not null and (tg_op = 'INSERT' or new.waits_for_task_id is distinct from old.waits_for_task_id)
     and not exists (select 1 from work.tasks w where w.id = new.waits_for_task_id and w.district_id = new.district_id and w.deleted_at is null) then
    raise exception using errcode = '23503', message = 'tasks: the task it waits for is not in this district';
  end if;

  -- Status bookkeeping (users and platform alike).
  if new.status = 'blocked' then
    if nullif(btrim(coalesce(new.blocked_reason, '')), '') is null then
      raise exception using errcode = '22023', message = 'tasks: say why the task is blocked';
    end if;
    new.blocked_since := case when tg_op = 'UPDATE' and old.status = 'blocked' then old.blocked_since else now() end;
  else
    new.blocked_reason := null;
    new.blocked_since := null;
  end if;
  if new.status = 'done' then
    if tg_op = 'INSERT' or old.status <> 'done' then
      new.completed_at := coalesce(new.completed_at, now());
      new.completed_by := case when v_sys then new.completed_by else v_uid end;
    end if;
  elsif not v_sys then
    new.completed_at := null;
    new.completed_by := null;
  end if;

  if v_sys then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.source_type <> 'manual' then
      raise exception using errcode = '42501', message = 'tasks: only manual tasks are created here; the others come from their source';
    end if;
    if new.status <> 'open' then
      raise exception using errcode = '22023', message = 'tasks: a new task starts open';
    end if;
    if new.trust_level is distinct from 'reported'::core.trust_level or new.completed_by_ref is not null then
      raise exception using errcode = '42501', message = 'tasks: a new task starts as reported and open';
    end if;
    if new.due_on < v_today then
      raise exception using errcode = '22023', message = 'tasks: the due date is in the past';
    end if;
  else
    if old.status in ('done', 'cancelled') and new.status is distinct from old.status then
      raise exception using errcode = '22023', message = 'tasks: a closed task cannot be reopened; create a new one';
    end if;
    if new.form_key is distinct from old.form_key or new.completed_by_ref is distinct from old.completed_by_ref
       or new.trust_level is distinct from old.trust_level or new.letter_due is distinct from old.letter_due then
      raise exception using errcode = '42501', message = 'tasks: the form, closing reference, trust level and letter date are not changed here';
    end if;
    v_upd := authz.can('work.task.update', new.district_id, old.geo_path);
    v_asg := authz.can('work.task.assign', new.district_id, old.geo_path);
    v_owner := coalesce(authz.work_task_party(old.id, old.district_id, old.geo_path, old.owner_user_id, old.owner_permission) = 'owner', false);
    if v_owner or v_upd then v_allowed := v_allowed || array['status', 'blocked_reason', 'status_note', 'checklist']; end if;
    if v_upd then v_allowed := v_allowed || array['title_en', 'title_te', 'description', 'due_on', 'priority', 'waits_for_task_id',
                                                  'geo_unit_id', 'geo_path']; end if;
    if v_asg then v_allowed := v_allowed || array['owner_user_id', 'owner_permission']; end if;
    select array_agg(e.key) into v_changed from jsonb_each(to_jsonb(new)) e where e.value is distinct from to_jsonb(old) -> e.key;
    select c into v_bad from unnest(coalesce(v_changed, '{}'::text[])) c where c <> all (v_allowed) limit 1;
    if v_bad is not null then
      raise exception using errcode = '42501', message = format('tasks: you cannot change %s of this task', v_bad);
    end if;
    if new.status = 'cancelled' and old.status <> 'cancelled' then
      if not v_upd then
        raise exception using errcode = '42501', message = 'tasks: only a supervisor cancels a task';
      end if;
      if nullif(btrim(coalesce(new.status_note, '')), '') is null then
        raise exception using errcode = '22023', message = 'tasks: cancelling needs a note';
      end if;
    end if;
    if new.status = 'done' and old.status <> 'done' then
      if new.form_key is not null then
        raise exception using errcode = '22023', message = 'tasks: this task is done by sending its form';
      end if;
      if new.source_type = 'milestone' then
        raise exception using errcode = '22023', message = 'tasks: this task closes when the milestone is reached';
      end if;
    end if;
    if new.due_on is distinct from old.due_on and new.due_on < v_today then
      raise exception using errcode = '22023', message = 'tasks: the due date is in the past';
    end if;
  end if;

  if new.owner_user_id is not null and (tg_op = 'INSERT' or new.owner_user_id is distinct from old.owner_user_id)
     and not work.holds(new.owner_user_id, 'work.task.mine', new.district_id, null) then
    raise exception using errcode = '23514', message = 'tasks: the owner has no current role with tasks in this district';
  end if;
  if new.owner_permission is not null and (tg_op = 'INSERT' or new.owner_permission is distinct from old.owner_permission)
     and not work.permission_exists(new.owner_permission) then
    raise exception using errcode = '22023', message = 'tasks: unknown permission for the owner group';
  end if;
  return new;
end;
$$;

comment on function work.tg_task_guard() is 'BEFORE INSERT/UPDATE on work.tasks: district, source and project are fixed; the place is a current place of the district; blocked needs a reason (blocked_since kept); done stamps completed_at / completed_by. Signed-in users create manual, open, reported tasks due today or later; afterwards the owner (or group member) changes status, note and checklist, work.task.update holders also title, due date, priority, place and cancel (with a note), work.task.assign holders the owner. Closed tasks stay closed; a form task closes only from its report (work.complete_from_report) and a milestone task when the milestone is reached. The owner must hold work.task.mine in the district.';

create function work.tg_watcher_guard()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and (new.user_id is distinct from old.user_id) then
    raise exception using errcode = '42501', message = 'watchers: the person is fixed; remove the watcher and add another';
  end if;
  if tg_op = 'INSERT' and not work.holds(new.user_id, 'work.task.mine', new.district_id, null) then
    raise exception using errcode = '23514', message = 'watchers: the person has no current role with tasks in this district';
  end if;
  return new;
end;
$$;

comment on function work.tg_watcher_guard() is 'BEFORE INSERT/UPDATE on work.task_watchers: the watcher holds work.task.mine in the district; the person is fixed (remove = deleted_at).';

create function work.tg_reminder_guard()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_sys boolean := current_user not in ('authenticated', 'anon') or auth.uid() is null;
begin
  if tg_op = 'UPDATE' then
    raise exception using errcode = '42501', message = 'reminders: the reminder log is append-only';
  end if;
  if v_sys then
    return new;
  end if;
  if new.kind <> 'manual' then
    raise exception using errcode = '42501', message = 'reminders: only Remind owner is recorded by hand';
  end if;
  if exists (select 1 from work.tasks t where t.id = new.task_id and t.status in ('done', 'cancelled')) then
    raise exception using errcode = '22023', message = 'reminders: the task is closed';
  end if;
  new.sent_by := auth.uid();
  new.on_date := (now() at time zone 'Asia/Kolkata')::date;
  new.channel := 'inapp';
  new.recipient_user_id := null;
  new.source_system := 'portal';
  return new;
end;
$$;

comment on function work.tg_reminder_guard() is 'BEFORE INSERT/UPDATE on work.task_reminders: append-only; a signed-in user records only a manual reminder (Remind owner) of an open task, stamped with themselves, today and in-app.';

create function work.tg_escalation_guard()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_sys  boolean := current_user not in ('authenticated', 'anon') or auth.uid() is null;
  v_free text[] := array['acknowledged_by', 'acknowledged_at', 'ack_note', 'updated_at', 'updated_by', 'row_version'];
begin
  if tg_op = 'UPDATE' then
    if (to_jsonb(new) - v_free) is distinct from (to_jsonb(old) - v_free) then
      raise exception using errcode = '42501', message = 'escalations: only the acknowledgement of an escalation is recorded afterwards';
    end if;
    if old.acknowledged_at is not null then
      raise exception using errcode = '22023', message = 'escalations: already acknowledged';
    end if;
    if not v_sys and not (auth.uid() = any (old.target_user_ids)) then
      raise exception using errcode = '42501', message = 'escalations: only the person it was escalated to acknowledges it';
    end if;
    if not v_sys then
      new.acknowledged_by := auth.uid();
      new.acknowledged_at := now();
    end if;
    return new;
  end if;
  if v_sys then
    return new;
  end if;
  raise exception using errcode = '42501', message = 'escalations: use Escalate now (portal.work_escalate)';
end;
$$;

comment on function work.tg_escalation_guard() is 'BEFORE INSERT/UPDATE on work.task_escalations: levels are written by the ladder (the job, Escalate now through work.escalate_now); afterwards only the acknowledgement may be recorded, once, by one of the targets (stamped with them and now).';

-- Children: district and place from the task; the task is fixed.
create function work.tg_inherit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_task record;
begin
  if tg_op = 'UPDATE' and new.task_id is distinct from old.task_id then
    raise exception using errcode = '42501', message = 'tasks: the task of an entry is fixed';
  end if;
  select t.district_id, t.geo_unit_id into v_task from work.tasks t where t.id = new.task_id;
  if not found then
    raise exception using errcode = '23503', message = 'tasks: task not found';
  end if;
  new.district_id := v_task.district_id;
  new.geo_unit_id := v_task.geo_unit_id;
  return new;
end;
$$;

comment on function work.tg_inherit() is 'BEFORE INSERT/UPDATE on the children of a task (watchers, reminders, escalations, events): district and place from the task; the task is fixed.';

-- History: what changed on a task and in its children (written by the platform, never by users).
create function work.tg_history()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if tg_table_name = 'tasks' then
    if tg_op = 'INSERT' then
      insert into work.task_events (task_id, kind, to_value, actor_user_id) values (new.id, 'created', new.status, v_uid);
      return null;
    end if;
    if new.status is distinct from old.status or (new.status_note is distinct from old.status_note and new.status_note is not null) then
      insert into work.task_events (task_id, kind, from_value, to_value, note, actor_user_id)
      values (new.id, 'status', old.status, new.status,
              coalesce(case when new.status = 'blocked' then new.blocked_reason end, new.status_note,
                       case when new.completed_by_ref is not null and old.completed_by_ref is null then new.completed_by_ref end),
              case when new.completed_by_ref is not null and old.completed_by_ref is null then null else v_uid end);
    end if;
    if new.owner_user_id is distinct from old.owner_user_id or new.owner_permission is distinct from old.owner_permission then
      insert into work.task_events (task_id, kind, from_value, to_value, actor_user_id)
      values (new.id, 'assigned', coalesce('user:' || old.owner_user_id::text, 'group:' || old.owner_permission),
              coalesce('user:' || new.owner_user_id::text, 'group:' || new.owner_permission), v_uid);
    end if;
    if new.due_on is distinct from old.due_on then
      insert into work.task_events (task_id, kind, from_value, to_value, actor_user_id) values (new.id, 'due', old.due_on::text, new.due_on::text, v_uid);
    end if;
    if new.title_en is distinct from old.title_en or new.title_te is distinct from old.title_te or new.description is distinct from old.description
       or new.priority is distinct from old.priority or new.geo_unit_id is distinct from old.geo_unit_id then
      insert into work.task_events (task_id, kind, actor_user_id) values (new.id, 'edited', v_uid);
    end if;
  elsif tg_table_name = 'task_watchers' then
    if tg_op = 'INSERT' then
      insert into work.task_events (task_id, kind, to_value, actor_user_id) values (new.task_id, 'watcher', 'user:' || new.user_id::text, v_uid);
    elsif new.deleted_at is not null and old.deleted_at is null then
      insert into work.task_events (task_id, kind, from_value, actor_user_id) values (new.task_id, 'watcher', 'user:' || new.user_id::text, v_uid);
    end if;
  elsif tg_table_name = 'task_reminders' then
    if new.kind = 'manual' then
      insert into work.task_events (task_id, kind, note, actor_user_id) values (new.task_id, 'reminded', new.note, new.sent_by);
    end if;
  elsif tg_table_name = 'task_escalations' then
    if tg_op = 'INSERT' then
      insert into work.task_events (task_id, kind, to_value, note, actor_user_id)
      values (new.task_id, 'escalated', new.level::text, coalesce(new.note, new.reason), new.escalated_by);
    elsif new.acknowledged_at is not null and old.acknowledged_at is null then
      insert into work.task_events (task_id, kind, to_value, note, actor_user_id)
      values (new.task_id, 'acknowledged', new.level::text, new.ack_note, new.acknowledged_by);
    end if;
  end if;
  return null;
end;
$$;

comment on function work.tg_history() is 'AFTER INSERT/UPDATE on work.tasks and its children: appends work.task_events (created, status with its note or blocked reason or closing reference, assigned, due, edited, watcher added / removed, manual reminder, escalation, acknowledgement). Security definer: users cannot write the history.';

-- ---------------------------------------------------------------------------------------------
-- Triggers
-- ---------------------------------------------------------------------------------------------
create trigger reminder_rules_10_guard before insert or update on work.reminder_rules for each row execute function work.tg_rule_guard();
create trigger reminder_rules_20_housekeeping before insert or update on work.reminder_rules for each row execute function core.tg_row_housekeeping();
create trigger reminder_rules_90_audit after insert or update or delete on work.reminder_rules for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger task_templates_05_geo_path before insert or update on work.task_templates for each row execute function geo.tg_set_geo_path();
create trigger task_templates_10_guard before insert or update on work.task_templates for each row execute function work.tg_template_guard();
create trigger task_templates_20_housekeeping before insert or update on work.task_templates for each row execute function core.tg_row_housekeeping();
create trigger task_templates_90_audit after insert or update or delete on work.task_templates for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger tasks_05_geo_path before insert or update on work.tasks for each row execute function geo.tg_set_geo_path();
create trigger tasks_10_guard before insert or update on work.tasks for each row execute function work.tg_task_guard();
create trigger tasks_20_housekeeping before insert or update on work.tasks for each row execute function core.tg_row_housekeeping();
create trigger tasks_80_history after insert or update on work.tasks for each row execute function work.tg_history();
create trigger tasks_90_audit after insert or update or delete on work.tasks for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger task_watchers_01_inherit before insert or update on work.task_watchers for each row execute function work.tg_inherit();
create trigger task_watchers_05_geo_path before insert or update on work.task_watchers for each row execute function geo.tg_set_geo_path();
create trigger task_watchers_10_guard before insert or update on work.task_watchers for each row execute function work.tg_watcher_guard();
create trigger task_watchers_20_housekeeping before insert or update on work.task_watchers for each row execute function core.tg_row_housekeeping();
create trigger task_watchers_80_history after insert or update on work.task_watchers for each row execute function work.tg_history();
create trigger task_watchers_90_audit after insert or update or delete on work.task_watchers for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger task_reminders_01_inherit before insert or update on work.task_reminders for each row execute function work.tg_inherit();
create trigger task_reminders_05_geo_path before insert or update on work.task_reminders for each row execute function geo.tg_set_geo_path();
create trigger task_reminders_10_guard before insert or update on work.task_reminders for each row execute function work.tg_reminder_guard();
create trigger task_reminders_20_housekeeping before insert or update on work.task_reminders for each row execute function core.tg_row_housekeeping();
create trigger task_reminders_80_history after insert on work.task_reminders for each row execute function work.tg_history();
create trigger task_reminders_90_audit after insert or update or delete on work.task_reminders for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger task_escalations_01_inherit before insert or update on work.task_escalations for each row execute function work.tg_inherit();
create trigger task_escalations_05_geo_path before insert or update on work.task_escalations for each row execute function geo.tg_set_geo_path();
create trigger task_escalations_10_guard before insert or update on work.task_escalations for each row execute function work.tg_escalation_guard();
create trigger task_escalations_20_housekeeping before insert or update on work.task_escalations for each row execute function core.tg_row_housekeeping();
create trigger task_escalations_80_history after insert or update on work.task_escalations for each row execute function work.tg_history();
create trigger task_escalations_90_audit after insert or update or delete on work.task_escalations for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger task_events_01_inherit before insert or update on work.task_events for each row execute function work.tg_inherit();
create trigger task_events_05_geo_path before insert or update on work.task_events for each row execute function geo.tg_set_geo_path();
create trigger task_events_20_housekeeping before insert or update on work.task_events for each row execute function core.tg_row_housekeeping();
create trigger task_events_90_audit after insert or update or delete on work.task_events for each row execute function audit.tg_row_change('id', 'district_id', '');

-- ---------------------------------------------------------------------------------------------
-- Row level security. No delete policies (soft delete; the logs are append-only).
-- ---------------------------------------------------------------------------------------------
alter table work.reminder_rules enable row level security;
alter table work.task_templates enable row level security;
alter table work.tasks enable row level security;
alter table work.task_watchers enable row level security;
alter table work.task_reminders enable row level security;
alter table work.task_escalations enable row level security;
alter table work.task_events enable row level security;

create policy reminder_rules_select on work.reminder_rules for select to authenticated
  using (case when district_id is null then authz.is_member()
              else authz.can_reach('work.task.mine', district_id, null) or authz.can_reach('work.reminder_rule.manage', district_id, null) end);
create policy reminder_rules_insert on work.reminder_rules for insert to authenticated
  with check (case when district_id is null then authz.has_full_control()
                   else authz.can('work.reminder_rule.manage', district_id, null) and authz.delegated('reminder_rules.override', district_id) end);
create policy reminder_rules_update on work.reminder_rules for update to authenticated
  using (case when district_id is null then authz.has_full_control()
              else authz.can('work.reminder_rule.manage', district_id, null) and authz.delegated('reminder_rules.override', district_id) end)
  with check (case when district_id is null then authz.has_full_control()
                   else authz.can('work.reminder_rule.manage', district_id, null) and authz.delegated('reminder_rules.override', district_id) end);

create policy task_templates_select on work.task_templates for select to authenticated
  using (case when district_id is null then authz.is_member()
              else authz.can_reach('work.task.read', district_id, null) or authz.can_reach('work.template.manage', district_id, null) end);
create policy task_templates_insert on work.task_templates for insert to authenticated
  with check (case when district_id is null then authz.has_full_control()
                   else authz.can('work.template.manage', district_id, null) and authz.delegated('task_templates.manage', district_id) end);
create policy task_templates_update on work.task_templates for update to authenticated
  using (case when district_id is null then authz.has_full_control()
              else authz.can('work.template.manage', district_id, null) and authz.delegated('task_templates.manage', district_id) end)
  with check (case when district_id is null then authz.has_full_control()
                   else authz.can('work.template.manage', district_id, null) and authz.delegated('task_templates.manage', district_id) end);

create policy tasks_select on work.tasks for select to authenticated
  using (authz.can('work.task.read', district_id, geo_path)
         or authz.work_task_party(id, district_id, geo_path, owner_user_id, owner_permission) is not null);
create policy tasks_insert on work.tasks for insert to authenticated
  with check (authz.can('work.task.create', district_id, geo_path));
create policy tasks_update on work.tasks for update to authenticated
  using (authz.can('work.task.update', district_id, geo_path) or authz.can('work.task.assign', district_id, geo_path)
         or authz.work_task_party(id, district_id, geo_path, owner_user_id, owner_permission) = 'owner')
  with check (authz.can('work.task.update', district_id, geo_path) or authz.can('work.task.assign', district_id, geo_path)
              or authz.can_reach('work.task.mine', district_id, null));

create policy task_watchers_select on work.task_watchers for select to authenticated
  using (authz.is_member() and exists (select 1 from work.tasks t where t.id = task_id));
create policy task_watchers_insert on work.task_watchers for insert to authenticated
  with check (authz.can('work.task.update', district_id, geo_path));
create policy task_watchers_update on work.task_watchers for update to authenticated
  using (authz.can('work.task.update', district_id, geo_path)) with check (authz.can('work.task.update', district_id, geo_path));

create policy task_reminders_select on work.task_reminders for select to authenticated
  using (authz.is_member() and exists (select 1 from work.tasks t where t.id = task_id));
create policy task_reminders_insert on work.task_reminders for insert to authenticated
  with check (kind = 'manual' and authz.can('work.task.update', district_id, geo_path));

create policy task_escalations_select on work.task_escalations for select to authenticated
  using (authz.is_member() and ((select auth.uid()) = any (target_user_ids) or exists (select 1 from work.tasks t where t.id = task_id)));
create policy task_escalations_update on work.task_escalations for update to authenticated
  using (authz.is_member() and (select auth.uid()) = any (target_user_ids))
  with check (authz.is_member() and (select auth.uid()) = any (target_user_ids));

create policy task_events_select on work.task_events for select to authenticated
  using (authz.is_member() and exists (select 1 from work.tasks t where t.id = task_id));

-- ---------------------------------------------------------------------------------------------
-- Grants (no delete; the history and the job logs are written by the platform). anon gets nothing.
-- ---------------------------------------------------------------------------------------------
grant select on work.reminder_rules, work.task_templates, work.tasks, work.task_watchers, work.task_reminders, work.task_escalations,
  work.task_events to authenticated;
grant insert, update on work.reminder_rules, work.task_templates, work.tasks, work.task_watchers to authenticated;
grant insert on work.task_reminders to authenticated;
grant update on work.task_escalations to authenticated;
grant all on work.reminder_rules, work.task_templates, work.tasks, work.task_watchers, work.task_reminders, work.task_escalations,
  work.task_events to service_role;

revoke execute on function work.valid_recurrence(jsonb), work.valid_owner_rule(jsonb), work.valid_ladder(jsonb),
  authz.work_task_party(uuid, uuid, extensions.ltree, uuid, text), work.holds(uuid, text, uuid, extensions.ltree),
  work.permission_exists(text), work.override_limits(uuid), work.tg_rule_guard(), work.tg_template_guard(), work.tg_task_guard(),
  work.tg_watcher_guard(), work.tg_reminder_guard(), work.tg_escalation_guard(), work.tg_inherit(), work.tg_history() from public;
grant execute on function work.valid_recurrence(jsonb), work.valid_owner_rule(jsonb), work.valid_ladder(jsonb),
  authz.work_task_party(uuid, uuid, extensions.ltree, uuid, text), work.holds(uuid, text, uuid, extensions.ltree),
  work.permission_exists(text), work.override_limits(uuid), work.tg_rule_guard(), work.tg_template_guard(), work.tg_task_guard(),
  work.tg_watcher_guard(), work.tg_reminder_guard(), work.tg_escalation_guard() to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Configuration (insert-if-missing; the Super Admin owns it afterwards)
-- ---------------------------------------------------------------------------------------------
-- The platform default rule set: reminder offsets 2, 1 and 0 days before (CORE_FOUNDATION §14.7 "e.g. 2 days and 1 day
-- before" and §14.7.1 "2, 1, 0"), daily while overdue, Sunday shift, acknowledge hold 2 days (§14.7.1 default), in-app.
-- The ladder's days (1 / 3 / 7) and the blocked threshold (5) are not given by any document: proposals (OPEN_DECISIONS #224).
-- Targets: the project's owner or the nearest supervisor (work.escalation.receive) -> the next supervisor up -> the district
-- head (work.escalation.top), mirroring APM -> DPM -> PD without a role name.
insert into work.reminder_rules (district_id, before_days, overdue_daily, holiday_shift, ladder, blocked_days, ack_hold_days, channels,
                                 digest_time, quiet_start, quiet_end, note, source_system, source_record_id)
select null, array[2, 1, 0], true, true,
       '[{"level": 1, "after_days": 1, "targets": [{"kind": "project_owner"}, {"kind": "nearest", "permission": "work.escalation.receive"}]},
         {"level": 2, "after_days": 3, "targets": [{"kind": "nearest", "permission": "work.escalation.receive"}]},
         {"level": 3, "after_days": 7, "targets": [{"kind": "district", "permission": "work.escalation.top"}]}]'::jsonb,
       5, 2, array['inapp'], '08:00', '21:00', '07:00',
       'Platform default (CORE_FOUNDATION §14.7.1). Ladder days and the blocked threshold are proposals (OPEN_DECISIONS #224).',
       'platform', 'work:reminder_rules:platform'
 where not exists (select 1 from work.reminder_rules r where r.district_id is null);

-- Two configuration EXAMPLES named by the documents (DATABASE_DESIGN §8.1, CORE_FOUNDATION §14.7): platform rows, never
-- run (disabled, no district). The owner-rule permission is a placeholder a district replaces when it copies the example
-- (the field-reports slice brings its own codes). Not official templates (OPEN_DECISIONS #222).
insert into work.task_templates (district_id, code, title_en, title_te, description_en, recurrence, lead_days, owner_rule, form_key, priority,
                                 enabled, is_example, note_en, source_system, source_record_id)
select null, v.code, v.title_en, v.title_te, v.description_en, v.recurrence::jsonb, v.lead_days, v.owner_rule::jsonb, v.form_key, 'normal',
       false, true, v.note_en, 'platform', 'work:example:' || v.code
  from (values
    ('example.crp_monthly_shg_visit', 'CRP monthly SHG visit (example)', 'సీఆర్‌పీ నెలవారీ ఎస్‌హెచ్‌జీ సందర్శన (ఉదాహరణ)',
     'Configuration example: one visit task per CRP each month. Copy it to your district, choose the area and who owns it, then switch it on.',
     '{"freq": "monthly", "day": 25}', 10, '{"kind": "each_holder", "permission": "work.task.mine"}', null::text,
     'Example named in DATABASE_DESIGN §8 / §8.1 ("CRP monthly SHG visit"). The day of the month is not given by any document; set it when you copy the example.'),
    ('example.ifc_monthly_report', 'IFC monthly report, due 5th (example)', 'ఐఎఫ్‌సీ నెలవారీ నివేదిక, 5వ తేదీలోగా (ఉదాహరణ)',
     'Configuration example: the IFC monthly report, done by sending the report form. Copy it to your district, choose who owns it, then switch it on.',
     '{"freq": "monthly", "day": 5}', 7, '{"kind": "each_holder", "permission": "work.task.mine"}', 'field.ifc_monthly_report',
     'Example named in DATABASE_DESIGN §8.1 and ROLE_PERMISSION_MATRIX §5 ("IFC monthly report, due 5th"). The form key belongs to the field-reports slice.')
  ) as v(code, title_en, title_te, description_en, recurrence, lead_days, owner_rule, form_key, note_en)
 where not exists (select 1 from work.task_templates t where t.district_id is null and t.code = v.code);

-- ---------------------------------------------------------------------------------------------
-- Comments on the standard columns of every new table (DATABASE_DESIGN §2).
-- ---------------------------------------------------------------------------------------------
do $$
declare
  v_table text;
  v_col   record;
begin
  foreach v_table in array array['work.reminder_rules', 'work.task_templates', 'work.tasks', 'work.task_watchers', 'work.task_reminders',
                                 'work.task_escalations', 'work.task_events'] loop
    for v_col in
      select c.column_name, v.txt
        from information_schema.columns c
        join (values
          ('id', 'Row id (UUID).'),
          ('district_id', 'District that owns the row (tenant); children copy it from their task.'),
          ('geo_unit_id', 'Geography of the row (geo.geo_units.id) in the same district; children copy it from their task.'),
          ('geo_path', 'Path of geo_unit_id (set by trigger); drives RLS.'),
          ('record_status', 'active | inactive | merged | deleted.'),
          ('trust_level', 'Trust ladder (ADR-08): tasks and their logs are working records (reported); they are never published.'),
          ('data_class', 'Data classification (internal: no personal data beyond staff user ids).'),
          ('source_system', 'Origin of the row: platform (configuration, jobs), portal (entered by staff), or an approved import.'),
          ('source_record_id', 'Id in the source system, when imported (configuration seeds: work:<kind>:<code>).'),
          ('import_batch_id', 'Data Exchange batch that loaded the row (FK added with the data-exchange module).'),
          ('created_at', 'When the row was created.'),
          ('created_by', 'auth.users id that created the row; null for seeds and the platform''s jobs.'),
          ('updated_at', 'When the row was last changed.'),
          ('updated_by', 'auth.users id that last changed the row; null for the platform''s jobs.'),
          ('row_version', 'Optimistic-locking counter, incremented on every update.'),
          ('deleted_at', 'Soft-delete time; hard delete only via an approved purge (the logs are never deleted).')
        ) as v(col, txt) on v.col = c.column_name
       where c.table_schema = split_part(v_table, '.', 1)
         and c.table_name = split_part(v_table, '.', 2)
         and col_description(format('%I.%I', split_part(v_table, '.', 1), split_part(v_table, '.', 2))::regclass, c.ordinal_position::int) is null
    loop
      execute format('comment on column %I.%I.%I is %L',
                     split_part(v_table, '.', 1), split_part(v_table, '.', 2), v_col.column_name, v_col.txt);
    end loop;
  end loop;
end $$;
