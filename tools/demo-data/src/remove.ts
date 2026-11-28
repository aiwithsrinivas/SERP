/**
 * Builds supabase/demo/remove.sql: one PL/pgSQL block that deletes every demo row (source_system = 'demo' AND
 * source_record_id like 'demo:%') in foreign-key-safe order, the demo setting and the demo scheme enablements, and then
 * asserts that no demo row is left anywhere. It never deletes a non-demo row by default:
 *  - Before anything is deleted, every foreign key in the database that points at a row to be deleted is checked
 *    (read from pg_constraint, so a table added later is covered too). A non-demo row that refers to a demo row
 *    (a real SHG federated to a demo VO, a real project linked to a demo FPO, a real lot with a demo producer, ...) stops
 *    the removal with a clear error and nothing is deleted; the operator detaches it first.
 *  - Rows that staff ADDED TO a demo record while showing it (a hire entry on a demo centre, an event on a demo project,
 *    a registration of a demo SHG, ...) are parts of that record. By default they also stop the removal (listed in the
 *    error); with serp.demo_absorb_edits = on (apply.mjs --remove --include-showcase-edits) they are deleted with their
 *    demo parent. A link between two institutions is such a part only when BOTH institutions are demo records.
 *  - Rows the PLATFORM wrote for a demo record (the task and report history, the daily job's reminders, escalations and
 *    milestone tasks of demo projects) are derived: they always go with their record and never stop the removal.
 * Audit rows (audit.*) are history and are left alone.
 */

/** Tables that can hold demo rows, in the order they are deleted (children before parents). */
export const DELETE_ORDER = [
  'field.report_links', 'field.report_events', 'field.evidence', 'field.reports', 'data.form_submissions', 'field.visits', 'field.sync_log',
  'work.task_escalations', 'work.task_reminders', 'work.task_watchers', 'work.task_events', 'work.tasks', 'work.task_templates',
  'mkt.lot_matches', 'mkt.enquiries', 'mkt.lot_producers', 'mkt.lots', 'mkt.buyers',
  'content.products',
  'proj.links', 'proj.assignments', 'proj.milestones', 'proj.events',
  'chc.bookings', 'chc.maintenance', 'chc.rate_cards', 'chc.equipment', 'chc.centres',
  'ifc.lsc_services', 'ifc.lscs', 'ifc.achievements', 'ifc.plan_lines', 'ifc.cluster_areas', 'ifc.clusters',
  'proj.units', 'proj.legs', 'proj.projects',
  'proj.targets', 'proj.aggregate_reports',
  'inst.institution_links', 'inst.registrations', 'inst.shg_details', 'inst.fpo_details', 'inst.institutions',
  'exchange.import_rows', 'exchange.import_batches',
  'mkt.commodities',
] as const;

/**
 * How rows that are not tagged demo are attached to a demo record, in the order they are collected (a step sees the rows
 * collected before it, so children of collected tasks and reports are found):
 *  - derived: written by the platform itself for a demo record (the task history, the daily job's reminders, escalations
 *    and milestone tasks, the report history). They always go with their record and never stop the removal (#418).
 *  - part: added by staff to a demo record while showing it (a hire entry, an event, a watcher, a manual reminder,
 *    an evidence file, a pulled-in link, a corrected version of a demo report). They stop the removal unless
 *    serp.demo_absorb_edits = on (--include-showcase-edits).
 */
export interface CollectStep {
  kind: 'derived' | 'part';
  child: string;
  col: string;
  parent: string;
  where?: string;
}

const part = (child: string, col: string, parent: string): CollectStep => ({ kind: 'part', child, col, parent });
const derived = (child: string, col: string, parent: string, where?: string): CollectStep => ({ kind: 'derived', child, col, parent, ...(where ? { where } : {}) });

