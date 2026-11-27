-- GENERATED FILE: do not edit by hand. Regenerate with `pnpm demo:gen` (tools/demo-data).
-- DEMO DATA PACK — removal. Deletes every row the demo pack wrote (source_system = 'demo' and source_record_id like
-- 'demo:%') in foreign-key-safe order, the setting demo.data.present and the scheme enablements the pack added, then
-- asserts that no demo row is left. Audit rows (audit.*) are kept as history.
-- Safety: nothing that is not demo data is deleted. A non-demo row that refers to a demo row stops the removal with an
-- error that lists it, and nothing is deleted. Rows staff added to a demo record while showing it (an event on a demo
-- project, a hire entry on a demo centre) also stop it, unless serp.demo_absorb_edits = 'on' (apply.mjs --remove
-- --include-showcase-edits), which deletes them with their demo record.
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
  insert into pg_temp.demo_del (tbl, id, part)
  select 'mkt.lot_matches'::regclass, t.id, false from mkt.lot_matches t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'mkt.enquiries'::regclass, t.id, false from mkt.enquiries t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'mkt.lot_producers'::regclass, t.id, false from mkt.lot_producers t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'mkt.lots'::regclass, t.id, false from mkt.lots t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'mkt.buyers'::regclass, t.id, false from mkt.buyers t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'proj.links'::regclass, t.id, false from proj.links t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'proj.assignments'::regclass, t.id, false from proj.assignments t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'proj.milestones'::regclass, t.id, false from proj.milestones t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'proj.events'::regclass, t.id, false from proj.events t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'chc.bookings'::regclass, t.id, false from chc.bookings t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'chc.maintenance'::regclass, t.id, false from chc.maintenance t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'chc.rate_cards'::regclass, t.id, false from chc.rate_cards t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'chc.equipment'::regclass, t.id, false from chc.equipment t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'chc.centres'::regclass, t.id, false from chc.centres t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'ifc.lsc_services'::regclass, t.id, false from ifc.lsc_services t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'ifc.lscs'::regclass, t.id, false from ifc.lscs t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'ifc.achievements'::regclass, t.id, false from ifc.achievements t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'ifc.plan_lines'::regclass, t.id, false from ifc.plan_lines t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'ifc.cluster_areas'::regclass, t.id, false from ifc.cluster_areas t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'ifc.clusters'::regclass, t.id, false from ifc.clusters t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'proj.units'::regclass, t.id, false from proj.units t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'proj.legs'::regclass, t.id, false from proj.legs t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'proj.projects'::regclass, t.id, false from proj.projects t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'proj.targets'::regclass, t.id, false from proj.targets t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'proj.aggregate_reports'::regclass, t.id, false from proj.aggregate_reports t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'inst.institution_links'::regclass, t.id, false from inst.institution_links t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'inst.registrations'::regclass, t.id, false from inst.registrations t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'inst.shg_details'::regclass, t.id, false from inst.shg_details t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'inst.fpo_details'::regclass, t.id, false from inst.fpo_details t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'inst.institutions'::regclass, t.id, false from inst.institutions t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'exchange.import_rows'::regclass, t.id, false from exchange.import_rows t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'exchange.import_batches'::regclass, t.id, false from exchange.import_batches t where t.source_system = 'demo' and t.source_record_id like 'demo:%';
  insert into pg_temp.demo_del (tbl, id, part)
  select 'mkt.commodities'::regclass, t.id, false from mkt.commodities t where t.source_system = 'demo' and t.source_record_id like 'demo:%';

  -- 2. Parts of demo records added after loading (not tagged demo): candidates to go with their record.
  insert into pg_temp.demo_del (tbl, id, part)
  select 'inst.registrations'::regclass, c.id, true from inst.registrations c
   where c.institution_id in (select d.id from pg_temp.demo_del d where d.tbl = 'inst.institutions'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'inst.shg_details'::regclass, c.id, true from inst.shg_details c
   where c.institution_id in (select d.id from pg_temp.demo_del d where d.tbl = 'inst.institutions'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'inst.fpo_details'::regclass, c.id, true from inst.fpo_details c
   where c.institution_id in (select d.id from pg_temp.demo_del d where d.tbl = 'inst.institutions'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'chc.equipment'::regclass, c.id, true from chc.equipment c
   where c.centre_id in (select d.id from pg_temp.demo_del d where d.tbl = 'chc.centres'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'chc.rate_cards'::regclass, c.id, true from chc.rate_cards c
   where c.centre_id in (select d.id from pg_temp.demo_del d where d.tbl = 'chc.centres'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'chc.bookings'::regclass, c.id, true from chc.bookings c
   where c.centre_id in (select d.id from pg_temp.demo_del d where d.tbl = 'chc.centres'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'chc.maintenance'::regclass, c.id, true from chc.maintenance c
   where c.centre_id in (select d.id from pg_temp.demo_del d where d.tbl = 'chc.centres'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'ifc.cluster_areas'::regclass, c.id, true from ifc.cluster_areas c
   where c.cluster_id in (select d.id from pg_temp.demo_del d where d.tbl = 'ifc.clusters'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'ifc.plan_lines'::regclass, c.id, true from ifc.plan_lines c
   where c.cluster_id in (select d.id from pg_temp.demo_del d where d.tbl = 'ifc.clusters'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'ifc.achievements'::regclass, c.id, true from ifc.achievements c
   where c.cluster_id in (select d.id from pg_temp.demo_del d where d.tbl = 'ifc.clusters'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'ifc.lscs'::regclass, c.id, true from ifc.lscs c
   where c.cluster_id in (select d.id from pg_temp.demo_del d where d.tbl = 'ifc.clusters'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'ifc.lsc_services'::regclass, c.id, true from ifc.lsc_services c
   where c.cluster_id in (select d.id from pg_temp.demo_del d where d.tbl = 'ifc.clusters'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'proj.legs'::regclass, c.id, true from proj.legs c
   where c.project_id in (select d.id from pg_temp.demo_del d where d.tbl = 'proj.projects'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'proj.units'::regclass, c.id, true from proj.units c
   where c.project_id in (select d.id from pg_temp.demo_del d where d.tbl = 'proj.projects'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'proj.events'::regclass, c.id, true from proj.events c
   where c.project_id in (select d.id from pg_temp.demo_del d where d.tbl = 'proj.projects'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'proj.milestones'::regclass, c.id, true from proj.milestones c
   where c.project_id in (select d.id from pg_temp.demo_del d where d.tbl = 'proj.projects'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'proj.assignments'::regclass, c.id, true from proj.assignments c
   where c.project_id in (select d.id from pg_temp.demo_del d where d.tbl = 'proj.projects'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'proj.links'::regclass, c.id, true from proj.links c
   where c.project_id in (select d.id from pg_temp.demo_del d where d.tbl = 'proj.projects'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'mkt.lot_producers'::regclass, c.id, true from mkt.lot_producers c
   where c.lot_id in (select d.id from pg_temp.demo_del d where d.tbl = 'mkt.lots'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'mkt.lot_matches'::regclass, c.id, true from mkt.lot_matches c
   where c.enquiry_id in (select d.id from pg_temp.demo_del d where d.tbl = 'mkt.enquiries'::regclass)
  on conflict do nothing;
  insert into pg_temp.demo_del (tbl, id, part)
  select 'exchange.import_rows'::regclass, c.id, true from exchange.import_rows c
   where c.batch_id in (select d.id from pg_temp.demo_del d where d.tbl = 'exchange.import_batches'::regclass)
  on conflict do nothing;
  -- A link between institutions belongs to the demo pack only when both institutions are demo records.
  insert into pg_temp.demo_del (tbl, id, part)
  select 'inst.institution_links'::regclass, l.id, true from inst.institution_links l
   where l.parent_id in (select d.id from pg_temp.demo_del d where d.tbl = 'inst.institutions'::regclass)
     and l.child_id in (select d.id from pg_temp.demo_del d where d.tbl = 'inst.institutions'::regclass)
  on conflict do nothing;
  -- Parts of parts (e.g. a hire entry on new equipment of a demo centre) are covered: every part table above names
  -- its top record directly (centre_id, cluster_id, project_id, lot_id, enquiry_id, batch_id, institution_id).

  for r in select d.tbl, count(*) as n from pg_temp.demo_del d where d.part group by d.tbl order by d.tbl::text loop
    v_parts := v_parts || format(E'\n  %s row(s) of %s', r.n, r.tbl);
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
      v_blocked := v_blocked || format(E'\n  %s non-demo row(s) of %s.%s refer to demo rows of %s', v_n, r.child, r.col, r.parent);
    end if;
  end loop;
  -- Import rows refer to their records without a foreign key (target_id, match_target_id).
  select count(*) into v_n from exchange.import_rows x
   where not exists (select 1 from pg_temp.demo_del d where d.tbl = 'exchange.import_rows'::regclass and d.id = x.id)
     and (x.target_id in (select d.id from pg_temp.demo_del d) or x.match_target_id in (select d.id from pg_temp.demo_del d));
  if v_n > 0 then
    v_blocked := v_blocked || format(E'\n  %s non-demo import row(s) of exchange.import_rows point at demo records (target_id / match_target_id)', v_n);
  end if;
  if v_blocked <> '' then
    raise exception using errcode = '55000',
      message = 'demo removal stopped, nothing was deleted: real (non-demo) data refers to demo records:' || v_blocked,
      hint = 'Detach or re-point those rows in the portal (or ask the Super Admin), then run the removal again.';
  end if;

  -- 4. Delete, children before parents (triggers fire; the audit trail records every deleted row).
  delete from mkt.lot_matches t using pg_temp.demo_del d where d.tbl = 'mkt.lot_matches'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'mkt.lot_matches', v_n); end if;
  delete from mkt.enquiries t using pg_temp.demo_del d where d.tbl = 'mkt.enquiries'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'mkt.enquiries', v_n); end if;
  delete from mkt.lot_producers t using pg_temp.demo_del d where d.tbl = 'mkt.lot_producers'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'mkt.lot_producers', v_n); end if;
  delete from mkt.lots t using pg_temp.demo_del d where d.tbl = 'mkt.lots'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'mkt.lots', v_n); end if;
  delete from mkt.buyers t using pg_temp.demo_del d where d.tbl = 'mkt.buyers'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'mkt.buyers', v_n); end if;
  delete from proj.links t using pg_temp.demo_del d where d.tbl = 'proj.links'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'proj.links', v_n); end if;
  delete from proj.assignments t using pg_temp.demo_del d where d.tbl = 'proj.assignments'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'proj.assignments', v_n); end if;
  delete from proj.milestones t using pg_temp.demo_del d where d.tbl = 'proj.milestones'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'proj.milestones', v_n); end if;
  delete from proj.events t using pg_temp.demo_del d where d.tbl = 'proj.events'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'proj.events', v_n); end if;
  delete from chc.bookings t using pg_temp.demo_del d where d.tbl = 'chc.bookings'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'chc.bookings', v_n); end if;
  delete from chc.maintenance t using pg_temp.demo_del d where d.tbl = 'chc.maintenance'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'chc.maintenance', v_n); end if;
  delete from chc.rate_cards t using pg_temp.demo_del d where d.tbl = 'chc.rate_cards'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'chc.rate_cards', v_n); end if;
  delete from chc.equipment t using pg_temp.demo_del d where d.tbl = 'chc.equipment'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'chc.equipment', v_n); end if;
  delete from chc.centres t using pg_temp.demo_del d where d.tbl = 'chc.centres'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'chc.centres', v_n); end if;
  delete from ifc.lsc_services t using pg_temp.demo_del d where d.tbl = 'ifc.lsc_services'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'ifc.lsc_services', v_n); end if;
  delete from ifc.lscs t using pg_temp.demo_del d where d.tbl = 'ifc.lscs'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'ifc.lscs', v_n); end if;
  delete from ifc.achievements t using pg_temp.demo_del d where d.tbl = 'ifc.achievements'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'ifc.achievements', v_n); end if;
  delete from ifc.plan_lines t using pg_temp.demo_del d where d.tbl = 'ifc.plan_lines'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'ifc.plan_lines', v_n); end if;
  delete from ifc.cluster_areas t using pg_temp.demo_del d where d.tbl = 'ifc.cluster_areas'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'ifc.cluster_areas', v_n); end if;
  delete from ifc.clusters t using pg_temp.demo_del d where d.tbl = 'ifc.clusters'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'ifc.clusters', v_n); end if;
  delete from proj.units t using pg_temp.demo_del d where d.tbl = 'proj.units'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'proj.units', v_n); end if;
  delete from proj.legs t using pg_temp.demo_del d where d.tbl = 'proj.legs'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'proj.legs', v_n); end if;
  delete from proj.projects t using pg_temp.demo_del d where d.tbl = 'proj.projects'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'proj.projects', v_n); end if;
  delete from proj.targets t using pg_temp.demo_del d where d.tbl = 'proj.targets'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'proj.targets', v_n); end if;
  delete from proj.aggregate_reports t using pg_temp.demo_del d where d.tbl = 'proj.aggregate_reports'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'proj.aggregate_reports', v_n); end if;
  delete from inst.institution_links t using pg_temp.demo_del d where d.tbl = 'inst.institution_links'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'inst.institution_links', v_n); end if;
  delete from inst.registrations t using pg_temp.demo_del d where d.tbl = 'inst.registrations'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'inst.registrations', v_n); end if;
  delete from inst.shg_details t using pg_temp.demo_del d where d.tbl = 'inst.shg_details'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'inst.shg_details', v_n); end if;
  delete from inst.fpo_details t using pg_temp.demo_del d where d.tbl = 'inst.fpo_details'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'inst.fpo_details', v_n); end if;
  delete from inst.institutions t using pg_temp.demo_del d where d.tbl = 'inst.institutions'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'inst.institutions', v_n); end if;
  delete from exchange.import_rows t using pg_temp.demo_del d where d.tbl = 'exchange.import_rows'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'exchange.import_rows', v_n); end if;
  delete from exchange.import_batches t using pg_temp.demo_del d where d.tbl = 'exchange.import_batches'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'exchange.import_batches', v_n); end if;
  delete from mkt.commodities t using pg_temp.demo_del d where d.tbl = 'mkt.commodities'::regclass and d.id = t.id;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  %s: %s', 'mkt.commodities', v_n); end if;

  -- 5. Scheme enablements the pack added (tagged in settings). One that real targets now rely on is kept, untagged.
  for r in select pd.id, pd.district_id, pd.programme_id from proj.programme_districts pd
            where pd.settings ? 'demo_source_record_id' and pd.settings ->> 'demo_source_record_id' like 'demo:%' loop
    if exists (select 1 from proj.targets t where t.district_id = r.district_id and t.programme_id = r.programme_id and t.deleted_at is null) then
      update proj.programme_districts set settings = settings - 'demo_source_record_id' where id = r.id;
      raise notice 'demo: scheme enablement % kept (real targets use it); only its demo tag was removed', r.id;
    else
      delete from proj.programme_districts where id = r.id;
      v_report := v_report || format(E'\n  proj.programme_districts: 1 (%s)', r.id);
    end if;
  end loop;

  -- 6. The banner setting.
  delete from core.settings where key = 'demo.data.present' and district_id is not null;
  get diagnostics v_n = row_count;
  if v_n > 0 then v_report := v_report || format(E'\n  core.settings demo.data.present: %s', v_n); end if;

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
    if v_n > 0 then v_blocked := v_blocked || format(E'\n  %s.%s: %s', r.table_schema, r.table_name, v_n); end if;
  end loop;
  if exists (select 1 from core.settings s where s.key = 'demo.data.present' and s.district_id is not null) then
    v_blocked := v_blocked || E'\n  core.settings demo.data.present';
  end if;
  if exists (select 1 from proj.programme_districts pd where pd.settings ? 'demo_source_record_id') then
    v_blocked := v_blocked || E'\n  proj.programme_districts (demo tag)';
  end if;
  if v_blocked <> '' then
    raise exception using errcode = 'P0001', message = 'demo removal incomplete, rolled back: demo rows are left in' || v_blocked;
  end if;

  raise notice 'demo: removed%', case when v_report = '' then ' (nothing to remove)' else v_report end;
end
$demo$;
