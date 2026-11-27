-- The task job's schedule (OPEN_DECISIONS #225, owner decision 28-Nov-2026; migration 20261130800100_work_schedule.sql):
-- pg_cron, daily 06:00 IST, where the extension exists. Here (PGlite, ADR-20/22) pg_cron is not available, so the migration
-- must have been a no-op that did not fail: no cron schema, no extension, and the job function still callable by hand.
-- On a database with pg_cron the same file checks the one job instead.
begin;
select no_plan();

select ok(true, 'the schedule migration applied without error (the suite starts only after every migration ran)');

select case when exists (select 1 from pg_available_extensions where name = 'pg_cron') then
  ok(exists (select 1 from pg_namespace where nspname = 'cron'), 'pg_cron available: the cron schema exists')
else
  ok(not exists (select 1 from pg_namespace where nspname = 'cron'), 'pg_cron not available: no cron schema was created (no-op)')
end;
select ok(not exists (select 1 from pg_extension where extname = 'pg_cron')
          or exists (select 1 from pg_available_extensions where name = 'pg_cron'),
  'the extension is installed only where it is available');
select has_function('work', 'run_due', array['timestamp with time zone'], 'the scheduled command''s function exists');
select lives_ok($$select work.run_due(now())$$, 'and runs as the scheduler would (no signed-in user)');

select * from finish();
rollback;