export const COLLECT_STEPS: readonly CollectStep[] = [
  // The daily job (work.run_due) makes one task per open milestone of a project with an owner, and tasks from enabled templates.
  derived('work.tasks', 'source_id', 'proj.milestones', "c.source_system = 'platform' and c.source_type = 'milestone'"),
  derived('work.tasks', 'source_id', 'work.task_templates', "c.source_system = 'platform' and c.source_type = 'template'"),
  part('inst.registrations', 'institution_id', 'inst.institutions'),
  part('inst.shg_details', 'institution_id', 'inst.institutions'),
  part('inst.fpo_details', 'institution_id', 'inst.institutions'),
  part('chc.equipment', 'centre_id', 'chc.centres'),
  part('chc.rate_cards', 'centre_id', 'chc.centres'),
  part('chc.bookings', 'centre_id', 'chc.centres'),
  part('chc.maintenance', 'centre_id', 'chc.centres'),
  part('ifc.cluster_areas', 'cluster_id', 'ifc.clusters'),
  part('ifc.plan_lines', 'cluster_id', 'ifc.clusters'),
  part('ifc.achievements', 'cluster_id', 'ifc.clusters'),
  part('ifc.lscs', 'cluster_id', 'ifc.clusters'),
  part('ifc.lsc_services', 'cluster_id', 'ifc.clusters'),
  part('proj.legs', 'project_id', 'proj.projects'),
  part('proj.units', 'project_id', 'proj.projects'),
  part('proj.events', 'project_id', 'proj.projects'),
  part('proj.milestones', 'project_id', 'proj.projects'),
  part('proj.assignments', 'project_id', 'proj.projects'),
  part('proj.links', 'project_id', 'proj.projects'),
  part('work.tasks', 'project_id', 'proj.projects'),
  part('mkt.lot_producers', 'lot_id', 'mkt.lots'),
  part('mkt.lot_matches', 'enquiry_id', 'mkt.enquiries'),
  part('exchange.import_rows', 'batch_id', 'exchange.import_batches'),
  derived('work.task_events', 'task_id', 'work.tasks'),
  derived('work.task_reminders', 'task_id', 'work.tasks', "c.kind <> 'manual'"),
  derived('work.task_escalations', 'task_id', 'work.tasks', 'c.escalated_by is null'),
  part('work.task_watchers', 'task_id', 'work.tasks'),
  part('work.task_reminders', 'task_id', 'work.tasks'),
  part('work.task_escalations', 'task_id', 'work.tasks'),
  part('field.report_links', 'report_id', 'field.reports'),
  part('field.evidence', 'visit_id', 'field.visits'),
  part('field.evidence', 'report_id', 'field.reports'),
  derived('field.report_events', 'report_id', 'field.reports'),
];

/** Parts of a record: (child table, column, parent table). Rows here belong to their parent and go with it. */
export const OWNED_PARTS: readonly [string, string, string][] = COLLECT_STEPS.filter((s) => s.kind === 'part').map((s) => [s.child, s.col, s.parent] as [string, string, string]);
/** Rows the platform wrote for a demo record (always removed with it). */
export const DERIVED_PARTS: readonly CollectStep[] = COLLECT_STEPS.filter((s) => s.kind === 'derived');

const q = (s: string) => `'${s.replaceAll("'", "''")}'`;

