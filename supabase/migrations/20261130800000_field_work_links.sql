-- Wave 3 wiring (after the merge of the field-reports, tasks and field-app slices): the task links of field visits and
-- reports (OPEN_DECISIONS #246), the report -> task closing hook as the tasks slice published it, and an idempotent
-- "mark done" for the field app's offline outbox (OPEN_DECISIONS #273). DATABASE_DESIGN §8.1.1, §8.2, §8.3.
--
-- Expand only: two foreign keys (added NOT VALID, then validated), two partial indexes, one nullable column on work.tasks
-- with a partial unique index, one same-district trigger per table, a corrected trigger function and two new functions.
-- Nothing is dropped, renamed or narrowed.

-- =============================================================================================
-- 1. Foreign keys field.reports.task_id / field.visits.task_id -> work.tasks(id)
-- =============================================================================================
-- NOT VALID first (no long lock on a live table), then VALIDATE (checks the rows already there).
alter table field.reports add constraint reports_task_fk foreign key (task_id) references work.tasks (id) not valid;
alter table field.reports validate constraint reports_task_fk;
alter table field.visits add constraint visits_task_fk foreign key (task_id) references work.tasks (id) not valid;
alter table field.visits validate constraint visits_task_fk;

create index reports_task_idx on field.reports (task_id) where task_id is not null;
create index visits_task_idx on field.visits (task_id) where task_id is not null;

comment on column field.reports.task_id is 'Optional work.tasks row the report completes (a task with a form_key). Foreign key reports_task_fk; the task must be of the same district (field.tg_task_link). Sending the report closes the task through work.complete_from_report (field.tg_report_task); a return reopens nothing.';
comment on column field.visits.task_id is 'Optional work.tasks row this visit belongs to (visit plan, follow-up). Foreign key visits_task_fk; the task must be of the same district (field.tg_task_link). Linking does not close the task.';

-- =============================================================================================
-- 2. Same district: a visit or report links only a task of its own district
-- =============================================================================================
-- A foreign key alone accepts any task id (the check bypasses RLS), so another district's task could be named. The helper
-- is security definer because the caller may not be able to read the task (e.g. a group task of a supervisor); it answers
-- only yes / no for one id and one district.
create function field.task_in_district(p_task_id uuid, p_district_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from work.tasks t where t.id = p_task_id and t.district_id = p_district_id and t.deleted_at is null);
$$;

comment on function field.task_in_district(uuid, uuid) is 'True when the task exists, is not deleted and belongs to the district. Security definer (answers yes / no only) so field.tg_task_link can check a task the caller cannot read.';

revoke execute on function field.task_in_district(uuid, uuid) from public;
grant execute on function field.task_in_district(uuid, uuid) to authenticated, service_role;

create function field.tg_task_link()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if new.task_id is not null and (tg_op = 'INSERT' or new.task_id is distinct from old.task_id or new.district_id is distinct from old.district_id)
     and not field.task_in_district(new.task_id, new.district_id) then
    raise exception using errcode = '23503', message = 'field: the task is not a task of this district';
  end if;
  return new;
end;
$$;

comment on function field.tg_task_link() is 'BEFORE INSERT/UPDATE on field.reports and field.visits: a linked task (task_id) must be a current task of the same district (23503 otherwise). OPEN_DECISIONS #246.';

create trigger reports_12_task_link before insert or update on field.reports for each row execute function field.tg_task_link();
create trigger visits_12_task_link before insert or update on field.visits for each row execute function field.tg_task_link();

-- =============================================================================================
-- 3. The closing hook, matched to the tasks slice's published contract
-- =============================================================================================
-- The field slice looked the function up as work.complete_from_report(uuid,uuid); the tasks slice published
-- work.complete_from_report(uuid, uuid, text default null). to_regprocedure needs the exact argument types, so the hook
-- never fired after the merge. Same behaviour, the right signature, and the report's form key is passed so the tasks
-- slice can refuse a report of another form.
create or replace function field.tg_report_task()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_old text;
begin
  if tg_op = 'UPDATE' then
    v_old := old.status;
  end if;
  if new.task_id is not null and new.status = 'submitted' and v_old is distinct from 'submitted'
     and to_regprocedure('work.complete_from_report(uuid,uuid,text)') is not null then
    execute 'select work.complete_from_report($1, $2, $3)' using new.task_id, new.id, new.form_key;
  end if;
  return null;
end;
$$;

comment on function field.tg_report_task() is 'AFTER INSERT/UPDATE on field.reports: when a report with a task_id is sent (first time or again), calls work.complete_from_report(p_task_id, p_report_id, p_form_key) with the report''s form key (to_regprocedure guard; parameterised EXECUTE). Security invoker: the tasks slice decides whether the caller may close that task, and its refusal stops the send. Sending a corrected version again returns already_closed. A return reopens nothing (DATABASE_DESIGN §8.1).';

-- =============================================================================================
-- 4. Mark a task done from the field app, idempotent on the phone's client_uuid
-- =============================================================================================
alter table work.tasks add column done_client_uuid uuid;

comment on column work.tasks.done_client_uuid is 'Idempotency key of the "mark done" that closed the task from the field app''s offline outbox (portal.work_mark_done): a replay with the same key returns the task as already received. Set only by work.record_done_receipt in the same transaction as the closing; null for every other closing.';

create unique index tasks_done_client_uuid_idx on work.tasks (done_client_uuid) where done_client_uuid is not null;

-- Writes the receipt after the caller's own closing. Security definer because the task guard lets users change only the
-- status fields; the checks below allow it only for a task the caller closed in this very transaction.
create function work.record_done_receipt(p_task_id uuid, p_client_uuid uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  if p_task_id is null or p_client_uuid is null or auth.uid() is null then
    raise exception using errcode = '22023', message = 'tasks: a task, a receipt and a signed-in user are needed';
  end if;
  update work.tasks t
     set done_client_uuid = p_client_uuid
   where t.id = p_task_id and t.status = 'done' and t.completed_by = auth.uid() and t.completed_at = now()
     and t.done_client_uuid is null and t.deleted_at is null;
  if not found then
    raise exception using errcode = '42501', message = 'tasks: the receipt is only for a task you closed just now';
  end if;
end;
$$;

comment on function work.record_done_receipt(uuid, uuid) is 'Stores the field app''s client_uuid on a task the caller closed in the current transaction (status done, completed_by = caller, completed_at = now(), no receipt yet); 42501 otherwise. Security definer (the task guard keeps the column from users); called by portal.work_mark_done.';

revoke execute on function work.record_done_receipt(uuid, uuid) from public;
grant execute on function work.record_done_receipt(uuid, uuid) to authenticated;

create function portal.work_mark_done(p_district_code text, p_id uuid, p_note text, p_client_uuid uuid)
returns table (task_id uuid, status text, duplicate boolean)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := work.district_id(p_district_code);
  v_prev     record;
  v_task     record;
begin
  if p_client_uuid is not null then
    select t.id, t.completed_by, t.district_id into v_prev from work.tasks t where t.done_client_uuid = p_client_uuid;
    if found then
      if v_prev.completed_by is distinct from auth.uid() or v_prev.district_id is distinct from v_district then
        raise exception using errcode = '23505', message = 'tasks: this change was already received';
      end if;
      return query select v_prev.id, 'done'::text, true;
      return;
    end if;
  end if;
  select t.status, t.district_id into v_task from work.tasks t where t.id = p_id and t.deleted_at is null;
  if not found or v_task.district_id <> v_district then
    raise exception using errcode = 'P0002', message = 'tasks: task not found in your scope';
  end if;
  if v_task.status = 'done' then
    raise exception using errcode = '22023', message = 'tasks: the task is already done';
  end if;
  if v_task.status = 'cancelled' then
    raise exception using errcode = '22023', message = 'tasks: the task was cancelled';
  end if;
  -- The same path as the task record's Done (owner or work.task.update holder; the guard refuses a form task and a
  -- milestone task).
  perform portal.work_set_status(p_district_code, p_id, null, 'done', p_note, null);
  if p_client_uuid is not null then
    perform work.record_done_receipt(p_id, p_client_uuid);
  end if;
  return query select p_id, 'done'::text, false;
end;
$$;

comment on function portal.work_mark_done(text, uuid, text, uuid) is 'Marks a task done with an optional note, as the task record''s Done does (owner or group member, or a work.task.update holder; a form task closes only from its report and a milestone task from its milestone, 22023). For the field app''s offline outbox: idempotent on p_client_uuid, a replay by the same user returns the task with duplicate = true; the same key from another user is refused (23505). Already done or cancelled: 22023. Security invoker.';

revoke execute on function portal.work_mark_done(text, uuid, text, uuid) from public;
grant execute on function portal.work_mark_done(text, uuid, text, uuid) to authenticated;
