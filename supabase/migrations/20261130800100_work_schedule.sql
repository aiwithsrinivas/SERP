-- Schedules the task job (OPEN_DECISIONS #225, decided by the owner 28-Nov-2026): pg_cron, daily at 06:00 IST
-- (00:30 UTC), job name work-run-due, command `select work.run_due(now())` (modules/work/README.md "The job").
--
-- Where pg_cron is not available (the PGlite stand-in, ADR-20/22, and any database without the extension) this migration
-- does nothing and does not fail: everything that needs the extension runs through EXECUTE (dynamic SQL), so the file
-- parses without the cron schema. On the hosted database pg_cron is offered by Supabase; the extension is created here
-- if it is not there yet.
--
-- Idempotent: a job of the same name is unscheduled first, so re-running the migration (or a later change of the time)
-- leaves exactly one job.
--
-- Who runs it: pg_cron runs the command as the user who scheduled it, i.e. the role applying the migrations (the database
-- owner, `postgres` on Supabase). work.run_due is security definer with its own check (service role or Super Admin, or no
-- signed-in user as here) and is idempotent per IST day, so a missed or repeated run is safe.
--
-- The Vercel cron route /api/jobs/work (bearer CRON_SECRET / SERP_JOBS_SECRET) stays the documented alternative and is NOT
-- enabled (apps/portal/vercel.json has no crons entry). Use one scheduler, never both.
do $migration$
begin
  if not exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    raise notice 'work schedule: pg_cron is not available here; the task job is not scheduled (run work.run_due by hand or use /api/jobs/work)';
    return;
  end if;
  execute 'create extension if not exists pg_cron';
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    execute $q$select cron.unschedule(j.jobid) from cron.job j where j.jobname = 'work-run-due'$q$;
  end if;
  execute $q$select cron.schedule('work-run-due', '30 0 * * *', 'select work.run_due(now())')$q$;
end;
$migration$;
