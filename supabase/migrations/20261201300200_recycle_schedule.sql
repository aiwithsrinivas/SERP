-- Schedules the recycle bin retention job (DATABASE_DESIGN §11.2; OPEN_DECISIONS #391), the same way as
-- 20261130800100_work_schedule.sql: pg_cron, daily at 02:30 IST (21:00 UTC, off-peak), job name recycle-bin-purge,
-- command `select core.recycle_purge_due(now())`.
--
-- Where pg_cron is not available (the PGlite stand-in, ADR-20/22, and any database without the extension) this migration
-- does nothing and does not fail: everything that needs the extension runs through EXECUTE (dynamic SQL), so the file parses
-- without the cron schema. On the hosted database pg_cron is offered by Supabase; the extension is created here if needed.
--
-- Idempotent: a job of the same name is unscheduled first, so re-running the migration (or a later change of the time) leaves
-- exactly one job. pg_cron runs the command as the role that scheduled it (the database owner); core.recycle_purge_due is
-- security definer, runs with no signed-in user and is idempotent, so a missed or repeated run is safe.
do $migration$
begin
  if not exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    raise notice 'recycle schedule: pg_cron is not available here; the purge job is not scheduled (run core.recycle_purge_due by hand)';
    return;
  end if;
  execute 'create extension if not exists pg_cron';
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    execute $q$select cron.unschedule(j.jobid) from cron.job j where j.jobname = 'recycle-bin-purge'$q$;
  end if;
  execute $q$select cron.schedule('recycle-bin-purge', '0 21 * * *', 'select core.recycle_purge_due(now())')$q$;
end;
$migration$;