export function removeSql(): string {
  const tagged = DELETE_ORDER.map((t) =>
    `  insert into pg_temp.demo_del (tbl, id, part)\n  select ${q(t)}::regclass, t.id, false from ${t} t where t.source_system = 'demo' and t.source_record_id like 'demo:%';`).join('\n');
  const collect = COLLECT_STEPS.map((x) =>
    `  -- ${x.kind === 'part' ? 'part (staff edit)' : 'derived (written by the platform)'}: ${x.child}.${x.col} -> ${x.parent}\n`
    + `  insert into pg_temp.demo_del (tbl, id, part)\n  select ${q(x.child)}::regclass, c.id, ${x.kind === 'part'} from ${x.child} c\n`
    + `   where c.${x.col} in (select d.id from pg_temp.demo_del d where d.tbl = ${q(x.parent)}::regclass)${x.where ? ` and ${x.where}` : ''}\n  on conflict do nothing;`).join('\n');
  const deletes = DELETE_ORDER.map((t) =>
    `  delete from ${t} t using pg_temp.demo_del d where d.tbl = ${q(t)}::regclass and d.id = t.id;\n  get diagnostics v_n = row_count;\n  if v_n > 0 then v_report := v_report || format(E'\\n  %s: %s', ${q(t)}, v_n); end if;`).join('\n');

  return `-- GENERATED FILE: do not edit by hand. Regenerate with \`pnpm demo:gen\` (tools/demo-data).
-- DEMO DATA PACK — removal. Deletes every row the demo pack wrote (source_system = 'demo' and source_record_id like
-- 'demo:%') in foreign-key-safe order, the setting demo.data.present and the scheme enablements the pack added, then
-- asserts that no demo row is left. Audit rows (audit.*) are kept as history.
-- Safety: nothing that is not demo data is deleted. A non-demo row that refers to a demo row stops the removal with an
-- error that lists it, and nothing is deleted. Rows staff added to a demo record while showing it (an event on a demo
-- project, a hire entry on a demo centre, a watcher on a demo task) also stop it, unless serp.demo_absorb_edits = 'on'
-- (apply.mjs --remove --include-showcase-edits), which deletes them with their demo record. Rows the platform itself wrote
-- for demo records (task and report history, the daily job's reminders, escalations and milestone tasks) always go with them.
-- Run as the database owner in ONE transaction (node tools/demo-data/apply.mjs --remove does). Idempotent.
set standard_conforming_strings = on;

do $demo$
declare
  v_absorb  boolean := coalesce(current_setting('serp.demo_absorb_edits', true), '') = 'on';
  v_blocked text := '';
  v_parts   text := '';
  v_report  text := '';
  v_n       bigint;
  r         record;
begin
  drop table if exists pg_temp.demo_del;
  create temp table demo_del (tbl regclass not null, id uuid not null, part boolean not null, primary key (tbl, id)) on commit drop;

  -- 1. Every row the pack wrote.
${tagged}

  -- 2. Rows attached to demo records that are not tagged demo: derived rows the platform wrote for them (the task and
  --    report history, the daily job's reminders, escalations and milestone tasks) always go with them; parts staff added
  --    while showing them are candidates to go with them (they stop the removal unless serp.demo_absorb_edits = on).
${collect}
  -- The answers of a demo report that staff corrected (a new version) and the versions before them are parts of the report.
  with recursive c as (
    select fr.form_submission_id as id from field.reports fr
     where fr.id in (select d.id from pg_temp.demo_del d where d.tbl = 'field.reports'::regclass)
    union
    select s.previous_id from data.form_submissions s join c on s.id = c.id where s.previous_id is not null
  )
  insert into pg_temp.demo_del (tbl, id, part)
  select 'data.form_submissions'::regclass, c.id, true from c
  on conflict do nothing;
  -- A link between institutions belongs to the demo pack only when both institutions are demo records.
  insert into pg_temp.demo_del (tbl, id, part)
  select 'inst.institution_links'::regclass, l.id, true from inst.institution_links l
   where l.parent_id in (select d.id from pg_temp.demo_del d where d.tbl = 'inst.institutions'::regclass)
     and l.child_id in (select d.id from pg_temp.demo_del d where d.tbl = 'inst.institutions'::regclass)
  on conflict do nothing;
  -- Parts of parts (e.g. a hire entry on new equipment of a demo centre) are covered: every part table above names
  -- its top record directly (centre_id, cluster_id, project_id, lot_id, enquiry_id, batch_id, institution_id, task_id,
  -- report_id, visit_id), and the steps run in order, so the children of collected tasks and reports are found.

  for r in select d.tbl, count(*) as n from pg_temp.demo_del d where d.part group by d.tbl order by d.tbl::text loop
    v_parts := v_parts || format(E'\\n  %s row(s) of %s', r.n, r.tbl);
  end loop;
  if v_parts <> '' and not v_absorb then
    raise exception using errcode = '55000',
      message = 'demo removal stopped, nothing was deleted: staff added these rows to demo records after the pack was loaded:' || v_parts,
      hint = 'Check them, then run node tools/demo-data/apply.mjs --remove --include-showcase-edits to delete them together with their demo records.';
  end if;

  -- 3. Any other row in the database that refers to a row about to be deleted stops the removal (every foreign key).
  for r in
    select c.conrelid::regclass as child, c.confrelid::regclass as parent, a.attname as col,
           exists (select 1 from pg_attribute x where x.attrelid = c.conrelid and x.attname = 'id' and not x.attisdropped) as has_id
      from pg_constraint c
      join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
     where c.contype = 'f' and cardinality(c.conkey) = 1
       and c.confrelid in (select distinct d.tbl::oid from pg_temp.demo_del d)
     order by c.conrelid::regclass::text, a.attname
  loop
    if r.has_id then
      execute format('select count(*) from %s c where c.%I in (select d.id from pg_temp.demo_del d where d.tbl = %L::regclass) '
                     || 'and not exists (select 1 from pg_temp.demo_del x where x.tbl = %L::regclass and x.id = c.id)',
                     r.child, r.col, r.parent, r.child) into v_n;
    else
      execute format('select count(*) from %s c where c.%I in (select d.id from pg_temp.demo_del d where d.tbl = %L::regclass)',
                     r.child, r.col, r.parent) into v_n;
    end if;
    if v_n > 0 then
      v_blocked := v_blocked || format(E'\\n  %s non-demo row(s) of %s.%s refer to demo rows of %s', v_n, r.child, r.col, r.parent);
    end if;
  end loop;
  -- Import rows refer to their records without a foreign key (target_id, match_target_id).
  select count(*) into v_n from exchange.import_rows x
   where not exists (select 1 from pg_temp.demo_del d where d.tbl = 'exchange.import_rows'::regclass and d.id = x.id)
     and (x.target_id in (select d.id from pg_temp.demo_del d) or x.match_target_id in (select d.id from pg_temp.demo_del d));
  if v_n > 0 then
    v_blocked := v_blocked || format(E'\\n  %s non-demo import row(s) of exchange.import_rows point at demo records (target_id / match_target_id)', v_n);
  end if;
  if v_blocked <> '' then
    raise exception using errcode = '55000',
      message = 'demo removal stopped, nothing was deleted: real (non-demo) data refers to demo records:' || v_blocked,
      hint = 'Detach or re-point those rows in the portal (or ask the Super Admin), then run the removal again.';
  end if;

  -- Evidence files staff uploaded to demo records: the row goes, the stored file stays (SQL does not touch storage objects).
  for r in select e.id, e.storage_bucket, e.storage_path from field.evidence e
            join pg_temp.demo_del d on d.tbl = 'field.evidence'::regclass and d.id = e.id order by e.storage_path loop
    raise notice 'demo: evidence % removed; delete its file % in bucket % from storage by hand', r.id, r.storage_path, r.storage_bucket;
  end loop;

  -- 4. Delete, children before parents (triggers fire; the audit trail records every deleted row).
${deletes}

  -- 5. Scheme enablements the pack added (tagged in settings). One that real targets now rely on is kept, untagged.
  for r in select pd.id, pd.district_id, pd.programme_id from proj.programme_districts pd
            where pd.settings ? 'demo_source_record_id' and pd.settings ->> 'demo_source_record_id' like 'demo:%' loop
    if exists (select 1 from proj.targets t where t.district_id = r.district_id and t.programme_id = r.programme_id and t.deleted_at is null) then
      update proj.programme_districts set settings = settings - 'demo_source_record_id' where id = r.id;
      raise notice 'demo: scheme enablement % kept (real targets use it); only its demo tag was removed', r.id;
    else
      delete from proj.programme_districts where id = r.id;
      v_report := v_report || format(E'\\n  proj.programme_districts: 1 (%s)', r.id);
    end if;
  end loop;

  -- 6. The banner setting.
  delete from core.settings where key = 'demo.data.present' and district_id is not null;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\\n  core.settings demo.data.present: %s', v_n); end if;

  -- 7. Nothing tagged demo may be left anywhere (every table with a source_system column, audit excepted).
  v_blocked := '';
  for r in
    select c.table_schema, c.table_name,
           exists (select 1 from information_schema.columns y where y.table_schema = c.table_schema and y.table_name = c.table_name
                    and y.column_name = 'source_record_id') as has_record_id
      from information_schema.columns c
      join information_schema.tables t on t.table_schema = c.table_schema and t.table_name = c.table_name and t.table_type = 'BASE TABLE'
     where c.column_name = 'source_system' and c.table_schema not in ('audit', 'pg_catalog', 'information_schema')
     order by 1, 2
  loop
    execute format('select count(*) from %I.%I t where t.source_system = ''demo''%s', r.table_schema, r.table_name,
                   case when r.has_record_id then ' or t.source_record_id like ''demo:%''' else '' end) into v_n;
    if v_n > 0 then v_blocked := v_blocked || format(E'\\n  %s.%s: %s', r.table_schema, r.table_name, v_n); end if;
  end loop;
  if exists (select 1 from core.settings s where s.key = 'demo.data.present' and s.district_id is not null) then
    v_blocked := v_blocked || E'\\n  core.settings demo.data.present';
  end if;
  if exists (select 1 from proj.programme_districts pd where pd.settings ? 'demo_source_record_id') then
    v_blocked := v_blocked || E'\\n  proj.programme_districts (demo tag)';
  end if;
  if v_blocked <> '' then
    raise exception using errcode = 'P0001', message = 'demo removal incomplete, rolled back: demo rows are left in' || v_blocked;
  end if;

  raise notice 'demo: removed%', case when v_report = '' then ' (nothing to remove)' else v_report end;
end
$demo$;
`;
}
