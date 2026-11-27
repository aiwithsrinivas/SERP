-- GENERATED FILE: do not edit by hand. Regenerate with `pnpm --filter @serp/drda-data gen` (tools/drda-data).
-- Removes DRDA data batch drda-vzm-2026-11-26 (DRDA-Velugu Vizianagaram, submission of 2026-11-26): every row with
-- source_system = 'drda_submission' and a source_record_id starting with 'drda-vzm-2026-11-26:', in one transaction, nothing else
-- (the success-story drafts loaded by apply.mjs included). For a resubmission: run this, then the new batch's load.sql.
-- Refuses while rows outside the batch still reference batch rows. Refuses while users have changed batch rows (verified,
-- edited or soft-deleted them) unless the session sets drda.remove_user_changed = 'on' first (apply.mjs --remove --force).
-- Hard delete of the batch rows (an approved purge, DATABASE_DESIGN §2); the audit log keeps every deleted row.
set standard_conforming_strings = on;
begin;
create temp table _drda_rm (seq serial primary key, step text not null, n integer not null) on commit drop;
create temp table _b_inst on commit drop as select id from inst.institutions x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:';

do $$
declare
  v_changed text;
  v_refs    text := '';
  v_n       bigint;
begin
  select string_agg(tbl || ' ' || n, ', ') into v_changed
    from (select 'content.products' as tbl, count(*) as n from content.products x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' and not (x.created_by is null and x.updated_by is null)
       union all select 'content.page_translations' as tbl, count(*) as n from content.page_translations x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' and not (x.created_by is null and x.updated_by is null)
       union all select 'content.pages' as tbl, count(*) as n from content.pages x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' and not (x.created_by is null and x.updated_by is null)
       union all select 'content.posts' as tbl, count(*) as n from content.posts x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' and not (x.created_by is null and x.updated_by is null)
       union all select 'chc.equipment' as tbl, count(*) as n from chc.equipment x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' and not (x.created_by is null and x.updated_by is null)
       union all select 'chc.centres' as tbl, count(*) as n from chc.centres x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' and not (x.created_by is null and x.updated_by is null)
       union all select 'ifc.cluster_areas' as tbl, count(*) as n from ifc.cluster_areas x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' and not (x.created_by is null and x.updated_by is null)
       union all select 'ifc.clusters' as tbl, count(*) as n from ifc.clusters x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' and not (x.created_by is null and x.updated_by is null)
       union all select 'inst.institution_links' as tbl, count(*) as n from inst.institution_links x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' and not (x.created_by is null and x.updated_by is null)
       union all select 'inst.registrations' as tbl, count(*) as n from inst.registrations x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' and not (x.created_by is null and x.updated_by is null)
       union all select 'inst.fpo_details' as tbl, count(*) as n from inst.fpo_details x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' and not (x.created_by is null and x.updated_by is null)
       union all select 'inst.institutions' as tbl, count(*) as n from inst.institutions x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' and not (x.created_by is null and x.updated_by is null)
       union all select 'mkt.commodities' as tbl, count(*) as n from mkt.commodities x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' and not (x.created_by is null and x.updated_by is null)
       union all select 'proj.targets' as tbl, count(*) as n from proj.targets x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' and not (x.created_by is null and x.updated_by is null)
       union all select 'proj.aggregate_reports' as tbl, count(*) as n from proj.aggregate_reports x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' and not (x.created_by is null and x.updated_by is null)) q where n > 0;
  if v_changed is not null and coalesce(current_setting('drda.remove_user_changed', true), '') <> 'on' then
    raise exception 'drda remove: rows of batch drda-vzm-2026-11-26 were changed by users since the load (%). Review them; to remove anyway set drda.remove_user_changed = ''on'' in the session first', v_changed;
  end if;
  select count(*) from inst.institution_links l where not (l.source_system = 'drda_submission' and left(l.source_record_id, 20) = 'drda-vzm-2026-11-26:') and l.deleted_at is null and (l.parent_id in (select id from _b_inst) or l.child_id in (select id from _b_inst)) into v_n;
  if v_n > 0 then v_refs := v_refs || 'inst.institution_links (links of other records to this batch''s institutions)' || ' ' || v_n || '; '; end if;
  select (select count(*) from inst.registrations r where not (r.source_system = 'drda_submission' and left(r.source_record_id, 20) = 'drda-vzm-2026-11-26:') and r.deleted_at is null and r.institution_id in (select id from _b_inst))
            + (select count(*) from inst.fpo_details r where not (r.source_system = 'drda_submission' and left(r.source_record_id, 20) = 'drda-vzm-2026-11-26:') and r.deleted_at is null and r.institution_id in (select id from _b_inst))
            + (select count(*) from inst.shg_details r where r.deleted_at is null and r.institution_id in (select id from _b_inst)) into v_n;
  if v_n > 0 then v_refs := v_refs || 'inst.registrations / fpo_details / shg_details added by users' || ' ' || v_n || '; '; end if;
  select count(*) from chc.centres c where not (c.source_system = 'drda_submission' and left(c.source_record_id, 20) = 'drda-vzm-2026-11-26:') and c.managed_by_institution_id in (select id from _b_inst) into v_n;
  if v_n > 0 then v_refs := v_refs || 'chc.centres managed by this batch''s FPOs' || ' ' || v_n || '; '; end if;
  select count(*) from ifc.clusters c where not (c.source_system = 'drda_submission' and left(c.source_record_id, 20) = 'drda-vzm-2026-11-26:') and c.linked_fpo_institution_id in (select id from _b_inst) into v_n;
  if v_n > 0 then v_refs := v_refs || 'ifc.clusters linked to this batch''s FPOs' || ' ' || v_n || '; '; end if;
  select (select count(*) from mkt.lot_producers p where p.institution_id in (select id from _b_inst))
            + (select count(*) from mkt.lot_matches m where m.institution_id in (select id from _b_inst)) into v_n;
  if v_n > 0 then v_refs := v_refs || 'mkt producers and matches' || ' ' || v_n || '; '; end if;
  select (select count(*) from mkt.lots l where l.commodity_id in (select id from mkt.commodities c where c.source_system = 'drda_submission' and left(c.source_record_id, 20) = 'drda-vzm-2026-11-26:'))
            + (select count(*) from mkt.enquiries e where e.commodity_id in (select id from mkt.commodities c where c.source_system = 'drda_submission' and left(c.source_record_id, 20) = 'drda-vzm-2026-11-26:')) into v_n;
  if v_n > 0 then v_refs := v_refs || 'mkt lots and enquiries of this batch''s commodities' || ' ' || v_n || '; '; end if;
  select count(*) from proj.links l where l.institution_id in (select id from _b_inst)
            or l.ifc_cluster_id in (select id from ifc.clusters c where c.source_system = 'drda_submission' and left(c.source_record_id, 20) = 'drda-vzm-2026-11-26:') or l.chc_centre_id in (select id from chc.centres c where c.source_system = 'drda_submission' and left(c.source_record_id, 20) = 'drda-vzm-2026-11-26:') into v_n;
  if v_n > 0 then v_refs := v_refs || 'proj.links to this batch''s institutions, clusters or centres' || ' ' || v_n || '; '; end if;
  select (select count(*) from chc.equipment e where not (e.source_system = 'drda_submission' and left(e.source_record_id, 20) = 'drda-vzm-2026-11-26:') and e.centre_id in (select id from chc.centres c where c.source_system = 'drda_submission' and left(c.source_record_id, 20) = 'drda-vzm-2026-11-26:'))
            + (select count(*) from chc.rate_cards e where e.centre_id in (select id from chc.centres c where c.source_system = 'drda_submission' and left(c.source_record_id, 20) = 'drda-vzm-2026-11-26:'))
            + (select count(*) from chc.bookings e where e.centre_id in (select id from chc.centres c where c.source_system = 'drda_submission' and left(c.source_record_id, 20) = 'drda-vzm-2026-11-26:'))
            + (select count(*) from chc.maintenance e where e.centre_id in (select id from chc.centres c where c.source_system = 'drda_submission' and left(c.source_record_id, 20) = 'drda-vzm-2026-11-26:')) into v_n;
  if v_n > 0 then v_refs := v_refs || 'CHC registers added by users' || ' ' || v_n || '; '; end if;
  select (select count(*) from ifc.cluster_areas a where not (a.source_system = 'drda_submission' and left(a.source_record_id, 20) = 'drda-vzm-2026-11-26:') and a.cluster_id in (select id from ifc.clusters c where c.source_system = 'drda_submission' and left(c.source_record_id, 20) = 'drda-vzm-2026-11-26:'))
            + (select count(*) from ifc.plan_lines a where a.cluster_id in (select id from ifc.clusters c where c.source_system = 'drda_submission' and left(c.source_record_id, 20) = 'drda-vzm-2026-11-26:'))
            + (select count(*) from ifc.lscs a where a.cluster_id in (select id from ifc.clusters c where c.source_system = 'drda_submission' and left(c.source_record_id, 20) = 'drda-vzm-2026-11-26:')) into v_n;
  if v_n > 0 then v_refs := v_refs || 'IFC registers added by users' || ' ' || v_n || '; '; end if;
  select count(*) from mkt.lots l where l.product_id in (select id from content.products p where p.source_system = 'drda_submission' and left(p.source_record_id, 20) = 'drda-vzm-2026-11-26:') into v_n;
  if v_n > 0 then v_refs := v_refs || 'mkt lots of this batch''s products' || ' ' || v_n || '; '; end if;
  select count(*) from content.page_translations t where not (t.source_system = 'drda_submission' and left(t.source_record_id, 20) = 'drda-vzm-2026-11-26:') and t.page_id in (select id from content.pages p where p.source_system = 'drda_submission' and left(p.source_record_id, 20) = 'drda-vzm-2026-11-26:') into v_n;
  if v_n > 0 then v_refs := v_refs || 'page translations added by users' || ' ' || v_n || '; '; end if;
  if v_refs <> '' then
    raise exception 'drda remove: rows outside batch drda-vzm-2026-11-26 still reference it: %', v_refs;
  end if;
end $$;


with d as (delete from content.products x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' returning 1)
insert into _drda_rm (step, n) select 'content.products: deleted', count(*) from d;
with d as (delete from content.page_translations x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' returning 1)
insert into _drda_rm (step, n) select 'content.page_translations: deleted', count(*) from d;
with d as (delete from content.pages x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' returning 1)
insert into _drda_rm (step, n) select 'content.pages: deleted', count(*) from d;
with d as (delete from content.posts x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' returning 1)
insert into _drda_rm (step, n) select 'content.posts: deleted', count(*) from d;
with d as (delete from chc.equipment x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' returning 1)
insert into _drda_rm (step, n) select 'chc.equipment: deleted', count(*) from d;
with d as (delete from chc.centres x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' returning 1)
insert into _drda_rm (step, n) select 'chc.centres: deleted', count(*) from d;
with d as (delete from ifc.cluster_areas x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' returning 1)
insert into _drda_rm (step, n) select 'ifc.cluster_areas: deleted', count(*) from d;
with d as (delete from ifc.clusters x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' returning 1)
insert into _drda_rm (step, n) select 'ifc.clusters: deleted', count(*) from d;
with d as (delete from inst.institution_links x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' returning 1)
insert into _drda_rm (step, n) select 'inst.institution_links: deleted', count(*) from d;
with d as (delete from inst.registrations x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' returning 1)
insert into _drda_rm (step, n) select 'inst.registrations: deleted', count(*) from d;
with d as (delete from inst.fpo_details x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' returning 1)
insert into _drda_rm (step, n) select 'inst.fpo_details: deleted', count(*) from d;
with d as (delete from inst.institutions x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' returning 1)
insert into _drda_rm (step, n) select 'inst.institutions: deleted', count(*) from d;
with d as (delete from mkt.commodities x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' returning 1)
insert into _drda_rm (step, n) select 'mkt.commodities: deleted', count(*) from d;
with d as (delete from proj.targets x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' returning 1)
insert into _drda_rm (step, n) select 'proj.targets: deleted', count(*) from d;
with d as (
  delete from proj.programme_districts pd
   where pd.note_en = 'Enabled by the DRDA data load drda-vzm-2026-11-26 (DRDA-Velugu Vizianagaram, submission of 2026-11-26).' and pd.created_by is null and pd.updated_by is null
     and not exists (select 1 from proj.targets t where t.district_id = pd.district_id and t.programme_id = pd.programme_id and t.deleted_at is null)
  returning 1)
insert into _drda_rm (step, n) select 'proj.programme_districts: deleted (enabled by this batch, unchanged, no other targets)', count(*) from d;
with d as (delete from proj.aggregate_reports x where x.source_system = 'drda_submission' and left(x.source_record_id, 20) = 'drda-vzm-2026-11-26:' returning 1)
insert into _drda_rm (step, n) select 'proj.aggregate_reports: deleted', count(*) from d;

select step, n from _drda_rm order by seq;
commit;
