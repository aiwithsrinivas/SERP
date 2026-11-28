-- GENERATED FILE: do not edit by hand. Regenerate with `pnpm demo:gen` (tools/demo-data).
-- DEMO DATA PACK — load. SAMPLE DATA FOR DEMONSTRATION ONLY: not official data (CLAUDE.md principle 7). Every row has
-- source_system = 'demo', source_record_id = 'demo:<lgd>:<key>' and a name that says "Demo" / "(sample)". No person
-- names, phone numbers, Aadhaar or bank account numbers. Remove everything with supabase/demo/remove.sql.
-- Districts: the LGD codes of supabase/seed/data/districts.json public_site, looked up in core.districts at run time;
-- geography is read from geo.geo_units (no district or mandal name in this file). Dates are relative to the day of loading.
-- Run as the database owner in ONE transaction (node tools/demo-data/apply.mjs --load does). Idempotent: a second run
-- writes nothing. Triggers stay on: with no session user the guards treat these writes as system writes.
-- No buyer lot is published unless serp.demo_with_public = 'on' (apply.mjs --load --with-public): then one sample lot
-- per district, titled "Sample lot (demo)", appears on the public "For buyers" page, and (full scope only) two
-- "Demo product — … (sample)" products appear on the public products page.
-- Scope per district: tools/demo-data/scope.json. Limited = only VOs/SHGs, projects, women entrepreneurs, market, the demo
-- batches and the Wave 3 working records (tasks, field visits and reports, sync log; real data is loaded there); full =
-- every module, products included. No district gets demo dashboard figures.
-- Demo TASKS and PROJECTS name no person (owner decision 28-Nov-2026): no project assignment (a reload removes the earlier
-- pack's), task owners = permission groups, no watcher, escalations without a
-- target, record_status inactive so the daily job ignores them. serp.demo_assign_staff = on (local stack
-- SERP_LOCAL_DEMO_ASSIGN=1 and the tests only; apply.mjs has no such option) gives them person owners instead.
-- Field reporters, visitors and phones are users who already hold a role in the district, found by permission; nobody is
-- created, and the loader never acts as a person (reviews are system steps). Without them field reports and sync rows
-- are skipped (a notice says so).
-- Rows written per district (upper bound; parts that need configuration are skipped when it is missing):
--   LGD 521 (limited scope): institutions 60, registrations 6, institution_links 48, shg_details 40, projects 98, market 19, exchange 13, tasks 36, field 42, sync 11
--   LGD 743 (full scope): institutions 71, registrations 15, institution_links 70, shg_details 40, fpo_details 2, chc 54, ifc 66, projects 106, market 19, exchange 13, schemes 20, tasks 36, field 42, sync 11, products 8
set standard_conforming_strings = on;

-- ===========================================================================================
-- State: demo commodities (only while the register has no real active entry)
-- ===========================================================================================
do $demo$
begin
  if not exists (select 1 from mkt.commodities c where c.deleted_at is null and c.record_status = 'active' and c.source_system <> 'demo') then
    insert into mkt.commodities (id, code, kind, name_en, name_te, source_note, sort_order, source_system, source_record_id)
    select '448f8558-ae6c-3e93-8e46-d458a8ab546d'::uuid, 'demo_millets', 'produce', 'Demo commodity — millets (sample)', 'డెమో సరుకు — చిరుధాన్యాలు (నమూనా)', 'Sample data for demonstration (not from any official list)', 9001, 'demo', 'demo:state:commodity:millets'
     where not exists (select 1 from mkt.commodities x where x.id = '448f8558-ae6c-3e93-8e46-d458a8ab546d'::uuid) and not exists (select 1 from mkt.commodities y where y.code = 'demo_millets' and y.deleted_at is null);
    insert into mkt.commodities (id, code, kind, name_en, name_te, source_note, sort_order, source_system, source_record_id)
    select '740f4c2b-5dcd-33b2-9a4c-d3bb09db972f'::uuid, 'demo_turmeric', 'produce', 'Demo commodity — turmeric (sample)', 'డెమో సరుకు — పసుపు (నమూనా)', 'Sample data for demonstration (not from any official list)', 9002, 'demo', 'demo:state:commodity:turmeric'
     where not exists (select 1 from mkt.commodities x where x.id = '740f4c2b-5dcd-33b2-9a4c-d3bb09db972f'::uuid) and not exists (select 1 from mkt.commodities y where y.code = 'demo_turmeric' and y.deleted_at is null);
    insert into mkt.commodities (id, code, kind, name_en, name_te, source_note, sort_order, source_system, source_record_id)
    select '7510afc2-fe70-3dbe-965a-1b954ca69885'::uuid, 'demo_honey', 'product', 'Demo commodity — forest honey (sample)', 'డెమో సరుకు — అడవి తేనె (నమూనా)', 'Sample data for demonstration (not from any official list)', 9003, 'demo', 'demo:state:commodity:honey'
     where not exists (select 1 from mkt.commodities x where x.id = '7510afc2-fe70-3dbe-965a-1b954ca69885'::uuid) and not exists (select 1 from mkt.commodities y where y.code = 'demo_honey' and y.deleted_at is null);
  end if;
end
$demo$;

-- ===========================================================================================
-- District with LGD code 521
-- ===========================================================================================
do $demo$
declare
  v_d        uuid;
  v_dcode    text;
  v_root     uuid;
  v_today    date := (now() at time zone 'Asia/Kolkata')::date;
  v_qstart   date := date_trunc('quarter', (now() at time zone 'Asia/Kolkata'))::date;
  v_fy       text;
  v_m        uuid[];
  v_v        uuid[] := '{}'::uuid[];
  v_tmp      uuid[];
  v_prog     uuid[];
  v_credit   uuid[];
  v_c        uuid[];
  v_ck       text[];
  v_type_fac uuid;
  v_type_ent uuid;
  v_owner    uuid;
  v_reviewer uuid;
  v_public   boolean := coalesce(current_setting('serp.demo_with_public', true), '') = 'on';
  v_p_lead        uuid;
  v_p_field       uuid;
  v_p_field_unit  uuid;
  v_p_head        uuid;
  v_p_crp         uuid;
  v_p_crp_unit    uuid;
  v_p_author      uuid;
  v_p_author_unit uuid;
  v_fv_note       uuid;
  v_fv_note_def   jsonb;
  v_fv_ifc        uuid;
  v_fv_ifc_def    jsonb;
  v_ms_task       uuid;
  v_cats          text[];
  v_stale         integer;
  v_pm            date := (date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '1 month')::date;
  v_pm_end        date := (date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '1 day')::date;
  v_cm            date := date_trunc('month', now() at time zone 'Asia/Kolkata')::date;
  -- Owner decision 28-Nov-2026 (#411): demo tasks name no person unless serp.demo_assign_staff = on (local stack and tests only).
  v_assign        boolean := coalesce(current_setting('serp.demo_assign_staff', true), '') = 'on';
  v_rec_as        integer;
  v_rec_tasks     integer;
begin
  select d.id, d.code into v_d, v_dcode from core.districts d where d.lgd_code = '521' and d.deleted_at is null;
  if v_d is null then
    raise notice 'demo: no district with LGD code % in core.districts; skipped', '521';
    return;
  end if;
  v_fy := proj.financial_year_of(v_today);
  select g.id into v_root from geo.geo_units g
   where g.district_id = v_d and g.level = 'district' and g.valid_to is null and g.deleted_at is null limit 1;
  -- The first 4 current mandals by LGD code (the same order the local demo users use for the APM's mandal).
  select array_agg(x.id order by x.lgd_code, x.code) into v_m
    from (select g.id, g.lgd_code, g.code from geo.geo_units g
           where g.district_id = v_d and g.level = 'mandal' and g.valid_to is null and g.deleted_at is null
           order by g.lgd_code, g.code limit 4) x;
  if v_root is null or coalesce(array_length(v_m, 1), 0) < 4 then
    raise notice 'demo: district % has no district unit or fewer than 4 mandals; skipped', v_dcode;
    return;
  end if;
  -- 6 villages per chosen mandal (repeated when a mandal has fewer; the mandal itself when it has none).
  for i in 1 .. 4 loop
    select coalesce(array_agg(x.id order by x.lgd_code, x.code), '{}'::uuid[]) into v_tmp
      from (select g.id, g.lgd_code, g.code from geo.geo_units g, geo.geo_units m
             where m.id = v_m[i] and g.district_id = v_d and g.level = 'village' and g.valid_to is null and g.deleted_at is null
               and g.path operator(extensions.<@) m.path
             order by g.lgd_code, g.code limit 6) x;
    if coalesce(array_length(v_tmp, 1), 0) = 0 then v_tmp := array[v_m[i]]; end if;
    for j in 1 .. 6 loop
      v_v := v_v || v_tmp[1 + ((j - 1) % array_length(v_tmp, 1))];
    end loop;
  end loop;
  -- Programmes with a measure (configuration): two per strategic-target category and the first two credit fund lines.
  select array_agg(x.id order by x.category_code, x.sort_order, x.code) into v_prog
    from (select p.id, p.category_code, p.sort_order, p.code,
                 row_number() over (partition by p.category_code order by p.sort_order, p.code) as rn
            from proj.programmes p
           where p.deleted_at is null and p.record_status = 'active' and p.measure_indicator_code is not null
             and p.category_code like 'strategic\_target.%') x
   where x.rn <= 2;
  select array_agg(x.id order by x.sort_order, x.code) into v_credit
    from (select p.id, p.sort_order, p.code from proj.programmes p
           where p.deleted_at is null and p.record_status = 'active' and p.measure_indicator_code is not null
             and p.category_code = 'credit.fund_source'
           order by p.sort_order, p.code limit 2) x;
  v_prog := coalesce(v_prog, '{}'::uuid[]);
  v_credit := coalesce(v_credit, '{}'::uuid[]);
  -- Commodities: the demo ones when the register had no real entry, else the first active ones.
  select array_agg(x.id order by x.ord), array_agg(x.kind order by x.ord) into v_c, v_ck
    from (select c.id, c.kind, row_number() over (order by (c.source_system = 'demo') desc, c.sort_order, c.code) as ord
            from mkt.commodities c where c.deleted_at is null and c.record_status = 'active'
           order by (c.source_system = 'demo') desc, c.sort_order, c.code limit 3) x;
  if coalesce(array_length(v_c, 1), 0) between 1 and 2 then
    v_c := array[v_c[1], v_c[coalesce(array_length(v_c, 1), 1)], v_c[1]];
    v_ck := array[v_ck[1], v_ck[coalesce(array_length(v_ck, 1), 1)], v_ck[1]];
  end if;
  v_c := coalesce(v_c, '{}'::uuid[]);
  v_ck := coalesce(v_ck, '{}'::text[]);
  -- The two seeded project types (state templates, latest published version).
  select t.id into v_type_fac from proj.project_types t
   where t.code = 'generic.facility_project' and t.status = 'published' and t.deleted_at is null and (t.district_id is null or t.district_id = v_d)
   order by t.version desc limit 1;
  select t.id into v_type_ent from proj.project_types t
   where t.code = 'ent.women_entrepreneurs' and t.status = 'published' and t.deleted_at is null and (t.district_id is null or t.district_id = v_d)
   order by t.version desc limit 1;
  -- People for assignments: someone who already holds a current role in the district with the permission (never created here).
  select a.user_id into v_owner
    from iam.user_assignments a
    join iam.role_permissions rp on rp.role_id = a.role_id and rp.deleted_at is null and rp.permission_code = 'proj.project.update'
   where a.district_id = v_d and a.deleted_at is null and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)
   order by a.created_at, a.user_id limit 1;
  select a.user_id into v_reviewer
    from iam.user_assignments a
    join iam.role_permissions rp on rp.role_id = a.role_id and rp.deleted_at is null and rp.permission_code = 'proj.event.review'
   where a.district_id = v_d and a.deleted_at is null and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)
     and a.user_id is distinct from v_owner
   order by a.created_at, a.user_id limit 1;
  -- Wave 3 people (OPEN_DECISIONS #411): by permission among current assignments, first by assignment date; never created.
  -- Lead: district-wide escalation receiver; field: a scoped one (their place); head: the top of the ladder.
  select a.user_id into v_p_lead
    from iam.user_assignments a
    join iam.role_permissions rp on rp.role_id = a.role_id and rp.deleted_at is null and rp.permission_code = 'work.escalation.receive'
    join iam.profiles pf on pf.id = a.user_id and pf.status <> 'suspended' and pf.deleted_at is null
   where a.district_id = v_d and a.deleted_at is null and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)
     and a.scope_geo_unit_id is null
     and work.holds(a.user_id, 'work.task.mine', v_d, null)
   order by a.created_at, a.user_id
   limit 1;
  select a.user_id, a.scope_geo_unit_id into v_p_field, v_p_field_unit
    from iam.user_assignments a
    join iam.role_permissions rp on rp.role_id = a.role_id and rp.deleted_at is null and rp.permission_code = 'work.escalation.receive'
    join iam.profiles pf on pf.id = a.user_id and pf.status <> 'suspended' and pf.deleted_at is null
   where a.district_id = v_d and a.deleted_at is null and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)
     and a.scope_geo_unit_id is not null
     and work.holds(a.user_id, 'work.task.mine', v_d, null)
   order by a.created_at, a.user_id
   limit 1;
  if v_p_field_unit is null or not exists (select 1 from geo.geo_units g where g.id = v_p_field_unit and g.district_id = v_d and g.valid_to is null and g.deleted_at is null) then
    v_p_field_unit := v_m[1];
  end if;
  select a.user_id into v_p_head
    from iam.user_assignments a
    join iam.role_permissions rp on rp.role_id = a.role_id and rp.deleted_at is null and rp.permission_code = 'work.escalation.top'
    join iam.profiles pf on pf.id = a.user_id and pf.status <> 'suspended' and pf.deleted_at is null
   where a.district_id = v_d and a.deleted_at is null and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)
     and work.holds(a.user_id, 'work.task.mine', v_d, null)
   order by a.created_at, a.user_id
   limit 1;
  -- Field staff: a report sender who cannot read others' reports (a CRP-like person) and, for the sample reports, a sender
  -- who can read reports too (so the recorded reporter can open them: the loader, not a person, is the submissions' creator).
  select a.user_id, a.scope_geo_unit_id into v_p_crp, v_p_crp_unit
    from iam.user_assignments a
    join iam.role_permissions rp on rp.role_id = a.role_id and rp.deleted_at is null and rp.permission_code = 'field.report.create'
    join iam.profiles pf on pf.id = a.user_id and pf.status <> 'suspended' and pf.deleted_at is null
   where a.district_id = v_d and a.deleted_at is null and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)
     and work.holds(a.user_id, 'work.task.mine', v_d, null)
   order by exists (select 1 from iam.role_permissions q where q.role_id = a.role_id and q.deleted_at is null and q.permission_code = 'field.report.read') asc, a.created_at, a.user_id
   limit 1;
  if v_p_crp_unit is null or not exists (select 1 from geo.geo_units g where g.id = v_p_crp_unit and g.district_id = v_d and g.valid_to is null and g.deleted_at is null) then
    v_p_crp_unit := v_m[1];
  end if;
  select a.user_id, a.scope_geo_unit_id into v_p_author, v_p_author_unit
    from iam.user_assignments a
    join iam.role_permissions rp on rp.role_id = a.role_id and rp.deleted_at is null and rp.permission_code = 'field.report.create'
    join iam.profiles pf on pf.id = a.user_id and pf.status <> 'suspended' and pf.deleted_at is null
   where a.district_id = v_d and a.deleted_at is null and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)
     and work.holds(a.user_id, 'work.task.mine', v_d, null)
   order by exists (select 1 from iam.role_permissions q where q.role_id = a.role_id and q.deleted_at is null and q.permission_code = 'field.report.read') desc, a.created_at, a.user_id
   limit 1;
  if v_p_author_unit is null or not exists (select 1 from geo.geo_units g where g.id = v_p_author_unit and g.district_id = v_d and g.valid_to is null and g.deleted_at is null) then
    v_p_author_unit := v_m[1];
  end if;
  -- The two sample forms (latest published versions); answers are checked against them before anything is written.
  select v.id, v.definition into v_fv_note, v_fv_note_def from config.form_versions v
   where v.form_key = 'field.visit_note_sample' and v.status = 'published' and v.deleted_at is null order by v.version desc limit 1;
  select v.id, v.definition into v_fv_ifc, v_fv_ifc_def from config.form_versions v
   where v.form_key = 'field.ifc_summary_sample' and v.status = 'published' and v.deleted_at is null order by v.version desc limit 1;
  v_stale := field.sync_stale_hours(v_d);
  v_cats := content.product_category_keys(v_d);

  -- Institution Registry (limited scope): VOs and their SHGs only (member COUNTS); no ZS, MS, FPO or FPG, so no demo row links to a real one.
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '64ebbf31-3025-3c26-9de7-2f624d15c26d'::uuid, v_d, 'vo', v_v[1], 'DEMO-521-VO-01', 'Demo VO 01 (sample)', 'డెమో గ్రామ సమాఖ్య 01 (నమూనా)', (v_today - 3880), 'active', 'demo', 'demo:521:inst:vo:01'
   where not exists (select 1 from inst.institutions x where x.id = '64ebbf31-3025-3c26-9de7-2f624d15c26d'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select 'afb1bbb0-3250-34bc-96b5-7cd09505d1c1'::uuid, v_d, '64ebbf31-3025-3c26-9de7-2f624d15c26d'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-521-VO-01', (v_today - 3700), 'compliant', 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:01:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = 'afb1bbb0-3250-34bc-96b5-7cd09505d1c1'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '1800e687-8582-33cf-a581-1fd72d679423'::uuid, v_d, 'shg', v_v[1], 'DEMO-521-SHG-001', 'Demo SHG 001 (sample)', 'డెమో స్వయం సహాయక సంఘం 001 (నమూనా)', (v_today - 965), 'active', 'demo', 'demo:521:inst:shg:001'
   where not exists (select 1 from inst.institutions x where x.id = '1800e687-8582-33cf-a581-1fd72d679423'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '26dace07-e2b3-3d7c-b167-e5b31c085a49'::uuid, v_d, '64ebbf31-3025-3c26-9de7-2f624d15c26d'::uuid, '1800e687-8582-33cf-a581-1fd72d679423'::uuid, 'member_of', (v_today - 965), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:001:link'
   where not exists (select 1 from inst.institution_links x where x.id = '26dace07-e2b3-3d7c-b167-e5b31c085a49'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '859696bc-abe6-3993-9b26-fb47c77a7adb'::uuid, v_d, '1800e687-8582-33cf-a581-1fd72d679423'::uuid, 11, (v_today - 21), 'C', 'monthly', true, 'demo', 'demo:521:inst:shg:001:details'
   where not exists (select 1 from inst.shg_details x where x.id = '859696bc-abe6-3993-9b26-fb47c77a7adb'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'a15cd27f-a7e4-3b57-aba5-70da12b449d1'::uuid, v_d, 'shg', v_v[1], 'DEMO-521-SHG-002', 'Demo SHG 002 (sample)', 'డెమో స్వయం సహాయక సంఘం 002 (నమూనా)', (v_today - 2180), 'active', 'demo', 'demo:521:inst:shg:002'
   where not exists (select 1 from inst.institutions x where x.id = 'a15cd27f-a7e4-3b57-aba5-70da12b449d1'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'd7f5b00d-78ea-3c7c-8013-3a2b1e022788'::uuid, v_d, '64ebbf31-3025-3c26-9de7-2f624d15c26d'::uuid, 'a15cd27f-a7e4-3b57-aba5-70da12b449d1'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:002:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'd7f5b00d-78ea-3c7c-8013-3a2b1e022788'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '2ac89850-b90e-3516-884c-50cf61161f08'::uuid, v_d, 'a15cd27f-a7e4-3b57-aba5-70da12b449d1'::uuid, 12, (v_today - 28), 'A', 'weekly', false, 'demo', 'demo:521:inst:shg:002:details'
   where not exists (select 1 from inst.shg_details x where x.id = '2ac89850-b90e-3516-884c-50cf61161f08'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'd6a9f0c1-4938-3554-b99c-184b105037b4'::uuid, v_d, 'shg', v_v[1], 'DEMO-521-SHG-003', 'Demo SHG 003 (sample)', 'డెమో స్వయం సహాయక సంఘం 003 (నమూనా)', (v_today - 2627), 'active', 'demo', 'demo:521:inst:shg:003'
   where not exists (select 1 from inst.institutions x where x.id = 'd6a9f0c1-4938-3554-b99c-184b105037b4'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '818283b1-937d-3cbf-95f3-a1333813887a'::uuid, v_d, '64ebbf31-3025-3c26-9de7-2f624d15c26d'::uuid, 'd6a9f0c1-4938-3554-b99c-184b105037b4'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:003:link'
   where not exists (select 1 from inst.institution_links x where x.id = '818283b1-937d-3cbf-95f3-a1333813887a'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'a73aa734-8ee7-3a7a-b1e7-c7695a6a48ff'::uuid, v_d, 'd6a9f0c1-4938-3554-b99c-184b105037b4'::uuid, 10, (v_today - 16), 'B', 'monthly', true, 'demo', 'demo:521:inst:shg:003:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'a73aa734-8ee7-3a7a-b1e7-c7695a6a48ff'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'a861aafc-0d91-3dc6-8fd1-7c6ec50552a8'::uuid, v_d, 'shg', v_v[1], 'DEMO-521-SHG-004', 'Demo SHG 004 (sample)', null, (v_today - 1187), 'active', 'demo', 'demo:521:inst:shg:004'
   where not exists (select 1 from inst.institutions x where x.id = 'a861aafc-0d91-3dc6-8fd1-7c6ec50552a8'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'b7e51264-607a-3b84-8fa1-fcf885d47f1d'::uuid, v_d, '64ebbf31-3025-3c26-9de7-2f624d15c26d'::uuid, 'a861aafc-0d91-3dc6-8fd1-7c6ec50552a8'::uuid, 'member_of', (v_today - 1187), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:004:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'b7e51264-607a-3b84-8fa1-fcf885d47f1d'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'b6a808de-e156-3039-b1c7-c52f4d80e39f'::uuid, v_d, 'a861aafc-0d91-3dc6-8fd1-7c6ec50552a8'::uuid, 11, (v_today - 27), 'A', 'monthly', true, 'demo', 'demo:521:inst:shg:004:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'b6a808de-e156-3039-b1c7-c52f4d80e39f'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '874d0335-871c-3a05-9a66-3b32a78e660c'::uuid, v_d, 'vo', v_v[3], 'DEMO-521-VO-02', 'Demo VO 02 (sample)', 'డెమో గ్రామ సమాఖ్య 02 (నమూనా)', (v_today - 3860), 'active', 'demo', 'demo:521:inst:vo:02'
   where not exists (select 1 from inst.institutions x where x.id = '874d0335-871c-3a05-9a66-3b32a78e660c'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '45c7ce61-5f58-321f-8584-1d1243249d88'::uuid, v_d, 'shg', v_v[3], 'DEMO-521-SHG-005', 'Demo SHG 005 (sample)', 'డెమో స్వయం సహాయక సంఘం 005 (నమూనా)', null, 'active', 'demo', 'demo:521:inst:shg:005'
   where not exists (select 1 from inst.institutions x where x.id = '45c7ce61-5f58-321f-8584-1d1243249d88'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '274351ce-c779-3690-b88a-56af7b060837'::uuid, v_d, '874d0335-871c-3a05-9a66-3b32a78e660c'::uuid, '45c7ce61-5f58-321f-8584-1d1243249d88'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:005:link'
   where not exists (select 1 from inst.institution_links x where x.id = '274351ce-c779-3690-b88a-56af7b060837'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'ab8c4caf-d18d-3e33-a533-acc2a112a982'::uuid, v_d, '45c7ce61-5f58-321f-8584-1d1243249d88'::uuid, 11, (v_today - 23), 'C', 'monthly', false, 'demo', 'demo:521:inst:shg:005:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'ab8c4caf-d18d-3e33-a533-acc2a112a982'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '16a760a6-e796-307c-ac94-6b876dcefab1'::uuid, v_d, 'shg', v_v[3], 'DEMO-521-SHG-006', 'Demo SHG 006 (sample)', 'డెమో స్వయం సహాయక సంఘం 006 (నమూనా)', (v_today - 988), 'active', 'demo', 'demo:521:inst:shg:006'
   where not exists (select 1 from inst.institutions x where x.id = '16a760a6-e796-307c-ac94-6b876dcefab1'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '88d14e57-c58f-3a19-b1a4-1130495ba13a'::uuid, v_d, '874d0335-871c-3a05-9a66-3b32a78e660c'::uuid, '16a760a6-e796-307c-ac94-6b876dcefab1'::uuid, 'member_of', (v_today - 988), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:006:link'
   where not exists (select 1 from inst.institution_links x where x.id = '88d14e57-c58f-3a19-b1a4-1130495ba13a'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '547d4458-d437-3c03-8a2b-1713e9c71c7e'::uuid, v_d, 'shg', v_v[3], null, 'Demo SHG 007 (sample)', 'డెమో స్వయం సహాయక సంఘం 007 (నమూనా)', (v_today - 1521), 'dormant', 'demo', 'demo:521:inst:shg:007'
   where not exists (select 1 from inst.institutions x where x.id = '547d4458-d437-3c03-8a2b-1713e9c71c7e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '6cfc85e5-ff08-3815-af6a-b8f4b9e6030c'::uuid, v_d, '874d0335-871c-3a05-9a66-3b32a78e660c'::uuid, '547d4458-d437-3c03-8a2b-1713e9c71c7e'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:007:link'
   where not exists (select 1 from inst.institution_links x where x.id = '6cfc85e5-ff08-3815-af6a-b8f4b9e6030c'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '4caf79e0-ec78-3126-a061-7a334724145a'::uuid, v_d, '547d4458-d437-3c03-8a2b-1713e9c71c7e'::uuid, 13, (v_today - 50), 'A', 'fortnightly', true, 'demo', 'demo:521:inst:shg:007:details'
   where not exists (select 1 from inst.shg_details x where x.id = '4caf79e0-ec78-3126-a061-7a334724145a'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'd2d5eff3-a6a3-3195-a4fb-8359e7492f89'::uuid, v_d, 'shg', v_v[3], 'DEMO-521-SHG-008', 'Demo SHG 008 (sample)', null, (v_today - 1426), 'active', 'demo', 'demo:521:inst:shg:008'
   where not exists (select 1 from inst.institutions x where x.id = 'd2d5eff3-a6a3-3195-a4fb-8359e7492f89'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '160188a8-5511-3768-8aa4-22f4c59f00b4'::uuid, v_d, '874d0335-871c-3a05-9a66-3b32a78e660c'::uuid, 'd2d5eff3-a6a3-3195-a4fb-8359e7492f89'::uuid, 'member_of', (v_today - 1426), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:008:link'
   where not exists (select 1 from inst.institution_links x where x.id = '160188a8-5511-3768-8aa4-22f4c59f00b4'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'c8a8cf6b-b359-3d08-ae79-ff16ab6fae16'::uuid, v_d, 'd2d5eff3-a6a3-3195-a4fb-8359e7492f89'::uuid, 11, (v_today - 31), 'C', 'fortnightly', true, 'demo', 'demo:521:inst:shg:008:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'c8a8cf6b-b359-3d08-ae79-ff16ab6fae16'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'bf63e15d-8257-3893-99c3-452bc23ef8b3'::uuid, v_d, 'vo', v_v[5], 'DEMO-521-VO-03', 'Demo VO 03 (sample)', 'డెమో గ్రామ సమాఖ్య 03 (నమూనా)', (v_today - 3840), 'active', 'demo', 'demo:521:inst:vo:03'
   where not exists (select 1 from inst.institutions x where x.id = 'bf63e15d-8257-3893-99c3-452bc23ef8b3'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '202d6c1e-7fe5-3550-8ee3-e02dacb68d75'::uuid, v_d, 'bf63e15d-8257-3893-99c3-452bc23ef8b3'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-521-VO-03', (v_today - 3700), 'overdue', 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:03:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = '202d6c1e-7fe5-3550-8ee3-e02dacb68d75'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '340d09e3-9897-3fa3-97a1-4966f68635ba'::uuid, v_d, 'shg', v_v[5], 'DEMO-521-SHG-009', 'Demo SHG 009 (sample)', 'డెమో స్వయం సహాయక సంఘం 009 (నమూనా)', (v_today - 1726), 'active', 'demo', 'demo:521:inst:shg:009'
   where not exists (select 1 from inst.institutions x where x.id = '340d09e3-9897-3fa3-97a1-4966f68635ba'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '8d0342e6-4a7b-3326-97d7-d584952e6b26'::uuid, v_d, 'bf63e15d-8257-3893-99c3-452bc23ef8b3'::uuid, '340d09e3-9897-3fa3-97a1-4966f68635ba'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:009:link'
   where not exists (select 1 from inst.institution_links x where x.id = '8d0342e6-4a7b-3326-97d7-d584952e6b26'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '05786848-e843-3fac-a31e-7f857246c77c'::uuid, v_d, '340d09e3-9897-3fa3-97a1-4966f68635ba'::uuid, 12, (v_today - 42), 'C', 'weekly', true, 'demo', 'demo:521:inst:shg:009:details'
   where not exists (select 1 from inst.shg_details x where x.id = '05786848-e843-3fac-a31e-7f857246c77c'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '05359f4f-7914-3873-99ac-88e57b050501'::uuid, v_d, 'shg', v_v[5], 'DEMO-521-SHG-010', 'Demo SHG 010 (sample)', 'డెమో స్వయం సహాయక సంఘం 010 (నమూనా)', null, 'active', 'demo', 'demo:521:inst:shg:010'
   where not exists (select 1 from inst.institutions x where x.id = '05359f4f-7914-3873-99ac-88e57b050501'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'c48f97f4-90d8-3f6d-8acb-cf3a103d9306'::uuid, v_d, 'bf63e15d-8257-3893-99c3-452bc23ef8b3'::uuid, '05359f4f-7914-3873-99ac-88e57b050501'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:010:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'c48f97f4-90d8-3f6d-8acb-cf3a103d9306'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '108be428-c06e-30b1-8dc2-b5c52f487546'::uuid, v_d, '05359f4f-7914-3873-99ac-88e57b050501'::uuid, 10, (v_today - 54), 'C', 'fortnightly', true, 'demo', 'demo:521:inst:shg:010:details'
   where not exists (select 1 from inst.shg_details x where x.id = '108be428-c06e-30b1-8dc2-b5c52f487546'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '26420ce2-a0af-3b2a-b3c9-735de36dec67'::uuid, v_d, 'shg', v_v[5], 'DEMO-521-SHG-011', 'Demo SHG 011 (sample)', 'డెమో స్వయం సహాయక సంఘం 011 (నమూనా)', (v_today - 1394), 'active', 'demo', 'demo:521:inst:shg:011'
   where not exists (select 1 from inst.institutions x where x.id = '26420ce2-a0af-3b2a-b3c9-735de36dec67'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '044980d5-5d5c-36a3-bd4f-b7d54d69db5e'::uuid, v_d, 'bf63e15d-8257-3893-99c3-452bc23ef8b3'::uuid, '26420ce2-a0af-3b2a-b3c9-735de36dec67'::uuid, 'member_of', (v_today - 1394), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:011:link'
   where not exists (select 1 from inst.institution_links x where x.id = '044980d5-5d5c-36a3-bd4f-b7d54d69db5e'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '4daddc92-e537-3284-a84f-c482a7f2dec9'::uuid, v_d, '26420ce2-a0af-3b2a-b3c9-735de36dec67'::uuid, 13, (v_today - 21), 'B', 'fortnightly', true, 'demo', 'demo:521:inst:shg:011:details'
   where not exists (select 1 from inst.shg_details x where x.id = '4daddc92-e537-3284-a84f-c482a7f2dec9'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '8162e31f-124b-3574-8a71-399c9bf22071'::uuid, v_d, 'shg', v_v[5], 'DEMO-521-SHG-012', 'Demo SHG 012 (sample)', null, (v_today - 2721), 'active', 'demo', 'demo:521:inst:shg:012'
   where not exists (select 1 from inst.institutions x where x.id = '8162e31f-124b-3574-8a71-399c9bf22071'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'cfe0ed6f-77dc-3727-ba24-a58f3732107d'::uuid, v_d, 'bf63e15d-8257-3893-99c3-452bc23ef8b3'::uuid, '8162e31f-124b-3574-8a71-399c9bf22071'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:012:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'cfe0ed6f-77dc-3727-ba24-a58f3732107d'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '48b363d2-7935-3829-83cc-c973e153aaf9'::uuid, v_d, 'vo', v_v[7], 'DEMO-521-VO-04', 'Demo VO 04 (sample)', 'డెమో గ్రామ సమాఖ్య 04 (నమూనా)', (v_today - 3820), 'active', 'demo', 'demo:521:inst:vo:04'
   where not exists (select 1 from inst.institutions x where x.id = '48b363d2-7935-3829-83cc-c973e153aaf9'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'c8d095eb-a452-3abf-9dca-efa8530c9e53'::uuid, v_d, 'shg', v_v[7], 'DEMO-521-SHG-013', 'Demo SHG 013 (sample)', 'డెమో స్వయం సహాయక సంఘం 013 (నమూనా)', (v_today - 2769), 'active', 'demo', 'demo:521:inst:shg:013'
   where not exists (select 1 from inst.institutions x where x.id = 'c8d095eb-a452-3abf-9dca-efa8530c9e53'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'fe34e580-39b7-3994-87de-19bf8fec866a'::uuid, v_d, '48b363d2-7935-3829-83cc-c973e153aaf9'::uuid, 'c8d095eb-a452-3abf-9dca-efa8530c9e53'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:013:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'fe34e580-39b7-3994-87de-19bf8fec866a'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '49795572-050b-3796-b938-74809d0ecf32'::uuid, v_d, 'c8d095eb-a452-3abf-9dca-efa8530c9e53'::uuid, 10, (v_today - 42), 'A', 'fortnightly', false, 'demo', 'demo:521:inst:shg:013:details'
   where not exists (select 1 from inst.shg_details x where x.id = '49795572-050b-3796-b938-74809d0ecf32'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '7e5a042f-a563-35bc-baf9-c831c9ce9063'::uuid, v_d, 'shg', v_v[7], null, 'Demo SHG 014 (sample)', 'డెమో స్వయం సహాయక సంఘం 014 (నమూనా)', (v_today - 1396), 'active', 'demo', 'demo:521:inst:shg:014'
   where not exists (select 1 from inst.institutions x where x.id = '7e5a042f-a563-35bc-baf9-c831c9ce9063'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'fcff32e9-a363-3a85-9d07-8ae0bf046268'::uuid, v_d, '48b363d2-7935-3829-83cc-c973e153aaf9'::uuid, '7e5a042f-a563-35bc-baf9-c831c9ce9063'::uuid, 'member_of', (v_today - 1396), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:014:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'fcff32e9-a363-3a85-9d07-8ae0bf046268'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '43a02e79-2ba2-3ee4-8943-713526d68f0e'::uuid, v_d, '7e5a042f-a563-35bc-baf9-c831c9ce9063'::uuid, 14, (v_today - 25), 'A', 'monthly', false, 'demo', 'demo:521:inst:shg:014:details'
   where not exists (select 1 from inst.shg_details x where x.id = '43a02e79-2ba2-3ee4-8943-713526d68f0e'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'b4a8be7d-9260-329d-a5a4-d6d909345a44'::uuid, v_d, 'shg', v_v[7], 'DEMO-521-SHG-015', 'Demo SHG 015 (sample)', 'డెమో స్వయం సహాయక సంఘం 015 (నమూనా)', null, 'active', 'demo', 'demo:521:inst:shg:015'
   where not exists (select 1 from inst.institutions x where x.id = 'b4a8be7d-9260-329d-a5a4-d6d909345a44'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '86d8a6df-b9bc-3fc3-9135-dedab9e114a6'::uuid, v_d, '48b363d2-7935-3829-83cc-c973e153aaf9'::uuid, 'b4a8be7d-9260-329d-a5a4-d6d909345a44'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:015:link'
   where not exists (select 1 from inst.institution_links x where x.id = '86d8a6df-b9bc-3fc3-9135-dedab9e114a6'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'c206513c-7856-3ebd-9610-0febf00456cf'::uuid, v_d, 'b4a8be7d-9260-329d-a5a4-d6d909345a44'::uuid, 14, (v_today - 16), 'B', 'weekly', true, 'demo', 'demo:521:inst:shg:015:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'c206513c-7856-3ebd-9610-0febf00456cf'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '486a846d-a0b0-3877-ae9f-22cd9cb82ba8'::uuid, v_d, 'shg', v_v[7], 'DEMO-521-SHG-016', 'Demo SHG 016 (sample)', null, (v_today - 2545), 'active', 'demo', 'demo:521:inst:shg:016'
   where not exists (select 1 from inst.institutions x where x.id = '486a846d-a0b0-3877-ae9f-22cd9cb82ba8'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ae6be418-47b6-3864-9a16-3e0d6f0576c2'::uuid, v_d, '48b363d2-7935-3829-83cc-c973e153aaf9'::uuid, '486a846d-a0b0-3877-ae9f-22cd9cb82ba8'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:016:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ae6be418-47b6-3864-9a16-3e0d6f0576c2'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '0d61fbb6-62db-3df6-aee3-f0504b2c3aeb'::uuid, v_d, '486a846d-a0b0-3877-ae9f-22cd9cb82ba8'::uuid, 15, (v_today - 35), 'C', 'monthly', true, 'demo', 'demo:521:inst:shg:016:details'
   where not exists (select 1 from inst.shg_details x where x.id = '0d61fbb6-62db-3df6-aee3-f0504b2c3aeb'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'b1f16129-6dc5-3af0-8d50-4ce9191146be'::uuid, v_d, 'vo', v_v[9], 'DEMO-521-VO-05', 'Demo VO 05 (sample)', 'డెమో గ్రామ సమాఖ్య 05 (నమూనా)', (v_today - 3800), 'active', 'demo', 'demo:521:inst:vo:05'
   where not exists (select 1 from inst.institutions x where x.id = 'b1f16129-6dc5-3af0-8d50-4ce9191146be'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '7b0fd594-99e5-3455-8551-59793738f04f'::uuid, v_d, 'b1f16129-6dc5-3af0-8d50-4ce9191146be'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-521-VO-05', (v_today - 3700), 'compliant', 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:05:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = '7b0fd594-99e5-3455-8551-59793738f04f'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '5f35eafa-0095-3698-8f1b-c3d2c4ee2ace'::uuid, v_d, 'shg', v_v[9], 'DEMO-521-SHG-017', 'Demo SHG 017 (sample)', 'డెమో స్వయం సహాయక సంఘం 017 (నమూనా)', (v_today - 2837), 'active', 'demo', 'demo:521:inst:shg:017'
   where not exists (select 1 from inst.institutions x where x.id = '5f35eafa-0095-3698-8f1b-c3d2c4ee2ace'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'fc59698d-6871-3d55-8a3b-2d2380e15500'::uuid, v_d, 'b1f16129-6dc5-3af0-8d50-4ce9191146be'::uuid, '5f35eafa-0095-3698-8f1b-c3d2c4ee2ace'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:017:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'fc59698d-6871-3d55-8a3b-2d2380e15500'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'd1cd7eda-c77b-3fe2-b95e-9d2b9409b9a8'::uuid, v_d, '5f35eafa-0095-3698-8f1b-c3d2c4ee2ace'::uuid, 15, (v_today - 17), 'B', 'monthly', true, 'demo', 'demo:521:inst:shg:017:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'd1cd7eda-c77b-3fe2-b95e-9d2b9409b9a8'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '1bf110f3-86b1-3e14-9ca1-a87b8cd1e510'::uuid, v_d, 'shg', v_v[9], 'DEMO-521-SHG-018', 'Demo SHG 018 (sample)', 'డెమో స్వయం సహాయక సంఘం 018 (నమూనా)', (v_today - 2546), 'active', 'demo', 'demo:521:inst:shg:018'
   where not exists (select 1 from inst.institutions x where x.id = '1bf110f3-86b1-3e14-9ca1-a87b8cd1e510'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'd7fb6d02-2282-3569-b8b2-118450b27e54'::uuid, v_d, 'b1f16129-6dc5-3af0-8d50-4ce9191146be'::uuid, '1bf110f3-86b1-3e14-9ca1-a87b8cd1e510'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:018:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'd7fb6d02-2282-3569-b8b2-118450b27e54'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '921254fe-5069-3506-8e00-d1afe92cc48c'::uuid, v_d, 'shg', v_v[9], 'DEMO-521-SHG-019', 'Demo SHG 019 (sample)', 'డెమో స్వయం సహాయక సంఘం 019 (నమూనా)', (v_today - 2246), 'active', 'demo', 'demo:521:inst:shg:019'
   where not exists (select 1 from inst.institutions x where x.id = '921254fe-5069-3506-8e00-d1afe92cc48c'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '399f4832-c83e-3b77-9768-55ad3dbac960'::uuid, v_d, 'b1f16129-6dc5-3af0-8d50-4ce9191146be'::uuid, '921254fe-5069-3506-8e00-d1afe92cc48c'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:019:link'
   where not exists (select 1 from inst.institution_links x where x.id = '399f4832-c83e-3b77-9768-55ad3dbac960'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '1459db1b-14d3-3ed5-a279-3d191a9e70e9'::uuid, v_d, '921254fe-5069-3506-8e00-d1afe92cc48c'::uuid, 10, (v_today - 33), 'C', 'fortnightly', true, 'demo', 'demo:521:inst:shg:019:details'
   where not exists (select 1 from inst.shg_details x where x.id = '1459db1b-14d3-3ed5-a279-3d191a9e70e9'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '973bc19f-9569-3b1b-a959-2c54f5d4d3ed'::uuid, v_d, 'shg', v_v[9], 'DEMO-521-SHG-020', 'Demo SHG 020 (sample)', null, null, 'active', 'demo', 'demo:521:inst:shg:020'
   where not exists (select 1 from inst.institutions x where x.id = '973bc19f-9569-3b1b-a959-2c54f5d4d3ed'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '7a76fbe2-fb53-31cf-8a04-ec5de947b82e'::uuid, v_d, 'b1f16129-6dc5-3af0-8d50-4ce9191146be'::uuid, '973bc19f-9569-3b1b-a959-2c54f5d4d3ed'::uuid, 'member_of', (v_today - 666), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:020:link'
   where not exists (select 1 from inst.institution_links x where x.id = '7a76fbe2-fb53-31cf-8a04-ec5de947b82e'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '8af56214-609d-328a-96f3-251329765416'::uuid, v_d, '973bc19f-9569-3b1b-a959-2c54f5d4d3ed'::uuid, 11, (v_today - 25), 'B', 'fortnightly', true, 'demo', 'demo:521:inst:shg:020:details'
   where not exists (select 1 from inst.shg_details x where x.id = '8af56214-609d-328a-96f3-251329765416'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'f68b4ec4-acdd-3bb4-b463-b5be64e02771'::uuid, v_d, 'vo', v_v[11], 'DEMO-521-VO-06', 'Demo VO 06 (sample)', 'డెమో గ్రామ సమాఖ్య 06 (నమూనా)', (v_today - 3780), 'active', 'demo', 'demo:521:inst:vo:06'
   where not exists (select 1 from inst.institutions x where x.id = 'f68b4ec4-acdd-3bb4-b463-b5be64e02771'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '33eb1419-eb4c-321e-9222-f3e86fe77744'::uuid, v_d, 'shg', v_v[11], null, 'Demo SHG 021 (sample)', 'డెమో స్వయం సహాయక సంఘం 021 (నమూనా)', (v_today - 666), 'active', 'demo', 'demo:521:inst:shg:021'
   where not exists (select 1 from inst.institutions x where x.id = '33eb1419-eb4c-321e-9222-f3e86fe77744'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '0913bd16-69b2-3e00-8b70-fab0e49eda1c'::uuid, v_d, 'f68b4ec4-acdd-3bb4-b463-b5be64e02771'::uuid, '33eb1419-eb4c-321e-9222-f3e86fe77744'::uuid, 'member_of', (v_today - 666), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:021:link'
   where not exists (select 1 from inst.institution_links x where x.id = '0913bd16-69b2-3e00-8b70-fab0e49eda1c'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '326c6fa3-f59c-3787-b935-eebbad95fdf7'::uuid, v_d, '33eb1419-eb4c-321e-9222-f3e86fe77744'::uuid, 10, (v_today - 22), 'B', 'fortnightly', true, 'demo', 'demo:521:inst:shg:021:details'
   where not exists (select 1 from inst.shg_details x where x.id = '326c6fa3-f59c-3787-b935-eebbad95fdf7'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '30fd714e-09d1-3944-8c99-9c52642f47b1'::uuid, v_d, 'shg', v_v[11], 'DEMO-521-SHG-022', 'Demo SHG 022 (sample)', 'డెమో స్వయం సహాయక సంఘం 022 (నమూనా)', (v_today - 742), 'active', 'demo', 'demo:521:inst:shg:022'
   where not exists (select 1 from inst.institutions x where x.id = '30fd714e-09d1-3944-8c99-9c52642f47b1'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'fd453354-714a-325b-9889-84deb1e7c7b9'::uuid, v_d, 'f68b4ec4-acdd-3bb4-b463-b5be64e02771'::uuid, '30fd714e-09d1-3944-8c99-9c52642f47b1'::uuid, 'member_of', (v_today - 742), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:022:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'fd453354-714a-325b-9889-84deb1e7c7b9'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'f41bb3f2-1bd2-325f-bfc8-58954af87229'::uuid, v_d, '30fd714e-09d1-3944-8c99-9c52642f47b1'::uuid, 10, (v_today - 15), 'A', 'weekly', true, 'demo', 'demo:521:inst:shg:022:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'f41bb3f2-1bd2-325f-bfc8-58954af87229'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '35e0b0c2-a9a3-3693-96c2-010179472663'::uuid, v_d, 'shg', v_v[11], 'DEMO-521-SHG-023', 'Demo SHG 023 (sample)', 'డెమో స్వయం సహాయక సంఘం 023 (నమూనా)', (v_today - 2104), 'dormant', 'demo', 'demo:521:inst:shg:023'
   where not exists (select 1 from inst.institutions x where x.id = '35e0b0c2-a9a3-3693-96c2-010179472663'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'efc29afa-7fcd-341f-97ce-b590dd75f470'::uuid, v_d, 'f68b4ec4-acdd-3bb4-b463-b5be64e02771'::uuid, '35e0b0c2-a9a3-3693-96c2-010179472663'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:023:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'efc29afa-7fcd-341f-97ce-b590dd75f470'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '471ea8a6-76ec-36da-b2b6-9a99a5cde7ad'::uuid, v_d, '35e0b0c2-a9a3-3693-96c2-010179472663'::uuid, 12, (v_today - 20), 'A', 'fortnightly', true, 'demo', 'demo:521:inst:shg:023:details'
   where not exists (select 1 from inst.shg_details x where x.id = '471ea8a6-76ec-36da-b2b6-9a99a5cde7ad'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '88abebeb-48f9-38fc-adb0-c5345d223470'::uuid, v_d, 'shg', v_v[11], 'DEMO-521-SHG-024', 'Demo SHG 024 (sample)', null, (v_today - 969), 'active', 'demo', 'demo:521:inst:shg:024'
   where not exists (select 1 from inst.institutions x where x.id = '88abebeb-48f9-38fc-adb0-c5345d223470'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'a194f378-9839-3282-a831-929011dd5d67'::uuid, v_d, 'f68b4ec4-acdd-3bb4-b463-b5be64e02771'::uuid, '88abebeb-48f9-38fc-adb0-c5345d223470'::uuid, 'member_of', (v_today - 969), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:024:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'a194f378-9839-3282-a831-929011dd5d67'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '170255c7-8196-318f-adb5-6e77c924c26f'::uuid, v_d, 'vo', v_v[13], 'DEMO-521-VO-07', 'Demo VO 07 (sample)', 'డెమో గ్రామ సమాఖ్య 07 (నమూనా)', (v_today - 3760), 'active', 'demo', 'demo:521:inst:vo:07'
   where not exists (select 1 from inst.institutions x where x.id = '170255c7-8196-318f-adb5-6e77c924c26f'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '533822bf-8e64-3030-8c58-074e453445ac'::uuid, v_d, '170255c7-8196-318f-adb5-6e77c924c26f'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-521-VO-07', (v_today - 3700), 'compliant', 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:07:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = '533822bf-8e64-3030-8c58-074e453445ac'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '53ca226e-9038-3063-952b-9601aac6f8d7'::uuid, v_d, 'shg', v_v[13], 'DEMO-521-SHG-025', 'Demo SHG 025 (sample)', 'డెమో స్వయం సహాయక సంఘం 025 (నమూనా)', null, 'active', 'demo', 'demo:521:inst:shg:025'
   where not exists (select 1 from inst.institutions x where x.id = '53ca226e-9038-3063-952b-9601aac6f8d7'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '4fb27502-bfd1-31b6-b367-142fbbc4b6dd'::uuid, v_d, '170255c7-8196-318f-adb5-6e77c924c26f'::uuid, '53ca226e-9038-3063-952b-9601aac6f8d7'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:025:link'
   where not exists (select 1 from inst.institution_links x where x.id = '4fb27502-bfd1-31b6-b367-142fbbc4b6dd'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '81e8e9a8-d436-3d5f-ba00-2020e0081559'::uuid, v_d, '53ca226e-9038-3063-952b-9601aac6f8d7'::uuid, 14, (v_today - 35), 'C', 'weekly', true, 'demo', 'demo:521:inst:shg:025:details'
   where not exists (select 1 from inst.shg_details x where x.id = '81e8e9a8-d436-3d5f-ba00-2020e0081559'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'b7c6fcca-cdc1-3a62-830b-0f95ee6c9f44'::uuid, v_d, 'shg', v_v[13], 'DEMO-521-SHG-026', 'Demo SHG 026 (sample)', 'డెమో స్వయం సహాయక సంఘం 026 (నమూనా)', (v_today - 1661), 'active', 'demo', 'demo:521:inst:shg:026'
   where not exists (select 1 from inst.institutions x where x.id = 'b7c6fcca-cdc1-3a62-830b-0f95ee6c9f44'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ac40d6c4-1008-3b15-a104-33541d1a8e5d'::uuid, v_d, '170255c7-8196-318f-adb5-6e77c924c26f'::uuid, 'b7c6fcca-cdc1-3a62-830b-0f95ee6c9f44'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:026:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ac40d6c4-1008-3b15-a104-33541d1a8e5d'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '2ba64b7b-0cad-3efa-9305-5485945ea468'::uuid, v_d, 'b7c6fcca-cdc1-3a62-830b-0f95ee6c9f44'::uuid, 14, (v_today - 47), 'A', 'monthly', true, 'demo', 'demo:521:inst:shg:026:details'
   where not exists (select 1 from inst.shg_details x where x.id = '2ba64b7b-0cad-3efa-9305-5485945ea468'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'cde3e5db-c40b-3f69-b7e0-bf300c3b0388'::uuid, v_d, 'shg', v_v[13], 'DEMO-521-SHG-027', 'Demo SHG 027 (sample)', 'డెమో స్వయం సహాయక సంఘం 027 (నమూనా)', (v_today - 1323), 'active', 'demo', 'demo:521:inst:shg:027'
   where not exists (select 1 from inst.institutions x where x.id = 'cde3e5db-c40b-3f69-b7e0-bf300c3b0388'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '0aba4f15-43c9-32a8-8934-197ebe17a061'::uuid, v_d, '170255c7-8196-318f-adb5-6e77c924c26f'::uuid, 'cde3e5db-c40b-3f69-b7e0-bf300c3b0388'::uuid, 'member_of', (v_today - 1323), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:027:link'
   where not exists (select 1 from inst.institution_links x where x.id = '0aba4f15-43c9-32a8-8934-197ebe17a061'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '93c7e2ac-7d20-3fcb-88b0-e8dbf55accf2'::uuid, v_d, 'cde3e5db-c40b-3f69-b7e0-bf300c3b0388'::uuid, 15, (v_today - 57), 'B', 'weekly', false, 'demo', 'demo:521:inst:shg:027:details'
   where not exists (select 1 from inst.shg_details x where x.id = '93c7e2ac-7d20-3fcb-88b0-e8dbf55accf2'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '6a836ef0-defd-3384-9b6d-41604bc2261e'::uuid, v_d, 'shg', v_v[13], null, 'Demo SHG 028 (sample)', null, (v_today - 1019), 'active', 'demo', 'demo:521:inst:shg:028'
   where not exists (select 1 from inst.institutions x where x.id = '6a836ef0-defd-3384-9b6d-41604bc2261e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '5fee6fab-1e95-395f-8034-84b43070ac7c'::uuid, v_d, '170255c7-8196-318f-adb5-6e77c924c26f'::uuid, '6a836ef0-defd-3384-9b6d-41604bc2261e'::uuid, 'member_of', (v_today - 1019), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:028:link'
   where not exists (select 1 from inst.institution_links x where x.id = '5fee6fab-1e95-395f-8034-84b43070ac7c'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '8e632c94-83b7-33cd-9ecc-3a20b2e11abd'::uuid, v_d, '6a836ef0-defd-3384-9b6d-41604bc2261e'::uuid, 15, (v_today - 51), 'A', 'weekly', false, 'demo', 'demo:521:inst:shg:028:details'
   where not exists (select 1 from inst.shg_details x where x.id = '8e632c94-83b7-33cd-9ecc-3a20b2e11abd'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '7e8572e0-131d-32e3-b83e-2ef3c59dee23'::uuid, v_d, 'vo', v_v[15], 'DEMO-521-VO-08', 'Demo VO 08 (sample)', 'డెమో గ్రామ సమాఖ్య 08 (నమూనా)', (v_today - 3740), 'active', 'demo', 'demo:521:inst:vo:08'
   where not exists (select 1 from inst.institutions x where x.id = '7e8572e0-131d-32e3-b83e-2ef3c59dee23'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '480eb556-5f5c-3078-a0a4-85400d7ecae0'::uuid, v_d, 'shg', v_v[15], 'DEMO-521-SHG-029', 'Demo SHG 029 (sample)', 'డెమో స్వయం సహాయక సంఘం 029 (నమూనా)', (v_today - 1429), 'active', 'demo', 'demo:521:inst:shg:029'
   where not exists (select 1 from inst.institutions x where x.id = '480eb556-5f5c-3078-a0a4-85400d7ecae0'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '3c14b03a-2416-37b7-8357-4228a04fcb44'::uuid, v_d, '7e8572e0-131d-32e3-b83e-2ef3c59dee23'::uuid, '480eb556-5f5c-3078-a0a4-85400d7ecae0'::uuid, 'member_of', (v_today - 1429), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:029:link'
   where not exists (select 1 from inst.institution_links x where x.id = '3c14b03a-2416-37b7-8357-4228a04fcb44'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '731a988c-0a5c-3411-b1e0-1d60071eb1d0'::uuid, v_d, '480eb556-5f5c-3078-a0a4-85400d7ecae0'::uuid, 11, (v_today - 59), 'A', 'weekly', false, 'demo', 'demo:521:inst:shg:029:details'
   where not exists (select 1 from inst.shg_details x where x.id = '731a988c-0a5c-3411-b1e0-1d60071eb1d0'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'ced413ea-db6d-3bb8-894f-300e3c1c187b'::uuid, v_d, 'shg', v_v[15], 'DEMO-521-SHG-030', 'Demo SHG 030 (sample)', 'డెమో స్వయం సహాయక సంఘం 030 (నమూనా)', null, 'active', 'demo', 'demo:521:inst:shg:030'
   where not exists (select 1 from inst.institutions x where x.id = 'ced413ea-db6d-3bb8-894f-300e3c1c187b'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '3623cd6b-f835-327d-bb8b-f50b4ed3c3c8'::uuid, v_d, '7e8572e0-131d-32e3-b83e-2ef3c59dee23'::uuid, 'ced413ea-db6d-3bb8-894f-300e3c1c187b'::uuid, 'member_of', (v_today - 697), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:030:link'
   where not exists (select 1 from inst.institution_links x where x.id = '3623cd6b-f835-327d-bb8b-f50b4ed3c3c8'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '55adfa87-a732-3719-8ea1-4335a7869b10'::uuid, v_d, 'shg', v_v[15], 'DEMO-521-SHG-031', 'Demo SHG 031 (sample)', 'డెమో స్వయం సహాయక సంఘం 031 (నమూనా)', (v_today - 1447), 'active', 'demo', 'demo:521:inst:shg:031'
   where not exists (select 1 from inst.institutions x where x.id = '55adfa87-a732-3719-8ea1-4335a7869b10'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'af127724-4939-38a7-a54c-5250dcab5997'::uuid, v_d, '7e8572e0-131d-32e3-b83e-2ef3c59dee23'::uuid, '55adfa87-a732-3719-8ea1-4335a7869b10'::uuid, 'member_of', (v_today - 1447), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:031:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'af127724-4939-38a7-a54c-5250dcab5997'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '95cdb5fa-598d-3efb-a7ea-08c69d6b3a58'::uuid, v_d, '55adfa87-a732-3719-8ea1-4335a7869b10'::uuid, 10, (v_today - 19), 'B', 'monthly', true, 'demo', 'demo:521:inst:shg:031:details'
   where not exists (select 1 from inst.shg_details x where x.id = '95cdb5fa-598d-3efb-a7ea-08c69d6b3a58'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'ad3c5d05-011a-36e1-9df8-7bef9a191194'::uuid, v_d, 'shg', v_v[15], 'DEMO-521-SHG-032', 'Demo SHG 032 (sample)', null, (v_today - 3332), 'active', 'demo', 'demo:521:inst:shg:032'
   where not exists (select 1 from inst.institutions x where x.id = 'ad3c5d05-011a-36e1-9df8-7bef9a191194'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '53132cfb-d9ae-39d1-a868-b2e9978fc3dd'::uuid, v_d, '7e8572e0-131d-32e3-b83e-2ef3c59dee23'::uuid, 'ad3c5d05-011a-36e1-9df8-7bef9a191194'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:032:link'
   where not exists (select 1 from inst.institution_links x where x.id = '53132cfb-d9ae-39d1-a868-b2e9978fc3dd'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'f184df2e-ffe2-3b47-a46c-b6d4502ba511'::uuid, v_d, 'ad3c5d05-011a-36e1-9df8-7bef9a191194'::uuid, 12, (v_today - 57), 'A', 'monthly', true, 'demo', 'demo:521:inst:shg:032:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'f184df2e-ffe2-3b47-a46c-b6d4502ba511'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '46add588-3463-3eb7-9a76-cb7f448d513b'::uuid, v_d, 'vo', v_v[17], 'DEMO-521-VO-09', 'Demo VO 09 (sample)', 'డెమో గ్రామ సమాఖ్య 09 (నమూనా)', (v_today - 3720), 'active', 'demo', 'demo:521:inst:vo:09'
   where not exists (select 1 from inst.institutions x where x.id = '46add588-3463-3eb7-9a76-cb7f448d513b'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '3960c4e7-3f66-389d-af23-510b9eb861c8'::uuid, v_d, '46add588-3463-3eb7-9a76-cb7f448d513b'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-521-VO-09', (v_today - 3700), 'overdue', 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:09:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = '3960c4e7-3f66-389d-af23-510b9eb861c8'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '4df3f134-d295-3f86-bdfe-ae87063b313a'::uuid, v_d, 'shg', v_v[17], 'DEMO-521-SHG-033', 'Demo SHG 033 (sample)', 'డెమో స్వయం సహాయక సంఘం 033 (నమూనా)', (v_today - 2401), 'active', 'demo', 'demo:521:inst:shg:033'
   where not exists (select 1 from inst.institutions x where x.id = '4df3f134-d295-3f86-bdfe-ae87063b313a'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ee2f48f1-1477-3880-bd36-4a14120ec7a5'::uuid, v_d, '46add588-3463-3eb7-9a76-cb7f448d513b'::uuid, '4df3f134-d295-3f86-bdfe-ae87063b313a'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:033:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ee2f48f1-1477-3880-bd36-4a14120ec7a5'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'ad01ebb5-b64b-3f7e-9241-bd47716761e3'::uuid, v_d, '4df3f134-d295-3f86-bdfe-ae87063b313a'::uuid, 10, (v_today - 59), 'A', 'weekly', false, 'demo', 'demo:521:inst:shg:033:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'ad01ebb5-b64b-3f7e-9241-bd47716761e3'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '6ae61057-99f3-3c10-aac1-09c697f6c42e'::uuid, v_d, 'shg', v_v[17], 'DEMO-521-SHG-034', 'Demo SHG 034 (sample)', 'డెమో స్వయం సహాయక సంఘం 034 (నమూనా)', (v_today - 2584), 'active', 'demo', 'demo:521:inst:shg:034'
   where not exists (select 1 from inst.institutions x where x.id = '6ae61057-99f3-3c10-aac1-09c697f6c42e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'b31a0073-0c6c-3c3c-9585-b60067f1825e'::uuid, v_d, '46add588-3463-3eb7-9a76-cb7f448d513b'::uuid, '6ae61057-99f3-3c10-aac1-09c697f6c42e'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:034:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'b31a0073-0c6c-3c3c-9585-b60067f1825e'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '850ac202-ccbd-37b5-9fd3-075bb2c6df66'::uuid, v_d, '6ae61057-99f3-3c10-aac1-09c697f6c42e'::uuid, 12, (v_today - 45), 'A', 'fortnightly', true, 'demo', 'demo:521:inst:shg:034:details'
   where not exists (select 1 from inst.shg_details x where x.id = '850ac202-ccbd-37b5-9fd3-075bb2c6df66'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '9733dd7c-c912-3a6c-a143-16bb1f27eeba'::uuid, v_d, 'shg', v_v[17], null, 'Demo SHG 035 (sample)', 'డెమో స్వయం సహాయక సంఘం 035 (నమూనా)', null, 'active', 'demo', 'demo:521:inst:shg:035'
   where not exists (select 1 from inst.institutions x where x.id = '9733dd7c-c912-3a6c-a143-16bb1f27eeba'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '89678670-4cb2-35dc-845a-e5cb27f2084a'::uuid, v_d, '46add588-3463-3eb7-9a76-cb7f448d513b'::uuid, '9733dd7c-c912-3a6c-a143-16bb1f27eeba'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:035:link'
   where not exists (select 1 from inst.institution_links x where x.id = '89678670-4cb2-35dc-845a-e5cb27f2084a'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '1e67d67f-2986-343a-bf27-ccedae1225ee'::uuid, v_d, '9733dd7c-c912-3a6c-a143-16bb1f27eeba'::uuid, 13, (v_today - 21), 'B', 'monthly', true, 'demo', 'demo:521:inst:shg:035:details'
   where not exists (select 1 from inst.shg_details x where x.id = '1e67d67f-2986-343a-bf27-ccedae1225ee'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '6442b4f1-fcf4-376a-8b47-4dca1f89bbc6'::uuid, v_d, 'shg', v_v[17], 'DEMO-521-SHG-036', 'Demo SHG 036 (sample)', null, (v_today - 3015), 'active', 'demo', 'demo:521:inst:shg:036'
   where not exists (select 1 from inst.institutions x where x.id = '6442b4f1-fcf4-376a-8b47-4dca1f89bbc6'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '63174f93-6231-3c75-b52f-0ca646becd63'::uuid, v_d, '46add588-3463-3eb7-9a76-cb7f448d513b'::uuid, '6442b4f1-fcf4-376a-8b47-4dca1f89bbc6'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:036:link'
   where not exists (select 1 from inst.institution_links x where x.id = '63174f93-6231-3c75-b52f-0ca646becd63'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '2e931163-1aa4-39ab-88e6-3dc0e29d3684'::uuid, v_d, 'vo', v_v[19], 'DEMO-521-VO-10', 'Demo VO 10 (sample)', 'డెమో గ్రామ సమాఖ్య 10 (నమూనా)', (v_today - 3700), 'active', 'demo', 'demo:521:inst:vo:10'
   where not exists (select 1 from inst.institutions x where x.id = '2e931163-1aa4-39ab-88e6-3dc0e29d3684'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '1332c6fb-c833-359d-8ecc-ba3e49cee3fb'::uuid, v_d, 'shg', v_v[19], 'DEMO-521-SHG-037', 'Demo SHG 037 (sample)', 'డెమో స్వయం సహాయక సంఘం 037 (నమూనా)', (v_today - 453), 'active', 'demo', 'demo:521:inst:shg:037'
   where not exists (select 1 from inst.institutions x where x.id = '1332c6fb-c833-359d-8ecc-ba3e49cee3fb'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '303ab801-a2c5-35fa-a6ad-13a3a4d6ef3a'::uuid, v_d, '2e931163-1aa4-39ab-88e6-3dc0e29d3684'::uuid, '1332c6fb-c833-359d-8ecc-ba3e49cee3fb'::uuid, 'member_of', (v_today - 453), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:037:link'
   where not exists (select 1 from inst.institution_links x where x.id = '303ab801-a2c5-35fa-a6ad-13a3a4d6ef3a'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '22dba01a-a99d-38b9-8e2f-221828170a6b'::uuid, v_d, '1332c6fb-c833-359d-8ecc-ba3e49cee3fb'::uuid, 14, (v_today - 21), 'A', 'monthly', true, 'demo', 'demo:521:inst:shg:037:details'
   where not exists (select 1 from inst.shg_details x where x.id = '22dba01a-a99d-38b9-8e2f-221828170a6b'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'fc2408e9-78ca-3c7e-942f-dea5557df660'::uuid, v_d, 'shg', v_v[19], 'DEMO-521-SHG-038', 'Demo SHG 038 (sample)', 'డెమో స్వయం సహాయక సంఘం 038 (నమూనా)', (v_today - 1075), 'active', 'demo', 'demo:521:inst:shg:038'
   where not exists (select 1 from inst.institutions x where x.id = 'fc2408e9-78ca-3c7e-942f-dea5557df660'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '39579be0-0f56-3721-82bf-9da4dd9a4181'::uuid, v_d, '2e931163-1aa4-39ab-88e6-3dc0e29d3684'::uuid, 'fc2408e9-78ca-3c7e-942f-dea5557df660'::uuid, 'member_of', (v_today - 1075), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:038:link'
   where not exists (select 1 from inst.institution_links x where x.id = '39579be0-0f56-3721-82bf-9da4dd9a4181'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '86f674eb-8ed4-34de-9453-2d027da3433b'::uuid, v_d, 'fc2408e9-78ca-3c7e-942f-dea5557df660'::uuid, 11, (v_today - 46), 'C', 'fortnightly', true, 'demo', 'demo:521:inst:shg:038:details'
   where not exists (select 1 from inst.shg_details x where x.id = '86f674eb-8ed4-34de-9453-2d027da3433b'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '87d3126f-5cea-3d34-b401-93323bb0fe7d'::uuid, v_d, 'shg', v_v[19], 'DEMO-521-SHG-039', 'Demo SHG 039 (sample)', 'డెమో స్వయం సహాయక సంఘం 039 (నమూనా)', (v_today - 656), 'active', 'demo', 'demo:521:inst:shg:039'
   where not exists (select 1 from inst.institutions x where x.id = '87d3126f-5cea-3d34-b401-93323bb0fe7d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'bd88ac9f-75d3-3176-b1ee-1cedb5a4f4ee'::uuid, v_d, '2e931163-1aa4-39ab-88e6-3dc0e29d3684'::uuid, '87d3126f-5cea-3d34-b401-93323bb0fe7d'::uuid, 'member_of', (v_today - 656), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:039:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'bd88ac9f-75d3-3176-b1ee-1cedb5a4f4ee'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'de5adb6b-47ab-342c-8754-5fb30416c166'::uuid, v_d, '87d3126f-5cea-3d34-b401-93323bb0fe7d'::uuid, 11, (v_today - 55), 'C', 'monthly', false, 'demo', 'demo:521:inst:shg:039:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'de5adb6b-47ab-342c-8754-5fb30416c166'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '85877b6d-0cfd-3f57-bad8-90f5f3c7b37f'::uuid, v_d, 'shg', v_v[19], 'DEMO-521-SHG-040', 'Demo SHG 040 (sample)', null, null, 'active', 'demo', 'demo:521:inst:shg:040'
   where not exists (select 1 from inst.institutions x where x.id = '85877b6d-0cfd-3f57-bad8-90f5f3c7b37f'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ab451aef-e4ed-309b-a6f5-c6ac7405fe13'::uuid, v_d, '2e931163-1aa4-39ab-88e6-3dc0e29d3684'::uuid, '85877b6d-0cfd-3f57-bad8-90f5f3c7b37f'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:040:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ab451aef-e4ed-309b-a6f5-c6ac7405fe13'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'deeb657a-53bd-35a2-ac67-c311482f1be0'::uuid, v_d, '85877b6d-0cfd-3f57-bad8-90f5f3c7b37f'::uuid, 13, (v_today - 60), 'B', 'monthly', true, 'demo', 'demo:521:inst:shg:040:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'deeb657a-53bd-35a2-ac67-c311482f1be0'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '9e8299b7-ad60-3c3f-b595-cb1255a720de'::uuid, v_d, 'vo', v_v[21], 'DEMO-521-VO-11', 'Demo VO 11 (sample)', 'డెమో గ్రామ సమాఖ్య 11 (నమూనా)', (v_today - 3680), 'active', 'demo', 'demo:521:inst:vo:11'
   where not exists (select 1 from inst.institutions x where x.id = '9e8299b7-ad60-3c3f-b595-cb1255a720de'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '5a2cd77d-9d8e-3305-aa4e-073ce728f428'::uuid, v_d, '9e8299b7-ad60-3c3f-b595-cb1255a720de'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-521-VO-11', (v_today - 3700), 'compliant', 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:11:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = '5a2cd77d-9d8e-3305-aa4e-073ce728f428'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '5b571fdf-2373-3947-b5d4-15583de6a819'::uuid, v_d, 'shg', v_v[21], 'DEMO-521-SHG-041', 'Demo SHG 041 (sample)', 'డెమో స్వయం సహాయక సంఘం 041 (నమూనా)', (v_today - 843), 'active', 'demo', 'demo:521:inst:shg:041'
   where not exists (select 1 from inst.institutions x where x.id = '5b571fdf-2373-3947-b5d4-15583de6a819'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '3d5e6c8c-bbc3-3044-8012-51ee18b0ee95'::uuid, v_d, '9e8299b7-ad60-3c3f-b595-cb1255a720de'::uuid, '5b571fdf-2373-3947-b5d4-15583de6a819'::uuid, 'member_of', (v_today - 843), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:041:link'
   where not exists (select 1 from inst.institution_links x where x.id = '3d5e6c8c-bbc3-3044-8012-51ee18b0ee95'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '53f88382-c6ba-36be-ac68-bd5a7f2fe1b8'::uuid, v_d, '5b571fdf-2373-3947-b5d4-15583de6a819'::uuid, 12, (v_today - 56), 'C', 'weekly', true, 'demo', 'demo:521:inst:shg:041:details'
   where not exists (select 1 from inst.shg_details x where x.id = '53f88382-c6ba-36be-ac68-bd5a7f2fe1b8'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'f7b1836a-d0e7-3903-a51c-657de80aaa5e'::uuid, v_d, 'shg', v_v[21], null, 'Demo SHG 042 (sample)', 'డెమో స్వయం సహాయక సంఘం 042 (నమూనా)', (v_today - 649), 'active', 'demo', 'demo:521:inst:shg:042'
   where not exists (select 1 from inst.institutions x where x.id = 'f7b1836a-d0e7-3903-a51c-657de80aaa5e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '7bca14d0-c0b9-3fc2-8b57-b2df2f6dbf16'::uuid, v_d, '9e8299b7-ad60-3c3f-b595-cb1255a720de'::uuid, 'f7b1836a-d0e7-3903-a51c-657de80aaa5e'::uuid, 'member_of', (v_today - 649), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:042:link'
   where not exists (select 1 from inst.institution_links x where x.id = '7bca14d0-c0b9-3fc2-8b57-b2df2f6dbf16'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '1f9966d0-c0a1-39f1-8e4d-7af99b7a387b'::uuid, v_d, 'shg', v_v[21], 'DEMO-521-SHG-043', 'Demo SHG 043 (sample)', 'డెమో స్వయం సహాయక సంఘం 043 (నమూనా)', (v_today - 2881), 'active', 'demo', 'demo:521:inst:shg:043'
   where not exists (select 1 from inst.institutions x where x.id = '1f9966d0-c0a1-39f1-8e4d-7af99b7a387b'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '0a9b03ad-5715-39e7-8d66-a14a16d7c319'::uuid, v_d, '9e8299b7-ad60-3c3f-b595-cb1255a720de'::uuid, '1f9966d0-c0a1-39f1-8e4d-7af99b7a387b'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:043:link'
   where not exists (select 1 from inst.institution_links x where x.id = '0a9b03ad-5715-39e7-8d66-a14a16d7c319'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '181a3cbc-2916-39f7-9b2b-6f5bdce30f57'::uuid, v_d, '1f9966d0-c0a1-39f1-8e4d-7af99b7a387b'::uuid, 12, (v_today - 24), 'C', 'monthly', false, 'demo', 'demo:521:inst:shg:043:details'
   where not exists (select 1 from inst.shg_details x where x.id = '181a3cbc-2916-39f7-9b2b-6f5bdce30f57'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'fc50d9d6-ae01-331b-8d22-c9c6a83d765a'::uuid, v_d, 'shg', v_v[21], 'DEMO-521-SHG-044', 'Demo SHG 044 (sample)', null, (v_today - 2004), 'active', 'demo', 'demo:521:inst:shg:044'
   where not exists (select 1 from inst.institutions x where x.id = 'fc50d9d6-ae01-331b-8d22-c9c6a83d765a'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '182643c8-5d19-322b-ba51-bcab7149b62c'::uuid, v_d, '9e8299b7-ad60-3c3f-b595-cb1255a720de'::uuid, 'fc50d9d6-ae01-331b-8d22-c9c6a83d765a'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:044:link'
   where not exists (select 1 from inst.institution_links x where x.id = '182643c8-5d19-322b-ba51-bcab7149b62c'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'c112d8e2-cb4f-3112-b896-77ad3af952b7'::uuid, v_d, 'fc50d9d6-ae01-331b-8d22-c9c6a83d765a'::uuid, 15, (v_today - 36), 'B', 'weekly', true, 'demo', 'demo:521:inst:shg:044:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'c112d8e2-cb4f-3112-b896-77ad3af952b7'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '7ad332fa-6f1a-35b4-a957-4f4fadd560d7'::uuid, v_d, 'vo', v_v[23], 'DEMO-521-VO-12', 'Demo VO 12 (sample)', 'డెమో గ్రామ సమాఖ్య 12 (నమూనా)', (v_today - 3660), 'active', 'demo', 'demo:521:inst:vo:12'
   where not exists (select 1 from inst.institutions x where x.id = '7ad332fa-6f1a-35b4-a957-4f4fadd560d7'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '12b680c0-4d4b-3783-a484-8214b1ca4515'::uuid, v_d, 'shg', v_v[23], 'DEMO-521-SHG-045', 'Demo SHG 045 (sample)', 'డెమో స్వయం సహాయక సంఘం 045 (నమూనా)', null, 'active', 'demo', 'demo:521:inst:shg:045'
   where not exists (select 1 from inst.institutions x where x.id = '12b680c0-4d4b-3783-a484-8214b1ca4515'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ccb23e53-10c1-3b6a-af78-872bc1cb4cfb'::uuid, v_d, '7ad332fa-6f1a-35b4-a957-4f4fadd560d7'::uuid, '12b680c0-4d4b-3783-a484-8214b1ca4515'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:045:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ccb23e53-10c1-3b6a-af78-872bc1cb4cfb'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'e1e6ae55-7029-3619-9c78-fe5e076a52c5'::uuid, v_d, '12b680c0-4d4b-3783-a484-8214b1ca4515'::uuid, 15, (v_today - 54), 'B', 'fortnightly', true, 'demo', 'demo:521:inst:shg:045:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'e1e6ae55-7029-3619-9c78-fe5e076a52c5'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '50d7f1ac-3bf1-3178-afd5-aa3c93d96946'::uuid, v_d, 'shg', v_v[23], 'DEMO-521-SHG-046', 'Demo SHG 046 (sample)', 'డెమో స్వయం సహాయక సంఘం 046 (నమూనా)', (v_today - 2485), 'active', 'demo', 'demo:521:inst:shg:046'
   where not exists (select 1 from inst.institutions x where x.id = '50d7f1ac-3bf1-3178-afd5-aa3c93d96946'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '6310972b-255f-3f11-b034-d5c28ae8f5c3'::uuid, v_d, '7ad332fa-6f1a-35b4-a957-4f4fadd560d7'::uuid, '50d7f1ac-3bf1-3178-afd5-aa3c93d96946'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:046:link'
   where not exists (select 1 from inst.institution_links x where x.id = '6310972b-255f-3f11-b034-d5c28ae8f5c3'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'a25372d5-2219-3c72-bbd2-7cad0a7a7dbc'::uuid, v_d, '50d7f1ac-3bf1-3178-afd5-aa3c93d96946'::uuid, 13, (v_today - 37), 'A', 'fortnightly', true, 'demo', 'demo:521:inst:shg:046:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'a25372d5-2219-3c72-bbd2-7cad0a7a7dbc'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'a5f2dbb8-31fd-39bd-81d9-d2c9de678885'::uuid, v_d, 'shg', v_v[23], 'DEMO-521-SHG-047', 'Demo SHG 047 (sample)', 'డెమో స్వయం సహాయక సంఘం 047 (నమూనా)', (v_today - 1377), 'active', 'demo', 'demo:521:inst:shg:047'
   where not exists (select 1 from inst.institutions x where x.id = 'a5f2dbb8-31fd-39bd-81d9-d2c9de678885'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '8d1c31b4-5761-353e-a261-31909227bfec'::uuid, v_d, '7ad332fa-6f1a-35b4-a957-4f4fadd560d7'::uuid, 'a5f2dbb8-31fd-39bd-81d9-d2c9de678885'::uuid, 'member_of', (v_today - 1377), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:047:link'
   where not exists (select 1 from inst.institution_links x where x.id = '8d1c31b4-5761-353e-a261-31909227bfec'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '7713800a-90db-3612-884a-d59bbf270d40'::uuid, v_d, 'a5f2dbb8-31fd-39bd-81d9-d2c9de678885'::uuid, 15, (v_today - 22), 'A', 'weekly', true, 'demo', 'demo:521:inst:shg:047:details'
   where not exists (select 1 from inst.shg_details x where x.id = '7713800a-90db-3612-884a-d59bbf270d40'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'a365cd2e-4a78-39f6-9c81-97f5ad1fe720'::uuid, v_d, 'shg', v_v[23], 'DEMO-521-SHG-048', 'Demo SHG 048 (sample)', null, (v_today - 2143), 'active', 'demo', 'demo:521:inst:shg:048'
   where not exists (select 1 from inst.institutions x where x.id = 'a365cd2e-4a78-39f6-9c81-97f5ad1fe720'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'f243e747-2718-3331-bc53-251d0d1d001c'::uuid, v_d, '7ad332fa-6f1a-35b4-a957-4f4fadd560d7'::uuid, 'a365cd2e-4a78-39f6-9c81-97f5ad1fe720'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:048:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'f243e747-2718-3331-bc53-251d0d1d001c'::uuid);

  -- Verify a share of the records (no data change in the same step, as the trust guard requires).
  update inst.registrations set trust_level = 'verified' where institution_id in ('64ebbf31-3025-3c26-9de7-2f624d15c26d'::uuid, 'bf63e15d-8257-3893-99c3-452bc23ef8b3'::uuid, 'b1f16129-6dc5-3af0-8d50-4ce9191146be'::uuid, '170255c7-8196-318f-adb5-6e77c924c26f'::uuid, '46add588-3463-3eb7-9a76-cb7f448d513b'::uuid, '9e8299b7-ad60-3c3f-b595-cb1255a720de'::uuid, 'd6a9f0c1-4938-3554-b99c-184b105037b4'::uuid, '16a760a6-e796-307c-ac94-6b876dcefab1'::uuid, '340d09e3-9897-3fa3-97a1-4966f68635ba'::uuid, '8162e31f-124b-3574-8a71-399c9bf22071'::uuid, 'b4a8be7d-9260-329d-a5a4-d6d909345a44'::uuid, '1bf110f3-86b1-3e14-9ca1-a87b8cd1e510'::uuid, '33eb1419-eb4c-321e-9222-f3e86fe77744'::uuid, '88abebeb-48f9-38fc-adb0-c5345d223470'::uuid, 'cde3e5db-c40b-3f69-b7e0-bf300c3b0388'::uuid, 'ced413ea-db6d-3bb8-894f-300e3c1c187b'::uuid, '4df3f134-d295-3f86-bdfe-ae87063b313a'::uuid, '6442b4f1-fcf4-376a-8b47-4dca1f89bbc6'::uuid, '87d3126f-5cea-3d34-b401-93323bb0fe7d'::uuid, 'f7b1836a-d0e7-3903-a51c-657de80aaa5e'::uuid, '12b680c0-4d4b-3783-a484-8214b1ca4515'::uuid, 'a365cd2e-4a78-39f6-9c81-97f5ad1fe720'::uuid) and source_system = 'demo' and trust_level = 'reported';
  update inst.shg_details set trust_level = 'verified' where institution_id in ('64ebbf31-3025-3c26-9de7-2f624d15c26d'::uuid, 'bf63e15d-8257-3893-99c3-452bc23ef8b3'::uuid, 'b1f16129-6dc5-3af0-8d50-4ce9191146be'::uuid, '170255c7-8196-318f-adb5-6e77c924c26f'::uuid, '46add588-3463-3eb7-9a76-cb7f448d513b'::uuid, '9e8299b7-ad60-3c3f-b595-cb1255a720de'::uuid, 'd6a9f0c1-4938-3554-b99c-184b105037b4'::uuid, '16a760a6-e796-307c-ac94-6b876dcefab1'::uuid, '340d09e3-9897-3fa3-97a1-4966f68635ba'::uuid, '8162e31f-124b-3574-8a71-399c9bf22071'::uuid, 'b4a8be7d-9260-329d-a5a4-d6d909345a44'::uuid, '1bf110f3-86b1-3e14-9ca1-a87b8cd1e510'::uuid, '33eb1419-eb4c-321e-9222-f3e86fe77744'::uuid, '88abebeb-48f9-38fc-adb0-c5345d223470'::uuid, 'cde3e5db-c40b-3f69-b7e0-bf300c3b0388'::uuid, 'ced413ea-db6d-3bb8-894f-300e3c1c187b'::uuid, '4df3f134-d295-3f86-bdfe-ae87063b313a'::uuid, '6442b4f1-fcf4-376a-8b47-4dca1f89bbc6'::uuid, '87d3126f-5cea-3d34-b401-93323bb0fe7d'::uuid, 'f7b1836a-d0e7-3903-a51c-657de80aaa5e'::uuid, '12b680c0-4d4b-3783-a484-8214b1ca4515'::uuid, 'a365cd2e-4a78-39f6-9c81-97f5ad1fe720'::uuid) and source_system = 'demo' and trust_level = 'reported';
  update inst.fpo_details set trust_level = 'verified' where institution_id in ('64ebbf31-3025-3c26-9de7-2f624d15c26d'::uuid, 'bf63e15d-8257-3893-99c3-452bc23ef8b3'::uuid, 'b1f16129-6dc5-3af0-8d50-4ce9191146be'::uuid, '170255c7-8196-318f-adb5-6e77c924c26f'::uuid, '46add588-3463-3eb7-9a76-cb7f448d513b'::uuid, '9e8299b7-ad60-3c3f-b595-cb1255a720de'::uuid, 'd6a9f0c1-4938-3554-b99c-184b105037b4'::uuid, '16a760a6-e796-307c-ac94-6b876dcefab1'::uuid, '340d09e3-9897-3fa3-97a1-4966f68635ba'::uuid, '8162e31f-124b-3574-8a71-399c9bf22071'::uuid, 'b4a8be7d-9260-329d-a5a4-d6d909345a44'::uuid, '1bf110f3-86b1-3e14-9ca1-a87b8cd1e510'::uuid, '33eb1419-eb4c-321e-9222-f3e86fe77744'::uuid, '88abebeb-48f9-38fc-adb0-c5345d223470'::uuid, 'cde3e5db-c40b-3f69-b7e0-bf300c3b0388'::uuid, 'ced413ea-db6d-3bb8-894f-300e3c1c187b'::uuid, '4df3f134-d295-3f86-bdfe-ae87063b313a'::uuid, '6442b4f1-fcf4-376a-8b47-4dca1f89bbc6'::uuid, '87d3126f-5cea-3d34-b401-93323bb0fe7d'::uuid, 'f7b1836a-d0e7-3903-a51c-657de80aaa5e'::uuid, '12b680c0-4d4b-3783-a484-8214b1ca4515'::uuid, 'a365cd2e-4a78-39f6-9c81-97f5ad1fe720'::uuid) and source_system = 'demo' and trust_level = 'reported';
  update inst.institutions set trust_level = 'verified' where id in ('64ebbf31-3025-3c26-9de7-2f624d15c26d'::uuid, 'bf63e15d-8257-3893-99c3-452bc23ef8b3'::uuid, 'b1f16129-6dc5-3af0-8d50-4ce9191146be'::uuid, '170255c7-8196-318f-adb5-6e77c924c26f'::uuid, '46add588-3463-3eb7-9a76-cb7f448d513b'::uuid, '9e8299b7-ad60-3c3f-b595-cb1255a720de'::uuid, 'd6a9f0c1-4938-3554-b99c-184b105037b4'::uuid, '16a760a6-e796-307c-ac94-6b876dcefab1'::uuid, '340d09e3-9897-3fa3-97a1-4966f68635ba'::uuid, '8162e31f-124b-3574-8a71-399c9bf22071'::uuid, 'b4a8be7d-9260-329d-a5a4-d6d909345a44'::uuid, '1bf110f3-86b1-3e14-9ca1-a87b8cd1e510'::uuid, '33eb1419-eb4c-321e-9222-f3e86fe77744'::uuid, '88abebeb-48f9-38fc-adb0-c5345d223470'::uuid, 'cde3e5db-c40b-3f69-b7e0-bf300c3b0388'::uuid, 'ced413ea-db6d-3bb8-894f-300e3c1c187b'::uuid, '4df3f134-d295-3f86-bdfe-ae87063b313a'::uuid, '6442b4f1-fcf4-376a-8b47-4dca1f89bbc6'::uuid, '87d3126f-5cea-3d34-b401-93323bb0fe7d'::uuid, 'f7b1836a-d0e7-3903-a51c-657de80aaa5e'::uuid, '12b680c0-4d4b-3783-a484-8214b1ca4515'::uuid, 'a365cd2e-4a78-39f6-9c81-97f5ad1fe720'::uuid) and source_system = 'demo' and trust_level = 'reported';

  -- Projects (generic facility template): accepted stage moves, a late milestone with its delay reason, pending updates for review.
  insert into proj.projects (id, district_id, geo_unit_id, project_type_id, programme_id, name_en, name_te, description, source_reference, sanctioned_on, start_date, sanctioned_amount, details, source_system, source_record_id)
  select 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, v_d, v_m[1], v_type_fac, null, 'Demo processing unit project (sample)', null, 'Sample data for demonstration. Not a real project.', 'Sample sanction letter (demo)', (v_today - 155), (v_today - 150), 2500000, '{"gramanidhi_proposal_id":"DEMO-REF-01 (sample)","capacity_mt_per_day":2}'::jsonb, 'demo', 'demo:521:prj:01'
   where not exists (select 1 from proj.projects x where x.id = 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid) and v_type_fac is not null;
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'ee84edbb-6fd4-3b0c-88c8-95d5191e63bf'::uuid, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, null, v_d, 'status_change', 'funds_released', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 130)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'ee84edbb-6fd4-3b0c-88c8-95d5191e63bf'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '12e6f5a1-392a-37d8-a4c4-a097da551a75'::uuid, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, null, v_d, 'status_change', 'fpo_identified', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 120)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:ev:02'
   where not exists (select 1 from proj.events x where x.id = '12e6f5a1-392a-37d8-a4c4-a097da551a75'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'd0beccd7-662e-3b7e-a051-02fab018ca4f'::uuid, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, null, v_d, 'status_change', 'due_diligence', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 110)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:ev:03'
   where not exists (select 1 from proj.events x where x.id = 'd0beccd7-662e-3b7e-a051-02fab018ca4f'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '9b2f6e50-75fa-3c81-a672-2c54c6431fef'::uuid, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, null, v_d, 'status_change', 'dpr_approved', 'other', 'Sample delay for demonstration: the DPR was revised once (demo).', '{}'::jsonb, (((v_today - 100)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:ev:04'
   where not exists (select 1 from proj.events x where x.id = '9b2f6e50-75fa-3c81-a672-2c54c6431fef'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '2c64cb27-6153-3086-89f6-fdadd85af83f'::uuid, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, null, v_d, 'status_change', 'agreement', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 90)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:ev:05'
   where not exists (select 1 from proj.events x where x.id = '2c64cb27-6153-3086-89f6-fdadd85af83f'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'c7f2686e-95c9-39ac-8d33-b5f7d98df1e2'::uuid, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, null, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 75)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:ev:06'
   where not exists (select 1 from proj.events x where x.id = 'c7f2686e-95c9-39ac-8d33-b5f7d98df1e2'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'e0d2f7b2-4c34-3889-94b3-c79412b06dbc'::uuid, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, null, v_d, 'progress_update', null, null, 'Civil works about half done (sample update).', '{"percent_complete":50}'::jsonb, (((v_today - 30)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:ev:07'
   where not exists (select 1 from proj.events x where x.id = 'e0d2f7b2-4c34-3889-94b3-c79412b06dbc'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '8331dd02-a4ce-3879-a27a-4fe5c2dde8b0'::uuid, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, null, v_d, 'issue', null, null, 'Sample issue: power connection awaited (demo).', '{}'::jsonb, (((v_today - 20)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:ev:08'
   where not exists (select 1 from proj.events x where x.id = '8331dd02-a4ce-3879-a27a-4fe5c2dde8b0'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '5a22d439-47a6-333e-84ce-e0f9d5acf102'::uuid, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, null, v_d, 'status_change', 'installed', 'water_issue', 'Installed after the water connection (sample, awaiting review).', '{}'::jsonb, (((v_today - 2)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:521:prj:01:ev:09'
   where not exists (select 1 from proj.events x where x.id = '5a22d439-47a6-333e-84ce-e0f9d5acf102'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select 'a08df81d-19c4-320b-83a6-4bf9f1522cfb'::uuid, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, v_d, v_v[2], 'facility', 'Demo processing shed (sample)', 'Sample data for demonstration (unit)', 800000, (v_today - 140), 'demo', 'demo:521:prj:01:unit:01'
   where not exists (select 1 from proj.units x where x.id = 'a08df81d-19c4-320b-83a6-4bf9f1522cfb'::uuid) and exists (select 1 from proj.projects y where y.id = 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '7760414b-6b04-3663-b4f6-854de92e2a85'::uuid, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, 'a08df81d-19c4-320b-83a6-4bf9f1522cfb'::uuid, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 70)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:unit:01:ev:01'
   where not exists (select 1 from proj.events x where x.id = '7760414b-6b04-3663-b4f6-854de92e2a85'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '72165651-606f-33c1-a53d-3c9e420644e6'::uuid, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, 'a08df81d-19c4-320b-83a6-4bf9f1522cfb'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 15)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:unit:01:ev:02'
   where not exists (select 1 from proj.events x where x.id = '72165651-606f-33c1-a53d-3c9e420644e6'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select '44b2c0b4-e416-30e0-8d7e-121b7adcfa03'::uuid, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, v_d, v_v[3], 'asset', 'Demo grading machine (sample)', 'Sample data for demonstration (unit)', 600000, (v_today - 140), 'demo', 'demo:521:prj:01:unit:02'
   where not exists (select 1 from proj.units x where x.id = '44b2c0b4-e416-30e0-8d7e-121b7adcfa03'::uuid) and exists (select 1 from proj.projects y where y.id = 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '5f64e921-de43-3740-8756-de84ba45acd0'::uuid, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, '44b2c0b4-e416-30e0-8d7e-121b7adcfa03'::uuid, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 60)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:unit:02:ev:01'
   where not exists (select 1 from proj.events x where x.id = '5f64e921-de43-3740-8756-de84ba45acd0'::uuid);
  insert into proj.projects (id, district_id, geo_unit_id, project_type_id, programme_id, name_en, name_te, description, source_reference, sanctioned_on, start_date, sanctioned_amount, details, source_system, source_record_id)
  select '22fb13a2-9d1f-368d-805c-f1c325e94e9f'::uuid, v_d, v_m[3], v_type_fac, null, 'Demo storage godown project (sample)', null, 'Sample data for demonstration. Not a real project.', 'Sample sanction letter (demo)', (v_today - 45), (v_today - 40), 1200000, '{"gramanidhi_proposal_id":"DEMO-REF-02 (sample)","capacity_mt_per_day":4}'::jsonb, 'demo', 'demo:521:prj:02'
   where not exists (select 1 from proj.projects x where x.id = '22fb13a2-9d1f-368d-805c-f1c325e94e9f'::uuid) and v_type_fac is not null;
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '10cd9e94-7d16-3b6a-a36d-1f6412a83b65'::uuid, '22fb13a2-9d1f-368d-805c-f1c325e94e9f'::uuid, null, v_d, 'status_change', 'funds_released', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 15)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:02:ev:01'
   where not exists (select 1 from proj.events x where x.id = '10cd9e94-7d16-3b6a-a36d-1f6412a83b65'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '7408f60b-bb86-3612-a8a8-dca6781170e7'::uuid, '22fb13a2-9d1f-368d-805c-f1c325e94e9f'::uuid, null, v_d, 'status_change', 'fpo_identified', null, 'Sample update from the field, awaiting review.', '{}'::jsonb, (((v_today - 1)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:521:prj:02:ev:02'
   where not exists (select 1 from proj.events x where x.id = '7408f60b-bb86-3612-a8a8-dca6781170e7'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select 'e5f2469f-520a-3442-a6be-8a025bb8586f'::uuid, '22fb13a2-9d1f-368d-805c-f1c325e94e9f'::uuid, v_d, v_v[14], 'site', 'Demo godown site (sample)', 'Sample data for demonstration (unit)', 600000, (v_today - 30), 'demo', 'demo:521:prj:02:unit:01'
   where not exists (select 1 from proj.units x where x.id = 'e5f2469f-520a-3442-a6be-8a025bb8586f'::uuid) and exists (select 1 from proj.projects y where y.id = '22fb13a2-9d1f-368d-805c-f1c325e94e9f'::uuid);
  insert into proj.projects (id, district_id, geo_unit_id, project_type_id, programme_id, name_en, name_te, description, source_reference, sanctioned_on, start_date, sanctioned_amount, details, source_system, source_record_id)
  select '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, v_d, v_root, v_type_fac, null, 'Demo custom hiring equipment project (sample)', null, 'Sample data for demonstration. Not a real project.', 'Sample sanction letter (demo)', (v_today - 215), (v_today - 210), 1800000, '{"gramanidhi_proposal_id":"DEMO-REF-03 (sample)","capacity_mt_per_day":6}'::jsonb, 'demo', 'demo:521:prj:03'
   where not exists (select 1 from proj.projects x where x.id = '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid) and v_type_fac is not null;
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '24b9c27a-c831-34c4-83f5-18e7e6245874'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, null, v_d, 'status_change', 'funds_released', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 185)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:ev:01'
   where not exists (select 1 from proj.events x where x.id = '24b9c27a-c831-34c4-83f5-18e7e6245874'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '254abf30-4979-311f-9bff-b7a38a08b202'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, null, v_d, 'status_change', 'fpo_identified', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 175)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:ev:02'
   where not exists (select 1 from proj.events x where x.id = '254abf30-4979-311f-9bff-b7a38a08b202'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '7eafea2b-279c-3232-a0a2-6c0eb4e62467'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, null, v_d, 'status_change', 'due_diligence', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 165)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:ev:03'
   where not exists (select 1 from proj.events x where x.id = '7eafea2b-279c-3232-a0a2-6c0eb4e62467'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '868ae8f8-795a-309b-b25f-3b237400432f'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, null, v_d, 'status_change', 'dpr_approved', 'other', 'Sample delay for demonstration: estimates were re-done (demo).', '{}'::jsonb, (((v_today - 155)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:ev:04'
   where not exists (select 1 from proj.events x where x.id = '868ae8f8-795a-309b-b25f-3b237400432f'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'faab2528-7fc4-3991-b772-13ef62905bfa'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, null, v_d, 'status_change', 'agreement', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 140)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:ev:05'
   where not exists (select 1 from proj.events x where x.id = 'faab2528-7fc4-3991-b772-13ef62905bfa'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'ad603211-b236-31fe-8217-56377deb5cb9'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, null, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 130)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:ev:06'
   where not exists (select 1 from proj.events x where x.id = 'ad603211-b236-31fe-8217-56377deb5cb9'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'f2635c2f-7e24-355a-8e4b-667999a7b392'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, null, v_d, 'status_change', 'installed', 'water_issue', 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 105)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:ev:07'
   where not exists (select 1 from proj.events x where x.id = 'f2635c2f-7e24-355a-8e4b-667999a7b392'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'd9c02045-4e43-383a-9cb1-c633e80b6d16'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, null, v_d, 'status_change', 'operating', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 60)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:ev:08'
   where not exists (select 1 from proj.events x where x.id = 'd9c02045-4e43-383a-9cb1-c633e80b6d16'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select 'a9277e0d-5a3b-3e5b-9aa1-aa554a1ae079'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, v_d, v_m[3], 'asset', 'Demo tractor unit (sample)', 'Sample data for demonstration (unit)', 800000, (v_today - 200), 'demo', 'demo:521:prj:03:unit:01'
   where not exists (select 1 from proj.units x where x.id = 'a9277e0d-5a3b-3e5b-9aa1-aa554a1ae079'::uuid) and exists (select 1 from proj.projects y where y.id = '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'b95a419c-7dce-3245-8355-8e6e976479a0'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, 'a9277e0d-5a3b-3e5b-9aa1-aa554a1ae079'::uuid, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 125)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:unit:01:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'b95a419c-7dce-3245-8355-8e6e976479a0'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '1da4d7f3-e8f3-3dc9-955d-c950d2dc24bf'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, 'a9277e0d-5a3b-3e5b-9aa1-aa554a1ae079'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 104)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:unit:01:ev:02'
   where not exists (select 1 from proj.events x where x.id = '1da4d7f3-e8f3-3dc9-955d-c950d2dc24bf'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '77acd27f-9ad0-3e76-99cf-f1338b5ca70f'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, 'a9277e0d-5a3b-3e5b-9aa1-aa554a1ae079'::uuid, v_d, 'status_change', 'operating', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 58)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:unit:01:ev:03'
   where not exists (select 1 from proj.events x where x.id = '77acd27f-9ad0-3e76-99cf-f1338b5ca70f'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select '8bb3607f-af20-38d4-8dde-ef5834d54ab6'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, v_d, v_m[2], 'asset', 'Demo harvester unit (sample)', 'Sample data for demonstration (unit)', 1100000, (v_today - 200), 'demo', 'demo:521:prj:03:unit:02'
   where not exists (select 1 from proj.units x where x.id = '8bb3607f-af20-38d4-8dde-ef5834d54ab6'::uuid) and exists (select 1 from proj.projects y where y.id = '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'aaf5ba5a-da59-3656-ac3a-43f3cb792db5'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, '8bb3607f-af20-38d4-8dde-ef5834d54ab6'::uuid, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 120)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:unit:02:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'aaf5ba5a-da59-3656-ac3a-43f3cb792db5'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'af47d292-d6b6-312a-80db-6a9217c88070'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, '8bb3607f-af20-38d4-8dde-ef5834d54ab6'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 100)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:unit:02:ev:02'
   where not exists (select 1 from proj.events x where x.id = 'af47d292-d6b6-312a-80db-6a9217c88070'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, object_geo_unit_id, role, source_system, source_record_id)
  select 'ed86b3e1-36db-3efc-aeb0-3940f15a129d'::uuid, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'geo_unit', v_v[2], 'location', 'demo', 'demo:521:prj:01:link:place'
   where not exists (select 1 from proj.links x where x.id = 'ed86b3e1-36db-3efc-aeb0-3940f15a129d'::uuid) and exists (select 1 from proj.projects y where y.id = 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, object_geo_unit_id, role, source_system, source_record_id)
  select 'f64657cb-e9b6-34bf-be90-16dcf78142f2'::uuid, '22fb13a2-9d1f-368d-805c-f1c325e94e9f'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'geo_unit', v_m[3], 'coverage', 'demo', 'demo:521:prj:02:link:place'
   where not exists (select 1 from proj.links x where x.id = 'f64657cb-e9b6-34bf-be90-16dcf78142f2'::uuid) and exists (select 1 from proj.projects y where y.id = '22fb13a2-9d1f-368d-805c-f1c325e94e9f'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, institution_id, role, members_covered, source_system, source_record_id)
  select '4ad06552-e6d0-3409-9022-a15f23ff5383'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'institution', '48b363d2-7935-3829-83cc-c973e153aaf9'::uuid, 'beneficiary', 120, 'demo', 'demo:521:prj:03:link:vo'
   where not exists (select 1 from proj.links x where x.id = '4ad06552-e6d0-3409-9022-a15f23ff5383'::uuid) and exists (select 1 from proj.projects y where y.id = '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid);

  -- Women entrepreneurs pipeline: individual enterprises across the stages, each linked to a demo SHG (no names).
  insert into proj.projects (id, district_id, geo_unit_id, project_type_id, programme_id, name_en, name_te, description, source_reference, sanctioned_on, start_date, sanctioned_amount, details, source_system, source_record_id)
  select 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_root, v_type_ent, null, 'Demo women entrepreneurs pipeline (sample)', 'డెమో మహిళా వ్యవస్థాపకుల పైప్‌లైన్ (నమూనా)', 'Sample data for demonstration. Enterprises are known by their code only.', null, null, (v_today - 240), null, '{}'::jsonb, 'demo', 'demo:521:prj:ent'
   where not exists (select 1 from proj.projects x where x.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid) and v_type_ent is not null;
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '324bc7bc-9ef0-30a4-9d2e-b2f5191de648'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_v[1], 'individual_enterprise', null, 'agriculture', 'Sample agriculture enterprise (demo)', true, 230000, null, null, (v_today - 68), 'demo', 'demo:521:prj:ent:unit:01'
   where not exists (select 1 from proj.units x where x.id = '324bc7bc-9ef0-30a4-9d2e-b2f5191de648'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '27dae026-e26f-3912-92d5-d54a674edd02'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '324bc7bc-9ef0-30a4-9d2e-b2f5191de648'::uuid, v_d, 'institution', 'd6a9f0c1-4938-3554-b99c-184b105037b4'::uuid, 'enterprise_shg', (v_today - 68), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:01:shg'
   where not exists (select 1 from proj.links x where x.id = '27dae026-e26f-3912-92d5-d54a674edd02'::uuid) and exists (select 1 from proj.units y where y.id = '324bc7bc-9ef0-30a4-9d2e-b2f5191de648'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '298f0767-9ece-3748-b43f-ae71c326460b'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_v[3], 'individual_enterprise', null, 'livestock', 'Sample livestock enterprise (demo)', true, 200000, null, null, (v_today - 76), 'demo', 'demo:521:prj:ent:unit:02'
   where not exists (select 1 from proj.units x where x.id = '298f0767-9ece-3748-b43f-ae71c326460b'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '48632cac-c601-3290-a4ce-78d41c81582c'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '298f0767-9ece-3748-b43f-ae71c326460b'::uuid, v_d, 'institution', '16a760a6-e796-307c-ac94-6b876dcefab1'::uuid, 'enterprise_shg', (v_today - 76), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:02:shg'
   where not exists (select 1 from proj.links x where x.id = '48632cac-c601-3290-a4ce-78d41c81582c'::uuid) and exists (select 1 from proj.units y where y.id = '298f0767-9ece-3748-b43f-ae71c326460b'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '1ce3fcbf-1f1d-34a0-9078-d7a829ac209f'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_v[5], 'individual_enterprise', null, 'manufacturing', 'Sample manufacturing enterprise (demo)', false, 270000, null, null, (v_today - 84), 'demo', 'demo:521:prj:ent:unit:03'
   where not exists (select 1 from proj.units x where x.id = '1ce3fcbf-1f1d-34a0-9078-d7a829ac209f'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '3db939df-42f5-3cc9-8140-5e2d4ffccfc6'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '1ce3fcbf-1f1d-34a0-9078-d7a829ac209f'::uuid, v_d, 'institution', '340d09e3-9897-3fa3-97a1-4966f68635ba'::uuid, 'enterprise_shg', (v_today - 84), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:03:shg'
   where not exists (select 1 from proj.links x where x.id = '3db939df-42f5-3cc9-8140-5e2d4ffccfc6'::uuid) and exists (select 1 from proj.units y where y.id = '1ce3fcbf-1f1d-34a0-9078-d7a829ac209f'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '93d4d466-00be-3d61-82e2-ede88375e12e'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_v[5], 'individual_enterprise', null, 'horticulture', 'Sample horticulture enterprise (demo)', true, 200000, null, null, (v_today - 92), 'demo', 'demo:521:prj:ent:unit:04'
   where not exists (select 1 from proj.units x where x.id = '93d4d466-00be-3d61-82e2-ede88375e12e'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'd270c376-f80b-3cf9-9a20-1af982cd3634'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '93d4d466-00be-3d61-82e2-ede88375e12e'::uuid, v_d, 'institution', '8162e31f-124b-3574-8a71-399c9bf22071'::uuid, 'enterprise_shg', (v_today - 92), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:04:shg'
   where not exists (select 1 from proj.links x where x.id = 'd270c376-f80b-3cf9-9a20-1af982cd3634'::uuid) and exists (select 1 from proj.units y where y.id = '93d4d466-00be-3d61-82e2-ede88375e12e'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '13d8cd23-e94a-39ed-92ec-3c3f88ecc5d5'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_v[7], 'individual_enterprise', null, 'services', 'Sample services enterprise (demo)', true, 230000, null, null, (v_today - 100), 'demo', 'demo:521:prj:ent:unit:05'
   where not exists (select 1 from proj.units x where x.id = '13d8cd23-e94a-39ed-92ec-3c3f88ecc5d5'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'c6ba7987-2920-331c-a74e-15366a212da7'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '13d8cd23-e94a-39ed-92ec-3c3f88ecc5d5'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Loan sanctioned (sample update, awaiting review).', '{}'::jsonb, (((v_today - 3)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:521:prj:ent:unit:05:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'c6ba7987-2920-331c-a74e-15366a212da7'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '3db860e7-f6b8-35dd-a415-fd88c7ec86d3'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '13d8cd23-e94a-39ed-92ec-3c3f88ecc5d5'::uuid, v_d, 'institution', 'b4a8be7d-9260-329d-a5a4-d6d909345a44'::uuid, 'enterprise_shg', (v_today - 100), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:05:shg'
   where not exists (select 1 from proj.links x where x.id = '3db860e7-f6b8-35dd-a415-fd88c7ec86d3'::uuid) and exists (select 1 from proj.units y where y.id = '13d8cd23-e94a-39ed-92ec-3c3f88ecc5d5'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '7f693662-1e06-3863-833d-73be14630253'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_v[9], 'individual_enterprise', null, 'fisheries', 'Sample fisheries enterprise (demo)', false, 210000, null, null, (v_today - 108), 'demo', 'demo:521:prj:ent:unit:06'
   where not exists (select 1 from proj.units x where x.id = '7f693662-1e06-3863-833d-73be14630253'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '680af749-1aff-3055-9e6b-95eb40de529a'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '7f693662-1e06-3863-833d-73be14630253'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Loan sanctioned (sample update, awaiting review).', '{}'::jsonb, (((v_today - 3)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:521:prj:ent:unit:06:ev:01'
   where not exists (select 1 from proj.events x where x.id = '680af749-1aff-3055-9e6b-95eb40de529a'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '09d45f27-6310-34bd-a1d7-7b8d17748fb6'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '7f693662-1e06-3863-833d-73be14630253'::uuid, v_d, 'institution', '1bf110f3-86b1-3e14-9ca1-a87b8cd1e510'::uuid, 'enterprise_shg', (v_today - 108), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:06:shg'
   where not exists (select 1 from proj.links x where x.id = '09d45f27-6310-34bd-a1d7-7b8d17748fb6'::uuid) and exists (select 1 from proj.units y where y.id = '7f693662-1e06-3863-833d-73be14630253'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '6add6c6d-0053-3ad8-b541-7181b3c748fc'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_v[11], 'individual_enterprise', null, 'trading', 'Sample trading enterprise (demo)', true, 100000, 190000, v_credit[1], (v_today - 116), 'demo', 'demo:521:prj:ent:unit:07'
   where not exists (select 1 from proj.units x where x.id = '6add6c6d-0053-3ad8-b541-7181b3c748fc'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '5ed3e9c6-6248-38c8-8de3-d190b96b3b09'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '6add6c6d-0053-3ad8-b541-7181b3c748fc'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 96)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:07:ev:01'
   where not exists (select 1 from proj.events x where x.id = '5ed3e9c6-6248-38c8-8de3-d190b96b3b09'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '09293605-33da-3b1e-b3ba-49a356f0f6f3'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '6add6c6d-0053-3ad8-b541-7181b3c748fc'::uuid, v_d, 'institution', '33eb1419-eb4c-321e-9222-f3e86fe77744'::uuid, 'enterprise_shg', (v_today - 116), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:07:shg'
   where not exists (select 1 from proj.links x where x.id = '09293605-33da-3b1e-b3ba-49a356f0f6f3'::uuid) and exists (select 1 from proj.units y where y.id = '6add6c6d-0053-3ad8-b541-7181b3c748fc'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '85b57487-1c82-3d96-910f-b7f0da00dbe8'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_v[11], 'individual_enterprise', null, 'sericulture', 'Sample sericulture enterprise (demo)', true, 240000, 30000, v_credit[1], (v_today - 124), 'demo', 'demo:521:prj:ent:unit:08'
   where not exists (select 1 from proj.units x where x.id = '85b57487-1c82-3d96-910f-b7f0da00dbe8'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '36bbd7a0-0b46-3a6e-bcab-e840f316c606'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '85b57487-1c82-3d96-910f-b7f0da00dbe8'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 104)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:08:ev:01'
   where not exists (select 1 from proj.events x where x.id = '36bbd7a0-0b46-3a6e-bcab-e840f316c606'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '4eb10098-6d75-314b-9c4d-1a7c5ac462c5'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '85b57487-1c82-3d96-910f-b7f0da00dbe8'::uuid, v_d, 'institution', '88abebeb-48f9-38fc-adb0-c5345d223470'::uuid, 'enterprise_shg', (v_today - 124), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:08:shg'
   where not exists (select 1 from proj.links x where x.id = '4eb10098-6d75-314b-9c4d-1a7c5ac462c5'::uuid) and exists (select 1 from proj.units y where y.id = '85b57487-1c82-3d96-910f-b7f0da00dbe8'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '71242c8a-4e7f-3b84-9b80-c0ac8328671f'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_v[13], 'individual_enterprise', null, 'apiculture', 'Sample apiculture enterprise (demo)', false, 270000, 170000, v_credit[1], (v_today - 132), 'demo', 'demo:521:prj:ent:unit:09'
   where not exists (select 1 from proj.units x where x.id = '71242c8a-4e7f-3b84-9b80-c0ac8328671f'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '1e06a1c0-dcd9-358d-8397-3017bb0ca37a'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '71242c8a-4e7f-3b84-9b80-c0ac8328671f'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 112)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:09:ev:01'
   where not exists (select 1 from proj.events x where x.id = '1e06a1c0-dcd9-358d-8397-3017bb0ca37a'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '640ba36c-c9eb-3294-a1e5-3ebae2d2b867'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '71242c8a-4e7f-3b84-9b80-c0ac8328671f'::uuid, v_d, 'status_change', 'dropped', 'fund_lapse', 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 92)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:09:ev:02'
   where not exists (select 1 from proj.events x where x.id = '640ba36c-c9eb-3294-a1e5-3ebae2d2b867'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '34a842f0-0654-3a19-89ab-bc8b614e47da'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '71242c8a-4e7f-3b84-9b80-c0ac8328671f'::uuid, v_d, 'institution', 'cde3e5db-c40b-3f69-b7e0-bf300c3b0388'::uuid, 'enterprise_shg', (v_today - 132), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:09:shg'
   where not exists (select 1 from proj.links x where x.id = '34a842f0-0654-3a19-89ab-bc8b614e47da'::uuid) and exists (select 1 from proj.units y where y.id = '71242c8a-4e7f-3b84-9b80-c0ac8328671f'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '7167da25-a87b-3ef3-be81-bb41564edc2a'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_v[15], 'individual_enterprise', null, 'agriculture', 'Sample agriculture enterprise (demo)', true, 90000, 40000, v_credit[1], (v_today - 140), 'demo', 'demo:521:prj:ent:unit:10'
   where not exists (select 1 from proj.units x where x.id = '7167da25-a87b-3ef3-be81-bb41564edc2a'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'f9d368d4-674b-365c-ab8c-ea4961525fdd'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '7167da25-a87b-3ef3-be81-bb41564edc2a'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 120)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:10:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'f9d368d4-674b-365c-ab8c-ea4961525fdd'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '43ecb7da-eb2c-33a6-b083-72f54d72151d'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '7167da25-a87b-3ef3-be81-bb41564edc2a'::uuid, v_d, 'status_change', 'grounded', null, 'Asset grounded (sample update, awaiting review).', '{}'::jsonb, (((v_today - 2)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:521:prj:ent:unit:10:ev:02'
   where not exists (select 1 from proj.events x where x.id = '43ecb7da-eb2c-33a6-b083-72f54d72151d'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'b7e5d8b3-7e33-31ba-8dd7-3020d0987bb4'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '7167da25-a87b-3ef3-be81-bb41564edc2a'::uuid, v_d, 'institution', 'ced413ea-db6d-3bb8-894f-300e3c1c187b'::uuid, 'enterprise_shg', (v_today - 140), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:10:shg'
   where not exists (select 1 from proj.links x where x.id = 'b7e5d8b3-7e33-31ba-8dd7-3020d0987bb4'::uuid) and exists (select 1 from proj.units y where y.id = '7167da25-a87b-3ef3-be81-bb41564edc2a'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '0a57c7e0-2a6e-3ee0-96c7-5f04ba8d2329'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_v[17], 'individual_enterprise', null, 'livestock', 'Sample livestock enterprise (demo)', true, 80000, 50000, v_credit[1], (v_today - 148), 'demo', 'demo:521:prj:ent:unit:11'
   where not exists (select 1 from proj.units x where x.id = '0a57c7e0-2a6e-3ee0-96c7-5f04ba8d2329'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '942746c8-b574-37fc-b95d-a0ed439a5b41'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '0a57c7e0-2a6e-3ee0-96c7-5f04ba8d2329'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 128)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:11:ev:01'
   where not exists (select 1 from proj.events x where x.id = '942746c8-b574-37fc-b95d-a0ed439a5b41'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'c3722c6c-4412-3d65-8749-123c5d3f5a8c'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '0a57c7e0-2a6e-3ee0-96c7-5f04ba8d2329'::uuid, v_d, 'status_change', 'grounded', null, 'Asset grounded (sample update, awaiting review).', '{}'::jsonb, (((v_today - 2)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:521:prj:ent:unit:11:ev:02'
   where not exists (select 1 from proj.events x where x.id = 'c3722c6c-4412-3d65-8749-123c5d3f5a8c'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'f9cb7bd1-6988-3f40-b5e3-9edceb96f453'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '0a57c7e0-2a6e-3ee0-96c7-5f04ba8d2329'::uuid, v_d, 'institution', '4df3f134-d295-3f86-bdfe-ae87063b313a'::uuid, 'enterprise_shg', (v_today - 148), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:11:shg'
   where not exists (select 1 from proj.links x where x.id = 'f9cb7bd1-6988-3f40-b5e3-9edceb96f453'::uuid) and exists (select 1 from proj.units y where y.id = '0a57c7e0-2a6e-3ee0-96c7-5f04ba8d2329'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '55341880-1854-3435-8cf6-6d91ce0b131c'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_v[17], 'individual_enterprise', null, 'manufacturing', 'Sample manufacturing enterprise (demo)', false, 100000, 170000, v_credit[1], (v_today - 156), 'demo', 'demo:521:prj:ent:unit:12'
   where not exists (select 1 from proj.units x where x.id = '55341880-1854-3435-8cf6-6d91ce0b131c'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'e216afe2-4560-3e98-bb32-3fa15314a6c9'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '55341880-1854-3435-8cf6-6d91ce0b131c'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 136)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:12:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'e216afe2-4560-3e98-bb32-3fa15314a6c9'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '178eba59-21e8-3523-baab-7a20fd4d8d67'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '55341880-1854-3435-8cf6-6d91ce0b131c'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 111)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:12:ev:02'
   where not exists (select 1 from proj.events x where x.id = '178eba59-21e8-3523-baab-7a20fd4d8d67'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '139ace09-c460-38dd-a1c9-6300a2721973'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '55341880-1854-3435-8cf6-6d91ce0b131c'::uuid, v_d, 'institution', '6442b4f1-fcf4-376a-8b47-4dca1f89bbc6'::uuid, 'enterprise_shg', (v_today - 156), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:12:shg'
   where not exists (select 1 from proj.links x where x.id = '139ace09-c460-38dd-a1c9-6300a2721973'::uuid) and exists (select 1 from proj.units y where y.id = '55341880-1854-3435-8cf6-6d91ce0b131c'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '52ba90db-50e4-39bb-b0db-b509bc97b62d'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_v[19], 'individual_enterprise', null, 'horticulture', 'Sample horticulture enterprise (demo)', true, 70000, 150000, v_credit[1], (v_today - 164), 'demo', 'demo:521:prj:ent:unit:13'
   where not exists (select 1 from proj.units x where x.id = '52ba90db-50e4-39bb-b0db-b509bc97b62d'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'c385c032-b2b2-387b-bac5-23afe6543841'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '52ba90db-50e4-39bb-b0db-b509bc97b62d'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 144)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:13:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'c385c032-b2b2-387b-bac5-23afe6543841'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '0373a1c5-d6a0-3cd3-8c5a-fd68f3d06d12'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '52ba90db-50e4-39bb-b0db-b509bc97b62d'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 119)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:13:ev:02'
   where not exists (select 1 from proj.events x where x.id = '0373a1c5-d6a0-3cd3-8c5a-fd68f3d06d12'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '47156eda-7df2-34f5-aa78-79524405d1c9'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '52ba90db-50e4-39bb-b0db-b509bc97b62d'::uuid, v_d, 'institution', '87d3126f-5cea-3d34-b401-93323bb0fe7d'::uuid, 'enterprise_shg', (v_today - 164), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:13:shg'
   where not exists (select 1 from proj.links x where x.id = '47156eda-7df2-34f5-aa78-79524405d1c9'::uuid) and exists (select 1 from proj.units y where y.id = '52ba90db-50e4-39bb-b0db-b509bc97b62d'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '389fe439-6fed-37dc-9397-ee60f4e2dafe'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_v[21], 'individual_enterprise', null, 'services', 'Sample services enterprise (demo)', true, 210000, 70000, v_credit[1], (v_today - 172), 'demo', 'demo:521:prj:ent:unit:14'
   where not exists (select 1 from proj.units x where x.id = '389fe439-6fed-37dc-9397-ee60f4e2dafe'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '06491c5b-122b-37d9-98a1-bddafb2293d3'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '389fe439-6fed-37dc-9397-ee60f4e2dafe'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 152)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:14:ev:01'
   where not exists (select 1 from proj.events x where x.id = '06491c5b-122b-37d9-98a1-bddafb2293d3'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'a612ed83-ab31-338d-9d3b-d5ee68f084cb'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '389fe439-6fed-37dc-9397-ee60f4e2dafe'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 127)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:14:ev:02'
   where not exists (select 1 from proj.events x where x.id = 'a612ed83-ab31-338d-9d3b-d5ee68f084cb'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'a852bcaa-09da-306a-a055-46208498e7cf'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, '389fe439-6fed-37dc-9397-ee60f4e2dafe'::uuid, v_d, 'institution', 'f7b1836a-d0e7-3903-a51c-657de80aaa5e'::uuid, 'enterprise_shg', (v_today - 172), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:14:shg'
   where not exists (select 1 from proj.links x where x.id = 'a852bcaa-09da-306a-a055-46208498e7cf'::uuid) and exists (select 1 from proj.units y where y.id = '389fe439-6fed-37dc-9397-ee60f4e2dafe'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select 'bb9d281b-30b7-37c0-b9de-7d1c0d33c189'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_v[23], 'individual_enterprise', null, 'fisheries', 'Sample fisheries enterprise (demo)', false, 270000, 160000, v_credit[1], (v_today - 180), 'demo', 'demo:521:prj:ent:unit:15'
   where not exists (select 1 from proj.units x where x.id = 'bb9d281b-30b7-37c0-b9de-7d1c0d33c189'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '9fd67bf2-b771-38c3-85bd-84934f687c29'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, 'bb9d281b-30b7-37c0-b9de-7d1c0d33c189'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 160)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:15:ev:01'
   where not exists (select 1 from proj.events x where x.id = '9fd67bf2-b771-38c3-85bd-84934f687c29'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'e20bba86-58ad-3a58-afdc-f153ad33fa36'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, 'bb9d281b-30b7-37c0-b9de-7d1c0d33c189'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 135)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:15:ev:02'
   where not exists (select 1 from proj.events x where x.id = 'e20bba86-58ad-3a58-afdc-f153ad33fa36'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '11ea14e4-6a2c-3285-9940-f5fde54d6aba'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, 'bb9d281b-30b7-37c0-b9de-7d1c0d33c189'::uuid, v_d, 'institution', '12b680c0-4d4b-3783-a484-8214b1ca4515'::uuid, 'enterprise_shg', (v_today - 180), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:15:shg'
   where not exists (select 1 from proj.links x where x.id = '11ea14e4-6a2c-3285-9940-f5fde54d6aba'::uuid) and exists (select 1 from proj.units y where y.id = 'bb9d281b-30b7-37c0-b9de-7d1c0d33c189'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select 'e198b5ca-5275-32ff-9b9e-6812b0d0d15e'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_v[23], 'individual_enterprise', null, 'trading', 'Sample trading enterprise (demo)', true, 100000, null, null, (v_today - 188), 'demo', 'demo:521:prj:ent:unit:16'
   where not exists (select 1 from proj.units x where x.id = 'e198b5ca-5275-32ff-9b9e-6812b0d0d15e'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '3477a26b-7f12-3fa8-ac89-68df60dd442c'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, 'e198b5ca-5275-32ff-9b9e-6812b0d0d15e'::uuid, v_d, 'status_change', 'on_hold', 'beneficiary_not_interested', 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 158)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:16:ev:01'
   where not exists (select 1 from proj.events x where x.id = '3477a26b-7f12-3fa8-ac89-68df60dd442c'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '387fd99c-ac24-36b7-af26-958ea0636fb3'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, 'e198b5ca-5275-32ff-9b9e-6812b0d0d15e'::uuid, v_d, 'institution', 'a365cd2e-4a78-39f6-9c81-97f5ad1fe720'::uuid, 'enterprise_shg', (v_today - 188), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:16:shg'
   where not exists (select 1 from proj.links x where x.id = '387fd99c-ac24-36b7-af26-958ea0636fb3'::uuid) and exists (select 1 from proj.units y where y.id = 'e198b5ca-5275-32ff-9b9e-6812b0d0d15e'::uuid);

  -- Assignments (owner decision 28-Nov-2026, #186): only with serp.demo_assign_staff = on (local stack / tests), and then only to

  -- people who already hold a current role in the district (looked up; skipped when none). By default a demo project names no person.
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select 'cb42eb9b-5e2c-3d3b-abff-19e45a9fac6c'::uuid, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, v_d, v_owner, 'owner', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:521:prj:01:as:owner'
   where not exists (select 1 from proj.assignments x where x.id = 'cb42eb9b-5e2c-3d3b-abff-19e45a9fac6c'::uuid) and v_assign and v_owner is not null and exists (select 1 from proj.projects y where y.id = 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '76881892-b24c-3428-ac0c-5957be0d8739'::uuid, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, v_d, v_reviewer, 'reviewer', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:521:prj:01:as:reviewer'
   where not exists (select 1 from proj.assignments x where x.id = '76881892-b24c-3428-ac0c-5957be0d8739'::uuid) and v_assign and v_reviewer is not null and exists (select 1 from proj.projects y where y.id = 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '1b8b5e74-4580-34ba-9962-5b300f2dd980'::uuid, '22fb13a2-9d1f-368d-805c-f1c325e94e9f'::uuid, v_d, v_owner, 'owner', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:521:prj:02:as:owner'
   where not exists (select 1 from proj.assignments x where x.id = '1b8b5e74-4580-34ba-9962-5b300f2dd980'::uuid) and v_assign and v_owner is not null and exists (select 1 from proj.projects y where y.id = '22fb13a2-9d1f-368d-805c-f1c325e94e9f'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select 'a5217575-b73c-3e39-b6ef-1802cd0e41a4'::uuid, '22fb13a2-9d1f-368d-805c-f1c325e94e9f'::uuid, v_d, v_reviewer, 'reviewer', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:521:prj:02:as:reviewer'
   where not exists (select 1 from proj.assignments x where x.id = 'a5217575-b73c-3e39-b6ef-1802cd0e41a4'::uuid) and v_assign and v_reviewer is not null and exists (select 1 from proj.projects y where y.id = '22fb13a2-9d1f-368d-805c-f1c325e94e9f'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '157d22b2-1022-3354-b07a-dbe6789f87ca'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, v_d, v_owner, 'owner', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:521:prj:03:as:owner'
   where not exists (select 1 from proj.assignments x where x.id = '157d22b2-1022-3354-b07a-dbe6789f87ca'::uuid) and v_assign and v_owner is not null and exists (select 1 from proj.projects y where y.id = '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select 'a2f614be-6f64-3943-acce-798c9e23d9be'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, v_d, v_reviewer, 'reviewer', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:521:prj:03:as:reviewer'
   where not exists (select 1 from proj.assignments x where x.id = 'a2f614be-6f64-3943-acce-798c9e23d9be'::uuid) and v_assign and v_reviewer is not null and exists (select 1 from proj.projects y where y.id = '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select 'd7cfa468-e409-3cce-88ac-82b6c420832d'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_owner, 'owner', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:as:owner'
   where not exists (select 1 from proj.assignments x where x.id = 'd7cfa468-e409-3cce-88ac-82b6c420832d'::uuid) and v_assign and v_owner is not null and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '711932e1-4a8f-31b0-8db6-450b242b9e6c'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, v_d, v_reviewer, 'reviewer', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:as:reviewer'
   where not exists (select 1 from proj.assignments x where x.id = '711932e1-4a8f-31b0-8db6-450b242b9e6c'::uuid) and v_assign and v_reviewer is not null and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);

  -- Legs and milestones are written by the spine from the template; tag them as demo rows of their demo project.
  update proj.legs l set source_system = 'demo', source_record_id = 'demo:521:leg:' || l.project_id::text || ':' || l.key
   where l.project_id in ('ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, '22fb13a2-9d1f-368d-805c-f1c325e94e9f'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid) and l.source_system is distinct from 'demo';
  update proj.milestones m set source_system = 'demo', source_record_id = 'demo:521:milestone:' || m.project_id::text || ':' || coalesce(m.unit_id::text, 'project') || ':' || m.code
   where m.project_id in ('ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, '22fb13a2-9d1f-368d-805c-f1c325e94e9f'::uuid, '17e9eb08-ddd7-34ba-8ab2-4d519560e0a0'::uuid, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid) and m.source_system is distinct from 'demo';

  -- Produce and buyers: buyers, lots in draft and checked states (none published unless serp.demo_with_public = on), enquiries with matches.
  insert into mkt.buyers (id, district_id, name, buyer_type, place, contact_email, website, notes, source_system, source_record_id)
  select 'f8884c7b-0d33-33d7-a1be-c2f1978bb51b'::uuid, v_d, 'Demo buyer 01 — sample traders', 'trader', 'Sample place (demo)', 'demo.buyer01@example.com', null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:buyer:01'
   where not exists (select 1 from mkt.buyers x where x.id = 'f8884c7b-0d33-33d7-a1be-c2f1978bb51b'::uuid) and not exists (select 1 from mkt.buyers y where y.district_id = v_d and lower(btrim(y.name)) = lower('Demo buyer 01 — sample traders') and y.deleted_at is null);
  insert into mkt.buyers (id, district_id, name, buyer_type, place, contact_email, website, notes, source_system, source_record_id)
  select '53d964b9-34a0-3876-aead-8dd9fdd3e086'::uuid, v_d, 'Demo buyer 02 — sample processors', 'processor', 'Sample place (demo)', 'demo.buyer02@example.com', null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:buyer:02'
   where not exists (select 1 from mkt.buyers x where x.id = '53d964b9-34a0-3876-aead-8dd9fdd3e086'::uuid) and not exists (select 1 from mkt.buyers y where y.district_id = v_d and lower(btrim(y.name)) = lower('Demo buyer 02 — sample processors') and y.deleted_at is null);
  insert into mkt.buyers (id, district_id, name, buyer_type, place, contact_email, website, notes, source_system, source_record_id)
  select '555eec69-e2ec-3ac2-ab34-639001d17d89'::uuid, v_d, 'Demo buyer 03 — sample retail chain', 'retailer', 'Sample place (demo)', 'demo.buyer03@example.com', null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:buyer:03'
   where not exists (select 1 from mkt.buyers x where x.id = '555eec69-e2ec-3ac2-ab34-639001d17d89'::uuid) and not exists (select 1 from mkt.buyers y where y.district_id = v_d and lower(btrim(y.name)) = lower('Demo buyer 03 — sample retail chain') and y.deleted_at is null);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, trust_level, source_system, source_record_id)
  select '2c6fd394-6a4a-3141-8b33-e4be6f7fa12b'::uuid, v_d, v_m[1], v_ck[1], v_c[1], case when v_ck[1] = 'service' then null else 'expected' end, case when v_ck[1] <> 'service' and 'expected' = 'expected' then 40 end, case when v_ck[1] <> 'service' and 'expected' = 'expected' then 60 end, case when v_ck[1] <> 'service' and 'expected' = 'stock' then 60 end, case when v_ck[1] = 'service' then 'Sample capacity (demo)' end, 'Demo variety A (sample)', '{1,2,3}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration', 'draft', null, null, 'reported', 'demo', 'demo:521:mkt:lot:01'
   where not exists (select 1 from mkt.lots x where x.id = '2c6fd394-6a4a-3141-8b33-e4be6f7fa12b'::uuid) and v_c[1] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select 'da8ba0ba-f898-362b-a003-0621aa590ceb'::uuid, '2c6fd394-6a4a-3141-8b33-e4be6f7fa12b'::uuid, '1800e687-8582-33cf-a581-1fd72d679423'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:lot:01:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = 'da8ba0ba-f898-362b-a003-0621aa590ceb'::uuid) and exists (select 1 from mkt.lots y where y.id = '2c6fd394-6a4a-3141-8b33-e4be6f7fa12b'::uuid);
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '6d458462-a00f-34e3-8cac-807a24966f82'::uuid, '2c6fd394-6a4a-3141-8b33-e4be6f7fa12b'::uuid, 'd6a9f0c1-4938-3554-b99c-184b105037b4'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:lot:01:producer:02'
   where not exists (select 1 from mkt.lot_producers x where x.id = '6d458462-a00f-34e3-8cac-807a24966f82'::uuid) and exists (select 1 from mkt.lots y where y.id = '2c6fd394-6a4a-3141-8b33-e4be6f7fa12b'::uuid);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, trust_level, source_system, source_record_id)
  select 'acbe7b22-0de8-3d98-b4a3-d5ece427a253'::uuid, v_d, v_m[1], v_ck[2], v_c[2], case when v_ck[2] = 'service' then null else 'stock' end, case when v_ck[2] <> 'service' and 'stock' = 'expected' then 0 end, case when v_ck[2] <> 'service' and 'stock' = 'expected' then 12 end, case when v_ck[2] <> 'service' and 'stock' = 'stock' then 12 end, case when v_ck[2] = 'service' then 'Sample capacity (demo)' end, 'Demo variety B (sample)', '{11,12,1,2}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration', 'draft', now(), 'Sample check (demo)', 'verified', 'demo', 'demo:521:mkt:lot:02'
   where not exists (select 1 from mkt.lots x where x.id = 'acbe7b22-0de8-3d98-b4a3-d5ece427a253'::uuid) and v_c[2] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '42346311-f661-3506-a7bc-633f602dbf12'::uuid, 'acbe7b22-0de8-3d98-b4a3-d5ece427a253'::uuid, 'b4a8be7d-9260-329d-a5a4-d6d909345a44'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:lot:02:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = '42346311-f661-3506-a7bc-633f602dbf12'::uuid) and exists (select 1 from mkt.lots y where y.id = 'acbe7b22-0de8-3d98-b4a3-d5ece427a253'::uuid);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, trust_level, source_system, source_record_id)
  select 'fc85b182-60e9-3a23-bdbf-1b691d2266a9'::uuid, v_d, v_m[2], v_ck[3], v_c[3], case when v_ck[3] = 'service' then null else 'expected' end, case when v_ck[3] <> 'service' and 'expected' = 'expected' then 5 end, case when v_ck[3] <> 'service' and 'expected' = 'expected' then 8 end, case when v_ck[3] <> 'service' and 'expected' = 'stock' then 8 end, case when v_ck[3] = 'service' then 'Sample capacity (demo)' end, 'Demo variety C (sample)', '{3,4,5}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration', 'draft', null, null, 'reported', 'demo', 'demo:521:mkt:lot:03'
   where not exists (select 1 from mkt.lots x where x.id = 'fc85b182-60e9-3a23-bdbf-1b691d2266a9'::uuid) and v_c[3] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '46bd484b-9c22-33f2-9b90-e2d5ce0e4d2d'::uuid, 'fc85b182-60e9-3a23-bdbf-1b691d2266a9'::uuid, '16a760a6-e796-307c-ac94-6b876dcefab1'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:lot:03:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = '46bd484b-9c22-33f2-9b90-e2d5ce0e4d2d'::uuid) and exists (select 1 from mkt.lots y where y.id = 'fc85b182-60e9-3a23-bdbf-1b691d2266a9'::uuid);
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '5f280fd9-f209-373b-8648-56f609f46368'::uuid, 'fc85b182-60e9-3a23-bdbf-1b691d2266a9'::uuid, '340d09e3-9897-3fa3-97a1-4966f68635ba'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:lot:03:producer:02'
   where not exists (select 1 from mkt.lot_producers x where x.id = '5f280fd9-f209-373b-8648-56f609f46368'::uuid) and exists (select 1 from mkt.lots y where y.id = 'fc85b182-60e9-3a23-bdbf-1b691d2266a9'::uuid);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, trust_level, source_system, source_record_id)
  select 'd7425e20-9209-31ce-ac29-5fa132a8eec9'::uuid, v_d, v_m[1], v_ck[1], v_c[1], case when v_ck[1] = 'service' then null else 'stock' end, case when v_ck[1] <> 'service' and 'stock' = 'expected' then 0 end, case when v_ck[1] <> 'service' and 'stock' = 'expected' then 20 end, case when v_ck[1] <> 'service' and 'stock' = 'stock' then 20 end, case when v_ck[1] = 'service' then 'Sample capacity (demo)' end, 'Demo variety D (sample)', '{11,12}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration', 'draft', now(), 'Sample check (demo)', 'verified', 'demo', 'demo:521:mkt:lot:04'
   where not exists (select 1 from mkt.lots x where x.id = 'd7425e20-9209-31ce-ac29-5fa132a8eec9'::uuid) and v_c[1] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '43b22f3f-0c2b-38ed-beec-e1d570704706'::uuid, 'd7425e20-9209-31ce-ac29-5fa132a8eec9'::uuid, '33eb1419-eb4c-321e-9222-f3e86fe77744'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:lot:04:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = '43b22f3f-0c2b-38ed-beec-e1d570704706'::uuid) and exists (select 1 from mkt.lots y where y.id = 'd7425e20-9209-31ce-ac29-5fa132a8eec9'::uuid);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, published_at, trust_level, source_system, source_record_id)
  select '37fb41d8-82fb-3c10-bd94-74532f17a0a3'::uuid, v_d, v_m[1], v_ck[2], v_c[2], case when v_ck[2] = 'service' then null else 'stock' end, case when v_ck[2] <> 'service' and 'stock' = 'expected' then 0 end, case when v_ck[2] <> 'service' and 'stock' = 'expected' then 10 end, case when v_ck[2] <> 'service' and 'stock' = 'stock' then 10 end, case when v_ck[2] = 'service' then 'Sample capacity (demo)' end, 'Sample lot (demo)', '{1,2,3,4,5,6,7,8,9,10,11,12}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration. Published only because the demo pack was loaded with --with-public.', 'published', now(), 'Sample check (demo)', now(), 'published', 'demo', 'demo:521:mkt:lot:public'
   where not exists (select 1 from mkt.lots x where x.id = '37fb41d8-82fb-3c10-bd94-74532f17a0a3'::uuid) and v_public and v_c[2] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '59fa670e-5486-3f65-96b3-f24f1021b6e8'::uuid, '37fb41d8-82fb-3c10-bd94-74532f17a0a3'::uuid, 'b4a8be7d-9260-329d-a5a4-d6d909345a44'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:lot:public:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = '59fa670e-5486-3f65-96b3-f24f1021b6e8'::uuid) and exists (select 1 from mkt.lots y where y.id = '37fb41d8-82fb-3c10-bd94-74532f17a0a3'::uuid);
  insert into mkt.enquiries (id, district_id, lot_id, commodity_id, buyer_id, organisation, buyer_type, contact_name, contact_email, channel, received_on, quantity_t, delivery_place, preferred_from, preferred_to, quality_requirements, consent_at, buyer_checked_at, buyer_check_note, stage, introduced_at, notes, source_system, source_record_id)
  select 'bc08d25c-2418-3537-a066-c02043c055c4'::uuid, v_d, '2c6fd394-6a4a-3141-8b33-e4be6f7fa12b'::uuid, (select y.commodity_id from mkt.lots y where y.id = '2c6fd394-6a4a-3141-8b33-e4be6f7fa12b'::uuid), 'f8884c7b-0d33-33d7-a1be-c2f1978bb51b'::uuid, 'Demo buyer 01 — sample traders', 'trader', 'Sample contact (demo)', 'demo.buyer01@example.com', 'email', (v_today - 5), 20, 'Sample delivery place (demo)', (v_today - -15), (v_today - -60), 'Sample quality requirement (demo)', (((v_today - 5)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), null, null, 'enquiry', null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:enq:01'
   where not exists (select 1 from mkt.enquiries x where x.id = 'bc08d25c-2418-3537-a066-c02043c055c4'::uuid) and exists (select 1 from mkt.lots y where y.id = '2c6fd394-6a4a-3141-8b33-e4be6f7fa12b'::uuid);
  insert into mkt.enquiries (id, district_id, lot_id, commodity_id, buyer_id, organisation, buyer_type, contact_name, contact_email, channel, received_on, quantity_t, delivery_place, preferred_from, preferred_to, quality_requirements, consent_at, buyer_checked_at, buyer_check_note, stage, introduced_at, notes, source_system, source_record_id)
  select '1d678452-02ac-342e-addf-814c1f547cf5'::uuid, v_d, 'acbe7b22-0de8-3d98-b4a3-d5ece427a253'::uuid, (select y.commodity_id from mkt.lots y where y.id = 'acbe7b22-0de8-3d98-b4a3-d5ece427a253'::uuid), '53d964b9-34a0-3876-aead-8dd9fdd3e086'::uuid, 'Demo buyer 02 — sample processors', 'processor', 'Sample contact (demo)', 'demo.buyer02@example.com', 'phone', (v_today - 12), 12, 'Sample delivery place (demo)', (v_today - -15), (v_today - -60), 'Sample quality requirement (demo)', (((v_today - 12)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), (((v_today - 11)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'Sample call-back check (demo)', 'matched', null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:enq:02'
   where not exists (select 1 from mkt.enquiries x where x.id = '1d678452-02ac-342e-addf-814c1f547cf5'::uuid) and exists (select 1 from mkt.lots y where y.id = 'acbe7b22-0de8-3d98-b4a3-d5ece427a253'::uuid);
  insert into mkt.lot_matches (id, enquiry_id, lot_id, institution_id, district_id, qty_t, note, source_system, source_record_id)
  select '69d5003e-21ea-3cd5-aa3c-5f36c27223df'::uuid, '1d678452-02ac-342e-addf-814c1f547cf5'::uuid, 'acbe7b22-0de8-3d98-b4a3-d5ece427a253'::uuid, 'b4a8be7d-9260-329d-a5a4-d6d909345a44'::uuid, v_d, 8, 'Sample data for demonstration', 'demo', 'demo:521:mkt:enq:02:match:01'
   where not exists (select 1 from mkt.lot_matches x where x.id = '69d5003e-21ea-3cd5-aa3c-5f36c27223df'::uuid) and exists (select 1 from mkt.enquiries y where y.id = '1d678452-02ac-342e-addf-814c1f547cf5'::uuid);
  insert into mkt.lot_matches (id, enquiry_id, lot_id, institution_id, district_id, qty_t, note, source_system, source_record_id)
  select '567a43dd-7583-384f-b499-b40ac89c69ca'::uuid, '1d678452-02ac-342e-addf-814c1f547cf5'::uuid, 'acbe7b22-0de8-3d98-b4a3-d5ece427a253'::uuid, '8162e31f-124b-3574-8a71-399c9bf22071'::uuid, v_d, 4, 'Sample data for demonstration', 'demo', 'demo:521:mkt:enq:02:match:02'
   where not exists (select 1 from mkt.lot_matches x where x.id = '567a43dd-7583-384f-b499-b40ac89c69ca'::uuid) and exists (select 1 from mkt.enquiries y where y.id = '1d678452-02ac-342e-addf-814c1f547cf5'::uuid);
  insert into mkt.enquiries (id, district_id, lot_id, commodity_id, buyer_id, organisation, buyer_type, contact_name, contact_email, channel, received_on, quantity_t, delivery_place, preferred_from, preferred_to, quality_requirements, consent_at, buyer_checked_at, buyer_check_note, stage, introduced_at, notes, source_system, source_record_id)
  select '1ef8f354-42a8-3533-865c-d7133a8754cd'::uuid, v_d, 'd7425e20-9209-31ce-ac29-5fa132a8eec9'::uuid, (select y.commodity_id from mkt.lots y where y.id = 'd7425e20-9209-31ce-ac29-5fa132a8eec9'::uuid), '555eec69-e2ec-3ac2-ab34-639001d17d89'::uuid, 'Demo buyer 03 — sample retail chain', 'retailer', 'Sample contact (demo)', 'demo.buyer03@example.com', 'letter', (v_today - 20), 15, 'Sample delivery place (demo)', (v_today - -15), (v_today - -60), 'Sample quality requirement (demo)', (((v_today - 20)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), (((v_today - 19)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'Sample call-back check (demo)', 'introduced', (((v_today - 17)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'Sample data for demonstration', 'demo', 'demo:521:mkt:enq:03'
   where not exists (select 1 from mkt.enquiries x where x.id = '1ef8f354-42a8-3533-865c-d7133a8754cd'::uuid) and exists (select 1 from mkt.lots y where y.id = 'd7425e20-9209-31ce-ac29-5fa132a8eec9'::uuid);
  insert into mkt.lot_matches (id, enquiry_id, lot_id, institution_id, district_id, qty_t, note, source_system, source_record_id)
  select '42727fe5-c004-36fe-a858-d3d45870d989'::uuid, '1ef8f354-42a8-3533-865c-d7133a8754cd'::uuid, 'd7425e20-9209-31ce-ac29-5fa132a8eec9'::uuid, '33eb1419-eb4c-321e-9222-f3e86fe77744'::uuid, v_d, 15, 'Sample data for demonstration', 'demo', 'demo:521:mkt:enq:03:match:01'
   where not exists (select 1 from mkt.lot_matches x where x.id = '42727fe5-c004-36fe-a858-d3d45870d989'::uuid) and exists (select 1 from mkt.enquiries y where y.id = '1ef8f354-42a8-3533-865c-d7133a8754cd'::uuid);

  -- Data Exchange: one committed demo batch (SHG register) in the history. Its rows point at demo SHGs with target_row_version -1,

  -- so the import rollback refuses it ("records changed"); the demo pack is removed with remove.sql, not by rollback.
  insert into exchange.import_batches (id, district_id, template_code, external_system, file_name, file_kind, file_sha256, file_bytes, sheet_name, headers, mapping, status, row_count, counts, source_system, source_record_id)
  select '26a97b1a-9fcd-3497-8881-f41ad86635f8'::uuid, v_d, 'inst.shg', 'district_register', 'demo-sample-shg-register-521.csv', 'csv', '216dac09c0c70361cb1dea139d14601b9e0f90560c25578b0cc83e964afe46ac', 1024, null, '["SHG code","SHG name","Village","Members","Members as of"]'::jsonb, '{"official_code":"SHG code","name_en":"SHG name","village":"Village","members_count":"Members","members_as_of":"Members as of"}'::jsonb, 'uploaded', 6, '{}'::jsonb, 'demo', 'demo:521:exchange:batch:01'
   where not exists (select 1 from exchange.import_batches x where x.id = '26a97b1a-9fcd-3497-8881-f41ad86635f8'::uuid) and exists (select 1 from exchange.templates t where t.code = 'inst.shg' and t.record_status = 'active') and exists (select 1 from exchange.external_systems s where s.code = 'district_register' and s.record_status = 'active');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '19da04da-efba-316e-bb4d-beb2aaf7b2f2'::uuid, '26a97b1a-9fcd-3497-8881-f41ad86635f8'::uuid, v_d, v_v[1], 1, '{"SHG code":"DEMO-521-SHG-001","SHG name":"Demo SHG 001 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-521-SHG-001","name_en":"Demo SHG 001 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', '1800e687-8582-33cf-a581-1fd72d679423'::uuid, -1, 'demo', 'demo:521:exchange:batch:01:row:001'
   where not exists (select 1 from exchange.import_rows x where x.id = '19da04da-efba-316e-bb4d-beb2aaf7b2f2'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '26a97b1a-9fcd-3497-8881-f41ad86635f8'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select 'd3a02263-2e1f-338f-a6fd-449e62a7f9a1'::uuid, '26a97b1a-9fcd-3497-8881-f41ad86635f8'::uuid, v_d, v_v[1], 2, '{"SHG code":"DEMO-521-SHG-002","SHG name":"Demo SHG 002 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-521-SHG-002","name_en":"Demo SHG 002 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', 'a15cd27f-a7e4-3b57-aba5-70da12b449d1'::uuid, -1, 'demo', 'demo:521:exchange:batch:01:row:002'
   where not exists (select 1 from exchange.import_rows x where x.id = 'd3a02263-2e1f-338f-a6fd-449e62a7f9a1'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '26a97b1a-9fcd-3497-8881-f41ad86635f8'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select 'da090079-abbf-33d9-9a95-19f0e68c208e'::uuid, '26a97b1a-9fcd-3497-8881-f41ad86635f8'::uuid, v_d, v_v[1], 3, '{"SHG code":"DEMO-521-SHG-003","SHG name":"Demo SHG 003 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-521-SHG-003","name_en":"Demo SHG 003 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', 'd6a9f0c1-4938-3554-b99c-184b105037b4'::uuid, -1, 'demo', 'demo:521:exchange:batch:01:row:003'
   where not exists (select 1 from exchange.import_rows x where x.id = 'da090079-abbf-33d9-9a95-19f0e68c208e'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '26a97b1a-9fcd-3497-8881-f41ad86635f8'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '9a29e42b-3c39-3443-84d2-6e551b658654'::uuid, '26a97b1a-9fcd-3497-8881-f41ad86635f8'::uuid, v_d, v_v[1], 4, '{"SHG code":"DEMO-521-SHG-004","SHG name":"Demo SHG 004 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-521-SHG-004","name_en":"Demo SHG 004 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', 'a861aafc-0d91-3dc6-8fd1-7c6ec50552a8'::uuid, -1, 'demo', 'demo:521:exchange:batch:01:row:004'
   where not exists (select 1 from exchange.import_rows x where x.id = '9a29e42b-3c39-3443-84d2-6e551b658654'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '26a97b1a-9fcd-3497-8881-f41ad86635f8'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '7c4e7ee4-5ec4-3ec5-b3bc-7d8875d2caaa'::uuid, '26a97b1a-9fcd-3497-8881-f41ad86635f8'::uuid, v_d, v_v[3], 5, '{"SHG code":"DEMO-521-SHG-005","SHG name":"Demo SHG 005 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-521-SHG-005","name_en":"Demo SHG 005 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', '45c7ce61-5f58-321f-8584-1d1243249d88'::uuid, -1, 'demo', 'demo:521:exchange:batch:01:row:005'
   where not exists (select 1 from exchange.import_rows x where x.id = '7c4e7ee4-5ec4-3ec5-b3bc-7d8875d2caaa'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '26a97b1a-9fcd-3497-8881-f41ad86635f8'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select 'e5623266-150e-32cf-b2b3-8b4a5f2b66e0'::uuid, '26a97b1a-9fcd-3497-8881-f41ad86635f8'::uuid, v_d, v_v[3], 6, '{"SHG code":"DEMO-521-SHG-006","SHG name":"Demo SHG 006 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-521-SHG-006","name_en":"Demo SHG 006 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', '16a760a6-e796-307c-ac94-6b876dcefab1'::uuid, -1, 'demo', 'demo:521:exchange:batch:01:row:006'
   where not exists (select 1 from exchange.import_rows x where x.id = 'e5623266-150e-32cf-b2b3-8b4a5f2b66e0'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '26a97b1a-9fcd-3497-8881-f41ad86635f8'::uuid and y.status = 'uploaded');
  update exchange.import_batches set status = 'validated', counts = '{"insert": 6}'::jsonb where id = '26a97b1a-9fcd-3497-8881-f41ad86635f8'::uuid and status = 'uploaded';
  update exchange.import_batches set status = 'committed', counts = '{"insert": 6, "inserted": 6, "updated": 0, "skipped": 0}'::jsonb where id = '26a97b1a-9fcd-3497-8881-f41ad86635f8'::uuid and status = 'validated';

  -- Tasks (work.*): owners and watchers are people who already hold a role in the district (by permission), else the permission group.
  if not v_assign then
    raise notice 'demo: tasks of district % are owned by permission groups (no person, no watcher, escalations without a target); serp.demo_assign_staff is off', v_dcode;
  elsif v_p_lead is null or v_p_field is null or v_p_head is null or v_p_crp is null or v_p_author is null then
    raise notice 'demo: district % has no holder for some task owners (lead %, field %, head %, field staff %, report sender %); those tasks are owned by the permission group',
      v_dcode, v_p_lead is not null, v_p_field is not null, v_p_head is not null, v_p_crp is not null, v_p_author is not null;
  end if;

  -- Two "Demo template (sample)" templates, DISABLED: an enabled one would make the daily job (pg_cron work-run-due) create untagged tasks for real staff (#412).
  insert into work.task_templates (id, district_id, geo_unit_id, code, title_en, title_te, description_en, description_te, recurrence, lead_days, owner_rule, form_key, priority, reminder_before_days, enabled, valid_from, valid_to, is_example, note_en, source_system, source_record_id)
  select '38e5d751-8eb3-3193-b4df-969683a0c532'::uuid, v_d, v_m[1], 'demo.monthly_visit_sample', 'Demo template (sample): monthly SHG visit note', 'డెమో టెంప్లేట్ (నమూనా): నెలవారీ SHG సందర్శన నోట్', 'Sample data for demonstration: a configuration example of the demo pack, kept switched off.', null, '{"freq":"monthly","day":25}'::jsonb, 10, '{"kind":"each_holder","permission":"field.report.create"}'::jsonb, 'field.visit_note_sample', 'normal', null, false, null, null, false, 'Sample data for demonstration (demo pack). Not an official reporting calendar.', 'demo', 'demo:521:task:template:01'
   where not exists (select 1 from work.task_templates x where x.id = '38e5d751-8eb3-3193-b4df-969683a0c532'::uuid) and not exists (select 1 from work.task_templates y where y.district_id = v_d and y.code = 'demo.monthly_visit_sample' and y.deleted_at is null);
  insert into work.task_templates (id, district_id, geo_unit_id, code, title_en, title_te, description_en, description_te, recurrence, lead_days, owner_rule, form_key, priority, reminder_before_days, enabled, valid_from, valid_to, is_example, note_en, source_system, source_record_id)
  select 'da843713-a718-3b0a-a582-a1842b3b80a7'::uuid, v_d, v_root, 'demo.weekly_review_sample', 'Demo template (sample): weekly review of sent reports', 'డెమో టెంప్లేట్ (నమూనా): పంపిన నివేదికల వారపు సమీక్ష', 'Sample data for demonstration: a configuration example of the demo pack, kept switched off.', null, '{"freq":"weekly","weekday":5}'::jsonb, 3, '{"kind":"group","permission":"field.report.verify"}'::jsonb, null, 'normal', null, false, null, null, false, 'Sample data for demonstration (demo pack). Not an official reporting calendar.', 'demo', 'demo:521:task:template:02'
   where not exists (select 1 from work.task_templates x where x.id = 'da843713-a718-3b0a-a582-a1842b3b80a7'::uuid) and not exists (select 1 from work.task_templates y where y.district_id = v_d and y.code = 'demo.weekly_review_sample' and y.deleted_at is null);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '0323970d-7312-3181-8297-a011f69c35b2'::uuid, v_d, v_root, 'manual', null, null, 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid, 'Check the installation of the demo processing unit (sample)', 'డెమో ప్రాసెసింగ్ యూనిట్ ఏర్పాటు తనిఖీ (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_lead end, case when v_assign and v_p_lead is not null then null else 'work.escalation.receive' end, (v_today + 0), null, 'high', 'open', null, null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:521:task:01'
   where not exists (select 1 from work.tasks x where x.id = '0323970d-7312-3181-8297-a011f69c35b2'::uuid) and exists (select 1 from proj.projects y where y.id = 'ede96a17-4f06-3158-8382-a1e72754c31e'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '4df58966-1a64-39e9-b1fe-2b100e744256'::uuid, v_d, v_root, 'manual', null, null, 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid, 'Follow up the demo enterprise credit applications (sample)', 'డెమో సంస్థల రుణ దరఖాస్తుల పర్యవేక్షణ (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_lead end, case when v_assign and v_p_lead is not null then null else 'work.escalation.receive' end, (v_today + 3), null, 'normal', 'in_progress', null, null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:521:task:02'
   where not exists (select 1 from work.tasks x where x.id = '4df58966-1a64-39e9-b1fe-2b100e744256'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-32fc-b9b0-29eddcb19fd1'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select 'ee2a3483-6583-3892-906b-7c195e1c6d31'::uuid, v_d, v_root, 'manual', null, null, null, 'Reconcile the demo fund release (sample)', 'డెమో నిధుల విడుదల సరిపోల్చడం (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_lead end, case when v_assign and v_p_lead is not null then null else 'work.escalation.receive' end, (v_today + 5), null, 'normal', 'blocked', 'Waiting for a sample statement from the bank (demo).', null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:521:task:03'
   where not exists (select 1 from work.tasks x where x.id = 'ee2a3483-6583-3892-906b-7c195e1c6d31'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '78bce87d-f771-3a75-b840-62577b20165a'::uuid, v_d, v_root, 'manual', null, null, null, 'Send the demo monthly progress note (sample)', 'డెమో నెలవారీ పురోగతి నోట్ పంపడం (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_lead end, case when v_assign and v_p_lead is not null then null else 'work.escalation.receive' end, (v_today + -4), null, 'high', 'open', null, null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:521:task:04'
   where not exists (select 1 from work.tasks x where x.id = '78bce87d-f771-3a75-b840-62577b20165a'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '9bcb150b-e0c4-3aad-824f-59850ddee630'::uuid, v_d, v_root, 'manual', null, null, null, 'Share the demo meeting minutes (sample)', 'డెమో సమావేశ వివరాలు పంచుకోవడం (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_lead end, case when v_assign and v_p_lead is not null then null else 'work.escalation.receive' end, (v_today + -3), null, 'normal', 'done', null, 'Done (sample).', '[]'::jsonb, null, null, (((v_today - 2)::timestamp + interval '16 hours') at time zone 'Asia/Kolkata'), null, 'inactive', 'demo', 'demo:521:task:05'
   where not exists (select 1 from work.tasks x where x.id = '9bcb150b-e0c4-3aad-824f-59850ddee630'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '86853cd2-0a5b-343d-a8d4-f2c337ed5438'::uuid, v_d, v_root, 'manual', null, null, null, 'Collect the demo attendance sheet (sample)', 'డెమో హాజరు పట్టిక సేకరణ (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_lead end, case when v_assign and v_p_lead is not null then null else 'work.escalation.receive' end, (v_today + 2), null, 'normal', 'cancelled', null, 'Cancelled: a duplicate sample task (demo).', '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:521:task:06'
   where not exists (select 1 from work.tasks x where x.id = '86853cd2-0a5b-343d-a8d4-f2c337ed5438'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid, v_d, v_p_field_unit, 'manual', null, null, null, 'Verify the demo SHG grading list (sample)', 'డెమో SHG గ్రేడింగ్ జాబితా ధృవీకరణ (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_field end, case when v_assign and v_p_field is not null then null else 'work.escalation.receive' end, (v_today + -2), null, 'normal', 'open', null, null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:521:task:07'
   where not exists (select 1 from work.tasks x where x.id = 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '57438be7-1309-3291-bcd9-a890eec90c12'::uuid, v_d, v_p_field_unit, 'manual', null, null, null, 'Plan the demo village visits for the week (sample)', 'ఈ వారం డెమో గ్రామ సందర్శనల ప్రణాళిక (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_field end, case when v_assign and v_p_field is not null then null else 'work.escalation.receive' end, (v_today + 0), null, 'normal', 'in_progress', null, null, '[{"text":"Sample step one (demo)","done":true},{"text":"Sample step two (demo)","done":false}]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:521:task:08'
   where not exists (select 1 from work.tasks x where x.id = '57438be7-1309-3291-bcd9-a890eec90c12'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '4062a586-a024-36a2-a37c-97b236c1c555'::uuid, v_d, v_p_field_unit, 'manual', null, null, null, 'Review the demo VO books of accounts (sample)', 'డెమో VO ఖాతా పుస్తకాల సమీక్ష (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_field end, case when v_assign and v_p_field is not null then null else 'work.escalation.receive' end, (v_today + 6), null, 'normal', 'open', null, null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:521:task:09'
   where not exists (select 1 from work.tasks x where x.id = '4062a586-a024-36a2-a37c-97b236c1c555'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '3961ccd2-8af9-3986-9de9-8e7217fd02ae'::uuid, v_d, v_p_field_unit, 'manual', null, null, null, 'Hold the demo follow-up meeting (sample)', 'డెమో తదుపరి సమావేశం నిర్వహణ (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_field end, case when v_assign and v_p_field is not null then null else 'work.escalation.receive' end, (v_today + 20), null, 'normal', 'open', null, null, '[]'::jsonb, null, '57438be7-1309-3291-bcd9-a890eec90c12'::uuid, null, null, 'inactive', 'demo', 'demo:521:task:10'
   where not exists (select 1 from work.tasks x where x.id = '3961ccd2-8af9-3986-9de9-8e7217fd02ae'::uuid) and exists (select 1 from work.tasks y where y.id = '57438be7-1309-3291-bcd9-a890eec90c12'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '52bf7b0a-f58d-36b4-b665-093be0f5b6d2'::uuid, v_d, v_p_field_unit, 'manual', null, null, null, 'Hold the demo mandal review meeting (sample)', 'డెమో మండల సమీక్ష సమావేశం (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_field end, case when v_assign and v_p_field is not null then null else 'work.escalation.receive' end, (v_today + -9), null, 'normal', 'blocked', 'The sample hall is not available (demo).', null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:521:task:11'
   where not exists (select 1 from work.tasks x where x.id = '52bf7b0a-f58d-36b4-b665-093be0f5b6d2'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '4314dbf4-e9bc-3da3-b74f-1382489e613f'::uuid, v_d, v_root, 'manual', null, null, null, 'Approve the demo quarterly plan (sample)', 'డెమో త్రైమాసిక ప్రణాళిక ఆమోదం (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_head end, case when v_assign and v_p_head is not null then null else 'work.escalation.top' end, (v_today + 2), null, 'high', 'open', null, null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:521:task:12'
   where not exists (select 1 from work.tasks x where x.id = '4314dbf4-e9bc-3da3-b74f-1382489e613f'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select 'd86e6e48-68b8-3fed-9af0-30cfbc3cf20a'::uuid, v_d, v_p_crp_unit, 'manual', null, null, null, 'Send the demo field visit note (sample)', 'డెమో క్షేత్ర సందర్శన నోట్ పంపడం (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_crp end, case when v_assign and v_p_crp is not null then null else 'field.report.create' end, (v_today + 4), null, 'normal', 'open', null, null, '[]'::jsonb, 'field.visit_note_sample', null, null, null, 'inactive', 'demo', 'demo:521:task:13'
   where not exists (select 1 from work.tasks x where x.id = 'd86e6e48-68b8-3fed-9af0-30cfbc3cf20a'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '42606a96-ed5f-3423-a633-e7f6a0d3927f'::uuid, v_d, v_p_author_unit, 'manual', null, null, null, 'Send last month''s demo visit note (sample)', 'గత నెల డెమో సందర్శన నోట్ పంపడం (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_author end, case when v_assign and v_p_author is not null then null else 'field.report.create' end, (v_today + -5), null, 'normal', 'open', null, null, '[]'::jsonb, 'field.visit_note_sample', null, null, null, 'inactive', 'demo', 'demo:521:task:14'
   where not exists (select 1 from work.tasks x where x.id = '42606a96-ed5f-3423-a633-e7f6a0d3927f'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '0ba0ff78-575f-3752-91ee-f005ddf9ba2a'::uuid, v_d, v_p_crp_unit, 'manual', null, null, null, 'Collect the demo group meeting count (sample)', 'డెమో సంఘ సమావేశాల సంఖ్య సేకరణ (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_crp end, case when v_assign and v_p_crp is not null then null else 'field.report.create' end, (v_today + 0), null, 'normal', 'open', null, null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:521:task:15'
   where not exists (select 1 from work.tasks x where x.id = '0ba0ff78-575f-3752-91ee-f005ddf9ba2a'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select 'f26f1f7b-f196-3678-b670-7da53af8bf05'::uuid, v_d, v_p_author_unit, 'manual', null, null, null, 'Send the demo IFC monthly summary (sample)', 'డెమో IFC నెలవారీ సారాంశం పంపడం (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_author end, case when v_assign and v_p_author is not null then null else 'field.report.create' end, (v_today + 5), null, 'normal', 'open', null, null, '[]'::jsonb, 'field.ifc_summary_sample', null, null, null, 'inactive', 'demo', 'demo:521:task:16'
   where not exists (select 1 from work.tasks x where x.id = 'f26f1f7b-f196-3678-b670-7da53af8bf05'::uuid);

  -- A milestone task of a demo project (one open, planned milestone of the storage godown project), owned by its project owner: only with serp.demo_assign_staff = on.
  select m.id into v_ms_task from proj.milestones m
   where m.project_id = '22fb13a2-9d1f-368d-805c-f1c325e94e9f'::uuid and m.deleted_at is null and m.actual_on is null and m.planned_on is not null
   order by m.planned_on, m.code limit 1;
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, priority, status, record_status, source_system, source_record_id)
  select 'ec4e3cb9-82cb-39f2-a454-08a297fdaa1b'::uuid, v_d, coalesce((select m.geo_unit_id from proj.milestones m where m.id = v_ms_task), v_root), 'milestone', v_ms_task, null, '22fb13a2-9d1f-368d-805c-f1c325e94e9f'::uuid, (select m.name_en from proj.milestones m where m.id = v_ms_task), (select m.name_te from proj.milestones m where m.id = v_ms_task), 'Sample data for demonstration: the milestone of a demo project.', v_owner, null, (select m.planned_on from proj.milestones m where m.id = v_ms_task), 'normal', 'open', 'inactive', 'demo', 'demo:521:task:17'
   where not exists (select 1 from work.tasks x where x.id = 'ec4e3cb9-82cb-39f2-a454-08a297fdaa1b'::uuid) and v_assign and v_ms_task is not null and v_owner is not null and work.holds(v_owner, 'work.task.mine', v_d, null)
     and not exists (select 1 from work.tasks y where y.source_type = 'milestone' and y.source_id = v_ms_task and y.deleted_at is null);

  -- Watchers (people with My tasks in the district): only with serp.demo_assign_staff = on.
  insert into work.task_watchers (id, task_id, user_id, note, district_id, source_system, source_record_id)
  select '9a1dc8d8-3bdf-3062-b4b4-831f2c147500'::uuid, '0323970d-7312-3181-8297-a011f69c35b2'::uuid, v_p_head, 'Sample watcher (demo).', v_d, 'demo', 'demo:521:task:01:watcher:head'
   where not exists (select 1 from work.task_watchers x where x.id = '9a1dc8d8-3bdf-3062-b4b4-831f2c147500'::uuid) and v_assign and v_p_head is not null and work.holds(v_p_head, 'work.task.mine', v_d, null) and exists (select 1 from work.tasks y where y.id = '0323970d-7312-3181-8297-a011f69c35b2'::uuid)
     and not exists (select 1 from work.task_watchers y where y.task_id = '0323970d-7312-3181-8297-a011f69c35b2'::uuid and y.user_id = v_p_head and y.deleted_at is null);
  insert into work.task_watchers (id, task_id, user_id, note, district_id, source_system, source_record_id)
  select '6d0095cf-c75c-3d85-ae8a-dfa4969a5558'::uuid, '4062a586-a024-36a2-a37c-97b236c1c555'::uuid, v_p_lead, 'Sample watcher (demo).', v_d, 'demo', 'demo:521:task:09:watcher:lead'
   where not exists (select 1 from work.task_watchers x where x.id = '6d0095cf-c75c-3d85-ae8a-dfa4969a5558'::uuid) and v_assign and v_p_lead is not null and work.holds(v_p_lead, 'work.task.mine', v_d, null) and exists (select 1 from work.tasks y where y.id = '4062a586-a024-36a2-a37c-97b236c1c555'::uuid)
     and not exists (select 1 from work.task_watchers y where y.task_id = '4062a586-a024-36a2-a37c-97b236c1c555'::uuid and y.user_id = v_p_lead and y.deleted_at is null);
  insert into work.task_watchers (id, task_id, user_id, note, district_id, source_system, source_record_id)
  select '3f3b8499-10ac-3b48-b024-80dc1cc90fe4'::uuid, '4314dbf4-e9bc-3da3-b74f-1382489e613f'::uuid, v_p_lead, 'Sample watcher (demo).', v_d, 'demo', 'demo:521:task:12:watcher:lead'
   where not exists (select 1 from work.task_watchers x where x.id = '3f3b8499-10ac-3b48-b024-80dc1cc90fe4'::uuid) and v_assign and v_p_lead is not null and work.holds(v_p_lead, 'work.task.mine', v_d, null) and exists (select 1 from work.tasks y where y.id = '4314dbf4-e9bc-3da3-b74f-1382489e613f'::uuid)
     and not exists (select 1 from work.task_watchers y where y.task_id = '4314dbf4-e9bc-3da3-b74f-1382489e613f'::uuid and y.user_id = v_p_lead and y.deleted_at is null);
  insert into work.task_watchers (id, task_id, user_id, note, district_id, source_system, source_record_id)
  select '92996983-2dfa-3b54-8107-38388fb4baa4'::uuid, 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid, v_p_lead, 'Sample watcher (demo).', v_d, 'demo', 'demo:521:task:07:watcher:lead'
   where not exists (select 1 from work.task_watchers x where x.id = '92996983-2dfa-3b54-8107-38388fb4baa4'::uuid) and v_assign and v_p_lead is not null and work.holds(v_p_lead, 'work.task.mine', v_d, null) and exists (select 1 from work.tasks y where y.id = 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid)
     and not exists (select 1 from work.task_watchers y where y.task_id = 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid and y.user_id = v_p_lead and y.deleted_at is null);

  -- Reminders already sent (in-app, to the owner: the group by default) and escalations: without a target by default; with

  -- serp.demo_assign_staff = on to people of the district, one of them acknowledged.
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select 'c8c87072-661a-3ec4-a4a7-f149afea647e'::uuid, 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid, 'before', 2, (v_today - 4), 'inapp', null, null, null, v_d, 'demo', 'demo:521:task:07:reminder:before:2'
   where not exists (select 1 from work.task_reminders x where x.id = 'c8c87072-661a-3ec4-a4a7-f149afea647e'::uuid) and exists (select 1 from work.tasks y where y.id = 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid and y.offset_days = 2 and y.on_date = v_today - 4 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select 'f57b1f83-32d0-34cb-babb-c7998db7fe84'::uuid, 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid, 'before', 1, (v_today - 3), 'inapp', null, null, null, v_d, 'demo', 'demo:521:task:07:reminder:before:1'
   where not exists (select 1 from work.task_reminders x where x.id = 'f57b1f83-32d0-34cb-babb-c7998db7fe84'::uuid) and exists (select 1 from work.tasks y where y.id = 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid and y.offset_days = 1 and y.on_date = v_today - 3 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select '2b37b3ad-033f-3ace-93b6-d16ac3feb4b2'::uuid, 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid, 'due', 0, (v_today - 2), 'inapp', null, null, null, v_d, 'demo', 'demo:521:task:07:reminder:due:0'
   where not exists (select 1 from work.task_reminders x where x.id = '2b37b3ad-033f-3ace-93b6-d16ac3feb4b2'::uuid) and exists (select 1 from work.tasks y where y.id = 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid and y.offset_days = 0 and y.on_date = v_today - 2 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select '8e0beca1-ee26-3109-98dd-042133aae89d'::uuid, 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid, 'overdue', -1, (v_today - 1), 'inapp', null, null, null, v_d, 'demo', 'demo:521:task:07:reminder:overdue:-1'
   where not exists (select 1 from work.task_reminders x where x.id = '8e0beca1-ee26-3109-98dd-042133aae89d'::uuid) and exists (select 1 from work.tasks y where y.id = 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid and y.offset_days = -1 and y.on_date = v_today - 1 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select 'abe36ef2-836d-3fa9-a7c7-ef1220c9cde1'::uuid, 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid, 'overdue', -2, (v_today - 0), 'inapp', null, null, null, v_d, 'demo', 'demo:521:task:07:reminder:overdue:-2'
   where not exists (select 1 from work.task_reminders x where x.id = 'abe36ef2-836d-3fa9-a7c7-ef1220c9cde1'::uuid) and exists (select 1 from work.tasks y where y.id = 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid and y.offset_days = -2 and y.on_date = v_today - 0 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select 'a647c957-90c0-3373-a96a-3baf80868b9d'::uuid, '78bce87d-f771-3a75-b840-62577b20165a'::uuid, 'overdue', -3, (v_today - 1), 'inapp', null, null, null, v_d, 'demo', 'demo:521:task:04:reminder:overdue:-3'
   where not exists (select 1 from work.task_reminders x where x.id = 'a647c957-90c0-3373-a96a-3baf80868b9d'::uuid) and exists (select 1 from work.tasks y where y.id = '78bce87d-f771-3a75-b840-62577b20165a'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = '78bce87d-f771-3a75-b840-62577b20165a'::uuid and y.offset_days = -3 and y.on_date = v_today - 1 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select 'b720fe67-3f9c-3c54-8f30-e28669c7ac5b'::uuid, '78bce87d-f771-3a75-b840-62577b20165a'::uuid, 'overdue', -4, (v_today - 0), 'inapp', null, null, null, v_d, 'demo', 'demo:521:task:04:reminder:overdue:-4'
   where not exists (select 1 from work.task_reminders x where x.id = 'b720fe67-3f9c-3c54-8f30-e28669c7ac5b'::uuid) and exists (select 1 from work.tasks y where y.id = '78bce87d-f771-3a75-b840-62577b20165a'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = '78bce87d-f771-3a75-b840-62577b20165a'::uuid and y.offset_days = -4 and y.on_date = v_today - 0 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select '6b1bdcd8-2fca-3edf-bb59-f4b89f3bed29'::uuid, '0ba0ff78-575f-3752-91ee-f005ddf9ba2a'::uuid, 'before', 1, (v_today - 1), 'inapp', null, null, null, v_d, 'demo', 'demo:521:task:15:reminder:before:1'
   where not exists (select 1 from work.task_reminders x where x.id = '6b1bdcd8-2fca-3edf-bb59-f4b89f3bed29'::uuid) and exists (select 1 from work.tasks y where y.id = '0ba0ff78-575f-3752-91ee-f005ddf9ba2a'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = '0ba0ff78-575f-3752-91ee-f005ddf9ba2a'::uuid and y.offset_days = 1 and y.on_date = v_today - 1 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select '58974c65-c73c-3dee-a0c6-f2910fe28fa5'::uuid, '0ba0ff78-575f-3752-91ee-f005ddf9ba2a'::uuid, 'due', 0, (v_today - 0), 'inapp', null, null, null, v_d, 'demo', 'demo:521:task:15:reminder:due:0'
   where not exists (select 1 from work.task_reminders x where x.id = '58974c65-c73c-3dee-a0c6-f2910fe28fa5'::uuid) and exists (select 1 from work.tasks y where y.id = '0ba0ff78-575f-3752-91ee-f005ddf9ba2a'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = '0ba0ff78-575f-3752-91ee-f005ddf9ba2a'::uuid and y.offset_days = 0 and y.on_date = v_today - 0 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_escalations (id, task_id, level, on_date, reason, target_user_ids, escalated_by, note, acknowledged_by, acknowledged_at, ack_note, district_id, source_system, source_record_id)
  select 'cc7f1ec0-28df-3721-891c-f570e9739b3b'::uuid, '78bce87d-f771-3a75-b840-62577b20165a'::uuid, 1, (v_today - 3), 'overdue', case when v_assign then array_remove(array[v_p_head]::uuid[], null) else '{}'::uuid[] end, null, 'Sample escalation (demo).', case when v_assign and v_p_head = any (array_remove(array[v_p_head]::uuid[], null)) then v_p_head end, case when v_assign and v_p_head = any (array_remove(array[v_p_head]::uuid[], null)) then (((v_today - 2)::timestamp + interval '15 hours') at time zone 'Asia/Kolkata') end, case when v_assign and v_p_head = any (array_remove(array[v_p_head]::uuid[], null)) then 'Sample acknowledgement (demo): following up.' end, v_d, 'demo', 'demo:521:task:04:escalation:1'
   where not exists (select 1 from work.task_escalations x where x.id = 'cc7f1ec0-28df-3721-891c-f570e9739b3b'::uuid) and exists (select 1 from work.tasks y where y.id = '78bce87d-f771-3a75-b840-62577b20165a'::uuid)
     and not exists (select 1 from work.task_escalations y where y.task_id = '78bce87d-f771-3a75-b840-62577b20165a'::uuid and y.level = 1);
  insert into work.task_escalations (id, task_id, level, on_date, reason, target_user_ids, escalated_by, note, acknowledged_by, acknowledged_at, ack_note, district_id, source_system, source_record_id)
  select '21168190-094b-3f16-a073-1039cb4e4b5b'::uuid, 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid, 1, (v_today - 1), 'overdue', case when v_assign then array_remove(array[v_p_lead]::uuid[], null) else '{}'::uuid[] end, null, 'Sample escalation (demo).', null, null, null, v_d, 'demo', 'demo:521:task:07:escalation:1'
   where not exists (select 1 from work.task_escalations x where x.id = '21168190-094b-3f16-a073-1039cb4e4b5b'::uuid) and exists (select 1 from work.tasks y where y.id = 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid)
     and not exists (select 1 from work.task_escalations y where y.task_id = 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid and y.level = 1);
  insert into work.task_escalations (id, task_id, level, on_date, reason, target_user_ids, escalated_by, note, acknowledged_by, acknowledged_at, ack_note, district_id, source_system, source_record_id)
  select '9744052b-8a71-3f39-8243-26031e916159'::uuid, '52bf7b0a-f58d-36b4-b665-093be0f5b6d2'::uuid, 1, (v_today - 8), 'overdue', case when v_assign then array_remove(array[v_p_lead]::uuid[], null) else '{}'::uuid[] end, null, 'Sample escalation (demo).', null, null, null, v_d, 'demo', 'demo:521:task:11:escalation:1'
   where not exists (select 1 from work.task_escalations x where x.id = '9744052b-8a71-3f39-8243-26031e916159'::uuid) and exists (select 1 from work.tasks y where y.id = '52bf7b0a-f58d-36b4-b665-093be0f5b6d2'::uuid)
     and not exists (select 1 from work.task_escalations y where y.task_id = '52bf7b0a-f58d-36b4-b665-093be0f5b6d2'::uuid and y.level = 1);
  insert into work.task_escalations (id, task_id, level, on_date, reason, target_user_ids, escalated_by, note, acknowledged_by, acknowledged_at, ack_note, district_id, source_system, source_record_id)
  select 'b9bfd0cd-87bb-30b4-8828-6a3c77e5e163'::uuid, '52bf7b0a-f58d-36b4-b665-093be0f5b6d2'::uuid, 2, (v_today - 6), 'overdue', case when v_assign then array_remove(array[v_p_head]::uuid[], null) else '{}'::uuid[] end, null, 'Sample escalation (demo).', null, null, null, v_d, 'demo', 'demo:521:task:11:escalation:2'
   where not exists (select 1 from work.task_escalations x where x.id = 'b9bfd0cd-87bb-30b4-8828-6a3c77e5e163'::uuid) and exists (select 1 from work.tasks y where y.id = '52bf7b0a-f58d-36b4-b665-093be0f5b6d2'::uuid)
     and not exists (select 1 from work.task_escalations y where y.task_id = '52bf7b0a-f58d-36b4-b665-093be0f5b6d2'::uuid and y.level = 2);

  -- Field visits and reports on the two sample forms (#414). No GPS point (geo.geo_units keeps no centroid); no evidence file.
  if v_p_author is null or v_fv_note is null then
    raise notice 'demo: district % has no report sender holding field.report.create (or the sample form is missing): field reports skipped', v_dcode;
  end if;
  insert into field.visits (id, district_id, geo_unit_id, visitor_id, visited_on, purpose, subject_type, subject_id, notes, location_consent, location_precision, latitude, longitude, accuracy_m, task_id, source, client_uuid, source_system, source_record_id)
  select '14ae0f2c-76d2-3983-a80c-c47497f55922'::uuid, v_d, v_v[1], v_p_author, (v_pm + 4), 'monitoring', 'institution', '1800e687-8582-33cf-a581-1fd72d679423'::uuid, 'Sample data for demonstration (demo visit).', true, 'none', null, null, null, null, 'field_app', null, 'demo', 'demo:521:field:report:01:visit'
   where not exists (select 1 from field.visits x where x.id = '14ae0f2c-76d2-3983-a80c-c47497f55922'::uuid) and v_p_author is not null;
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select '5babba63-82c8-37e4-adb5-f233b7e8a2c2'::uuid, v_fv_note, 'field.visit_note_sample', (select v.version from config.form_versions v where v.id = v_fv_note), v_d, v_v[1], '{"meeting_held":true,"groups_met":2,"members_present":24,"savings_collected":3200,"topics":["savings_credit","bookkeeping"],"overall":"good","follow_up_needed":false,"note":"Sample data for demonstration (demo visit note)."}'::jsonb, 'final', null, null, null, 'demo', 'demo:521:field:report:01:answers:v1'
   where not exists (select 1 from data.form_submissions x where x.id = '5babba63-82c8-37e4-adb5-f233b7e8a2c2'::uuid) and v_p_author is not null and v_fv_note is not null and config.form_answer_errors(v_fv_note_def, '{"meeting_held":true,"groups_met":2,"members_present":24,"savings_collected":3200,"topics":["savings_credit","bookkeeping"],"overall":"good","follow_up_needed":false,"note":"Sample data for demonstration (demo visit note)."}'::jsonb, true) = '{}'::jsonb;
  insert into field.reports (id, district_id, geo_unit_id, kind, form_key, form_submission_id, version, reporter_id, subject_type, subject_id, period_start, period_end, status, visit_id, task_id, source, client_uuid, source_system, source_record_id)
  select '61cbf728-c6b8-3c43-8346-c4ac13b89dff'::uuid, v_d, v_v[1], 'field_report', 'field.visit_note_sample', '5babba63-82c8-37e4-adb5-f233b7e8a2c2'::uuid, 1, v_p_author, 'institution', '1800e687-8582-33cf-a581-1fd72d679423'::uuid, v_pm, v_pm_end, 'submitted', (select y.id from field.visits y where y.id = '14ae0f2c-76d2-3983-a80c-c47497f55922'::uuid), null, 'portal', null, 'demo', 'demo:521:field:report:01'
   where not exists (select 1 from field.reports x where x.id = '61cbf728-c6b8-3c43-8346-c4ac13b89dff'::uuid) and exists (select 1 from data.form_submissions y where y.id = '5babba63-82c8-37e4-adb5-f233b7e8a2c2'::uuid);
  update field.reports set status = 'accepted', review_note = null
   where id = '61cbf728-c6b8-3c43-8346-c4ac13b89dff'::uuid and status = 'submitted' and version = 1 and created_at = now();
  insert into field.visits (id, district_id, geo_unit_id, visitor_id, visited_on, purpose, subject_type, subject_id, notes, location_consent, location_precision, latitude, longitude, accuracy_m, task_id, source, client_uuid, source_system, source_record_id)
  select 'ce21280a-9b4f-339c-b9c2-57bcd673f336'::uuid, v_d, v_v[3], v_p_author, (v_pm + 9), 'handholding', 'institution', '45c7ce61-5f58-321f-8584-1d1243249d88'::uuid, 'Sample data for demonstration (demo visit).', true, 'none', null, null, null, null, 'field_app', null, 'demo', 'demo:521:field:report:02:visit'
   where not exists (select 1 from field.visits x where x.id = 'ce21280a-9b4f-339c-b9c2-57bcd673f336'::uuid) and v_p_author is not null;
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select '55019005-4771-35ea-a767-c6105ad78023'::uuid, v_fv_note, 'field.visit_note_sample', (select v.version from config.form_versions v where v.id = v_fv_note), v_d, v_v[3], ('{"meeting_held":true,"groups_met":1,"members_present":13,"savings_collected":1450.5,"topics":["livelihoods"],"overall":"needs_attention","follow_up_needed":true,"note":"Sample data for demonstration (demo visit note)."}'::jsonb || jsonb_build_object('follow_up_by', to_char(v_today + 10, 'YYYY-MM-DD'))), 'final', null, null, null, 'demo', 'demo:521:field:report:02:answers:v1'
   where not exists (select 1 from data.form_submissions x where x.id = '55019005-4771-35ea-a767-c6105ad78023'::uuid) and v_p_author is not null and v_fv_note is not null and config.form_answer_errors(v_fv_note_def, ('{"meeting_held":true,"groups_met":1,"members_present":13,"savings_collected":1450.5,"topics":["livelihoods"],"overall":"needs_attention","follow_up_needed":true,"note":"Sample data for demonstration (demo visit note)."}'::jsonb || jsonb_build_object('follow_up_by', to_char(v_today + 10, 'YYYY-MM-DD'))), true) = '{}'::jsonb;
  insert into field.reports (id, district_id, geo_unit_id, kind, form_key, form_submission_id, version, reporter_id, subject_type, subject_id, period_start, period_end, status, visit_id, task_id, source, client_uuid, source_system, source_record_id)
  select '42f06f14-a3a0-36fc-be4c-58db8433cc83'::uuid, v_d, v_v[3], 'field_report', 'field.visit_note_sample', '55019005-4771-35ea-a767-c6105ad78023'::uuid, 1, v_p_author, 'institution', '45c7ce61-5f58-321f-8584-1d1243249d88'::uuid, v_pm, v_pm_end, 'submitted', (select y.id from field.visits y where y.id = 'ce21280a-9b4f-339c-b9c2-57bcd673f336'::uuid), null, 'portal', null, 'demo', 'demo:521:field:report:02'
   where not exists (select 1 from field.reports x where x.id = '42f06f14-a3a0-36fc-be4c-58db8433cc83'::uuid) and exists (select 1 from data.form_submissions y where y.id = '55019005-4771-35ea-a767-c6105ad78023'::uuid);
  update field.reports set status = 'accepted', review_note = null
   where id = '42f06f14-a3a0-36fc-be4c-58db8433cc83'::uuid and status = 'submitted' and version = 1 and created_at = now();
  insert into field.visits (id, district_id, geo_unit_id, visitor_id, visited_on, purpose, subject_type, subject_id, notes, location_consent, location_precision, latitude, longitude, accuracy_m, task_id, source, client_uuid, source_system, source_record_id)
  select 'fec0ce2d-7938-3cfd-adca-10bbb2b67e8a'::uuid, v_d, v_v[5], v_p_author, greatest(v_cm, v_today - 3), 'monitoring', 'institution', '340d09e3-9897-3fa3-97a1-4966f68635ba'::uuid, 'Sample data for demonstration (demo visit).', false, 'none', null, null, null, null, 'portal', null, 'demo', 'demo:521:field:report:03:visit'
   where not exists (select 1 from field.visits x where x.id = 'fec0ce2d-7938-3cfd-adca-10bbb2b67e8a'::uuid) and v_p_author is not null;
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select '58cf57c6-d1b9-3a95-9382-48353ecc5685'::uuid, v_fv_note, 'field.visit_note_sample', (select v.version from config.form_versions v where v.id = v_fv_note), v_d, v_v[5], '{"meeting_held":true,"groups_met":2,"members_present":21,"topics":["health_nutrition"],"overall":"good","follow_up_needed":false,"note":"Sample data for demonstration (demo visit note)."}'::jsonb, 'final', null, null, null, 'demo', 'demo:521:field:report:03:answers:v1'
   where not exists (select 1 from data.form_submissions x where x.id = '58cf57c6-d1b9-3a95-9382-48353ecc5685'::uuid) and v_p_author is not null and v_fv_note is not null and config.form_answer_errors(v_fv_note_def, '{"meeting_held":true,"groups_met":2,"members_present":21,"topics":["health_nutrition"],"overall":"good","follow_up_needed":false,"note":"Sample data for demonstration (demo visit note)."}'::jsonb, true) = '{}'::jsonb;
  insert into field.reports (id, district_id, geo_unit_id, kind, form_key, form_submission_id, version, reporter_id, subject_type, subject_id, period_start, period_end, status, visit_id, task_id, source, client_uuid, source_system, source_record_id)
  select '74143c15-0348-3eb2-8c5d-050e286ab65b'::uuid, v_d, v_v[5], 'field_report', 'field.visit_note_sample', '58cf57c6-d1b9-3a95-9382-48353ecc5685'::uuid, 1, v_p_author, 'institution', '340d09e3-9897-3fa3-97a1-4966f68635ba'::uuid, v_cm, ((v_cm + interval '1 month')::date - 1), 'submitted', (select y.id from field.visits y where y.id = 'fec0ce2d-7938-3cfd-adca-10bbb2b67e8a'::uuid), null, 'portal', null, 'demo', 'demo:521:field:report:03'
   where not exists (select 1 from field.reports x where x.id = '74143c15-0348-3eb2-8c5d-050e286ab65b'::uuid) and exists (select 1 from data.form_submissions y where y.id = '58cf57c6-d1b9-3a95-9382-48353ecc5685'::uuid);
  update field.reports set status = 'returned', review_note = 'Sample return reason (demo): please add the savings collected.'
   where id = '74143c15-0348-3eb2-8c5d-050e286ab65b'::uuid and status = 'submitted' and version = 1 and created_at = now();
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select 'd0e28a98-5593-3e14-a1f3-5a8c0f40e624'::uuid, v_fv_note, 'field.visit_note_sample', (select v.version from config.form_versions v where v.id = v_fv_note), v_d, v_v[1], '{"meeting_held":true,"groups_met":1,"members_present":11,"topics":["bookkeeping"],"overall":"needs_attention","follow_up_needed":false,"note":"Sample data for demonstration (demo visit note)."}'::jsonb, 'final', null, null, null, 'demo', 'demo:521:field:report:04:answers:v1'
   where not exists (select 1 from data.form_submissions x where x.id = 'd0e28a98-5593-3e14-a1f3-5a8c0f40e624'::uuid) and v_p_author is not null and v_fv_note is not null and config.form_answer_errors(v_fv_note_def, '{"meeting_held":true,"groups_met":1,"members_present":11,"topics":["bookkeeping"],"overall":"needs_attention","follow_up_needed":false,"note":"Sample data for demonstration (demo visit note)."}'::jsonb, true) = '{}'::jsonb;
  insert into field.reports (id, district_id, geo_unit_id, kind, form_key, form_submission_id, version, reporter_id, subject_type, subject_id, period_start, period_end, status, visit_id, task_id, source, client_uuid, source_system, source_record_id)
  select '591a1da2-463f-3f07-8111-fa0cc1767df9'::uuid, v_d, v_v[1], 'field_report', 'field.visit_note_sample', 'd0e28a98-5593-3e14-a1f3-5a8c0f40e624'::uuid, 1, v_p_author, 'institution', 'a15cd27f-a7e4-3b57-aba5-70da12b449d1'::uuid, v_cm, ((v_cm + interval '1 month')::date - 1), 'submitted', null, null, 'portal', null, 'demo', 'demo:521:field:report:04'
   where not exists (select 1 from field.reports x where x.id = '591a1da2-463f-3f07-8111-fa0cc1767df9'::uuid) and exists (select 1 from data.form_submissions y where y.id = 'd0e28a98-5593-3e14-a1f3-5a8c0f40e624'::uuid);
  update field.reports set status = 'returned', review_note = 'Sample return reason (demo): please add the savings collected.'
   where id = '591a1da2-463f-3f07-8111-fa0cc1767df9'::uuid and status = 'submitted' and version = 1 and created_at = now();
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select '3587f4ed-cbb7-3067-9105-29c1d827e352'::uuid, v_fv_note, 'field.visit_note_sample', (select v.version from config.form_versions v where v.id = v_fv_note), v_d, v_v[1], '{"meeting_held":true,"groups_met":1,"members_present":11,"savings_collected":980,"topics":["bookkeeping"],"overall":"needs_attention","follow_up_needed":false,"note":"Sample data for demonstration (demo visit note)."}'::jsonb, 'final', null, 'd0e28a98-5593-3e14-a1f3-5a8c0f40e624'::uuid, null, 'demo', 'demo:521:field:report:04:answers:v2'
   where not exists (select 1 from data.form_submissions x where x.id = '3587f4ed-cbb7-3067-9105-29c1d827e352'::uuid) and exists (select 1 from field.reports y where y.id = '591a1da2-463f-3f07-8111-fa0cc1767df9'::uuid and y.status = 'returned' and y.form_submission_id = 'd0e28a98-5593-3e14-a1f3-5a8c0f40e624'::uuid)
     and config.form_answer_errors(v_fv_note_def, '{"meeting_held":true,"groups_met":1,"members_present":11,"savings_collected":980,"topics":["bookkeeping"],"overall":"needs_attention","follow_up_needed":false,"note":"Sample data for demonstration (demo visit note)."}'::jsonb, true) = '{}'::jsonb;
  update field.reports set form_submission_id = '3587f4ed-cbb7-3067-9105-29c1d827e352'::uuid, status = 'submitted'
   where id = '591a1da2-463f-3f07-8111-fa0cc1767df9'::uuid and status = 'returned' and form_submission_id = 'd0e28a98-5593-3e14-a1f3-5a8c0f40e624'::uuid and created_at = now()
     and exists (select 1 from data.form_submissions y where y.id = '3587f4ed-cbb7-3067-9105-29c1d827e352'::uuid);
  insert into field.visits (id, district_id, geo_unit_id, visitor_id, visited_on, purpose, subject_type, subject_id, notes, location_consent, location_precision, latitude, longitude, accuracy_m, task_id, source, client_uuid, source_system, source_record_id)
  select 'c3aff621-02cc-3435-941d-16c53f55daee'::uuid, v_d, v_v[3], v_p_author, greatest(v_cm, v_today - 2), 'monitoring', 'institution', '16a760a6-e796-307c-ac94-6b876dcefab1'::uuid, 'Sample data for demonstration (demo visit).', true, 'none', null, null, null, null, 'field_app', null, 'demo', 'demo:521:field:report:05:visit'
   where not exists (select 1 from field.visits x where x.id = 'c3aff621-02cc-3435-941d-16c53f55daee'::uuid) and v_p_author is not null;
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select 'eb73ced8-6efd-347c-8e9d-c7f108a4a1fd'::uuid, v_fv_note, 'field.visit_note_sample', (select v.version from config.form_versions v where v.id = v_fv_note), v_d, v_v[3], ('{"meeting_held":true,"groups_met":3,"members_present":36,"savings_collected":5100,"topics":["savings_credit","livelihoods"],"overall":"good","follow_up_needed":true,"note":"Sample data for demonstration (demo visit note)."}'::jsonb || jsonb_build_object('follow_up_by', to_char(v_today + 14, 'YYYY-MM-DD'))), 'final', null, null, null, 'demo', 'demo:521:field:report:05:answers:v1'
   where not exists (select 1 from data.form_submissions x where x.id = 'eb73ced8-6efd-347c-8e9d-c7f108a4a1fd'::uuid) and v_p_author is not null and v_fv_note is not null and config.form_answer_errors(v_fv_note_def, ('{"meeting_held":true,"groups_met":3,"members_present":36,"savings_collected":5100,"topics":["savings_credit","livelihoods"],"overall":"good","follow_up_needed":true,"note":"Sample data for demonstration (demo visit note)."}'::jsonb || jsonb_build_object('follow_up_by', to_char(v_today + 14, 'YYYY-MM-DD'))), true) = '{}'::jsonb;
  insert into field.reports (id, district_id, geo_unit_id, kind, form_key, form_submission_id, version, reporter_id, subject_type, subject_id, period_start, period_end, status, visit_id, task_id, source, client_uuid, source_system, source_record_id)
  select 'afe7fc88-1e21-3e71-bd06-a283ea0d162c'::uuid, v_d, v_v[3], 'field_report', 'field.visit_note_sample', 'eb73ced8-6efd-347c-8e9d-c7f108a4a1fd'::uuid, 1, v_p_author, 'institution', '16a760a6-e796-307c-ac94-6b876dcefab1'::uuid, v_cm, ((v_cm + interval '1 month')::date - 1), 'submitted', (select y.id from field.visits y where y.id = 'c3aff621-02cc-3435-941d-16c53f55daee'::uuid), null, 'portal', null, 'demo', 'demo:521:field:report:05'
   where not exists (select 1 from field.reports x where x.id = 'afe7fc88-1e21-3e71-bd06-a283ea0d162c'::uuid) and exists (select 1 from data.form_submissions y where y.id = 'eb73ced8-6efd-347c-8e9d-c7f108a4a1fd'::uuid);
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select '692d4d5b-8d0c-3e26-9222-8b6f1f91a27c'::uuid, v_fv_note, 'field.visit_note_sample', (select v.version from config.form_versions v where v.id = v_fv_note), v_d, v_v[5], '{"meeting_held":true,"groups_met":1}'::jsonb, 'draft', null, null, null, 'demo', 'demo:521:field:report:06:answers:v1'
   where not exists (select 1 from data.form_submissions x where x.id = '692d4d5b-8d0c-3e26-9222-8b6f1f91a27c'::uuid) and v_p_author is not null and v_fv_note is not null and config.form_answer_errors(v_fv_note_def, '{"meeting_held":true,"groups_met":1}'::jsonb, false) = '{}'::jsonb;
  insert into field.reports (id, district_id, geo_unit_id, kind, form_key, form_submission_id, version, reporter_id, subject_type, subject_id, period_start, period_end, status, visit_id, task_id, source, client_uuid, source_system, source_record_id)
  select '14921c7a-1512-3217-989f-3996e2cbd08f'::uuid, v_d, v_v[5], 'field_report', 'field.visit_note_sample', '692d4d5b-8d0c-3e26-9222-8b6f1f91a27c'::uuid, 1, v_p_author, 'institution', '05359f4f-7914-3873-99ac-88e57b050501'::uuid, v_cm, ((v_cm + interval '1 month')::date - 1), 'draft', null, null, 'portal', null, 'demo', 'demo:521:field:report:06'
   where not exists (select 1 from field.reports x where x.id = '14921c7a-1512-3217-989f-3996e2cbd08f'::uuid) and exists (select 1 from data.form_submissions y where y.id = '692d4d5b-8d0c-3e26-9222-8b6f1f91a27c'::uuid);
  insert into field.visits (id, district_id, geo_unit_id, visitor_id, visited_on, purpose, subject_type, subject_id, notes, location_consent, location_precision, latitude, longitude, accuracy_m, task_id, source, client_uuid, source_system, source_record_id)
  select '81870a7e-9006-3a3c-8125-07538755a050'::uuid, v_d, v_v[1], v_p_author, (v_pm + 14), 'monitoring', 'institution', 'd6a9f0c1-4938-3554-b99c-184b105037b4'::uuid, 'Sample data for demonstration (demo visit).', true, 'none', null, null, null, null, 'field_app', null, 'demo', 'demo:521:field:report:07:visit'
   where not exists (select 1 from field.visits x where x.id = '81870a7e-9006-3a3c-8125-07538755a050'::uuid) and v_p_author is not null;
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select '2960e57b-58e5-3389-8db9-c214136a2209'::uuid, v_fv_note, 'field.visit_note_sample', (select v.version from config.form_versions v where v.id = v_fv_note), v_d, v_v[1], ('{"meeting_held":true,"groups_met":1,"members_present":12,"savings_collected":2250,"topics":["other"],"overall":"serious_issue","follow_up_needed":true,"note":"Sample data for demonstration (demo visit note)."}'::jsonb || jsonb_build_object('follow_up_by', to_char(v_today + 3, 'YYYY-MM-DD'))), 'final', null, null, null, 'demo', 'demo:521:field:report:07:answers:v1'
   where not exists (select 1 from data.form_submissions x where x.id = '2960e57b-58e5-3389-8db9-c214136a2209'::uuid) and v_p_author is not null and v_fv_note is not null and config.form_answer_errors(v_fv_note_def, ('{"meeting_held":true,"groups_met":1,"members_present":12,"savings_collected":2250,"topics":["other"],"overall":"serious_issue","follow_up_needed":true,"note":"Sample data for demonstration (demo visit note)."}'::jsonb || jsonb_build_object('follow_up_by', to_char(v_today + 3, 'YYYY-MM-DD'))), true) = '{}'::jsonb;
  insert into field.reports (id, district_id, geo_unit_id, kind, form_key, form_submission_id, version, reporter_id, subject_type, subject_id, period_start, period_end, status, visit_id, task_id, source, client_uuid, source_system, source_record_id)
  select 'ae9b4721-c772-3d73-a60b-7bfadf57e867'::uuid, v_d, v_v[1], 'field_report', 'field.visit_note_sample', '2960e57b-58e5-3389-8db9-c214136a2209'::uuid, 1, v_p_author, 'institution', 'd6a9f0c1-4938-3554-b99c-184b105037b4'::uuid, v_pm, v_pm_end, 'submitted', (select y.id from field.visits y where y.id = '81870a7e-9006-3a3c-8125-07538755a050'::uuid), (select y.id from work.tasks y where y.id = '42606a96-ed5f-3423-a633-e7f6a0d3927f'::uuid and y.status = 'open'), 'portal', null, 'demo', 'demo:521:field:report:07'
   where not exists (select 1 from field.reports x where x.id = 'ae9b4721-c772-3d73-a60b-7bfadf57e867'::uuid) and exists (select 1 from data.form_submissions y where y.id = '2960e57b-58e5-3389-8db9-c214136a2209'::uuid);
  update field.reports set status = 'accepted', review_note = null
   where id = 'ae9b4721-c772-3d73-a60b-7bfadf57e867'::uuid and status = 'submitted' and version = 1 and created_at = now();

  -- IFC consolidation: a draft IFC summary (sample form) about the first demo cluster (full scope) or the first mandal, pulling in the accepted reports of last month.
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select 'dcb14ced-cc59-3735-aba3-f521f61876f7'::uuid, v_fv_ifc, 'field.ifc_summary_sample', (select v.version from config.form_versions v where v.id = v_fv_ifc), v_d, v_m[1], '{"highlights":"Sample data for demonstration: sample highlights of the month (demo).","lsc_working":true}'::jsonb, 'draft', null, null, null, 'demo', 'demo:521:field:ifc:01:answers:v1'
   where not exists (select 1 from data.form_submissions x where x.id = 'dcb14ced-cc59-3735-aba3-f521f61876f7'::uuid) and v_p_author is not null and v_fv_ifc is not null and config.form_answer_errors(v_fv_ifc_def, '{"highlights":"Sample data for demonstration: sample highlights of the month (demo).","lsc_working":true}'::jsonb, false) = '{}'::jsonb;
  insert into field.reports (id, district_id, geo_unit_id, kind, form_key, form_submission_id, version, reporter_id, subject_type, subject_id, period_start, period_end, status, visit_id, task_id, source, client_uuid, source_system, source_record_id)
  select 'bf6c0f9e-e7d1-30ff-a35a-afb4c0d1da3b'::uuid, v_d, v_m[1], 'ifc_consolidated', 'field.ifc_summary_sample', 'dcb14ced-cc59-3735-aba3-f521f61876f7'::uuid, 1, v_p_author, null, null, v_pm, v_pm_end, 'draft', null, null, 'portal', null, 'demo', 'demo:521:field:ifc:01'
   where not exists (select 1 from field.reports x where x.id = 'bf6c0f9e-e7d1-30ff-a35a-afb4c0d1da3b'::uuid) and exists (select 1 from data.form_submissions y where y.id = 'dcb14ced-cc59-3735-aba3-f521f61876f7'::uuid);
  insert into field.report_links (id, report_id, linked_report_id, district_id, source_system, source_record_id)
  select 'da50a774-a628-300a-b253-b4b620761745'::uuid, 'bf6c0f9e-e7d1-30ff-a35a-afb4c0d1da3b'::uuid, '61cbf728-c6b8-3c43-8346-c4ac13b89dff'::uuid, v_d, 'demo', 'demo:521:field:ifc:01:link:01'
   where not exists (select 1 from field.report_links x where x.id = 'da50a774-a628-300a-b253-b4b620761745'::uuid) and exists (select 1 from field.reports y where y.id = 'bf6c0f9e-e7d1-30ff-a35a-afb4c0d1da3b'::uuid and y.status in ('draft', 'returned'))
     and exists (select 1 from field.reports y where y.id = '61cbf728-c6b8-3c43-8346-c4ac13b89dff'::uuid and y.status = 'accepted')
     and not exists (select 1 from field.report_links y where y.report_id = 'bf6c0f9e-e7d1-30ff-a35a-afb4c0d1da3b'::uuid and y.linked_report_id = '61cbf728-c6b8-3c43-8346-c4ac13b89dff'::uuid and y.deleted_at is null);
  insert into field.report_links (id, report_id, linked_report_id, district_id, source_system, source_record_id)
  select '8d2799ad-cc81-3a65-917f-8c640cc2857e'::uuid, 'bf6c0f9e-e7d1-30ff-a35a-afb4c0d1da3b'::uuid, '42f06f14-a3a0-36fc-be4c-58db8433cc83'::uuid, v_d, 'demo', 'demo:521:field:ifc:01:link:02'
   where not exists (select 1 from field.report_links x where x.id = '8d2799ad-cc81-3a65-917f-8c640cc2857e'::uuid) and exists (select 1 from field.reports y where y.id = 'bf6c0f9e-e7d1-30ff-a35a-afb4c0d1da3b'::uuid and y.status in ('draft', 'returned'))
     and exists (select 1 from field.reports y where y.id = '42f06f14-a3a0-36fc-be4c-58db8433cc83'::uuid and y.status = 'accepted')
     and not exists (select 1 from field.report_links y where y.report_id = 'bf6c0f9e-e7d1-30ff-a35a-afb4c0d1da3b'::uuid and y.linked_report_id = '42f06f14-a3a0-36fc-be4c-58db8433cc83'::uuid and y.deleted_at is null);
  insert into field.report_links (id, report_id, linked_report_id, district_id, source_system, source_record_id)
  select 'a1ec4a94-c912-3119-b93a-9430712c565e'::uuid, 'bf6c0f9e-e7d1-30ff-a35a-afb4c0d1da3b'::uuid, 'ae9b4721-c772-3d73-a60b-7bfadf57e867'::uuid, v_d, 'demo', 'demo:521:field:ifc:01:link:03'
   where not exists (select 1 from field.report_links x where x.id = 'a1ec4a94-c912-3119-b93a-9430712c565e'::uuid) and exists (select 1 from field.reports y where y.id = 'bf6c0f9e-e7d1-30ff-a35a-afb4c0d1da3b'::uuid and y.status in ('draft', 'returned'))
     and exists (select 1 from field.reports y where y.id = 'ae9b4721-c772-3d73-a60b-7bfadf57e867'::uuid and y.status = 'accepted')
     and not exists (select 1 from field.report_links y where y.report_id = 'bf6c0f9e-e7d1-30ff-a35a-afb4c0d1da3b'::uuid and y.linked_report_id = 'ae9b4721-c772-3d73-a60b-7bfadf57e867'::uuid and y.deleted_at is null);

  -- Report history: the trigger writes it at the load moment with the reporter as the actor of every step, also the

  -- loader's reviews. Replace what this run wrote by a tagged history in order, whose reviews have no actor (system steps).
  delete from field.report_events e
   where e.report_id in ('61cbf728-c6b8-3c43-8346-c4ac13b89dff'::uuid, '42f06f14-a3a0-36fc-be4c-58db8433cc83'::uuid, '74143c15-0348-3eb2-8c5d-050e286ab65b'::uuid, '591a1da2-463f-3f07-8111-fa0cc1767df9'::uuid, 'afe7fc88-1e21-3e71-bd06-a283ea0d162c'::uuid, '14921c7a-1512-3217-989f-3996e2cbd08f'::uuid, 'ae9b4721-c772-3d73-a60b-7bfadf57e867'::uuid, 'bf6c0f9e-e7d1-30ff-a35a-afb4c0d1da3b'::uuid) and e.created_at = now() and e.source_system is distinct from 'demo';
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '527b823f-16eb-3d09-b2aa-c6cc670c6df0'::uuid, '61cbf728-c6b8-3c43-8346-c4ac13b89dff'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '61cbf728-c6b8-3c43-8346-c4ac13b89dff'::uuid), 'submitted', 1, null, (select y.reporter_id from field.reports y where y.id = '61cbf728-c6b8-3c43-8346-c4ac13b89dff'::uuid), (now() - interval '40 minutes'), 'demo', 'demo:521:field:report:01:history:01'
   where not exists (select 1 from field.report_events x where x.id = '527b823f-16eb-3d09-b2aa-c6cc670c6df0'::uuid) and exists (select 1 from field.reports y where y.id = '61cbf728-c6b8-3c43-8346-c4ac13b89dff'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '9101f578-1731-3c45-90fd-0f54687b1388'::uuid, '61cbf728-c6b8-3c43-8346-c4ac13b89dff'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '61cbf728-c6b8-3c43-8346-c4ac13b89dff'::uuid), 'accepted', 1, null, null, (now() - interval '20 minutes'), 'demo', 'demo:521:field:report:01:history:02'
   where not exists (select 1 from field.report_events x where x.id = '9101f578-1731-3c45-90fd-0f54687b1388'::uuid) and exists (select 1 from field.reports y where y.id = '61cbf728-c6b8-3c43-8346-c4ac13b89dff'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '4b7a6411-b07b-3107-9784-67db46ecb1f7'::uuid, '42f06f14-a3a0-36fc-be4c-58db8433cc83'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '42f06f14-a3a0-36fc-be4c-58db8433cc83'::uuid), 'submitted', 1, null, (select y.reporter_id from field.reports y where y.id = '42f06f14-a3a0-36fc-be4c-58db8433cc83'::uuid), (now() - interval '40 minutes'), 'demo', 'demo:521:field:report:02:history:01'
   where not exists (select 1 from field.report_events x where x.id = '4b7a6411-b07b-3107-9784-67db46ecb1f7'::uuid) and exists (select 1 from field.reports y where y.id = '42f06f14-a3a0-36fc-be4c-58db8433cc83'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '9e1794eb-e55a-3afe-9453-577fdc703a47'::uuid, '42f06f14-a3a0-36fc-be4c-58db8433cc83'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '42f06f14-a3a0-36fc-be4c-58db8433cc83'::uuid), 'accepted', 1, null, null, (now() - interval '20 minutes'), 'demo', 'demo:521:field:report:02:history:02'
   where not exists (select 1 from field.report_events x where x.id = '9e1794eb-e55a-3afe-9453-577fdc703a47'::uuid) and exists (select 1 from field.reports y where y.id = '42f06f14-a3a0-36fc-be4c-58db8433cc83'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select 'b0e96902-0147-3473-9507-0155c645db32'::uuid, '74143c15-0348-3eb2-8c5d-050e286ab65b'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '74143c15-0348-3eb2-8c5d-050e286ab65b'::uuid), 'submitted', 1, null, (select y.reporter_id from field.reports y where y.id = '74143c15-0348-3eb2-8c5d-050e286ab65b'::uuid), (now() - interval '40 minutes'), 'demo', 'demo:521:field:report:03:history:01'
   where not exists (select 1 from field.report_events x where x.id = 'b0e96902-0147-3473-9507-0155c645db32'::uuid) and exists (select 1 from field.reports y where y.id = '74143c15-0348-3eb2-8c5d-050e286ab65b'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '965ef8e8-711a-3b9d-b7ca-a4e794733fc1'::uuid, '74143c15-0348-3eb2-8c5d-050e286ab65b'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '74143c15-0348-3eb2-8c5d-050e286ab65b'::uuid), 'returned', 1, 'Sample return reason (demo): please add the savings collected.', null, (now() - interval '20 minutes'), 'demo', 'demo:521:field:report:03:history:02'
   where not exists (select 1 from field.report_events x where x.id = '965ef8e8-711a-3b9d-b7ca-a4e794733fc1'::uuid) and exists (select 1 from field.reports y where y.id = '74143c15-0348-3eb2-8c5d-050e286ab65b'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '08bc51aa-165a-34cf-9050-24c101eb4309'::uuid, '591a1da2-463f-3f07-8111-fa0cc1767df9'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '591a1da2-463f-3f07-8111-fa0cc1767df9'::uuid), 'submitted', 1, null, (select y.reporter_id from field.reports y where y.id = '591a1da2-463f-3f07-8111-fa0cc1767df9'::uuid), (now() - interval '60 minutes'), 'demo', 'demo:521:field:report:04:history:01'
   where not exists (select 1 from field.report_events x where x.id = '08bc51aa-165a-34cf-9050-24c101eb4309'::uuid) and exists (select 1 from field.reports y where y.id = '591a1da2-463f-3f07-8111-fa0cc1767df9'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '5838094d-9797-3ce1-a69b-4d097769da8d'::uuid, '591a1da2-463f-3f07-8111-fa0cc1767df9'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '591a1da2-463f-3f07-8111-fa0cc1767df9'::uuid), 'returned', 1, 'Sample return reason (demo): please add the savings collected.', null, (now() - interval '40 minutes'), 'demo', 'demo:521:field:report:04:history:02'
   where not exists (select 1 from field.report_events x where x.id = '5838094d-9797-3ce1-a69b-4d097769da8d'::uuid) and exists (select 1 from field.reports y where y.id = '591a1da2-463f-3f07-8111-fa0cc1767df9'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '88b02d19-720b-3700-b10f-95d4723fad42'::uuid, '591a1da2-463f-3f07-8111-fa0cc1767df9'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '591a1da2-463f-3f07-8111-fa0cc1767df9'::uuid), 'resubmitted', 2, null, (select y.reporter_id from field.reports y where y.id = '591a1da2-463f-3f07-8111-fa0cc1767df9'::uuid), (now() - interval '20 minutes'), 'demo', 'demo:521:field:report:04:history:03'
   where not exists (select 1 from field.report_events x where x.id = '88b02d19-720b-3700-b10f-95d4723fad42'::uuid) and exists (select 1 from field.reports y where y.id = '591a1da2-463f-3f07-8111-fa0cc1767df9'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '32496b23-f583-3d92-8ff6-d55b247dfe8f'::uuid, 'afe7fc88-1e21-3e71-bd06-a283ea0d162c'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = 'afe7fc88-1e21-3e71-bd06-a283ea0d162c'::uuid), 'submitted', 1, null, (select y.reporter_id from field.reports y where y.id = 'afe7fc88-1e21-3e71-bd06-a283ea0d162c'::uuid), (now() - interval '20 minutes'), 'demo', 'demo:521:field:report:05:history:01'
   where not exists (select 1 from field.report_events x where x.id = '32496b23-f583-3d92-8ff6-d55b247dfe8f'::uuid) and exists (select 1 from field.reports y where y.id = 'afe7fc88-1e21-3e71-bd06-a283ea0d162c'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '3f1b26d7-87f7-34a3-b193-62f0d8e7bbe6'::uuid, '14921c7a-1512-3217-989f-3996e2cbd08f'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '14921c7a-1512-3217-989f-3996e2cbd08f'::uuid), 'created', 1, null, (select y.reporter_id from field.reports y where y.id = '14921c7a-1512-3217-989f-3996e2cbd08f'::uuid), (now() - interval '20 minutes'), 'demo', 'demo:521:field:report:06:history:01'
   where not exists (select 1 from field.report_events x where x.id = '3f1b26d7-87f7-34a3-b193-62f0d8e7bbe6'::uuid) and exists (select 1 from field.reports y where y.id = '14921c7a-1512-3217-989f-3996e2cbd08f'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '9b68bfdf-5aa4-3079-a2e7-6000e714f3f7'::uuid, 'ae9b4721-c772-3d73-a60b-7bfadf57e867'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = 'ae9b4721-c772-3d73-a60b-7bfadf57e867'::uuid), 'submitted', 1, null, (select y.reporter_id from field.reports y where y.id = 'ae9b4721-c772-3d73-a60b-7bfadf57e867'::uuid), (now() - interval '40 minutes'), 'demo', 'demo:521:field:report:07:history:01'
   where not exists (select 1 from field.report_events x where x.id = '9b68bfdf-5aa4-3079-a2e7-6000e714f3f7'::uuid) and exists (select 1 from field.reports y where y.id = 'ae9b4721-c772-3d73-a60b-7bfadf57e867'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select 'd7db2bac-2b75-329a-aeb8-98fc7ff3e27d'::uuid, 'ae9b4721-c772-3d73-a60b-7bfadf57e867'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = 'ae9b4721-c772-3d73-a60b-7bfadf57e867'::uuid), 'accepted', 1, null, null, (now() - interval '20 minutes'), 'demo', 'demo:521:field:report:07:history:02'
   where not exists (select 1 from field.report_events x where x.id = 'd7db2bac-2b75-329a-aeb8-98fc7ff3e27d'::uuid) and exists (select 1 from field.reports y where y.id = 'ae9b4721-c772-3d73-a60b-7bfadf57e867'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select 'dd385c2d-9c1a-338d-a1ed-3b56ad5a1d5b'::uuid, 'bf6c0f9e-e7d1-30ff-a35a-afb4c0d1da3b'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = 'bf6c0f9e-e7d1-30ff-a35a-afb4c0d1da3b'::uuid), 'created', 1, null, (select y.reporter_id from field.reports y where y.id = 'bf6c0f9e-e7d1-30ff-a35a-afb4c0d1da3b'::uuid), (now() - interval '20 minutes'), 'demo', 'demo:521:field:ifc:01:history:01'
   where not exists (select 1 from field.report_events x where x.id = 'dd385c2d-9c1a-338d-a1ed-3b56ad5a1d5b'::uuid) and exists (select 1 from field.reports y where y.id = 'bf6c0f9e-e7d1-30ff-a35a-afb4c0d1da3b'::uuid and y.created_at = now());

  -- Visits without a report: two by the field staff member (one linked to their open form task), a joint inspection by the field supervisor.
  insert into field.visits (id, district_id, geo_unit_id, visitor_id, visited_on, purpose, subject_type, subject_id, notes, location_consent, location_precision, latitude, longitude, accuracy_m, task_id, source, client_uuid, source_system, source_record_id)
  select 'a2ce262f-3152-312a-ad2c-c48147c22a9b'::uuid, v_d, v_v[1], v_p_crp, greatest(v_cm, v_today - 1), 'handholding', 'institution', 'a861aafc-0d91-3dc6-8fd1-7c6ec50552a8'::uuid, 'Sample data for demonstration (demo visit).', true, 'none', null, null, null, 'd86e6e48-68b8-3fed-9af0-30cfbc3cf20a'::uuid, 'field_app', null, 'demo', 'demo:521:field:visit:crp:01'
   where not exists (select 1 from field.visits x where x.id = 'a2ce262f-3152-312a-ad2c-c48147c22a9b'::uuid) and v_p_crp is not null and exists (select 1 from work.tasks y where y.id = 'd86e6e48-68b8-3fed-9af0-30cfbc3cf20a'::uuid);
  insert into field.visits (id, district_id, geo_unit_id, visitor_id, visited_on, purpose, subject_type, subject_id, notes, location_consent, location_precision, latitude, longitude, accuracy_m, task_id, source, client_uuid, source_system, source_record_id)
  select '6fb02e31-1a08-3012-9734-5914d557a64a'::uuid, v_d, v_v[3], v_p_crp, (v_pm + 20), 'verification', 'institution', '547d4458-d437-3c03-8a2b-1713e9c71c7e'::uuid, 'Sample data for demonstration (demo visit).', false, 'none', null, null, null, null, 'portal', null, 'demo', 'demo:521:field:visit:crp:02'
   where not exists (select 1 from field.visits x where x.id = '6fb02e31-1a08-3012-9734-5914d557a64a'::uuid) and v_p_crp is not null;
  insert into field.visits (id, district_id, geo_unit_id, visitor_id, visited_on, purpose, subject_type, subject_id, notes, location_consent, location_precision, latitude, longitude, accuracy_m, task_id, source, client_uuid, source_system, source_record_id)
  select '4c8715b9-7734-371b-a2f3-0681b61bcdba'::uuid, v_d, v_v[5], v_p_field, greatest(v_cm, v_today - 6), 'joint_inspection', 'institution', '26420ce2-a0af-3b2a-b3c9-735de36dec67'::uuid, 'Sample data for demonstration (demo visit).', false, 'none', null, null, null, null, 'portal', null, 'demo', 'demo:521:field:visit:apm:01'
   where not exists (select 1 from field.visits x where x.id = '4c8715b9-7734-371b-a2f3-0681b61bcdba'::uuid) and v_p_field is not null;

  -- The task history (work.task_events) is written by the trigger: tag it as part of its demo task.
  update work.task_events e set source_system = 'demo', source_record_id = 'demo:521:task_event:' || e.id::text
   where e.task_id in ('0323970d-7312-3181-8297-a011f69c35b2'::uuid, '4df58966-1a64-39e9-b1fe-2b100e744256'::uuid, 'ee2a3483-6583-3892-906b-7c195e1c6d31'::uuid, '78bce87d-f771-3a75-b840-62577b20165a'::uuid, '9bcb150b-e0c4-3aad-824f-59850ddee630'::uuid, '86853cd2-0a5b-343d-a8d4-f2c337ed5438'::uuid, 'ad310b30-36be-33e4-aa48-70d5793b4a3d'::uuid, '57438be7-1309-3291-bcd9-a890eec90c12'::uuid, '4062a586-a024-36a2-a37c-97b236c1c555'::uuid, '3961ccd2-8af9-3986-9de9-8e7217fd02ae'::uuid, '52bf7b0a-f58d-36b4-b665-093be0f5b6d2'::uuid, '4314dbf4-e9bc-3da3-b74f-1382489e613f'::uuid, 'd86e6e48-68b8-3fed-9af0-30cfbc3cf20a'::uuid, '42606a96-ed5f-3423-a633-e7f6a0d3927f'::uuid, '0ba0ff78-575f-3752-91ee-f005ddf9ba2a'::uuid, 'f26f1f7b-f196-3678-b670-7da53af8bf05'::uuid, 'ec4e3cb9-82cb-39f2-a454-08a297fdaa1b'::uuid) and e.source_system is distinct from 'demo';

  -- Device sync log (field.sync_log): three phones of field users; one has not synced for longer than field.sync.stale_hours (#415).
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '3a0612eb-cf47-391b-8373-f771251e8257'::uuid, v_d, v_p_crp_unit, v_p_crp, 'a9083d10-a2bd-3c9e-8edb-c711531ac7ed'::uuid, 'demo-1.0', 'field_visit', '7c6c602b-0e37-32f6-9fa4-e51e21539365'::uuid, 'applied', null, '6fb02e31-1a08-3012-9734-5914d557a64a'::uuid, ((now() - make_interval(hours => 70)) - interval '40 minutes'), 1, '{}'::jsonb, (now() - make_interval(hours => 70)), 'demo', 'demo:521:sync:crp:01'
   where not exists (select 1 from field.sync_log x where x.id = '3a0612eb-cf47-391b-8373-f771251e8257'::uuid) and v_p_crp is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select 'db42c11a-ea5b-3d63-918e-e077672cfd94'::uuid, v_d, v_p_crp_unit, v_p_crp, 'a9083d10-a2bd-3c9e-8edb-c711531ac7ed'::uuid, 'demo-1.0', 'sync_run', null, 'applied', null, null, null, null, '{"pushed":1,"failed":0,"pending":0,"attention":0}'::jsonb, (now() - make_interval(hours => 70)), 'demo', 'demo:521:sync:crp:02'
   where not exists (select 1 from field.sync_log x where x.id = 'db42c11a-ea5b-3d63-918e-e077672cfd94'::uuid) and v_p_crp is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '327f94b1-29c9-327d-997c-faf7677daa16'::uuid, v_d, v_p_crp_unit, v_p_crp, 'a9083d10-a2bd-3c9e-8edb-c711531ac7ed'::uuid, 'demo-1.0', 'task_done', '33f2b485-f3a9-3006-8114-a916d84241fe'::uuid, 'duplicate', 'Sample: already recorded on the server (demo).', null, ((now() - make_interval(hours => 26)) - interval '40 minutes'), 1, '{}'::jsonb, (now() - make_interval(hours => 26)), 'demo', 'demo:521:sync:crp:03'
   where not exists (select 1 from field.sync_log x where x.id = '327f94b1-29c9-327d-997c-faf7677daa16'::uuid) and v_p_crp is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '8113fb6f-434e-39b6-b8c4-8e822f8feb80'::uuid, v_d, v_p_crp_unit, v_p_crp, 'a9083d10-a2bd-3c9e-8edb-c711531ac7ed'::uuid, 'demo-1.0', 'sync_run', null, 'applied', null, null, null, null, '{"pushed":1,"failed":0,"pending":0,"attention":0}'::jsonb, (now() - make_interval(hours => 26)), 'demo', 'demo:521:sync:crp:04'
   where not exists (select 1 from field.sync_log x where x.id = '8113fb6f-434e-39b6-b8c4-8e822f8feb80'::uuid) and v_p_crp is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '17326178-8f98-33c0-811c-d186dcfe827b'::uuid, v_d, v_p_crp_unit, v_p_crp, 'a9083d10-a2bd-3c9e-8edb-c711531ac7ed'::uuid, 'demo-1.0', 'field_visit', 'cfe3300e-fea5-3f96-8a00-be1e9f07e373'::uuid, 'conflict', 'Sample conflict: the record changed on the server meanwhile (demo).', null, ((now() - make_interval(hours => 2)) - interval '40 minutes'), 1, '{}'::jsonb, (now() - make_interval(hours => 2)), 'demo', 'demo:521:sync:crp:05'
   where not exists (select 1 from field.sync_log x where x.id = '17326178-8f98-33c0-811c-d186dcfe827b'::uuid) and v_p_crp is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '94e87e52-a5e0-38e3-b471-584a25f56ac1'::uuid, v_d, v_p_crp_unit, v_p_crp, 'a9083d10-a2bd-3c9e-8edb-c711531ac7ed'::uuid, 'demo-1.0', 'sync_run', null, 'applied', null, null, null, null, '{"pushed":1,"failed":0,"pending":1,"attention":1}'::jsonb, (now() - make_interval(hours => 2)), 'demo', 'demo:521:sync:crp:06'
   where not exists (select 1 from field.sync_log x where x.id = '94e87e52-a5e0-38e3-b471-584a25f56ac1'::uuid) and v_p_crp is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '48f7b3bf-5179-3fe4-be94-6f2691f32376'::uuid, v_d, v_p_author_unit, v_p_author, 'd08516e7-f617-3bb3-a8f0-ed3578cdbc83'::uuid, 'demo-1.0', 'field_report', 'e40f77de-3971-3067-99af-e362c0883eac'::uuid, 'applied', null, 'afe7fc88-1e21-3e71-bd06-a283ea0d162c'::uuid, ((now() - make_interval(hours => v_stale + 5)) - interval '40 minutes'), 1, '{}'::jsonb, (now() - make_interval(hours => v_stale + 5)), 'demo', 'demo:521:sync:author:07'
   where not exists (select 1 from field.sync_log x where x.id = '48f7b3bf-5179-3fe4-be94-6f2691f32376'::uuid) and v_p_author is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '6496bd66-d433-3c73-94bc-3924106ad1ab'::uuid, v_d, v_p_author_unit, v_p_author, 'd08516e7-f617-3bb3-a8f0-ed3578cdbc83'::uuid, 'demo-1.0', 'proj_event', 'db423a4b-eb80-3726-aaac-84d37b00c818'::uuid, 'rejected', 'Sample refusal: no permission for this project (demo).', null, ((now() - make_interval(hours => v_stale + 5)) - interval '40 minutes'), 1, '{}'::jsonb, (now() - make_interval(hours => v_stale + 5)), 'demo', 'demo:521:sync:author:08'
   where not exists (select 1 from field.sync_log x where x.id = '6496bd66-d433-3c73-94bc-3924106ad1ab'::uuid) and v_p_author is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select 'cc3c6465-e6f3-3b3e-afa5-faba34ac05c7'::uuid, v_d, v_p_author_unit, v_p_author, 'd08516e7-f617-3bb3-a8f0-ed3578cdbc83'::uuid, 'demo-1.0', 'sync_run', null, 'applied', null, null, null, null, '{"pushed":2,"failed":1,"pending":2,"attention":1}'::jsonb, (now() - make_interval(hours => v_stale + 5)), 'demo', 'demo:521:sync:author:09'
   where not exists (select 1 from field.sync_log x where x.id = 'cc3c6465-e6f3-3b3e-afa5-faba34ac05c7'::uuid) and v_p_author is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '0484f6a3-3067-3ff0-8102-478bca8cdec1'::uuid, v_d, v_p_field_unit, v_p_field, 'edefe46c-bb5f-3740-aaef-b6b58dc879f5'::uuid, 'demo-1.0', 'proj_event', 'a020b2ae-202b-3b55-b37d-c78ab0517a59'::uuid, 'applied', null, null, ((now() - make_interval(hours => 5)) - interval '40 minutes'), 1, '{}'::jsonb, (now() - make_interval(hours => 5)), 'demo', 'demo:521:sync:field:10'
   where not exists (select 1 from field.sync_log x where x.id = '0484f6a3-3067-3ff0-8102-478bca8cdec1'::uuid) and v_p_field is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '055bb385-b09c-3663-bcc7-0c7e9f6bf1c9'::uuid, v_d, v_p_field_unit, v_p_field, 'edefe46c-bb5f-3740-aaef-b6b58dc879f5'::uuid, 'demo-1.0', 'sync_run', null, 'applied', null, null, null, null, '{"pushed":1,"failed":0,"pending":0,"attention":0}'::jsonb, (now() - make_interval(hours => 5)), 'demo', 'demo:521:sync:field:11'
   where not exists (select 1 from field.sync_log x where x.id = '055bb385-b09c-3663-bcc7-0c7e9f6bf1c9'::uuid) and v_p_field is not null;

  -- Data Exchange: a committed demo batch on the women-entrepreneurs template (Wave 3), rows pointing at demo enterprise units

  -- with target_row_version -1, so its rollback is refused like the first one (#416). Allowed in every scope: the units are demo rows.
  insert into exchange.import_batches (id, district_id, template_code, external_system, file_name, file_kind, file_sha256, file_bytes, sheet_name, headers, mapping, status, row_count, counts, source_system, source_record_id)
  select '8896156c-5afd-3bee-8277-df3131d1c132'::uuid, v_d, 'proj.women_entrepreneur', 'district_register', 'demo-sample-women-entrepreneurs-521.csv', 'csv', '0238788ff6932e052f9b5e8b60ac82dfd6038bd51575633af6bd245faef01eec', 2048, null, '["Enterprise code","Mandal","Sector","Activity","Credit (₹)"]'::jsonb, '{"unit_code":"Enterprise code","mandal":"Mandal","sector":"Sector","activity_en":"Activity","credit_amount":"Credit (₹)"}'::jsonb, 'uploaded', 5, '{}'::jsonb, 'demo', 'demo:521:exchange:batch:02'
   where not exists (select 1 from exchange.import_batches x where x.id = '8896156c-5afd-3bee-8277-df3131d1c132'::uuid) and exists (select 1 from exchange.templates t where t.code = 'proj.women_entrepreneur' and t.record_status = 'active')
     and exists (select 1 from exchange.external_systems s where s.code = 'district_register' and s.record_status = 'active')
     and exists (select 1 from proj.units y where y.id = '6add6c6d-0053-3ad8-b541-7181b3c748fc'::uuid);
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, match_target_id, match_row_version, match_label, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '181e47e1-9176-3b94-ad73-f08896de2b7e'::uuid, '8896156c-5afd-3bee-8277-df3131d1c132'::uuid, v_d, (select y.geo_unit_id from proj.units y where y.id = '6add6c6d-0053-3ad8-b541-7181b3c748fc'::uuid), 1, jsonb_build_object('Enterprise code', (select y.code from proj.units y where y.id = '6add6c6d-0053-3ad8-b541-7181b3c748fc'::uuid), 'Mandal', 'Sample mandal (demo)', 'Sector', (select y.sector_code from proj.units y where y.id = '6add6c6d-0053-3ad8-b541-7181b3c748fc'::uuid), 'Activity', (select y.activity_en from proj.units y where y.id = '6add6c6d-0053-3ad8-b541-7181b3c748fc'::uuid), 'Credit (₹)', 'sample'), jsonb_build_object('unit_code', (select y.code from proj.units y where y.id = '6add6c6d-0053-3ad8-b541-7181b3c748fc'::uuid), 'sector', (select y.sector_code from proj.units y where y.id = '6add6c6d-0053-3ad8-b541-7181b3c748fc'::uuid), 'activity_en', (select y.activity_en from proj.units y where y.id = '6add6c6d-0053-3ad8-b541-7181b3c748fc'::uuid)), '[]'::jsonb, 'official_code', '6add6c6d-0053-3ad8-b541-7181b3c748fc'::uuid, null, (select y.code from proj.units y where y.id = '6add6c6d-0053-3ad8-b541-7181b3c748fc'::uuid), 'update', 'updated', '6add6c6d-0053-3ad8-b541-7181b3c748fc'::uuid, -1, 'demo', 'demo:521:exchange:batch:02:row:001'
   where not exists (select 1 from exchange.import_rows x where x.id = '181e47e1-9176-3b94-ad73-f08896de2b7e'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '8896156c-5afd-3bee-8277-df3131d1c132'::uuid and y.status = 'uploaded') and exists (select 1 from proj.units y where y.id = '6add6c6d-0053-3ad8-b541-7181b3c748fc'::uuid);
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, match_target_id, match_row_version, match_label, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '8132acf6-5837-32c6-bb95-d6cede06d043'::uuid, '8896156c-5afd-3bee-8277-df3131d1c132'::uuid, v_d, (select y.geo_unit_id from proj.units y where y.id = '85b57487-1c82-3d96-910f-b7f0da00dbe8'::uuid), 2, jsonb_build_object('Enterprise code', (select y.code from proj.units y where y.id = '85b57487-1c82-3d96-910f-b7f0da00dbe8'::uuid), 'Mandal', 'Sample mandal (demo)', 'Sector', (select y.sector_code from proj.units y where y.id = '85b57487-1c82-3d96-910f-b7f0da00dbe8'::uuid), 'Activity', (select y.activity_en from proj.units y where y.id = '85b57487-1c82-3d96-910f-b7f0da00dbe8'::uuid), 'Credit (₹)', 'sample'), jsonb_build_object('unit_code', (select y.code from proj.units y where y.id = '85b57487-1c82-3d96-910f-b7f0da00dbe8'::uuid), 'sector', (select y.sector_code from proj.units y where y.id = '85b57487-1c82-3d96-910f-b7f0da00dbe8'::uuid), 'activity_en', (select y.activity_en from proj.units y where y.id = '85b57487-1c82-3d96-910f-b7f0da00dbe8'::uuid)), '[]'::jsonb, 'official_code', '85b57487-1c82-3d96-910f-b7f0da00dbe8'::uuid, null, (select y.code from proj.units y where y.id = '85b57487-1c82-3d96-910f-b7f0da00dbe8'::uuid), 'update', 'updated', '85b57487-1c82-3d96-910f-b7f0da00dbe8'::uuid, -1, 'demo', 'demo:521:exchange:batch:02:row:002'
   where not exists (select 1 from exchange.import_rows x where x.id = '8132acf6-5837-32c6-bb95-d6cede06d043'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '8896156c-5afd-3bee-8277-df3131d1c132'::uuid and y.status = 'uploaded') and exists (select 1 from proj.units y where y.id = '85b57487-1c82-3d96-910f-b7f0da00dbe8'::uuid);
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, match_target_id, match_row_version, match_label, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '9ccedb47-e625-3b4d-93c3-69f037e8f02d'::uuid, '8896156c-5afd-3bee-8277-df3131d1c132'::uuid, v_d, (select y.geo_unit_id from proj.units y where y.id = '55341880-1854-3435-8cf6-6d91ce0b131c'::uuid), 3, jsonb_build_object('Enterprise code', (select y.code from proj.units y where y.id = '55341880-1854-3435-8cf6-6d91ce0b131c'::uuid), 'Mandal', 'Sample mandal (demo)', 'Sector', (select y.sector_code from proj.units y where y.id = '55341880-1854-3435-8cf6-6d91ce0b131c'::uuid), 'Activity', (select y.activity_en from proj.units y where y.id = '55341880-1854-3435-8cf6-6d91ce0b131c'::uuid), 'Credit (₹)', 'sample'), jsonb_build_object('unit_code', (select y.code from proj.units y where y.id = '55341880-1854-3435-8cf6-6d91ce0b131c'::uuid), 'sector', (select y.sector_code from proj.units y where y.id = '55341880-1854-3435-8cf6-6d91ce0b131c'::uuid), 'activity_en', (select y.activity_en from proj.units y where y.id = '55341880-1854-3435-8cf6-6d91ce0b131c'::uuid)), '[]'::jsonb, 'official_code', '55341880-1854-3435-8cf6-6d91ce0b131c'::uuid, null, (select y.code from proj.units y where y.id = '55341880-1854-3435-8cf6-6d91ce0b131c'::uuid), 'update', 'updated', '55341880-1854-3435-8cf6-6d91ce0b131c'::uuid, -1, 'demo', 'demo:521:exchange:batch:02:row:003'
   where not exists (select 1 from exchange.import_rows x where x.id = '9ccedb47-e625-3b4d-93c3-69f037e8f02d'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '8896156c-5afd-3bee-8277-df3131d1c132'::uuid and y.status = 'uploaded') and exists (select 1 from proj.units y where y.id = '55341880-1854-3435-8cf6-6d91ce0b131c'::uuid);
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, match_target_id, match_row_version, match_label, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select 'b1f50d26-d345-3845-a4f1-e7631f4d4176'::uuid, '8896156c-5afd-3bee-8277-df3131d1c132'::uuid, v_d, (select y.geo_unit_id from proj.units y where y.id = '52ba90db-50e4-39bb-b0db-b509bc97b62d'::uuid), 4, jsonb_build_object('Enterprise code', (select y.code from proj.units y where y.id = '52ba90db-50e4-39bb-b0db-b509bc97b62d'::uuid), 'Mandal', 'Sample mandal (demo)', 'Sector', (select y.sector_code from proj.units y where y.id = '52ba90db-50e4-39bb-b0db-b509bc97b62d'::uuid), 'Activity', (select y.activity_en from proj.units y where y.id = '52ba90db-50e4-39bb-b0db-b509bc97b62d'::uuid), 'Credit (₹)', 'sample'), jsonb_build_object('unit_code', (select y.code from proj.units y where y.id = '52ba90db-50e4-39bb-b0db-b509bc97b62d'::uuid), 'sector', (select y.sector_code from proj.units y where y.id = '52ba90db-50e4-39bb-b0db-b509bc97b62d'::uuid), 'activity_en', (select y.activity_en from proj.units y where y.id = '52ba90db-50e4-39bb-b0db-b509bc97b62d'::uuid)), '[]'::jsonb, 'official_code', '52ba90db-50e4-39bb-b0db-b509bc97b62d'::uuid, null, (select y.code from proj.units y where y.id = '52ba90db-50e4-39bb-b0db-b509bc97b62d'::uuid), 'update', 'updated', '52ba90db-50e4-39bb-b0db-b509bc97b62d'::uuid, -1, 'demo', 'demo:521:exchange:batch:02:row:004'
   where not exists (select 1 from exchange.import_rows x where x.id = 'b1f50d26-d345-3845-a4f1-e7631f4d4176'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '8896156c-5afd-3bee-8277-df3131d1c132'::uuid and y.status = 'uploaded') and exists (select 1 from proj.units y where y.id = '52ba90db-50e4-39bb-b0db-b509bc97b62d'::uuid);
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, match_target_id, match_row_version, match_label, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select 'a30c1448-8ada-390c-9614-959424f7037a'::uuid, '8896156c-5afd-3bee-8277-df3131d1c132'::uuid, v_d, (select y.geo_unit_id from proj.units y where y.id = '389fe439-6fed-37dc-9397-ee60f4e2dafe'::uuid), 5, jsonb_build_object('Enterprise code', (select y.code from proj.units y where y.id = '389fe439-6fed-37dc-9397-ee60f4e2dafe'::uuid), 'Mandal', 'Sample mandal (demo)', 'Sector', (select y.sector_code from proj.units y where y.id = '389fe439-6fed-37dc-9397-ee60f4e2dafe'::uuid), 'Activity', (select y.activity_en from proj.units y where y.id = '389fe439-6fed-37dc-9397-ee60f4e2dafe'::uuid), 'Credit (₹)', 'sample'), jsonb_build_object('unit_code', (select y.code from proj.units y where y.id = '389fe439-6fed-37dc-9397-ee60f4e2dafe'::uuid), 'sector', (select y.sector_code from proj.units y where y.id = '389fe439-6fed-37dc-9397-ee60f4e2dafe'::uuid), 'activity_en', (select y.activity_en from proj.units y where y.id = '389fe439-6fed-37dc-9397-ee60f4e2dafe'::uuid)), '[]'::jsonb, 'official_code', '389fe439-6fed-37dc-9397-ee60f4e2dafe'::uuid, null, (select y.code from proj.units y where y.id = '389fe439-6fed-37dc-9397-ee60f4e2dafe'::uuid), 'update', 'updated', '389fe439-6fed-37dc-9397-ee60f4e2dafe'::uuid, -1, 'demo', 'demo:521:exchange:batch:02:row:005'
   where not exists (select 1 from exchange.import_rows x where x.id = 'a30c1448-8ada-390c-9614-959424f7037a'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '8896156c-5afd-3bee-8277-df3131d1c132'::uuid and y.status = 'uploaded') and exists (select 1 from proj.units y where y.id = '389fe439-6fed-37dc-9397-ee60f4e2dafe'::uuid);
  update exchange.import_batches set status = 'validated', counts = '{"update": 5}'::jsonb where id = '8896156c-5afd-3bee-8277-df3131d1c132'::uuid and status = 'uploaded';
  update exchange.import_batches set status = 'committed', counts = '{"update": 5, "inserted": 0, "updated": 5, "skipped": 0}'::jsonb where id = '8896156c-5afd-3bee-8277-df3131d1c132'::uuid and status = 'validated';

  -- Default mode (owner decision 28-Nov-2026): a database loaded with the earlier pack has person assignments on the demo

  -- projects (#186). Remove those demo-tagged assignments, and make any task the daily job made from a demo milestone

  -- inactive, so the job reminds and escalates nobody about demo data. Only demo-tagged assignments are deleted (nothing

  -- refers to proj.assignments); no real row is changed. A no-op when nothing is there (the second run writes nothing).
  if not v_assign then
    delete from proj.assignments a
     where a.district_id = v_d and a.source_system = 'demo' and a.source_record_id like 'demo:%'
       and exists (select 1 from proj.projects p where p.id = a.project_id and p.source_system = 'demo');
    get diagnostics v_rec_as = row_count;
    update work.tasks t set record_status = 'inactive'
     where t.district_id = v_d and t.source_system = 'platform' and t.source_type = 'milestone' and t.record_status = 'active'
       and exists (select 1 from proj.milestones m where m.id = t.source_id and m.source_system = 'demo');
    get diagnostics v_rec_tasks = row_count;
    if v_rec_as + v_rec_tasks > 0 then
      raise notice 'demo: district %: removed % person assignment(s) on demo projects; % task(s) the daily job made from demo milestones set inactive', v_dcode, v_rec_as, v_rec_tasks;
    end if;
  end if;

  -- The portal shows the demo banner for this district while this setting is true.
  insert into core.settings (key, district_id, value, description)
  values ('demo.data.present', v_d, 'true'::jsonb, 'Demo data pack loaded for this district (sample data for demonstration; removed with supabase/demo/remove.sql).')
  on conflict on constraint settings_key_district_uniq do update set value = 'true'::jsonb, deleted_at = null
   where core.settings.value is distinct from 'true'::jsonb or core.settings.deleted_at is not null;

  raise notice 'demo: loaded for district % (LGD 521)', v_dcode;
end
$demo$;

-- ===========================================================================================
-- District with LGD code 743
-- ===========================================================================================
do $demo$
declare
  v_d        uuid;
  v_dcode    text;
  v_root     uuid;
  v_today    date := (now() at time zone 'Asia/Kolkata')::date;
  v_qstart   date := date_trunc('quarter', (now() at time zone 'Asia/Kolkata'))::date;
  v_fy       text;
  v_m        uuid[];
  v_v        uuid[] := '{}'::uuid[];
  v_tmp      uuid[];
  v_prog     uuid[];
  v_credit   uuid[];
  v_c        uuid[];
  v_ck       text[];
  v_type_fac uuid;
  v_type_ent uuid;
  v_owner    uuid;
  v_reviewer uuid;
  v_public   boolean := coalesce(current_setting('serp.demo_with_public', true), '') = 'on';
  v_p_lead        uuid;
  v_p_field       uuid;
  v_p_field_unit  uuid;
  v_p_head        uuid;
  v_p_crp         uuid;
  v_p_crp_unit    uuid;
  v_p_author      uuid;
  v_p_author_unit uuid;
  v_fv_note       uuid;
  v_fv_note_def   jsonb;
  v_fv_ifc        uuid;
  v_fv_ifc_def    jsonb;
  v_ms_task       uuid;
  v_cats          text[];
  v_stale         integer;
  v_pm            date := (date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '1 month')::date;
  v_pm_end        date := (date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '1 day')::date;
  v_cm            date := date_trunc('month', now() at time zone 'Asia/Kolkata')::date;
  -- Owner decision 28-Nov-2026 (#411): demo tasks name no person unless serp.demo_assign_staff = on (local stack and tests only).
  v_assign        boolean := coalesce(current_setting('serp.demo_assign_staff', true), '') = 'on';
  v_rec_as        integer;
  v_rec_tasks     integer;
begin
  select d.id, d.code into v_d, v_dcode from core.districts d where d.lgd_code = '743' and d.deleted_at is null;
  if v_d is null then
    raise notice 'demo: no district with LGD code % in core.districts; skipped', '743';
    return;
  end if;
  v_fy := proj.financial_year_of(v_today);
  select g.id into v_root from geo.geo_units g
   where g.district_id = v_d and g.level = 'district' and g.valid_to is null and g.deleted_at is null limit 1;
  -- The first 4 current mandals by LGD code (the same order the local demo users use for the APM's mandal).
  select array_agg(x.id order by x.lgd_code, x.code) into v_m
    from (select g.id, g.lgd_code, g.code from geo.geo_units g
           where g.district_id = v_d and g.level = 'mandal' and g.valid_to is null and g.deleted_at is null
           order by g.lgd_code, g.code limit 4) x;
  if v_root is null or coalesce(array_length(v_m, 1), 0) < 4 then
    raise notice 'demo: district % has no district unit or fewer than 4 mandals; skipped', v_dcode;
    return;
  end if;
  -- 6 villages per chosen mandal (repeated when a mandal has fewer; the mandal itself when it has none).
  for i in 1 .. 4 loop
    select coalesce(array_agg(x.id order by x.lgd_code, x.code), '{}'::uuid[]) into v_tmp
      from (select g.id, g.lgd_code, g.code from geo.geo_units g, geo.geo_units m
             where m.id = v_m[i] and g.district_id = v_d and g.level = 'village' and g.valid_to is null and g.deleted_at is null
               and g.path operator(extensions.<@) m.path
             order by g.lgd_code, g.code limit 6) x;
    if coalesce(array_length(v_tmp, 1), 0) = 0 then v_tmp := array[v_m[i]]; end if;
    for j in 1 .. 6 loop
      v_v := v_v || v_tmp[1 + ((j - 1) % array_length(v_tmp, 1))];
    end loop;
  end loop;
  -- Programmes with a measure (configuration): two per strategic-target category and the first two credit fund lines.
  select array_agg(x.id order by x.category_code, x.sort_order, x.code) into v_prog
    from (select p.id, p.category_code, p.sort_order, p.code,
                 row_number() over (partition by p.category_code order by p.sort_order, p.code) as rn
            from proj.programmes p
           where p.deleted_at is null and p.record_status = 'active' and p.measure_indicator_code is not null
             and p.category_code like 'strategic\_target.%') x
   where x.rn <= 2;
  select array_agg(x.id order by x.sort_order, x.code) into v_credit
    from (select p.id, p.sort_order, p.code from proj.programmes p
           where p.deleted_at is null and p.record_status = 'active' and p.measure_indicator_code is not null
             and p.category_code = 'credit.fund_source'
           order by p.sort_order, p.code limit 2) x;
  v_prog := coalesce(v_prog, '{}'::uuid[]);
  v_credit := coalesce(v_credit, '{}'::uuid[]);
  -- Commodities: the demo ones when the register had no real entry, else the first active ones.
  select array_agg(x.id order by x.ord), array_agg(x.kind order by x.ord) into v_c, v_ck
    from (select c.id, c.kind, row_number() over (order by (c.source_system = 'demo') desc, c.sort_order, c.code) as ord
            from mkt.commodities c where c.deleted_at is null and c.record_status = 'active'
           order by (c.source_system = 'demo') desc, c.sort_order, c.code limit 3) x;
  if coalesce(array_length(v_c, 1), 0) between 1 and 2 then
    v_c := array[v_c[1], v_c[coalesce(array_length(v_c, 1), 1)], v_c[1]];
    v_ck := array[v_ck[1], v_ck[coalesce(array_length(v_ck, 1), 1)], v_ck[1]];
  end if;
  v_c := coalesce(v_c, '{}'::uuid[]);
  v_ck := coalesce(v_ck, '{}'::text[]);
  -- The two seeded project types (state templates, latest published version).
  select t.id into v_type_fac from proj.project_types t
   where t.code = 'generic.facility_project' and t.status = 'published' and t.deleted_at is null and (t.district_id is null or t.district_id = v_d)
   order by t.version desc limit 1;
  select t.id into v_type_ent from proj.project_types t
   where t.code = 'ent.women_entrepreneurs' and t.status = 'published' and t.deleted_at is null and (t.district_id is null or t.district_id = v_d)
   order by t.version desc limit 1;
  -- People for assignments: someone who already holds a current role in the district with the permission (never created here).
  select a.user_id into v_owner
    from iam.user_assignments a
    join iam.role_permissions rp on rp.role_id = a.role_id and rp.deleted_at is null and rp.permission_code = 'proj.project.update'
   where a.district_id = v_d and a.deleted_at is null and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)
   order by a.created_at, a.user_id limit 1;
  select a.user_id into v_reviewer
    from iam.user_assignments a
    join iam.role_permissions rp on rp.role_id = a.role_id and rp.deleted_at is null and rp.permission_code = 'proj.event.review'
   where a.district_id = v_d and a.deleted_at is null and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)
     and a.user_id is distinct from v_owner
   order by a.created_at, a.user_id limit 1;
  -- Wave 3 people (OPEN_DECISIONS #411): by permission among current assignments, first by assignment date; never created.
  -- Lead: district-wide escalation receiver; field: a scoped one (their place); head: the top of the ladder.
  select a.user_id into v_p_lead
    from iam.user_assignments a
    join iam.role_permissions rp on rp.role_id = a.role_id and rp.deleted_at is null and rp.permission_code = 'work.escalation.receive'
    join iam.profiles pf on pf.id = a.user_id and pf.status <> 'suspended' and pf.deleted_at is null
   where a.district_id = v_d and a.deleted_at is null and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)
     and a.scope_geo_unit_id is null
     and work.holds(a.user_id, 'work.task.mine', v_d, null)
   order by a.created_at, a.user_id
   limit 1;
  select a.user_id, a.scope_geo_unit_id into v_p_field, v_p_field_unit
    from iam.user_assignments a
    join iam.role_permissions rp on rp.role_id = a.role_id and rp.deleted_at is null and rp.permission_code = 'work.escalation.receive'
    join iam.profiles pf on pf.id = a.user_id and pf.status <> 'suspended' and pf.deleted_at is null
   where a.district_id = v_d and a.deleted_at is null and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)
     and a.scope_geo_unit_id is not null
     and work.holds(a.user_id, 'work.task.mine', v_d, null)
   order by a.created_at, a.user_id
   limit 1;
  if v_p_field_unit is null or not exists (select 1 from geo.geo_units g where g.id = v_p_field_unit and g.district_id = v_d and g.valid_to is null and g.deleted_at is null) then
    v_p_field_unit := v_m[1];
  end if;
  select a.user_id into v_p_head
    from iam.user_assignments a
    join iam.role_permissions rp on rp.role_id = a.role_id and rp.deleted_at is null and rp.permission_code = 'work.escalation.top'
    join iam.profiles pf on pf.id = a.user_id and pf.status <> 'suspended' and pf.deleted_at is null
   where a.district_id = v_d and a.deleted_at is null and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)
     and work.holds(a.user_id, 'work.task.mine', v_d, null)
   order by a.created_at, a.user_id
   limit 1;
  -- Field staff: a report sender who cannot read others' reports (a CRP-like person) and, for the sample reports, a sender
  -- who can read reports too (so the recorded reporter can open them: the loader, not a person, is the submissions' creator).
  select a.user_id, a.scope_geo_unit_id into v_p_crp, v_p_crp_unit
    from iam.user_assignments a
    join iam.role_permissions rp on rp.role_id = a.role_id and rp.deleted_at is null and rp.permission_code = 'field.report.create'
    join iam.profiles pf on pf.id = a.user_id and pf.status <> 'suspended' and pf.deleted_at is null
   where a.district_id = v_d and a.deleted_at is null and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)
     and work.holds(a.user_id, 'work.task.mine', v_d, null)
   order by exists (select 1 from iam.role_permissions q where q.role_id = a.role_id and q.deleted_at is null and q.permission_code = 'field.report.read') asc, a.created_at, a.user_id
   limit 1;
  if v_p_crp_unit is null or not exists (select 1 from geo.geo_units g where g.id = v_p_crp_unit and g.district_id = v_d and g.valid_to is null and g.deleted_at is null) then
    v_p_crp_unit := v_m[1];
  end if;
  select a.user_id, a.scope_geo_unit_id into v_p_author, v_p_author_unit
    from iam.user_assignments a
    join iam.role_permissions rp on rp.role_id = a.role_id and rp.deleted_at is null and rp.permission_code = 'field.report.create'
    join iam.profiles pf on pf.id = a.user_id and pf.status <> 'suspended' and pf.deleted_at is null
   where a.district_id = v_d and a.deleted_at is null and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)
     and work.holds(a.user_id, 'work.task.mine', v_d, null)
   order by exists (select 1 from iam.role_permissions q where q.role_id = a.role_id and q.deleted_at is null and q.permission_code = 'field.report.read') desc, a.created_at, a.user_id
   limit 1;
  if v_p_author_unit is null or not exists (select 1 from geo.geo_units g where g.id = v_p_author_unit and g.district_id = v_d and g.valid_to is null and g.deleted_at is null) then
    v_p_author_unit := v_m[1];
  end if;
  -- The two sample forms (latest published versions); answers are checked against them before anything is written.
  select v.id, v.definition into v_fv_note, v_fv_note_def from config.form_versions v
   where v.form_key = 'field.visit_note_sample' and v.status = 'published' and v.deleted_at is null order by v.version desc limit 1;
  select v.id, v.definition into v_fv_ifc, v_fv_ifc_def from config.form_versions v
   where v.form_key = 'field.ifc_summary_sample' and v.status = 'published' and v.deleted_at is null order by v.version desc limit 1;
  v_stale := field.sync_stale_hours(v_d);
  v_cats := content.product_category_keys(v_d);

  -- Institution Registry: a federation (ZS, one MS per mandal, VOs, SHGs with member COUNTS only), FPOs and FPGs.
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '90424cc5-2e3b-36e1-9bdd-4fdf2b445be7'::uuid, v_d, 'zs', v_root, 'DEMO-743-ZS-01', 'Demo Zilla Samakhya (sample)', 'డెమో జిల్లా సమాఖ్య (నమూనా)', (v_today - 5200), 'active', 'demo', 'demo:743:inst:zs:01'
   where not exists (select 1 from inst.institutions x where x.id = '90424cc5-2e3b-36e1-9bdd-4fdf2b445be7'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '47a93bfe-bb7f-3702-a3df-bc23994e504b'::uuid, v_d, '90424cc5-2e3b-36e1-9bdd-4fdf2b445be7'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-743-ZS-01', (v_today - 5100), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:zs:01:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = '47a93bfe-bb7f-3702-a3df-bc23994e504b'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '736360a5-0e36-3c4a-9e52-08820ecb245e'::uuid, v_d, 'ms', v_m[1], 'DEMO-743-MS-01', 'Demo Mandal Samakhya 01 (sample)', 'డెమో మండల సమాఖ్య 01 (నమూనా)', (v_today - 4770), 'active', 'demo', 'demo:743:inst:ms:01'
   where not exists (select 1 from inst.institutions x where x.id = '736360a5-0e36-3c4a-9e52-08820ecb245e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ee4d8258-0687-3dab-9e10-9af7b8ac4d56'::uuid, v_d, '90424cc5-2e3b-36e1-9bdd-4fdf2b445be7'::uuid, '736360a5-0e36-3c4a-9e52-08820ecb245e'::uuid, 'member_of', (v_today - 4700), 'Sample data for demonstration', 'demo', 'demo:743:inst:ms:01:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ee4d8258-0687-3dab-9e10-9af7b8ac4d56'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '59f709c8-5c45-369c-912e-8a4bc5d7accf'::uuid, v_d, '736360a5-0e36-3c4a-9e52-08820ecb245e'::uuid, 'macs', 'Sample registering authority (demo)', 'DEMO-REG-743-MS-01', (v_today - 4600), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:ms:01:reg:macs'
   where not exists (select 1 from inst.registrations x where x.id = '59f709c8-5c45-369c-912e-8a4bc5d7accf'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '2b690bd8-fea3-3319-a6f7-ed003eba211e'::uuid, v_d, 'vo', v_v[1], 'DEMO-743-VO-01', 'Demo VO 01 (sample)', 'డెమో గ్రామ సమాఖ్య 01 (నమూనా)', (v_today - 3880), 'active', 'demo', 'demo:743:inst:vo:01'
   where not exists (select 1 from inst.institutions x where x.id = '2b690bd8-fea3-3319-a6f7-ed003eba211e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '1e5f954a-a459-3be3-9adc-9ed89825dbce'::uuid, v_d, '736360a5-0e36-3c4a-9e52-08820ecb245e'::uuid, '2b690bd8-fea3-3319-a6f7-ed003eba211e'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:01:link'
   where not exists (select 1 from inst.institution_links x where x.id = '1e5f954a-a459-3be3-9adc-9ed89825dbce'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '5f075777-34f6-37b2-977d-79e50088ae8f'::uuid, v_d, '2b690bd8-fea3-3319-a6f7-ed003eba211e'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-743-VO-01', (v_today - 3700), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:01:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = '5f075777-34f6-37b2-977d-79e50088ae8f'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'd1f963ec-99e6-30d1-9ae7-8b91238279db'::uuid, v_d, 'shg', v_v[1], 'DEMO-743-SHG-001', 'Demo SHG 001 (sample)', 'డెమో స్వయం సహాయక సంఘం 001 (నమూనా)', (v_today - 2712), 'active', 'demo', 'demo:743:inst:shg:001'
   where not exists (select 1 from inst.institutions x where x.id = 'd1f963ec-99e6-30d1-9ae7-8b91238279db'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '7d02ebf7-29f4-332d-88e1-c71941c98fac'::uuid, v_d, '2b690bd8-fea3-3319-a6f7-ed003eba211e'::uuid, 'd1f963ec-99e6-30d1-9ae7-8b91238279db'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:001:link'
   where not exists (select 1 from inst.institution_links x where x.id = '7d02ebf7-29f4-332d-88e1-c71941c98fac'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'd74bc0bf-19cb-3137-8fbc-11c19105670f'::uuid, v_d, 'd1f963ec-99e6-30d1-9ae7-8b91238279db'::uuid, 12, (v_today - 55), 'C', 'fortnightly', true, 'demo', 'demo:743:inst:shg:001:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'd74bc0bf-19cb-3137-8fbc-11c19105670f'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'a5fa84f6-d98e-37d4-9ae0-479dc67cb9f7'::uuid, v_d, 'shg', v_v[1], 'DEMO-743-SHG-002', 'Demo SHG 002 (sample)', 'డెమో స్వయం సహాయక సంఘం 002 (నమూనా)', (v_today - 2276), 'active', 'demo', 'demo:743:inst:shg:002'
   where not exists (select 1 from inst.institutions x where x.id = 'a5fa84f6-d98e-37d4-9ae0-479dc67cb9f7'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'a281e534-df4c-3269-9550-b178f8b5873f'::uuid, v_d, '2b690bd8-fea3-3319-a6f7-ed003eba211e'::uuid, 'a5fa84f6-d98e-37d4-9ae0-479dc67cb9f7'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:002:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'a281e534-df4c-3269-9550-b178f8b5873f'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'fffee2cf-ed9e-3dd3-9384-e8003e982d1d'::uuid, v_d, 'a5fa84f6-d98e-37d4-9ae0-479dc67cb9f7'::uuid, 15, (v_today - 29), 'C', 'fortnightly', true, 'demo', 'demo:743:inst:shg:002:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'fffee2cf-ed9e-3dd3-9384-e8003e982d1d'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'd530e111-944f-3975-9e91-3fb1ea432a5c'::uuid, v_d, 'shg', v_v[1], 'DEMO-743-SHG-003', 'Demo SHG 003 (sample)', 'డెమో స్వయం సహాయక సంఘం 003 (నమూనా)', (v_today - 2471), 'active', 'demo', 'demo:743:inst:shg:003'
   where not exists (select 1 from inst.institutions x where x.id = 'd530e111-944f-3975-9e91-3fb1ea432a5c'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'cda1d712-82c1-344b-b4b9-dcc60582caa9'::uuid, v_d, '2b690bd8-fea3-3319-a6f7-ed003eba211e'::uuid, 'd530e111-944f-3975-9e91-3fb1ea432a5c'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:003:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'cda1d712-82c1-344b-b4b9-dcc60582caa9'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '9e9d9b95-dc59-3462-8520-6b428c11a2ef'::uuid, v_d, 'd530e111-944f-3975-9e91-3fb1ea432a5c'::uuid, 10, (v_today - 56), 'B', 'monthly', true, 'demo', 'demo:743:inst:shg:003:details'
   where not exists (select 1 from inst.shg_details x where x.id = '9e9d9b95-dc59-3462-8520-6b428c11a2ef'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '4366eb7c-e45a-3533-aeac-03ee03fa3d9d'::uuid, v_d, 'shg', v_v[1], 'DEMO-743-SHG-004', 'Demo SHG 004 (sample)', null, (v_today - 552), 'active', 'demo', 'demo:743:inst:shg:004'
   where not exists (select 1 from inst.institutions x where x.id = '4366eb7c-e45a-3533-aeac-03ee03fa3d9d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '87aff73d-fb6f-3b10-88e8-61045f5630c7'::uuid, v_d, '2b690bd8-fea3-3319-a6f7-ed003eba211e'::uuid, '4366eb7c-e45a-3533-aeac-03ee03fa3d9d'::uuid, 'member_of', (v_today - 552), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:004:link'
   where not exists (select 1 from inst.institution_links x where x.id = '87aff73d-fb6f-3b10-88e8-61045f5630c7'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'c13030a9-27a7-3a84-9225-7811be49d538'::uuid, v_d, '4366eb7c-e45a-3533-aeac-03ee03fa3d9d'::uuid, 14, (v_today - 18), 'C', 'weekly', true, 'demo', 'demo:743:inst:shg:004:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'c13030a9-27a7-3a84-9225-7811be49d538'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '178e2823-eb87-3f8f-8151-887686361db2'::uuid, v_d, 'vo', v_v[3], 'DEMO-743-VO-02', 'Demo VO 02 (sample)', 'డెమో గ్రామ సమాఖ్య 02 (నమూనా)', (v_today - 3860), 'active', 'demo', 'demo:743:inst:vo:02'
   where not exists (select 1 from inst.institutions x where x.id = '178e2823-eb87-3f8f-8151-887686361db2'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'b964fefc-be90-348a-867e-ef2b522ab356'::uuid, v_d, '736360a5-0e36-3c4a-9e52-08820ecb245e'::uuid, '178e2823-eb87-3f8f-8151-887686361db2'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:02:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'b964fefc-be90-348a-867e-ef2b522ab356'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '96345ff0-11f5-3cf5-b556-5831c75cd807'::uuid, v_d, 'shg', v_v[3], 'DEMO-743-SHG-005', 'Demo SHG 005 (sample)', 'డెమో స్వయం సహాయక సంఘం 005 (నమూనా)', null, 'active', 'demo', 'demo:743:inst:shg:005'
   where not exists (select 1 from inst.institutions x where x.id = '96345ff0-11f5-3cf5-b556-5831c75cd807'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '89442cbb-971e-3fd5-8659-d4979a65a49c'::uuid, v_d, '178e2823-eb87-3f8f-8151-887686361db2'::uuid, '96345ff0-11f5-3cf5-b556-5831c75cd807'::uuid, 'member_of', (v_today - 825), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:005:link'
   where not exists (select 1 from inst.institution_links x where x.id = '89442cbb-971e-3fd5-8659-d4979a65a49c'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '88e8d108-e1e4-3cfd-8efe-dcc71e9006d6'::uuid, v_d, '96345ff0-11f5-3cf5-b556-5831c75cd807'::uuid, 13, (v_today - 19), 'B', 'fortnightly', true, 'demo', 'demo:743:inst:shg:005:details'
   where not exists (select 1 from inst.shg_details x where x.id = '88e8d108-e1e4-3cfd-8efe-dcc71e9006d6'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '711c49e6-18e9-32d7-ab69-0ba487c3626d'::uuid, v_d, 'shg', v_v[3], 'DEMO-743-SHG-006', 'Demo SHG 006 (sample)', 'డెమో స్వయం సహాయక సంఘం 006 (నమూనా)', (v_today - 2800), 'active', 'demo', 'demo:743:inst:shg:006'
   where not exists (select 1 from inst.institutions x where x.id = '711c49e6-18e9-32d7-ab69-0ba487c3626d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '9b848d03-6002-3bc7-a0dc-ddc47f3b5abb'::uuid, v_d, '178e2823-eb87-3f8f-8151-887686361db2'::uuid, '711c49e6-18e9-32d7-ab69-0ba487c3626d'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:006:link'
   where not exists (select 1 from inst.institution_links x where x.id = '9b848d03-6002-3bc7-a0dc-ddc47f3b5abb'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '8c6e1124-f2b5-3383-a897-36fa51e83d3c'::uuid, v_d, 'shg', v_v[3], null, 'Demo SHG 007 (sample)', 'డెమో స్వయం సహాయక సంఘం 007 (నమూనా)', (v_today - 3238), 'dormant', 'demo', 'demo:743:inst:shg:007'
   where not exists (select 1 from inst.institutions x where x.id = '8c6e1124-f2b5-3383-a897-36fa51e83d3c'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '30860291-385c-39a3-b234-94d55d30690a'::uuid, v_d, '178e2823-eb87-3f8f-8151-887686361db2'::uuid, '8c6e1124-f2b5-3383-a897-36fa51e83d3c'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:007:link'
   where not exists (select 1 from inst.institution_links x where x.id = '30860291-385c-39a3-b234-94d55d30690a'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '83d61c28-c51a-319b-9db3-98db2db221bd'::uuid, v_d, '8c6e1124-f2b5-3383-a897-36fa51e83d3c'::uuid, 10, (v_today - 38), 'B', 'weekly', true, 'demo', 'demo:743:inst:shg:007:details'
   where not exists (select 1 from inst.shg_details x where x.id = '83d61c28-c51a-319b-9db3-98db2db221bd'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '9a692c55-5b62-37f0-adb3-3dab6a8de2ec'::uuid, v_d, 'shg', v_v[3], 'DEMO-743-SHG-008', 'Demo SHG 008 (sample)', null, (v_today - 2212), 'active', 'demo', 'demo:743:inst:shg:008'
   where not exists (select 1 from inst.institutions x where x.id = '9a692c55-5b62-37f0-adb3-3dab6a8de2ec'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e153dbc0-38be-38af-8259-27ffbd59565d'::uuid, v_d, '178e2823-eb87-3f8f-8151-887686361db2'::uuid, '9a692c55-5b62-37f0-adb3-3dab6a8de2ec'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:008:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e153dbc0-38be-38af-8259-27ffbd59565d'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'b2400410-4346-3a1e-ae7b-df9be07ed7f3'::uuid, v_d, '9a692c55-5b62-37f0-adb3-3dab6a8de2ec'::uuid, 13, (v_today - 17), 'C', 'monthly', true, 'demo', 'demo:743:inst:shg:008:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'b2400410-4346-3a1e-ae7b-df9be07ed7f3'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '53e1270c-888b-35f6-b0bb-c3c16e1a2123'::uuid, v_d, 'vo', v_v[5], 'DEMO-743-VO-03', 'Demo VO 03 (sample)', 'డెమో గ్రామ సమాఖ్య 03 (నమూనా)', (v_today - 3840), 'active', 'demo', 'demo:743:inst:vo:03'
   where not exists (select 1 from inst.institutions x where x.id = '53e1270c-888b-35f6-b0bb-c3c16e1a2123'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '356e805b-eaf4-3296-8ce4-4ef33824c8aa'::uuid, v_d, '736360a5-0e36-3c4a-9e52-08820ecb245e'::uuid, '53e1270c-888b-35f6-b0bb-c3c16e1a2123'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:03:link'
   where not exists (select 1 from inst.institution_links x where x.id = '356e805b-eaf4-3296-8ce4-4ef33824c8aa'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select 'a71fe2a8-3c4b-319d-b9e1-980207d5e170'::uuid, v_d, '53e1270c-888b-35f6-b0bb-c3c16e1a2123'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-743-VO-03', (v_today - 3700), 'overdue', 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:03:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = 'a71fe2a8-3c4b-319d-b9e1-980207d5e170'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'abb38c9c-c988-3652-be10-f19144365f9d'::uuid, v_d, 'shg', v_v[5], 'DEMO-743-SHG-009', 'Demo SHG 009 (sample)', 'డెమో స్వయం సహాయక సంఘం 009 (నమూనా)', (v_today - 2317), 'active', 'demo', 'demo:743:inst:shg:009'
   where not exists (select 1 from inst.institutions x where x.id = 'abb38c9c-c988-3652-be10-f19144365f9d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'fa158e7c-c82d-3703-a4e6-778387f2cd71'::uuid, v_d, '53e1270c-888b-35f6-b0bb-c3c16e1a2123'::uuid, 'abb38c9c-c988-3652-be10-f19144365f9d'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:009:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'fa158e7c-c82d-3703-a4e6-778387f2cd71'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '0b8962c2-c74f-37aa-87d3-0d0a85ab3e06'::uuid, v_d, 'abb38c9c-c988-3652-be10-f19144365f9d'::uuid, 11, (v_today - 19), 'A', 'fortnightly', true, 'demo', 'demo:743:inst:shg:009:details'
   where not exists (select 1 from inst.shg_details x where x.id = '0b8962c2-c74f-37aa-87d3-0d0a85ab3e06'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '90ab3b26-6133-34d5-82f3-de724449ae72'::uuid, v_d, 'shg', v_v[5], 'DEMO-743-SHG-010', 'Demo SHG 010 (sample)', 'డెమో స్వయం సహాయక సంఘం 010 (నమూనా)', null, 'active', 'demo', 'demo:743:inst:shg:010'
   where not exists (select 1 from inst.institutions x where x.id = '90ab3b26-6133-34d5-82f3-de724449ae72'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '7bbcc470-89ce-3556-a822-299ea71c52cf'::uuid, v_d, '53e1270c-888b-35f6-b0bb-c3c16e1a2123'::uuid, '90ab3b26-6133-34d5-82f3-de724449ae72'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:010:link'
   where not exists (select 1 from inst.institution_links x where x.id = '7bbcc470-89ce-3556-a822-299ea71c52cf'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'eb68be3d-b665-372c-8dbf-fbb9dbbf1b14'::uuid, v_d, '90ab3b26-6133-34d5-82f3-de724449ae72'::uuid, 14, (v_today - 17), 'A', 'weekly', false, 'demo', 'demo:743:inst:shg:010:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'eb68be3d-b665-372c-8dbf-fbb9dbbf1b14'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'c99b201a-8544-3409-92db-8ac2c71de0d1'::uuid, v_d, 'shg', v_v[5], 'DEMO-743-SHG-011', 'Demo SHG 011 (sample)', 'డెమో స్వయం సహాయక సంఘం 011 (నమూనా)', (v_today - 1410), 'active', 'demo', 'demo:743:inst:shg:011'
   where not exists (select 1 from inst.institutions x where x.id = 'c99b201a-8544-3409-92db-8ac2c71de0d1'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '6b6ec0a4-9cd1-3b67-8d0a-16357ca39d83'::uuid, v_d, '53e1270c-888b-35f6-b0bb-c3c16e1a2123'::uuid, 'c99b201a-8544-3409-92db-8ac2c71de0d1'::uuid, 'member_of', (v_today - 1410), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:011:link'
   where not exists (select 1 from inst.institution_links x where x.id = '6b6ec0a4-9cd1-3b67-8d0a-16357ca39d83'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'a470946c-7041-374c-9555-5c00ab4c639c'::uuid, v_d, 'c99b201a-8544-3409-92db-8ac2c71de0d1'::uuid, 12, (v_today - 58), 'B', 'monthly', true, 'demo', 'demo:743:inst:shg:011:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'a470946c-7041-374c-9555-5c00ab4c639c'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '30f8c7b5-a805-372f-ace1-e9f6ba30e0a0'::uuid, v_d, 'shg', v_v[5], 'DEMO-743-SHG-012', 'Demo SHG 012 (sample)', null, (v_today - 2439), 'active', 'demo', 'demo:743:inst:shg:012'
   where not exists (select 1 from inst.institutions x where x.id = '30f8c7b5-a805-372f-ace1-e9f6ba30e0a0'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'b776bfa4-4a34-390b-b49b-d9b02e093b7d'::uuid, v_d, '53e1270c-888b-35f6-b0bb-c3c16e1a2123'::uuid, '30f8c7b5-a805-372f-ace1-e9f6ba30e0a0'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:012:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'b776bfa4-4a34-390b-b49b-d9b02e093b7d'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '1bc6cf76-a2c2-3066-966c-271540b98614'::uuid, v_d, 'ms', v_m[2], 'DEMO-743-MS-02', 'Demo Mandal Samakhya 02 (sample)', 'డెమో మండల సమాఖ్య 02 (నమూనా)', (v_today - 4740), 'active', 'demo', 'demo:743:inst:ms:02'
   where not exists (select 1 from inst.institutions x where x.id = '1bc6cf76-a2c2-3066-966c-271540b98614'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'b33ff36a-f52f-3b0e-a565-96a8cc5be9d3'::uuid, v_d, '90424cc5-2e3b-36e1-9bdd-4fdf2b445be7'::uuid, '1bc6cf76-a2c2-3066-966c-271540b98614'::uuid, 'member_of', (v_today - 4700), 'Sample data for demonstration', 'demo', 'demo:743:inst:ms:02:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'b33ff36a-f52f-3b0e-a565-96a8cc5be9d3'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '58da9724-5e11-3c11-8fdc-314b4c84f613'::uuid, v_d, '1bc6cf76-a2c2-3066-966c-271540b98614'::uuid, 'macs', 'Sample registering authority (demo)', 'DEMO-REG-743-MS-02', (v_today - 4600), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:ms:02:reg:macs'
   where not exists (select 1 from inst.registrations x where x.id = '58da9724-5e11-3c11-8fdc-314b4c84f613'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '611dea2f-e1ba-3b6a-ad0f-a7817ed40ba1'::uuid, v_d, 'vo', v_v[7], 'DEMO-743-VO-04', 'Demo VO 04 (sample)', 'డెమో గ్రామ సమాఖ్య 04 (నమూనా)', (v_today - 3820), 'active', 'demo', 'demo:743:inst:vo:04'
   where not exists (select 1 from inst.institutions x where x.id = '611dea2f-e1ba-3b6a-ad0f-a7817ed40ba1'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '9f84bfa5-306b-363a-a7c6-c34c50a532e9'::uuid, v_d, '1bc6cf76-a2c2-3066-966c-271540b98614'::uuid, '611dea2f-e1ba-3b6a-ad0f-a7817ed40ba1'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:04:link'
   where not exists (select 1 from inst.institution_links x where x.id = '9f84bfa5-306b-363a-a7c6-c34c50a532e9'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '90bb9bd9-afc0-334c-a11e-48e3652982f4'::uuid, v_d, 'shg', v_v[7], 'DEMO-743-SHG-013', 'Demo SHG 013 (sample)', 'డెమో స్వయం సహాయక సంఘం 013 (నమూనా)', (v_today - 1183), 'active', 'demo', 'demo:743:inst:shg:013'
   where not exists (select 1 from inst.institutions x where x.id = '90bb9bd9-afc0-334c-a11e-48e3652982f4'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'da2db725-0a34-3164-baa4-a4198d949c0a'::uuid, v_d, '611dea2f-e1ba-3b6a-ad0f-a7817ed40ba1'::uuid, '90bb9bd9-afc0-334c-a11e-48e3652982f4'::uuid, 'member_of', (v_today - 1183), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:013:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'da2db725-0a34-3164-baa4-a4198d949c0a'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '8a1460f4-347d-3517-bd9f-8ce761ce0556'::uuid, v_d, '90bb9bd9-afc0-334c-a11e-48e3652982f4'::uuid, 14, (v_today - 54), 'C', 'fortnightly', false, 'demo', 'demo:743:inst:shg:013:details'
   where not exists (select 1 from inst.shg_details x where x.id = '8a1460f4-347d-3517-bd9f-8ce761ce0556'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'fc7851f3-9765-3246-ba9d-2bd57d1b29d9'::uuid, v_d, 'shg', v_v[7], null, 'Demo SHG 014 (sample)', 'డెమో స్వయం సహాయక సంఘం 014 (నమూనా)', (v_today - 1162), 'active', 'demo', 'demo:743:inst:shg:014'
   where not exists (select 1 from inst.institutions x where x.id = 'fc7851f3-9765-3246-ba9d-2bd57d1b29d9'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '525e1e57-542a-32cd-8b1f-b8891bd103ba'::uuid, v_d, '611dea2f-e1ba-3b6a-ad0f-a7817ed40ba1'::uuid, 'fc7851f3-9765-3246-ba9d-2bd57d1b29d9'::uuid, 'member_of', (v_today - 1162), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:014:link'
   where not exists (select 1 from inst.institution_links x where x.id = '525e1e57-542a-32cd-8b1f-b8891bd103ba'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'e008db7f-f461-3f6b-94a2-3f8b85e5ecf0'::uuid, v_d, 'fc7851f3-9765-3246-ba9d-2bd57d1b29d9'::uuid, 10, (v_today - 26), 'A', 'weekly', true, 'demo', 'demo:743:inst:shg:014:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'e008db7f-f461-3f6b-94a2-3f8b85e5ecf0'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '7e7b5119-856a-373a-af77-d12197ffd25b'::uuid, v_d, 'shg', v_v[7], 'DEMO-743-SHG-015', 'Demo SHG 015 (sample)', 'డెమో స్వయం సహాయక సంఘం 015 (నమూనా)', null, 'active', 'demo', 'demo:743:inst:shg:015'
   where not exists (select 1 from inst.institutions x where x.id = '7e7b5119-856a-373a-af77-d12197ffd25b'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'f686163d-e9e6-3305-9a5f-eb3dada37f4d'::uuid, v_d, '611dea2f-e1ba-3b6a-ad0f-a7817ed40ba1'::uuid, '7e7b5119-856a-373a-af77-d12197ffd25b'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:015:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'f686163d-e9e6-3305-9a5f-eb3dada37f4d'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'd5b255c5-a270-31f3-8572-2a5be8f4baa5'::uuid, v_d, '7e7b5119-856a-373a-af77-d12197ffd25b'::uuid, 15, (v_today - 22), 'C', 'fortnightly', true, 'demo', 'demo:743:inst:shg:015:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'd5b255c5-a270-31f3-8572-2a5be8f4baa5'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '31d89834-9d52-3c01-ae67-57e066ba06b2'::uuid, v_d, 'shg', v_v[7], 'DEMO-743-SHG-016', 'Demo SHG 016 (sample)', null, (v_today - 1910), 'active', 'demo', 'demo:743:inst:shg:016'
   where not exists (select 1 from inst.institutions x where x.id = '31d89834-9d52-3c01-ae67-57e066ba06b2'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '02418edb-8fd7-3444-9887-365317eaf247'::uuid, v_d, '611dea2f-e1ba-3b6a-ad0f-a7817ed40ba1'::uuid, '31d89834-9d52-3c01-ae67-57e066ba06b2'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:016:link'
   where not exists (select 1 from inst.institution_links x where x.id = '02418edb-8fd7-3444-9887-365317eaf247'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '4a3a61e4-25d9-39cd-9991-605352d24a77'::uuid, v_d, '31d89834-9d52-3c01-ae67-57e066ba06b2'::uuid, 10, (v_today - 47), 'C', 'fortnightly', true, 'demo', 'demo:743:inst:shg:016:details'
   where not exists (select 1 from inst.shg_details x where x.id = '4a3a61e4-25d9-39cd-9991-605352d24a77'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'b23a28dd-c976-3f9b-9953-1c43556522d1'::uuid, v_d, 'vo', v_v[9], 'DEMO-743-VO-05', 'Demo VO 05 (sample)', 'డెమో గ్రామ సమాఖ్య 05 (నమూనా)', (v_today - 3800), 'active', 'demo', 'demo:743:inst:vo:05'
   where not exists (select 1 from inst.institutions x where x.id = 'b23a28dd-c976-3f9b-9953-1c43556522d1'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '2568a9de-51be-3ffa-b3e1-ba12d1dfcf4f'::uuid, v_d, '1bc6cf76-a2c2-3066-966c-271540b98614'::uuid, 'b23a28dd-c976-3f9b-9953-1c43556522d1'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:05:link'
   where not exists (select 1 from inst.institution_links x where x.id = '2568a9de-51be-3ffa-b3e1-ba12d1dfcf4f'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select 'a60e99d6-ebe9-3f63-917f-74bdba24293c'::uuid, v_d, 'b23a28dd-c976-3f9b-9953-1c43556522d1'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-743-VO-05', (v_today - 3700), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:05:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = 'a60e99d6-ebe9-3f63-917f-74bdba24293c'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '3fc35df7-9b7a-3bee-a5c9-99a8e62700eb'::uuid, v_d, 'shg', v_v[9], 'DEMO-743-SHG-017', 'Demo SHG 017 (sample)', 'డెమో స్వయం సహాయక సంఘం 017 (నమూనా)', (v_today - 1752), 'active', 'demo', 'demo:743:inst:shg:017'
   where not exists (select 1 from inst.institutions x where x.id = '3fc35df7-9b7a-3bee-a5c9-99a8e62700eb'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e3248935-8089-3293-99d6-bf364e72f8cb'::uuid, v_d, 'b23a28dd-c976-3f9b-9953-1c43556522d1'::uuid, '3fc35df7-9b7a-3bee-a5c9-99a8e62700eb'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:017:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e3248935-8089-3293-99d6-bf364e72f8cb'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '64f853c7-4102-3713-9660-a81ceeb404fd'::uuid, v_d, '3fc35df7-9b7a-3bee-a5c9-99a8e62700eb'::uuid, 10, (v_today - 36), 'A', 'weekly', true, 'demo', 'demo:743:inst:shg:017:details'
   where not exists (select 1 from inst.shg_details x where x.id = '64f853c7-4102-3713-9660-a81ceeb404fd'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'c840e56c-88d9-3082-afad-289cf4600cc4'::uuid, v_d, 'shg', v_v[9], 'DEMO-743-SHG-018', 'Demo SHG 018 (sample)', 'డెమో స్వయం సహాయక సంఘం 018 (నమూనా)', (v_today - 3319), 'active', 'demo', 'demo:743:inst:shg:018'
   where not exists (select 1 from inst.institutions x where x.id = 'c840e56c-88d9-3082-afad-289cf4600cc4'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e70f941d-b597-33ff-9e83-f07716cd7735'::uuid, v_d, 'b23a28dd-c976-3f9b-9953-1c43556522d1'::uuid, 'c840e56c-88d9-3082-afad-289cf4600cc4'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:018:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e70f941d-b597-33ff-9e83-f07716cd7735'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'fac13876-a65b-347b-bbbe-40604d32de6c'::uuid, v_d, 'shg', v_v[9], 'DEMO-743-SHG-019', 'Demo SHG 019 (sample)', 'డెమో స్వయం సహాయక సంఘం 019 (నమూనా)', (v_today - 2754), 'active', 'demo', 'demo:743:inst:shg:019'
   where not exists (select 1 from inst.institutions x where x.id = 'fac13876-a65b-347b-bbbe-40604d32de6c'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '17ce36e2-5319-33c8-bb7f-bd2e334de7a3'::uuid, v_d, 'b23a28dd-c976-3f9b-9953-1c43556522d1'::uuid, 'fac13876-a65b-347b-bbbe-40604d32de6c'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:019:link'
   where not exists (select 1 from inst.institution_links x where x.id = '17ce36e2-5319-33c8-bb7f-bd2e334de7a3'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '1fa8d284-8013-37ed-84a2-acb87ce65ba5'::uuid, v_d, 'fac13876-a65b-347b-bbbe-40604d32de6c'::uuid, 11, (v_today - 45), 'A', 'fortnightly', true, 'demo', 'demo:743:inst:shg:019:details'
   where not exists (select 1 from inst.shg_details x where x.id = '1fa8d284-8013-37ed-84a2-acb87ce65ba5'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '0f9daca7-ec7f-3249-b29d-a8144bfff1c0'::uuid, v_d, 'shg', v_v[9], 'DEMO-743-SHG-020', 'Demo SHG 020 (sample)', null, null, 'active', 'demo', 'demo:743:inst:shg:020'
   where not exists (select 1 from inst.institutions x where x.id = '0f9daca7-ec7f-3249-b29d-a8144bfff1c0'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '16f7c0ae-37a3-374b-af20-d247e2d447d4'::uuid, v_d, 'b23a28dd-c976-3f9b-9953-1c43556522d1'::uuid, '0f9daca7-ec7f-3249-b29d-a8144bfff1c0'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:020:link'
   where not exists (select 1 from inst.institution_links x where x.id = '16f7c0ae-37a3-374b-af20-d247e2d447d4'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'c21b1bd7-1984-310a-8ebb-8e0dd63dac2e'::uuid, v_d, '0f9daca7-ec7f-3249-b29d-a8144bfff1c0'::uuid, 11, (v_today - 46), 'C', 'weekly', true, 'demo', 'demo:743:inst:shg:020:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'c21b1bd7-1984-310a-8ebb-8e0dd63dac2e'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '139da519-bf05-3d8a-80fd-e2ad0fe633c0'::uuid, v_d, 'vo', v_v[11], 'DEMO-743-VO-06', 'Demo VO 06 (sample)', 'డెమో గ్రామ సమాఖ్య 06 (నమూనా)', (v_today - 3780), 'active', 'demo', 'demo:743:inst:vo:06'
   where not exists (select 1 from inst.institutions x where x.id = '139da519-bf05-3d8a-80fd-e2ad0fe633c0'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '45eeacf8-0fec-3981-9ac9-8558e657b51e'::uuid, v_d, '1bc6cf76-a2c2-3066-966c-271540b98614'::uuid, '139da519-bf05-3d8a-80fd-e2ad0fe633c0'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:06:link'
   where not exists (select 1 from inst.institution_links x where x.id = '45eeacf8-0fec-3981-9ac9-8558e657b51e'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'b397866a-9554-3122-b196-e47790fb551c'::uuid, v_d, 'shg', v_v[11], null, 'Demo SHG 021 (sample)', 'డెమో స్వయం సహాయక సంఘం 021 (నమూనా)', (v_today - 2637), 'active', 'demo', 'demo:743:inst:shg:021'
   where not exists (select 1 from inst.institutions x where x.id = 'b397866a-9554-3122-b196-e47790fb551c'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'c898d1f1-7734-3f37-badd-007c4b8d6927'::uuid, v_d, '139da519-bf05-3d8a-80fd-e2ad0fe633c0'::uuid, 'b397866a-9554-3122-b196-e47790fb551c'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:021:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'c898d1f1-7734-3f37-badd-007c4b8d6927'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '5cbb5e49-34b8-3090-89a9-c5c85ed55d06'::uuid, v_d, 'b397866a-9554-3122-b196-e47790fb551c'::uuid, 14, (v_today - 35), 'C', 'fortnightly', true, 'demo', 'demo:743:inst:shg:021:details'
   where not exists (select 1 from inst.shg_details x where x.id = '5cbb5e49-34b8-3090-89a9-c5c85ed55d06'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '664a862d-fefb-34dd-bc81-94ac9a6e3f4b'::uuid, v_d, 'shg', v_v[11], 'DEMO-743-SHG-022', 'Demo SHG 022 (sample)', 'డెమో స్వయం సహాయక సంఘం 022 (నమూనా)', (v_today - 1995), 'active', 'demo', 'demo:743:inst:shg:022'
   where not exists (select 1 from inst.institutions x where x.id = '664a862d-fefb-34dd-bc81-94ac9a6e3f4b'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '12529519-183b-3920-95d1-764d6fdced10'::uuid, v_d, '139da519-bf05-3d8a-80fd-e2ad0fe633c0'::uuid, '664a862d-fefb-34dd-bc81-94ac9a6e3f4b'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:022:link'
   where not exists (select 1 from inst.institution_links x where x.id = '12529519-183b-3920-95d1-764d6fdced10'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '6b04882f-1694-3d25-bcc6-bbf3f4528e7a'::uuid, v_d, '664a862d-fefb-34dd-bc81-94ac9a6e3f4b'::uuid, 15, (v_today - 25), 'C', 'fortnightly', true, 'demo', 'demo:743:inst:shg:022:details'
   where not exists (select 1 from inst.shg_details x where x.id = '6b04882f-1694-3d25-bcc6-bbf3f4528e7a'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '29ad7a23-e496-3b0a-9c35-0c63f4a990d1'::uuid, v_d, 'shg', v_v[11], 'DEMO-743-SHG-023', 'Demo SHG 023 (sample)', 'డెమో స్వయం సహాయక సంఘం 023 (నమూనా)', (v_today - 1036), 'dormant', 'demo', 'demo:743:inst:shg:023'
   where not exists (select 1 from inst.institutions x where x.id = '29ad7a23-e496-3b0a-9c35-0c63f4a990d1'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'b0d0795a-0896-3e5b-88a4-628233b85f7d'::uuid, v_d, '139da519-bf05-3d8a-80fd-e2ad0fe633c0'::uuid, '29ad7a23-e496-3b0a-9c35-0c63f4a990d1'::uuid, 'member_of', (v_today - 1036), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:023:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'b0d0795a-0896-3e5b-88a4-628233b85f7d'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'ee79afd7-4cd4-35c2-9f65-80f7d21e73bc'::uuid, v_d, '29ad7a23-e496-3b0a-9c35-0c63f4a990d1'::uuid, 15, (v_today - 59), 'A', 'fortnightly', true, 'demo', 'demo:743:inst:shg:023:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'ee79afd7-4cd4-35c2-9f65-80f7d21e73bc'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '60f20bbb-9953-3fb6-965c-ae31231e2f6d'::uuid, v_d, 'shg', v_v[11], 'DEMO-743-SHG-024', 'Demo SHG 024 (sample)', null, (v_today - 1084), 'active', 'demo', 'demo:743:inst:shg:024'
   where not exists (select 1 from inst.institutions x where x.id = '60f20bbb-9953-3fb6-965c-ae31231e2f6d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e6ab9ae4-ae8f-3127-9689-ff6e022f00ac'::uuid, v_d, '139da519-bf05-3d8a-80fd-e2ad0fe633c0'::uuid, '60f20bbb-9953-3fb6-965c-ae31231e2f6d'::uuid, 'member_of', (v_today - 1084), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:024:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e6ab9ae4-ae8f-3127-9689-ff6e022f00ac'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '6520977d-0ba9-3485-99d0-71e6d93c7311'::uuid, v_d, 'ms', v_m[3], 'DEMO-743-MS-03', 'Demo Mandal Samakhya 03 (sample)', 'డెమో మండల సమాఖ్య 03 (నమూనా)', (v_today - 4710), 'active', 'demo', 'demo:743:inst:ms:03'
   where not exists (select 1 from inst.institutions x where x.id = '6520977d-0ba9-3485-99d0-71e6d93c7311'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '14d29093-7619-3c19-8a32-6d9172d0b2af'::uuid, v_d, '90424cc5-2e3b-36e1-9bdd-4fdf2b445be7'::uuid, '6520977d-0ba9-3485-99d0-71e6d93c7311'::uuid, 'member_of', (v_today - 4700), 'Sample data for demonstration', 'demo', 'demo:743:inst:ms:03:link'
   where not exists (select 1 from inst.institution_links x where x.id = '14d29093-7619-3c19-8a32-6d9172d0b2af'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select 'd4b9265a-7cfc-3ced-a8bf-8973c1d89043'::uuid, v_d, '6520977d-0ba9-3485-99d0-71e6d93c7311'::uuid, 'macs', 'Sample registering authority (demo)', 'DEMO-REG-743-MS-03', (v_today - 4600), 'due', 'Sample data for demonstration', 'demo', 'demo:743:inst:ms:03:reg:macs'
   where not exists (select 1 from inst.registrations x where x.id = 'd4b9265a-7cfc-3ced-a8bf-8973c1d89043'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '7b916c23-b4e9-314c-bb73-f7214957d74d'::uuid, v_d, 'vo', v_v[13], 'DEMO-743-VO-07', 'Demo VO 07 (sample)', 'డెమో గ్రామ సమాఖ్య 07 (నమూనా)', (v_today - 3760), 'active', 'demo', 'demo:743:inst:vo:07'
   where not exists (select 1 from inst.institutions x where x.id = '7b916c23-b4e9-314c-bb73-f7214957d74d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '167c8c94-fddf-3dab-9a1a-bf9ee56c60bc'::uuid, v_d, '6520977d-0ba9-3485-99d0-71e6d93c7311'::uuid, '7b916c23-b4e9-314c-bb73-f7214957d74d'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:07:link'
   where not exists (select 1 from inst.institution_links x where x.id = '167c8c94-fddf-3dab-9a1a-bf9ee56c60bc'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select 'f679569e-13c4-333c-b1a3-c1eceb090c12'::uuid, v_d, '7b916c23-b4e9-314c-bb73-f7214957d74d'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-743-VO-07', (v_today - 3700), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:07:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = 'f679569e-13c4-333c-b1a3-c1eceb090c12'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '092844c8-f360-38b0-84b7-9104db2a527b'::uuid, v_d, 'shg', v_v[13], 'DEMO-743-SHG-025', 'Demo SHG 025 (sample)', 'డెమో స్వయం సహాయక సంఘం 025 (నమూనా)', null, 'active', 'demo', 'demo:743:inst:shg:025'
   where not exists (select 1 from inst.institutions x where x.id = '092844c8-f360-38b0-84b7-9104db2a527b'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ce8bfe4f-360c-3c1d-9004-0ab3a6941baa'::uuid, v_d, '7b916c23-b4e9-314c-bb73-f7214957d74d'::uuid, '092844c8-f360-38b0-84b7-9104db2a527b'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:025:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ce8bfe4f-360c-3c1d-9004-0ab3a6941baa'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'fccbeebe-ba4b-38d7-8733-ffbdda6d0002'::uuid, v_d, '092844c8-f360-38b0-84b7-9104db2a527b'::uuid, 13, (v_today - 36), 'B', 'weekly', true, 'demo', 'demo:743:inst:shg:025:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'fccbeebe-ba4b-38d7-8733-ffbdda6d0002'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '59c86679-a104-3e6b-9fab-08489ac67b65'::uuid, v_d, 'shg', v_v[13], 'DEMO-743-SHG-026', 'Demo SHG 026 (sample)', 'డెమో స్వయం సహాయక సంఘం 026 (నమూనా)', (v_today - 1682), 'active', 'demo', 'demo:743:inst:shg:026'
   where not exists (select 1 from inst.institutions x where x.id = '59c86679-a104-3e6b-9fab-08489ac67b65'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'd942cd8e-f510-35dd-b92a-923f86c8f270'::uuid, v_d, '7b916c23-b4e9-314c-bb73-f7214957d74d'::uuid, '59c86679-a104-3e6b-9fab-08489ac67b65'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:026:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'd942cd8e-f510-35dd-b92a-923f86c8f270'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '98b9fcc5-82a6-3aaf-91b0-861ae657a898'::uuid, v_d, '59c86679-a104-3e6b-9fab-08489ac67b65'::uuid, 11, (v_today - 37), 'C', 'weekly', true, 'demo', 'demo:743:inst:shg:026:details'
   where not exists (select 1 from inst.shg_details x where x.id = '98b9fcc5-82a6-3aaf-91b0-861ae657a898'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '4cf6b26a-322a-35e7-b2ea-38011b431a9f'::uuid, v_d, 'shg', v_v[13], 'DEMO-743-SHG-027', 'Demo SHG 027 (sample)', 'డెమో స్వయం సహాయక సంఘం 027 (నమూనా)', (v_today - 523), 'active', 'demo', 'demo:743:inst:shg:027'
   where not exists (select 1 from inst.institutions x where x.id = '4cf6b26a-322a-35e7-b2ea-38011b431a9f'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '6fab141b-9f4a-3831-8681-1b70e0f63498'::uuid, v_d, '7b916c23-b4e9-314c-bb73-f7214957d74d'::uuid, '4cf6b26a-322a-35e7-b2ea-38011b431a9f'::uuid, 'member_of', (v_today - 523), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:027:link'
   where not exists (select 1 from inst.institution_links x where x.id = '6fab141b-9f4a-3831-8681-1b70e0f63498'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '7d89caab-aa2a-363a-8b09-5a05c1c783cd'::uuid, v_d, '4cf6b26a-322a-35e7-b2ea-38011b431a9f'::uuid, 12, (v_today - 30), 'A', 'fortnightly', false, 'demo', 'demo:743:inst:shg:027:details'
   where not exists (select 1 from inst.shg_details x where x.id = '7d89caab-aa2a-363a-8b09-5a05c1c783cd'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'bb5b63d6-e56e-3552-a3db-24c8c801f933'::uuid, v_d, 'shg', v_v[13], null, 'Demo SHG 028 (sample)', null, (v_today - 1854), 'active', 'demo', 'demo:743:inst:shg:028'
   where not exists (select 1 from inst.institutions x where x.id = 'bb5b63d6-e56e-3552-a3db-24c8c801f933'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'c19179a6-1db4-34c5-b65b-00ef51fef2c1'::uuid, v_d, '7b916c23-b4e9-314c-bb73-f7214957d74d'::uuid, 'bb5b63d6-e56e-3552-a3db-24c8c801f933'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:028:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'c19179a6-1db4-34c5-b65b-00ef51fef2c1'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '3c5f18a7-0034-33a7-8e05-3e1d8c23cff6'::uuid, v_d, 'bb5b63d6-e56e-3552-a3db-24c8c801f933'::uuid, 11, (v_today - 35), 'C', 'monthly', true, 'demo', 'demo:743:inst:shg:028:details'
   where not exists (select 1 from inst.shg_details x where x.id = '3c5f18a7-0034-33a7-8e05-3e1d8c23cff6'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '5c1fff1d-21bb-3f2d-9d14-5d57f3cd1808'::uuid, v_d, 'vo', v_v[15], 'DEMO-743-VO-08', 'Demo VO 08 (sample)', 'డెమో గ్రామ సమాఖ్య 08 (నమూనా)', (v_today - 3740), 'active', 'demo', 'demo:743:inst:vo:08'
   where not exists (select 1 from inst.institutions x where x.id = '5c1fff1d-21bb-3f2d-9d14-5d57f3cd1808'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'b54b3035-de7e-397d-acd2-eae25711142b'::uuid, v_d, '6520977d-0ba9-3485-99d0-71e6d93c7311'::uuid, '5c1fff1d-21bb-3f2d-9d14-5d57f3cd1808'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:08:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'b54b3035-de7e-397d-acd2-eae25711142b'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'd8f89178-bcc2-3a90-bd2e-ac4dfc08316d'::uuid, v_d, 'shg', v_v[15], 'DEMO-743-SHG-029', 'Demo SHG 029 (sample)', 'డెమో స్వయం సహాయక సంఘం 029 (నమూనా)', (v_today - 1855), 'active', 'demo', 'demo:743:inst:shg:029'
   where not exists (select 1 from inst.institutions x where x.id = 'd8f89178-bcc2-3a90-bd2e-ac4dfc08316d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '9ad4ac63-af89-3e21-bd58-4a089e8f06b6'::uuid, v_d, '5c1fff1d-21bb-3f2d-9d14-5d57f3cd1808'::uuid, 'd8f89178-bcc2-3a90-bd2e-ac4dfc08316d'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:029:link'
   where not exists (select 1 from inst.institution_links x where x.id = '9ad4ac63-af89-3e21-bd58-4a089e8f06b6'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '0b7d3fe6-b4b6-3086-8c6d-c92e2d71a6b2'::uuid, v_d, 'd8f89178-bcc2-3a90-bd2e-ac4dfc08316d'::uuid, 11, (v_today - 36), 'C', 'monthly', true, 'demo', 'demo:743:inst:shg:029:details'
   where not exists (select 1 from inst.shg_details x where x.id = '0b7d3fe6-b4b6-3086-8c6d-c92e2d71a6b2'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'be2ce42b-7730-353d-98d4-f64b64bdf4f8'::uuid, v_d, 'shg', v_v[15], 'DEMO-743-SHG-030', 'Demo SHG 030 (sample)', 'డెమో స్వయం సహాయక సంఘం 030 (నమూనా)', null, 'active', 'demo', 'demo:743:inst:shg:030'
   where not exists (select 1 from inst.institutions x where x.id = 'be2ce42b-7730-353d-98d4-f64b64bdf4f8'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '91d984ca-4ebc-3785-909b-66b1d46f0df8'::uuid, v_d, '5c1fff1d-21bb-3f2d-9d14-5d57f3cd1808'::uuid, 'be2ce42b-7730-353d-98d4-f64b64bdf4f8'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:030:link'
   where not exists (select 1 from inst.institution_links x where x.id = '91d984ca-4ebc-3785-909b-66b1d46f0df8'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '426950f6-09ff-3446-ada0-ebb90890f577'::uuid, v_d, 'shg', v_v[15], 'DEMO-743-SHG-031', 'Demo SHG 031 (sample)', 'డెమో స్వయం సహాయక సంఘం 031 (నమూనా)', (v_today - 2982), 'active', 'demo', 'demo:743:inst:shg:031'
   where not exists (select 1 from inst.institutions x where x.id = '426950f6-09ff-3446-ada0-ebb90890f577'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '4ac39fb5-6297-3a00-894c-44add8fa064d'::uuid, v_d, '5c1fff1d-21bb-3f2d-9d14-5d57f3cd1808'::uuid, '426950f6-09ff-3446-ada0-ebb90890f577'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:031:link'
   where not exists (select 1 from inst.institution_links x where x.id = '4ac39fb5-6297-3a00-894c-44add8fa064d'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '622ed7fe-839f-335c-9200-ad28eafd4a07'::uuid, v_d, '426950f6-09ff-3446-ada0-ebb90890f577'::uuid, 15, (v_today - 39), 'A', 'weekly', false, 'demo', 'demo:743:inst:shg:031:details'
   where not exists (select 1 from inst.shg_details x where x.id = '622ed7fe-839f-335c-9200-ad28eafd4a07'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '16de6b22-8138-3c90-aaf8-e2ea5c2216fb'::uuid, v_d, 'shg', v_v[15], 'DEMO-743-SHG-032', 'Demo SHG 032 (sample)', null, (v_today - 822), 'active', 'demo', 'demo:743:inst:shg:032'
   where not exists (select 1 from inst.institutions x where x.id = '16de6b22-8138-3c90-aaf8-e2ea5c2216fb'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '59ff0b44-0ca2-30cb-bf92-30b7ef74a539'::uuid, v_d, '5c1fff1d-21bb-3f2d-9d14-5d57f3cd1808'::uuid, '16de6b22-8138-3c90-aaf8-e2ea5c2216fb'::uuid, 'member_of', (v_today - 822), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:032:link'
   where not exists (select 1 from inst.institution_links x where x.id = '59ff0b44-0ca2-30cb-bf92-30b7ef74a539'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '3d745240-1786-3131-82b3-f0fee24802fa'::uuid, v_d, '16de6b22-8138-3c90-aaf8-e2ea5c2216fb'::uuid, 13, (v_today - 38), 'A', 'fortnightly', false, 'demo', 'demo:743:inst:shg:032:details'
   where not exists (select 1 from inst.shg_details x where x.id = '3d745240-1786-3131-82b3-f0fee24802fa'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'ba8fc099-f198-37d2-994b-c3828fb305a4'::uuid, v_d, 'vo', v_v[17], 'DEMO-743-VO-09', 'Demo VO 09 (sample)', 'డెమో గ్రామ సమాఖ్య 09 (నమూనా)', (v_today - 3720), 'active', 'demo', 'demo:743:inst:vo:09'
   where not exists (select 1 from inst.institutions x where x.id = 'ba8fc099-f198-37d2-994b-c3828fb305a4'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e5392af5-4634-33cf-978d-9a0f90a11162'::uuid, v_d, '6520977d-0ba9-3485-99d0-71e6d93c7311'::uuid, 'ba8fc099-f198-37d2-994b-c3828fb305a4'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:09:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e5392af5-4634-33cf-978d-9a0f90a11162'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '5b30dae2-705b-3378-99d4-09bf76eea4fb'::uuid, v_d, 'ba8fc099-f198-37d2-994b-c3828fb305a4'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-743-VO-09', (v_today - 3700), 'overdue', 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:09:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = '5b30dae2-705b-3378-99d4-09bf76eea4fb'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'aaa3bce4-5dfe-358b-bf96-b48e8dd2f12b'::uuid, v_d, 'shg', v_v[17], 'DEMO-743-SHG-033', 'Demo SHG 033 (sample)', 'డెమో స్వయం సహాయక సంఘం 033 (నమూనా)', (v_today - 2164), 'active', 'demo', 'demo:743:inst:shg:033'
   where not exists (select 1 from inst.institutions x where x.id = 'aaa3bce4-5dfe-358b-bf96-b48e8dd2f12b'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ba011896-e18a-3366-ad83-cf26dc9ff62f'::uuid, v_d, 'ba8fc099-f198-37d2-994b-c3828fb305a4'::uuid, 'aaa3bce4-5dfe-358b-bf96-b48e8dd2f12b'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:033:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ba011896-e18a-3366-ad83-cf26dc9ff62f'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '51506695-36af-3be7-b665-bf598da128a6'::uuid, v_d, 'aaa3bce4-5dfe-358b-bf96-b48e8dd2f12b'::uuid, 15, (v_today - 49), 'C', 'monthly', true, 'demo', 'demo:743:inst:shg:033:details'
   where not exists (select 1 from inst.shg_details x where x.id = '51506695-36af-3be7-b665-bf598da128a6'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '54674eaf-96d5-3c55-b98d-81e6017ecb20'::uuid, v_d, 'shg', v_v[17], 'DEMO-743-SHG-034', 'Demo SHG 034 (sample)', 'డెమో స్వయం సహాయక సంఘం 034 (నమూనా)', (v_today - 1762), 'active', 'demo', 'demo:743:inst:shg:034'
   where not exists (select 1 from inst.institutions x where x.id = '54674eaf-96d5-3c55-b98d-81e6017ecb20'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '41d29629-d6e3-31d9-a354-1d738438f008'::uuid, v_d, 'ba8fc099-f198-37d2-994b-c3828fb305a4'::uuid, '54674eaf-96d5-3c55-b98d-81e6017ecb20'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:034:link'
   where not exists (select 1 from inst.institution_links x where x.id = '41d29629-d6e3-31d9-a354-1d738438f008'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '1dce2076-8762-3c32-99c9-2ada0f9391dc'::uuid, v_d, '54674eaf-96d5-3c55-b98d-81e6017ecb20'::uuid, 10, (v_today - 15), 'A', 'fortnightly', true, 'demo', 'demo:743:inst:shg:034:details'
   where not exists (select 1 from inst.shg_details x where x.id = '1dce2076-8762-3c32-99c9-2ada0f9391dc'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '5d0ca239-12a7-35a7-8932-dfddf395d332'::uuid, v_d, 'shg', v_v[17], null, 'Demo SHG 035 (sample)', 'డెమో స్వయం సహాయక సంఘం 035 (నమూనా)', null, 'active', 'demo', 'demo:743:inst:shg:035'
   where not exists (select 1 from inst.institutions x where x.id = '5d0ca239-12a7-35a7-8932-dfddf395d332'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '78587084-9b3e-3cc3-8c15-94673deb559b'::uuid, v_d, 'ba8fc099-f198-37d2-994b-c3828fb305a4'::uuid, '5d0ca239-12a7-35a7-8932-dfddf395d332'::uuid, 'member_of', (v_today - 617), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:035:link'
   where not exists (select 1 from inst.institution_links x where x.id = '78587084-9b3e-3cc3-8c15-94673deb559b'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '62a39d46-21bc-3a06-9444-60b7a3736e52'::uuid, v_d, '5d0ca239-12a7-35a7-8932-dfddf395d332'::uuid, 11, (v_today - 22), 'A', 'weekly', true, 'demo', 'demo:743:inst:shg:035:details'
   where not exists (select 1 from inst.shg_details x where x.id = '62a39d46-21bc-3a06-9444-60b7a3736e52'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '6618cdab-d78a-3899-bf8e-c91c88a239c9'::uuid, v_d, 'shg', v_v[17], 'DEMO-743-SHG-036', 'Demo SHG 036 (sample)', null, (v_today - 3083), 'active', 'demo', 'demo:743:inst:shg:036'
   where not exists (select 1 from inst.institutions x where x.id = '6618cdab-d78a-3899-bf8e-c91c88a239c9'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '98ba3eda-f3c7-3eca-8322-fe44f079fa7e'::uuid, v_d, 'ba8fc099-f198-37d2-994b-c3828fb305a4'::uuid, '6618cdab-d78a-3899-bf8e-c91c88a239c9'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:036:link'
   where not exists (select 1 from inst.institution_links x where x.id = '98ba3eda-f3c7-3eca-8322-fe44f079fa7e'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '7b4f098c-b270-3f1b-8597-01041fa25724'::uuid, v_d, 'ms', v_m[4], 'DEMO-743-MS-04', 'Demo Mandal Samakhya 04 (sample)', 'డెమో మండల సమాఖ్య 04 (నమూనా)', (v_today - 4680), 'active', 'demo', 'demo:743:inst:ms:04'
   where not exists (select 1 from inst.institutions x where x.id = '7b4f098c-b270-3f1b-8597-01041fa25724'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '446e9e2a-55ae-36a0-bd25-e1f244183b25'::uuid, v_d, '90424cc5-2e3b-36e1-9bdd-4fdf2b445be7'::uuid, '7b4f098c-b270-3f1b-8597-01041fa25724'::uuid, 'member_of', (v_today - 4700), 'Sample data for demonstration', 'demo', 'demo:743:inst:ms:04:link'
   where not exists (select 1 from inst.institution_links x where x.id = '446e9e2a-55ae-36a0-bd25-e1f244183b25'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '548341f0-3b76-36e8-b281-d7f700c44aa5'::uuid, v_d, '7b4f098c-b270-3f1b-8597-01041fa25724'::uuid, 'macs', 'Sample registering authority (demo)', 'DEMO-REG-743-MS-04', (v_today - 4600), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:ms:04:reg:macs'
   where not exists (select 1 from inst.registrations x where x.id = '548341f0-3b76-36e8-b281-d7f700c44aa5'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'b1a70fbc-71b7-3ddd-bf16-25f846e21a67'::uuid, v_d, 'vo', v_v[19], 'DEMO-743-VO-10', 'Demo VO 10 (sample)', 'డెమో గ్రామ సమాఖ్య 10 (నమూనా)', (v_today - 3700), 'active', 'demo', 'demo:743:inst:vo:10'
   where not exists (select 1 from inst.institutions x where x.id = 'b1a70fbc-71b7-3ddd-bf16-25f846e21a67'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e8f38f03-d5bc-33bf-806a-e0dbcccd7dae'::uuid, v_d, '7b4f098c-b270-3f1b-8597-01041fa25724'::uuid, 'b1a70fbc-71b7-3ddd-bf16-25f846e21a67'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:10:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e8f38f03-d5bc-33bf-806a-e0dbcccd7dae'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '83c1b0bc-29dc-3a4d-8c09-c954142d17b1'::uuid, v_d, 'shg', v_v[19], 'DEMO-743-SHG-037', 'Demo SHG 037 (sample)', 'డెమో స్వయం సహాయక సంఘం 037 (నమూనా)', (v_today - 3092), 'active', 'demo', 'demo:743:inst:shg:037'
   where not exists (select 1 from inst.institutions x where x.id = '83c1b0bc-29dc-3a4d-8c09-c954142d17b1'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'd83e7fdf-285b-34f2-b602-36e3f3a1a4f7'::uuid, v_d, 'b1a70fbc-71b7-3ddd-bf16-25f846e21a67'::uuid, '83c1b0bc-29dc-3a4d-8c09-c954142d17b1'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:037:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'd83e7fdf-285b-34f2-b602-36e3f3a1a4f7'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'abca46c0-0654-335c-9098-527066c6dfca'::uuid, v_d, '83c1b0bc-29dc-3a4d-8c09-c954142d17b1'::uuid, 14, (v_today - 56), 'B', 'monthly', false, 'demo', 'demo:743:inst:shg:037:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'abca46c0-0654-335c-9098-527066c6dfca'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '2b6936b7-6d94-33e6-b41f-78d7503dac0c'::uuid, v_d, 'shg', v_v[19], 'DEMO-743-SHG-038', 'Demo SHG 038 (sample)', 'డెమో స్వయం సహాయక సంఘం 038 (నమూనా)', (v_today - 491), 'active', 'demo', 'demo:743:inst:shg:038'
   where not exists (select 1 from inst.institutions x where x.id = '2b6936b7-6d94-33e6-b41f-78d7503dac0c'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'bd9360b7-9f1e-3615-bad9-64b333024530'::uuid, v_d, 'b1a70fbc-71b7-3ddd-bf16-25f846e21a67'::uuid, '2b6936b7-6d94-33e6-b41f-78d7503dac0c'::uuid, 'member_of', (v_today - 491), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:038:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'bd9360b7-9f1e-3615-bad9-64b333024530'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'b4535d53-ea9c-3730-ae38-db2d7d5abb8b'::uuid, v_d, '2b6936b7-6d94-33e6-b41f-78d7503dac0c'::uuid, 12, (v_today - 45), 'A', 'monthly', true, 'demo', 'demo:743:inst:shg:038:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'b4535d53-ea9c-3730-ae38-db2d7d5abb8b'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '540bfad0-54dc-3e61-b3fc-8857e26ab1a5'::uuid, v_d, 'shg', v_v[19], 'DEMO-743-SHG-039', 'Demo SHG 039 (sample)', 'డెమో స్వయం సహాయక సంఘం 039 (నమూనా)', (v_today - 2384), 'active', 'demo', 'demo:743:inst:shg:039'
   where not exists (select 1 from inst.institutions x where x.id = '540bfad0-54dc-3e61-b3fc-8857e26ab1a5'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e4cad876-8c5c-34b7-9338-b039f8ef1e0f'::uuid, v_d, 'b1a70fbc-71b7-3ddd-bf16-25f846e21a67'::uuid, '540bfad0-54dc-3e61-b3fc-8857e26ab1a5'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:039:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e4cad876-8c5c-34b7-9338-b039f8ef1e0f'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'a42cd743-cd7f-3f57-b75e-67d9d46bd4a1'::uuid, v_d, '540bfad0-54dc-3e61-b3fc-8857e26ab1a5'::uuid, 10, (v_today - 33), 'B', 'fortnightly', true, 'demo', 'demo:743:inst:shg:039:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'a42cd743-cd7f-3f57-b75e-67d9d46bd4a1'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '2ce9dce1-89de-375a-93d8-1218f3eedb4e'::uuid, v_d, 'shg', v_v[19], 'DEMO-743-SHG-040', 'Demo SHG 040 (sample)', null, null, 'active', 'demo', 'demo:743:inst:shg:040'
   where not exists (select 1 from inst.institutions x where x.id = '2ce9dce1-89de-375a-93d8-1218f3eedb4e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '659da07f-8c1f-3908-a23b-78fe42afef31'::uuid, v_d, 'b1a70fbc-71b7-3ddd-bf16-25f846e21a67'::uuid, '2ce9dce1-89de-375a-93d8-1218f3eedb4e'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:040:link'
   where not exists (select 1 from inst.institution_links x where x.id = '659da07f-8c1f-3908-a23b-78fe42afef31'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '5de49438-9b10-3ded-861c-578ff7d24c5e'::uuid, v_d, '2ce9dce1-89de-375a-93d8-1218f3eedb4e'::uuid, 11, (v_today - 58), 'B', 'fortnightly', true, 'demo', 'demo:743:inst:shg:040:details'
   where not exists (select 1 from inst.shg_details x where x.id = '5de49438-9b10-3ded-861c-578ff7d24c5e'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '81afddde-2002-3098-93cc-d0f804bf225a'::uuid, v_d, 'vo', v_v[21], 'DEMO-743-VO-11', 'Demo VO 11 (sample)', 'డెమో గ్రామ సమాఖ్య 11 (నమూనా)', (v_today - 3680), 'active', 'demo', 'demo:743:inst:vo:11'
   where not exists (select 1 from inst.institutions x where x.id = '81afddde-2002-3098-93cc-d0f804bf225a'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '0b151857-2191-3e3d-9698-850d2f089edc'::uuid, v_d, '7b4f098c-b270-3f1b-8597-01041fa25724'::uuid, '81afddde-2002-3098-93cc-d0f804bf225a'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:11:link'
   where not exists (select 1 from inst.institution_links x where x.id = '0b151857-2191-3e3d-9698-850d2f089edc'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select 'b183e943-45fb-37ac-b073-2d86f6c0091a'::uuid, v_d, '81afddde-2002-3098-93cc-d0f804bf225a'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-743-VO-11', (v_today - 3700), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:11:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = 'b183e943-45fb-37ac-b073-2d86f6c0091a'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'bd050fb0-a98a-31ca-8973-baf7ee421f46'::uuid, v_d, 'shg', v_v[21], 'DEMO-743-SHG-041', 'Demo SHG 041 (sample)', 'డెమో స్వయం సహాయక సంఘం 041 (నమూనా)', (v_today - 1350), 'active', 'demo', 'demo:743:inst:shg:041'
   where not exists (select 1 from inst.institutions x where x.id = 'bd050fb0-a98a-31ca-8973-baf7ee421f46'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e9762060-5523-3bbb-81cc-56bbe1cbbc0c'::uuid, v_d, '81afddde-2002-3098-93cc-d0f804bf225a'::uuid, 'bd050fb0-a98a-31ca-8973-baf7ee421f46'::uuid, 'member_of', (v_today - 1350), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:041:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e9762060-5523-3bbb-81cc-56bbe1cbbc0c'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '97ee4f3a-e5ba-379d-bbdc-abd30aaaea75'::uuid, v_d, 'bd050fb0-a98a-31ca-8973-baf7ee421f46'::uuid, 15, (v_today - 22), 'C', 'weekly', true, 'demo', 'demo:743:inst:shg:041:details'
   where not exists (select 1 from inst.shg_details x where x.id = '97ee4f3a-e5ba-379d-bbdc-abd30aaaea75'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '89a2cef6-d204-37b2-bded-f9766788d406'::uuid, v_d, 'shg', v_v[21], null, 'Demo SHG 042 (sample)', 'డెమో స్వయం సహాయక సంఘం 042 (నమూనా)', (v_today - 1811), 'active', 'demo', 'demo:743:inst:shg:042'
   where not exists (select 1 from inst.institutions x where x.id = '89a2cef6-d204-37b2-bded-f9766788d406'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '10fd4014-6048-3e25-a57b-12b509a0757c'::uuid, v_d, '81afddde-2002-3098-93cc-d0f804bf225a'::uuid, '89a2cef6-d204-37b2-bded-f9766788d406'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:042:link'
   where not exists (select 1 from inst.institution_links x where x.id = '10fd4014-6048-3e25-a57b-12b509a0757c'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '7af55833-38c0-38fe-b91a-438ac26a80c5'::uuid, v_d, 'shg', v_v[21], 'DEMO-743-SHG-043', 'Demo SHG 043 (sample)', 'డెమో స్వయం సహాయక సంఘం 043 (నమూనా)', (v_today - 2145), 'active', 'demo', 'demo:743:inst:shg:043'
   where not exists (select 1 from inst.institutions x where x.id = '7af55833-38c0-38fe-b91a-438ac26a80c5'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ef72b166-48f1-3831-85b4-48a43722e5f9'::uuid, v_d, '81afddde-2002-3098-93cc-d0f804bf225a'::uuid, '7af55833-38c0-38fe-b91a-438ac26a80c5'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:043:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ef72b166-48f1-3831-85b4-48a43722e5f9'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'ac643a30-4999-3291-bca3-76a87346f0c4'::uuid, v_d, '7af55833-38c0-38fe-b91a-438ac26a80c5'::uuid, 11, (v_today - 29), 'B', 'monthly', true, 'demo', 'demo:743:inst:shg:043:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'ac643a30-4999-3291-bca3-76a87346f0c4'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'ea65cd06-97dc-387f-957f-0d8d185a2b3d'::uuid, v_d, 'shg', v_v[21], 'DEMO-743-SHG-044', 'Demo SHG 044 (sample)', null, (v_today - 417), 'active', 'demo', 'demo:743:inst:shg:044'
   where not exists (select 1 from inst.institutions x where x.id = 'ea65cd06-97dc-387f-957f-0d8d185a2b3d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'dfd0dcdd-98a8-3202-9e8f-1168832989d0'::uuid, v_d, '81afddde-2002-3098-93cc-d0f804bf225a'::uuid, 'ea65cd06-97dc-387f-957f-0d8d185a2b3d'::uuid, 'member_of', (v_today - 417), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:044:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'dfd0dcdd-98a8-3202-9e8f-1168832989d0'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'efe49d23-b003-347b-bfab-ece649f859ee'::uuid, v_d, 'ea65cd06-97dc-387f-957f-0d8d185a2b3d'::uuid, 10, (v_today - 54), 'B', 'weekly', true, 'demo', 'demo:743:inst:shg:044:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'efe49d23-b003-347b-bfab-ece649f859ee'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'dccc4b71-6976-31dc-bb0d-af210934139f'::uuid, v_d, 'vo', v_v[23], 'DEMO-743-VO-12', 'Demo VO 12 (sample)', 'డెమో గ్రామ సమాఖ్య 12 (నమూనా)', (v_today - 3660), 'active', 'demo', 'demo:743:inst:vo:12'
   where not exists (select 1 from inst.institutions x where x.id = 'dccc4b71-6976-31dc-bb0d-af210934139f'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '0889db16-8f90-3560-8cea-575fc8d0650c'::uuid, v_d, '7b4f098c-b270-3f1b-8597-01041fa25724'::uuid, 'dccc4b71-6976-31dc-bb0d-af210934139f'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:12:link'
   where not exists (select 1 from inst.institution_links x where x.id = '0889db16-8f90-3560-8cea-575fc8d0650c'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'a6513130-a98e-35ba-b77f-a7ee21a0cabd'::uuid, v_d, 'shg', v_v[23], 'DEMO-743-SHG-045', 'Demo SHG 045 (sample)', 'డెమో స్వయం సహాయక సంఘం 045 (నమూనా)', null, 'active', 'demo', 'demo:743:inst:shg:045'
   where not exists (select 1 from inst.institutions x where x.id = 'a6513130-a98e-35ba-b77f-a7ee21a0cabd'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '159e3d68-86ad-3d62-a086-f962becbcbd4'::uuid, v_d, 'dccc4b71-6976-31dc-bb0d-af210934139f'::uuid, 'a6513130-a98e-35ba-b77f-a7ee21a0cabd'::uuid, 'member_of', (v_today - 924), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:045:link'
   where not exists (select 1 from inst.institution_links x where x.id = '159e3d68-86ad-3d62-a086-f962becbcbd4'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'f020deb4-8eed-3c3f-9446-bccbc60efaaa'::uuid, v_d, 'a6513130-a98e-35ba-b77f-a7ee21a0cabd'::uuid, 15, (v_today - 18), 'C', 'weekly', true, 'demo', 'demo:743:inst:shg:045:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'f020deb4-8eed-3c3f-9446-bccbc60efaaa'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '6bdc3f34-7f98-38c1-ac17-ced8e4457eed'::uuid, v_d, 'shg', v_v[23], 'DEMO-743-SHG-046', 'Demo SHG 046 (sample)', 'డెమో స్వయం సహాయక సంఘం 046 (నమూనా)', (v_today - 1316), 'active', 'demo', 'demo:743:inst:shg:046'
   where not exists (select 1 from inst.institutions x where x.id = '6bdc3f34-7f98-38c1-ac17-ced8e4457eed'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e3c0dd61-21ad-3402-b3c0-a32f2717c58f'::uuid, v_d, 'dccc4b71-6976-31dc-bb0d-af210934139f'::uuid, '6bdc3f34-7f98-38c1-ac17-ced8e4457eed'::uuid, 'member_of', (v_today - 1316), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:046:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e3c0dd61-21ad-3402-b3c0-a32f2717c58f'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'ccd9ba7e-e76f-3a67-ab86-e95edfbb39eb'::uuid, v_d, '6bdc3f34-7f98-38c1-ac17-ced8e4457eed'::uuid, 10, (v_today - 22), 'B', 'weekly', false, 'demo', 'demo:743:inst:shg:046:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'ccd9ba7e-e76f-3a67-ab86-e95edfbb39eb'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'a4162401-02dc-382b-a81f-439932dd355a'::uuid, v_d, 'shg', v_v[23], 'DEMO-743-SHG-047', 'Demo SHG 047 (sample)', 'డెమో స్వయం సహాయక సంఘం 047 (నమూనా)', (v_today - 2578), 'active', 'demo', 'demo:743:inst:shg:047'
   where not exists (select 1 from inst.institutions x where x.id = 'a4162401-02dc-382b-a81f-439932dd355a'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '125bff19-3395-3d10-babf-ca232699c0d0'::uuid, v_d, 'dccc4b71-6976-31dc-bb0d-af210934139f'::uuid, 'a4162401-02dc-382b-a81f-439932dd355a'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:047:link'
   where not exists (select 1 from inst.institution_links x where x.id = '125bff19-3395-3d10-babf-ca232699c0d0'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '8d65d8f4-833c-33fb-82ab-579c54cf8f55'::uuid, v_d, 'a4162401-02dc-382b-a81f-439932dd355a'::uuid, 11, (v_today - 17), 'B', 'weekly', true, 'demo', 'demo:743:inst:shg:047:details'
   where not exists (select 1 from inst.shg_details x where x.id = '8d65d8f4-833c-33fb-82ab-579c54cf8f55'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '12b01097-7783-3a7f-b81f-0ee4571fd8c7'::uuid, v_d, 'shg', v_v[23], 'DEMO-743-SHG-048', 'Demo SHG 048 (sample)', null, (v_today - 2594), 'active', 'demo', 'demo:743:inst:shg:048'
   where not exists (select 1 from inst.institutions x where x.id = '12b01097-7783-3a7f-b81f-0ee4571fd8c7'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '4ceaf4ff-8dd6-3b02-bf66-2ff5360bc965'::uuid, v_d, 'dccc4b71-6976-31dc-bb0d-af210934139f'::uuid, '12b01097-7783-3a7f-b81f-0ee4571fd8c7'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:048:link'
   where not exists (select 1 from inst.institution_links x where x.id = '4ceaf4ff-8dd6-3b02-bf66-2ff5360bc965'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid, v_d, 'fpo', v_m[1], 'DEMO-743-FPO-01', 'Demo FPO 01 — sample', 'డెమో రైతు ఉత్పత్తిదారుల సంస్థ 01 (నమూనా)', (v_today - 1600), 'active', 'demo', 'demo:743:inst:fpo:01'
   where not exists (select 1 from inst.institutions x where x.id = 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '44bf46e4-3d6b-360e-aed9-a24893498884'::uuid, v_d, '736360a5-0e36-3c4a-9e52-08820ecb245e'::uuid, 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid, 'promoted_by', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:fpo:01:link'
   where not exists (select 1 from inst.institution_links x where x.id = '44bf46e4-3d6b-360e-aed9-a24893498884'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '80a43604-9557-34fb-a792-58608a9ceaa3'::uuid, v_d, 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid, 'companies_act_pc', 'Sample registering authority (demo)', 'DEMO-REG-743-FPO-01', (v_today - 1450), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:fpo:01:reg:company'
   where not exists (select 1 from inst.registrations x where x.id = '80a43604-9557-34fb-a792-58608a9ceaa3'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '47d8d14a-8703-336c-b164-a36426e49ed0'::uuid, v_d, 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid, 'gst', 'Sample tax authority (demo)', 'DEMO-GST-743-FPO-01', (v_today - 1300), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:fpo:01:reg:gst'
   where not exists (select 1 from inst.registrations x where x.id = '47d8d14a-8703-336c-b164-a36426e49ed0'::uuid);
  insert into inst.fpo_details (id, district_id, institution_id, legal_form, shareholders_count, women_shareholders_count, shareholders_as_of, share_capital_inr, commodities, ceo_in_place, turnover_inr, turnover_fy, source_system, source_record_id)
  select 'ce6fd4b2-e7b1-3e95-84b2-f7496ccac42f'::uuid, v_d, 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid, 'producer_company', 771, 616, (v_today - 30), 771000, array['Sample millets (demo)', 'Sample pulses (demo)']::text[], true, 3400000, proj.financial_year_of(v_today - 365), 'demo', 'demo:743:inst:fpo:01:details'
   where not exists (select 1 from inst.fpo_details x where x.id = 'ce6fd4b2-e7b1-3e95-84b2-f7496ccac42f'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'fea16822-4265-3b1f-90b2-bc6a24e3f1a4'::uuid, v_d, 'fpg', v_v[2], null, 'Demo FPG 01 (sample)', 'డెమో రైతు ఉత్పత్తిదారుల బృందం 01 (నమూనా)', (v_today - 1110), 'active', 'demo', 'demo:743:inst:fpg:01'
   where not exists (select 1 from inst.institutions x where x.id = 'fea16822-4265-3b1f-90b2-bc6a24e3f1a4'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'a5ad8509-dc18-35d4-9790-2a5ac250818f'::uuid, v_d, 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid, 'fea16822-4265-3b1f-90b2-bc6a24e3f1a4'::uuid, 'member_of', (v_today - 1010), 'Sample data for demonstration', 'demo', 'demo:743:inst:fpg:01:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'a5ad8509-dc18-35d4-9790-2a5ac250818f'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'ef9a0274-180b-362e-8ea8-75a5e5fb0f7e'::uuid, v_d, 'fpg', v_v[3], null, 'Demo FPG 02 (sample)', 'డెమో రైతు ఉత్పత్తిదారుల బృందం 02 (నమూనా)', (v_today - 1020), 'active', 'demo', 'demo:743:inst:fpg:02'
   where not exists (select 1 from inst.institutions x where x.id = 'ef9a0274-180b-362e-8ea8-75a5e5fb0f7e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '57729788-17df-3aa8-9649-38385f55c8cc'::uuid, v_d, 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid, 'ef9a0274-180b-362e-8ea8-75a5e5fb0f7e'::uuid, 'member_of', (v_today - 920), 'Sample data for demonstration', 'demo', 'demo:743:inst:fpg:02:link'
   where not exists (select 1 from inst.institution_links x where x.id = '57729788-17df-3aa8-9649-38385f55c8cc'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '63facfdc-3548-3f50-a79a-ec642a3a599f'::uuid, v_d, 'fpo', v_m[2], 'DEMO-743-FPO-02', 'Demo FPO 02 — sample', 'డెమో రైతు ఉత్పత్తిదారుల సంస్థ 02 (నమూనా)', (v_today - 1400), 'active', 'demo', 'demo:743:inst:fpo:02'
   where not exists (select 1 from inst.institutions x where x.id = '63facfdc-3548-3f50-a79a-ec642a3a599f'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'd1280c7f-0e34-3b23-8988-596137528345'::uuid, v_d, '1bc6cf76-a2c2-3066-966c-271540b98614'::uuid, '63facfdc-3548-3f50-a79a-ec642a3a599f'::uuid, 'promoted_by', (v_today - 1300), 'Sample data for demonstration', 'demo', 'demo:743:inst:fpo:02:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'd1280c7f-0e34-3b23-8988-596137528345'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '80503333-4318-3f00-bf05-93ea9c8ccf80'::uuid, v_d, '63facfdc-3548-3f50-a79a-ec642a3a599f'::uuid, 'companies_act_pc', 'Sample registering authority (demo)', 'DEMO-REG-743-FPO-02', (v_today - 1250), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:fpo:02:reg:company'
   where not exists (select 1 from inst.registrations x where x.id = '80503333-4318-3f00-bf05-93ea9c8ccf80'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select 'f43d4e36-8ea5-39e1-b5c0-a0e9bff28d7e'::uuid, v_d, '63facfdc-3548-3f50-a79a-ec642a3a599f'::uuid, 'gst', 'Sample tax authority (demo)', 'DEMO-GST-743-FPO-02', (v_today - 1100), 'due', 'Sample data for demonstration', 'demo', 'demo:743:inst:fpo:02:reg:gst'
   where not exists (select 1 from inst.registrations x where x.id = 'f43d4e36-8ea5-39e1-b5c0-a0e9bff28d7e'::uuid);
  insert into inst.fpo_details (id, district_id, institution_id, legal_form, shareholders_count, women_shareholders_count, shareholders_as_of, share_capital_inr, commodities, ceo_in_place, turnover_inr, turnover_fy, source_system, source_record_id)
  select '0829e38d-d454-376d-a9be-56331062247c'::uuid, v_d, '63facfdc-3548-3f50-a79a-ec642a3a599f'::uuid, 'producer_company', 889, 837, (v_today - 30), 889000, array['Sample turmeric (demo)', 'Sample vegetables (demo)']::text[], false, 4600000, proj.financial_year_of(v_today - 365), 'demo', 'demo:743:inst:fpo:02:details'
   where not exists (select 1 from inst.fpo_details x where x.id = '0829e38d-d454-376d-a9be-56331062247c'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '3d23708e-fafa-3972-8231-fb07fc6e3888'::uuid, v_d, 'fpg', v_v[8], null, 'Demo FPG 03 (sample)', 'డెమో రైతు ఉత్పత్తిదారుల బృందం 03 (నమూనా)', (v_today - 1110), 'active', 'demo', 'demo:743:inst:fpg:03'
   where not exists (select 1 from inst.institutions x where x.id = '3d23708e-fafa-3972-8231-fb07fc6e3888'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'dc81cf1b-43bb-3045-9ff0-bb57758131f8'::uuid, v_d, '63facfdc-3548-3f50-a79a-ec642a3a599f'::uuid, '3d23708e-fafa-3972-8231-fb07fc6e3888'::uuid, 'member_of', (v_today - 1010), 'Sample data for demonstration', 'demo', 'demo:743:inst:fpg:03:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'dc81cf1b-43bb-3045-9ff0-bb57758131f8'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '92c50308-e62e-3c85-82c9-7e593e553d35'::uuid, v_d, 'fpg', v_v[9], null, 'Demo FPG 04 (sample)', 'డెమో రైతు ఉత్పత్తిదారుల బృందం 04 (నమూనా)', (v_today - 1020), 'active', 'demo', 'demo:743:inst:fpg:04'
   where not exists (select 1 from inst.institutions x where x.id = '92c50308-e62e-3c85-82c9-7e593e553d35'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'd9f36980-674a-3823-8bbc-3623fa733295'::uuid, v_d, '63facfdc-3548-3f50-a79a-ec642a3a599f'::uuid, '92c50308-e62e-3c85-82c9-7e593e553d35'::uuid, 'member_of', (v_today - 920), 'Sample data for demonstration', 'demo', 'demo:743:inst:fpg:04:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'd9f36980-674a-3823-8bbc-3623fa733295'::uuid);

  -- Verify a share of the records (no data change in the same step, as the trust guard requires).
  update inst.registrations set trust_level = 'verified' where institution_id in ('90424cc5-2e3b-36e1-9bdd-4fdf2b445be7'::uuid, '736360a5-0e36-3c4a-9e52-08820ecb245e'::uuid, '1bc6cf76-a2c2-3066-966c-271540b98614'::uuid, 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid, '2b690bd8-fea3-3319-a6f7-ed003eba211e'::uuid, '53e1270c-888b-35f6-b0bb-c3c16e1a2123'::uuid, 'b23a28dd-c976-3f9b-9953-1c43556522d1'::uuid, '7b916c23-b4e9-314c-bb73-f7214957d74d'::uuid, 'ba8fc099-f198-37d2-994b-c3828fb305a4'::uuid, '81afddde-2002-3098-93cc-d0f804bf225a'::uuid, 'd530e111-944f-3975-9e91-3fb1ea432a5c'::uuid, '711c49e6-18e9-32d7-ab69-0ba487c3626d'::uuid, 'abb38c9c-c988-3652-be10-f19144365f9d'::uuid, '30f8c7b5-a805-372f-ace1-e9f6ba30e0a0'::uuid, '7e7b5119-856a-373a-af77-d12197ffd25b'::uuid, 'c840e56c-88d9-3082-afad-289cf4600cc4'::uuid, 'b397866a-9554-3122-b196-e47790fb551c'::uuid, '60f20bbb-9953-3fb6-965c-ae31231e2f6d'::uuid, '4cf6b26a-322a-35e7-b2ea-38011b431a9f'::uuid, 'be2ce42b-7730-353d-98d4-f64b64bdf4f8'::uuid, 'aaa3bce4-5dfe-358b-bf96-b48e8dd2f12b'::uuid, '6618cdab-d78a-3899-bf8e-c91c88a239c9'::uuid, '540bfad0-54dc-3e61-b3fc-8857e26ab1a5'::uuid, '89a2cef6-d204-37b2-bded-f9766788d406'::uuid, 'a6513130-a98e-35ba-b77f-a7ee21a0cabd'::uuid, '12b01097-7783-3a7f-b81f-0ee4571fd8c7'::uuid) and source_system = 'demo' and trust_level = 'reported';
  update inst.shg_details set trust_level = 'verified' where institution_id in ('90424cc5-2e3b-36e1-9bdd-4fdf2b445be7'::uuid, '736360a5-0e36-3c4a-9e52-08820ecb245e'::uuid, '1bc6cf76-a2c2-3066-966c-271540b98614'::uuid, 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid, '2b690bd8-fea3-3319-a6f7-ed003eba211e'::uuid, '53e1270c-888b-35f6-b0bb-c3c16e1a2123'::uuid, 'b23a28dd-c976-3f9b-9953-1c43556522d1'::uuid, '7b916c23-b4e9-314c-bb73-f7214957d74d'::uuid, 'ba8fc099-f198-37d2-994b-c3828fb305a4'::uuid, '81afddde-2002-3098-93cc-d0f804bf225a'::uuid, 'd530e111-944f-3975-9e91-3fb1ea432a5c'::uuid, '711c49e6-18e9-32d7-ab69-0ba487c3626d'::uuid, 'abb38c9c-c988-3652-be10-f19144365f9d'::uuid, '30f8c7b5-a805-372f-ace1-e9f6ba30e0a0'::uuid, '7e7b5119-856a-373a-af77-d12197ffd25b'::uuid, 'c840e56c-88d9-3082-afad-289cf4600cc4'::uuid, 'b397866a-9554-3122-b196-e47790fb551c'::uuid, '60f20bbb-9953-3fb6-965c-ae31231e2f6d'::uuid, '4cf6b26a-322a-35e7-b2ea-38011b431a9f'::uuid, 'be2ce42b-7730-353d-98d4-f64b64bdf4f8'::uuid, 'aaa3bce4-5dfe-358b-bf96-b48e8dd2f12b'::uuid, '6618cdab-d78a-3899-bf8e-c91c88a239c9'::uuid, '540bfad0-54dc-3e61-b3fc-8857e26ab1a5'::uuid, '89a2cef6-d204-37b2-bded-f9766788d406'::uuid, 'a6513130-a98e-35ba-b77f-a7ee21a0cabd'::uuid, '12b01097-7783-3a7f-b81f-0ee4571fd8c7'::uuid) and source_system = 'demo' and trust_level = 'reported';
  update inst.fpo_details set trust_level = 'verified' where institution_id in ('90424cc5-2e3b-36e1-9bdd-4fdf2b445be7'::uuid, '736360a5-0e36-3c4a-9e52-08820ecb245e'::uuid, '1bc6cf76-a2c2-3066-966c-271540b98614'::uuid, 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid, '2b690bd8-fea3-3319-a6f7-ed003eba211e'::uuid, '53e1270c-888b-35f6-b0bb-c3c16e1a2123'::uuid, 'b23a28dd-c976-3f9b-9953-1c43556522d1'::uuid, '7b916c23-b4e9-314c-bb73-f7214957d74d'::uuid, 'ba8fc099-f198-37d2-994b-c3828fb305a4'::uuid, '81afddde-2002-3098-93cc-d0f804bf225a'::uuid, 'd530e111-944f-3975-9e91-3fb1ea432a5c'::uuid, '711c49e6-18e9-32d7-ab69-0ba487c3626d'::uuid, 'abb38c9c-c988-3652-be10-f19144365f9d'::uuid, '30f8c7b5-a805-372f-ace1-e9f6ba30e0a0'::uuid, '7e7b5119-856a-373a-af77-d12197ffd25b'::uuid, 'c840e56c-88d9-3082-afad-289cf4600cc4'::uuid, 'b397866a-9554-3122-b196-e47790fb551c'::uuid, '60f20bbb-9953-3fb6-965c-ae31231e2f6d'::uuid, '4cf6b26a-322a-35e7-b2ea-38011b431a9f'::uuid, 'be2ce42b-7730-353d-98d4-f64b64bdf4f8'::uuid, 'aaa3bce4-5dfe-358b-bf96-b48e8dd2f12b'::uuid, '6618cdab-d78a-3899-bf8e-c91c88a239c9'::uuid, '540bfad0-54dc-3e61-b3fc-8857e26ab1a5'::uuid, '89a2cef6-d204-37b2-bded-f9766788d406'::uuid, 'a6513130-a98e-35ba-b77f-a7ee21a0cabd'::uuid, '12b01097-7783-3a7f-b81f-0ee4571fd8c7'::uuid) and source_system = 'demo' and trust_level = 'reported';
  update inst.institutions set trust_level = 'verified' where id in ('90424cc5-2e3b-36e1-9bdd-4fdf2b445be7'::uuid, '736360a5-0e36-3c4a-9e52-08820ecb245e'::uuid, '1bc6cf76-a2c2-3066-966c-271540b98614'::uuid, 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid, '2b690bd8-fea3-3319-a6f7-ed003eba211e'::uuid, '53e1270c-888b-35f6-b0bb-c3c16e1a2123'::uuid, 'b23a28dd-c976-3f9b-9953-1c43556522d1'::uuid, '7b916c23-b4e9-314c-bb73-f7214957d74d'::uuid, 'ba8fc099-f198-37d2-994b-c3828fb305a4'::uuid, '81afddde-2002-3098-93cc-d0f804bf225a'::uuid, 'd530e111-944f-3975-9e91-3fb1ea432a5c'::uuid, '711c49e6-18e9-32d7-ab69-0ba487c3626d'::uuid, 'abb38c9c-c988-3652-be10-f19144365f9d'::uuid, '30f8c7b5-a805-372f-ace1-e9f6ba30e0a0'::uuid, '7e7b5119-856a-373a-af77-d12197ffd25b'::uuid, 'c840e56c-88d9-3082-afad-289cf4600cc4'::uuid, 'b397866a-9554-3122-b196-e47790fb551c'::uuid, '60f20bbb-9953-3fb6-965c-ae31231e2f6d'::uuid, '4cf6b26a-322a-35e7-b2ea-38011b431a9f'::uuid, 'be2ce42b-7730-353d-98d4-f64b64bdf4f8'::uuid, 'aaa3bce4-5dfe-358b-bf96-b48e8dd2f12b'::uuid, '6618cdab-d78a-3899-bf8e-c91c88a239c9'::uuid, '540bfad0-54dc-3e61-b3fc-8857e26ab1a5'::uuid, '89a2cef6-d204-37b2-bded-f9766788d406'::uuid, 'a6513130-a98e-35ba-b77f-a7ee21a0cabd'::uuid, '12b01097-7783-3a7f-b81f-0ee4571fd8c7'::uuid) and source_system = 'demo' and trust_level = 'reported';

  -- Custom Hiring Centres: equipment, rate cards, a month of hire log entries (hirer "Sample hirer" or blank), maintenance.
  insert into chc.centres (id, district_id, geo_unit_id, name_en, name_te, managed_by_kind, managed_by_institution_id, opened_on, committee_formed_on, committee_size, committee_note, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, v_d, v_m[1], 'Demo Custom Hiring Centre 01 (sample)', 'డెమో కస్టమ్ హైరింగ్ సెంటర్ 01 (నమూనా)', 'fpo', 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid, (v_today - 720), (v_today - 750), 7, 'Sample data for demonstration (counts only)', 'operational', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:01'
   where not exists (select 1 from chc.centres x where x.id = 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select '2cdfbbf7-d5a6-3d0b-9ab9-d54e36d4f46e'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, v_d, 'tractor', 'Demo tractor 01 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', 'DEMO-01', 330000, (v_today - 710), 'good', true, null, null, 'verified', now(), 'demo', 'demo:743:chc:01:eq:01'
   where not exists (select 1 from chc.equipment x where x.id = '2cdfbbf7-d5a6-3d0b-9ab9-d54e36d4f46e'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '801053de-de47-3b9e-9a4f-32e3f79a8701'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, v_d, 'tractor', 'hour', 800, 1000, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:01:rate:tractor'
   where not exists (select 1 from chc.rate_cards x where x.id = '801053de-de47-3b9e-9a4f-32e3f79a8701'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select '5b52addb-d002-38fc-b6e6-617adc935ae5'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, v_d, 'rotavator', 'Demo rotavator 02 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 550000, (v_today - 710), 'new', true, null, null, 'verified', now(), 'demo', 'demo:743:chc:01:eq:02'
   where not exists (select 1 from chc.equipment x where x.id = '5b52addb-d002-38fc-b6e6-617adc935ae5'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '981d58f4-8687-3aad-aa94-99956affe667'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, v_d, 'rotavator', 'acre', 1100, 1400, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:01:rate:rotavator'
   where not exists (select 1 from chc.rate_cards x where x.id = '981d58f4-8687-3aad-aa94-99956affe667'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select 'a0d22f85-2442-38a3-8ed0-c3b2cb153384'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, v_d, 'power_tiller', 'Demo power tiller 03 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 220000, (v_today - 710), 'good', true, null, null, 'verified', now(), 'demo', 'demo:743:chc:01:eq:03'
   where not exists (select 1 from chc.equipment x where x.id = 'a0d22f85-2442-38a3-8ed0-c3b2cb153384'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select 'd7839b5e-60a4-3604-8750-0c151108cc39'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, v_d, 'power_tiller', 'hour', 450, 600, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:01:rate:power_tiller'
   where not exists (select 1 from chc.rate_cards x where x.id = 'd7839b5e-60a4-3604-8750-0c151108cc39'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select 'a62c7c72-d0e7-3850-8252-6471ae532f70'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, v_d, 'sprayer', 'Demo sprayer 04 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 580000, (v_today - 710), 'new', true, null, null, 'verified', now(), 'demo', 'demo:743:chc:01:eq:04'
   where not exists (select 1 from chc.equipment x where x.id = 'a62c7c72-d0e7-3850-8252-6471ae532f70'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '812c400c-c912-3a8c-be7b-7083ccd58725'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, v_d, 'sprayer', 'day', 250, 350, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:01:rate:sprayer'
   where not exists (select 1 from chc.rate_cards x where x.id = '812c400c-c912-3a8c-be7b-7083ccd58725'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select 'bb55542e-cbb3-301d-b4e0-7f682804bb69'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, v_d, 'thresher', 'Demo thresher 05 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 310000, (v_today - 710), 'poor', false, 'repair_pending', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:01:eq:05'
   where not exists (select 1 from chc.equipment x where x.id = 'bb55542e-cbb3-301d-b4e0-7f682804bb69'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select 'f3b6eee2-3037-3e6a-800d-7a5f950cf170'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, v_d, 'thresher', 'hour', 650, 800, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:01:rate:thresher'
   where not exists (select 1 from chc.rate_cards x where x.id = 'f3b6eee2-3037-3e6a-800d-7a5f950cf170'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'c400927c-520d-37f4-ae67-be5c440c8881'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, '2cdfbbf7-d5a6-3d0b-9ab9-d54e36d4f46e'::uuid, v_d, (v_today - 1), 7, 'hour', 800, 5600, 5600, null, v_v[2], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:01:hire:01'
   where not exists (select 1 from chc.bookings x where x.id = 'c400927c-520d-37f4-ae67-be5c440c8881'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '2a8a21a6-0088-3de0-b4c5-b543e9716342'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, '5b52addb-d002-38fc-b6e6-617adc935ae5'::uuid, v_d, (v_today - 3), 3, 'acre', 1100, 3300, 3300, 'Sample hirer', v_v[3], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:01:hire:02'
   where not exists (select 1 from chc.bookings x where x.id = '2a8a21a6-0088-3de0-b4c5-b543e9716342'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '8d1414f6-bc91-32ed-936e-069c15368a20'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, 'a0d22f85-2442-38a3-8ed0-c3b2cb153384'::uuid, v_d, (v_today - 5), 6, 'hour', 450, 2700, 2700, null, v_v[4], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:01:hire:03'
   where not exists (select 1 from chc.bookings x where x.id = '8d1414f6-bc91-32ed-936e-069c15368a20'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'e37780ae-633f-32a3-9018-001b4d283225'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, 'a62c7c72-d0e7-3850-8252-6471ae532f70'::uuid, v_d, (v_today - 7), 3, 'day', 250, 750, 375, 'Sample hirer', v_v[5], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:01:hire:04'
   where not exists (select 1 from chc.bookings x where x.id = 'e37780ae-633f-32a3-9018-001b4d283225'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '00517ab7-d305-39ba-897b-a87be73357cb'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, '2cdfbbf7-d5a6-3d0b-9ab9-d54e36d4f46e'::uuid, v_d, (v_today - 9), 2, 'hour', 800, 1600, 1600, null, v_v[6], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:01:hire:05'
   where not exists (select 1 from chc.bookings x where x.id = '00517ab7-d305-39ba-897b-a87be73357cb'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'aa8613f1-131e-31ea-a13f-8d00d84b0528'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, '5b52addb-d002-38fc-b6e6-617adc935ae5'::uuid, v_d, (v_today - 11), 7, 'acre', 1100, 7700, 7700, 'Sample hirer', v_v[1], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:01:hire:06'
   where not exists (select 1 from chc.bookings x where x.id = 'aa8613f1-131e-31ea-a13f-8d00d84b0528'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '68e766c2-6102-31be-8e93-8fdbda1865a7'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, 'a0d22f85-2442-38a3-8ed0-c3b2cb153384'::uuid, v_d, (v_today - 13), 8, 'hour', 450, 3600, 3600, null, v_v[2], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:01:hire:07'
   where not exists (select 1 from chc.bookings x where x.id = '68e766c2-6102-31be-8e93-8fdbda1865a7'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '5972a6a9-606a-3e03-a746-5f8c16ea9d38'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, 'a62c7c72-d0e7-3850-8252-6471ae532f70'::uuid, v_d, (v_today - 15), 8, 'day', 250, 2000, 1000, 'Sample hirer', v_v[3], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:01:hire:08'
   where not exists (select 1 from chc.bookings x where x.id = '5972a6a9-606a-3e03-a746-5f8c16ea9d38'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '5058caa5-08ca-30d3-aa7d-baeafa4b8eef'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, '2cdfbbf7-d5a6-3d0b-9ab9-d54e36d4f46e'::uuid, v_d, (v_today - 17), 6, 'hour', 800, 0, 0, null, v_v[4], 'cancelled', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:01:hire:09'
   where not exists (select 1 from chc.bookings x where x.id = '5058caa5-08ca-30d3-aa7d-baeafa4b8eef'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'aab1f916-0c13-3633-8d72-9931c6149ab8'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, '5b52addb-d002-38fc-b6e6-617adc935ae5'::uuid, v_d, (v_today - 19), 7, 'acre', 1100, 7700, 7700, 'Sample hirer', v_v[5], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:01:hire:10'
   where not exists (select 1 from chc.bookings x where x.id = 'aab1f916-0c13-3633-8d72-9931c6149ab8'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '947c5fcd-8b11-30af-a587-cff05273c4ec'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, 'a0d22f85-2442-38a3-8ed0-c3b2cb153384'::uuid, v_d, (v_today - 21), 4, 'hour', 450, 1800, 1800, null, v_v[6], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:01:hire:11'
   where not exists (select 1 from chc.bookings x where x.id = '947c5fcd-8b11-30af-a587-cff05273c4ec'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'f6777151-db8b-319e-a33b-645cf425f210'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, 'a62c7c72-d0e7-3850-8252-6471ae532f70'::uuid, v_d, (v_today - 23), 1, 'day', 250, 250, 125, 'Sample hirer', v_v[1], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:01:hire:12'
   where not exists (select 1 from chc.bookings x where x.id = 'f6777151-db8b-319e-a33b-645cf425f210'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '0f70441d-3703-3651-bc9f-c06b014f5d6f'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, '2cdfbbf7-d5a6-3d0b-9ab9-d54e36d4f46e'::uuid, v_d, (v_today - 25), 6, 'hour', 800, 4800, 4800, null, v_v[2], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:01:hire:13'
   where not exists (select 1 from chc.bookings x where x.id = '0f70441d-3703-3651-bc9f-c06b014f5d6f'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '38ed77f6-66df-3e90-bff3-f4e78e7f4d08'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, '5b52addb-d002-38fc-b6e6-617adc935ae5'::uuid, v_d, (v_today - 27), 2, 'acre', 1100, 2200, 2200, 'Sample hirer', v_v[3], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:01:hire:14'
   where not exists (select 1 from chc.bookings x where x.id = '38ed77f6-66df-3e90-bff3-f4e78e7f4d08'::uuid);
  insert into chc.maintenance (id, centre_id, equipment_id, district_id, kind, started_on, completed_on, downtime_days, cost, description, done_by, source_system, source_record_id)
  select '91167869-e469-38ae-9e2b-fc0cc2427899'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, '2cdfbbf7-d5a6-3d0b-9ab9-d54e36d4f46e'::uuid, v_d, 'service', (v_today - 45), (v_today - 44), 1, 3500, 'Routine service (sample). Sample data for demonstration', 'Sample workshop (demo)', 'demo', 'demo:743:chc:01:mnt:01'
   where not exists (select 1 from chc.maintenance x where x.id = '91167869-e469-38ae-9e2b-fc0cc2427899'::uuid);
  insert into chc.maintenance (id, centre_id, equipment_id, district_id, kind, started_on, completed_on, downtime_days, cost, description, done_by, source_system, source_record_id)
  select '0967370b-0b70-3a72-b0e5-91981a7cd01f'::uuid, 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, 'bb55542e-cbb3-301d-b4e0-7f682804bb69'::uuid, v_d, 'repair', (v_today - 12), null, null, null, 'Repair awaited (sample). Sample data for demonstration', 'Sample workshop (demo)', 'demo', 'demo:743:chc:01:mnt:02'
   where not exists (select 1 from chc.maintenance x where x.id = '0967370b-0b70-3a72-b0e5-91981a7cd01f'::uuid);
  insert into chc.centres (id, district_id, geo_unit_id, name_en, name_te, managed_by_kind, managed_by_institution_id, opened_on, committee_formed_on, committee_size, committee_note, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, v_d, v_m[3], 'Demo Custom Hiring Centre 02 (sample)', 'డెమో కస్టమ్ హైరింగ్ సెంటర్ 02 (నమూనా)', 'vo', '7b916c23-b4e9-314c-bb73-f7214957d74d'::uuid, (v_today - 410), (v_today - 440), 7, 'Sample data for demonstration (counts only)', 'operational', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:02'
   where not exists (select 1 from chc.centres x where x.id = '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select 'a19ba9d2-a816-3950-9412-1c332013156a'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, v_d, 'tractor', 'Demo tractor 01 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', 'DEMO-02', 400000, (v_today - 400), 'good', true, null, null, 'verified', now(), 'demo', 'demo:743:chc:02:eq:01'
   where not exists (select 1 from chc.equipment x where x.id = 'a19ba9d2-a816-3950-9412-1c332013156a'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '33161916-1e74-389d-82ba-9da00aa94523'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, v_d, 'tractor', 'hour', 800, 1000, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:02:rate:tractor'
   where not exists (select 1 from chc.rate_cards x where x.id = '33161916-1e74-389d-82ba-9da00aa94523'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select 'fcad4165-ec1e-3f80-8825-f418499eea2f'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, v_d, 'cultivator', 'Demo cultivator 02 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 150000, (v_today - 400), 'new', true, null, null, 'verified', now(), 'demo', 'demo:743:chc:02:eq:02'
   where not exists (select 1 from chc.equipment x where x.id = 'fcad4165-ec1e-3f80-8825-f418499eea2f'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select 'a5238a63-71cc-3786-b96e-ac96c62760ac'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, v_d, 'cultivator', 'acre', 700, 900, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:02:rate:cultivator'
   where not exists (select 1 from chc.rate_cards x where x.id = 'a5238a63-71cc-3786-b96e-ac96c62760ac'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select 'f2a542c4-3347-34c5-9603-552316235b90'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, v_d, 'seed_drill', 'Demo seed drill 03 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 430000, (v_today - 400), 'poor', false, 'no_driver', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:02:eq:03'
   where not exists (select 1 from chc.equipment x where x.id = 'f2a542c4-3347-34c5-9603-552316235b90'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '361d39e9-e0bf-3e24-a0f5-79310020865e'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, v_d, 'seed_drill', 'acre', 600, 750, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:02:rate:seed_drill'
   where not exists (select 1 from chc.rate_cards x where x.id = '361d39e9-e0bf-3e24-a0f5-79310020865e'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select '3e9e845f-f19c-3b1e-b0c2-2ac4c5132dd1'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, v_d, 'sprayer', 'Demo sprayer 04 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 550000, (v_today - 400), 'new', true, null, null, 'verified', now(), 'demo', 'demo:743:chc:02:eq:04'
   where not exists (select 1 from chc.equipment x where x.id = '3e9e845f-f19c-3b1e-b0c2-2ac4c5132dd1'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '820b3f25-5a4a-3e87-9b69-3873707f1fe7'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, v_d, 'sprayer', 'day', 250, 350, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:02:rate:sprayer'
   where not exists (select 1 from chc.rate_cards x where x.id = '820b3f25-5a4a-3e87-9b69-3873707f1fe7'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select '4b7de9da-9f50-3471-a3c8-d37fbe72d308'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, v_d, 'trailer', 'Demo trailer 05 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 80000, (v_today - 400), 'good', true, null, null, 'verified', now(), 'demo', 'demo:743:chc:02:eq:05'
   where not exists (select 1 from chc.equipment x where x.id = '4b7de9da-9f50-3471-a3c8-d37fbe72d308'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '850ee2d2-7361-394d-bba8-7d09549263f8'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, v_d, 'trailer', 'trip', 400, 500, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:02:rate:trailer'
   where not exists (select 1 from chc.rate_cards x where x.id = '850ee2d2-7361-394d-bba8-7d09549263f8'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'd3dab6c6-0a70-3f56-952a-bbf996dd9486'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, 'a19ba9d2-a816-3950-9412-1c332013156a'::uuid, v_d, (v_today - 1), 7, 'hour', 800, 5600, 5600, null, v_v[14], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:02:hire:01'
   where not exists (select 1 from chc.bookings x where x.id = 'd3dab6c6-0a70-3f56-952a-bbf996dd9486'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'f45c1ecc-43c9-3042-a59f-8ed90fe972de'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, 'fcad4165-ec1e-3f80-8825-f418499eea2f'::uuid, v_d, (v_today - 3), 8, 'acre', 700, 5600, 5600, 'Sample hirer', v_v[15], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:02:hire:02'
   where not exists (select 1 from chc.bookings x where x.id = 'f45c1ecc-43c9-3042-a59f-8ed90fe972de'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '27f7936c-5933-3030-949c-4363c2a1ee91'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, '3e9e845f-f19c-3b1e-b0c2-2ac4c5132dd1'::uuid, v_d, (v_today - 5), 5, 'day', 250, 1250, 1250, null, v_v[16], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:02:hire:03'
   where not exists (select 1 from chc.bookings x where x.id = '27f7936c-5933-3030-949c-4363c2a1ee91'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '7ef2089b-429a-307a-bb04-441cb073b40b'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, '4b7de9da-9f50-3471-a3c8-d37fbe72d308'::uuid, v_d, (v_today - 7), 6, 'trip', 400, 2400, 1200, 'Sample hirer', v_v[17], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:02:hire:04'
   where not exists (select 1 from chc.bookings x where x.id = '7ef2089b-429a-307a-bb04-441cb073b40b'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'e23bf18f-fce1-3877-b0c7-c8803412dcec'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, 'a19ba9d2-a816-3950-9412-1c332013156a'::uuid, v_d, (v_today - 9), 2, 'hour', 800, 1600, 1600, null, v_v[18], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:02:hire:05'
   where not exists (select 1 from chc.bookings x where x.id = 'e23bf18f-fce1-3877-b0c7-c8803412dcec'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'e42a6d18-dfde-37e8-942e-23f96138a06e'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, 'fcad4165-ec1e-3f80-8825-f418499eea2f'::uuid, v_d, (v_today - 11), 6, 'acre', 700, 4200, 4200, 'Sample hirer', v_v[13], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:02:hire:06'
   where not exists (select 1 from chc.bookings x where x.id = 'e42a6d18-dfde-37e8-942e-23f96138a06e'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '2f465fde-f5ad-3b25-8b69-9041032b6b93'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, '3e9e845f-f19c-3b1e-b0c2-2ac4c5132dd1'::uuid, v_d, (v_today - 13), 8, 'day', 250, 2000, 2000, null, v_v[14], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:02:hire:07'
   where not exists (select 1 from chc.bookings x where x.id = '2f465fde-f5ad-3b25-8b69-9041032b6b93'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'fa1da02e-e380-3629-9703-ee0b2e6328c5'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, '4b7de9da-9f50-3471-a3c8-d37fbe72d308'::uuid, v_d, (v_today - 15), 8, 'trip', 400, 3200, 1600, 'Sample hirer', v_v[15], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:02:hire:08'
   where not exists (select 1 from chc.bookings x where x.id = 'fa1da02e-e380-3629-9703-ee0b2e6328c5'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '8c6eee98-802e-3709-9c75-5a2016b1b63b'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, 'a19ba9d2-a816-3950-9412-1c332013156a'::uuid, v_d, (v_today - 17), 8, 'hour', 800, 0, 0, null, v_v[16], 'cancelled', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:02:hire:09'
   where not exists (select 1 from chc.bookings x where x.id = '8c6eee98-802e-3709-9c75-5a2016b1b63b'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '31d43794-113c-337c-b90c-f3b98141ae70'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, 'fcad4165-ec1e-3f80-8825-f418499eea2f'::uuid, v_d, (v_today - 19), 7, 'acre', 700, 4900, 4900, 'Sample hirer', v_v[17], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:02:hire:10'
   where not exists (select 1 from chc.bookings x where x.id = '31d43794-113c-337c-b90c-f3b98141ae70'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '7c049ca0-df58-30c8-910b-afb94e2940ee'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, '3e9e845f-f19c-3b1e-b0c2-2ac4c5132dd1'::uuid, v_d, (v_today - 21), 6, 'day', 250, 1500, 1500, null, v_v[18], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:02:hire:11'
   where not exists (select 1 from chc.bookings x where x.id = '7c049ca0-df58-30c8-910b-afb94e2940ee'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'a8ae54b3-4e5c-32ba-8a47-b695c18bcdd5'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, '4b7de9da-9f50-3471-a3c8-d37fbe72d308'::uuid, v_d, (v_today - 23), 2, 'trip', 400, 800, 400, 'Sample hirer', v_v[13], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:02:hire:12'
   where not exists (select 1 from chc.bookings x where x.id = 'a8ae54b3-4e5c-32ba-8a47-b695c18bcdd5'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '38b91fa4-0ab0-374f-885e-464e9105609f'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, 'a19ba9d2-a816-3950-9412-1c332013156a'::uuid, v_d, (v_today - 25), 7, 'hour', 800, 5600, 5600, null, v_v[14], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:02:hire:13'
   where not exists (select 1 from chc.bookings x where x.id = '38b91fa4-0ab0-374f-885e-464e9105609f'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'ff46269b-e106-3382-98fc-8ab588e01f5c'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, 'fcad4165-ec1e-3f80-8825-f418499eea2f'::uuid, v_d, (v_today - 27), 3, 'acre', 700, 2100, 2100, 'Sample hirer', v_v[15], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:02:hire:14'
   where not exists (select 1 from chc.bookings x where x.id = 'ff46269b-e106-3382-98fc-8ab588e01f5c'::uuid);
  insert into chc.maintenance (id, centre_id, equipment_id, district_id, kind, started_on, completed_on, downtime_days, cost, description, done_by, source_system, source_record_id)
  select '520fc9dd-1772-3f2c-998f-f565b945023b'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, 'a19ba9d2-a816-3950-9412-1c332013156a'::uuid, v_d, 'service', (v_today - 45), (v_today - 44), 1, 3500, 'Routine service (sample). Sample data for demonstration', 'Sample workshop (demo)', 'demo', 'demo:743:chc:02:mnt:01'
   where not exists (select 1 from chc.maintenance x where x.id = '520fc9dd-1772-3f2c-998f-f565b945023b'::uuid);
  insert into chc.maintenance (id, centre_id, equipment_id, district_id, kind, started_on, completed_on, downtime_days, cost, description, done_by, source_system, source_record_id)
  select '0aae3c5a-8276-3fc3-a567-76756cc41b6c'::uuid, '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, 'f2a542c4-3347-34c5-9603-552316235b90'::uuid, v_d, 'repair', (v_today - 12), null, null, null, 'Repair awaited (sample). Sample data for demonstration', 'Sample workshop (demo)', 'demo', 'demo:743:chc:02:mnt:02'
   where not exists (select 1 from chc.maintenance x where x.id = '0aae3c5a-8276-3fc3-a567-76756cc41b6c'::uuid);

  -- Integrated Farming Clusters: areas, the plan of the current quarter, achievements, an LSC with services (linked to demo FPOs).
  insert into ifc.clusters (id, district_id, geo_unit_id, cluster_code, name_en, name_te, phase, linked_fpo_institution_id, target_households, covered_households, covered_as_of, covered_source, notes, trust_level, verified_at, source_system, source_record_id)
  select 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, v_m[1], 'DEMO-743-IFC-01', 'Demo Integrated Farming Cluster 01 (sample)', 'డెమో సమీకృత వ్యవసాయ క్లస్టర్ 01 (నమూనా)', 'I', '63facfdc-3548-3f50-a79a-ec642a3a599f'::uuid, 600, 410, (v_today - 10), 'Sample data for demonstration', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:ifc:01'
   where not exists (select 1 from ifc.clusters x where x.id = 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid);
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select '498d830b-4071-30f5-9310-e1b9ee72e7fe'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, v_m[2], 'demo', 'demo:743:ifc:01:area:01'
   where not exists (select 1 from ifc.cluster_areas x where x.id = '498d830b-4071-30f5-9310-e1b9ee72e7fe'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid and y.area_unit_id = v_m[2] and y.deleted_at is null) and v_m[2] <> v_m[1];
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select '45488059-3955-3d5c-b8b2-7379b2e4ac4f'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, v_v[4], 'demo', 'demo:743:ifc:01:area:02'
   where not exists (select 1 from ifc.cluster_areas x where x.id = '45488059-3955-3d5c-b8b2-7379b2e4ac4f'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid and y.area_unit_id = v_v[4] and y.deleted_at is null) and v_v[4] <> v_m[1];
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select '65316793-bc1c-3a57-9f9b-4cf9154eada2'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, v_v[5], 'demo', 'demo:743:ifc:01:area:03'
   where not exists (select 1 from ifc.cluster_areas x where x.id = '65316793-bc1c-3a57-9f9b-4cf9154eada2'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid and y.area_unit_id = v_v[5] and y.deleted_at is null) and v_v[5] <> v_m[1];
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select 'dfba5ee3-7a9c-3a3c-ab04-0b29227c3013'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, v_v[6], 'demo', 'demo:743:ifc:01:area:04'
   where not exists (select 1 from ifc.cluster_areas x where x.id = 'dfba5ee3-7a9c-3a3c-ab04-0b29227c3013'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid and y.area_unit_id = v_v[6] and y.deleted_at is null) and v_v[6] <> v_m[1];
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'fb747968-9266-3a5f-8050-cdffca990f0f'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 40, 'households', 'verified', now(), 'demo', 'demo:743:ifc:01:plan:01:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'fb747968-9266-3a5f-8050-cdffca990f0f'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'f3a4a98b-399f-30bc-bf2a-6ebe102a09b4'::uuid, 'fb747968-9266-3a5f-8050-cdffca990f0f'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 25, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:743:ifc:01:plan:01:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'f3a4a98b-399f-30bc-bf2a-6ebe102a09b4'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '1ed9a8c8-d142-33f3-995c-bb1fe5f6abc9'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 40, 'households', 'reported', null, 'demo', 'demo:743:ifc:01:plan:01:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = '1ed9a8c8-d142-33f3-995c-bb1fe5f6abc9'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'c7a4d522-6bd6-3571-8764-57e2e8a11c9f'::uuid, '1ed9a8c8-d142-33f3-995c-bb1fe5f6abc9'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 20, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:01:plan:01:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'c7a4d522-6bd6-3571-8764-57e2e8a11c9f'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'd747a46a-a146-3f25-a166-de46404b165b'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 40, 'households', 'reported', null, 'demo', 'demo:743:ifc:01:plan:01:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'd747a46a-a146-3f25-a166-de46404b165b'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'c05dada8-add8-39a6-a8b2-41a83431b421'::uuid, 'd747a46a-a146-3f25-a166-de46404b165b'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 20, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:01:plan:01:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'c05dada8-add8-39a6-a8b2-41a83431b421'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'a54a5b0f-96a5-34f1-9a39-a5602eeb9bf8'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 25, 'number', 'verified', now(), 'demo', 'demo:743:ifc:01:plan:02:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'a54a5b0f-96a5-34f1-9a39-a5602eeb9bf8'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '3b5b5264-3e3b-32a2-9e35-95f8171f6724'::uuid, 'a54a5b0f-96a5-34f1-9a39-a5602eeb9bf8'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 21, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:743:ifc:01:plan:02:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '3b5b5264-3e3b-32a2-9e35-95f8171f6724'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '0460e610-7baa-3cc5-aad8-3999e34c5b63'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 25, 'number', 'reported', null, 'demo', 'demo:743:ifc:01:plan:02:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = '0460e610-7baa-3cc5-aad8-3999e34c5b63'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'e20760e8-6426-3fbc-95c6-409383d9d92d'::uuid, '0460e610-7baa-3cc5-aad8-3999e34c5b63'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 11, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:01:plan:02:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'e20760e8-6426-3fbc-95c6-409383d9d92d'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '4dfef311-f5f0-34af-bd69-c22bebd5a40a'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 25, 'number', 'reported', null, 'demo', 'demo:743:ifc:01:plan:02:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '4dfef311-f5f0-34af-bd69-c22bebd5a40a'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'ac3e56e7-4582-3e14-a028-7dcaa508e135'::uuid, '4dfef311-f5f0-34af-bd69-c22bebd5a40a'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 22, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:01:plan:02:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'ac3e56e7-4582-3e14-a028-7dcaa508e135'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'aac2c739-5cd6-3e76-afbb-7b54818f5ab6'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 15, 'number', 'verified', now(), 'demo', 'demo:743:ifc:01:plan:03:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'aac2c739-5cd6-3e76-afbb-7b54818f5ab6'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '7f3c1813-eb3b-33ce-ae3d-8897b3c5bc38'::uuid, 'aac2c739-5cd6-3e76-afbb-7b54818f5ab6'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 8, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:743:ifc:01:plan:03:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '7f3c1813-eb3b-33ce-ae3d-8897b3c5bc38'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'e9602640-1af3-3526-b92e-f93b82aebcbc'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 15, 'number', 'reported', null, 'demo', 'demo:743:ifc:01:plan:03:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'e9602640-1af3-3526-b92e-f93b82aebcbc'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '96d30513-476b-3c68-aba2-47685fd5094b'::uuid, 'e9602640-1af3-3526-b92e-f93b82aebcbc'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 12, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:01:plan:03:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '96d30513-476b-3c68-aba2-47685fd5094b'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'f8b95e76-5c37-38db-8d4b-55012b994760'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 15, 'number', 'reported', null, 'demo', 'demo:743:ifc:01:plan:03:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'f8b95e76-5c37-38db-8d4b-55012b994760'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '47be1167-67c3-3740-aa69-198d6234fd33'::uuid, 'f8b95e76-5c37-38db-8d4b-55012b994760'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 14, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:01:plan:03:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '47be1167-67c3-3740-aa69-198d6234fd33'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '9d573fca-147e-34b2-88e0-3a4e9fcfead4'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 8, 'tonnes', 'verified', now(), 'demo', 'demo:743:ifc:01:plan:04:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = '9d573fca-147e-34b2-88e0-3a4e9fcfead4'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '39fec2df-c722-3087-bb82-016dfb662084'::uuid, '9d573fca-147e-34b2-88e0-3a4e9fcfead4'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 5, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:743:ifc:01:plan:04:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '39fec2df-c722-3087-bb82-016dfb662084'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '6bca9407-6754-3ce2-855c-11d59923381b'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 8, 'tonnes', 'reported', null, 'demo', 'demo:743:ifc:01:plan:04:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = '6bca9407-6754-3ce2-855c-11d59923381b'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '01a53866-b9ab-39f5-aef7-ae35d0ba9523'::uuid, '6bca9407-6754-3ce2-855c-11d59923381b'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 7, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:01:plan:04:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '01a53866-b9ab-39f5-aef7-ae35d0ba9523'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '1a95f5a0-bce2-3c5c-a57f-a95e1d321ceb'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 8, 'tonnes', 'reported', null, 'demo', 'demo:743:ifc:01:plan:04:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '1a95f5a0-bce2-3c5c-a57f-a95e1d321ceb'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '29c9fb0d-b29b-38ef-89b3-a78705cd6752'::uuid, '1a95f5a0-bce2-3c5c-a57f-a95e1d321ceb'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 4, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:01:plan:04:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '29c9fb0d-b29b-38ef-89b3-a78705cd6752'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.lscs (id, cluster_id, district_id, name_en, name_te, status, services, location_unit_id, location_note, opened_on, source_system, source_record_id)
  select '356df33e-d1c1-37c2-96e7-e8c344e893be'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'Demo Livelihood Service Centre 01 (sample)', 'డెమో జీవనోపాధి సేవా కేంద్రం 01 (నమూనా)', 'operational', array['inputs', 'advisory', 'chc_booking', 'market_linkage']::text[], v_v[4], 'Sample premises (demo)', (v_today - 200), 'demo', 'demo:743:ifc:01:lsc'
   where not exists (select 1 from ifc.lscs x where x.id = '356df33e-d1c1-37c2-96e7-e8c344e893be'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '0c46be33-2fd2-382e-918e-ec4615eaa665'::uuid, '356df33e-d1c1-37c2-96e7-e8c344e893be'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'inputs', (v_today - 7), 36, 3000, 'Sample data for demonstration', 'demo', 'demo:743:ifc:01:lsc:svc:01'
   where not exists (select 1 from ifc.lsc_services x where x.id = '0c46be33-2fd2-382e-918e-ec4615eaa665'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '8195b67c-6b33-3ca3-b99b-3298da115b3a'::uuid, '356df33e-d1c1-37c2-96e7-e8c344e893be'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'advisory', (v_today - 14), 14, 6000, 'Sample data for demonstration', 'demo', 'demo:743:ifc:01:lsc:svc:02'
   where not exists (select 1 from ifc.lsc_services x where x.id = '8195b67c-6b33-3ca3-b99b-3298da115b3a'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '03cef207-34b4-3e07-bbd8-493b185a553d'::uuid, '356df33e-d1c1-37c2-96e7-e8c344e893be'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'chc_booking', (v_today - 21), 21, 12000, 'Sample data for demonstration', 'demo', 'demo:743:ifc:01:lsc:svc:03'
   where not exists (select 1 from ifc.lsc_services x where x.id = '03cef207-34b4-3e07-bbd8-493b185a553d'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '4e8ff406-7c42-3cba-80b3-72da49171549'::uuid, '356df33e-d1c1-37c2-96e7-e8c344e893be'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'market_linkage', (v_today - 28), 26, 22000, 'Sample data for demonstration', 'demo', 'demo:743:ifc:01:lsc:svc:04'
   where not exists (select 1 from ifc.lsc_services x where x.id = '4e8ff406-7c42-3cba-80b3-72da49171549'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '1211d530-236b-32ef-8e88-d442665e56de'::uuid, '356df33e-d1c1-37c2-96e7-e8c344e893be'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'inputs', (v_today - 35), 17, 17000, 'Sample data for demonstration', 'demo', 'demo:743:ifc:01:lsc:svc:05'
   where not exists (select 1 from ifc.lsc_services x where x.id = '1211d530-236b-32ef-8e88-d442665e56de'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select 'e34f55f2-bb68-397e-9e06-a025efd816b8'::uuid, '356df33e-d1c1-37c2-96e7-e8c344e893be'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'advisory', (v_today - 42), 37, 23000, 'Sample data for demonstration', 'demo', 'demo:743:ifc:01:lsc:svc:06'
   where not exists (select 1 from ifc.lsc_services x where x.id = 'e34f55f2-bb68-397e-9e06-a025efd816b8'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '4f8f33a9-dc57-3544-b8fd-102f544546aa'::uuid, '356df33e-d1c1-37c2-96e7-e8c344e893be'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'chc_booking', (v_today - 49), 20, 12000, 'Sample data for demonstration', 'demo', 'demo:743:ifc:01:lsc:svc:07'
   where not exists (select 1 from ifc.lsc_services x where x.id = '4f8f33a9-dc57-3544-b8fd-102f544546aa'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select 'f06b5fd6-efdd-335c-bc7f-3b0cdc050887'::uuid, '356df33e-d1c1-37c2-96e7-e8c344e893be'::uuid, 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_d, 'market_linkage', (v_today - 56), 8, 15000, 'Sample data for demonstration', 'demo', 'demo:743:ifc:01:lsc:svc:08'
   where not exists (select 1 from ifc.lsc_services x where x.id = 'f06b5fd6-efdd-335c-bc7f-3b0cdc050887'::uuid);
  insert into ifc.clusters (id, district_id, geo_unit_id, cluster_code, name_en, name_te, phase, linked_fpo_institution_id, target_households, covered_households, covered_as_of, covered_source, notes, trust_level, verified_at, source_system, source_record_id)
  select '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, v_m[4], 'DEMO-743-IFC-02', 'Demo Integrated Farming Cluster 02 (sample)', 'డెమో సమీకృత వ్యవసాయ క్లస్టర్ 02 (నమూనా)', 'II', 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid, 450, 120, (v_today - 10), 'Sample data for demonstration', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:ifc:02'
   where not exists (select 1 from ifc.clusters x where x.id = '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid);
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select '5cc948c2-db25-309b-90e6-3af542c82392'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, v_v[19], 'demo', 'demo:743:ifc:02:area:01'
   where not exists (select 1 from ifc.cluster_areas x where x.id = '5cc948c2-db25-309b-90e6-3af542c82392'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid and y.area_unit_id = v_v[19] and y.deleted_at is null) and v_v[19] <> v_m[4];
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select '91bcc674-a207-326f-ada6-6a4430ceaf3a'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, v_v[20], 'demo', 'demo:743:ifc:02:area:02'
   where not exists (select 1 from ifc.cluster_areas x where x.id = '91bcc674-a207-326f-ada6-6a4430ceaf3a'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid and y.area_unit_id = v_v[20] and y.deleted_at is null) and v_v[20] <> v_m[4];
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'ef38acd5-9b1d-308e-888d-4420321faad3'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 40, 'households', 'verified', now(), 'demo', 'demo:743:ifc:02:plan:01:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'ef38acd5-9b1d-308e-888d-4420321faad3'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'd5a73732-3144-34ce-98d1-87f9eb95b539'::uuid, 'ef38acd5-9b1d-308e-888d-4420321faad3'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 21, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:743:ifc:02:plan:01:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'd5a73732-3144-34ce-98d1-87f9eb95b539'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '9390deb2-7dcd-3c4e-ba36-9b1efe7a7a3c'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 40, 'households', 'reported', null, 'demo', 'demo:743:ifc:02:plan:01:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = '9390deb2-7dcd-3c4e-ba36-9b1efe7a7a3c'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '856bc6fb-7461-3565-8c6b-403993b0af30'::uuid, '9390deb2-7dcd-3c4e-ba36-9b1efe7a7a3c'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 15, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:02:plan:01:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '856bc6fb-7461-3565-8c6b-403993b0af30'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '708f8e0f-a730-33d9-99ff-70066f67233e'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 40, 'households', 'reported', null, 'demo', 'demo:743:ifc:02:plan:01:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '708f8e0f-a730-33d9-99ff-70066f67233e'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '4367c834-ffa3-35b7-b461-1a37c5f64750'::uuid, '708f8e0f-a730-33d9-99ff-70066f67233e'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 22, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:02:plan:01:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '4367c834-ffa3-35b7-b461-1a37c5f64750'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '004ba7e3-9f57-3324-9194-01c7da24efed'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 25, 'number', 'verified', now(), 'demo', 'demo:743:ifc:02:plan:02:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = '004ba7e3-9f57-3324-9194-01c7da24efed'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'bd167e4a-6e2f-318b-bd87-d7b3564162d2'::uuid, '004ba7e3-9f57-3324-9194-01c7da24efed'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 11, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:743:ifc:02:plan:02:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'bd167e4a-6e2f-318b-bd87-d7b3564162d2'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '281342f0-bc9f-3c86-9e42-48c45ee77279'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 25, 'number', 'reported', null, 'demo', 'demo:743:ifc:02:plan:02:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = '281342f0-bc9f-3c86-9e42-48c45ee77279'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '08399871-6ed3-3e85-b3f4-6c1bb128b46b'::uuid, '281342f0-bc9f-3c86-9e42-48c45ee77279'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 8, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:02:plan:02:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '08399871-6ed3-3e85-b3f4-6c1bb128b46b'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '7d7a780a-664e-3b35-b5e5-444d9868c5c5'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 25, 'number', 'reported', null, 'demo', 'demo:743:ifc:02:plan:02:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '7d7a780a-664e-3b35-b5e5-444d9868c5c5'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'c4819fd0-389d-31e2-8a09-49af01075611'::uuid, '7d7a780a-664e-3b35-b5e5-444d9868c5c5'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 8, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:02:plan:02:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'c4819fd0-389d-31e2-8a09-49af01075611'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '340e69b2-addc-3763-99a2-4b8d117ddff1'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 15, 'number', 'verified', now(), 'demo', 'demo:743:ifc:02:plan:03:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = '340e69b2-addc-3763-99a2-4b8d117ddff1'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '2bbad2e3-25f3-3888-8b19-0a26728fbc3d'::uuid, '340e69b2-addc-3763-99a2-4b8d117ddff1'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 6, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:743:ifc:02:plan:03:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '2bbad2e3-25f3-3888-8b19-0a26728fbc3d'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'd209a5fd-d1f1-308a-a633-a2ac398070b7'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 15, 'number', 'reported', null, 'demo', 'demo:743:ifc:02:plan:03:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'd209a5fd-d1f1-308a-a633-a2ac398070b7'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '824d748b-f39f-3328-a9d5-ff94da259a0d'::uuid, 'd209a5fd-d1f1-308a-a633-a2ac398070b7'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 5, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:02:plan:03:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '824d748b-f39f-3328-a9d5-ff94da259a0d'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '33607b7a-5aa6-3429-a499-fd7bf244cb2a'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 15, 'number', 'reported', null, 'demo', 'demo:743:ifc:02:plan:03:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '33607b7a-5aa6-3429-a499-fd7bf244cb2a'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '557ba02f-f7d4-3aae-8d1b-bacf36842118'::uuid, '33607b7a-5aa6-3429-a499-fd7bf244cb2a'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 4, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:02:plan:03:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '557ba02f-f7d4-3aae-8d1b-bacf36842118'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'e911de7b-ac0e-327a-ae84-27116e665a4b'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 8, 'tonnes', 'verified', now(), 'demo', 'demo:743:ifc:02:plan:04:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'e911de7b-ac0e-327a-ae84-27116e665a4b'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'd41045d6-38d7-39e2-bcd7-7021224816fa'::uuid, 'e911de7b-ac0e-327a-ae84-27116e665a4b'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 3, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:743:ifc:02:plan:04:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'd41045d6-38d7-39e2-bcd7-7021224816fa'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'd787e923-bebf-30a1-8eb5-a69f8955c14c'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 8, 'tonnes', 'reported', null, 'demo', 'demo:743:ifc:02:plan:04:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'd787e923-bebf-30a1-8eb5-a69f8955c14c'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '0b439b43-ff67-3ca7-ac54-038095e7ad1c'::uuid, 'd787e923-bebf-30a1-8eb5-a69f8955c14c'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 4, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:02:plan:04:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '0b439b43-ff67-3ca7-ac54-038095e7ad1c'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'f4c90035-ebbc-3ed0-bba3-c1b6c9341473'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 8, 'tonnes', 'reported', null, 'demo', 'demo:743:ifc:02:plan:04:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'f4c90035-ebbc-3ed0-bba3-c1b6c9341473'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'e598eecf-7a6e-3526-82e6-5778dd148fae'::uuid, 'f4c90035-ebbc-3ed0-bba3-c1b6c9341473'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 3, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:02:plan:04:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'e598eecf-7a6e-3526-82e6-5778dd148fae'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.lscs (id, cluster_id, district_id, name_en, name_te, status, services, location_unit_id, location_note, opened_on, source_system, source_record_id)
  select 'bb508895-2bb4-3873-b952-ae82361663ab'::uuid, '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, v_d, 'Demo Livelihood Service Centre 02 (sample)', 'డెమో జీవనోపాధి సేవా కేంద్రం 02 (నమూనా)', 'premises_identified', array['inputs']::text[], v_v[20], 'Sample premises (demo)', null, 'demo', 'demo:743:ifc:02:lsc'
   where not exists (select 1 from ifc.lscs x where x.id = 'bb508895-2bb4-3873-b952-ae82361663ab'::uuid);

  -- Projects (generic facility template): accepted stage moves, a late milestone with its delay reason, pending updates for review.
  insert into proj.projects (id, district_id, geo_unit_id, project_type_id, programme_id, name_en, name_te, description, source_reference, sanctioned_on, start_date, sanctioned_amount, details, source_system, source_record_id)
  select '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, v_d, v_m[1], v_type_fac, v_prog[1], 'Demo processing unit project (sample)', null, 'Sample data for demonstration. Not a real project.', 'Sample sanction letter (demo)', (v_today - 155), (v_today - 150), 2500000, '{"gramanidhi_proposal_id":"DEMO-REF-01 (sample)","capacity_mt_per_day":2}'::jsonb, 'demo', 'demo:743:prj:01'
   where not exists (select 1 from proj.projects x where x.id = '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid) and v_type_fac is not null;
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '4773fa96-87e8-3da1-ab39-2f1ec716d261'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, null, v_d, 'status_change', 'funds_released', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 130)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:ev:01'
   where not exists (select 1 from proj.events x where x.id = '4773fa96-87e8-3da1-ab39-2f1ec716d261'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '326e2280-df41-3338-a5da-227fa4ac15c2'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, null, v_d, 'status_change', 'fpo_identified', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 120)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:ev:02'
   where not exists (select 1 from proj.events x where x.id = '326e2280-df41-3338-a5da-227fa4ac15c2'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'b8023b17-3960-3377-b111-dcf04b0ecac5'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, null, v_d, 'status_change', 'due_diligence', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 110)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:ev:03'
   where not exists (select 1 from proj.events x where x.id = 'b8023b17-3960-3377-b111-dcf04b0ecac5'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '1fe41c00-021b-3c1c-8a6c-cca4ff2da6e9'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, null, v_d, 'status_change', 'dpr_approved', 'other', 'Sample delay for demonstration: the DPR was revised once (demo).', '{}'::jsonb, (((v_today - 100)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:ev:04'
   where not exists (select 1 from proj.events x where x.id = '1fe41c00-021b-3c1c-8a6c-cca4ff2da6e9'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '7c436df8-575e-3eb9-9660-8a0ac7dffa7e'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, null, v_d, 'status_change', 'agreement', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 90)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:ev:05'
   where not exists (select 1 from proj.events x where x.id = '7c436df8-575e-3eb9-9660-8a0ac7dffa7e'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'e92b521e-a13b-3314-aa6b-8ae507510aec'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, null, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 75)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:ev:06'
   where not exists (select 1 from proj.events x where x.id = 'e92b521e-a13b-3314-aa6b-8ae507510aec'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '53dfdb89-0613-3526-8215-65775a92fd1c'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, null, v_d, 'progress_update', null, null, 'Civil works about half done (sample update).', '{"percent_complete":50}'::jsonb, (((v_today - 30)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:ev:07'
   where not exists (select 1 from proj.events x where x.id = '53dfdb89-0613-3526-8215-65775a92fd1c'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'b84ce6dc-c2ee-3805-b1b7-d56a3486a9c6'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, null, v_d, 'issue', null, null, 'Sample issue: power connection awaited (demo).', '{}'::jsonb, (((v_today - 20)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:ev:08'
   where not exists (select 1 from proj.events x where x.id = 'b84ce6dc-c2ee-3805-b1b7-d56a3486a9c6'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '9b03e79a-6d4a-33c9-973d-04e33f6e5560'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, null, v_d, 'status_change', 'installed', 'water_issue', 'Installed after the water connection (sample, awaiting review).', '{}'::jsonb, (((v_today - 2)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:743:prj:01:ev:09'
   where not exists (select 1 from proj.events x where x.id = '9b03e79a-6d4a-33c9-973d-04e33f6e5560'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select '0153c49c-8518-3a4d-8809-3590b57f4a12'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, v_d, v_v[2], 'facility', 'Demo processing shed (sample)', 'Sample data for demonstration (unit)', 1000000, (v_today - 140), 'demo', 'demo:743:prj:01:unit:01'
   where not exists (select 1 from proj.units x where x.id = '0153c49c-8518-3a4d-8809-3590b57f4a12'::uuid) and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'b78de7a3-7e1a-3542-a2a7-cca42f2b58fb'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, '0153c49c-8518-3a4d-8809-3590b57f4a12'::uuid, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 70)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:unit:01:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'b78de7a3-7e1a-3542-a2a7-cca42f2b58fb'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '333c7ea8-b133-33f2-9954-5ea257db2d68'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, '0153c49c-8518-3a4d-8809-3590b57f4a12'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 15)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:unit:01:ev:02'
   where not exists (select 1 from proj.events x where x.id = '333c7ea8-b133-33f2-9954-5ea257db2d68'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select '1cf99e50-747c-3964-8877-78bc8f453414'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, v_d, v_v[3], 'asset', 'Demo grading machine (sample)', 'Sample data for demonstration (unit)', 600000, (v_today - 140), 'demo', 'demo:743:prj:01:unit:02'
   where not exists (select 1 from proj.units x where x.id = '1cf99e50-747c-3964-8877-78bc8f453414'::uuid) and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'e69fd4d5-31ed-36a7-95c3-9623638b13f1'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, '1cf99e50-747c-3964-8877-78bc8f453414'::uuid, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 60)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:unit:02:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'e69fd4d5-31ed-36a7-95c3-9623638b13f1'::uuid);
  insert into proj.projects (id, district_id, geo_unit_id, project_type_id, programme_id, name_en, name_te, description, source_reference, sanctioned_on, start_date, sanctioned_amount, details, source_system, source_record_id)
  select 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid, v_d, v_m[3], v_type_fac, v_prog[2], 'Demo storage godown project (sample)', null, 'Sample data for demonstration. Not a real project.', 'Sample sanction letter (demo)', (v_today - 45), (v_today - 40), 1200000, '{"gramanidhi_proposal_id":"DEMO-REF-02 (sample)","capacity_mt_per_day":4}'::jsonb, 'demo', 'demo:743:prj:02'
   where not exists (select 1 from proj.projects x where x.id = 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid) and v_type_fac is not null;
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '4cbb1335-3d68-37fb-a424-432c8417151b'::uuid, 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid, null, v_d, 'status_change', 'funds_released', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 15)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:02:ev:01'
   where not exists (select 1 from proj.events x where x.id = '4cbb1335-3d68-37fb-a424-432c8417151b'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'ee242325-02a7-3b01-b6e9-1d2843f37d32'::uuid, 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid, null, v_d, 'status_change', 'fpo_identified', null, 'Sample update from the field, awaiting review.', '{}'::jsonb, (((v_today - 1)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:743:prj:02:ev:02'
   where not exists (select 1 from proj.events x where x.id = 'ee242325-02a7-3b01-b6e9-1d2843f37d32'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select '5f4a4e4b-525b-317f-a030-0087fdae086d'::uuid, 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid, v_d, v_v[14], 'site', 'Demo godown site (sample)', 'Sample data for demonstration (unit)', 500000, (v_today - 30), 'demo', 'demo:743:prj:02:unit:01'
   where not exists (select 1 from proj.units x where x.id = '5f4a4e4b-525b-317f-a030-0087fdae086d'::uuid) and exists (select 1 from proj.projects y where y.id = 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid);
  insert into proj.projects (id, district_id, geo_unit_id, project_type_id, programme_id, name_en, name_te, description, source_reference, sanctioned_on, start_date, sanctioned_amount, details, source_system, source_record_id)
  select 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, v_d, v_root, v_type_fac, v_prog[3], 'Demo custom hiring equipment project (sample)', null, 'Sample data for demonstration. Not a real project.', 'Sample sanction letter (demo)', (v_today - 215), (v_today - 210), 1800000, '{"gramanidhi_proposal_id":"DEMO-REF-03 (sample)","capacity_mt_per_day":6}'::jsonb, 'demo', 'demo:743:prj:03'
   where not exists (select 1 from proj.projects x where x.id = 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid) and v_type_fac is not null;
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '485dbee6-1708-3abe-84d0-b027f02be0d5'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, null, v_d, 'status_change', 'funds_released', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 185)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:ev:01'
   where not exists (select 1 from proj.events x where x.id = '485dbee6-1708-3abe-84d0-b027f02be0d5'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'b9ab430d-f037-37a9-bc0d-cff40ef4706e'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, null, v_d, 'status_change', 'fpo_identified', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 175)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:ev:02'
   where not exists (select 1 from proj.events x where x.id = 'b9ab430d-f037-37a9-bc0d-cff40ef4706e'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'c0efa483-2c1f-3c71-ac9d-c7c1bc7f0c4d'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, null, v_d, 'status_change', 'due_diligence', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 165)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:ev:03'
   where not exists (select 1 from proj.events x where x.id = 'c0efa483-2c1f-3c71-ac9d-c7c1bc7f0c4d'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '8c327a53-e44d-3667-9607-834f428cbbe6'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, null, v_d, 'status_change', 'dpr_approved', 'other', 'Sample delay for demonstration: estimates were re-done (demo).', '{}'::jsonb, (((v_today - 155)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:ev:04'
   where not exists (select 1 from proj.events x where x.id = '8c327a53-e44d-3667-9607-834f428cbbe6'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '57b57f10-7209-3e0b-898b-a068dbc1e941'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, null, v_d, 'status_change', 'agreement', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 140)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:ev:05'
   where not exists (select 1 from proj.events x where x.id = '57b57f10-7209-3e0b-898b-a068dbc1e941'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'd66cc8d1-cd09-3a74-b1de-600b6808eb5e'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, null, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 130)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:ev:06'
   where not exists (select 1 from proj.events x where x.id = 'd66cc8d1-cd09-3a74-b1de-600b6808eb5e'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '4adb6415-1fb3-359f-b77d-e39a934dbefe'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, null, v_d, 'status_change', 'installed', 'water_issue', 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 105)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:ev:07'
   where not exists (select 1 from proj.events x where x.id = '4adb6415-1fb3-359f-b77d-e39a934dbefe'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '0bb3235e-92d0-331d-aba8-35bf63ff1967'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, null, v_d, 'status_change', 'operating', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 60)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:ev:08'
   where not exists (select 1 from proj.events x where x.id = '0bb3235e-92d0-331d-aba8-35bf63ff1967'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select 'e4987cd9-2602-3ea5-a046-03082886c3c9'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, v_d, v_m[3], 'asset', 'Demo tractor unit (sample)', 'Sample data for demonstration (unit)', 300000, (v_today - 200), 'demo', 'demo:743:prj:03:unit:01'
   where not exists (select 1 from proj.units x where x.id = 'e4987cd9-2602-3ea5-a046-03082886c3c9'::uuid) and exists (select 1 from proj.projects y where y.id = 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '479cbe3d-a1dd-3735-974d-861c63442c74'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, 'e4987cd9-2602-3ea5-a046-03082886c3c9'::uuid, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 125)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:unit:01:ev:01'
   where not exists (select 1 from proj.events x where x.id = '479cbe3d-a1dd-3735-974d-861c63442c74'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '26b0baa6-758b-3d64-98a5-aa367a361948'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, 'e4987cd9-2602-3ea5-a046-03082886c3c9'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 104)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:unit:01:ev:02'
   where not exists (select 1 from proj.events x where x.id = '26b0baa6-758b-3d64-98a5-aa367a361948'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '97847919-b2a4-32d8-8de7-5c484a8fe5e6'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, 'e4987cd9-2602-3ea5-a046-03082886c3c9'::uuid, v_d, 'status_change', 'operating', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 58)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:unit:01:ev:03'
   where not exists (select 1 from proj.events x where x.id = '97847919-b2a4-32d8-8de7-5c484a8fe5e6'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select '81ef13b2-ea3d-3780-a9a0-1eee793e3b8c'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, v_d, v_m[2], 'asset', 'Demo harvester unit (sample)', 'Sample data for demonstration (unit)', 400000, (v_today - 200), 'demo', 'demo:743:prj:03:unit:02'
   where not exists (select 1 from proj.units x where x.id = '81ef13b2-ea3d-3780-a9a0-1eee793e3b8c'::uuid) and exists (select 1 from proj.projects y where y.id = 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '1f7eb132-c75b-3b5b-a395-1084324d7652'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, '81ef13b2-ea3d-3780-a9a0-1eee793e3b8c'::uuid, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 120)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:unit:02:ev:01'
   where not exists (select 1 from proj.events x where x.id = '1f7eb132-c75b-3b5b-a395-1084324d7652'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '097aff9e-dd38-32c8-98d2-05a629d842d9'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, '81ef13b2-ea3d-3780-a9a0-1eee793e3b8c'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 100)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:unit:02:ev:02'
   where not exists (select 1 from proj.events x where x.id = '097aff9e-dd38-32c8-98d2-05a629d842d9'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, object_geo_unit_id, role, source_system, source_record_id)
  select '6aeffe6f-9ffe-33d0-88bd-1d5c90138572'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'geo_unit', v_v[2], 'location', 'demo', 'demo:743:prj:01:link:place'
   where not exists (select 1 from proj.links x where x.id = '6aeffe6f-9ffe-33d0-88bd-1d5c90138572'::uuid) and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, object_geo_unit_id, role, source_system, source_record_id)
  select 'c0323a13-db0c-3ca6-959a-baa0698b92ca'::uuid, 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'geo_unit', v_m[3], 'coverage', 'demo', 'demo:743:prj:02:link:place'
   where not exists (select 1 from proj.links x where x.id = 'c0323a13-db0c-3ca6-959a-baa0698b92ca'::uuid) and exists (select 1 from proj.projects y where y.id = 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, institution_id, role, members_covered, source_system, source_record_id)
  select '17d60b9e-5ce8-32c9-aed2-6d6b91dadc07'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'institution', '611dea2f-e1ba-3b6a-ad0f-a7817ed40ba1'::uuid, 'beneficiary', 120, 'demo', 'demo:743:prj:03:link:vo'
   where not exists (select 1 from proj.links x where x.id = '17d60b9e-5ce8-32c9-aed2-6d6b91dadc07'::uuid) and exists (select 1 from proj.projects y where y.id = 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, institution_id, role, source_system, source_record_id)
  select '141b49d7-a92a-3aaf-bf82-f8f68653cf79'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'institution', 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid, 'implementing_body', 'demo', 'demo:743:prj:01:link:fpo'
   where not exists (select 1 from proj.links x where x.id = '141b49d7-a92a-3aaf-bf82-f8f68653cf79'::uuid) and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, programme_id, role, source_system, source_record_id)
  select '7197b445-9866-3421-8308-3d7a8a2bc3b1'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'programme', v_prog[1], 'funded_by', 'demo', 'demo:743:prj:01:link:programme'
   where not exists (select 1 from proj.links x where x.id = '7197b445-9866-3421-8308-3d7a8a2bc3b1'::uuid) and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid) and v_prog[1] is not null;
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, chc_centre_id, role, source_system, source_record_id)
  select 'c4c3127a-e293-3016-abe6-ade41f73cf67'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'chc_centre', 'fc423a3a-d9ae-3d37-95d4-4b7b68b5c7e0'::uuid, 'delivery_point', 'demo', 'demo:743:prj:01:link:chc'
   where not exists (select 1 from proj.links x where x.id = 'c4c3127a-e293-3016-abe6-ade41f73cf67'::uuid) and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, ifc_cluster_id, role, source_system, source_record_id)
  select '2109265c-2c39-3771-8f19-ba1532474d06'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'ifc_cluster', 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, 'located_in', 'demo', 'demo:743:prj:01:link:ifc'
   where not exists (select 1 from proj.links x where x.id = '2109265c-2c39-3771-8f19-ba1532474d06'::uuid) and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, institution_id, role, source_system, source_record_id)
  select '631650f1-aafd-301b-95ef-37da7d857751'::uuid, 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'institution', '6520977d-0ba9-3485-99d0-71e6d93c7311'::uuid, 'fund_recipient', 'demo', 'demo:743:prj:02:link:ms'
   where not exists (select 1 from proj.links x where x.id = '631650f1-aafd-301b-95ef-37da7d857751'::uuid) and exists (select 1 from proj.projects y where y.id = 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, programme_id, role, source_system, source_record_id)
  select '5af98681-07d7-3e54-8d30-b7cc8103936e'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'programme', v_prog[3], 'counts_towards', 'demo', 'demo:743:prj:03:link:programme'
   where not exists (select 1 from proj.links x where x.id = '5af98681-07d7-3e54-8d30-b7cc8103936e'::uuid) and exists (select 1 from proj.projects y where y.id = 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid) and v_prog[3] is not null;
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, ifc_cluster_id, role, source_system, source_record_id)
  select 'bd65e3b7-3f47-391f-96d7-a22dfcefca7b'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'ifc_cluster', '18fd16c1-cb00-33bd-962d-3fce4e844588'::uuid, 'covers', 'demo', 'demo:743:prj:03:link:ifc'
   where not exists (select 1 from proj.links x where x.id = 'bd65e3b7-3f47-391f-96d7-a22dfcefca7b'::uuid) and exists (select 1 from proj.projects y where y.id = 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, chc_centre_id, role, source_system, source_record_id)
  select 'ca02b3d5-6d17-3482-a9f0-f6af07a5069d'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'chc_centre', '44a5d577-919d-3a1c-b96f-4108cc25a740'::uuid, 'created_by_project', 'demo', 'demo:743:prj:03:link:chc'
   where not exists (select 1 from proj.links x where x.id = 'ca02b3d5-6d17-3482-a9f0-f6af07a5069d'::uuid) and exists (select 1 from proj.projects y where y.id = 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid);
  update chc.equipment set unit_id = 'e4987cd9-2602-3ea5-a046-03082886c3c9'::uuid where id = 'a19ba9d2-a816-3950-9412-1c332013156a'::uuid and unit_id is null
     and exists (select 1 from proj.units y where y.id = 'e4987cd9-2602-3ea5-a046-03082886c3c9'::uuid);

  -- Women entrepreneurs pipeline: individual enterprises across the stages, each linked to a demo SHG (no names).
  insert into proj.projects (id, district_id, geo_unit_id, project_type_id, programme_id, name_en, name_te, description, source_reference, sanctioned_on, start_date, sanctioned_amount, details, source_system, source_record_id)
  select 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_root, v_type_ent, null, 'Demo women entrepreneurs pipeline (sample)', 'డెమో మహిళా వ్యవస్థాపకుల పైప్‌లైన్ (నమూనా)', 'Sample data for demonstration. Enterprises are known by their code only.', null, null, (v_today - 240), null, '{}'::jsonb, 'demo', 'demo:743:prj:ent'
   where not exists (select 1 from proj.projects x where x.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid) and v_type_ent is not null;
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '4053b85a-7b71-31ec-bee7-a20a831a20c2'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_v[1], 'individual_enterprise', null, 'agriculture', 'Sample agriculture enterprise (demo)', true, 270000, null, null, (v_today - 68), 'demo', 'demo:743:prj:ent:unit:01'
   where not exists (select 1 from proj.units x where x.id = '4053b85a-7b71-31ec-bee7-a20a831a20c2'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '4cae4fc0-db89-3074-9ac5-79d50e9467e1'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '4053b85a-7b71-31ec-bee7-a20a831a20c2'::uuid, v_d, 'institution', 'd530e111-944f-3975-9e91-3fb1ea432a5c'::uuid, 'enterprise_shg', (v_today - 68), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:01:shg'
   where not exists (select 1 from proj.links x where x.id = '4cae4fc0-db89-3074-9ac5-79d50e9467e1'::uuid) and exists (select 1 from proj.units y where y.id = '4053b85a-7b71-31ec-bee7-a20a831a20c2'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select 'be825383-bfd6-3588-bb73-836ecf96160d'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_v[3], 'individual_enterprise', null, 'livestock', 'Sample livestock enterprise (demo)', true, 220000, null, null, (v_today - 76), 'demo', 'demo:743:prj:ent:unit:02'
   where not exists (select 1 from proj.units x where x.id = 'be825383-bfd6-3588-bb73-836ecf96160d'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'f291c2d7-e73e-3be7-9b5c-4cb3ad8aaeea'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, 'be825383-bfd6-3588-bb73-836ecf96160d'::uuid, v_d, 'institution', '711c49e6-18e9-32d7-ab69-0ba487c3626d'::uuid, 'enterprise_shg', (v_today - 76), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:02:shg'
   where not exists (select 1 from proj.links x where x.id = 'f291c2d7-e73e-3be7-9b5c-4cb3ad8aaeea'::uuid) and exists (select 1 from proj.units y where y.id = 'be825383-bfd6-3588-bb73-836ecf96160d'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '375b9877-37df-3667-b046-7e2265efc640'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_v[5], 'individual_enterprise', null, 'manufacturing', 'Sample manufacturing enterprise (demo)', false, 150000, null, null, (v_today - 84), 'demo', 'demo:743:prj:ent:unit:03'
   where not exists (select 1 from proj.units x where x.id = '375b9877-37df-3667-b046-7e2265efc640'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'b4b91455-b820-35b5-89ec-9adb1bbac05d'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '375b9877-37df-3667-b046-7e2265efc640'::uuid, v_d, 'institution', 'abb38c9c-c988-3652-be10-f19144365f9d'::uuid, 'enterprise_shg', (v_today - 84), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:03:shg'
   where not exists (select 1 from proj.links x where x.id = 'b4b91455-b820-35b5-89ec-9adb1bbac05d'::uuid) and exists (select 1 from proj.units y where y.id = '375b9877-37df-3667-b046-7e2265efc640'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '2f649567-ff80-3499-8213-e327ea5e8ddf'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_v[5], 'individual_enterprise', null, 'horticulture', 'Sample horticulture enterprise (demo)', true, 230000, null, null, (v_today - 92), 'demo', 'demo:743:prj:ent:unit:04'
   where not exists (select 1 from proj.units x where x.id = '2f649567-ff80-3499-8213-e327ea5e8ddf'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '9a158ffe-4ee3-3162-869b-059e5fb35ebf'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '2f649567-ff80-3499-8213-e327ea5e8ddf'::uuid, v_d, 'institution', '30f8c7b5-a805-372f-ace1-e9f6ba30e0a0'::uuid, 'enterprise_shg', (v_today - 92), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:04:shg'
   where not exists (select 1 from proj.links x where x.id = '9a158ffe-4ee3-3162-869b-059e5fb35ebf'::uuid) and exists (select 1 from proj.units y where y.id = '2f649567-ff80-3499-8213-e327ea5e8ddf'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select 'fa1742e5-4fe7-3c2a-8ee8-c89c537a4f4b'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_v[7], 'individual_enterprise', null, 'services', 'Sample services enterprise (demo)', true, 260000, null, null, (v_today - 100), 'demo', 'demo:743:prj:ent:unit:05'
   where not exists (select 1 from proj.units x where x.id = 'fa1742e5-4fe7-3c2a-8ee8-c89c537a4f4b'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '4d579594-d4d2-3b23-b22b-08cdd0ce47ec'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, 'fa1742e5-4fe7-3c2a-8ee8-c89c537a4f4b'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Loan sanctioned (sample update, awaiting review).', '{}'::jsonb, (((v_today - 3)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:743:prj:ent:unit:05:ev:01'
   where not exists (select 1 from proj.events x where x.id = '4d579594-d4d2-3b23-b22b-08cdd0ce47ec'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'f7c612f4-80dc-3b3e-b3a5-e205197fc09b'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, 'fa1742e5-4fe7-3c2a-8ee8-c89c537a4f4b'::uuid, v_d, 'institution', '7e7b5119-856a-373a-af77-d12197ffd25b'::uuid, 'enterprise_shg', (v_today - 100), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:05:shg'
   where not exists (select 1 from proj.links x where x.id = 'f7c612f4-80dc-3b3e-b3a5-e205197fc09b'::uuid) and exists (select 1 from proj.units y where y.id = 'fa1742e5-4fe7-3c2a-8ee8-c89c537a4f4b'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '75009a17-d49a-3b19-ab0e-08a1865cd022'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_v[9], 'individual_enterprise', null, 'fisheries', 'Sample fisheries enterprise (demo)', false, 230000, null, null, (v_today - 108), 'demo', 'demo:743:prj:ent:unit:06'
   where not exists (select 1 from proj.units x where x.id = '75009a17-d49a-3b19-ab0e-08a1865cd022'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '31580b4c-00ae-3f15-9afb-abd10bab140a'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '75009a17-d49a-3b19-ab0e-08a1865cd022'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Loan sanctioned (sample update, awaiting review).', '{}'::jsonb, (((v_today - 3)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:743:prj:ent:unit:06:ev:01'
   where not exists (select 1 from proj.events x where x.id = '31580b4c-00ae-3f15-9afb-abd10bab140a'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '575807ec-e631-3b0f-815e-d264b1d72b1f'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '75009a17-d49a-3b19-ab0e-08a1865cd022'::uuid, v_d, 'institution', 'c840e56c-88d9-3082-afad-289cf4600cc4'::uuid, 'enterprise_shg', (v_today - 108), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:06:shg'
   where not exists (select 1 from proj.links x where x.id = '575807ec-e631-3b0f-815e-d264b1d72b1f'::uuid) and exists (select 1 from proj.units y where y.id = '75009a17-d49a-3b19-ab0e-08a1865cd022'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select 'cb8dafd8-615f-334e-9d5e-35c68d752ae5'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_v[11], 'individual_enterprise', null, 'trading', 'Sample trading enterprise (demo)', true, 220000, 70000, v_credit[1], (v_today - 116), 'demo', 'demo:743:prj:ent:unit:07'
   where not exists (select 1 from proj.units x where x.id = 'cb8dafd8-615f-334e-9d5e-35c68d752ae5'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'c80fbc86-3ec8-3fd7-8e1d-228a176c3254'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, 'cb8dafd8-615f-334e-9d5e-35c68d752ae5'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 96)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:07:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'c80fbc86-3ec8-3fd7-8e1d-228a176c3254'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'a54463ba-2099-30cb-b441-e3e047a2ad6f'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, 'cb8dafd8-615f-334e-9d5e-35c68d752ae5'::uuid, v_d, 'institution', 'b397866a-9554-3122-b196-e47790fb551c'::uuid, 'enterprise_shg', (v_today - 116), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:07:shg'
   where not exists (select 1 from proj.links x where x.id = 'a54463ba-2099-30cb-b441-e3e047a2ad6f'::uuid) and exists (select 1 from proj.units y where y.id = 'cb8dafd8-615f-334e-9d5e-35c68d752ae5'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '520c9c13-35ba-3571-aab2-31c8c8f51e45'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_v[11], 'individual_enterprise', null, 'sericulture', 'Sample sericulture enterprise (demo)', true, 130000, 190000, v_credit[1], (v_today - 124), 'demo', 'demo:743:prj:ent:unit:08'
   where not exists (select 1 from proj.units x where x.id = '520c9c13-35ba-3571-aab2-31c8c8f51e45'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '093f2447-36a6-3c26-9fca-2c697db62bc0'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '520c9c13-35ba-3571-aab2-31c8c8f51e45'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 104)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:08:ev:01'
   where not exists (select 1 from proj.events x where x.id = '093f2447-36a6-3c26-9fca-2c697db62bc0'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '2d3005ae-ea19-3edc-8a36-0497688c33a8'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '520c9c13-35ba-3571-aab2-31c8c8f51e45'::uuid, v_d, 'institution', '60f20bbb-9953-3fb6-965c-ae31231e2f6d'::uuid, 'enterprise_shg', (v_today - 124), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:08:shg'
   where not exists (select 1 from proj.links x where x.id = '2d3005ae-ea19-3edc-8a36-0497688c33a8'::uuid) and exists (select 1 from proj.units y where y.id = '520c9c13-35ba-3571-aab2-31c8c8f51e45'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select 'b6551374-c5f2-3402-82fc-ffd32046fa3b'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_v[13], 'individual_enterprise', null, 'apiculture', 'Sample apiculture enterprise (demo)', false, 230000, 110000, v_credit[1], (v_today - 132), 'demo', 'demo:743:prj:ent:unit:09'
   where not exists (select 1 from proj.units x where x.id = 'b6551374-c5f2-3402-82fc-ffd32046fa3b'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '20fcbc05-d9ab-32f7-b976-220e64d8c7f5'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, 'b6551374-c5f2-3402-82fc-ffd32046fa3b'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 112)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:09:ev:01'
   where not exists (select 1 from proj.events x where x.id = '20fcbc05-d9ab-32f7-b976-220e64d8c7f5'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '8ef372f5-e907-3624-a287-1b1d0ee15c3e'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, 'b6551374-c5f2-3402-82fc-ffd32046fa3b'::uuid, v_d, 'status_change', 'dropped', 'fund_lapse', 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 92)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:09:ev:02'
   where not exists (select 1 from proj.events x where x.id = '8ef372f5-e907-3624-a287-1b1d0ee15c3e'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '4b4a0e2a-cc3f-37c7-81b9-c82e6f6d2d50'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, 'b6551374-c5f2-3402-82fc-ffd32046fa3b'::uuid, v_d, 'institution', '4cf6b26a-322a-35e7-b2ea-38011b431a9f'::uuid, 'enterprise_shg', (v_today - 132), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:09:shg'
   where not exists (select 1 from proj.links x where x.id = '4b4a0e2a-cc3f-37c7-81b9-c82e6f6d2d50'::uuid) and exists (select 1 from proj.units y where y.id = 'b6551374-c5f2-3402-82fc-ffd32046fa3b'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select 'e54badb6-2882-3d1d-a25a-ebda2877af9a'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_v[15], 'individual_enterprise', null, 'agriculture', 'Sample agriculture enterprise (demo)', true, 210000, 80000, v_credit[1], (v_today - 140), 'demo', 'demo:743:prj:ent:unit:10'
   where not exists (select 1 from proj.units x where x.id = 'e54badb6-2882-3d1d-a25a-ebda2877af9a'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'bbd1e9cc-8540-36d4-82c3-be8aa4ea2422'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, 'e54badb6-2882-3d1d-a25a-ebda2877af9a'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 120)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:10:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'bbd1e9cc-8540-36d4-82c3-be8aa4ea2422'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '1a0aff21-2a45-3f9b-add8-6faa9738239a'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, 'e54badb6-2882-3d1d-a25a-ebda2877af9a'::uuid, v_d, 'status_change', 'grounded', null, 'Asset grounded (sample update, awaiting review).', '{}'::jsonb, (((v_today - 2)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:743:prj:ent:unit:10:ev:02'
   where not exists (select 1 from proj.events x where x.id = '1a0aff21-2a45-3f9b-add8-6faa9738239a'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '31f3d7b0-ee4f-3374-991f-d1caef303d90'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, 'e54badb6-2882-3d1d-a25a-ebda2877af9a'::uuid, v_d, 'institution', 'be2ce42b-7730-353d-98d4-f64b64bdf4f8'::uuid, 'enterprise_shg', (v_today - 140), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:10:shg'
   where not exists (select 1 from proj.links x where x.id = '31f3d7b0-ee4f-3374-991f-d1caef303d90'::uuid) and exists (select 1 from proj.units y where y.id = 'e54badb6-2882-3d1d-a25a-ebda2877af9a'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '18afd218-9457-3476-9dd9-8434f3a16857'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_v[17], 'individual_enterprise', null, 'livestock', 'Sample livestock enterprise (demo)', true, 140000, 160000, v_credit[1], (v_today - 148), 'demo', 'demo:743:prj:ent:unit:11'
   where not exists (select 1 from proj.units x where x.id = '18afd218-9457-3476-9dd9-8434f3a16857'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '556611d5-d816-3188-ad0e-4bdae64e07fb'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '18afd218-9457-3476-9dd9-8434f3a16857'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 128)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:11:ev:01'
   where not exists (select 1 from proj.events x where x.id = '556611d5-d816-3188-ad0e-4bdae64e07fb'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '1e9e6338-c3bd-3335-9225-2348d4b966e4'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '18afd218-9457-3476-9dd9-8434f3a16857'::uuid, v_d, 'status_change', 'grounded', null, 'Asset grounded (sample update, awaiting review).', '{}'::jsonb, (((v_today - 2)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:743:prj:ent:unit:11:ev:02'
   where not exists (select 1 from proj.events x where x.id = '1e9e6338-c3bd-3335-9225-2348d4b966e4'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '1a9cfb8c-35e1-3ba8-950c-47136d514719'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '18afd218-9457-3476-9dd9-8434f3a16857'::uuid, v_d, 'institution', 'aaa3bce4-5dfe-358b-bf96-b48e8dd2f12b'::uuid, 'enterprise_shg', (v_today - 148), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:11:shg'
   where not exists (select 1 from proj.links x where x.id = '1a9cfb8c-35e1-3ba8-950c-47136d514719'::uuid) and exists (select 1 from proj.units y where y.id = '18afd218-9457-3476-9dd9-8434f3a16857'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '21e25572-600f-3997-b0af-d0ecceb6d8c4'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_v[17], 'individual_enterprise', null, 'manufacturing', 'Sample manufacturing enterprise (demo)', false, 110000, 140000, v_credit[1], (v_today - 156), 'demo', 'demo:743:prj:ent:unit:12'
   where not exists (select 1 from proj.units x where x.id = '21e25572-600f-3997-b0af-d0ecceb6d8c4'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'b756b960-4087-3967-b831-d1108d5a0ac0'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '21e25572-600f-3997-b0af-d0ecceb6d8c4'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 136)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:12:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'b756b960-4087-3967-b831-d1108d5a0ac0'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'de36a995-d9e6-3851-b094-54a619a3634b'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '21e25572-600f-3997-b0af-d0ecceb6d8c4'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 111)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:12:ev:02'
   where not exists (select 1 from proj.events x where x.id = 'de36a995-d9e6-3851-b094-54a619a3634b'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '483d4422-948e-3707-b1f8-1d895a9a2047'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '21e25572-600f-3997-b0af-d0ecceb6d8c4'::uuid, v_d, 'institution', '6618cdab-d78a-3899-bf8e-c91c88a239c9'::uuid, 'enterprise_shg', (v_today - 156), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:12:shg'
   where not exists (select 1 from proj.links x where x.id = '483d4422-948e-3707-b1f8-1d895a9a2047'::uuid) and exists (select 1 from proj.units y where y.id = '21e25572-600f-3997-b0af-d0ecceb6d8c4'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '61c4e502-dd59-310a-ae88-e9626d067cad'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_v[19], 'individual_enterprise', null, 'horticulture', 'Sample horticulture enterprise (demo)', true, 50000, 50000, v_credit[1], (v_today - 164), 'demo', 'demo:743:prj:ent:unit:13'
   where not exists (select 1 from proj.units x where x.id = '61c4e502-dd59-310a-ae88-e9626d067cad'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '0126cb6d-7aa9-3627-a8b3-49fd74bab8bc'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '61c4e502-dd59-310a-ae88-e9626d067cad'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 144)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:13:ev:01'
   where not exists (select 1 from proj.events x where x.id = '0126cb6d-7aa9-3627-a8b3-49fd74bab8bc'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '79c4631a-c7a0-3209-88e8-fc50f11791c6'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '61c4e502-dd59-310a-ae88-e9626d067cad'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 119)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:13:ev:02'
   where not exists (select 1 from proj.events x where x.id = '79c4631a-c7a0-3209-88e8-fc50f11791c6'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'ee2d454d-d5b2-3e5b-a498-dde59a99a275'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '61c4e502-dd59-310a-ae88-e9626d067cad'::uuid, v_d, 'institution', '540bfad0-54dc-3e61-b3fc-8857e26ab1a5'::uuid, 'enterprise_shg', (v_today - 164), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:13:shg'
   where not exists (select 1 from proj.links x where x.id = 'ee2d454d-d5b2-3e5b-a498-dde59a99a275'::uuid) and exists (select 1 from proj.units y where y.id = '61c4e502-dd59-310a-ae88-e9626d067cad'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '49bbc2ae-2b37-3574-8a24-dd42dd11b0a9'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_v[21], 'individual_enterprise', null, 'services', 'Sample services enterprise (demo)', true, 250000, 30000, v_credit[1], (v_today - 172), 'demo', 'demo:743:prj:ent:unit:14'
   where not exists (select 1 from proj.units x where x.id = '49bbc2ae-2b37-3574-8a24-dd42dd11b0a9'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'cbe949e4-ede6-322d-8f7e-eb3173a41ee6'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '49bbc2ae-2b37-3574-8a24-dd42dd11b0a9'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 152)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:14:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'cbe949e4-ede6-322d-8f7e-eb3173a41ee6'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '64084574-fd45-3c78-a2d5-3fe27338dad3'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '49bbc2ae-2b37-3574-8a24-dd42dd11b0a9'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 127)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:14:ev:02'
   where not exists (select 1 from proj.events x where x.id = '64084574-fd45-3c78-a2d5-3fe27338dad3'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'ca05ad3a-67e4-3c4e-a1c2-b6e7ee62deb0'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '49bbc2ae-2b37-3574-8a24-dd42dd11b0a9'::uuid, v_d, 'institution', '89a2cef6-d204-37b2-bded-f9766788d406'::uuid, 'enterprise_shg', (v_today - 172), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:14:shg'
   where not exists (select 1 from proj.links x where x.id = 'ca05ad3a-67e4-3c4e-a1c2-b6e7ee62deb0'::uuid) and exists (select 1 from proj.units y where y.id = '49bbc2ae-2b37-3574-8a24-dd42dd11b0a9'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '815ff867-298e-3b5a-ad40-326d47ff1e49'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_v[23], 'individual_enterprise', null, 'fisheries', 'Sample fisheries enterprise (demo)', false, 80000, 150000, v_credit[1], (v_today - 180), 'demo', 'demo:743:prj:ent:unit:15'
   where not exists (select 1 from proj.units x where x.id = '815ff867-298e-3b5a-ad40-326d47ff1e49'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '994591ab-5179-3ef7-8f84-765f4575e8e8'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '815ff867-298e-3b5a-ad40-326d47ff1e49'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 160)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:15:ev:01'
   where not exists (select 1 from proj.events x where x.id = '994591ab-5179-3ef7-8f84-765f4575e8e8'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'ee102beb-57dc-31b7-9c71-284bb1f3183f'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '815ff867-298e-3b5a-ad40-326d47ff1e49'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 135)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:15:ev:02'
   where not exists (select 1 from proj.events x where x.id = 'ee102beb-57dc-31b7-9c71-284bb1f3183f'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '22251834-c266-359a-aa23-a17d1edfb677'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '815ff867-298e-3b5a-ad40-326d47ff1e49'::uuid, v_d, 'institution', 'a6513130-a98e-35ba-b77f-a7ee21a0cabd'::uuid, 'enterprise_shg', (v_today - 180), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:15:shg'
   where not exists (select 1 from proj.links x where x.id = '22251834-c266-359a-aa23-a17d1edfb677'::uuid) and exists (select 1 from proj.units y where y.id = '815ff867-298e-3b5a-ad40-326d47ff1e49'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '1d15937c-8f67-3f0e-822a-2ca8679d60b3'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_v[23], 'individual_enterprise', null, 'trading', 'Sample trading enterprise (demo)', true, 120000, null, null, (v_today - 188), 'demo', 'demo:743:prj:ent:unit:16'
   where not exists (select 1 from proj.units x where x.id = '1d15937c-8f67-3f0e-822a-2ca8679d60b3'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '5324e6d8-d606-3f7b-b85a-355b33e0ac04'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '1d15937c-8f67-3f0e-822a-2ca8679d60b3'::uuid, v_d, 'status_change', 'on_hold', 'beneficiary_not_interested', 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 158)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:16:ev:01'
   where not exists (select 1 from proj.events x where x.id = '5324e6d8-d606-3f7b-b85a-355b33e0ac04'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'fe41bc50-b747-3dfb-91e2-b811db9cea39'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, '1d15937c-8f67-3f0e-822a-2ca8679d60b3'::uuid, v_d, 'institution', '12b01097-7783-3a7f-b81f-0ee4571fd8c7'::uuid, 'enterprise_shg', (v_today - 188), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:16:shg'
   where not exists (select 1 from proj.links x where x.id = 'fe41bc50-b747-3dfb-91e2-b811db9cea39'::uuid) and exists (select 1 from proj.units y where y.id = '1d15937c-8f67-3f0e-822a-2ca8679d60b3'::uuid);

  -- Assignments (owner decision 28-Nov-2026, #186): only with serp.demo_assign_staff = on (local stack / tests), and then only to

  -- people who already hold a current role in the district (looked up; skipped when none). By default a demo project names no person.
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '9fda2a79-3d5d-3ce1-b02e-4b2af950b62b'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, v_d, v_owner, 'owner', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:743:prj:01:as:owner'
   where not exists (select 1 from proj.assignments x where x.id = '9fda2a79-3d5d-3ce1-b02e-4b2af950b62b'::uuid) and v_assign and v_owner is not null and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '4699eef2-8f5c-37f2-8ea5-3de9ef3c4656'::uuid, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, v_d, v_reviewer, 'reviewer', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:743:prj:01:as:reviewer'
   where not exists (select 1 from proj.assignments x where x.id = '4699eef2-8f5c-37f2-8ea5-3de9ef3c4656'::uuid) and v_assign and v_reviewer is not null and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select 'f780e90c-2c05-3dc4-a33b-31ac6550bfe6'::uuid, 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid, v_d, v_owner, 'owner', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:743:prj:02:as:owner'
   where not exists (select 1 from proj.assignments x where x.id = 'f780e90c-2c05-3dc4-a33b-31ac6550bfe6'::uuid) and v_assign and v_owner is not null and exists (select 1 from proj.projects y where y.id = 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select 'cf11af55-9fdb-3831-9694-745227c06e48'::uuid, 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid, v_d, v_reviewer, 'reviewer', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:743:prj:02:as:reviewer'
   where not exists (select 1 from proj.assignments x where x.id = 'cf11af55-9fdb-3831-9694-745227c06e48'::uuid) and v_assign and v_reviewer is not null and exists (select 1 from proj.projects y where y.id = 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '1b3e8c3e-1fd3-3832-987c-7efb55d02308'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, v_d, v_owner, 'owner', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:743:prj:03:as:owner'
   where not exists (select 1 from proj.assignments x where x.id = '1b3e8c3e-1fd3-3832-987c-7efb55d02308'::uuid) and v_assign and v_owner is not null and exists (select 1 from proj.projects y where y.id = 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '62810f9e-4f0e-321d-949c-c318acfbbb4e'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, v_d, v_reviewer, 'reviewer', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:743:prj:03:as:reviewer'
   where not exists (select 1 from proj.assignments x where x.id = '62810f9e-4f0e-321d-949c-c318acfbbb4e'::uuid) and v_assign and v_reviewer is not null and exists (select 1 from proj.projects y where y.id = 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '8f7cfa50-b19f-3322-8279-53c655a1aded'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_owner, 'owner', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:as:owner'
   where not exists (select 1 from proj.assignments x where x.id = '8f7cfa50-b19f-3322-8279-53c655a1aded'::uuid) and v_assign and v_owner is not null and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '086b1ce3-4ae2-3ff1-a1cc-a4a12c15cdb7'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, v_d, v_reviewer, 'reviewer', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:as:reviewer'
   where not exists (select 1 from proj.assignments x where x.id = '086b1ce3-4ae2-3ff1-a1cc-a4a12c15cdb7'::uuid) and v_assign and v_reviewer is not null and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);

  -- Legs and milestones are written by the spine from the template; tag them as demo rows of their demo project.
  update proj.legs l set source_system = 'demo', source_record_id = 'demo:743:leg:' || l.project_id::text || ':' || l.key
   where l.project_id in ('21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid) and l.source_system is distinct from 'demo';
  update proj.milestones m set source_system = 'demo', source_record_id = 'demo:743:milestone:' || m.project_id::text || ':' || coalesce(m.unit_id::text, 'project') || ':' || m.code
   where m.project_id in ('21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid, 'f46a1ccd-5732-3b3e-9a37-b59ecf12dc1e'::uuid, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid) and m.source_system is distinct from 'demo';

  -- Produce and buyers: buyers, lots in draft and checked states (none published unless serp.demo_with_public = on), enquiries with matches.
  insert into mkt.buyers (id, district_id, name, buyer_type, place, contact_email, website, notes, source_system, source_record_id)
  select '224333eb-2709-3118-93e4-61131a5c0321'::uuid, v_d, 'Demo buyer 01 — sample traders', 'trader', 'Sample place (demo)', 'demo.buyer01@example.com', null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:buyer:01'
   where not exists (select 1 from mkt.buyers x where x.id = '224333eb-2709-3118-93e4-61131a5c0321'::uuid) and not exists (select 1 from mkt.buyers y where y.district_id = v_d and lower(btrim(y.name)) = lower('Demo buyer 01 — sample traders') and y.deleted_at is null);
  insert into mkt.buyers (id, district_id, name, buyer_type, place, contact_email, website, notes, source_system, source_record_id)
  select '3ef702b3-9165-3d18-a05f-a3b74ad2abf8'::uuid, v_d, 'Demo buyer 02 — sample processors', 'processor', 'Sample place (demo)', 'demo.buyer02@example.com', null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:buyer:02'
   where not exists (select 1 from mkt.buyers x where x.id = '3ef702b3-9165-3d18-a05f-a3b74ad2abf8'::uuid) and not exists (select 1 from mkt.buyers y where y.district_id = v_d and lower(btrim(y.name)) = lower('Demo buyer 02 — sample processors') and y.deleted_at is null);
  insert into mkt.buyers (id, district_id, name, buyer_type, place, contact_email, website, notes, source_system, source_record_id)
  select 'a131e0b9-3802-319e-bbc7-e1555b06632b'::uuid, v_d, 'Demo buyer 03 — sample retail chain', 'retailer', 'Sample place (demo)', 'demo.buyer03@example.com', null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:buyer:03'
   where not exists (select 1 from mkt.buyers x where x.id = 'a131e0b9-3802-319e-bbc7-e1555b06632b'::uuid) and not exists (select 1 from mkt.buyers y where y.district_id = v_d and lower(btrim(y.name)) = lower('Demo buyer 03 — sample retail chain') and y.deleted_at is null);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, trust_level, source_system, source_record_id)
  select '477aaa9d-0285-3f72-b297-be94c85304a2'::uuid, v_d, v_m[1], v_ck[1], v_c[1], case when v_ck[1] = 'service' then null else 'expected' end, case when v_ck[1] <> 'service' and 'expected' = 'expected' then 40 end, case when v_ck[1] <> 'service' and 'expected' = 'expected' then 60 end, case when v_ck[1] <> 'service' and 'expected' = 'stock' then 60 end, case when v_ck[1] = 'service' then 'Sample capacity (demo)' end, 'Demo variety A (sample)', '{1,2,3}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration', 'draft', null, null, 'reported', 'demo', 'demo:743:mkt:lot:01'
   where not exists (select 1 from mkt.lots x where x.id = '477aaa9d-0285-3f72-b297-be94c85304a2'::uuid) and v_c[1] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '86a9d398-7dea-3a85-8d6f-87934702c563'::uuid, '477aaa9d-0285-3f72-b297-be94c85304a2'::uuid, 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:lot:01:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = '86a9d398-7dea-3a85-8d6f-87934702c563'::uuid) and exists (select 1 from mkt.lots y where y.id = '477aaa9d-0285-3f72-b297-be94c85304a2'::uuid);
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select 'a3b03185-1376-3591-9d88-298085c5d7be'::uuid, '477aaa9d-0285-3f72-b297-be94c85304a2'::uuid, 'd530e111-944f-3975-9e91-3fb1ea432a5c'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:lot:01:producer:02'
   where not exists (select 1 from mkt.lot_producers x where x.id = 'a3b03185-1376-3591-9d88-298085c5d7be'::uuid) and exists (select 1 from mkt.lots y where y.id = '477aaa9d-0285-3f72-b297-be94c85304a2'::uuid);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, trust_level, source_system, source_record_id)
  select '95935d48-fc48-3dd1-bca5-9aca3e989304'::uuid, v_d, v_m[1], v_ck[2], v_c[2], case when v_ck[2] = 'service' then null else 'stock' end, case when v_ck[2] <> 'service' and 'stock' = 'expected' then 0 end, case when v_ck[2] <> 'service' and 'stock' = 'expected' then 12 end, case when v_ck[2] <> 'service' and 'stock' = 'stock' then 12 end, case when v_ck[2] = 'service' then 'Sample capacity (demo)' end, 'Demo variety B (sample)', '{11,12,1,2}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration', 'draft', now(), 'Sample check (demo)', 'verified', 'demo', 'demo:743:mkt:lot:02'
   where not exists (select 1 from mkt.lots x where x.id = '95935d48-fc48-3dd1-bca5-9aca3e989304'::uuid) and v_c[2] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '01a1733d-d5d3-31f5-a40b-3e3c87cab5d7'::uuid, '95935d48-fc48-3dd1-bca5-9aca3e989304'::uuid, '63facfdc-3548-3f50-a79a-ec642a3a599f'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:lot:02:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = '01a1733d-d5d3-31f5-a40b-3e3c87cab5d7'::uuid) and exists (select 1 from mkt.lots y where y.id = '95935d48-fc48-3dd1-bca5-9aca3e989304'::uuid);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, trust_level, source_system, source_record_id)
  select '29c48790-c770-3b7d-8910-36af311efe9c'::uuid, v_d, v_m[2], v_ck[3], v_c[3], case when v_ck[3] = 'service' then null else 'expected' end, case when v_ck[3] <> 'service' and 'expected' = 'expected' then 5 end, case when v_ck[3] <> 'service' and 'expected' = 'expected' then 8 end, case when v_ck[3] <> 'service' and 'expected' = 'stock' then 8 end, case when v_ck[3] = 'service' then 'Sample capacity (demo)' end, 'Demo variety C (sample)', '{3,4,5}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration', 'draft', null, null, 'reported', 'demo', 'demo:743:mkt:lot:03'
   where not exists (select 1 from mkt.lots x where x.id = '29c48790-c770-3b7d-8910-36af311efe9c'::uuid) and v_c[3] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '2d6c6ea0-9079-3f72-82c9-ee8212a1edfb'::uuid, '29c48790-c770-3b7d-8910-36af311efe9c'::uuid, '711c49e6-18e9-32d7-ab69-0ba487c3626d'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:lot:03:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = '2d6c6ea0-9079-3f72-82c9-ee8212a1edfb'::uuid) and exists (select 1 from mkt.lots y where y.id = '29c48790-c770-3b7d-8910-36af311efe9c'::uuid);
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '519bdc6c-3f82-3b4f-9d21-46538554efa8'::uuid, '29c48790-c770-3b7d-8910-36af311efe9c'::uuid, 'abb38c9c-c988-3652-be10-f19144365f9d'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:lot:03:producer:02'
   where not exists (select 1 from mkt.lot_producers x where x.id = '519bdc6c-3f82-3b4f-9d21-46538554efa8'::uuid) and exists (select 1 from mkt.lots y where y.id = '29c48790-c770-3b7d-8910-36af311efe9c'::uuid);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, trust_level, source_system, source_record_id)
  select 'a1c15f9f-5832-3da2-8f34-747050ed1bc8'::uuid, v_d, v_m[1], v_ck[1], v_c[1], case when v_ck[1] = 'service' then null else 'stock' end, case when v_ck[1] <> 'service' and 'stock' = 'expected' then 0 end, case when v_ck[1] <> 'service' and 'stock' = 'expected' then 20 end, case when v_ck[1] <> 'service' and 'stock' = 'stock' then 20 end, case when v_ck[1] = 'service' then 'Sample capacity (demo)' end, 'Demo variety D (sample)', '{11,12}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration', 'draft', now(), 'Sample check (demo)', 'verified', 'demo', 'demo:743:mkt:lot:04'
   where not exists (select 1 from mkt.lots x where x.id = 'a1c15f9f-5832-3da2-8f34-747050ed1bc8'::uuid) and v_c[1] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '937a64c8-d35c-32cd-a7f2-9747140ad9c2'::uuid, 'a1c15f9f-5832-3da2-8f34-747050ed1bc8'::uuid, 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:lot:04:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = '937a64c8-d35c-32cd-a7f2-9747140ad9c2'::uuid) and exists (select 1 from mkt.lots y where y.id = 'a1c15f9f-5832-3da2-8f34-747050ed1bc8'::uuid);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, published_at, trust_level, source_system, source_record_id)
  select '6871e8ae-055b-3863-b64c-2e3ddd4e06c4'::uuid, v_d, v_m[1], v_ck[2], v_c[2], case when v_ck[2] = 'service' then null else 'stock' end, case when v_ck[2] <> 'service' and 'stock' = 'expected' then 0 end, case when v_ck[2] <> 'service' and 'stock' = 'expected' then 10 end, case when v_ck[2] <> 'service' and 'stock' = 'stock' then 10 end, case when v_ck[2] = 'service' then 'Sample capacity (demo)' end, 'Sample lot (demo)', '{1,2,3,4,5,6,7,8,9,10,11,12}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration. Published only because the demo pack was loaded with --with-public.', 'published', now(), 'Sample check (demo)', now(), 'published', 'demo', 'demo:743:mkt:lot:public'
   where not exists (select 1 from mkt.lots x where x.id = '6871e8ae-055b-3863-b64c-2e3ddd4e06c4'::uuid) and v_public and v_c[2] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select 'dc9c09f6-5a68-3c7e-ad84-35593ef54e12'::uuid, '6871e8ae-055b-3863-b64c-2e3ddd4e06c4'::uuid, '63facfdc-3548-3f50-a79a-ec642a3a599f'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:lot:public:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = 'dc9c09f6-5a68-3c7e-ad84-35593ef54e12'::uuid) and exists (select 1 from mkt.lots y where y.id = '6871e8ae-055b-3863-b64c-2e3ddd4e06c4'::uuid);
  insert into mkt.enquiries (id, district_id, lot_id, commodity_id, buyer_id, organisation, buyer_type, contact_name, contact_email, channel, received_on, quantity_t, delivery_place, preferred_from, preferred_to, quality_requirements, consent_at, buyer_checked_at, buyer_check_note, stage, introduced_at, notes, source_system, source_record_id)
  select '929db475-2ac8-37ae-b6b0-9ca81126ba84'::uuid, v_d, '477aaa9d-0285-3f72-b297-be94c85304a2'::uuid, (select y.commodity_id from mkt.lots y where y.id = '477aaa9d-0285-3f72-b297-be94c85304a2'::uuid), '224333eb-2709-3118-93e4-61131a5c0321'::uuid, 'Demo buyer 01 — sample traders', 'trader', 'Sample contact (demo)', 'demo.buyer01@example.com', 'email', (v_today - 5), 20, 'Sample delivery place (demo)', (v_today - -15), (v_today - -60), 'Sample quality requirement (demo)', (((v_today - 5)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), null, null, 'enquiry', null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:enq:01'
   where not exists (select 1 from mkt.enquiries x where x.id = '929db475-2ac8-37ae-b6b0-9ca81126ba84'::uuid) and exists (select 1 from mkt.lots y where y.id = '477aaa9d-0285-3f72-b297-be94c85304a2'::uuid);
  insert into mkt.enquiries (id, district_id, lot_id, commodity_id, buyer_id, organisation, buyer_type, contact_name, contact_email, channel, received_on, quantity_t, delivery_place, preferred_from, preferred_to, quality_requirements, consent_at, buyer_checked_at, buyer_check_note, stage, introduced_at, notes, source_system, source_record_id)
  select '96cebfb1-e52c-39ce-8362-79f8a86c8d39'::uuid, v_d, '95935d48-fc48-3dd1-bca5-9aca3e989304'::uuid, (select y.commodity_id from mkt.lots y where y.id = '95935d48-fc48-3dd1-bca5-9aca3e989304'::uuid), '3ef702b3-9165-3d18-a05f-a3b74ad2abf8'::uuid, 'Demo buyer 02 — sample processors', 'processor', 'Sample contact (demo)', 'demo.buyer02@example.com', 'phone', (v_today - 12), 12, 'Sample delivery place (demo)', (v_today - -15), (v_today - -60), 'Sample quality requirement (demo)', (((v_today - 12)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), (((v_today - 11)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'Sample call-back check (demo)', 'matched', null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:enq:02'
   where not exists (select 1 from mkt.enquiries x where x.id = '96cebfb1-e52c-39ce-8362-79f8a86c8d39'::uuid) and exists (select 1 from mkt.lots y where y.id = '95935d48-fc48-3dd1-bca5-9aca3e989304'::uuid);
  insert into mkt.lot_matches (id, enquiry_id, lot_id, institution_id, district_id, qty_t, note, source_system, source_record_id)
  select '1ead4eff-9bbf-38c0-976d-a658e3666efb'::uuid, '96cebfb1-e52c-39ce-8362-79f8a86c8d39'::uuid, '95935d48-fc48-3dd1-bca5-9aca3e989304'::uuid, '63facfdc-3548-3f50-a79a-ec642a3a599f'::uuid, v_d, 8, 'Sample data for demonstration', 'demo', 'demo:743:mkt:enq:02:match:01'
   where not exists (select 1 from mkt.lot_matches x where x.id = '1ead4eff-9bbf-38c0-976d-a658e3666efb'::uuid) and exists (select 1 from mkt.enquiries y where y.id = '96cebfb1-e52c-39ce-8362-79f8a86c8d39'::uuid);
  insert into mkt.lot_matches (id, enquiry_id, lot_id, institution_id, district_id, qty_t, note, source_system, source_record_id)
  select '12b1aa9a-1a9a-33d1-818c-b47ff3aae4cc'::uuid, '96cebfb1-e52c-39ce-8362-79f8a86c8d39'::uuid, '95935d48-fc48-3dd1-bca5-9aca3e989304'::uuid, '30f8c7b5-a805-372f-ace1-e9f6ba30e0a0'::uuid, v_d, 4, 'Sample data for demonstration', 'demo', 'demo:743:mkt:enq:02:match:02'
   where not exists (select 1 from mkt.lot_matches x where x.id = '12b1aa9a-1a9a-33d1-818c-b47ff3aae4cc'::uuid) and exists (select 1 from mkt.enquiries y where y.id = '96cebfb1-e52c-39ce-8362-79f8a86c8d39'::uuid);
  insert into mkt.enquiries (id, district_id, lot_id, commodity_id, buyer_id, organisation, buyer_type, contact_name, contact_email, channel, received_on, quantity_t, delivery_place, preferred_from, preferred_to, quality_requirements, consent_at, buyer_checked_at, buyer_check_note, stage, introduced_at, notes, source_system, source_record_id)
  select 'dcdfbfb2-a9d9-30d6-b79a-9aae115d80a7'::uuid, v_d, 'a1c15f9f-5832-3da2-8f34-747050ed1bc8'::uuid, (select y.commodity_id from mkt.lots y where y.id = 'a1c15f9f-5832-3da2-8f34-747050ed1bc8'::uuid), 'a131e0b9-3802-319e-bbc7-e1555b06632b'::uuid, 'Demo buyer 03 — sample retail chain', 'retailer', 'Sample contact (demo)', 'demo.buyer03@example.com', 'letter', (v_today - 20), 15, 'Sample delivery place (demo)', (v_today - -15), (v_today - -60), 'Sample quality requirement (demo)', (((v_today - 20)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), (((v_today - 19)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'Sample call-back check (demo)', 'introduced', (((v_today - 17)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'Sample data for demonstration', 'demo', 'demo:743:mkt:enq:03'
   where not exists (select 1 from mkt.enquiries x where x.id = 'dcdfbfb2-a9d9-30d6-b79a-9aae115d80a7'::uuid) and exists (select 1 from mkt.lots y where y.id = 'a1c15f9f-5832-3da2-8f34-747050ed1bc8'::uuid);
  insert into mkt.lot_matches (id, enquiry_id, lot_id, institution_id, district_id, qty_t, note, source_system, source_record_id)
  select '3dba3a38-e668-3b1e-82a6-6e452a56ca99'::uuid, 'dcdfbfb2-a9d9-30d6-b79a-9aae115d80a7'::uuid, 'a1c15f9f-5832-3da2-8f34-747050ed1bc8'::uuid, 'b625abbf-f2c5-3446-9657-e75b79d3f07e'::uuid, v_d, 15, 'Sample data for demonstration', 'demo', 'demo:743:mkt:enq:03:match:01'
   where not exists (select 1 from mkt.lot_matches x where x.id = '3dba3a38-e668-3b1e-82a6-6e452a56ca99'::uuid) and exists (select 1 from mkt.enquiries y where y.id = 'dcdfbfb2-a9d9-30d6-b79a-9aae115d80a7'::uuid);

  -- Data Exchange: one committed demo batch (SHG register) in the history. Its rows point at demo SHGs with target_row_version -1,

  -- so the import rollback refuses it ("records changed"); the demo pack is removed with remove.sql, not by rollback.
  insert into exchange.import_batches (id, district_id, template_code, external_system, file_name, file_kind, file_sha256, file_bytes, sheet_name, headers, mapping, status, row_count, counts, source_system, source_record_id)
  select 'be0154de-f260-34e8-9249-9f1de719868b'::uuid, v_d, 'inst.shg', 'district_register', 'demo-sample-shg-register-743.csv', 'csv', '27e6706fca85a0d9512d27ed8acf4d9d0b6a4ab058c471ce75e783995337fbd0', 1024, null, '["SHG code","SHG name","Village","Members","Members as of"]'::jsonb, '{"official_code":"SHG code","name_en":"SHG name","village":"Village","members_count":"Members","members_as_of":"Members as of"}'::jsonb, 'uploaded', 6, '{}'::jsonb, 'demo', 'demo:743:exchange:batch:01'
   where not exists (select 1 from exchange.import_batches x where x.id = 'be0154de-f260-34e8-9249-9f1de719868b'::uuid) and exists (select 1 from exchange.templates t where t.code = 'inst.shg' and t.record_status = 'active') and exists (select 1 from exchange.external_systems s where s.code = 'district_register' and s.record_status = 'active');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '6308e607-c321-32bf-8dc5-e143ad3684f5'::uuid, 'be0154de-f260-34e8-9249-9f1de719868b'::uuid, v_d, v_v[1], 1, '{"SHG code":"DEMO-743-SHG-001","SHG name":"Demo SHG 001 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-743-SHG-001","name_en":"Demo SHG 001 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', 'd1f963ec-99e6-30d1-9ae7-8b91238279db'::uuid, -1, 'demo', 'demo:743:exchange:batch:01:row:001'
   where not exists (select 1 from exchange.import_rows x where x.id = '6308e607-c321-32bf-8dc5-e143ad3684f5'::uuid) and exists (select 1 from exchange.import_batches y where y.id = 'be0154de-f260-34e8-9249-9f1de719868b'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select 'e3c02119-2ab7-387b-88aa-452138539945'::uuid, 'be0154de-f260-34e8-9249-9f1de719868b'::uuid, v_d, v_v[1], 2, '{"SHG code":"DEMO-743-SHG-002","SHG name":"Demo SHG 002 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-743-SHG-002","name_en":"Demo SHG 002 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', 'a5fa84f6-d98e-37d4-9ae0-479dc67cb9f7'::uuid, -1, 'demo', 'demo:743:exchange:batch:01:row:002'
   where not exists (select 1 from exchange.import_rows x where x.id = 'e3c02119-2ab7-387b-88aa-452138539945'::uuid) and exists (select 1 from exchange.import_batches y where y.id = 'be0154de-f260-34e8-9249-9f1de719868b'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select 'faa578cf-5004-3c30-8a72-b0a8512ba4f4'::uuid, 'be0154de-f260-34e8-9249-9f1de719868b'::uuid, v_d, v_v[1], 3, '{"SHG code":"DEMO-743-SHG-003","SHG name":"Demo SHG 003 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-743-SHG-003","name_en":"Demo SHG 003 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', 'd530e111-944f-3975-9e91-3fb1ea432a5c'::uuid, -1, 'demo', 'demo:743:exchange:batch:01:row:003'
   where not exists (select 1 from exchange.import_rows x where x.id = 'faa578cf-5004-3c30-8a72-b0a8512ba4f4'::uuid) and exists (select 1 from exchange.import_batches y where y.id = 'be0154de-f260-34e8-9249-9f1de719868b'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select 'ba1f2556-63b7-312a-b86c-18ac87612158'::uuid, 'be0154de-f260-34e8-9249-9f1de719868b'::uuid, v_d, v_v[1], 4, '{"SHG code":"DEMO-743-SHG-004","SHG name":"Demo SHG 004 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-743-SHG-004","name_en":"Demo SHG 004 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', '4366eb7c-e45a-3533-aeac-03ee03fa3d9d'::uuid, -1, 'demo', 'demo:743:exchange:batch:01:row:004'
   where not exists (select 1 from exchange.import_rows x where x.id = 'ba1f2556-63b7-312a-b86c-18ac87612158'::uuid) and exists (select 1 from exchange.import_batches y where y.id = 'be0154de-f260-34e8-9249-9f1de719868b'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '3042f6fe-add3-3444-bd46-ae1b4a10a7d6'::uuid, 'be0154de-f260-34e8-9249-9f1de719868b'::uuid, v_d, v_v[3], 5, '{"SHG code":"DEMO-743-SHG-005","SHG name":"Demo SHG 005 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-743-SHG-005","name_en":"Demo SHG 005 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', '96345ff0-11f5-3cf5-b556-5831c75cd807'::uuid, -1, 'demo', 'demo:743:exchange:batch:01:row:005'
   where not exists (select 1 from exchange.import_rows x where x.id = '3042f6fe-add3-3444-bd46-ae1b4a10a7d6'::uuid) and exists (select 1 from exchange.import_batches y where y.id = 'be0154de-f260-34e8-9249-9f1de719868b'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '40a92ea1-5297-3722-89bf-6f252c939c97'::uuid, 'be0154de-f260-34e8-9249-9f1de719868b'::uuid, v_d, v_v[3], 6, '{"SHG code":"DEMO-743-SHG-006","SHG name":"Demo SHG 006 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-743-SHG-006","name_en":"Demo SHG 006 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', '711c49e6-18e9-32d7-ab69-0ba487c3626d'::uuid, -1, 'demo', 'demo:743:exchange:batch:01:row:006'
   where not exists (select 1 from exchange.import_rows x where x.id = '40a92ea1-5297-3722-89bf-6f252c939c97'::uuid) and exists (select 1 from exchange.import_batches y where y.id = 'be0154de-f260-34e8-9249-9f1de719868b'::uuid and y.status = 'uploaded');
  update exchange.import_batches set status = 'validated', counts = '{"insert": 6}'::jsonb where id = 'be0154de-f260-34e8-9249-9f1de719868b'::uuid and status = 'uploaded';
  update exchange.import_batches set status = 'committed', counts = '{"insert": 6, "inserted": 6, "updated": 0, "skipped": 0}'::jsonb where id = 'be0154de-f260-34e8-9249-9f1de719868b'::uuid and status = 'validated';

  -- Schemes: enable demo programmes for the district (only where no row exists; tagged in settings) and set FY targets.
  insert into proj.programme_districts (district_id, programme_id, status, note_en, settings)
  select v_d, p.id, 'enabled', 'Enabled by the demo data pack (sample)', jsonb_build_object('demo_source_record_id', 'demo:743:scheme:' || p.code)
    from proj.programmes p
   where p.id = any (v_prog || v_credit)
     and not exists (select 1 from proj.programme_districts y where y.district_id = v_d and y.programme_id = p.id);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '5ca1c41d-c46e-332a-8fa0-22b508e0ee33'::uuid, v_d, null, v_prog[1], v_fy, null, 360, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:743:target:01:district'
   where not exists (select 1 from proj.targets x where x.id = '5ca1c41d-c46e-332a-8fa0-22b508e0ee33'::uuid) and v_prog[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[1] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'bcecd7b0-bae8-3654-9438-627dcfbe51ba'::uuid, v_d, v_m[1], v_prog[1], v_fy, null, 90, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:743:target:01:mandal:1'
   where not exists (select 1 from proj.targets x where x.id = 'bcecd7b0-bae8-3654-9438-627dcfbe51ba'::uuid) and v_prog[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[1] and y.geo_unit_id = v_m[1] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '42e27f5f-93b6-3dbc-9a00-08b0e4f08d8d'::uuid, v_d, v_m[2], v_prog[1], v_fy, null, 90, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:743:target:01:mandal:2'
   where not exists (select 1 from proj.targets x where x.id = '42e27f5f-93b6-3dbc-9a00-08b0e4f08d8d'::uuid) and v_prog[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[1] and y.geo_unit_id = v_m[2] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'cc033338-276c-3214-9642-fd32d2285029'::uuid, v_d, v_m[3], v_prog[1], v_fy, null, 90, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:743:target:01:mandal:3'
   where not exists (select 1 from proj.targets x where x.id = 'cc033338-276c-3214-9642-fd32d2285029'::uuid) and v_prog[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[1] and y.geo_unit_id = v_m[3] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '31ae18f1-3398-31da-a952-419476758b98'::uuid, v_d, v_m[4], v_prog[1], v_fy, null, 90, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:743:target:01:mandal:4'
   where not exists (select 1 from proj.targets x where x.id = '31ae18f1-3398-31da-a952-419476758b98'::uuid) and v_prog[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[1] and y.geo_unit_id = v_m[4] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'cea3028c-0fc8-33d9-8a23-a50b16ffc4a2'::uuid, v_d, null, v_prog[2], v_fy, null, 380, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:743:target:02:district'
   where not exists (select 1 from proj.targets x where x.id = 'cea3028c-0fc8-33d9-8a23-a50b16ffc4a2'::uuid) and v_prog[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[2] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'fcda4dfa-2e37-3c61-a6bd-2eeb5bb6ba25'::uuid, v_d, v_m[1], v_prog[2], v_fy, null, 95, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:743:target:02:mandal:1'
   where not exists (select 1 from proj.targets x where x.id = 'fcda4dfa-2e37-3c61-a6bd-2eeb5bb6ba25'::uuid) and v_prog[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[2] and y.geo_unit_id = v_m[1] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '8bf63284-0472-3755-8eb3-55a8bd108cb2'::uuid, v_d, v_m[2], v_prog[2], v_fy, null, 95, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:743:target:02:mandal:2'
   where not exists (select 1 from proj.targets x where x.id = '8bf63284-0472-3755-8eb3-55a8bd108cb2'::uuid) and v_prog[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[2] and y.geo_unit_id = v_m[2] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'cf64cde2-c177-337e-a616-e1412bf04e63'::uuid, v_d, v_m[3], v_prog[2], v_fy, null, 95, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:743:target:02:mandal:3'
   where not exists (select 1 from proj.targets x where x.id = 'cf64cde2-c177-337e-a616-e1412bf04e63'::uuid) and v_prog[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[2] and y.geo_unit_id = v_m[3] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'b9d6ddc5-8514-3201-a0a9-076d211a36e9'::uuid, v_d, v_m[4], v_prog[2], v_fy, null, 95, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:743:target:02:mandal:4'
   where not exists (select 1 from proj.targets x where x.id = 'b9d6ddc5-8514-3201-a0a9-076d211a36e9'::uuid) and v_prog[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[2] and y.geo_unit_id = v_m[4] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'fc3bd7f4-f21c-3f76-adc8-d4194c6d6e69'::uuid, v_d, null, v_prog[3], v_fy, null, 200, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:743:target:03:district'
   where not exists (select 1 from proj.targets x where x.id = 'fc3bd7f4-f21c-3f76-adc8-d4194c6d6e69'::uuid) and v_prog[3] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[3] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '8d4eb795-c761-3354-bb52-82100916044b'::uuid, v_d, null, v_prog[4], v_fy, null, 560, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:743:target:04:district'
   where not exists (select 1 from proj.targets x where x.id = '8d4eb795-c761-3354-bb52-82100916044b'::uuid) and v_prog[4] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[4] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '4711bca3-63a2-3241-bd5f-b8e69477b253'::uuid, v_d, null, v_credit[1], v_fy, null, 12.6, 'inr_crore', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:743:target:05:district'
   where not exists (select 1 from proj.targets x where x.id = '4711bca3-63a2-3241-bd5f-b8e69477b253'::uuid) and v_credit[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_credit[1] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'd6acc1cc-6466-32f1-918d-08bffe36dc9c'::uuid, v_d, null, v_credit[2], v_fy, null, 15.95, 'inr_crore', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:743:target:06:district'
   where not exists (select 1 from proj.targets x where x.id = 'd6acc1cc-6466-32f1-918d-08bffe36dc9c'::uuid) and v_credit[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_credit[2] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);

  -- Tasks (work.*): owners and watchers are people who already hold a role in the district (by permission), else the permission group.
  if not v_assign then
    raise notice 'demo: tasks of district % are owned by permission groups (no person, no watcher, escalations without a target); serp.demo_assign_staff is off', v_dcode;
  elsif v_p_lead is null or v_p_field is null or v_p_head is null or v_p_crp is null or v_p_author is null then
    raise notice 'demo: district % has no holder for some task owners (lead %, field %, head %, field staff %, report sender %); those tasks are owned by the permission group',
      v_dcode, v_p_lead is not null, v_p_field is not null, v_p_head is not null, v_p_crp is not null, v_p_author is not null;
  end if;

  -- Two "Demo template (sample)" templates, DISABLED: an enabled one would make the daily job (pg_cron work-run-due) create untagged tasks for real staff (#412).
  insert into work.task_templates (id, district_id, geo_unit_id, code, title_en, title_te, description_en, description_te, recurrence, lead_days, owner_rule, form_key, priority, reminder_before_days, enabled, valid_from, valid_to, is_example, note_en, source_system, source_record_id)
  select 'ae2f5971-b429-3c97-a281-bbe1af6a1852'::uuid, v_d, v_m[1], 'demo.monthly_visit_sample', 'Demo template (sample): monthly SHG visit note', 'డెమో టెంప్లేట్ (నమూనా): నెలవారీ SHG సందర్శన నోట్', 'Sample data for demonstration: a configuration example of the demo pack, kept switched off.', null, '{"freq":"monthly","day":25}'::jsonb, 10, '{"kind":"each_holder","permission":"field.report.create"}'::jsonb, 'field.visit_note_sample', 'normal', null, false, null, null, false, 'Sample data for demonstration (demo pack). Not an official reporting calendar.', 'demo', 'demo:743:task:template:01'
   where not exists (select 1 from work.task_templates x where x.id = 'ae2f5971-b429-3c97-a281-bbe1af6a1852'::uuid) and not exists (select 1 from work.task_templates y where y.district_id = v_d and y.code = 'demo.monthly_visit_sample' and y.deleted_at is null);
  insert into work.task_templates (id, district_id, geo_unit_id, code, title_en, title_te, description_en, description_te, recurrence, lead_days, owner_rule, form_key, priority, reminder_before_days, enabled, valid_from, valid_to, is_example, note_en, source_system, source_record_id)
  select 'e31293ac-8994-3b89-b6c5-08cf7d6f9357'::uuid, v_d, v_root, 'demo.weekly_review_sample', 'Demo template (sample): weekly review of sent reports', 'డెమో టెంప్లేట్ (నమూనా): పంపిన నివేదికల వారపు సమీక్ష', 'Sample data for demonstration: a configuration example of the demo pack, kept switched off.', null, '{"freq":"weekly","weekday":5}'::jsonb, 3, '{"kind":"group","permission":"field.report.verify"}'::jsonb, null, 'normal', null, false, null, null, false, 'Sample data for demonstration (demo pack). Not an official reporting calendar.', 'demo', 'demo:743:task:template:02'
   where not exists (select 1 from work.task_templates x where x.id = 'e31293ac-8994-3b89-b6c5-08cf7d6f9357'::uuid) and not exists (select 1 from work.task_templates y where y.district_id = v_d and y.code = 'demo.weekly_review_sample' and y.deleted_at is null);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '6f96b171-ebd5-3b07-8032-c242789abb15'::uuid, v_d, v_root, 'manual', null, null, '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid, 'Check the installation of the demo processing unit (sample)', 'డెమో ప్రాసెసింగ్ యూనిట్ ఏర్పాటు తనిఖీ (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_lead end, case when v_assign and v_p_lead is not null then null else 'work.escalation.receive' end, (v_today + 0), null, 'high', 'open', null, null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:743:task:01'
   where not exists (select 1 from work.tasks x where x.id = '6f96b171-ebd5-3b07-8032-c242789abb15'::uuid) and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-36ac-b44f-952d47c5de3a'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '93be54a5-61a9-3b78-880e-fccc0e8e1466'::uuid, v_d, v_root, 'manual', null, null, 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid, 'Follow up the demo enterprise credit applications (sample)', 'డెమో సంస్థల రుణ దరఖాస్తుల పర్యవేక్షణ (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_lead end, case when v_assign and v_p_lead is not null then null else 'work.escalation.receive' end, (v_today + 3), null, 'normal', 'in_progress', null, null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:743:task:02'
   where not exists (select 1 from work.tasks x where x.id = '93be54a5-61a9-3b78-880e-fccc0e8e1466'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-39b5-b786-b3e156c405ff'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select 'c06db54b-47c2-3e6e-9305-8568d63f9bd7'::uuid, v_d, v_root, 'manual', null, null, null, 'Reconcile the demo fund release (sample)', 'డెమో నిధుల విడుదల సరిపోల్చడం (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_lead end, case when v_assign and v_p_lead is not null then null else 'work.escalation.receive' end, (v_today + 5), null, 'normal', 'blocked', 'Waiting for a sample statement from the bank (demo).', null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:743:task:03'
   where not exists (select 1 from work.tasks x where x.id = 'c06db54b-47c2-3e6e-9305-8568d63f9bd7'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '0d9d200c-2cb1-3439-96c6-2b260cbf299f'::uuid, v_d, v_root, 'manual', null, null, null, 'Send the demo monthly progress note (sample)', 'డెమో నెలవారీ పురోగతి నోట్ పంపడం (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_lead end, case when v_assign and v_p_lead is not null then null else 'work.escalation.receive' end, (v_today + -4), null, 'high', 'open', null, null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:743:task:04'
   where not exists (select 1 from work.tasks x where x.id = '0d9d200c-2cb1-3439-96c6-2b260cbf299f'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '13060264-e1fe-332e-b080-b70b3a258895'::uuid, v_d, v_root, 'manual', null, null, null, 'Share the demo meeting minutes (sample)', 'డెమో సమావేశ వివరాలు పంచుకోవడం (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_lead end, case when v_assign and v_p_lead is not null then null else 'work.escalation.receive' end, (v_today + -3), null, 'normal', 'done', null, 'Done (sample).', '[]'::jsonb, null, null, (((v_today - 2)::timestamp + interval '16 hours') at time zone 'Asia/Kolkata'), null, 'inactive', 'demo', 'demo:743:task:05'
   where not exists (select 1 from work.tasks x where x.id = '13060264-e1fe-332e-b080-b70b3a258895'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '1f2f880f-70bd-3e38-9b10-da6e4e4ebe2f'::uuid, v_d, v_root, 'manual', null, null, null, 'Collect the demo attendance sheet (sample)', 'డెమో హాజరు పట్టిక సేకరణ (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_lead end, case when v_assign and v_p_lead is not null then null else 'work.escalation.receive' end, (v_today + 2), null, 'normal', 'cancelled', null, 'Cancelled: a duplicate sample task (demo).', '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:743:task:06'
   where not exists (select 1 from work.tasks x where x.id = '1f2f880f-70bd-3e38-9b10-da6e4e4ebe2f'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select 'ca974331-a760-3334-88c3-660241669597'::uuid, v_d, v_p_field_unit, 'manual', null, null, null, 'Verify the demo SHG grading list (sample)', 'డెమో SHG గ్రేడింగ్ జాబితా ధృవీకరణ (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_field end, case when v_assign and v_p_field is not null then null else 'work.escalation.receive' end, (v_today + -2), null, 'normal', 'open', null, null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:743:task:07'
   where not exists (select 1 from work.tasks x where x.id = 'ca974331-a760-3334-88c3-660241669597'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '1d813873-1162-3639-9cb4-6103ed1c506e'::uuid, v_d, v_p_field_unit, 'manual', null, null, null, 'Plan the demo village visits for the week (sample)', 'ఈ వారం డెమో గ్రామ సందర్శనల ప్రణాళిక (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_field end, case when v_assign and v_p_field is not null then null else 'work.escalation.receive' end, (v_today + 0), null, 'normal', 'in_progress', null, null, '[{"text":"Sample step one (demo)","done":true},{"text":"Sample step two (demo)","done":false}]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:743:task:08'
   where not exists (select 1 from work.tasks x where x.id = '1d813873-1162-3639-9cb4-6103ed1c506e'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '71638ddf-9f1e-32f8-ba14-c79c12204dea'::uuid, v_d, v_p_field_unit, 'manual', null, null, null, 'Review the demo VO books of accounts (sample)', 'డెమో VO ఖాతా పుస్తకాల సమీక్ష (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_field end, case when v_assign and v_p_field is not null then null else 'work.escalation.receive' end, (v_today + 6), null, 'normal', 'open', null, null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:743:task:09'
   where not exists (select 1 from work.tasks x where x.id = '71638ddf-9f1e-32f8-ba14-c79c12204dea'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '5e42be0b-4707-3ff0-81f6-c7c56a046880'::uuid, v_d, v_p_field_unit, 'manual', null, null, null, 'Hold the demo follow-up meeting (sample)', 'డెమో తదుపరి సమావేశం నిర్వహణ (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_field end, case when v_assign and v_p_field is not null then null else 'work.escalation.receive' end, (v_today + 20), null, 'normal', 'open', null, null, '[]'::jsonb, null, '1d813873-1162-3639-9cb4-6103ed1c506e'::uuid, null, null, 'inactive', 'demo', 'demo:743:task:10'
   where not exists (select 1 from work.tasks x where x.id = '5e42be0b-4707-3ff0-81f6-c7c56a046880'::uuid) and exists (select 1 from work.tasks y where y.id = '1d813873-1162-3639-9cb4-6103ed1c506e'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '5ea18d4d-fb64-38b8-bf0d-80d6ceb0dea1'::uuid, v_d, v_p_field_unit, 'manual', null, null, null, 'Hold the demo mandal review meeting (sample)', 'డెమో మండల సమీక్ష సమావేశం (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_field end, case when v_assign and v_p_field is not null then null else 'work.escalation.receive' end, (v_today + -9), null, 'normal', 'blocked', 'The sample hall is not available (demo).', null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:743:task:11'
   where not exists (select 1 from work.tasks x where x.id = '5ea18d4d-fb64-38b8-bf0d-80d6ceb0dea1'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '360912b7-b7d2-3d05-a28f-01c11065eaf2'::uuid, v_d, v_root, 'manual', null, null, null, 'Approve the demo quarterly plan (sample)', 'డెమో త్రైమాసిక ప్రణాళిక ఆమోదం (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_head end, case when v_assign and v_p_head is not null then null else 'work.escalation.top' end, (v_today + 2), null, 'high', 'open', null, null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:743:task:12'
   where not exists (select 1 from work.tasks x where x.id = '360912b7-b7d2-3d05-a28f-01c11065eaf2'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '005ae96c-5699-3ab7-b4e8-2f3afe8d13e1'::uuid, v_d, v_p_crp_unit, 'manual', null, null, null, 'Send the demo field visit note (sample)', 'డెమో క్షేత్ర సందర్శన నోట్ పంపడం (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_crp end, case when v_assign and v_p_crp is not null then null else 'field.report.create' end, (v_today + 4), null, 'normal', 'open', null, null, '[]'::jsonb, 'field.visit_note_sample', null, null, null, 'inactive', 'demo', 'demo:743:task:13'
   where not exists (select 1 from work.tasks x where x.id = '005ae96c-5699-3ab7-b4e8-2f3afe8d13e1'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '4f919f10-87d5-3076-bb9b-28b07231d099'::uuid, v_d, v_p_author_unit, 'manual', null, null, null, 'Send last month''s demo visit note (sample)', 'గత నెల డెమో సందర్శన నోట్ పంపడం (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_author end, case when v_assign and v_p_author is not null then null else 'field.report.create' end, (v_today + -5), null, 'normal', 'open', null, null, '[]'::jsonb, 'field.visit_note_sample', null, null, null, 'inactive', 'demo', 'demo:743:task:14'
   where not exists (select 1 from work.tasks x where x.id = '4f919f10-87d5-3076-bb9b-28b07231d099'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select 'ed9511e0-dfca-3368-9504-f73aa8e46e6e'::uuid, v_d, v_p_crp_unit, 'manual', null, null, null, 'Collect the demo group meeting count (sample)', 'డెమో సంఘ సమావేశాల సంఖ్య సేకరణ (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_crp end, case when v_assign and v_p_crp is not null then null else 'field.report.create' end, (v_today + 0), null, 'normal', 'open', null, null, '[]'::jsonb, null, null, null, null, 'inactive', 'demo', 'demo:743:task:15'
   where not exists (select 1 from work.tasks x where x.id = 'ed9511e0-dfca-3368-9504-f73aa8e46e6e'::uuid);
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, letter_due, priority, status, blocked_reason, status_note, checklist, form_key, waits_for_task_id, completed_at, completed_by, record_status, source_system, source_record_id)
  select '44d69392-ba69-322a-8216-f61c699219c6'::uuid, v_d, v_p_author_unit, 'manual', null, null, null, 'Send the demo IFC monthly summary (sample)', 'డెమో IFC నెలవారీ సారాంశం పంపడం (నమూనా)', 'Sample data for demonstration. Not a real task.', case when v_assign then v_p_author end, case when v_assign and v_p_author is not null then null else 'field.report.create' end, (v_today + 5), null, 'normal', 'open', null, null, '[]'::jsonb, 'field.ifc_summary_sample', null, null, null, 'inactive', 'demo', 'demo:743:task:16'
   where not exists (select 1 from work.tasks x where x.id = '44d69392-ba69-322a-8216-f61c699219c6'::uuid);

  -- A milestone task of a demo project (one open, planned milestone of the storage godown project), owned by its project owner: only with serp.demo_assign_staff = on.
  select m.id into v_ms_task from proj.milestones m
   where m.project_id = 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid and m.deleted_at is null and m.actual_on is null and m.planned_on is not null
   order by m.planned_on, m.code limit 1;
  insert into work.tasks (id, district_id, geo_unit_id, source_type, source_id, period_key, project_id, title_en, title_te, description, owner_user_id, owner_permission, due_on, priority, status, record_status, source_system, source_record_id)
  select 'db588c4a-873d-3660-b18e-7202201ba980'::uuid, v_d, coalesce((select m.geo_unit_id from proj.milestones m where m.id = v_ms_task), v_root), 'milestone', v_ms_task, null, 'af781e9b-1c2b-3232-bdfc-31d6f717ed23'::uuid, (select m.name_en from proj.milestones m where m.id = v_ms_task), (select m.name_te from proj.milestones m where m.id = v_ms_task), 'Sample data for demonstration: the milestone of a demo project.', v_owner, null, (select m.planned_on from proj.milestones m where m.id = v_ms_task), 'normal', 'open', 'inactive', 'demo', 'demo:743:task:17'
   where not exists (select 1 from work.tasks x where x.id = 'db588c4a-873d-3660-b18e-7202201ba980'::uuid) and v_assign and v_ms_task is not null and v_owner is not null and work.holds(v_owner, 'work.task.mine', v_d, null)
     and not exists (select 1 from work.tasks y where y.source_type = 'milestone' and y.source_id = v_ms_task and y.deleted_at is null);

  -- Watchers (people with My tasks in the district): only with serp.demo_assign_staff = on.
  insert into work.task_watchers (id, task_id, user_id, note, district_id, source_system, source_record_id)
  select 'a2d42977-acd6-3911-b317-bcc6e3ccf90e'::uuid, '6f96b171-ebd5-3b07-8032-c242789abb15'::uuid, v_p_head, 'Sample watcher (demo).', v_d, 'demo', 'demo:743:task:01:watcher:head'
   where not exists (select 1 from work.task_watchers x where x.id = 'a2d42977-acd6-3911-b317-bcc6e3ccf90e'::uuid) and v_assign and v_p_head is not null and work.holds(v_p_head, 'work.task.mine', v_d, null) and exists (select 1 from work.tasks y where y.id = '6f96b171-ebd5-3b07-8032-c242789abb15'::uuid)
     and not exists (select 1 from work.task_watchers y where y.task_id = '6f96b171-ebd5-3b07-8032-c242789abb15'::uuid and y.user_id = v_p_head and y.deleted_at is null);
  insert into work.task_watchers (id, task_id, user_id, note, district_id, source_system, source_record_id)
  select 'c27c4e97-fa2e-358e-b2f0-a1ff1fc32d85'::uuid, '71638ddf-9f1e-32f8-ba14-c79c12204dea'::uuid, v_p_lead, 'Sample watcher (demo).', v_d, 'demo', 'demo:743:task:09:watcher:lead'
   where not exists (select 1 from work.task_watchers x where x.id = 'c27c4e97-fa2e-358e-b2f0-a1ff1fc32d85'::uuid) and v_assign and v_p_lead is not null and work.holds(v_p_lead, 'work.task.mine', v_d, null) and exists (select 1 from work.tasks y where y.id = '71638ddf-9f1e-32f8-ba14-c79c12204dea'::uuid)
     and not exists (select 1 from work.task_watchers y where y.task_id = '71638ddf-9f1e-32f8-ba14-c79c12204dea'::uuid and y.user_id = v_p_lead and y.deleted_at is null);
  insert into work.task_watchers (id, task_id, user_id, note, district_id, source_system, source_record_id)
  select '3733e040-0cfd-3df2-a39b-2372fb4b45fe'::uuid, '360912b7-b7d2-3d05-a28f-01c11065eaf2'::uuid, v_p_lead, 'Sample watcher (demo).', v_d, 'demo', 'demo:743:task:12:watcher:lead'
   where not exists (select 1 from work.task_watchers x where x.id = '3733e040-0cfd-3df2-a39b-2372fb4b45fe'::uuid) and v_assign and v_p_lead is not null and work.holds(v_p_lead, 'work.task.mine', v_d, null) and exists (select 1 from work.tasks y where y.id = '360912b7-b7d2-3d05-a28f-01c11065eaf2'::uuid)
     and not exists (select 1 from work.task_watchers y where y.task_id = '360912b7-b7d2-3d05-a28f-01c11065eaf2'::uuid and y.user_id = v_p_lead and y.deleted_at is null);
  insert into work.task_watchers (id, task_id, user_id, note, district_id, source_system, source_record_id)
  select '5f725b52-d4b6-31f3-9e14-e65439b4d66f'::uuid, 'ca974331-a760-3334-88c3-660241669597'::uuid, v_p_lead, 'Sample watcher (demo).', v_d, 'demo', 'demo:743:task:07:watcher:lead'
   where not exists (select 1 from work.task_watchers x where x.id = '5f725b52-d4b6-31f3-9e14-e65439b4d66f'::uuid) and v_assign and v_p_lead is not null and work.holds(v_p_lead, 'work.task.mine', v_d, null) and exists (select 1 from work.tasks y where y.id = 'ca974331-a760-3334-88c3-660241669597'::uuid)
     and not exists (select 1 from work.task_watchers y where y.task_id = 'ca974331-a760-3334-88c3-660241669597'::uuid and y.user_id = v_p_lead and y.deleted_at is null);

  -- Reminders already sent (in-app, to the owner: the group by default) and escalations: without a target by default; with

  -- serp.demo_assign_staff = on to people of the district, one of them acknowledged.
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select '65f1e064-fbb7-3397-a9c6-2c563bdd3ff0'::uuid, 'ca974331-a760-3334-88c3-660241669597'::uuid, 'before', 2, (v_today - 4), 'inapp', null, null, null, v_d, 'demo', 'demo:743:task:07:reminder:before:2'
   where not exists (select 1 from work.task_reminders x where x.id = '65f1e064-fbb7-3397-a9c6-2c563bdd3ff0'::uuid) and exists (select 1 from work.tasks y where y.id = 'ca974331-a760-3334-88c3-660241669597'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = 'ca974331-a760-3334-88c3-660241669597'::uuid and y.offset_days = 2 and y.on_date = v_today - 4 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select '4c58504e-99e1-3fad-9165-22990d4af159'::uuid, 'ca974331-a760-3334-88c3-660241669597'::uuid, 'before', 1, (v_today - 3), 'inapp', null, null, null, v_d, 'demo', 'demo:743:task:07:reminder:before:1'
   where not exists (select 1 from work.task_reminders x where x.id = '4c58504e-99e1-3fad-9165-22990d4af159'::uuid) and exists (select 1 from work.tasks y where y.id = 'ca974331-a760-3334-88c3-660241669597'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = 'ca974331-a760-3334-88c3-660241669597'::uuid and y.offset_days = 1 and y.on_date = v_today - 3 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select '8414811b-2400-3139-b49c-91ce217cba7c'::uuid, 'ca974331-a760-3334-88c3-660241669597'::uuid, 'due', 0, (v_today - 2), 'inapp', null, null, null, v_d, 'demo', 'demo:743:task:07:reminder:due:0'
   where not exists (select 1 from work.task_reminders x where x.id = '8414811b-2400-3139-b49c-91ce217cba7c'::uuid) and exists (select 1 from work.tasks y where y.id = 'ca974331-a760-3334-88c3-660241669597'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = 'ca974331-a760-3334-88c3-660241669597'::uuid and y.offset_days = 0 and y.on_date = v_today - 2 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select 'f0818986-46c1-3519-82bd-1d201ac9b254'::uuid, 'ca974331-a760-3334-88c3-660241669597'::uuid, 'overdue', -1, (v_today - 1), 'inapp', null, null, null, v_d, 'demo', 'demo:743:task:07:reminder:overdue:-1'
   where not exists (select 1 from work.task_reminders x where x.id = 'f0818986-46c1-3519-82bd-1d201ac9b254'::uuid) and exists (select 1 from work.tasks y where y.id = 'ca974331-a760-3334-88c3-660241669597'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = 'ca974331-a760-3334-88c3-660241669597'::uuid and y.offset_days = -1 and y.on_date = v_today - 1 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select '71e39046-ffed-37c5-b926-55dd0977449e'::uuid, 'ca974331-a760-3334-88c3-660241669597'::uuid, 'overdue', -2, (v_today - 0), 'inapp', null, null, null, v_d, 'demo', 'demo:743:task:07:reminder:overdue:-2'
   where not exists (select 1 from work.task_reminders x where x.id = '71e39046-ffed-37c5-b926-55dd0977449e'::uuid) and exists (select 1 from work.tasks y where y.id = 'ca974331-a760-3334-88c3-660241669597'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = 'ca974331-a760-3334-88c3-660241669597'::uuid and y.offset_days = -2 and y.on_date = v_today - 0 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select '22fd4c83-0da9-376c-b5e7-24467a94bbda'::uuid, '0d9d200c-2cb1-3439-96c6-2b260cbf299f'::uuid, 'overdue', -3, (v_today - 1), 'inapp', null, null, null, v_d, 'demo', 'demo:743:task:04:reminder:overdue:-3'
   where not exists (select 1 from work.task_reminders x where x.id = '22fd4c83-0da9-376c-b5e7-24467a94bbda'::uuid) and exists (select 1 from work.tasks y where y.id = '0d9d200c-2cb1-3439-96c6-2b260cbf299f'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = '0d9d200c-2cb1-3439-96c6-2b260cbf299f'::uuid and y.offset_days = -3 and y.on_date = v_today - 1 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select '855e4d2b-7aee-3ac3-814f-9c2831ffc4f4'::uuid, '0d9d200c-2cb1-3439-96c6-2b260cbf299f'::uuid, 'overdue', -4, (v_today - 0), 'inapp', null, null, null, v_d, 'demo', 'demo:743:task:04:reminder:overdue:-4'
   where not exists (select 1 from work.task_reminders x where x.id = '855e4d2b-7aee-3ac3-814f-9c2831ffc4f4'::uuid) and exists (select 1 from work.tasks y where y.id = '0d9d200c-2cb1-3439-96c6-2b260cbf299f'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = '0d9d200c-2cb1-3439-96c6-2b260cbf299f'::uuid and y.offset_days = -4 and y.on_date = v_today - 0 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select '3ac10bb9-5952-36c9-b16a-dec8b4fc1519'::uuid, 'ed9511e0-dfca-3368-9504-f73aa8e46e6e'::uuid, 'before', 1, (v_today - 1), 'inapp', null, null, null, v_d, 'demo', 'demo:743:task:15:reminder:before:1'
   where not exists (select 1 from work.task_reminders x where x.id = '3ac10bb9-5952-36c9-b16a-dec8b4fc1519'::uuid) and exists (select 1 from work.tasks y where y.id = 'ed9511e0-dfca-3368-9504-f73aa8e46e6e'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = 'ed9511e0-dfca-3368-9504-f73aa8e46e6e'::uuid and y.offset_days = 1 and y.on_date = v_today - 1 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_reminders (id, task_id, kind, offset_days, on_date, channel, recipient_user_id, sent_by, note, district_id, source_system, source_record_id)
  select '39c33e76-13f0-3254-bcf5-db98cbcec86e'::uuid, 'ed9511e0-dfca-3368-9504-f73aa8e46e6e'::uuid, 'due', 0, (v_today - 0), 'inapp', null, null, null, v_d, 'demo', 'demo:743:task:15:reminder:due:0'
   where not exists (select 1 from work.task_reminders x where x.id = '39c33e76-13f0-3254-bcf5-db98cbcec86e'::uuid) and exists (select 1 from work.tasks y where y.id = 'ed9511e0-dfca-3368-9504-f73aa8e46e6e'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = 'ed9511e0-dfca-3368-9504-f73aa8e46e6e'::uuid and y.offset_days = 0 and y.on_date = v_today - 0 and y.channel = 'inapp' and y.kind <> 'manual');
  insert into work.task_escalations (id, task_id, level, on_date, reason, target_user_ids, escalated_by, note, acknowledged_by, acknowledged_at, ack_note, district_id, source_system, source_record_id)
  select '592a9b41-7142-37f2-8b41-42cd343e2db5'::uuid, '0d9d200c-2cb1-3439-96c6-2b260cbf299f'::uuid, 1, (v_today - 3), 'overdue', case when v_assign then array_remove(array[v_p_head]::uuid[], null) else '{}'::uuid[] end, null, 'Sample escalation (demo).', case when v_assign and v_p_head = any (array_remove(array[v_p_head]::uuid[], null)) then v_p_head end, case when v_assign and v_p_head = any (array_remove(array[v_p_head]::uuid[], null)) then (((v_today - 2)::timestamp + interval '15 hours') at time zone 'Asia/Kolkata') end, case when v_assign and v_p_head = any (array_remove(array[v_p_head]::uuid[], null)) then 'Sample acknowledgement (demo): following up.' end, v_d, 'demo', 'demo:743:task:04:escalation:1'
   where not exists (select 1 from work.task_escalations x where x.id = '592a9b41-7142-37f2-8b41-42cd343e2db5'::uuid) and exists (select 1 from work.tasks y where y.id = '0d9d200c-2cb1-3439-96c6-2b260cbf299f'::uuid)
     and not exists (select 1 from work.task_escalations y where y.task_id = '0d9d200c-2cb1-3439-96c6-2b260cbf299f'::uuid and y.level = 1);
  insert into work.task_escalations (id, task_id, level, on_date, reason, target_user_ids, escalated_by, note, acknowledged_by, acknowledged_at, ack_note, district_id, source_system, source_record_id)
  select 'dba362ba-0729-3514-8e7b-33d6b1f1e09b'::uuid, 'ca974331-a760-3334-88c3-660241669597'::uuid, 1, (v_today - 1), 'overdue', case when v_assign then array_remove(array[v_p_lead]::uuid[], null) else '{}'::uuid[] end, null, 'Sample escalation (demo).', null, null, null, v_d, 'demo', 'demo:743:task:07:escalation:1'
   where not exists (select 1 from work.task_escalations x where x.id = 'dba362ba-0729-3514-8e7b-33d6b1f1e09b'::uuid) and exists (select 1 from work.tasks y where y.id = 'ca974331-a760-3334-88c3-660241669597'::uuid)
     and not exists (select 1 from work.task_escalations y where y.task_id = 'ca974331-a760-3334-88c3-660241669597'::uuid and y.level = 1);
  insert into work.task_escalations (id, task_id, level, on_date, reason, target_user_ids, escalated_by, note, acknowledged_by, acknowledged_at, ack_note, district_id, source_system, source_record_id)
  select 'c587e42d-b78e-34cf-a3f4-05adc6e79f06'::uuid, '5ea18d4d-fb64-38b8-bf0d-80d6ceb0dea1'::uuid, 1, (v_today - 8), 'overdue', case when v_assign then array_remove(array[v_p_lead]::uuid[], null) else '{}'::uuid[] end, null, 'Sample escalation (demo).', null, null, null, v_d, 'demo', 'demo:743:task:11:escalation:1'
   where not exists (select 1 from work.task_escalations x where x.id = 'c587e42d-b78e-34cf-a3f4-05adc6e79f06'::uuid) and exists (select 1 from work.tasks y where y.id = '5ea18d4d-fb64-38b8-bf0d-80d6ceb0dea1'::uuid)
     and not exists (select 1 from work.task_escalations y where y.task_id = '5ea18d4d-fb64-38b8-bf0d-80d6ceb0dea1'::uuid and y.level = 1);
  insert into work.task_escalations (id, task_id, level, on_date, reason, target_user_ids, escalated_by, note, acknowledged_by, acknowledged_at, ack_note, district_id, source_system, source_record_id)
  select 'bbf59a62-7b9d-3a96-8872-3a028508866a'::uuid, '5ea18d4d-fb64-38b8-bf0d-80d6ceb0dea1'::uuid, 2, (v_today - 6), 'overdue', case when v_assign then array_remove(array[v_p_head]::uuid[], null) else '{}'::uuid[] end, null, 'Sample escalation (demo).', null, null, null, v_d, 'demo', 'demo:743:task:11:escalation:2'
   where not exists (select 1 from work.task_escalations x where x.id = 'bbf59a62-7b9d-3a96-8872-3a028508866a'::uuid) and exists (select 1 from work.tasks y where y.id = '5ea18d4d-fb64-38b8-bf0d-80d6ceb0dea1'::uuid)
     and not exists (select 1 from work.task_escalations y where y.task_id = '5ea18d4d-fb64-38b8-bf0d-80d6ceb0dea1'::uuid and y.level = 2);

  -- Field visits and reports on the two sample forms (#414). No GPS point (geo.geo_units keeps no centroid); no evidence file.
  if v_p_author is null or v_fv_note is null then
    raise notice 'demo: district % has no report sender holding field.report.create (or the sample form is missing): field reports skipped', v_dcode;
  end if;
  insert into field.visits (id, district_id, geo_unit_id, visitor_id, visited_on, purpose, subject_type, subject_id, notes, location_consent, location_precision, latitude, longitude, accuracy_m, task_id, source, client_uuid, source_system, source_record_id)
  select '5e39b1dc-b70f-3ed2-b21f-f04bff542873'::uuid, v_d, v_v[1], v_p_author, (v_pm + 4), 'monitoring', 'institution', 'd1f963ec-99e6-30d1-9ae7-8b91238279db'::uuid, 'Sample data for demonstration (demo visit).', true, 'none', null, null, null, null, 'field_app', null, 'demo', 'demo:743:field:report:01:visit'
   where not exists (select 1 from field.visits x where x.id = '5e39b1dc-b70f-3ed2-b21f-f04bff542873'::uuid) and v_p_author is not null;
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select '8e697a38-3b0e-3725-974f-114fa197f537'::uuid, v_fv_note, 'field.visit_note_sample', (select v.version from config.form_versions v where v.id = v_fv_note), v_d, v_v[1], '{"meeting_held":true,"groups_met":2,"members_present":24,"savings_collected":3200,"topics":["savings_credit","bookkeeping"],"overall":"good","follow_up_needed":false,"note":"Sample data for demonstration (demo visit note)."}'::jsonb, 'final', null, null, null, 'demo', 'demo:743:field:report:01:answers:v1'
   where not exists (select 1 from data.form_submissions x where x.id = '8e697a38-3b0e-3725-974f-114fa197f537'::uuid) and v_p_author is not null and v_fv_note is not null and config.form_answer_errors(v_fv_note_def, '{"meeting_held":true,"groups_met":2,"members_present":24,"savings_collected":3200,"topics":["savings_credit","bookkeeping"],"overall":"good","follow_up_needed":false,"note":"Sample data for demonstration (demo visit note)."}'::jsonb, true) = '{}'::jsonb;
  insert into field.reports (id, district_id, geo_unit_id, kind, form_key, form_submission_id, version, reporter_id, subject_type, subject_id, period_start, period_end, status, visit_id, task_id, source, client_uuid, source_system, source_record_id)
  select '81affa12-6de9-3853-9abd-a4ae16eb4812'::uuid, v_d, v_v[1], 'field_report', 'field.visit_note_sample', '8e697a38-3b0e-3725-974f-114fa197f537'::uuid, 1, v_p_author, 'institution', 'd1f963ec-99e6-30d1-9ae7-8b91238279db'::uuid, v_pm, v_pm_end, 'submitted', (select y.id from field.visits y where y.id = '5e39b1dc-b70f-3ed2-b21f-f04bff542873'::uuid), null, 'portal', null, 'demo', 'demo:743:field:report:01'
   where not exists (select 1 from field.reports x where x.id = '81affa12-6de9-3853-9abd-a4ae16eb4812'::uuid) and exists (select 1 from data.form_submissions y where y.id = '8e697a38-3b0e-3725-974f-114fa197f537'::uuid);
  update field.reports set status = 'accepted', review_note = null
   where id = '81affa12-6de9-3853-9abd-a4ae16eb4812'::uuid and status = 'submitted' and version = 1 and created_at = now();
  insert into field.visits (id, district_id, geo_unit_id, visitor_id, visited_on, purpose, subject_type, subject_id, notes, location_consent, location_precision, latitude, longitude, accuracy_m, task_id, source, client_uuid, source_system, source_record_id)
  select '5ef200d2-9648-3418-94da-ffa2af4725c2'::uuid, v_d, v_v[3], v_p_author, (v_pm + 9), 'handholding', 'institution', '96345ff0-11f5-3cf5-b556-5831c75cd807'::uuid, 'Sample data for demonstration (demo visit).', true, 'none', null, null, null, null, 'field_app', null, 'demo', 'demo:743:field:report:02:visit'
   where not exists (select 1 from field.visits x where x.id = '5ef200d2-9648-3418-94da-ffa2af4725c2'::uuid) and v_p_author is not null;
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select 'df4168b9-7ef2-3c39-8381-d8382ef431d3'::uuid, v_fv_note, 'field.visit_note_sample', (select v.version from config.form_versions v where v.id = v_fv_note), v_d, v_v[3], ('{"meeting_held":true,"groups_met":1,"members_present":13,"savings_collected":1450.5,"topics":["livelihoods"],"overall":"needs_attention","follow_up_needed":true,"note":"Sample data for demonstration (demo visit note)."}'::jsonb || jsonb_build_object('follow_up_by', to_char(v_today + 10, 'YYYY-MM-DD'))), 'final', null, null, null, 'demo', 'demo:743:field:report:02:answers:v1'
   where not exists (select 1 from data.form_submissions x where x.id = 'df4168b9-7ef2-3c39-8381-d8382ef431d3'::uuid) and v_p_author is not null and v_fv_note is not null and config.form_answer_errors(v_fv_note_def, ('{"meeting_held":true,"groups_met":1,"members_present":13,"savings_collected":1450.5,"topics":["livelihoods"],"overall":"needs_attention","follow_up_needed":true,"note":"Sample data for demonstration (demo visit note)."}'::jsonb || jsonb_build_object('follow_up_by', to_char(v_today + 10, 'YYYY-MM-DD'))), true) = '{}'::jsonb;
  insert into field.reports (id, district_id, geo_unit_id, kind, form_key, form_submission_id, version, reporter_id, subject_type, subject_id, period_start, period_end, status, visit_id, task_id, source, client_uuid, source_system, source_record_id)
  select '6a4e7a6a-3723-3a2a-8c5a-facce648f478'::uuid, v_d, v_v[3], 'field_report', 'field.visit_note_sample', 'df4168b9-7ef2-3c39-8381-d8382ef431d3'::uuid, 1, v_p_author, 'institution', '96345ff0-11f5-3cf5-b556-5831c75cd807'::uuid, v_pm, v_pm_end, 'submitted', (select y.id from field.visits y where y.id = '5ef200d2-9648-3418-94da-ffa2af4725c2'::uuid), null, 'portal', null, 'demo', 'demo:743:field:report:02'
   where not exists (select 1 from field.reports x where x.id = '6a4e7a6a-3723-3a2a-8c5a-facce648f478'::uuid) and exists (select 1 from data.form_submissions y where y.id = 'df4168b9-7ef2-3c39-8381-d8382ef431d3'::uuid);
  update field.reports set status = 'accepted', review_note = null
   where id = '6a4e7a6a-3723-3a2a-8c5a-facce648f478'::uuid and status = 'submitted' and version = 1 and created_at = now();
  insert into field.visits (id, district_id, geo_unit_id, visitor_id, visited_on, purpose, subject_type, subject_id, notes, location_consent, location_precision, latitude, longitude, accuracy_m, task_id, source, client_uuid, source_system, source_record_id)
  select '335c3634-bfd0-389f-a84d-fd845e009c78'::uuid, v_d, v_v[5], v_p_author, greatest(v_cm, v_today - 3), 'monitoring', 'institution', 'abb38c9c-c988-3652-be10-f19144365f9d'::uuid, 'Sample data for demonstration (demo visit).', false, 'none', null, null, null, null, 'portal', null, 'demo', 'demo:743:field:report:03:visit'
   where not exists (select 1 from field.visits x where x.id = '335c3634-bfd0-389f-a84d-fd845e009c78'::uuid) and v_p_author is not null;
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select '1713ae21-e162-3151-b5f1-d0546433c824'::uuid, v_fv_note, 'field.visit_note_sample', (select v.version from config.form_versions v where v.id = v_fv_note), v_d, v_v[5], '{"meeting_held":true,"groups_met":2,"members_present":21,"topics":["health_nutrition"],"overall":"good","follow_up_needed":false,"note":"Sample data for demonstration (demo visit note)."}'::jsonb, 'final', null, null, null, 'demo', 'demo:743:field:report:03:answers:v1'
   where not exists (select 1 from data.form_submissions x where x.id = '1713ae21-e162-3151-b5f1-d0546433c824'::uuid) and v_p_author is not null and v_fv_note is not null and config.form_answer_errors(v_fv_note_def, '{"meeting_held":true,"groups_met":2,"members_present":21,"topics":["health_nutrition"],"overall":"good","follow_up_needed":false,"note":"Sample data for demonstration (demo visit note)."}'::jsonb, true) = '{}'::jsonb;
  insert into field.reports (id, district_id, geo_unit_id, kind, form_key, form_submission_id, version, reporter_id, subject_type, subject_id, period_start, period_end, status, visit_id, task_id, source, client_uuid, source_system, source_record_id)
  select '0f71ad21-b302-335f-a0ec-4ab22572dd7b'::uuid, v_d, v_v[5], 'field_report', 'field.visit_note_sample', '1713ae21-e162-3151-b5f1-d0546433c824'::uuid, 1, v_p_author, 'institution', 'abb38c9c-c988-3652-be10-f19144365f9d'::uuid, v_cm, ((v_cm + interval '1 month')::date - 1), 'submitted', (select y.id from field.visits y where y.id = '335c3634-bfd0-389f-a84d-fd845e009c78'::uuid), null, 'portal', null, 'demo', 'demo:743:field:report:03'
   where not exists (select 1 from field.reports x where x.id = '0f71ad21-b302-335f-a0ec-4ab22572dd7b'::uuid) and exists (select 1 from data.form_submissions y where y.id = '1713ae21-e162-3151-b5f1-d0546433c824'::uuid);
  update field.reports set status = 'returned', review_note = 'Sample return reason (demo): please add the savings collected.'
   where id = '0f71ad21-b302-335f-a0ec-4ab22572dd7b'::uuid and status = 'submitted' and version = 1 and created_at = now();
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select 'c772e811-71bf-3012-8a50-ab3311942a6e'::uuid, v_fv_note, 'field.visit_note_sample', (select v.version from config.form_versions v where v.id = v_fv_note), v_d, v_v[1], '{"meeting_held":true,"groups_met":1,"members_present":11,"topics":["bookkeeping"],"overall":"needs_attention","follow_up_needed":false,"note":"Sample data for demonstration (demo visit note)."}'::jsonb, 'final', null, null, null, 'demo', 'demo:743:field:report:04:answers:v1'
   where not exists (select 1 from data.form_submissions x where x.id = 'c772e811-71bf-3012-8a50-ab3311942a6e'::uuid) and v_p_author is not null and v_fv_note is not null and config.form_answer_errors(v_fv_note_def, '{"meeting_held":true,"groups_met":1,"members_present":11,"topics":["bookkeeping"],"overall":"needs_attention","follow_up_needed":false,"note":"Sample data for demonstration (demo visit note)."}'::jsonb, true) = '{}'::jsonb;
  insert into field.reports (id, district_id, geo_unit_id, kind, form_key, form_submission_id, version, reporter_id, subject_type, subject_id, period_start, period_end, status, visit_id, task_id, source, client_uuid, source_system, source_record_id)
  select 'e2a1160a-cf2b-3fa6-ae51-cf3dc308dd95'::uuid, v_d, v_v[1], 'field_report', 'field.visit_note_sample', 'c772e811-71bf-3012-8a50-ab3311942a6e'::uuid, 1, v_p_author, 'institution', 'a5fa84f6-d98e-37d4-9ae0-479dc67cb9f7'::uuid, v_cm, ((v_cm + interval '1 month')::date - 1), 'submitted', null, null, 'portal', null, 'demo', 'demo:743:field:report:04'
   where not exists (select 1 from field.reports x where x.id = 'e2a1160a-cf2b-3fa6-ae51-cf3dc308dd95'::uuid) and exists (select 1 from data.form_submissions y where y.id = 'c772e811-71bf-3012-8a50-ab3311942a6e'::uuid);
  update field.reports set status = 'returned', review_note = 'Sample return reason (demo): please add the savings collected.'
   where id = 'e2a1160a-cf2b-3fa6-ae51-cf3dc308dd95'::uuid and status = 'submitted' and version = 1 and created_at = now();
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select '1716078e-ac36-3b52-991f-3c047dfd29ec'::uuid, v_fv_note, 'field.visit_note_sample', (select v.version from config.form_versions v where v.id = v_fv_note), v_d, v_v[1], '{"meeting_held":true,"groups_met":1,"members_present":11,"savings_collected":980,"topics":["bookkeeping"],"overall":"needs_attention","follow_up_needed":false,"note":"Sample data for demonstration (demo visit note)."}'::jsonb, 'final', null, 'c772e811-71bf-3012-8a50-ab3311942a6e'::uuid, null, 'demo', 'demo:743:field:report:04:answers:v2'
   where not exists (select 1 from data.form_submissions x where x.id = '1716078e-ac36-3b52-991f-3c047dfd29ec'::uuid) and exists (select 1 from field.reports y where y.id = 'e2a1160a-cf2b-3fa6-ae51-cf3dc308dd95'::uuid and y.status = 'returned' and y.form_submission_id = 'c772e811-71bf-3012-8a50-ab3311942a6e'::uuid)
     and config.form_answer_errors(v_fv_note_def, '{"meeting_held":true,"groups_met":1,"members_present":11,"savings_collected":980,"topics":["bookkeeping"],"overall":"needs_attention","follow_up_needed":false,"note":"Sample data for demonstration (demo visit note)."}'::jsonb, true) = '{}'::jsonb;
  update field.reports set form_submission_id = '1716078e-ac36-3b52-991f-3c047dfd29ec'::uuid, status = 'submitted'
   where id = 'e2a1160a-cf2b-3fa6-ae51-cf3dc308dd95'::uuid and status = 'returned' and form_submission_id = 'c772e811-71bf-3012-8a50-ab3311942a6e'::uuid and created_at = now()
     and exists (select 1 from data.form_submissions y where y.id = '1716078e-ac36-3b52-991f-3c047dfd29ec'::uuid);
  insert into field.visits (id, district_id, geo_unit_id, visitor_id, visited_on, purpose, subject_type, subject_id, notes, location_consent, location_precision, latitude, longitude, accuracy_m, task_id, source, client_uuid, source_system, source_record_id)
  select 'eebc5f81-6cf6-3208-9c56-6c70ab44b309'::uuid, v_d, v_v[3], v_p_author, greatest(v_cm, v_today - 2), 'monitoring', 'institution', '711c49e6-18e9-32d7-ab69-0ba487c3626d'::uuid, 'Sample data for demonstration (demo visit).', true, 'none', null, null, null, null, 'field_app', null, 'demo', 'demo:743:field:report:05:visit'
   where not exists (select 1 from field.visits x where x.id = 'eebc5f81-6cf6-3208-9c56-6c70ab44b309'::uuid) and v_p_author is not null;
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select '4f967e9d-cc9e-3f88-af7c-26e32d2e4c56'::uuid, v_fv_note, 'field.visit_note_sample', (select v.version from config.form_versions v where v.id = v_fv_note), v_d, v_v[3], ('{"meeting_held":true,"groups_met":3,"members_present":36,"savings_collected":5100,"topics":["savings_credit","livelihoods"],"overall":"good","follow_up_needed":true,"note":"Sample data for demonstration (demo visit note)."}'::jsonb || jsonb_build_object('follow_up_by', to_char(v_today + 14, 'YYYY-MM-DD'))), 'final', null, null, null, 'demo', 'demo:743:field:report:05:answers:v1'
   where not exists (select 1 from data.form_submissions x where x.id = '4f967e9d-cc9e-3f88-af7c-26e32d2e4c56'::uuid) and v_p_author is not null and v_fv_note is not null and config.form_answer_errors(v_fv_note_def, ('{"meeting_held":true,"groups_met":3,"members_present":36,"savings_collected":5100,"topics":["savings_credit","livelihoods"],"overall":"good","follow_up_needed":true,"note":"Sample data for demonstration (demo visit note)."}'::jsonb || jsonb_build_object('follow_up_by', to_char(v_today + 14, 'YYYY-MM-DD'))), true) = '{}'::jsonb;
  insert into field.reports (id, district_id, geo_unit_id, kind, form_key, form_submission_id, version, reporter_id, subject_type, subject_id, period_start, period_end, status, visit_id, task_id, source, client_uuid, source_system, source_record_id)
  select '7f32f35e-7c00-322d-8cf0-5e420da432e9'::uuid, v_d, v_v[3], 'field_report', 'field.visit_note_sample', '4f967e9d-cc9e-3f88-af7c-26e32d2e4c56'::uuid, 1, v_p_author, 'institution', '711c49e6-18e9-32d7-ab69-0ba487c3626d'::uuid, v_cm, ((v_cm + interval '1 month')::date - 1), 'submitted', (select y.id from field.visits y where y.id = 'eebc5f81-6cf6-3208-9c56-6c70ab44b309'::uuid), null, 'portal', null, 'demo', 'demo:743:field:report:05'
   where not exists (select 1 from field.reports x where x.id = '7f32f35e-7c00-322d-8cf0-5e420da432e9'::uuid) and exists (select 1 from data.form_submissions y where y.id = '4f967e9d-cc9e-3f88-af7c-26e32d2e4c56'::uuid);
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select '9eb2c77a-e5a2-3197-91de-8dfdb9489284'::uuid, v_fv_note, 'field.visit_note_sample', (select v.version from config.form_versions v where v.id = v_fv_note), v_d, v_v[5], '{"meeting_held":true,"groups_met":1}'::jsonb, 'draft', null, null, null, 'demo', 'demo:743:field:report:06:answers:v1'
   where not exists (select 1 from data.form_submissions x where x.id = '9eb2c77a-e5a2-3197-91de-8dfdb9489284'::uuid) and v_p_author is not null and v_fv_note is not null and config.form_answer_errors(v_fv_note_def, '{"meeting_held":true,"groups_met":1}'::jsonb, false) = '{}'::jsonb;
  insert into field.reports (id, district_id, geo_unit_id, kind, form_key, form_submission_id, version, reporter_id, subject_type, subject_id, period_start, period_end, status, visit_id, task_id, source, client_uuid, source_system, source_record_id)
  select 'fc5d33b4-c90f-36e5-9566-e39b9f90e412'::uuid, v_d, v_v[5], 'field_report', 'field.visit_note_sample', '9eb2c77a-e5a2-3197-91de-8dfdb9489284'::uuid, 1, v_p_author, 'institution', '90ab3b26-6133-34d5-82f3-de724449ae72'::uuid, v_cm, ((v_cm + interval '1 month')::date - 1), 'draft', null, null, 'portal', null, 'demo', 'demo:743:field:report:06'
   where not exists (select 1 from field.reports x where x.id = 'fc5d33b4-c90f-36e5-9566-e39b9f90e412'::uuid) and exists (select 1 from data.form_submissions y where y.id = '9eb2c77a-e5a2-3197-91de-8dfdb9489284'::uuid);
  insert into field.visits (id, district_id, geo_unit_id, visitor_id, visited_on, purpose, subject_type, subject_id, notes, location_consent, location_precision, latitude, longitude, accuracy_m, task_id, source, client_uuid, source_system, source_record_id)
  select '67074c73-bc75-3340-b95b-25ea1e804a6f'::uuid, v_d, v_v[1], v_p_author, (v_pm + 14), 'monitoring', 'institution', 'd530e111-944f-3975-9e91-3fb1ea432a5c'::uuid, 'Sample data for demonstration (demo visit).', true, 'none', null, null, null, null, 'field_app', null, 'demo', 'demo:743:field:report:07:visit'
   where not exists (select 1 from field.visits x where x.id = '67074c73-bc75-3340-b95b-25ea1e804a6f'::uuid) and v_p_author is not null;
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select '85347282-fba5-39c7-8806-6209ceef3d45'::uuid, v_fv_note, 'field.visit_note_sample', (select v.version from config.form_versions v where v.id = v_fv_note), v_d, v_v[1], ('{"meeting_held":true,"groups_met":1,"members_present":12,"savings_collected":2250,"topics":["other"],"overall":"serious_issue","follow_up_needed":true,"note":"Sample data for demonstration (demo visit note)."}'::jsonb || jsonb_build_object('follow_up_by', to_char(v_today + 3, 'YYYY-MM-DD'))), 'final', null, null, null, 'demo', 'demo:743:field:report:07:answers:v1'
   where not exists (select 1 from data.form_submissions x where x.id = '85347282-fba5-39c7-8806-6209ceef3d45'::uuid) and v_p_author is not null and v_fv_note is not null and config.form_answer_errors(v_fv_note_def, ('{"meeting_held":true,"groups_met":1,"members_present":12,"savings_collected":2250,"topics":["other"],"overall":"serious_issue","follow_up_needed":true,"note":"Sample data for demonstration (demo visit note)."}'::jsonb || jsonb_build_object('follow_up_by', to_char(v_today + 3, 'YYYY-MM-DD'))), true) = '{}'::jsonb;
  insert into field.reports (id, district_id, geo_unit_id, kind, form_key, form_submission_id, version, reporter_id, subject_type, subject_id, period_start, period_end, status, visit_id, task_id, source, client_uuid, source_system, source_record_id)
  select '4c886689-742e-3ce9-b1db-0c48aaaed9b7'::uuid, v_d, v_v[1], 'field_report', 'field.visit_note_sample', '85347282-fba5-39c7-8806-6209ceef3d45'::uuid, 1, v_p_author, 'institution', 'd530e111-944f-3975-9e91-3fb1ea432a5c'::uuid, v_pm, v_pm_end, 'submitted', (select y.id from field.visits y where y.id = '67074c73-bc75-3340-b95b-25ea1e804a6f'::uuid), (select y.id from work.tasks y where y.id = '4f919f10-87d5-3076-bb9b-28b07231d099'::uuid and y.status = 'open'), 'portal', null, 'demo', 'demo:743:field:report:07'
   where not exists (select 1 from field.reports x where x.id = '4c886689-742e-3ce9-b1db-0c48aaaed9b7'::uuid) and exists (select 1 from data.form_submissions y where y.id = '85347282-fba5-39c7-8806-6209ceef3d45'::uuid);
  update field.reports set status = 'accepted', review_note = null
   where id = '4c886689-742e-3ce9-b1db-0c48aaaed9b7'::uuid and status = 'submitted' and version = 1 and created_at = now();

  -- IFC consolidation: a draft IFC summary (sample form) about the first demo cluster (full scope) or the first mandal, pulling in the accepted reports of last month.
  insert into data.form_submissions (id, form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, finalized_at, previous_id, client_uuid, source_system, source_record_id)
  select '9ea52d0a-43b2-31df-9c7d-6672db568518'::uuid, v_fv_ifc, 'field.ifc_summary_sample', (select v.version from config.form_versions v where v.id = v_fv_ifc), v_d, v_m[1], '{"highlights":"Sample data for demonstration: sample highlights of the month (demo).","lsc_working":true}'::jsonb, 'draft', null, null, null, 'demo', 'demo:743:field:ifc:01:answers:v1'
   where not exists (select 1 from data.form_submissions x where x.id = '9ea52d0a-43b2-31df-9c7d-6672db568518'::uuid) and v_p_author is not null and v_fv_ifc is not null and config.form_answer_errors(v_fv_ifc_def, '{"highlights":"Sample data for demonstration: sample highlights of the month (demo).","lsc_working":true}'::jsonb, false) = '{}'::jsonb and exists (select 1 from ifc.clusters y where y.id = 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid and y.geo_unit_id = v_m[1]);
  insert into field.reports (id, district_id, geo_unit_id, kind, form_key, form_submission_id, version, reporter_id, subject_type, subject_id, period_start, period_end, status, visit_id, task_id, source, client_uuid, source_system, source_record_id)
  select '5742cb5f-6361-3a2d-8c15-36f1fe1ec6dd'::uuid, v_d, v_m[1], 'ifc_consolidated', 'field.ifc_summary_sample', '9ea52d0a-43b2-31df-9c7d-6672db568518'::uuid, 1, v_p_author, 'ifc_cluster', 'd61be33e-d1c8-3989-ab44-238cfe330a80'::uuid, v_pm, v_pm_end, 'draft', null, null, 'portal', null, 'demo', 'demo:743:field:ifc:01'
   where not exists (select 1 from field.reports x where x.id = '5742cb5f-6361-3a2d-8c15-36f1fe1ec6dd'::uuid) and exists (select 1 from data.form_submissions y where y.id = '9ea52d0a-43b2-31df-9c7d-6672db568518'::uuid);
  insert into field.report_links (id, report_id, linked_report_id, district_id, source_system, source_record_id)
  select '65ca22ba-81c6-358b-b7bc-7fcb3d9eb31b'::uuid, '5742cb5f-6361-3a2d-8c15-36f1fe1ec6dd'::uuid, '81affa12-6de9-3853-9abd-a4ae16eb4812'::uuid, v_d, 'demo', 'demo:743:field:ifc:01:link:01'
   where not exists (select 1 from field.report_links x where x.id = '65ca22ba-81c6-358b-b7bc-7fcb3d9eb31b'::uuid) and exists (select 1 from field.reports y where y.id = '5742cb5f-6361-3a2d-8c15-36f1fe1ec6dd'::uuid and y.status in ('draft', 'returned'))
     and exists (select 1 from field.reports y where y.id = '81affa12-6de9-3853-9abd-a4ae16eb4812'::uuid and y.status = 'accepted')
     and not exists (select 1 from field.report_links y where y.report_id = '5742cb5f-6361-3a2d-8c15-36f1fe1ec6dd'::uuid and y.linked_report_id = '81affa12-6de9-3853-9abd-a4ae16eb4812'::uuid and y.deleted_at is null);
  insert into field.report_links (id, report_id, linked_report_id, district_id, source_system, source_record_id)
  select '1ee935d0-7533-351f-9e0c-918f2641784b'::uuid, '5742cb5f-6361-3a2d-8c15-36f1fe1ec6dd'::uuid, '6a4e7a6a-3723-3a2a-8c5a-facce648f478'::uuid, v_d, 'demo', 'demo:743:field:ifc:01:link:02'
   where not exists (select 1 from field.report_links x where x.id = '1ee935d0-7533-351f-9e0c-918f2641784b'::uuid) and exists (select 1 from field.reports y where y.id = '5742cb5f-6361-3a2d-8c15-36f1fe1ec6dd'::uuid and y.status in ('draft', 'returned'))
     and exists (select 1 from field.reports y where y.id = '6a4e7a6a-3723-3a2a-8c5a-facce648f478'::uuid and y.status = 'accepted')
     and not exists (select 1 from field.report_links y where y.report_id = '5742cb5f-6361-3a2d-8c15-36f1fe1ec6dd'::uuid and y.linked_report_id = '6a4e7a6a-3723-3a2a-8c5a-facce648f478'::uuid and y.deleted_at is null);
  insert into field.report_links (id, report_id, linked_report_id, district_id, source_system, source_record_id)
  select '4647456a-37b9-3f43-bfe7-4799e9422bed'::uuid, '5742cb5f-6361-3a2d-8c15-36f1fe1ec6dd'::uuid, '4c886689-742e-3ce9-b1db-0c48aaaed9b7'::uuid, v_d, 'demo', 'demo:743:field:ifc:01:link:03'
   where not exists (select 1 from field.report_links x where x.id = '4647456a-37b9-3f43-bfe7-4799e9422bed'::uuid) and exists (select 1 from field.reports y where y.id = '5742cb5f-6361-3a2d-8c15-36f1fe1ec6dd'::uuid and y.status in ('draft', 'returned'))
     and exists (select 1 from field.reports y where y.id = '4c886689-742e-3ce9-b1db-0c48aaaed9b7'::uuid and y.status = 'accepted')
     and not exists (select 1 from field.report_links y where y.report_id = '5742cb5f-6361-3a2d-8c15-36f1fe1ec6dd'::uuid and y.linked_report_id = '4c886689-742e-3ce9-b1db-0c48aaaed9b7'::uuid and y.deleted_at is null);

  -- Report history: the trigger writes it at the load moment with the reporter as the actor of every step, also the

  -- loader's reviews. Replace what this run wrote by a tagged history in order, whose reviews have no actor (system steps).
  delete from field.report_events e
   where e.report_id in ('81affa12-6de9-3853-9abd-a4ae16eb4812'::uuid, '6a4e7a6a-3723-3a2a-8c5a-facce648f478'::uuid, '0f71ad21-b302-335f-a0ec-4ab22572dd7b'::uuid, 'e2a1160a-cf2b-3fa6-ae51-cf3dc308dd95'::uuid, '7f32f35e-7c00-322d-8cf0-5e420da432e9'::uuid, 'fc5d33b4-c90f-36e5-9566-e39b9f90e412'::uuid, '4c886689-742e-3ce9-b1db-0c48aaaed9b7'::uuid, '5742cb5f-6361-3a2d-8c15-36f1fe1ec6dd'::uuid) and e.created_at = now() and e.source_system is distinct from 'demo';
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select 'e18b4101-323a-33d0-a5d7-d2dea1db03e4'::uuid, '81affa12-6de9-3853-9abd-a4ae16eb4812'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '81affa12-6de9-3853-9abd-a4ae16eb4812'::uuid), 'submitted', 1, null, (select y.reporter_id from field.reports y where y.id = '81affa12-6de9-3853-9abd-a4ae16eb4812'::uuid), (now() - interval '40 minutes'), 'demo', 'demo:743:field:report:01:history:01'
   where not exists (select 1 from field.report_events x where x.id = 'e18b4101-323a-33d0-a5d7-d2dea1db03e4'::uuid) and exists (select 1 from field.reports y where y.id = '81affa12-6de9-3853-9abd-a4ae16eb4812'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '2a9af092-5e3c-3c6a-a1a1-8def2d531292'::uuid, '81affa12-6de9-3853-9abd-a4ae16eb4812'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '81affa12-6de9-3853-9abd-a4ae16eb4812'::uuid), 'accepted', 1, null, null, (now() - interval '20 minutes'), 'demo', 'demo:743:field:report:01:history:02'
   where not exists (select 1 from field.report_events x where x.id = '2a9af092-5e3c-3c6a-a1a1-8def2d531292'::uuid) and exists (select 1 from field.reports y where y.id = '81affa12-6de9-3853-9abd-a4ae16eb4812'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '655d6a6e-30d9-3cda-8844-6ea9761289d5'::uuid, '6a4e7a6a-3723-3a2a-8c5a-facce648f478'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '6a4e7a6a-3723-3a2a-8c5a-facce648f478'::uuid), 'submitted', 1, null, (select y.reporter_id from field.reports y where y.id = '6a4e7a6a-3723-3a2a-8c5a-facce648f478'::uuid), (now() - interval '40 minutes'), 'demo', 'demo:743:field:report:02:history:01'
   where not exists (select 1 from field.report_events x where x.id = '655d6a6e-30d9-3cda-8844-6ea9761289d5'::uuid) and exists (select 1 from field.reports y where y.id = '6a4e7a6a-3723-3a2a-8c5a-facce648f478'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select 'b17110c7-8871-3468-b493-f3603d67c4e6'::uuid, '6a4e7a6a-3723-3a2a-8c5a-facce648f478'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '6a4e7a6a-3723-3a2a-8c5a-facce648f478'::uuid), 'accepted', 1, null, null, (now() - interval '20 minutes'), 'demo', 'demo:743:field:report:02:history:02'
   where not exists (select 1 from field.report_events x where x.id = 'b17110c7-8871-3468-b493-f3603d67c4e6'::uuid) and exists (select 1 from field.reports y where y.id = '6a4e7a6a-3723-3a2a-8c5a-facce648f478'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select 'b6c2882f-6c74-32d5-8ad8-636f78b42484'::uuid, '0f71ad21-b302-335f-a0ec-4ab22572dd7b'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '0f71ad21-b302-335f-a0ec-4ab22572dd7b'::uuid), 'submitted', 1, null, (select y.reporter_id from field.reports y where y.id = '0f71ad21-b302-335f-a0ec-4ab22572dd7b'::uuid), (now() - interval '40 minutes'), 'demo', 'demo:743:field:report:03:history:01'
   where not exists (select 1 from field.report_events x where x.id = 'b6c2882f-6c74-32d5-8ad8-636f78b42484'::uuid) and exists (select 1 from field.reports y where y.id = '0f71ad21-b302-335f-a0ec-4ab22572dd7b'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select 'a8414554-c75b-3779-a840-0a2b6fb69849'::uuid, '0f71ad21-b302-335f-a0ec-4ab22572dd7b'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '0f71ad21-b302-335f-a0ec-4ab22572dd7b'::uuid), 'returned', 1, 'Sample return reason (demo): please add the savings collected.', null, (now() - interval '20 minutes'), 'demo', 'demo:743:field:report:03:history:02'
   where not exists (select 1 from field.report_events x where x.id = 'a8414554-c75b-3779-a840-0a2b6fb69849'::uuid) and exists (select 1 from field.reports y where y.id = '0f71ad21-b302-335f-a0ec-4ab22572dd7b'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select 'b9d3986e-6aa7-3cba-a1d0-dae4b118782b'::uuid, 'e2a1160a-cf2b-3fa6-ae51-cf3dc308dd95'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = 'e2a1160a-cf2b-3fa6-ae51-cf3dc308dd95'::uuid), 'submitted', 1, null, (select y.reporter_id from field.reports y where y.id = 'e2a1160a-cf2b-3fa6-ae51-cf3dc308dd95'::uuid), (now() - interval '60 minutes'), 'demo', 'demo:743:field:report:04:history:01'
   where not exists (select 1 from field.report_events x where x.id = 'b9d3986e-6aa7-3cba-a1d0-dae4b118782b'::uuid) and exists (select 1 from field.reports y where y.id = 'e2a1160a-cf2b-3fa6-ae51-cf3dc308dd95'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '652cb317-367c-3a8d-9c14-5df7009d6d00'::uuid, 'e2a1160a-cf2b-3fa6-ae51-cf3dc308dd95'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = 'e2a1160a-cf2b-3fa6-ae51-cf3dc308dd95'::uuid), 'returned', 1, 'Sample return reason (demo): please add the savings collected.', null, (now() - interval '40 minutes'), 'demo', 'demo:743:field:report:04:history:02'
   where not exists (select 1 from field.report_events x where x.id = '652cb317-367c-3a8d-9c14-5df7009d6d00'::uuid) and exists (select 1 from field.reports y where y.id = 'e2a1160a-cf2b-3fa6-ae51-cf3dc308dd95'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '543a4d1d-7abb-32fd-a5e6-f8044f3119de'::uuid, 'e2a1160a-cf2b-3fa6-ae51-cf3dc308dd95'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = 'e2a1160a-cf2b-3fa6-ae51-cf3dc308dd95'::uuid), 'resubmitted', 2, null, (select y.reporter_id from field.reports y where y.id = 'e2a1160a-cf2b-3fa6-ae51-cf3dc308dd95'::uuid), (now() - interval '20 minutes'), 'demo', 'demo:743:field:report:04:history:03'
   where not exists (select 1 from field.report_events x where x.id = '543a4d1d-7abb-32fd-a5e6-f8044f3119de'::uuid) and exists (select 1 from field.reports y where y.id = 'e2a1160a-cf2b-3fa6-ae51-cf3dc308dd95'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select 'fd59b74d-8776-3f60-9767-5075daf62552'::uuid, '7f32f35e-7c00-322d-8cf0-5e420da432e9'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '7f32f35e-7c00-322d-8cf0-5e420da432e9'::uuid), 'submitted', 1, null, (select y.reporter_id from field.reports y where y.id = '7f32f35e-7c00-322d-8cf0-5e420da432e9'::uuid), (now() - interval '20 minutes'), 'demo', 'demo:743:field:report:05:history:01'
   where not exists (select 1 from field.report_events x where x.id = 'fd59b74d-8776-3f60-9767-5075daf62552'::uuid) and exists (select 1 from field.reports y where y.id = '7f32f35e-7c00-322d-8cf0-5e420da432e9'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '8cc22a87-277b-3ed1-8c17-1ab99180db59'::uuid, 'fc5d33b4-c90f-36e5-9566-e39b9f90e412'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = 'fc5d33b4-c90f-36e5-9566-e39b9f90e412'::uuid), 'created', 1, null, (select y.reporter_id from field.reports y where y.id = 'fc5d33b4-c90f-36e5-9566-e39b9f90e412'::uuid), (now() - interval '20 minutes'), 'demo', 'demo:743:field:report:06:history:01'
   where not exists (select 1 from field.report_events x where x.id = '8cc22a87-277b-3ed1-8c17-1ab99180db59'::uuid) and exists (select 1 from field.reports y where y.id = 'fc5d33b4-c90f-36e5-9566-e39b9f90e412'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '34f51e2e-61cb-3b7f-8fc5-ceaeead3787c'::uuid, '4c886689-742e-3ce9-b1db-0c48aaaed9b7'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '4c886689-742e-3ce9-b1db-0c48aaaed9b7'::uuid), 'submitted', 1, null, (select y.reporter_id from field.reports y where y.id = '4c886689-742e-3ce9-b1db-0c48aaaed9b7'::uuid), (now() - interval '40 minutes'), 'demo', 'demo:743:field:report:07:history:01'
   where not exists (select 1 from field.report_events x where x.id = '34f51e2e-61cb-3b7f-8fc5-ceaeead3787c'::uuid) and exists (select 1 from field.reports y where y.id = '4c886689-742e-3ce9-b1db-0c48aaaed9b7'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select '5a195326-fd51-30d5-a4ec-4766e596d43d'::uuid, '4c886689-742e-3ce9-b1db-0c48aaaed9b7'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '4c886689-742e-3ce9-b1db-0c48aaaed9b7'::uuid), 'accepted', 1, null, null, (now() - interval '20 minutes'), 'demo', 'demo:743:field:report:07:history:02'
   where not exists (select 1 from field.report_events x where x.id = '5a195326-fd51-30d5-a4ec-4766e596d43d'::uuid) and exists (select 1 from field.reports y where y.id = '4c886689-742e-3ce9-b1db-0c48aaaed9b7'::uuid and y.created_at = now());
  insert into field.report_events (id, report_id, district_id, geo_unit_id, kind, version, note, actor_id, occurred_at, source_system, source_record_id)
  select 'efbe6af8-ce69-32d6-907a-e5719ed3f984'::uuid, '5742cb5f-6361-3a2d-8c15-36f1fe1ec6dd'::uuid, v_d, (select y.geo_unit_id from field.reports y where y.id = '5742cb5f-6361-3a2d-8c15-36f1fe1ec6dd'::uuid), 'created', 1, null, (select y.reporter_id from field.reports y where y.id = '5742cb5f-6361-3a2d-8c15-36f1fe1ec6dd'::uuid), (now() - interval '20 minutes'), 'demo', 'demo:743:field:ifc:01:history:01'
   where not exists (select 1 from field.report_events x where x.id = 'efbe6af8-ce69-32d6-907a-e5719ed3f984'::uuid) and exists (select 1 from field.reports y where y.id = '5742cb5f-6361-3a2d-8c15-36f1fe1ec6dd'::uuid and y.created_at = now());

  -- Visits without a report: two by the field staff member (one linked to their open form task), a joint inspection by the field supervisor.
  insert into field.visits (id, district_id, geo_unit_id, visitor_id, visited_on, purpose, subject_type, subject_id, notes, location_consent, location_precision, latitude, longitude, accuracy_m, task_id, source, client_uuid, source_system, source_record_id)
  select 'e614173b-29a1-34cd-a3a2-ea9ff8ad7afc'::uuid, v_d, v_v[1], v_p_crp, greatest(v_cm, v_today - 1), 'handholding', 'institution', '4366eb7c-e45a-3533-aeac-03ee03fa3d9d'::uuid, 'Sample data for demonstration (demo visit).', true, 'none', null, null, null, '005ae96c-5699-3ab7-b4e8-2f3afe8d13e1'::uuid, 'field_app', null, 'demo', 'demo:743:field:visit:crp:01'
   where not exists (select 1 from field.visits x where x.id = 'e614173b-29a1-34cd-a3a2-ea9ff8ad7afc'::uuid) and v_p_crp is not null and exists (select 1 from work.tasks y where y.id = '005ae96c-5699-3ab7-b4e8-2f3afe8d13e1'::uuid);
  insert into field.visits (id, district_id, geo_unit_id, visitor_id, visited_on, purpose, subject_type, subject_id, notes, location_consent, location_precision, latitude, longitude, accuracy_m, task_id, source, client_uuid, source_system, source_record_id)
  select 'a43ba0a2-114e-3397-b574-354fbfb25d79'::uuid, v_d, v_v[3], v_p_crp, (v_pm + 20), 'verification', 'institution', '8c6e1124-f2b5-3383-a897-36fa51e83d3c'::uuid, 'Sample data for demonstration (demo visit).', false, 'none', null, null, null, null, 'portal', null, 'demo', 'demo:743:field:visit:crp:02'
   where not exists (select 1 from field.visits x where x.id = 'a43ba0a2-114e-3397-b574-354fbfb25d79'::uuid) and v_p_crp is not null;
  insert into field.visits (id, district_id, geo_unit_id, visitor_id, visited_on, purpose, subject_type, subject_id, notes, location_consent, location_precision, latitude, longitude, accuracy_m, task_id, source, client_uuid, source_system, source_record_id)
  select '6134ec77-0d23-3daf-bef1-79bc103cfb1b'::uuid, v_d, v_v[5], v_p_field, greatest(v_cm, v_today - 6), 'joint_inspection', 'institution', 'c99b201a-8544-3409-92db-8ac2c71de0d1'::uuid, 'Sample data for demonstration (demo visit).', false, 'none', null, null, null, null, 'portal', null, 'demo', 'demo:743:field:visit:apm:01'
   where not exists (select 1 from field.visits x where x.id = '6134ec77-0d23-3daf-bef1-79bc103cfb1b'::uuid) and v_p_field is not null;

  -- The task history (work.task_events) is written by the trigger: tag it as part of its demo task.
  update work.task_events e set source_system = 'demo', source_record_id = 'demo:743:task_event:' || e.id::text
   where e.task_id in ('6f96b171-ebd5-3b07-8032-c242789abb15'::uuid, '93be54a5-61a9-3b78-880e-fccc0e8e1466'::uuid, 'c06db54b-47c2-3e6e-9305-8568d63f9bd7'::uuid, '0d9d200c-2cb1-3439-96c6-2b260cbf299f'::uuid, '13060264-e1fe-332e-b080-b70b3a258895'::uuid, '1f2f880f-70bd-3e38-9b10-da6e4e4ebe2f'::uuid, 'ca974331-a760-3334-88c3-660241669597'::uuid, '1d813873-1162-3639-9cb4-6103ed1c506e'::uuid, '71638ddf-9f1e-32f8-ba14-c79c12204dea'::uuid, '5e42be0b-4707-3ff0-81f6-c7c56a046880'::uuid, '5ea18d4d-fb64-38b8-bf0d-80d6ceb0dea1'::uuid, '360912b7-b7d2-3d05-a28f-01c11065eaf2'::uuid, '005ae96c-5699-3ab7-b4e8-2f3afe8d13e1'::uuid, '4f919f10-87d5-3076-bb9b-28b07231d099'::uuid, 'ed9511e0-dfca-3368-9504-f73aa8e46e6e'::uuid, '44d69392-ba69-322a-8216-f61c699219c6'::uuid, 'db588c4a-873d-3660-b18e-7202201ba980'::uuid) and e.source_system is distinct from 'demo';

  -- Device sync log (field.sync_log): three phones of field users; one has not synced for longer than field.sync.stale_hours (#415).
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '82a5e612-3ee2-3bb5-936b-77b9fcbb9bf2'::uuid, v_d, v_p_crp_unit, v_p_crp, 'aed22789-dda2-3ad0-886e-64edc96481dc'::uuid, 'demo-1.0', 'field_visit', '5f9cc556-0b2c-3903-8f03-5c614eccfb98'::uuid, 'applied', null, 'a43ba0a2-114e-3397-b574-354fbfb25d79'::uuid, ((now() - make_interval(hours => 70)) - interval '40 minutes'), 1, '{}'::jsonb, (now() - make_interval(hours => 70)), 'demo', 'demo:743:sync:crp:01'
   where not exists (select 1 from field.sync_log x where x.id = '82a5e612-3ee2-3bb5-936b-77b9fcbb9bf2'::uuid) and v_p_crp is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '50dc378b-8ee9-3ca0-9bfa-28087c569ebd'::uuid, v_d, v_p_crp_unit, v_p_crp, 'aed22789-dda2-3ad0-886e-64edc96481dc'::uuid, 'demo-1.0', 'sync_run', null, 'applied', null, null, null, null, '{"pushed":1,"failed":0,"pending":0,"attention":0}'::jsonb, (now() - make_interval(hours => 70)), 'demo', 'demo:743:sync:crp:02'
   where not exists (select 1 from field.sync_log x where x.id = '50dc378b-8ee9-3ca0-9bfa-28087c569ebd'::uuid) and v_p_crp is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select 'f6a75567-58a6-3131-ba34-aa3bf6c16b3a'::uuid, v_d, v_p_crp_unit, v_p_crp, 'aed22789-dda2-3ad0-886e-64edc96481dc'::uuid, 'demo-1.0', 'task_done', '88ce12bb-a0d2-3ba5-9eb4-6c5f6f6c5abc'::uuid, 'duplicate', 'Sample: already recorded on the server (demo).', null, ((now() - make_interval(hours => 26)) - interval '40 minutes'), 1, '{}'::jsonb, (now() - make_interval(hours => 26)), 'demo', 'demo:743:sync:crp:03'
   where not exists (select 1 from field.sync_log x where x.id = 'f6a75567-58a6-3131-ba34-aa3bf6c16b3a'::uuid) and v_p_crp is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '1c651209-21e2-3822-aae5-4846c7f9b903'::uuid, v_d, v_p_crp_unit, v_p_crp, 'aed22789-dda2-3ad0-886e-64edc96481dc'::uuid, 'demo-1.0', 'sync_run', null, 'applied', null, null, null, null, '{"pushed":1,"failed":0,"pending":0,"attention":0}'::jsonb, (now() - make_interval(hours => 26)), 'demo', 'demo:743:sync:crp:04'
   where not exists (select 1 from field.sync_log x where x.id = '1c651209-21e2-3822-aae5-4846c7f9b903'::uuid) and v_p_crp is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '5cbe8b2c-d3d4-3503-bf31-8a022081856c'::uuid, v_d, v_p_crp_unit, v_p_crp, 'aed22789-dda2-3ad0-886e-64edc96481dc'::uuid, 'demo-1.0', 'field_visit', '29f8ea22-7f11-358b-8dec-6400913fb61d'::uuid, 'conflict', 'Sample conflict: the record changed on the server meanwhile (demo).', null, ((now() - make_interval(hours => 2)) - interval '40 minutes'), 1, '{}'::jsonb, (now() - make_interval(hours => 2)), 'demo', 'demo:743:sync:crp:05'
   where not exists (select 1 from field.sync_log x where x.id = '5cbe8b2c-d3d4-3503-bf31-8a022081856c'::uuid) and v_p_crp is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '003fda70-493f-37e6-9bfd-f077a2c7b674'::uuid, v_d, v_p_crp_unit, v_p_crp, 'aed22789-dda2-3ad0-886e-64edc96481dc'::uuid, 'demo-1.0', 'sync_run', null, 'applied', null, null, null, null, '{"pushed":1,"failed":0,"pending":1,"attention":1}'::jsonb, (now() - make_interval(hours => 2)), 'demo', 'demo:743:sync:crp:06'
   where not exists (select 1 from field.sync_log x where x.id = '003fda70-493f-37e6-9bfd-f077a2c7b674'::uuid) and v_p_crp is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '163720ea-8213-3af1-a8b3-491186baec1a'::uuid, v_d, v_p_author_unit, v_p_author, '2229f526-d4c4-3786-938b-4c038bd5884a'::uuid, 'demo-1.0', 'field_report', '2abd855a-f572-3c6c-ba7a-21007e32ebaf'::uuid, 'applied', null, '7f32f35e-7c00-322d-8cf0-5e420da432e9'::uuid, ((now() - make_interval(hours => v_stale + 5)) - interval '40 minutes'), 1, '{}'::jsonb, (now() - make_interval(hours => v_stale + 5)), 'demo', 'demo:743:sync:author:07'
   where not exists (select 1 from field.sync_log x where x.id = '163720ea-8213-3af1-a8b3-491186baec1a'::uuid) and v_p_author is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '66de35d0-9f1e-3999-96b7-0ffa68e5ad9a'::uuid, v_d, v_p_author_unit, v_p_author, '2229f526-d4c4-3786-938b-4c038bd5884a'::uuid, 'demo-1.0', 'proj_event', '154c663e-f4fe-38f2-b665-1c45ea45a9b0'::uuid, 'rejected', 'Sample refusal: no permission for this project (demo).', null, ((now() - make_interval(hours => v_stale + 5)) - interval '40 minutes'), 1, '{}'::jsonb, (now() - make_interval(hours => v_stale + 5)), 'demo', 'demo:743:sync:author:08'
   where not exists (select 1 from field.sync_log x where x.id = '66de35d0-9f1e-3999-96b7-0ffa68e5ad9a'::uuid) and v_p_author is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select 'aa9f17bd-5151-381c-a5a8-134a6df34177'::uuid, v_d, v_p_author_unit, v_p_author, '2229f526-d4c4-3786-938b-4c038bd5884a'::uuid, 'demo-1.0', 'sync_run', null, 'applied', null, null, null, null, '{"pushed":2,"failed":1,"pending":2,"attention":1}'::jsonb, (now() - make_interval(hours => v_stale + 5)), 'demo', 'demo:743:sync:author:09'
   where not exists (select 1 from field.sync_log x where x.id = 'aa9f17bd-5151-381c-a5a8-134a6df34177'::uuid) and v_p_author is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '615187b2-313d-3335-b679-d564bf4135ec'::uuid, v_d, v_p_field_unit, v_p_field, 'f11d36c8-bc4e-334e-81ac-32f4214610e7'::uuid, 'demo-1.0', 'proj_event', '40cc0b02-425e-34e5-94d5-2ec4274b4799'::uuid, 'applied', null, null, ((now() - make_interval(hours => 5)) - interval '40 minutes'), 1, '{}'::jsonb, (now() - make_interval(hours => 5)), 'demo', 'demo:743:sync:field:10'
   where not exists (select 1 from field.sync_log x where x.id = '615187b2-313d-3335-b679-d564bf4135ec'::uuid) and v_p_field is not null;
  insert into field.sync_log (id, district_id, geo_unit_id, user_id, device_id, app_version, kind, client_uuid, status, server_message, result_ref, queued_at_device, attempts, details, received_at, source_system, source_record_id)
  select '185cc8db-f1e8-34c6-9785-857913a6b0d9'::uuid, v_d, v_p_field_unit, v_p_field, 'f11d36c8-bc4e-334e-81ac-32f4214610e7'::uuid, 'demo-1.0', 'sync_run', null, 'applied', null, null, null, null, '{"pushed":1,"failed":0,"pending":0,"attention":0}'::jsonb, (now() - make_interval(hours => 5)), 'demo', 'demo:743:sync:field:11'
   where not exists (select 1 from field.sync_log x where x.id = '185cc8db-f1e8-34c6-9785-857913a6b0d9'::uuid) and v_p_field is not null;

  -- Data Exchange: a committed demo batch on the women-entrepreneurs template (Wave 3), rows pointing at demo enterprise units

  -- with target_row_version -1, so its rollback is refused like the first one (#416). Allowed in every scope: the units are demo rows.
  insert into exchange.import_batches (id, district_id, template_code, external_system, file_name, file_kind, file_sha256, file_bytes, sheet_name, headers, mapping, status, row_count, counts, source_system, source_record_id)
  select '4b83d3a6-27b8-3eaf-ada6-dafd3cbf8d53'::uuid, v_d, 'proj.women_entrepreneur', 'district_register', 'demo-sample-women-entrepreneurs-743.csv', 'csv', '4b18c8d7b1646709f783720411b9a57af795a65e8b606e743570780e3f563e9c', 2048, null, '["Enterprise code","Mandal","Sector","Activity","Credit (₹)"]'::jsonb, '{"unit_code":"Enterprise code","mandal":"Mandal","sector":"Sector","activity_en":"Activity","credit_amount":"Credit (₹)"}'::jsonb, 'uploaded', 5, '{}'::jsonb, 'demo', 'demo:743:exchange:batch:02'
   where not exists (select 1 from exchange.import_batches x where x.id = '4b83d3a6-27b8-3eaf-ada6-dafd3cbf8d53'::uuid) and exists (select 1 from exchange.templates t where t.code = 'proj.women_entrepreneur' and t.record_status = 'active')
     and exists (select 1 from exchange.external_systems s where s.code = 'district_register' and s.record_status = 'active')
     and exists (select 1 from proj.units y where y.id = 'cb8dafd8-615f-334e-9d5e-35c68d752ae5'::uuid);
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, match_target_id, match_row_version, match_label, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select 'cdfec6bc-13af-353d-be71-1808e3a51c64'::uuid, '4b83d3a6-27b8-3eaf-ada6-dafd3cbf8d53'::uuid, v_d, (select y.geo_unit_id from proj.units y where y.id = 'cb8dafd8-615f-334e-9d5e-35c68d752ae5'::uuid), 1, jsonb_build_object('Enterprise code', (select y.code from proj.units y where y.id = 'cb8dafd8-615f-334e-9d5e-35c68d752ae5'::uuid), 'Mandal', 'Sample mandal (demo)', 'Sector', (select y.sector_code from proj.units y where y.id = 'cb8dafd8-615f-334e-9d5e-35c68d752ae5'::uuid), 'Activity', (select y.activity_en from proj.units y where y.id = 'cb8dafd8-615f-334e-9d5e-35c68d752ae5'::uuid), 'Credit (₹)', 'sample'), jsonb_build_object('unit_code', (select y.code from proj.units y where y.id = 'cb8dafd8-615f-334e-9d5e-35c68d752ae5'::uuid), 'sector', (select y.sector_code from proj.units y where y.id = 'cb8dafd8-615f-334e-9d5e-35c68d752ae5'::uuid), 'activity_en', (select y.activity_en from proj.units y where y.id = 'cb8dafd8-615f-334e-9d5e-35c68d752ae5'::uuid)), '[]'::jsonb, 'official_code', 'cb8dafd8-615f-334e-9d5e-35c68d752ae5'::uuid, null, (select y.code from proj.units y where y.id = 'cb8dafd8-615f-334e-9d5e-35c68d752ae5'::uuid), 'update', 'updated', 'cb8dafd8-615f-334e-9d5e-35c68d752ae5'::uuid, -1, 'demo', 'demo:743:exchange:batch:02:row:001'
   where not exists (select 1 from exchange.import_rows x where x.id = 'cdfec6bc-13af-353d-be71-1808e3a51c64'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '4b83d3a6-27b8-3eaf-ada6-dafd3cbf8d53'::uuid and y.status = 'uploaded') and exists (select 1 from proj.units y where y.id = 'cb8dafd8-615f-334e-9d5e-35c68d752ae5'::uuid);
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, match_target_id, match_row_version, match_label, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select 'e17b2a72-04d0-30f7-a8c2-53127c0601aa'::uuid, '4b83d3a6-27b8-3eaf-ada6-dafd3cbf8d53'::uuid, v_d, (select y.geo_unit_id from proj.units y where y.id = '520c9c13-35ba-3571-aab2-31c8c8f51e45'::uuid), 2, jsonb_build_object('Enterprise code', (select y.code from proj.units y where y.id = '520c9c13-35ba-3571-aab2-31c8c8f51e45'::uuid), 'Mandal', 'Sample mandal (demo)', 'Sector', (select y.sector_code from proj.units y where y.id = '520c9c13-35ba-3571-aab2-31c8c8f51e45'::uuid), 'Activity', (select y.activity_en from proj.units y where y.id = '520c9c13-35ba-3571-aab2-31c8c8f51e45'::uuid), 'Credit (₹)', 'sample'), jsonb_build_object('unit_code', (select y.code from proj.units y where y.id = '520c9c13-35ba-3571-aab2-31c8c8f51e45'::uuid), 'sector', (select y.sector_code from proj.units y where y.id = '520c9c13-35ba-3571-aab2-31c8c8f51e45'::uuid), 'activity_en', (select y.activity_en from proj.units y where y.id = '520c9c13-35ba-3571-aab2-31c8c8f51e45'::uuid)), '[]'::jsonb, 'official_code', '520c9c13-35ba-3571-aab2-31c8c8f51e45'::uuid, null, (select y.code from proj.units y where y.id = '520c9c13-35ba-3571-aab2-31c8c8f51e45'::uuid), 'update', 'updated', '520c9c13-35ba-3571-aab2-31c8c8f51e45'::uuid, -1, 'demo', 'demo:743:exchange:batch:02:row:002'
   where not exists (select 1 from exchange.import_rows x where x.id = 'e17b2a72-04d0-30f7-a8c2-53127c0601aa'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '4b83d3a6-27b8-3eaf-ada6-dafd3cbf8d53'::uuid and y.status = 'uploaded') and exists (select 1 from proj.units y where y.id = '520c9c13-35ba-3571-aab2-31c8c8f51e45'::uuid);
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, match_target_id, match_row_version, match_label, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '023e5ff9-5393-3e60-a89d-0e29114d52ec'::uuid, '4b83d3a6-27b8-3eaf-ada6-dafd3cbf8d53'::uuid, v_d, (select y.geo_unit_id from proj.units y where y.id = '21e25572-600f-3997-b0af-d0ecceb6d8c4'::uuid), 3, jsonb_build_object('Enterprise code', (select y.code from proj.units y where y.id = '21e25572-600f-3997-b0af-d0ecceb6d8c4'::uuid), 'Mandal', 'Sample mandal (demo)', 'Sector', (select y.sector_code from proj.units y where y.id = '21e25572-600f-3997-b0af-d0ecceb6d8c4'::uuid), 'Activity', (select y.activity_en from proj.units y where y.id = '21e25572-600f-3997-b0af-d0ecceb6d8c4'::uuid), 'Credit (₹)', 'sample'), jsonb_build_object('unit_code', (select y.code from proj.units y where y.id = '21e25572-600f-3997-b0af-d0ecceb6d8c4'::uuid), 'sector', (select y.sector_code from proj.units y where y.id = '21e25572-600f-3997-b0af-d0ecceb6d8c4'::uuid), 'activity_en', (select y.activity_en from proj.units y where y.id = '21e25572-600f-3997-b0af-d0ecceb6d8c4'::uuid)), '[]'::jsonb, 'official_code', '21e25572-600f-3997-b0af-d0ecceb6d8c4'::uuid, null, (select y.code from proj.units y where y.id = '21e25572-600f-3997-b0af-d0ecceb6d8c4'::uuid), 'update', 'updated', '21e25572-600f-3997-b0af-d0ecceb6d8c4'::uuid, -1, 'demo', 'demo:743:exchange:batch:02:row:003'
   where not exists (select 1 from exchange.import_rows x where x.id = '023e5ff9-5393-3e60-a89d-0e29114d52ec'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '4b83d3a6-27b8-3eaf-ada6-dafd3cbf8d53'::uuid and y.status = 'uploaded') and exists (select 1 from proj.units y where y.id = '21e25572-600f-3997-b0af-d0ecceb6d8c4'::uuid);
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, match_target_id, match_row_version, match_label, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '34a517b6-53d6-34ea-ae95-870f48901598'::uuid, '4b83d3a6-27b8-3eaf-ada6-dafd3cbf8d53'::uuid, v_d, (select y.geo_unit_id from proj.units y where y.id = '61c4e502-dd59-310a-ae88-e9626d067cad'::uuid), 4, jsonb_build_object('Enterprise code', (select y.code from proj.units y where y.id = '61c4e502-dd59-310a-ae88-e9626d067cad'::uuid), 'Mandal', 'Sample mandal (demo)', 'Sector', (select y.sector_code from proj.units y where y.id = '61c4e502-dd59-310a-ae88-e9626d067cad'::uuid), 'Activity', (select y.activity_en from proj.units y where y.id = '61c4e502-dd59-310a-ae88-e9626d067cad'::uuid), 'Credit (₹)', 'sample'), jsonb_build_object('unit_code', (select y.code from proj.units y where y.id = '61c4e502-dd59-310a-ae88-e9626d067cad'::uuid), 'sector', (select y.sector_code from proj.units y where y.id = '61c4e502-dd59-310a-ae88-e9626d067cad'::uuid), 'activity_en', (select y.activity_en from proj.units y where y.id = '61c4e502-dd59-310a-ae88-e9626d067cad'::uuid)), '[]'::jsonb, 'official_code', '61c4e502-dd59-310a-ae88-e9626d067cad'::uuid, null, (select y.code from proj.units y where y.id = '61c4e502-dd59-310a-ae88-e9626d067cad'::uuid), 'update', 'updated', '61c4e502-dd59-310a-ae88-e9626d067cad'::uuid, -1, 'demo', 'demo:743:exchange:batch:02:row:004'
   where not exists (select 1 from exchange.import_rows x where x.id = '34a517b6-53d6-34ea-ae95-870f48901598'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '4b83d3a6-27b8-3eaf-ada6-dafd3cbf8d53'::uuid and y.status = 'uploaded') and exists (select 1 from proj.units y where y.id = '61c4e502-dd59-310a-ae88-e9626d067cad'::uuid);
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, match_target_id, match_row_version, match_label, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '6babc23d-0c5b-3a5a-b4ba-b2ec86c86295'::uuid, '4b83d3a6-27b8-3eaf-ada6-dafd3cbf8d53'::uuid, v_d, (select y.geo_unit_id from proj.units y where y.id = '49bbc2ae-2b37-3574-8a24-dd42dd11b0a9'::uuid), 5, jsonb_build_object('Enterprise code', (select y.code from proj.units y where y.id = '49bbc2ae-2b37-3574-8a24-dd42dd11b0a9'::uuid), 'Mandal', 'Sample mandal (demo)', 'Sector', (select y.sector_code from proj.units y where y.id = '49bbc2ae-2b37-3574-8a24-dd42dd11b0a9'::uuid), 'Activity', (select y.activity_en from proj.units y where y.id = '49bbc2ae-2b37-3574-8a24-dd42dd11b0a9'::uuid), 'Credit (₹)', 'sample'), jsonb_build_object('unit_code', (select y.code from proj.units y where y.id = '49bbc2ae-2b37-3574-8a24-dd42dd11b0a9'::uuid), 'sector', (select y.sector_code from proj.units y where y.id = '49bbc2ae-2b37-3574-8a24-dd42dd11b0a9'::uuid), 'activity_en', (select y.activity_en from proj.units y where y.id = '49bbc2ae-2b37-3574-8a24-dd42dd11b0a9'::uuid)), '[]'::jsonb, 'official_code', '49bbc2ae-2b37-3574-8a24-dd42dd11b0a9'::uuid, null, (select y.code from proj.units y where y.id = '49bbc2ae-2b37-3574-8a24-dd42dd11b0a9'::uuid), 'update', 'updated', '49bbc2ae-2b37-3574-8a24-dd42dd11b0a9'::uuid, -1, 'demo', 'demo:743:exchange:batch:02:row:005'
   where not exists (select 1 from exchange.import_rows x where x.id = '6babc23d-0c5b-3a5a-b4ba-b2ec86c86295'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '4b83d3a6-27b8-3eaf-ada6-dafd3cbf8d53'::uuid and y.status = 'uploaded') and exists (select 1 from proj.units y where y.id = '49bbc2ae-2b37-3574-8a24-dd42dd11b0a9'::uuid);
  update exchange.import_batches set status = 'validated', counts = '{"update": 5}'::jsonb where id = '4b83d3a6-27b8-3eaf-ada6-dafd3cbf8d53'::uuid and status = 'uploaded';
  update exchange.import_batches set status = 'committed', counts = '{"update": 5, "inserted": 0, "updated": 5, "skipped": 0}'::jsonb where id = '4b83d3a6-27b8-3eaf-ada6-dafd3cbf8d53'::uuid and status = 'validated';

  -- SHG products (content.products), full scope only: "Demo product — <category> (sample)" drafts across the configured categories

  -- (public_site.product_categories, read at run time). Two are published only with serp.demo_with_public = on (#417).
  insert into content.products (id, district_id, geo_unit_id, slug, category, name_en, name_te, te_working_translation, description_en, description_te, unit_en, unit_te, price_inr, min_order_en, min_order_te, availability_en, availability_te, producer_type, producer_institution_id, producer_consent_recorded_at, note_en, note_te, image_media_id, sort_order, status, source_system, source_record_id)
  select '18b7fa52-3ab9-306b-8de5-742ac57f7fd8'::uuid, v_d, null, 'demo-sample-product-01', v_cats[1], 'Demo product — ' || lower(coalesce((select e ->> 'name_en' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[1] limit 1), v_cats[1])) || ' (sample)', case when (select e ->> 'name_te' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[1] limit 1) is not null then 'డెమో ఉత్పత్తి — ' || (select e ->> 'name_te' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[1] limit 1) || ' (నమూనా)' end, false, 'Sample data for demonstration: a sample listing, not a real product.', 'ప్రదర్శన కోసం నమూనా జాబితా; నిజమైన ఉత్పత్తి కాదు.', '500 g jar (sample)', null, 180, 'Sample minimum order (demo)', null, 'Sample availability (demo)', null, 'shg', 'd1f963ec-99e6-30d1-9ae7-8b91238279db'::uuid, null, 'Sample data for demonstration (demo pack).', null, null, 9001, 'draft', 'demo', 'demo:743:product:01'
   where not exists (select 1 from content.products x where x.id = '18b7fa52-3ab9-306b-8de5-742ac57f7fd8'::uuid) and v_cats[1] is not null and not exists (select 1 from content.products y where y.district_id = v_d and y.slug = 'demo-sample-product-01' and y.deleted_at is null);
  insert into content.products (id, district_id, geo_unit_id, slug, category, name_en, name_te, te_working_translation, description_en, description_te, unit_en, unit_te, price_inr, min_order_en, min_order_te, availability_en, availability_te, producer_type, producer_institution_id, producer_consent_recorded_at, note_en, note_te, image_media_id, sort_order, status, source_system, source_record_id)
  select '33580356-0f80-3459-9ccc-13b062e4fd75'::uuid, v_d, null, 'demo-sample-product-02', v_cats[2], 'Demo product — ' || lower(coalesce((select e ->> 'name_en' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[2] limit 1), v_cats[2])) || ' (sample)', case when (select e ->> 'name_te' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[2] limit 1) is not null then 'డెమో ఉత్పత్తి — ' || (select e ->> 'name_te' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[2] limit 1) || ' (నమూనా)' end, false, 'Sample data for demonstration: a sample listing, not a real product.', 'ప్రదర్శన కోసం నమూనా జాబితా; నిజమైన ఉత్పత్తి కాదు.', '1 kg pack (sample)', null, 120, 'Sample minimum order (demo)', null, 'Sample availability (demo)', null, 'shg', null, null, 'Sample data for demonstration (demo pack).', null, null, 9002, 'draft', 'demo', 'demo:743:product:02'
   where not exists (select 1 from content.products x where x.id = '33580356-0f80-3459-9ccc-13b062e4fd75'::uuid) and v_cats[2] is not null and not exists (select 1 from content.products y where y.district_id = v_d and y.slug = 'demo-sample-product-02' and y.deleted_at is null);
  insert into content.products (id, district_id, geo_unit_id, slug, category, name_en, name_te, te_working_translation, description_en, description_te, unit_en, unit_te, price_inr, min_order_en, min_order_te, availability_en, availability_te, producer_type, producer_institution_id, producer_consent_recorded_at, note_en, note_te, image_media_id, sort_order, status, source_system, source_record_id)
  select 'd7168910-34fd-398a-9b5a-0d307a6c6a05'::uuid, v_d, null, 'demo-sample-product-03', v_cats[3], 'Demo product — ' || lower(coalesce((select e ->> 'name_en' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[3] limit 1), v_cats[3])) || ' (sample)', case when (select e ->> 'name_te' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[3] limit 1) is not null then 'డెమో ఉత్పత్తి — ' || (select e ->> 'name_te' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[3] limit 1) || ' (నమూనా)' end, false, 'Sample data for demonstration: a sample listing, not a real product.', 'ప్రదర్శన కోసం నమూనా జాబితా; నిజమైన ఉత్పత్తి కాదు.', null, null, null, null, null, 'Sample availability (demo)', null, 'fpo', null, null, 'Sample data for demonstration (demo pack).', null, null, 9003, 'draft', 'demo', 'demo:743:product:03'
   where not exists (select 1 from content.products x where x.id = 'd7168910-34fd-398a-9b5a-0d307a6c6a05'::uuid) and v_cats[3] is not null and not exists (select 1 from content.products y where y.district_id = v_d and y.slug = 'demo-sample-product-03' and y.deleted_at is null);
  insert into content.products (id, district_id, geo_unit_id, slug, category, name_en, name_te, te_working_translation, description_en, description_te, unit_en, unit_te, price_inr, min_order_en, min_order_te, availability_en, availability_te, producer_type, producer_institution_id, producer_consent_recorded_at, note_en, note_te, image_media_id, sort_order, status, source_system, source_record_id)
  select 'f2255ade-fc11-39d0-89e8-78234ca07fde'::uuid, v_d, null, 'demo-sample-product-04', v_cats[4], 'Demo product — ' || lower(coalesce((select e ->> 'name_en' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[4] limit 1), v_cats[4])) || ' (sample)', case when (select e ->> 'name_te' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[4] limit 1) is not null then 'డెమో ఉత్పత్తి — ' || (select e ->> 'name_te' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[4] limit 1) || ' (నమూనా)' end, false, 'Sample data for demonstration: a sample listing, not a real product.', 'ప్రదర్శన కోసం నమూనా జాబితా; నిజమైన ఉత్పత్తి కాదు.', '200 g pack (sample)', null, 90, 'Sample minimum order (demo)', null, 'Sample availability (demo)', null, 'shg', '711c49e6-18e9-32d7-ab69-0ba487c3626d'::uuid, null, 'Sample data for demonstration (demo pack).', null, null, 9004, 'draft', 'demo', 'demo:743:product:04'
   where not exists (select 1 from content.products x where x.id = 'f2255ade-fc11-39d0-89e8-78234ca07fde'::uuid) and v_cats[4] is not null and not exists (select 1 from content.products y where y.district_id = v_d and y.slug = 'demo-sample-product-04' and y.deleted_at is null);
  insert into content.products (id, district_id, geo_unit_id, slug, category, name_en, name_te, te_working_translation, description_en, description_te, unit_en, unit_te, price_inr, min_order_en, min_order_te, availability_en, availability_te, producer_type, producer_institution_id, producer_consent_recorded_at, note_en, note_te, image_media_id, sort_order, status, source_system, source_record_id)
  select '0f77e04c-7f63-39fe-8410-e80de7460b94'::uuid, v_d, null, 'demo-sample-product-05', v_cats[5], 'Demo product — ' || lower(coalesce((select e ->> 'name_en' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[5] limit 1), v_cats[5])) || ' (sample)', case when (select e ->> 'name_te' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[5] limit 1) is not null then 'డెమో ఉత్పత్తి — ' || (select e ->> 'name_te' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[5] limit 1) || ' (నమూనా)' end, false, 'Sample data for demonstration: a sample listing, not a real product.', 'ప్రదర్శన కోసం నమూనా జాబితా; నిజమైన ఉత్పత్తి కాదు.', null, null, null, null, null, 'Sample availability (demo)', null, 'vo', null, null, 'Sample data for demonstration (demo pack).', null, null, 9005, 'draft', 'demo', 'demo:743:product:05'
   where not exists (select 1 from content.products x where x.id = '0f77e04c-7f63-39fe-8410-e80de7460b94'::uuid) and v_cats[5] is not null and not exists (select 1 from content.products y where y.district_id = v_d and y.slug = 'demo-sample-product-05' and y.deleted_at is null);
  insert into content.products (id, district_id, geo_unit_id, slug, category, name_en, name_te, te_working_translation, description_en, description_te, unit_en, unit_te, price_inr, min_order_en, min_order_te, availability_en, availability_te, producer_type, producer_institution_id, producer_consent_recorded_at, note_en, note_te, image_media_id, sort_order, status, source_system, source_record_id)
  select 'abd4b9ad-fac2-3553-81e1-58b6804828e0'::uuid, v_d, null, 'demo-sample-product-06', v_cats[6], 'Demo product — ' || lower(coalesce((select e ->> 'name_en' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[6] limit 1), v_cats[6])) || ' (sample)', case when (select e ->> 'name_te' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[6] limit 1) is not null then 'డెమో ఉత్పత్తి — ' || (select e ->> 'name_te' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[6] limit 1) || ' (నమూనా)' end, false, 'Sample data for demonstration: a sample listing, not a real product.', 'ప్రదర్శన కోసం నమూనా జాబితా; నిజమైన ఉత్పత్తి కాదు.', '1 litre bottle (sample)', null, 250, 'Sample minimum order (demo)', null, 'Sample availability (demo)', null, 'fpo', null, null, 'Sample data for demonstration (demo pack).', null, null, 9006, 'draft', 'demo', 'demo:743:product:06'
   where not exists (select 1 from content.products x where x.id = 'abd4b9ad-fac2-3553-81e1-58b6804828e0'::uuid) and v_cats[6] is not null and not exists (select 1 from content.products y where y.district_id = v_d and y.slug = 'demo-sample-product-06' and y.deleted_at is null);
  insert into content.products (id, district_id, geo_unit_id, slug, category, name_en, name_te, te_working_translation, description_en, description_te, unit_en, unit_te, price_inr, min_order_en, min_order_te, availability_en, availability_te, producer_type, producer_institution_id, producer_consent_recorded_at, note_en, note_te, image_media_id, sort_order, status, source_system, source_record_id)
  select '686bcc0e-68ee-30cd-b23a-92909b7d164c'::uuid, v_d, null, 'demo-sample-product-07', v_cats[7], 'Demo product — ' || lower(coalesce((select e ->> 'name_en' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[7] limit 1), v_cats[7])) || ' (sample)', case when (select e ->> 'name_te' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[7] limit 1) is not null then 'డెమో ఉత్పత్తి — ' || (select e ->> 'name_te' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[7] limit 1) || ' (నమూనా)' end, false, 'Sample data for demonstration: a sample listing, not a real product.', 'ప్రదర్శన కోసం నమూనా జాబితా; నిజమైన ఉత్పత్తి కాదు.', null, null, null, null, null, 'Sample availability (demo)', null, 'shg', null, null, 'Sample data for demonstration (demo pack).', null, null, 9007, 'draft', 'demo', 'demo:743:product:07'
   where not exists (select 1 from content.products x where x.id = '686bcc0e-68ee-30cd-b23a-92909b7d164c'::uuid) and v_cats[7] is not null and not exists (select 1 from content.products y where y.district_id = v_d and y.slug = 'demo-sample-product-07' and y.deleted_at is null);
  insert into content.products (id, district_id, geo_unit_id, slug, category, name_en, name_te, te_working_translation, description_en, description_te, unit_en, unit_te, price_inr, min_order_en, min_order_te, availability_en, availability_te, producer_type, producer_institution_id, producer_consent_recorded_at, note_en, note_te, image_media_id, sort_order, status, source_system, source_record_id)
  select '4e34c668-8559-3c0f-9313-190fca518b35'::uuid, v_d, null, 'demo-sample-product-08', v_cats[8], 'Demo product — ' || lower(coalesce((select e ->> 'name_en' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[8] limit 1), v_cats[8])) || ' (sample)', case when (select e ->> 'name_te' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[8] limit 1) is not null then 'డెమో ఉత్పత్తి — ' || (select e ->> 'name_te' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[8] limit 1) || ' (నమూనా)' end, false, 'Sample data for demonstration: a sample listing, not a real product.', 'ప్రదర్శన కోసం నమూనా జాబితా; నిజమైన ఉత్పత్తి కాదు.', '250 g pack (sample)', null, 60, 'Sample minimum order (demo)', null, 'Sample availability (demo)', null, 'shg', null, null, 'Sample data for demonstration (demo pack).', null, null, 9008, 'draft', 'demo', 'demo:743:product:08'
   where not exists (select 1 from content.products x where x.id = '4e34c668-8559-3c0f-9313-190fca518b35'::uuid) and v_cats[8] is not null and not exists (select 1 from content.products y where y.district_id = v_d and y.slug = 'demo-sample-product-08' and y.deleted_at is null);
  update content.products set status = 'published', producer_consent_recorded_at = coalesce(producer_consent_recorded_at, now())
   where v_public and id in ('18b7fa52-3ab9-306b-8de5-742ac57f7fd8'::uuid, '33580356-0f80-3459-9ccc-13b062e4fd75'::uuid) and status = 'draft' and source_system = 'demo';

  -- Default mode (owner decision 28-Nov-2026): a database loaded with the earlier pack has person assignments on the demo

  -- projects (#186). Remove those demo-tagged assignments, and make any task the daily job made from a demo milestone

  -- inactive, so the job reminds and escalates nobody about demo data. Only demo-tagged assignments are deleted (nothing

  -- refers to proj.assignments); no real row is changed. A no-op when nothing is there (the second run writes nothing).
  if not v_assign then
    delete from proj.assignments a
     where a.district_id = v_d and a.source_system = 'demo' and a.source_record_id like 'demo:%'
       and exists (select 1 from proj.projects p where p.id = a.project_id and p.source_system = 'demo');
    get diagnostics v_rec_as = row_count;
    update work.tasks t set record_status = 'inactive'
     where t.district_id = v_d and t.source_system = 'platform' and t.source_type = 'milestone' and t.record_status = 'active'
       and exists (select 1 from proj.milestones m where m.id = t.source_id and m.source_system = 'demo');
    get diagnostics v_rec_tasks = row_count;
    if v_rec_as + v_rec_tasks > 0 then
      raise notice 'demo: district %: removed % person assignment(s) on demo projects; % task(s) the daily job made from demo milestones set inactive', v_dcode, v_rec_as, v_rec_tasks;
    end if;
  end if;

  -- The portal shows the demo banner for this district while this setting is true.
  insert into core.settings (key, district_id, value, description)
  values ('demo.data.present', v_d, 'true'::jsonb, 'Demo data pack loaded for this district (sample data for demonstration; removed with supabase/demo/remove.sql).')
  on conflict on constraint settings_key_district_uniq do update set value = 'true'::jsonb, deleted_at = null
   where core.settings.value is distinct from 'true'::jsonb or core.settings.deleted_at is not null;

  raise notice 'demo: loaded for district % (LGD 743)', v_dcode;
end
$demo$;
