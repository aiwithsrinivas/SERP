-- GENERATED FILE: do not edit by hand. Regenerate with `pnpm demo:gen` (tools/demo-data).
-- DEMO DATA PACK — load. SAMPLE DATA FOR DEMONSTRATION ONLY: not official data (CLAUDE.md principle 7). Every row has
-- source_system = 'demo', source_record_id = 'demo:<lgd>:<key>' and a name that says "Demo" / "(sample)". No person
-- names, phone numbers, Aadhaar or bank account numbers. Remove everything with supabase/demo/remove.sql.
-- Districts: the LGD codes of supabase/seed/data/districts.json public_site, looked up in core.districts at run time;
-- geography is read from geo.geo_units (no district or mandal name in this file). Dates are relative to the day of loading.
-- Run as the database owner in ONE transaction (node tools/demo-data/apply.mjs --load does). Idempotent: a second run
-- writes nothing. Triggers stay on: with no session user the guards treat these writes as system writes.
-- No buyer lot is published unless serp.demo_with_public = 'on' (apply.mjs --load --with-public): then one sample lot
-- per district, titled "Sample lot (demo)", appears on the public "For buyers" page.
-- Rows written per district (upper bound; parts that need configuration are skipped when it is missing):
--   LGD 521: institutions 71, registrations 15, institution_links 70, shg_details 40, fpo_details 2, chc 54, ifc 66, projects 106, market 19, exchange 7, schemes 20
--   LGD 743: institutions 71, registrations 15, institution_links 70, shg_details 40, fpo_details 2, chc 54, ifc 66, projects 106, market 19, exchange 7, schemes 20
set standard_conforming_strings = on;

-- ===========================================================================================
-- State: demo commodities (only while the register has no real active entry)
-- ===========================================================================================
do $demo$
begin
  if not exists (select 1 from mkt.commodities c where c.deleted_at is null and c.record_status = 'active' and c.source_system <> 'demo') then
    insert into mkt.commodities (id, code, kind, name_en, name_te, source_note, sort_order, source_system, source_record_id)
    select '448f8558-ae6c-be93-4e46-d458a8ab546d'::uuid, 'demo_millets', 'produce', 'Demo commodity — millets (sample)', 'డెమో సరుకు — చిరుధాన్యాలు (నమూనా)', 'Sample data for demonstration (not from any official list)', 9001, 'demo', 'demo:state:commodity:millets'
     where not exists (select 1 from mkt.commodities x where x.id = '448f8558-ae6c-be93-4e46-d458a8ab546d'::uuid) and not exists (select 1 from mkt.commodities y where y.code = 'demo_millets' and y.deleted_at is null);
    insert into mkt.commodities (id, code, kind, name_en, name_te, source_note, sort_order, source_system, source_record_id)
    select '740f4c2b-5dcd-c3b2-da4c-d3bb09db972f'::uuid, 'demo_turmeric', 'produce', 'Demo commodity — turmeric (sample)', 'డెమో సరుకు — పసుపు (నమూనా)', 'Sample data for demonstration (not from any official list)', 9002, 'demo', 'demo:state:commodity:turmeric'
     where not exists (select 1 from mkt.commodities x where x.id = '740f4c2b-5dcd-c3b2-da4c-d3bb09db972f'::uuid) and not exists (select 1 from mkt.commodities y where y.code = 'demo_turmeric' and y.deleted_at is null);
    insert into mkt.commodities (id, code, kind, name_en, name_te, source_note, sort_order, source_system, source_record_id)
    select '7510afc2-fe70-0dbe-965a-1b954ca69885'::uuid, 'demo_honey', 'product', 'Demo commodity — forest honey (sample)', 'డెమో సరుకు — అడవి తేనె (నమూనా)', 'Sample data for demonstration (not from any official list)', 9003, 'demo', 'demo:state:commodity:honey'
     where not exists (select 1 from mkt.commodities x where x.id = '7510afc2-fe70-0dbe-965a-1b954ca69885'::uuid) and not exists (select 1 from mkt.commodities y where y.code = 'demo_honey' and y.deleted_at is null);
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
  v_has_ref  boolean;
  v_public   boolean := coalesce(current_setting('serp.demo_with_public', true), '') = 'on';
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
  v_has_ref := exists (select 1 from proj.aggregate_reports r where r.district_id = v_d and r.trust_level = 'reference' and r.deleted_at is null);

  -- Institution Registry: a federation (ZS, one MS per mandal, VOs, SHGs with member COUNTS only), FPOs and FPGs.
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '30628a2f-1839-674b-03fe-641fc384d538'::uuid, v_d, 'zs', v_root, 'DEMO-521-ZS-01', 'Demo Zilla Samakhya (sample)', 'డెమో జిల్లా సమాఖ్య (నమూనా)', (v_today - 5200), 'active', 'demo', 'demo:521:inst:zs:01'
   where not exists (select 1 from inst.institutions x where x.id = '30628a2f-1839-674b-03fe-641fc384d538'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '0434141c-5ca3-9ff7-e9da-aa3aec9425d6'::uuid, v_d, '30628a2f-1839-674b-03fe-641fc384d538'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-521-ZS-01', (v_today - 5100), 'compliant', 'Sample data for demonstration', 'demo', 'demo:521:inst:zs:01:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = '0434141c-5ca3-9ff7-e9da-aa3aec9425d6'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '3480878e-a600-f6eb-c3bf-55360d5543de'::uuid, v_d, 'ms', v_m[1], 'DEMO-521-MS-01', 'Demo Mandal Samakhya 01 (sample)', 'డెమో మండల సమాఖ్య 01 (నమూనా)', (v_today - 4770), 'active', 'demo', 'demo:521:inst:ms:01'
   where not exists (select 1 from inst.institutions x where x.id = '3480878e-a600-f6eb-c3bf-55360d5543de'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'f31caf92-4d91-79fa-7ca0-cf31dc72b708'::uuid, v_d, '30628a2f-1839-674b-03fe-641fc384d538'::uuid, '3480878e-a600-f6eb-c3bf-55360d5543de'::uuid, 'member_of', (v_today - 4700), 'Sample data for demonstration', 'demo', 'demo:521:inst:ms:01:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'f31caf92-4d91-79fa-7ca0-cf31dc72b708'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select 'e9d8ab7e-0014-50e4-a360-a0662d178dc8'::uuid, v_d, '3480878e-a600-f6eb-c3bf-55360d5543de'::uuid, 'macs', 'Sample registering authority (demo)', 'DEMO-REG-521-MS-01', (v_today - 4600), 'compliant', 'Sample data for demonstration', 'demo', 'demo:521:inst:ms:01:reg:macs'
   where not exists (select 1 from inst.registrations x where x.id = 'e9d8ab7e-0014-50e4-a360-a0662d178dc8'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '64ebbf31-3025-cc26-dde7-2f624d15c26d'::uuid, v_d, 'vo', v_v[1], 'DEMO-521-VO-01', 'Demo VO 01 (sample)', 'డెమో గ్రామ సమాఖ్య 01 (నమూనా)', (v_today - 3880), 'active', 'demo', 'demo:521:inst:vo:01'
   where not exists (select 1 from inst.institutions x where x.id = '64ebbf31-3025-cc26-dde7-2f624d15c26d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e249973a-18c2-837d-819d-661d2235d119'::uuid, v_d, '3480878e-a600-f6eb-c3bf-55360d5543de'::uuid, '64ebbf31-3025-cc26-dde7-2f624d15c26d'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:01:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e249973a-18c2-837d-819d-661d2235d119'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select 'afb1bbb0-3250-d4bc-56b5-7cd09505d1c1'::uuid, v_d, '64ebbf31-3025-cc26-dde7-2f624d15c26d'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-521-VO-01', (v_today - 3700), 'compliant', 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:01:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = 'afb1bbb0-3250-d4bc-56b5-7cd09505d1c1'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '1800e687-8582-43cf-6581-1fd72d679423'::uuid, v_d, 'shg', v_v[1], 'DEMO-521-SHG-001', 'Demo SHG 001 (sample)', 'డెమో స్వయం సహాయక సంఘం 001 (నమూనా)', (v_today - 965), 'active', 'demo', 'demo:521:inst:shg:001'
   where not exists (select 1 from inst.institutions x where x.id = '1800e687-8582-43cf-6581-1fd72d679423'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '26dace07-e2b3-ad7c-f167-e5b31c085a49'::uuid, v_d, '64ebbf31-3025-cc26-dde7-2f624d15c26d'::uuid, '1800e687-8582-43cf-6581-1fd72d679423'::uuid, 'member_of', (v_today - 965), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:001:link'
   where not exists (select 1 from inst.institution_links x where x.id = '26dace07-e2b3-ad7c-f167-e5b31c085a49'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '859696bc-abe6-2993-1b26-fb47c77a7adb'::uuid, v_d, '1800e687-8582-43cf-6581-1fd72d679423'::uuid, 11, (v_today - 21), 'C', 'monthly', true, 'demo', 'demo:521:inst:shg:001:details'
   where not exists (select 1 from inst.shg_details x where x.id = '859696bc-abe6-2993-1b26-fb47c77a7adb'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'a15cd27f-a7e4-6b57-2ba5-70da12b449d1'::uuid, v_d, 'shg', v_v[1], 'DEMO-521-SHG-002', 'Demo SHG 002 (sample)', 'డెమో స్వయం సహాయక సంఘం 002 (నమూనా)', (v_today - 2180), 'active', 'demo', 'demo:521:inst:shg:002'
   where not exists (select 1 from inst.institutions x where x.id = 'a15cd27f-a7e4-6b57-2ba5-70da12b449d1'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'd7f5b00d-78ea-9c7c-c013-3a2b1e022788'::uuid, v_d, '64ebbf31-3025-cc26-dde7-2f624d15c26d'::uuid, 'a15cd27f-a7e4-6b57-2ba5-70da12b449d1'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:002:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'd7f5b00d-78ea-9c7c-c013-3a2b1e022788'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '2ac89850-b90e-7516-884c-50cf61161f08'::uuid, v_d, 'a15cd27f-a7e4-6b57-2ba5-70da12b449d1'::uuid, 12, (v_today - 28), 'A', 'weekly', false, 'demo', 'demo:521:inst:shg:002:details'
   where not exists (select 1 from inst.shg_details x where x.id = '2ac89850-b90e-7516-884c-50cf61161f08'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'd6a9f0c1-4938-9554-399c-184b105037b4'::uuid, v_d, 'shg', v_v[1], 'DEMO-521-SHG-003', 'Demo SHG 003 (sample)', 'డెమో స్వయం సహాయక సంఘం 003 (నమూనా)', (v_today - 2627), 'active', 'demo', 'demo:521:inst:shg:003'
   where not exists (select 1 from inst.institutions x where x.id = 'd6a9f0c1-4938-9554-399c-184b105037b4'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '818283b1-937d-4cbf-15f3-a1333813887a'::uuid, v_d, '64ebbf31-3025-cc26-dde7-2f624d15c26d'::uuid, 'd6a9f0c1-4938-9554-399c-184b105037b4'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:003:link'
   where not exists (select 1 from inst.institution_links x where x.id = '818283b1-937d-4cbf-15f3-a1333813887a'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'a73aa734-8ee7-aa7a-31e7-c7695a6a48ff'::uuid, v_d, 'd6a9f0c1-4938-9554-399c-184b105037b4'::uuid, 10, (v_today - 16), 'B', 'monthly', true, 'demo', 'demo:521:inst:shg:003:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'a73aa734-8ee7-aa7a-31e7-c7695a6a48ff'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'a861aafc-0d91-cdc6-4fd1-7c6ec50552a8'::uuid, v_d, 'shg', v_v[1], 'DEMO-521-SHG-004', 'Demo SHG 004 (sample)', null, (v_today - 1187), 'active', 'demo', 'demo:521:inst:shg:004'
   where not exists (select 1 from inst.institutions x where x.id = 'a861aafc-0d91-cdc6-4fd1-7c6ec50552a8'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'b7e51264-607a-0b84-cfa1-fcf885d47f1d'::uuid, v_d, '64ebbf31-3025-cc26-dde7-2f624d15c26d'::uuid, 'a861aafc-0d91-cdc6-4fd1-7c6ec50552a8'::uuid, 'member_of', (v_today - 1187), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:004:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'b7e51264-607a-0b84-cfa1-fcf885d47f1d'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'b6a808de-e156-6039-31c7-c52f4d80e39f'::uuid, v_d, 'a861aafc-0d91-cdc6-4fd1-7c6ec50552a8'::uuid, 11, (v_today - 27), 'A', 'monthly', true, 'demo', 'demo:521:inst:shg:004:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'b6a808de-e156-6039-31c7-c52f4d80e39f'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '874d0335-871c-ba05-5a66-3b32a78e660c'::uuid, v_d, 'vo', v_v[3], 'DEMO-521-VO-02', 'Demo VO 02 (sample)', 'డెమో గ్రామ సమాఖ్య 02 (నమూనా)', (v_today - 3860), 'active', 'demo', 'demo:521:inst:vo:02'
   where not exists (select 1 from inst.institutions x where x.id = '874d0335-871c-ba05-5a66-3b32a78e660c'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '2610bfe9-f7eb-7b4e-df37-237d501c24de'::uuid, v_d, '3480878e-a600-f6eb-c3bf-55360d5543de'::uuid, '874d0335-871c-ba05-5a66-3b32a78e660c'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:02:link'
   where not exists (select 1 from inst.institution_links x where x.id = '2610bfe9-f7eb-7b4e-df37-237d501c24de'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '45c7ce61-5f58-a21f-8584-1d1243249d88'::uuid, v_d, 'shg', v_v[3], 'DEMO-521-SHG-005', 'Demo SHG 005 (sample)', 'డెమో స్వయం సహాయక సంఘం 005 (నమూనా)', null, 'active', 'demo', 'demo:521:inst:shg:005'
   where not exists (select 1 from inst.institutions x where x.id = '45c7ce61-5f58-a21f-8584-1d1243249d88'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '274351ce-c779-a690-b88a-56af7b060837'::uuid, v_d, '874d0335-871c-ba05-5a66-3b32a78e660c'::uuid, '45c7ce61-5f58-a21f-8584-1d1243249d88'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:005:link'
   where not exists (select 1 from inst.institution_links x where x.id = '274351ce-c779-a690-b88a-56af7b060837'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'ab8c4caf-d18d-5e33-2533-acc2a112a982'::uuid, v_d, '45c7ce61-5f58-a21f-8584-1d1243249d88'::uuid, 11, (v_today - 23), 'C', 'monthly', false, 'demo', 'demo:521:inst:shg:005:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'ab8c4caf-d18d-5e33-2533-acc2a112a982'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '16a760a6-e796-507c-6c94-6b876dcefab1'::uuid, v_d, 'shg', v_v[3], 'DEMO-521-SHG-006', 'Demo SHG 006 (sample)', 'డెమో స్వయం సహాయక సంఘం 006 (నమూనా)', (v_today - 988), 'active', 'demo', 'demo:521:inst:shg:006'
   where not exists (select 1 from inst.institutions x where x.id = '16a760a6-e796-507c-6c94-6b876dcefab1'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '88d14e57-c58f-0a19-31a4-1130495ba13a'::uuid, v_d, '874d0335-871c-ba05-5a66-3b32a78e660c'::uuid, '16a760a6-e796-507c-6c94-6b876dcefab1'::uuid, 'member_of', (v_today - 988), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:006:link'
   where not exists (select 1 from inst.institution_links x where x.id = '88d14e57-c58f-0a19-31a4-1130495ba13a'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '547d4458-d437-ac03-ca2b-1713e9c71c7e'::uuid, v_d, 'shg', v_v[3], null, 'Demo SHG 007 (sample)', 'డెమో స్వయం సహాయక సంఘం 007 (నమూనా)', (v_today - 1521), 'dormant', 'demo', 'demo:521:inst:shg:007'
   where not exists (select 1 from inst.institutions x where x.id = '547d4458-d437-ac03-ca2b-1713e9c71c7e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '6cfc85e5-ff08-d815-2f6a-b8f4b9e6030c'::uuid, v_d, '874d0335-871c-ba05-5a66-3b32a78e660c'::uuid, '547d4458-d437-ac03-ca2b-1713e9c71c7e'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:007:link'
   where not exists (select 1 from inst.institution_links x where x.id = '6cfc85e5-ff08-d815-2f6a-b8f4b9e6030c'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '4caf79e0-ec78-8126-e061-7a334724145a'::uuid, v_d, '547d4458-d437-ac03-ca2b-1713e9c71c7e'::uuid, 13, (v_today - 50), 'A', 'fortnightly', true, 'demo', 'demo:521:inst:shg:007:details'
   where not exists (select 1 from inst.shg_details x where x.id = '4caf79e0-ec78-8126-e061-7a334724145a'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'd2d5eff3-a6a3-8195-24fb-8359e7492f89'::uuid, v_d, 'shg', v_v[3], 'DEMO-521-SHG-008', 'Demo SHG 008 (sample)', null, (v_today - 1426), 'active', 'demo', 'demo:521:inst:shg:008'
   where not exists (select 1 from inst.institutions x where x.id = 'd2d5eff3-a6a3-8195-24fb-8359e7492f89'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '160188a8-5511-9768-0aa4-22f4c59f00b4'::uuid, v_d, '874d0335-871c-ba05-5a66-3b32a78e660c'::uuid, 'd2d5eff3-a6a3-8195-24fb-8359e7492f89'::uuid, 'member_of', (v_today - 1426), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:008:link'
   where not exists (select 1 from inst.institution_links x where x.id = '160188a8-5511-9768-0aa4-22f4c59f00b4'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'c8a8cf6b-b359-3d08-ae79-ff16ab6fae16'::uuid, v_d, 'd2d5eff3-a6a3-8195-24fb-8359e7492f89'::uuid, 11, (v_today - 31), 'C', 'fortnightly', true, 'demo', 'demo:521:inst:shg:008:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'c8a8cf6b-b359-3d08-ae79-ff16ab6fae16'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'bf63e15d-8257-7893-99c3-452bc23ef8b3'::uuid, v_d, 'vo', v_v[5], 'DEMO-521-VO-03', 'Demo VO 03 (sample)', 'డెమో గ్రామ సమాఖ్య 03 (నమూనా)', (v_today - 3840), 'active', 'demo', 'demo:521:inst:vo:03'
   where not exists (select 1 from inst.institutions x where x.id = 'bf63e15d-8257-7893-99c3-452bc23ef8b3'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '610600c9-c1dd-6d2b-cbde-55abb5f346b3'::uuid, v_d, '3480878e-a600-f6eb-c3bf-55360d5543de'::uuid, 'bf63e15d-8257-7893-99c3-452bc23ef8b3'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:03:link'
   where not exists (select 1 from inst.institution_links x where x.id = '610600c9-c1dd-6d2b-cbde-55abb5f346b3'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '202d6c1e-7fe5-a550-4ee3-e02dacb68d75'::uuid, v_d, 'bf63e15d-8257-7893-99c3-452bc23ef8b3'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-521-VO-03', (v_today - 3700), 'overdue', 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:03:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = '202d6c1e-7fe5-a550-4ee3-e02dacb68d75'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '340d09e3-9897-dfa3-97a1-4966f68635ba'::uuid, v_d, 'shg', v_v[5], 'DEMO-521-SHG-009', 'Demo SHG 009 (sample)', 'డెమో స్వయం సహాయక సంఘం 009 (నమూనా)', (v_today - 1726), 'active', 'demo', 'demo:521:inst:shg:009'
   where not exists (select 1 from inst.institutions x where x.id = '340d09e3-9897-dfa3-97a1-4966f68635ba'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '8d0342e6-4a7b-a326-d7d7-d584952e6b26'::uuid, v_d, 'bf63e15d-8257-7893-99c3-452bc23ef8b3'::uuid, '340d09e3-9897-dfa3-97a1-4966f68635ba'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:009:link'
   where not exists (select 1 from inst.institution_links x where x.id = '8d0342e6-4a7b-a326-d7d7-d584952e6b26'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '05786848-e843-5fac-e31e-7f857246c77c'::uuid, v_d, '340d09e3-9897-dfa3-97a1-4966f68635ba'::uuid, 12, (v_today - 42), 'C', 'weekly', true, 'demo', 'demo:521:inst:shg:009:details'
   where not exists (select 1 from inst.shg_details x where x.id = '05786848-e843-5fac-e31e-7f857246c77c'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '05359f4f-7914-3873-99ac-88e57b050501'::uuid, v_d, 'shg', v_v[5], 'DEMO-521-SHG-010', 'Demo SHG 010 (sample)', 'డెమో స్వయం సహాయక సంఘం 010 (నమూనా)', null, 'active', 'demo', 'demo:521:inst:shg:010'
   where not exists (select 1 from inst.institutions x where x.id = '05359f4f-7914-3873-99ac-88e57b050501'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'c48f97f4-90d8-3f6d-cacb-cf3a103d9306'::uuid, v_d, 'bf63e15d-8257-7893-99c3-452bc23ef8b3'::uuid, '05359f4f-7914-3873-99ac-88e57b050501'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:010:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'c48f97f4-90d8-3f6d-cacb-cf3a103d9306'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '108be428-c06e-e0b1-4dc2-b5c52f487546'::uuid, v_d, '05359f4f-7914-3873-99ac-88e57b050501'::uuid, 10, (v_today - 54), 'C', 'fortnightly', true, 'demo', 'demo:521:inst:shg:010:details'
   where not exists (select 1 from inst.shg_details x where x.id = '108be428-c06e-e0b1-4dc2-b5c52f487546'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '26420ce2-a0af-2b2a-f3c9-735de36dec67'::uuid, v_d, 'shg', v_v[5], 'DEMO-521-SHG-011', 'Demo SHG 011 (sample)', 'డెమో స్వయం సహాయక సంఘం 011 (నమూనా)', (v_today - 1394), 'active', 'demo', 'demo:521:inst:shg:011'
   where not exists (select 1 from inst.institutions x where x.id = '26420ce2-a0af-2b2a-f3c9-735de36dec67'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '044980d5-5d5c-46a3-bd4f-b7d54d69db5e'::uuid, v_d, 'bf63e15d-8257-7893-99c3-452bc23ef8b3'::uuid, '26420ce2-a0af-2b2a-f3c9-735de36dec67'::uuid, 'member_of', (v_today - 1394), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:011:link'
   where not exists (select 1 from inst.institution_links x where x.id = '044980d5-5d5c-46a3-bd4f-b7d54d69db5e'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '4daddc92-e537-2284-e84f-c482a7f2dec9'::uuid, v_d, '26420ce2-a0af-2b2a-f3c9-735de36dec67'::uuid, 13, (v_today - 21), 'B', 'fortnightly', true, 'demo', 'demo:521:inst:shg:011:details'
   where not exists (select 1 from inst.shg_details x where x.id = '4daddc92-e537-2284-e84f-c482a7f2dec9'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '8162e31f-124b-9574-8a71-399c9bf22071'::uuid, v_d, 'shg', v_v[5], 'DEMO-521-SHG-012', 'Demo SHG 012 (sample)', null, (v_today - 2721), 'active', 'demo', 'demo:521:inst:shg:012'
   where not exists (select 1 from inst.institutions x where x.id = '8162e31f-124b-9574-8a71-399c9bf22071'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'cfe0ed6f-77dc-3727-3a24-a58f3732107d'::uuid, v_d, 'bf63e15d-8257-7893-99c3-452bc23ef8b3'::uuid, '8162e31f-124b-9574-8a71-399c9bf22071'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:012:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'cfe0ed6f-77dc-3727-3a24-a58f3732107d'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'c5ccb608-7b33-04e9-4158-cd2728e26212'::uuid, v_d, 'ms', v_m[2], 'DEMO-521-MS-02', 'Demo Mandal Samakhya 02 (sample)', 'డెమో మండల సమాఖ్య 02 (నమూనా)', (v_today - 4740), 'active', 'demo', 'demo:521:inst:ms:02'
   where not exists (select 1 from inst.institutions x where x.id = 'c5ccb608-7b33-04e9-4158-cd2728e26212'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '8d2c92e4-61b8-4989-5f0d-18cd48ad8658'::uuid, v_d, '30628a2f-1839-674b-03fe-641fc384d538'::uuid, 'c5ccb608-7b33-04e9-4158-cd2728e26212'::uuid, 'member_of', (v_today - 4700), 'Sample data for demonstration', 'demo', 'demo:521:inst:ms:02:link'
   where not exists (select 1 from inst.institution_links x where x.id = '8d2c92e4-61b8-4989-5f0d-18cd48ad8658'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '65f057a0-91a3-2c35-1130-3e0d496dba7c'::uuid, v_d, 'c5ccb608-7b33-04e9-4158-cd2728e26212'::uuid, 'macs', 'Sample registering authority (demo)', 'DEMO-REG-521-MS-02', (v_today - 4600), 'compliant', 'Sample data for demonstration', 'demo', 'demo:521:inst:ms:02:reg:macs'
   where not exists (select 1 from inst.registrations x where x.id = '65f057a0-91a3-2c35-1130-3e0d496dba7c'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '48b363d2-7935-6829-c3cc-c973e153aaf9'::uuid, v_d, 'vo', v_v[7], 'DEMO-521-VO-04', 'Demo VO 04 (sample)', 'డెమో గ్రామ సమాఖ్య 04 (నమూనా)', (v_today - 3820), 'active', 'demo', 'demo:521:inst:vo:04'
   where not exists (select 1 from inst.institutions x where x.id = '48b363d2-7935-6829-c3cc-c973e153aaf9'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '8a5509e4-f1c3-118f-9c45-bdefe33fb838'::uuid, v_d, 'c5ccb608-7b33-04e9-4158-cd2728e26212'::uuid, '48b363d2-7935-6829-c3cc-c973e153aaf9'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:04:link'
   where not exists (select 1 from inst.institution_links x where x.id = '8a5509e4-f1c3-118f-9c45-bdefe33fb838'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'c8d095eb-a452-9abf-9dca-efa8530c9e53'::uuid, v_d, 'shg', v_v[7], 'DEMO-521-SHG-013', 'Demo SHG 013 (sample)', 'డెమో స్వయం సహాయక సంఘం 013 (నమూనా)', (v_today - 2769), 'active', 'demo', 'demo:521:inst:shg:013'
   where not exists (select 1 from inst.institutions x where x.id = 'c8d095eb-a452-9abf-9dca-efa8530c9e53'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'fe34e580-39b7-f994-c7de-19bf8fec866a'::uuid, v_d, '48b363d2-7935-6829-c3cc-c973e153aaf9'::uuid, 'c8d095eb-a452-9abf-9dca-efa8530c9e53'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:013:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'fe34e580-39b7-f994-c7de-19bf8fec866a'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '49795572-050b-4796-7938-74809d0ecf32'::uuid, v_d, 'c8d095eb-a452-9abf-9dca-efa8530c9e53'::uuid, 10, (v_today - 42), 'A', 'fortnightly', false, 'demo', 'demo:521:inst:shg:013:details'
   where not exists (select 1 from inst.shg_details x where x.id = '49795572-050b-4796-7938-74809d0ecf32'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '7e5a042f-a563-e5bc-faf9-c831c9ce9063'::uuid, v_d, 'shg', v_v[7], null, 'Demo SHG 014 (sample)', 'డెమో స్వయం సహాయక సంఘం 014 (నమూనా)', (v_today - 1396), 'active', 'demo', 'demo:521:inst:shg:014'
   where not exists (select 1 from inst.institutions x where x.id = '7e5a042f-a563-e5bc-faf9-c831c9ce9063'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'fcff32e9-a363-6a85-1d07-8ae0bf046268'::uuid, v_d, '48b363d2-7935-6829-c3cc-c973e153aaf9'::uuid, '7e5a042f-a563-e5bc-faf9-c831c9ce9063'::uuid, 'member_of', (v_today - 1396), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:014:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'fcff32e9-a363-6a85-1d07-8ae0bf046268'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '43a02e79-2ba2-1ee4-8943-713526d68f0e'::uuid, v_d, '7e5a042f-a563-e5bc-faf9-c831c9ce9063'::uuid, 14, (v_today - 25), 'A', 'monthly', false, 'demo', 'demo:521:inst:shg:014:details'
   where not exists (select 1 from inst.shg_details x where x.id = '43a02e79-2ba2-1ee4-8943-713526d68f0e'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'b4a8be7d-9260-129d-25a4-d6d909345a44'::uuid, v_d, 'shg', v_v[7], 'DEMO-521-SHG-015', 'Demo SHG 015 (sample)', 'డెమో స్వయం సహాయక సంఘం 015 (నమూనా)', null, 'active', 'demo', 'demo:521:inst:shg:015'
   where not exists (select 1 from inst.institutions x where x.id = 'b4a8be7d-9260-129d-25a4-d6d909345a44'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '86d8a6df-b9bc-5fc3-d135-dedab9e114a6'::uuid, v_d, '48b363d2-7935-6829-c3cc-c973e153aaf9'::uuid, 'b4a8be7d-9260-129d-25a4-d6d909345a44'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:015:link'
   where not exists (select 1 from inst.institution_links x where x.id = '86d8a6df-b9bc-5fc3-d135-dedab9e114a6'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'c206513c-7856-2ebd-d610-0febf00456cf'::uuid, v_d, 'b4a8be7d-9260-129d-25a4-d6d909345a44'::uuid, 14, (v_today - 16), 'B', 'weekly', true, 'demo', 'demo:521:inst:shg:015:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'c206513c-7856-2ebd-d610-0febf00456cf'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '486a846d-a0b0-4877-ae9f-22cd9cb82ba8'::uuid, v_d, 'shg', v_v[7], 'DEMO-521-SHG-016', 'Demo SHG 016 (sample)', null, (v_today - 2545), 'active', 'demo', 'demo:521:inst:shg:016'
   where not exists (select 1 from inst.institutions x where x.id = '486a846d-a0b0-4877-ae9f-22cd9cb82ba8'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ae6be418-47b6-3864-da16-3e0d6f0576c2'::uuid, v_d, '48b363d2-7935-6829-c3cc-c973e153aaf9'::uuid, '486a846d-a0b0-4877-ae9f-22cd9cb82ba8'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:016:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ae6be418-47b6-3864-da16-3e0d6f0576c2'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '0d61fbb6-62db-0df6-6ee3-f0504b2c3aeb'::uuid, v_d, '486a846d-a0b0-4877-ae9f-22cd9cb82ba8'::uuid, 15, (v_today - 35), 'C', 'monthly', true, 'demo', 'demo:521:inst:shg:016:details'
   where not exists (select 1 from inst.shg_details x where x.id = '0d61fbb6-62db-0df6-6ee3-f0504b2c3aeb'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'b1f16129-6dc5-7af0-8d50-4ce9191146be'::uuid, v_d, 'vo', v_v[9], 'DEMO-521-VO-05', 'Demo VO 05 (sample)', 'డెమో గ్రామ సమాఖ్య 05 (నమూనా)', (v_today - 3800), 'active', 'demo', 'demo:521:inst:vo:05'
   where not exists (select 1 from inst.institutions x where x.id = 'b1f16129-6dc5-7af0-8d50-4ce9191146be'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'a0c75f3b-66d6-0047-870b-a209fd4ecf8d'::uuid, v_d, 'c5ccb608-7b33-04e9-4158-cd2728e26212'::uuid, 'b1f16129-6dc5-7af0-8d50-4ce9191146be'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:05:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'a0c75f3b-66d6-0047-870b-a209fd4ecf8d'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '7b0fd594-99e5-8455-c551-59793738f04f'::uuid, v_d, 'b1f16129-6dc5-7af0-8d50-4ce9191146be'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-521-VO-05', (v_today - 3700), 'compliant', 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:05:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = '7b0fd594-99e5-8455-c551-59793738f04f'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '5f35eafa-0095-2698-cf1b-c3d2c4ee2ace'::uuid, v_d, 'shg', v_v[9], 'DEMO-521-SHG-017', 'Demo SHG 017 (sample)', 'డెమో స్వయం సహాయక సంఘం 017 (నమూనా)', (v_today - 2837), 'active', 'demo', 'demo:521:inst:shg:017'
   where not exists (select 1 from inst.institutions x where x.id = '5f35eafa-0095-2698-cf1b-c3d2c4ee2ace'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'fc59698d-6871-0d55-4a3b-2d2380e15500'::uuid, v_d, 'b1f16129-6dc5-7af0-8d50-4ce9191146be'::uuid, '5f35eafa-0095-2698-cf1b-c3d2c4ee2ace'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:017:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'fc59698d-6871-0d55-4a3b-2d2380e15500'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'd1cd7eda-c77b-afe2-795e-9d2b9409b9a8'::uuid, v_d, '5f35eafa-0095-2698-cf1b-c3d2c4ee2ace'::uuid, 15, (v_today - 17), 'B', 'monthly', true, 'demo', 'demo:521:inst:shg:017:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'd1cd7eda-c77b-afe2-795e-9d2b9409b9a8'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '1bf110f3-86b1-8e14-1ca1-a87b8cd1e510'::uuid, v_d, 'shg', v_v[9], 'DEMO-521-SHG-018', 'Demo SHG 018 (sample)', 'డెమో స్వయం సహాయక సంఘం 018 (నమూనా)', (v_today - 2546), 'active', 'demo', 'demo:521:inst:shg:018'
   where not exists (select 1 from inst.institutions x where x.id = '1bf110f3-86b1-8e14-1ca1-a87b8cd1e510'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'd7fb6d02-2282-6569-38b2-118450b27e54'::uuid, v_d, 'b1f16129-6dc5-7af0-8d50-4ce9191146be'::uuid, '1bf110f3-86b1-8e14-1ca1-a87b8cd1e510'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:018:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'd7fb6d02-2282-6569-38b2-118450b27e54'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '921254fe-5069-8506-ce00-d1afe92cc48c'::uuid, v_d, 'shg', v_v[9], 'DEMO-521-SHG-019', 'Demo SHG 019 (sample)', 'డెమో స్వయం సహాయక సంఘం 019 (నమూనా)', (v_today - 2246), 'active', 'demo', 'demo:521:inst:shg:019'
   where not exists (select 1 from inst.institutions x where x.id = '921254fe-5069-8506-ce00-d1afe92cc48c'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '399f4832-c83e-eb77-1768-55ad3dbac960'::uuid, v_d, 'b1f16129-6dc5-7af0-8d50-4ce9191146be'::uuid, '921254fe-5069-8506-ce00-d1afe92cc48c'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:019:link'
   where not exists (select 1 from inst.institution_links x where x.id = '399f4832-c83e-eb77-1768-55ad3dbac960'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '1459db1b-14d3-aed5-6279-3d191a9e70e9'::uuid, v_d, '921254fe-5069-8506-ce00-d1afe92cc48c'::uuid, 10, (v_today - 33), 'C', 'fortnightly', true, 'demo', 'demo:521:inst:shg:019:details'
   where not exists (select 1 from inst.shg_details x where x.id = '1459db1b-14d3-aed5-6279-3d191a9e70e9'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '973bc19f-9569-8b1b-2959-2c54f5d4d3ed'::uuid, v_d, 'shg', v_v[9], 'DEMO-521-SHG-020', 'Demo SHG 020 (sample)', null, null, 'active', 'demo', 'demo:521:inst:shg:020'
   where not exists (select 1 from inst.institutions x where x.id = '973bc19f-9569-8b1b-2959-2c54f5d4d3ed'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '7a76fbe2-fb53-a1cf-8a04-ec5de947b82e'::uuid, v_d, 'b1f16129-6dc5-7af0-8d50-4ce9191146be'::uuid, '973bc19f-9569-8b1b-2959-2c54f5d4d3ed'::uuid, 'member_of', (v_today - 666), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:020:link'
   where not exists (select 1 from inst.institution_links x where x.id = '7a76fbe2-fb53-a1cf-8a04-ec5de947b82e'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '8af56214-609d-828a-96f3-251329765416'::uuid, v_d, '973bc19f-9569-8b1b-2959-2c54f5d4d3ed'::uuid, 11, (v_today - 25), 'B', 'fortnightly', true, 'demo', 'demo:521:inst:shg:020:details'
   where not exists (select 1 from inst.shg_details x where x.id = '8af56214-609d-828a-96f3-251329765416'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'f68b4ec4-acdd-1bb4-7463-b5be64e02771'::uuid, v_d, 'vo', v_v[11], 'DEMO-521-VO-06', 'Demo VO 06 (sample)', 'డెమో గ్రామ సమాఖ్య 06 (నమూనా)', (v_today - 3780), 'active', 'demo', 'demo:521:inst:vo:06'
   where not exists (select 1 from inst.institutions x where x.id = 'f68b4ec4-acdd-1bb4-7463-b5be64e02771'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'c4d7051b-2cea-a22d-1037-2be8b37ddac8'::uuid, v_d, 'c5ccb608-7b33-04e9-4158-cd2728e26212'::uuid, 'f68b4ec4-acdd-1bb4-7463-b5be64e02771'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:06:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'c4d7051b-2cea-a22d-1037-2be8b37ddac8'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '33eb1419-eb4c-821e-d222-f3e86fe77744'::uuid, v_d, 'shg', v_v[11], null, 'Demo SHG 021 (sample)', 'డెమో స్వయం సహాయక సంఘం 021 (నమూనా)', (v_today - 666), 'active', 'demo', 'demo:521:inst:shg:021'
   where not exists (select 1 from inst.institutions x where x.id = '33eb1419-eb4c-821e-d222-f3e86fe77744'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '0913bd16-69b2-4e00-cb70-fab0e49eda1c'::uuid, v_d, 'f68b4ec4-acdd-1bb4-7463-b5be64e02771'::uuid, '33eb1419-eb4c-821e-d222-f3e86fe77744'::uuid, 'member_of', (v_today - 666), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:021:link'
   where not exists (select 1 from inst.institution_links x where x.id = '0913bd16-69b2-4e00-cb70-fab0e49eda1c'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '326c6fa3-f59c-9787-3935-eebbad95fdf7'::uuid, v_d, '33eb1419-eb4c-821e-d222-f3e86fe77744'::uuid, 10, (v_today - 22), 'B', 'fortnightly', true, 'demo', 'demo:521:inst:shg:021:details'
   where not exists (select 1 from inst.shg_details x where x.id = '326c6fa3-f59c-9787-3935-eebbad95fdf7'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '30fd714e-09d1-1944-4c99-9c52642f47b1'::uuid, v_d, 'shg', v_v[11], 'DEMO-521-SHG-022', 'Demo SHG 022 (sample)', 'డెమో స్వయం సహాయక సంఘం 022 (నమూనా)', (v_today - 742), 'active', 'demo', 'demo:521:inst:shg:022'
   where not exists (select 1 from inst.institutions x where x.id = '30fd714e-09d1-1944-4c99-9c52642f47b1'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'fd453354-714a-425b-1889-84deb1e7c7b9'::uuid, v_d, 'f68b4ec4-acdd-1bb4-7463-b5be64e02771'::uuid, '30fd714e-09d1-1944-4c99-9c52642f47b1'::uuid, 'member_of', (v_today - 742), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:022:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'fd453354-714a-425b-1889-84deb1e7c7b9'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'f41bb3f2-1bd2-a25f-bfc8-58954af87229'::uuid, v_d, '30fd714e-09d1-1944-4c99-9c52642f47b1'::uuid, 10, (v_today - 15), 'A', 'weekly', true, 'demo', 'demo:521:inst:shg:022:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'f41bb3f2-1bd2-a25f-bfc8-58954af87229'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '35e0b0c2-a9a3-c693-d6c2-010179472663'::uuid, v_d, 'shg', v_v[11], 'DEMO-521-SHG-023', 'Demo SHG 023 (sample)', 'డెమో స్వయం సహాయక సంఘం 023 (నమూనా)', (v_today - 2104), 'dormant', 'demo', 'demo:521:inst:shg:023'
   where not exists (select 1 from inst.institutions x where x.id = '35e0b0c2-a9a3-c693-d6c2-010179472663'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'efc29afa-7fcd-341f-97ce-b590dd75f470'::uuid, v_d, 'f68b4ec4-acdd-1bb4-7463-b5be64e02771'::uuid, '35e0b0c2-a9a3-c693-d6c2-010179472663'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:023:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'efc29afa-7fcd-341f-97ce-b590dd75f470'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '471ea8a6-76ec-56da-b2b6-9a99a5cde7ad'::uuid, v_d, '35e0b0c2-a9a3-c693-d6c2-010179472663'::uuid, 12, (v_today - 20), 'A', 'fortnightly', true, 'demo', 'demo:521:inst:shg:023:details'
   where not exists (select 1 from inst.shg_details x where x.id = '471ea8a6-76ec-56da-b2b6-9a99a5cde7ad'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '88abebeb-48f9-48fc-adb0-c5345d223470'::uuid, v_d, 'shg', v_v[11], 'DEMO-521-SHG-024', 'Demo SHG 024 (sample)', null, (v_today - 969), 'active', 'demo', 'demo:521:inst:shg:024'
   where not exists (select 1 from inst.institutions x where x.id = '88abebeb-48f9-48fc-adb0-c5345d223470'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'a194f378-9839-4282-2831-929011dd5d67'::uuid, v_d, 'f68b4ec4-acdd-1bb4-7463-b5be64e02771'::uuid, '88abebeb-48f9-48fc-adb0-c5345d223470'::uuid, 'member_of', (v_today - 969), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:024:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'a194f378-9839-4282-2831-929011dd5d67'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '3c51a551-8a50-4951-9718-8719047e51a2'::uuid, v_d, 'ms', v_m[3], 'DEMO-521-MS-03', 'Demo Mandal Samakhya 03 (sample)', 'డెమో మండల సమాఖ్య 03 (నమూనా)', (v_today - 4710), 'active', 'demo', 'demo:521:inst:ms:03'
   where not exists (select 1 from inst.institutions x where x.id = '3c51a551-8a50-4951-9718-8719047e51a2'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '04d2a54e-56f4-ec1f-f745-cbc2d9b51171'::uuid, v_d, '30628a2f-1839-674b-03fe-641fc384d538'::uuid, '3c51a551-8a50-4951-9718-8719047e51a2'::uuid, 'member_of', (v_today - 4700), 'Sample data for demonstration', 'demo', 'demo:521:inst:ms:03:link'
   where not exists (select 1 from inst.institution_links x where x.id = '04d2a54e-56f4-ec1f-f745-cbc2d9b51171'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '2e3e7865-3176-d320-4a38-b5e57dccbf05'::uuid, v_d, '3c51a551-8a50-4951-9718-8719047e51a2'::uuid, 'macs', 'Sample registering authority (demo)', 'DEMO-REG-521-MS-03', (v_today - 4600), 'due', 'Sample data for demonstration', 'demo', 'demo:521:inst:ms:03:reg:macs'
   where not exists (select 1 from inst.registrations x where x.id = '2e3e7865-3176-d320-4a38-b5e57dccbf05'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '170255c7-8196-318f-2db5-6e77c924c26f'::uuid, v_d, 'vo', v_v[13], 'DEMO-521-VO-07', 'Demo VO 07 (sample)', 'డెమో గ్రామ సమాఖ్య 07 (నమూనా)', (v_today - 3760), 'active', 'demo', 'demo:521:inst:vo:07'
   where not exists (select 1 from inst.institutions x where x.id = '170255c7-8196-318f-2db5-6e77c924c26f'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'd02d8fd1-edbd-786d-f3b0-cf6bb0eb07ba'::uuid, v_d, '3c51a551-8a50-4951-9718-8719047e51a2'::uuid, '170255c7-8196-318f-2db5-6e77c924c26f'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:07:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'd02d8fd1-edbd-786d-f3b0-cf6bb0eb07ba'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '533822bf-8e64-7030-8c58-074e453445ac'::uuid, v_d, '170255c7-8196-318f-2db5-6e77c924c26f'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-521-VO-07', (v_today - 3700), 'compliant', 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:07:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = '533822bf-8e64-7030-8c58-074e453445ac'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '53ca226e-9038-7063-952b-9601aac6f8d7'::uuid, v_d, 'shg', v_v[13], 'DEMO-521-SHG-025', 'Demo SHG 025 (sample)', 'డెమో స్వయం సహాయక సంఘం 025 (నమూనా)', null, 'active', 'demo', 'demo:521:inst:shg:025'
   where not exists (select 1 from inst.institutions x where x.id = '53ca226e-9038-7063-952b-9601aac6f8d7'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '4fb27502-bfd1-61b6-f367-142fbbc4b6dd'::uuid, v_d, '170255c7-8196-318f-2db5-6e77c924c26f'::uuid, '53ca226e-9038-7063-952b-9601aac6f8d7'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:025:link'
   where not exists (select 1 from inst.institution_links x where x.id = '4fb27502-bfd1-61b6-f367-142fbbc4b6dd'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '81e8e9a8-d436-0d5f-3a00-2020e0081559'::uuid, v_d, '53ca226e-9038-7063-952b-9601aac6f8d7'::uuid, 14, (v_today - 35), 'C', 'weekly', true, 'demo', 'demo:521:inst:shg:025:details'
   where not exists (select 1 from inst.shg_details x where x.id = '81e8e9a8-d436-0d5f-3a00-2020e0081559'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'b7c6fcca-cdc1-1a62-c30b-0f95ee6c9f44'::uuid, v_d, 'shg', v_v[13], 'DEMO-521-SHG-026', 'Demo SHG 026 (sample)', 'డెమో స్వయం సహాయక సంఘం 026 (నమూనా)', (v_today - 1661), 'active', 'demo', 'demo:521:inst:shg:026'
   where not exists (select 1 from inst.institutions x where x.id = 'b7c6fcca-cdc1-1a62-c30b-0f95ee6c9f44'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ac40d6c4-1008-7b15-a104-33541d1a8e5d'::uuid, v_d, '170255c7-8196-318f-2db5-6e77c924c26f'::uuid, 'b7c6fcca-cdc1-1a62-c30b-0f95ee6c9f44'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:026:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ac40d6c4-1008-7b15-a104-33541d1a8e5d'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '2ba64b7b-0cad-defa-1305-5485945ea468'::uuid, v_d, 'b7c6fcca-cdc1-1a62-c30b-0f95ee6c9f44'::uuid, 14, (v_today - 47), 'A', 'monthly', true, 'demo', 'demo:521:inst:shg:026:details'
   where not exists (select 1 from inst.shg_details x where x.id = '2ba64b7b-0cad-defa-1305-5485945ea468'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'cde3e5db-c40b-cf69-77e0-bf300c3b0388'::uuid, v_d, 'shg', v_v[13], 'DEMO-521-SHG-027', 'Demo SHG 027 (sample)', 'డెమో స్వయం సహాయక సంఘం 027 (నమూనా)', (v_today - 1323), 'active', 'demo', 'demo:521:inst:shg:027'
   where not exists (select 1 from inst.institutions x where x.id = 'cde3e5db-c40b-cf69-77e0-bf300c3b0388'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '0aba4f15-43c9-62a8-4934-197ebe17a061'::uuid, v_d, '170255c7-8196-318f-2db5-6e77c924c26f'::uuid, 'cde3e5db-c40b-cf69-77e0-bf300c3b0388'::uuid, 'member_of', (v_today - 1323), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:027:link'
   where not exists (select 1 from inst.institution_links x where x.id = '0aba4f15-43c9-62a8-4934-197ebe17a061'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '93c7e2ac-7d20-2fcb-88b0-e8dbf55accf2'::uuid, v_d, 'cde3e5db-c40b-cf69-77e0-bf300c3b0388'::uuid, 15, (v_today - 57), 'B', 'weekly', false, 'demo', 'demo:521:inst:shg:027:details'
   where not exists (select 1 from inst.shg_details x where x.id = '93c7e2ac-7d20-2fcb-88b0-e8dbf55accf2'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '6a836ef0-defd-8384-5b6d-41604bc2261e'::uuid, v_d, 'shg', v_v[13], null, 'Demo SHG 028 (sample)', null, (v_today - 1019), 'active', 'demo', 'demo:521:inst:shg:028'
   where not exists (select 1 from inst.institutions x where x.id = '6a836ef0-defd-8384-5b6d-41604bc2261e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '5fee6fab-1e95-695f-c034-84b43070ac7c'::uuid, v_d, '170255c7-8196-318f-2db5-6e77c924c26f'::uuid, '6a836ef0-defd-8384-5b6d-41604bc2261e'::uuid, 'member_of', (v_today - 1019), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:028:link'
   where not exists (select 1 from inst.institution_links x where x.id = '5fee6fab-1e95-695f-c034-84b43070ac7c'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '8e632c94-83b7-d3cd-5ecc-3a20b2e11abd'::uuid, v_d, '6a836ef0-defd-8384-5b6d-41604bc2261e'::uuid, 15, (v_today - 51), 'A', 'weekly', false, 'demo', 'demo:521:inst:shg:028:details'
   where not exists (select 1 from inst.shg_details x where x.id = '8e632c94-83b7-d3cd-5ecc-3a20b2e11abd'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '7e8572e0-131d-e2e3-f83e-2ef3c59dee23'::uuid, v_d, 'vo', v_v[15], 'DEMO-521-VO-08', 'Demo VO 08 (sample)', 'డెమో గ్రామ సమాఖ్య 08 (నమూనా)', (v_today - 3740), 'active', 'demo', 'demo:521:inst:vo:08'
   where not exists (select 1 from inst.institutions x where x.id = '7e8572e0-131d-e2e3-f83e-2ef3c59dee23'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '360c03c5-0894-4dfa-a7d3-8d391f32ac12'::uuid, v_d, '3c51a551-8a50-4951-9718-8719047e51a2'::uuid, '7e8572e0-131d-e2e3-f83e-2ef3c59dee23'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:08:link'
   where not exists (select 1 from inst.institution_links x where x.id = '360c03c5-0894-4dfa-a7d3-8d391f32ac12'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '480eb556-5f5c-3078-60a4-85400d7ecae0'::uuid, v_d, 'shg', v_v[15], 'DEMO-521-SHG-029', 'Demo SHG 029 (sample)', 'డెమో స్వయం సహాయక సంఘం 029 (నమూనా)', (v_today - 1429), 'active', 'demo', 'demo:521:inst:shg:029'
   where not exists (select 1 from inst.institutions x where x.id = '480eb556-5f5c-3078-60a4-85400d7ecae0'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '3c14b03a-2416-47b7-0357-4228a04fcb44'::uuid, v_d, '7e8572e0-131d-e2e3-f83e-2ef3c59dee23'::uuid, '480eb556-5f5c-3078-60a4-85400d7ecae0'::uuid, 'member_of', (v_today - 1429), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:029:link'
   where not exists (select 1 from inst.institution_links x where x.id = '3c14b03a-2416-47b7-0357-4228a04fcb44'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '731a988c-0a5c-5411-f1e0-1d60071eb1d0'::uuid, v_d, '480eb556-5f5c-3078-60a4-85400d7ecae0'::uuid, 11, (v_today - 59), 'A', 'weekly', false, 'demo', 'demo:521:inst:shg:029:details'
   where not exists (select 1 from inst.shg_details x where x.id = '731a988c-0a5c-5411-f1e0-1d60071eb1d0'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'ced413ea-db6d-abb8-094f-300e3c1c187b'::uuid, v_d, 'shg', v_v[15], 'DEMO-521-SHG-030', 'Demo SHG 030 (sample)', 'డెమో స్వయం సహాయక సంఘం 030 (నమూనా)', null, 'active', 'demo', 'demo:521:inst:shg:030'
   where not exists (select 1 from inst.institutions x where x.id = 'ced413ea-db6d-abb8-094f-300e3c1c187b'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '3623cd6b-f835-c27d-fb8b-f50b4ed3c3c8'::uuid, v_d, '7e8572e0-131d-e2e3-f83e-2ef3c59dee23'::uuid, 'ced413ea-db6d-abb8-094f-300e3c1c187b'::uuid, 'member_of', (v_today - 697), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:030:link'
   where not exists (select 1 from inst.institution_links x where x.id = '3623cd6b-f835-c27d-fb8b-f50b4ed3c3c8'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '55adfa87-a732-6719-cea1-4335a7869b10'::uuid, v_d, 'shg', v_v[15], 'DEMO-521-SHG-031', 'Demo SHG 031 (sample)', 'డెమో స్వయం సహాయక సంఘం 031 (నమూనా)', (v_today - 1447), 'active', 'demo', 'demo:521:inst:shg:031'
   where not exists (select 1 from inst.institutions x where x.id = '55adfa87-a732-6719-cea1-4335a7869b10'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'af127724-4939-58a7-254c-5250dcab5997'::uuid, v_d, '7e8572e0-131d-e2e3-f83e-2ef3c59dee23'::uuid, '55adfa87-a732-6719-cea1-4335a7869b10'::uuid, 'member_of', (v_today - 1447), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:031:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'af127724-4939-58a7-254c-5250dcab5997'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '95cdb5fa-598d-4efb-e7ea-08c69d6b3a58'::uuid, v_d, '55adfa87-a732-6719-cea1-4335a7869b10'::uuid, 10, (v_today - 19), 'B', 'monthly', true, 'demo', 'demo:521:inst:shg:031:details'
   where not exists (select 1 from inst.shg_details x where x.id = '95cdb5fa-598d-4efb-e7ea-08c69d6b3a58'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'ad3c5d05-011a-56e1-ddf8-7bef9a191194'::uuid, v_d, 'shg', v_v[15], 'DEMO-521-SHG-032', 'Demo SHG 032 (sample)', null, (v_today - 3332), 'active', 'demo', 'demo:521:inst:shg:032'
   where not exists (select 1 from inst.institutions x where x.id = 'ad3c5d05-011a-56e1-ddf8-7bef9a191194'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '53132cfb-d9ae-39d1-e868-b2e9978fc3dd'::uuid, v_d, '7e8572e0-131d-e2e3-f83e-2ef3c59dee23'::uuid, 'ad3c5d05-011a-56e1-ddf8-7bef9a191194'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:032:link'
   where not exists (select 1 from inst.institution_links x where x.id = '53132cfb-d9ae-39d1-e868-b2e9978fc3dd'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'f184df2e-ffe2-4b47-a46c-b6d4502ba511'::uuid, v_d, 'ad3c5d05-011a-56e1-ddf8-7bef9a191194'::uuid, 12, (v_today - 57), 'A', 'monthly', true, 'demo', 'demo:521:inst:shg:032:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'f184df2e-ffe2-4b47-a46c-b6d4502ba511'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '46add588-3463-0eb7-da76-cb7f448d513b'::uuid, v_d, 'vo', v_v[17], 'DEMO-521-VO-09', 'Demo VO 09 (sample)', 'డెమో గ్రామ సమాఖ్య 09 (నమూనా)', (v_today - 3720), 'active', 'demo', 'demo:521:inst:vo:09'
   where not exists (select 1 from inst.institutions x where x.id = '46add588-3463-0eb7-da76-cb7f448d513b'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '8b60ba03-5771-8ba3-68a0-7b0c71bbcc8e'::uuid, v_d, '3c51a551-8a50-4951-9718-8719047e51a2'::uuid, '46add588-3463-0eb7-da76-cb7f448d513b'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:09:link'
   where not exists (select 1 from inst.institution_links x where x.id = '8b60ba03-5771-8ba3-68a0-7b0c71bbcc8e'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '3960c4e7-3f66-389d-6f23-510b9eb861c8'::uuid, v_d, '46add588-3463-0eb7-da76-cb7f448d513b'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-521-VO-09', (v_today - 3700), 'overdue', 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:09:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = '3960c4e7-3f66-389d-6f23-510b9eb861c8'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '4df3f134-d295-7f86-3dfe-ae87063b313a'::uuid, v_d, 'shg', v_v[17], 'DEMO-521-SHG-033', 'Demo SHG 033 (sample)', 'డెమో స్వయం సహాయక సంఘం 033 (నమూనా)', (v_today - 2401), 'active', 'demo', 'demo:521:inst:shg:033'
   where not exists (select 1 from inst.institutions x where x.id = '4df3f134-d295-7f86-3dfe-ae87063b313a'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ee2f48f1-1477-a880-bd36-4a14120ec7a5'::uuid, v_d, '46add588-3463-0eb7-da76-cb7f448d513b'::uuid, '4df3f134-d295-7f86-3dfe-ae87063b313a'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:033:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ee2f48f1-1477-a880-bd36-4a14120ec7a5'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'ad01ebb5-b64b-5f7e-9241-bd47716761e3'::uuid, v_d, '4df3f134-d295-7f86-3dfe-ae87063b313a'::uuid, 10, (v_today - 59), 'A', 'weekly', false, 'demo', 'demo:521:inst:shg:033:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'ad01ebb5-b64b-5f7e-9241-bd47716761e3'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '6ae61057-99f3-6c10-2ac1-09c697f6c42e'::uuid, v_d, 'shg', v_v[17], 'DEMO-521-SHG-034', 'Demo SHG 034 (sample)', 'డెమో స్వయం సహాయక సంఘం 034 (నమూనా)', (v_today - 2584), 'active', 'demo', 'demo:521:inst:shg:034'
   where not exists (select 1 from inst.institutions x where x.id = '6ae61057-99f3-6c10-2ac1-09c697f6c42e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'b31a0073-0c6c-ec3c-1585-b60067f1825e'::uuid, v_d, '46add588-3463-0eb7-da76-cb7f448d513b'::uuid, '6ae61057-99f3-6c10-2ac1-09c697f6c42e'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:034:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'b31a0073-0c6c-ec3c-1585-b60067f1825e'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '850ac202-ccbd-37b5-1fd3-075bb2c6df66'::uuid, v_d, '6ae61057-99f3-6c10-2ac1-09c697f6c42e'::uuid, 12, (v_today - 45), 'A', 'fortnightly', true, 'demo', 'demo:521:inst:shg:034:details'
   where not exists (select 1 from inst.shg_details x where x.id = '850ac202-ccbd-37b5-1fd3-075bb2c6df66'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '9733dd7c-c912-7a6c-6143-16bb1f27eeba'::uuid, v_d, 'shg', v_v[17], null, 'Demo SHG 035 (sample)', 'డెమో స్వయం సహాయక సంఘం 035 (నమూనా)', null, 'active', 'demo', 'demo:521:inst:shg:035'
   where not exists (select 1 from inst.institutions x where x.id = '9733dd7c-c912-7a6c-6143-16bb1f27eeba'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '89678670-4cb2-05dc-445a-e5cb27f2084a'::uuid, v_d, '46add588-3463-0eb7-da76-cb7f448d513b'::uuid, '9733dd7c-c912-7a6c-6143-16bb1f27eeba'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:035:link'
   where not exists (select 1 from inst.institution_links x where x.id = '89678670-4cb2-05dc-445a-e5cb27f2084a'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '1e67d67f-2986-c43a-bf27-ccedae1225ee'::uuid, v_d, '9733dd7c-c912-7a6c-6143-16bb1f27eeba'::uuid, 13, (v_today - 21), 'B', 'monthly', true, 'demo', 'demo:521:inst:shg:035:details'
   where not exists (select 1 from inst.shg_details x where x.id = '1e67d67f-2986-c43a-bf27-ccedae1225ee'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '6442b4f1-fcf4-f76a-cb47-4dca1f89bbc6'::uuid, v_d, 'shg', v_v[17], 'DEMO-521-SHG-036', 'Demo SHG 036 (sample)', null, (v_today - 3015), 'active', 'demo', 'demo:521:inst:shg:036'
   where not exists (select 1 from inst.institutions x where x.id = '6442b4f1-fcf4-f76a-cb47-4dca1f89bbc6'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '63174f93-6231-3c75-752f-0ca646becd63'::uuid, v_d, '46add588-3463-0eb7-da76-cb7f448d513b'::uuid, '6442b4f1-fcf4-f76a-cb47-4dca1f89bbc6'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:036:link'
   where not exists (select 1 from inst.institution_links x where x.id = '63174f93-6231-3c75-752f-0ca646becd63'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '420c17e5-1fd2-21d0-acb6-867a7eba7705'::uuid, v_d, 'ms', v_m[4], 'DEMO-521-MS-04', 'Demo Mandal Samakhya 04 (sample)', 'డెమో మండల సమాఖ్య 04 (నమూనా)', (v_today - 4680), 'active', 'demo', 'demo:521:inst:ms:04'
   where not exists (select 1 from inst.institutions x where x.id = '420c17e5-1fd2-21d0-acb6-867a7eba7705'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'f121dd6c-86da-a58f-5f99-7f865f721955'::uuid, v_d, '30628a2f-1839-674b-03fe-641fc384d538'::uuid, '420c17e5-1fd2-21d0-acb6-867a7eba7705'::uuid, 'member_of', (v_today - 4700), 'Sample data for demonstration', 'demo', 'demo:521:inst:ms:04:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'f121dd6c-86da-a58f-5f99-7f865f721955'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '7bd9fd74-1b6d-4d57-c4da-f678a0fba220'::uuid, v_d, '420c17e5-1fd2-21d0-acb6-867a7eba7705'::uuid, 'macs', 'Sample registering authority (demo)', 'DEMO-REG-521-MS-04', (v_today - 4600), 'compliant', 'Sample data for demonstration', 'demo', 'demo:521:inst:ms:04:reg:macs'
   where not exists (select 1 from inst.registrations x where x.id = '7bd9fd74-1b6d-4d57-c4da-f678a0fba220'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '2e931163-1aa4-79ab-48e6-3dc0e29d3684'::uuid, v_d, 'vo', v_v[19], 'DEMO-521-VO-10', 'Demo VO 10 (sample)', 'డెమో గ్రామ సమాఖ్య 10 (నమూనా)', (v_today - 3700), 'active', 'demo', 'demo:521:inst:vo:10'
   where not exists (select 1 from inst.institutions x where x.id = '2e931163-1aa4-79ab-48e6-3dc0e29d3684'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '81d926be-2bbd-4171-c2dc-9a572ee404fc'::uuid, v_d, '420c17e5-1fd2-21d0-acb6-867a7eba7705'::uuid, '2e931163-1aa4-79ab-48e6-3dc0e29d3684'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:10:link'
   where not exists (select 1 from inst.institution_links x where x.id = '81d926be-2bbd-4171-c2dc-9a572ee404fc'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '1332c6fb-c833-459d-0ecc-ba3e49cee3fb'::uuid, v_d, 'shg', v_v[19], 'DEMO-521-SHG-037', 'Demo SHG 037 (sample)', 'డెమో స్వయం సహాయక సంఘం 037 (నమూనా)', (v_today - 453), 'active', 'demo', 'demo:521:inst:shg:037'
   where not exists (select 1 from inst.institutions x where x.id = '1332c6fb-c833-459d-0ecc-ba3e49cee3fb'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '303ab801-a2c5-25fa-e6ad-13a3a4d6ef3a'::uuid, v_d, '2e931163-1aa4-79ab-48e6-3dc0e29d3684'::uuid, '1332c6fb-c833-459d-0ecc-ba3e49cee3fb'::uuid, 'member_of', (v_today - 453), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:037:link'
   where not exists (select 1 from inst.institution_links x where x.id = '303ab801-a2c5-25fa-e6ad-13a3a4d6ef3a'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '22dba01a-a99d-78b9-0e2f-221828170a6b'::uuid, v_d, '1332c6fb-c833-459d-0ecc-ba3e49cee3fb'::uuid, 14, (v_today - 21), 'A', 'monthly', true, 'demo', 'demo:521:inst:shg:037:details'
   where not exists (select 1 from inst.shg_details x where x.id = '22dba01a-a99d-78b9-0e2f-221828170a6b'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'fc2408e9-78ca-4c7e-142f-dea5557df660'::uuid, v_d, 'shg', v_v[19], 'DEMO-521-SHG-038', 'Demo SHG 038 (sample)', 'డెమో స్వయం సహాయక సంఘం 038 (నమూనా)', (v_today - 1075), 'active', 'demo', 'demo:521:inst:shg:038'
   where not exists (select 1 from inst.institutions x where x.id = 'fc2408e9-78ca-4c7e-142f-dea5557df660'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '39579be0-0f56-6721-42bf-9da4dd9a4181'::uuid, v_d, '2e931163-1aa4-79ab-48e6-3dc0e29d3684'::uuid, 'fc2408e9-78ca-4c7e-142f-dea5557df660'::uuid, 'member_of', (v_today - 1075), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:038:link'
   where not exists (select 1 from inst.institution_links x where x.id = '39579be0-0f56-6721-42bf-9da4dd9a4181'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '86f674eb-8ed4-84de-d453-2d027da3433b'::uuid, v_d, 'fc2408e9-78ca-4c7e-142f-dea5557df660'::uuid, 11, (v_today - 46), 'C', 'fortnightly', true, 'demo', 'demo:521:inst:shg:038:details'
   where not exists (select 1 from inst.shg_details x where x.id = '86f674eb-8ed4-84de-d453-2d027da3433b'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '87d3126f-5cea-ed34-b401-93323bb0fe7d'::uuid, v_d, 'shg', v_v[19], 'DEMO-521-SHG-039', 'Demo SHG 039 (sample)', 'డెమో స్వయం సహాయక సంఘం 039 (నమూనా)', (v_today - 656), 'active', 'demo', 'demo:521:inst:shg:039'
   where not exists (select 1 from inst.institutions x where x.id = '87d3126f-5cea-ed34-b401-93323bb0fe7d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'bd88ac9f-75d3-6176-71ee-1cedb5a4f4ee'::uuid, v_d, '2e931163-1aa4-79ab-48e6-3dc0e29d3684'::uuid, '87d3126f-5cea-ed34-b401-93323bb0fe7d'::uuid, 'member_of', (v_today - 656), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:039:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'bd88ac9f-75d3-6176-71ee-1cedb5a4f4ee'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'de5adb6b-47ab-f42c-0754-5fb30416c166'::uuid, v_d, '87d3126f-5cea-ed34-b401-93323bb0fe7d'::uuid, 11, (v_today - 55), 'C', 'monthly', false, 'demo', 'demo:521:inst:shg:039:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'de5adb6b-47ab-f42c-0754-5fb30416c166'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '85877b6d-0cfd-cf57-7ad8-90f5f3c7b37f'::uuid, v_d, 'shg', v_v[19], 'DEMO-521-SHG-040', 'Demo SHG 040 (sample)', null, null, 'active', 'demo', 'demo:521:inst:shg:040'
   where not exists (select 1 from inst.institutions x where x.id = '85877b6d-0cfd-cf57-7ad8-90f5f3c7b37f'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ab451aef-e4ed-e09b-e6f5-c6ac7405fe13'::uuid, v_d, '2e931163-1aa4-79ab-48e6-3dc0e29d3684'::uuid, '85877b6d-0cfd-cf57-7ad8-90f5f3c7b37f'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:040:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ab451aef-e4ed-e09b-e6f5-c6ac7405fe13'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'deeb657a-53bd-25a2-ec67-c311482f1be0'::uuid, v_d, '85877b6d-0cfd-cf57-7ad8-90f5f3c7b37f'::uuid, 13, (v_today - 60), 'B', 'monthly', true, 'demo', 'demo:521:inst:shg:040:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'deeb657a-53bd-25a2-ec67-c311482f1be0'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '9e8299b7-ad60-cc3f-b595-cb1255a720de'::uuid, v_d, 'vo', v_v[21], 'DEMO-521-VO-11', 'Demo VO 11 (sample)', 'డెమో గ్రామ సమాఖ్య 11 (నమూనా)', (v_today - 3680), 'active', 'demo', 'demo:521:inst:vo:11'
   where not exists (select 1 from inst.institutions x where x.id = '9e8299b7-ad60-cc3f-b595-cb1255a720de'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '9ec57388-6320-f82a-f07d-6176a7361ce0'::uuid, v_d, '420c17e5-1fd2-21d0-acb6-867a7eba7705'::uuid, '9e8299b7-ad60-cc3f-b595-cb1255a720de'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:11:link'
   where not exists (select 1 from inst.institution_links x where x.id = '9ec57388-6320-f82a-f07d-6176a7361ce0'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '5a2cd77d-9d8e-a305-aa4e-073ce728f428'::uuid, v_d, '9e8299b7-ad60-cc3f-b595-cb1255a720de'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-521-VO-11', (v_today - 3700), 'compliant', 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:11:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = '5a2cd77d-9d8e-a305-aa4e-073ce728f428'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '5b571fdf-2373-9947-75d4-15583de6a819'::uuid, v_d, 'shg', v_v[21], 'DEMO-521-SHG-041', 'Demo SHG 041 (sample)', 'డెమో స్వయం సహాయక సంఘం 041 (నమూనా)', (v_today - 843), 'active', 'demo', 'demo:521:inst:shg:041'
   where not exists (select 1 from inst.institutions x where x.id = '5b571fdf-2373-9947-75d4-15583de6a819'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '3d5e6c8c-bbc3-e044-4012-51ee18b0ee95'::uuid, v_d, '9e8299b7-ad60-cc3f-b595-cb1255a720de'::uuid, '5b571fdf-2373-9947-75d4-15583de6a819'::uuid, 'member_of', (v_today - 843), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:041:link'
   where not exists (select 1 from inst.institution_links x where x.id = '3d5e6c8c-bbc3-e044-4012-51ee18b0ee95'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '53f88382-c6ba-86be-2c68-bd5a7f2fe1b8'::uuid, v_d, '5b571fdf-2373-9947-75d4-15583de6a819'::uuid, 12, (v_today - 56), 'C', 'weekly', true, 'demo', 'demo:521:inst:shg:041:details'
   where not exists (select 1 from inst.shg_details x where x.id = '53f88382-c6ba-86be-2c68-bd5a7f2fe1b8'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'f7b1836a-d0e7-b903-251c-657de80aaa5e'::uuid, v_d, 'shg', v_v[21], null, 'Demo SHG 042 (sample)', 'డెమో స్వయం సహాయక సంఘం 042 (నమూనా)', (v_today - 649), 'active', 'demo', 'demo:521:inst:shg:042'
   where not exists (select 1 from inst.institutions x where x.id = 'f7b1836a-d0e7-b903-251c-657de80aaa5e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '7bca14d0-c0b9-6fc2-8b57-b2df2f6dbf16'::uuid, v_d, '9e8299b7-ad60-cc3f-b595-cb1255a720de'::uuid, 'f7b1836a-d0e7-b903-251c-657de80aaa5e'::uuid, 'member_of', (v_today - 649), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:042:link'
   where not exists (select 1 from inst.institution_links x where x.id = '7bca14d0-c0b9-6fc2-8b57-b2df2f6dbf16'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '1f9966d0-c0a1-69f1-ce4d-7af99b7a387b'::uuid, v_d, 'shg', v_v[21], 'DEMO-521-SHG-043', 'Demo SHG 043 (sample)', 'డెమో స్వయం సహాయక సంఘం 043 (నమూనా)', (v_today - 2881), 'active', 'demo', 'demo:521:inst:shg:043'
   where not exists (select 1 from inst.institutions x where x.id = '1f9966d0-c0a1-69f1-ce4d-7af99b7a387b'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '0a9b03ad-5715-49e7-4d66-a14a16d7c319'::uuid, v_d, '9e8299b7-ad60-cc3f-b595-cb1255a720de'::uuid, '1f9966d0-c0a1-69f1-ce4d-7af99b7a387b'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:043:link'
   where not exists (select 1 from inst.institution_links x where x.id = '0a9b03ad-5715-49e7-4d66-a14a16d7c319'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '181a3cbc-2916-59f7-5b2b-6f5bdce30f57'::uuid, v_d, '1f9966d0-c0a1-69f1-ce4d-7af99b7a387b'::uuid, 12, (v_today - 24), 'C', 'monthly', false, 'demo', 'demo:521:inst:shg:043:details'
   where not exists (select 1 from inst.shg_details x where x.id = '181a3cbc-2916-59f7-5b2b-6f5bdce30f57'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'fc50d9d6-ae01-931b-4d22-c9c6a83d765a'::uuid, v_d, 'shg', v_v[21], 'DEMO-521-SHG-044', 'Demo SHG 044 (sample)', null, (v_today - 2004), 'active', 'demo', 'demo:521:inst:shg:044'
   where not exists (select 1 from inst.institutions x where x.id = 'fc50d9d6-ae01-931b-4d22-c9c6a83d765a'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '182643c8-5d19-f22b-3a51-bcab7149b62c'::uuid, v_d, '9e8299b7-ad60-cc3f-b595-cb1255a720de'::uuid, 'fc50d9d6-ae01-931b-4d22-c9c6a83d765a'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:044:link'
   where not exists (select 1 from inst.institution_links x where x.id = '182643c8-5d19-f22b-3a51-bcab7149b62c'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'c112d8e2-cb4f-c112-f896-77ad3af952b7'::uuid, v_d, 'fc50d9d6-ae01-931b-4d22-c9c6a83d765a'::uuid, 15, (v_today - 36), 'B', 'weekly', true, 'demo', 'demo:521:inst:shg:044:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'c112d8e2-cb4f-c112-f896-77ad3af952b7'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '7ad332fa-6f1a-55b4-6957-4f4fadd560d7'::uuid, v_d, 'vo', v_v[23], 'DEMO-521-VO-12', 'Demo VO 12 (sample)', 'డెమో గ్రామ సమాఖ్య 12 (నమూనా)', (v_today - 3660), 'active', 'demo', 'demo:521:inst:vo:12'
   where not exists (select 1 from inst.institutions x where x.id = '7ad332fa-6f1a-55b4-6957-4f4fadd560d7'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'beeed13c-9047-66df-594f-37ef394c684a'::uuid, v_d, '420c17e5-1fd2-21d0-acb6-867a7eba7705'::uuid, '7ad332fa-6f1a-55b4-6957-4f4fadd560d7'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:521:inst:vo:12:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'beeed13c-9047-66df-594f-37ef394c684a'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '12b680c0-4d4b-7783-2484-8214b1ca4515'::uuid, v_d, 'shg', v_v[23], 'DEMO-521-SHG-045', 'Demo SHG 045 (sample)', 'డెమో స్వయం సహాయక సంఘం 045 (నమూనా)', null, 'active', 'demo', 'demo:521:inst:shg:045'
   where not exists (select 1 from inst.institutions x where x.id = '12b680c0-4d4b-7783-2484-8214b1ca4515'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ccb23e53-10c1-4b6a-ef78-872bc1cb4cfb'::uuid, v_d, '7ad332fa-6f1a-55b4-6957-4f4fadd560d7'::uuid, '12b680c0-4d4b-7783-2484-8214b1ca4515'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:045:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ccb23e53-10c1-4b6a-ef78-872bc1cb4cfb'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'e1e6ae55-7029-4619-dc78-fe5e076a52c5'::uuid, v_d, '12b680c0-4d4b-7783-2484-8214b1ca4515'::uuid, 15, (v_today - 54), 'B', 'fortnightly', true, 'demo', 'demo:521:inst:shg:045:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'e1e6ae55-7029-4619-dc78-fe5e076a52c5'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '50d7f1ac-3bf1-0178-afd5-aa3c93d96946'::uuid, v_d, 'shg', v_v[23], 'DEMO-521-SHG-046', 'Demo SHG 046 (sample)', 'డెమో స్వయం సహాయక సంఘం 046 (నమూనా)', (v_today - 2485), 'active', 'demo', 'demo:521:inst:shg:046'
   where not exists (select 1 from inst.institutions x where x.id = '50d7f1ac-3bf1-0178-afd5-aa3c93d96946'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '6310972b-255f-cf11-b034-d5c28ae8f5c3'::uuid, v_d, '7ad332fa-6f1a-55b4-6957-4f4fadd560d7'::uuid, '50d7f1ac-3bf1-0178-afd5-aa3c93d96946'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:046:link'
   where not exists (select 1 from inst.institution_links x where x.id = '6310972b-255f-cf11-b034-d5c28ae8f5c3'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'a25372d5-2219-fc72-fbd2-7cad0a7a7dbc'::uuid, v_d, '50d7f1ac-3bf1-0178-afd5-aa3c93d96946'::uuid, 13, (v_today - 37), 'A', 'fortnightly', true, 'demo', 'demo:521:inst:shg:046:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'a25372d5-2219-fc72-fbd2-7cad0a7a7dbc'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'a5f2dbb8-31fd-b9bd-c1d9-d2c9de678885'::uuid, v_d, 'shg', v_v[23], 'DEMO-521-SHG-047', 'Demo SHG 047 (sample)', 'డెమో స్వయం సహాయక సంఘం 047 (నమూనా)', (v_today - 1377), 'active', 'demo', 'demo:521:inst:shg:047'
   where not exists (select 1 from inst.institutions x where x.id = 'a5f2dbb8-31fd-b9bd-c1d9-d2c9de678885'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '8d1c31b4-5761-853e-a261-31909227bfec'::uuid, v_d, '7ad332fa-6f1a-55b4-6957-4f4fadd560d7'::uuid, 'a5f2dbb8-31fd-b9bd-c1d9-d2c9de678885'::uuid, 'member_of', (v_today - 1377), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:047:link'
   where not exists (select 1 from inst.institution_links x where x.id = '8d1c31b4-5761-853e-a261-31909227bfec'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '7713800a-90db-e612-084a-d59bbf270d40'::uuid, v_d, 'a5f2dbb8-31fd-b9bd-c1d9-d2c9de678885'::uuid, 15, (v_today - 22), 'A', 'weekly', true, 'demo', 'demo:521:inst:shg:047:details'
   where not exists (select 1 from inst.shg_details x where x.id = '7713800a-90db-e612-084a-d59bbf270d40'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'a365cd2e-4a78-39f6-9c81-97f5ad1fe720'::uuid, v_d, 'shg', v_v[23], 'DEMO-521-SHG-048', 'Demo SHG 048 (sample)', null, (v_today - 2143), 'active', 'demo', 'demo:521:inst:shg:048'
   where not exists (select 1 from inst.institutions x where x.id = 'a365cd2e-4a78-39f6-9c81-97f5ad1fe720'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'f243e747-2718-8331-7c53-251d0d1d001c'::uuid, v_d, '7ad332fa-6f1a-55b4-6957-4f4fadd560d7'::uuid, 'a365cd2e-4a78-39f6-9c81-97f5ad1fe720'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:shg:048:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'f243e747-2718-8331-7c53-251d0d1d001c'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid, v_d, 'fpo', v_m[1], 'DEMO-521-FPO-01', 'Demo FPO 01 — sample', 'డెమో రైతు ఉత్పత్తిదారుల సంస్థ 01 (నమూనా)', (v_today - 1600), 'active', 'demo', 'demo:521:inst:fpo:01'
   where not exists (select 1 from inst.institutions x where x.id = 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'd7636b25-41e8-fbec-8b73-214e1b92c2f4'::uuid, v_d, '3480878e-a600-f6eb-c3bf-55360d5543de'::uuid, 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid, 'promoted_by', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:521:inst:fpo:01:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'd7636b25-41e8-fbec-8b73-214e1b92c2f4'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '31dfcbd5-e58b-4d9b-0021-87c5a7837814'::uuid, v_d, 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid, 'companies_act_pc', 'Sample registering authority (demo)', 'DEMO-REG-521-FPO-01', (v_today - 1450), 'compliant', 'Sample data for demonstration', 'demo', 'demo:521:inst:fpo:01:reg:company'
   where not exists (select 1 from inst.registrations x where x.id = '31dfcbd5-e58b-4d9b-0021-87c5a7837814'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '08ec1058-6c8d-d672-8a12-94f9a9cca6fd'::uuid, v_d, 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid, 'gst', 'Sample tax authority (demo)', 'DEMO-GST-521-FPO-01', (v_today - 1300), 'compliant', 'Sample data for demonstration', 'demo', 'demo:521:inst:fpo:01:reg:gst'
   where not exists (select 1 from inst.registrations x where x.id = '08ec1058-6c8d-d672-8a12-94f9a9cca6fd'::uuid);
  insert into inst.fpo_details (id, district_id, institution_id, legal_form, shareholders_count, women_shareholders_count, shareholders_as_of, share_capital_inr, commodities, ceo_in_place, turnover_inr, turnover_fy, source_system, source_record_id)
  select 'dd556b89-9e59-29ae-b42a-013f44e46546'::uuid, v_d, 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid, 'producer_company', 655, 464, (v_today - 30), 655000, array['Sample millets (demo)', 'Sample pulses (demo)']::text[], true, 4000000, proj.financial_year_of(v_today - 365), 'demo', 'demo:521:inst:fpo:01:details'
   where not exists (select 1 from inst.fpo_details x where x.id = 'dd556b89-9e59-29ae-b42a-013f44e46546'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '3ed842cd-ad40-7e1e-b257-21cf27797f04'::uuid, v_d, 'fpg', v_v[2], null, 'Demo FPG 01 (sample)', 'డెమో రైతు ఉత్పత్తిదారుల బృందం 01 (నమూనా)', (v_today - 1110), 'active', 'demo', 'demo:521:inst:fpg:01'
   where not exists (select 1 from inst.institutions x where x.id = '3ed842cd-ad40-7e1e-b257-21cf27797f04'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '8d158679-7019-6ad5-f30c-0b09a9c3641c'::uuid, v_d, 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid, '3ed842cd-ad40-7e1e-b257-21cf27797f04'::uuid, 'member_of', (v_today - 1010), 'Sample data for demonstration', 'demo', 'demo:521:inst:fpg:01:link'
   where not exists (select 1 from inst.institution_links x where x.id = '8d158679-7019-6ad5-f30c-0b09a9c3641c'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '57c528a5-c7cb-f64e-296d-e32b462ab3ef'::uuid, v_d, 'fpg', v_v[3], null, 'Demo FPG 02 (sample)', 'డెమో రైతు ఉత్పత్తిదారుల బృందం 02 (నమూనా)', (v_today - 1020), 'active', 'demo', 'demo:521:inst:fpg:02'
   where not exists (select 1 from inst.institutions x where x.id = '57c528a5-c7cb-f64e-296d-e32b462ab3ef'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '8ff5709a-7ce4-9355-7c60-6b431c45bf7b'::uuid, v_d, 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid, '57c528a5-c7cb-f64e-296d-e32b462ab3ef'::uuid, 'member_of', (v_today - 920), 'Sample data for demonstration', 'demo', 'demo:521:inst:fpg:02:link'
   where not exists (select 1 from inst.institution_links x where x.id = '8ff5709a-7ce4-9355-7c60-6b431c45bf7b'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '3cc65c4a-ed29-0d9b-663e-af547dea16b8'::uuid, v_d, 'fpo', v_m[2], 'DEMO-521-FPO-02', 'Demo FPO 02 — sample', 'డెమో రైతు ఉత్పత్తిదారుల సంస్థ 02 (నమూనా)', (v_today - 1400), 'active', 'demo', 'demo:521:inst:fpo:02'
   where not exists (select 1 from inst.institutions x where x.id = '3cc65c4a-ed29-0d9b-663e-af547dea16b8'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'fcbce54f-f411-b056-4cc6-2bf4aec89f51'::uuid, v_d, 'c5ccb608-7b33-04e9-4158-cd2728e26212'::uuid, '3cc65c4a-ed29-0d9b-663e-af547dea16b8'::uuid, 'promoted_by', (v_today - 1300), 'Sample data for demonstration', 'demo', 'demo:521:inst:fpo:02:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'fcbce54f-f411-b056-4cc6-2bf4aec89f51'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select 'aec5cbcb-c1f6-2551-f5dc-cfd7205c0583'::uuid, v_d, '3cc65c4a-ed29-0d9b-663e-af547dea16b8'::uuid, 'companies_act_pc', 'Sample registering authority (demo)', 'DEMO-REG-521-FPO-02', (v_today - 1250), 'compliant', 'Sample data for demonstration', 'demo', 'demo:521:inst:fpo:02:reg:company'
   where not exists (select 1 from inst.registrations x where x.id = 'aec5cbcb-c1f6-2551-f5dc-cfd7205c0583'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '3b25441f-ada0-4f4f-f9e9-87a587073f9c'::uuid, v_d, '3cc65c4a-ed29-0d9b-663e-af547dea16b8'::uuid, 'gst', 'Sample tax authority (demo)', 'DEMO-GST-521-FPO-02', (v_today - 1100), 'due', 'Sample data for demonstration', 'demo', 'demo:521:inst:fpo:02:reg:gst'
   where not exists (select 1 from inst.registrations x where x.id = '3b25441f-ada0-4f4f-f9e9-87a587073f9c'::uuid);
  insert into inst.fpo_details (id, district_id, institution_id, legal_form, shareholders_count, women_shareholders_count, shareholders_as_of, share_capital_inr, commodities, ceo_in_place, turnover_inr, turnover_fy, source_system, source_record_id)
  select '85607b66-8d20-a8ab-05b9-96e8f0d1820f'::uuid, v_d, '3cc65c4a-ed29-0d9b-663e-af547dea16b8'::uuid, 'producer_company', 610, 539, (v_today - 30), 610000, array['Sample turmeric (demo)', 'Sample vegetables (demo)']::text[], false, 6900000, proj.financial_year_of(v_today - 365), 'demo', 'demo:521:inst:fpo:02:details'
   where not exists (select 1 from inst.fpo_details x where x.id = '85607b66-8d20-a8ab-05b9-96e8f0d1820f'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '353eb530-6deb-285d-02f4-d0be1f93e7d3'::uuid, v_d, 'fpg', v_v[8], null, 'Demo FPG 03 (sample)', 'డెమో రైతు ఉత్పత్తిదారుల బృందం 03 (నమూనా)', (v_today - 1110), 'active', 'demo', 'demo:521:inst:fpg:03'
   where not exists (select 1 from inst.institutions x where x.id = '353eb530-6deb-285d-02f4-d0be1f93e7d3'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ba401371-c37a-9a44-174b-57e9983599ad'::uuid, v_d, '3cc65c4a-ed29-0d9b-663e-af547dea16b8'::uuid, '353eb530-6deb-285d-02f4-d0be1f93e7d3'::uuid, 'member_of', (v_today - 1010), 'Sample data for demonstration', 'demo', 'demo:521:inst:fpg:03:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ba401371-c37a-9a44-174b-57e9983599ad'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'd30bbd31-3e56-be74-8e1e-216e7dffae6d'::uuid, v_d, 'fpg', v_v[9], null, 'Demo FPG 04 (sample)', 'డెమో రైతు ఉత్పత్తిదారుల బృందం 04 (నమూనా)', (v_today - 1020), 'active', 'demo', 'demo:521:inst:fpg:04'
   where not exists (select 1 from inst.institutions x where x.id = 'd30bbd31-3e56-be74-8e1e-216e7dffae6d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ce9d5498-30aa-17bc-3c01-8063bcce13a8'::uuid, v_d, '3cc65c4a-ed29-0d9b-663e-af547dea16b8'::uuid, 'd30bbd31-3e56-be74-8e1e-216e7dffae6d'::uuid, 'member_of', (v_today - 920), 'Sample data for demonstration', 'demo', 'demo:521:inst:fpg:04:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ce9d5498-30aa-17bc-3c01-8063bcce13a8'::uuid);

  -- Verify a share of the records (no data change in the same step, as the trust guard requires).
  update inst.registrations set trust_level = 'verified' where institution_id in ('30628a2f-1839-674b-03fe-641fc384d538'::uuid, '3480878e-a600-f6eb-c3bf-55360d5543de'::uuid, 'c5ccb608-7b33-04e9-4158-cd2728e26212'::uuid, 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid, '64ebbf31-3025-cc26-dde7-2f624d15c26d'::uuid, 'bf63e15d-8257-7893-99c3-452bc23ef8b3'::uuid, 'b1f16129-6dc5-7af0-8d50-4ce9191146be'::uuid, '170255c7-8196-318f-2db5-6e77c924c26f'::uuid, '46add588-3463-0eb7-da76-cb7f448d513b'::uuid, '9e8299b7-ad60-cc3f-b595-cb1255a720de'::uuid, 'd6a9f0c1-4938-9554-399c-184b105037b4'::uuid, '16a760a6-e796-507c-6c94-6b876dcefab1'::uuid, '340d09e3-9897-dfa3-97a1-4966f68635ba'::uuid, '8162e31f-124b-9574-8a71-399c9bf22071'::uuid, 'b4a8be7d-9260-129d-25a4-d6d909345a44'::uuid, '1bf110f3-86b1-8e14-1ca1-a87b8cd1e510'::uuid, '33eb1419-eb4c-821e-d222-f3e86fe77744'::uuid, '88abebeb-48f9-48fc-adb0-c5345d223470'::uuid, 'cde3e5db-c40b-cf69-77e0-bf300c3b0388'::uuid, 'ced413ea-db6d-abb8-094f-300e3c1c187b'::uuid, '4df3f134-d295-7f86-3dfe-ae87063b313a'::uuid, '6442b4f1-fcf4-f76a-cb47-4dca1f89bbc6'::uuid, '87d3126f-5cea-ed34-b401-93323bb0fe7d'::uuid, 'f7b1836a-d0e7-b903-251c-657de80aaa5e'::uuid, '12b680c0-4d4b-7783-2484-8214b1ca4515'::uuid, 'a365cd2e-4a78-39f6-9c81-97f5ad1fe720'::uuid) and source_system = 'demo' and trust_level = 'reported';
  update inst.shg_details set trust_level = 'verified' where institution_id in ('30628a2f-1839-674b-03fe-641fc384d538'::uuid, '3480878e-a600-f6eb-c3bf-55360d5543de'::uuid, 'c5ccb608-7b33-04e9-4158-cd2728e26212'::uuid, 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid, '64ebbf31-3025-cc26-dde7-2f624d15c26d'::uuid, 'bf63e15d-8257-7893-99c3-452bc23ef8b3'::uuid, 'b1f16129-6dc5-7af0-8d50-4ce9191146be'::uuid, '170255c7-8196-318f-2db5-6e77c924c26f'::uuid, '46add588-3463-0eb7-da76-cb7f448d513b'::uuid, '9e8299b7-ad60-cc3f-b595-cb1255a720de'::uuid, 'd6a9f0c1-4938-9554-399c-184b105037b4'::uuid, '16a760a6-e796-507c-6c94-6b876dcefab1'::uuid, '340d09e3-9897-dfa3-97a1-4966f68635ba'::uuid, '8162e31f-124b-9574-8a71-399c9bf22071'::uuid, 'b4a8be7d-9260-129d-25a4-d6d909345a44'::uuid, '1bf110f3-86b1-8e14-1ca1-a87b8cd1e510'::uuid, '33eb1419-eb4c-821e-d222-f3e86fe77744'::uuid, '88abebeb-48f9-48fc-adb0-c5345d223470'::uuid, 'cde3e5db-c40b-cf69-77e0-bf300c3b0388'::uuid, 'ced413ea-db6d-abb8-094f-300e3c1c187b'::uuid, '4df3f134-d295-7f86-3dfe-ae87063b313a'::uuid, '6442b4f1-fcf4-f76a-cb47-4dca1f89bbc6'::uuid, '87d3126f-5cea-ed34-b401-93323bb0fe7d'::uuid, 'f7b1836a-d0e7-b903-251c-657de80aaa5e'::uuid, '12b680c0-4d4b-7783-2484-8214b1ca4515'::uuid, 'a365cd2e-4a78-39f6-9c81-97f5ad1fe720'::uuid) and source_system = 'demo' and trust_level = 'reported';
  update inst.fpo_details set trust_level = 'verified' where institution_id in ('30628a2f-1839-674b-03fe-641fc384d538'::uuid, '3480878e-a600-f6eb-c3bf-55360d5543de'::uuid, 'c5ccb608-7b33-04e9-4158-cd2728e26212'::uuid, 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid, '64ebbf31-3025-cc26-dde7-2f624d15c26d'::uuid, 'bf63e15d-8257-7893-99c3-452bc23ef8b3'::uuid, 'b1f16129-6dc5-7af0-8d50-4ce9191146be'::uuid, '170255c7-8196-318f-2db5-6e77c924c26f'::uuid, '46add588-3463-0eb7-da76-cb7f448d513b'::uuid, '9e8299b7-ad60-cc3f-b595-cb1255a720de'::uuid, 'd6a9f0c1-4938-9554-399c-184b105037b4'::uuid, '16a760a6-e796-507c-6c94-6b876dcefab1'::uuid, '340d09e3-9897-dfa3-97a1-4966f68635ba'::uuid, '8162e31f-124b-9574-8a71-399c9bf22071'::uuid, 'b4a8be7d-9260-129d-25a4-d6d909345a44'::uuid, '1bf110f3-86b1-8e14-1ca1-a87b8cd1e510'::uuid, '33eb1419-eb4c-821e-d222-f3e86fe77744'::uuid, '88abebeb-48f9-48fc-adb0-c5345d223470'::uuid, 'cde3e5db-c40b-cf69-77e0-bf300c3b0388'::uuid, 'ced413ea-db6d-abb8-094f-300e3c1c187b'::uuid, '4df3f134-d295-7f86-3dfe-ae87063b313a'::uuid, '6442b4f1-fcf4-f76a-cb47-4dca1f89bbc6'::uuid, '87d3126f-5cea-ed34-b401-93323bb0fe7d'::uuid, 'f7b1836a-d0e7-b903-251c-657de80aaa5e'::uuid, '12b680c0-4d4b-7783-2484-8214b1ca4515'::uuid, 'a365cd2e-4a78-39f6-9c81-97f5ad1fe720'::uuid) and source_system = 'demo' and trust_level = 'reported';
  update inst.institutions set trust_level = 'verified' where id in ('30628a2f-1839-674b-03fe-641fc384d538'::uuid, '3480878e-a600-f6eb-c3bf-55360d5543de'::uuid, 'c5ccb608-7b33-04e9-4158-cd2728e26212'::uuid, 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid, '64ebbf31-3025-cc26-dde7-2f624d15c26d'::uuid, 'bf63e15d-8257-7893-99c3-452bc23ef8b3'::uuid, 'b1f16129-6dc5-7af0-8d50-4ce9191146be'::uuid, '170255c7-8196-318f-2db5-6e77c924c26f'::uuid, '46add588-3463-0eb7-da76-cb7f448d513b'::uuid, '9e8299b7-ad60-cc3f-b595-cb1255a720de'::uuid, 'd6a9f0c1-4938-9554-399c-184b105037b4'::uuid, '16a760a6-e796-507c-6c94-6b876dcefab1'::uuid, '340d09e3-9897-dfa3-97a1-4966f68635ba'::uuid, '8162e31f-124b-9574-8a71-399c9bf22071'::uuid, 'b4a8be7d-9260-129d-25a4-d6d909345a44'::uuid, '1bf110f3-86b1-8e14-1ca1-a87b8cd1e510'::uuid, '33eb1419-eb4c-821e-d222-f3e86fe77744'::uuid, '88abebeb-48f9-48fc-adb0-c5345d223470'::uuid, 'cde3e5db-c40b-cf69-77e0-bf300c3b0388'::uuid, 'ced413ea-db6d-abb8-094f-300e3c1c187b'::uuid, '4df3f134-d295-7f86-3dfe-ae87063b313a'::uuid, '6442b4f1-fcf4-f76a-cb47-4dca1f89bbc6'::uuid, '87d3126f-5cea-ed34-b401-93323bb0fe7d'::uuid, 'f7b1836a-d0e7-b903-251c-657de80aaa5e'::uuid, '12b680c0-4d4b-7783-2484-8214b1ca4515'::uuid, 'a365cd2e-4a78-39f6-9c81-97f5ad1fe720'::uuid) and source_system = 'demo' and trust_level = 'reported';

  -- Custom Hiring Centres: equipment, rate cards, a month of hire log entries (hirer "Sample hirer" or blank), maintenance.
  insert into chc.centres (id, district_id, geo_unit_id, name_en, name_te, managed_by_kind, managed_by_institution_id, opened_on, committee_formed_on, committee_size, committee_note, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, v_d, v_m[1], 'Demo Custom Hiring Centre 01 (sample)', 'డెమో కస్టమ్ హైరింగ్ సెంటర్ 01 (నమూనా)', 'fpo', 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid, (v_today - 720), (v_today - 750), 7, 'Sample data for demonstration (counts only)', 'operational', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:chc:01'
   where not exists (select 1 from chc.centres x where x.id = '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select '5be2ab3c-aa4e-a147-1283-8d890f0f093b'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, v_d, 'tractor', 'Demo tractor 01 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', 'DEMO-01', 380000, (v_today - 710), 'good', true, null, null, 'verified', now(), 'demo', 'demo:521:chc:01:eq:01'
   where not exists (select 1 from chc.equipment x where x.id = '5be2ab3c-aa4e-a147-1283-8d890f0f093b'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '044b2edc-46c9-c6e8-9c97-6d4548ba6ca4'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, v_d, 'tractor', 'hour', 800, 1000, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:521:chc:01:rate:tractor'
   where not exists (select 1 from chc.rate_cards x where x.id = '044b2edc-46c9-c6e8-9c97-6d4548ba6ca4'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select '7cb0d64d-e8f0-ff6a-c87f-2f08c1bbac81'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, v_d, 'rotavator', 'Demo rotavator 02 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 520000, (v_today - 710), 'new', true, null, null, 'verified', now(), 'demo', 'demo:521:chc:01:eq:02'
   where not exists (select 1 from chc.equipment x where x.id = '7cb0d64d-e8f0-ff6a-c87f-2f08c1bbac81'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '825ebfc3-19f8-1254-bab5-48d3b134c24c'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, v_d, 'rotavator', 'acre', 1100, 1400, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:521:chc:01:rate:rotavator'
   where not exists (select 1 from chc.rate_cards x where x.id = '825ebfc3-19f8-1254-bab5-48d3b134c24c'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select '8ea5fc89-a50c-cafa-eb7e-fa696f63b0d7'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, v_d, 'power_tiller', 'Demo power tiller 03 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 370000, (v_today - 710), 'good', true, null, null, 'verified', now(), 'demo', 'demo:521:chc:01:eq:03'
   where not exists (select 1 from chc.equipment x where x.id = '8ea5fc89-a50c-cafa-eb7e-fa696f63b0d7'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '75caa8db-84c9-94be-afd4-a4250a28ba96'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, v_d, 'power_tiller', 'hour', 450, 600, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:521:chc:01:rate:power_tiller'
   where not exists (select 1 from chc.rate_cards x where x.id = '75caa8db-84c9-94be-afd4-a4250a28ba96'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select 'f2fb9cd1-3d0e-0ed6-1068-3e4bad1f6b4a'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, v_d, 'sprayer', 'Demo sprayer 04 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 450000, (v_today - 710), 'new', true, null, null, 'verified', now(), 'demo', 'demo:521:chc:01:eq:04'
   where not exists (select 1 from chc.equipment x where x.id = 'f2fb9cd1-3d0e-0ed6-1068-3e4bad1f6b4a'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '2af701e7-4c31-af74-60ce-6220f5b37ea3'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, v_d, 'sprayer', 'day', 250, 350, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:521:chc:01:rate:sprayer'
   where not exists (select 1 from chc.rate_cards x where x.id = '2af701e7-4c31-af74-60ce-6220f5b37ea3'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select 'da5ef822-bc79-1678-d575-b7c9ee671827'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, v_d, 'thresher', 'Demo thresher 05 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 390000, (v_today - 710), 'poor', false, 'repair_pending', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:521:chc:01:eq:05'
   where not exists (select 1 from chc.equipment x where x.id = 'da5ef822-bc79-1678-d575-b7c9ee671827'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '5812575d-1b61-b30b-9f3c-1478c556e345'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, v_d, 'thresher', 'hour', 650, 800, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:521:chc:01:rate:thresher'
   where not exists (select 1 from chc.rate_cards x where x.id = '5812575d-1b61-b30b-9f3c-1478c556e345'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '6803345a-513b-13ab-ef58-f6325692dc3a'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, '5be2ab3c-aa4e-a147-1283-8d890f0f093b'::uuid, v_d, (v_today - 1), 2, 'hour', 800, 1600, 1600, null, v_v[2], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:521:chc:01:hire:01'
   where not exists (select 1 from chc.bookings x where x.id = '6803345a-513b-13ab-ef58-f6325692dc3a'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '88dcf034-3948-cda1-7964-0155902dc20b'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, '7cb0d64d-e8f0-ff6a-c87f-2f08c1bbac81'::uuid, v_d, (v_today - 3), 8, 'acre', 1100, 8800, 8800, 'Sample hirer', v_v[3], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:521:chc:01:hire:02'
   where not exists (select 1 from chc.bookings x where x.id = '88dcf034-3948-cda1-7964-0155902dc20b'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '673e1da6-7939-3f7f-8a8c-d0ff6e0d629e'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, '8ea5fc89-a50c-cafa-eb7e-fa696f63b0d7'::uuid, v_d, (v_today - 5), 7, 'hour', 450, 3150, 3150, null, v_v[4], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:521:chc:01:hire:03'
   where not exists (select 1 from chc.bookings x where x.id = '673e1da6-7939-3f7f-8a8c-d0ff6e0d629e'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '50787428-1f84-8d6f-4a3a-6f164776a49f'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, 'f2fb9cd1-3d0e-0ed6-1068-3e4bad1f6b4a'::uuid, v_d, (v_today - 7), 1, 'day', 250, 250, 125, 'Sample hirer', v_v[5], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:521:chc:01:hire:04'
   where not exists (select 1 from chc.bookings x where x.id = '50787428-1f84-8d6f-4a3a-6f164776a49f'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '3b2a6c3d-76d4-4124-4c83-a0ca6b6f8a79'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, '5be2ab3c-aa4e-a147-1283-8d890f0f093b'::uuid, v_d, (v_today - 9), 7, 'hour', 800, 5600, 5600, null, v_v[6], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:521:chc:01:hire:05'
   where not exists (select 1 from chc.bookings x where x.id = '3b2a6c3d-76d4-4124-4c83-a0ca6b6f8a79'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '8fa3ee9c-100f-ec63-c7f7-a1ec079efaf8'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, '7cb0d64d-e8f0-ff6a-c87f-2f08c1bbac81'::uuid, v_d, (v_today - 11), 7, 'acre', 1100, 7700, 7700, 'Sample hirer', v_v[1], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:521:chc:01:hire:06'
   where not exists (select 1 from chc.bookings x where x.id = '8fa3ee9c-100f-ec63-c7f7-a1ec079efaf8'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '16439af8-c4f9-752d-31a5-947e0a682577'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, '8ea5fc89-a50c-cafa-eb7e-fa696f63b0d7'::uuid, v_d, (v_today - 13), 2, 'hour', 450, 900, 900, null, v_v[2], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:521:chc:01:hire:07'
   where not exists (select 1 from chc.bookings x where x.id = '16439af8-c4f9-752d-31a5-947e0a682577'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '85b51eb1-6b43-8a24-e2a6-9b738b328ae0'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, 'f2fb9cd1-3d0e-0ed6-1068-3e4bad1f6b4a'::uuid, v_d, (v_today - 15), 1, 'day', 250, 250, 125, 'Sample hirer', v_v[3], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:chc:01:hire:08'
   where not exists (select 1 from chc.bookings x where x.id = '85b51eb1-6b43-8a24-e2a6-9b738b328ae0'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '21e6d581-1ba6-6ddc-81c9-7d80b55b1aae'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, '5be2ab3c-aa4e-a147-1283-8d890f0f093b'::uuid, v_d, (v_today - 17), 2, 'hour', 800, 0, 0, null, v_v[4], 'cancelled', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:chc:01:hire:09'
   where not exists (select 1 from chc.bookings x where x.id = '21e6d581-1ba6-6ddc-81c9-7d80b55b1aae'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '6a191993-a4b9-2040-109b-d53efb821fca'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, '7cb0d64d-e8f0-ff6a-c87f-2f08c1bbac81'::uuid, v_d, (v_today - 19), 2, 'acre', 1100, 2200, 2200, 'Sample hirer', v_v[5], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:chc:01:hire:10'
   where not exists (select 1 from chc.bookings x where x.id = '6a191993-a4b9-2040-109b-d53efb821fca'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'e3a9a0fb-4b15-8dd4-da83-987a37465acd'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, '8ea5fc89-a50c-cafa-eb7e-fa696f63b0d7'::uuid, v_d, (v_today - 21), 2, 'hour', 450, 900, 900, null, v_v[6], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:chc:01:hire:11'
   where not exists (select 1 from chc.bookings x where x.id = 'e3a9a0fb-4b15-8dd4-da83-987a37465acd'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'da413488-07d8-06c1-d52e-a7b41ce0470c'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, 'f2fb9cd1-3d0e-0ed6-1068-3e4bad1f6b4a'::uuid, v_d, (v_today - 23), 7, 'day', 250, 1750, 875, 'Sample hirer', v_v[1], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:chc:01:hire:12'
   where not exists (select 1 from chc.bookings x where x.id = 'da413488-07d8-06c1-d52e-a7b41ce0470c'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '9495755f-4ef9-924f-d5af-e1953c428e22'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, '5be2ab3c-aa4e-a147-1283-8d890f0f093b'::uuid, v_d, (v_today - 25), 1, 'hour', 800, 800, 800, null, v_v[2], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:chc:01:hire:13'
   where not exists (select 1 from chc.bookings x where x.id = '9495755f-4ef9-924f-d5af-e1953c428e22'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '7da3be0d-fd51-e559-0795-793134c63033'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, '7cb0d64d-e8f0-ff6a-c87f-2f08c1bbac81'::uuid, v_d, (v_today - 27), 6, 'acre', 1100, 6600, 6600, 'Sample hirer', v_v[3], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:chc:01:hire:14'
   where not exists (select 1 from chc.bookings x where x.id = '7da3be0d-fd51-e559-0795-793134c63033'::uuid);
  insert into chc.maintenance (id, centre_id, equipment_id, district_id, kind, started_on, completed_on, downtime_days, cost, description, done_by, source_system, source_record_id)
  select '1c79651b-0e2a-68b7-588e-7719419f6c01'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, '5be2ab3c-aa4e-a147-1283-8d890f0f093b'::uuid, v_d, 'service', (v_today - 45), (v_today - 44), 1, 3500, 'Routine service (sample). Sample data for demonstration', 'Sample workshop (demo)', 'demo', 'demo:521:chc:01:mnt:01'
   where not exists (select 1 from chc.maintenance x where x.id = '1c79651b-0e2a-68b7-588e-7719419f6c01'::uuid);
  insert into chc.maintenance (id, centre_id, equipment_id, district_id, kind, started_on, completed_on, downtime_days, cost, description, done_by, source_system, source_record_id)
  select '92182b67-d4c4-9266-1cba-3c7662042e2d'::uuid, '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, 'da5ef822-bc79-1678-d575-b7c9ee671827'::uuid, v_d, 'repair', (v_today - 12), null, null, null, 'Repair awaited (sample). Sample data for demonstration', 'Sample workshop (demo)', 'demo', 'demo:521:chc:01:mnt:02'
   where not exists (select 1 from chc.maintenance x where x.id = '92182b67-d4c4-9266-1cba-3c7662042e2d'::uuid);
  insert into chc.centres (id, district_id, geo_unit_id, name_en, name_te, managed_by_kind, managed_by_institution_id, opened_on, committee_formed_on, committee_size, committee_note, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, v_d, v_m[3], 'Demo Custom Hiring Centre 02 (sample)', 'డెమో కస్టమ్ హైరింగ్ సెంటర్ 02 (నమూనా)', 'vo', '170255c7-8196-318f-2db5-6e77c924c26f'::uuid, (v_today - 410), (v_today - 440), 7, 'Sample data for demonstration (counts only)', 'operational', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:chc:02'
   where not exists (select 1 from chc.centres x where x.id = 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select 'dfeb76a6-b10d-05bb-d2c7-876e38934eb4'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, v_d, 'tractor', 'Demo tractor 01 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', 'DEMO-02', 400000, (v_today - 400), 'good', true, null, null, 'verified', now(), 'demo', 'demo:521:chc:02:eq:01'
   where not exists (select 1 from chc.equipment x where x.id = 'dfeb76a6-b10d-05bb-d2c7-876e38934eb4'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '3c7a7307-2d09-b75b-aeb8-4bf3c7172446'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, v_d, 'tractor', 'hour', 800, 1000, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:521:chc:02:rate:tractor'
   where not exists (select 1 from chc.rate_cards x where x.id = '3c7a7307-2d09-b75b-aeb8-4bf3c7172446'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select '79494961-b99c-021a-e898-2b7766274605'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, v_d, 'cultivator', 'Demo cultivator 02 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 190000, (v_today - 400), 'new', true, null, null, 'verified', now(), 'demo', 'demo:521:chc:02:eq:02'
   where not exists (select 1 from chc.equipment x where x.id = '79494961-b99c-021a-e898-2b7766274605'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '8ed551f9-cd6c-bc06-a9d6-325b744c56b5'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, v_d, 'cultivator', 'acre', 700, 900, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:521:chc:02:rate:cultivator'
   where not exists (select 1 from chc.rate_cards x where x.id = '8ed551f9-cd6c-bc06-a9d6-325b744c56b5'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select 'a8e671fe-7ffc-ddeb-5051-7e34d1303d69'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, v_d, 'seed_drill', 'Demo seed drill 03 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 530000, (v_today - 400), 'poor', false, 'no_driver', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:521:chc:02:eq:03'
   where not exists (select 1 from chc.equipment x where x.id = 'a8e671fe-7ffc-ddeb-5051-7e34d1303d69'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '567fae2f-1a3f-a8da-4612-f26765c8704b'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, v_d, 'seed_drill', 'acre', 600, 750, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:521:chc:02:rate:seed_drill'
   where not exists (select 1 from chc.rate_cards x where x.id = '567fae2f-1a3f-a8da-4612-f26765c8704b'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select '871da4a1-5f72-171a-b7a5-a7564c2948be'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, v_d, 'sprayer', 'Demo sprayer 04 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 460000, (v_today - 400), 'new', true, null, null, 'verified', now(), 'demo', 'demo:521:chc:02:eq:04'
   where not exists (select 1 from chc.equipment x where x.id = '871da4a1-5f72-171a-b7a5-a7564c2948be'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '4af0aec8-141e-d27a-7e43-174d09d72a35'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, v_d, 'sprayer', 'day', 250, 350, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:521:chc:02:rate:sprayer'
   where not exists (select 1 from chc.rate_cards x where x.id = '4af0aec8-141e-d27a-7e43-174d09d72a35'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select '9f51fb65-c30d-3258-f8c9-d467a752eab8'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, v_d, 'trailer', 'Demo trailer 05 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 160000, (v_today - 400), 'good', true, null, null, 'verified', now(), 'demo', 'demo:521:chc:02:eq:05'
   where not exists (select 1 from chc.equipment x where x.id = '9f51fb65-c30d-3258-f8c9-d467a752eab8'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '325357c1-3cc1-7ecf-bcc8-6c3e7879c5b8'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, v_d, 'trailer', 'trip', 400, 500, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:521:chc:02:rate:trailer'
   where not exists (select 1 from chc.rate_cards x where x.id = '325357c1-3cc1-7ecf-bcc8-6c3e7879c5b8'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '8b1eef41-9c4e-fe21-cc27-493503da9b49'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, 'dfeb76a6-b10d-05bb-d2c7-876e38934eb4'::uuid, v_d, (v_today - 1), 3, 'hour', 800, 2400, 2400, null, v_v[14], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:521:chc:02:hire:01'
   where not exists (select 1 from chc.bookings x where x.id = '8b1eef41-9c4e-fe21-cc27-493503da9b49'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '47f34897-e79b-aa21-d319-75165b3dfce2'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, '79494961-b99c-021a-e898-2b7766274605'::uuid, v_d, (v_today - 3), 7, 'acre', 700, 4900, 4900, 'Sample hirer', v_v[15], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:521:chc:02:hire:02'
   where not exists (select 1 from chc.bookings x where x.id = '47f34897-e79b-aa21-d319-75165b3dfce2'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'ff3bd83c-68ca-5ca9-0926-915ef479bfb6'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, '871da4a1-5f72-171a-b7a5-a7564c2948be'::uuid, v_d, (v_today - 5), 7, 'day', 250, 1750, 1750, null, v_v[16], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:521:chc:02:hire:03'
   where not exists (select 1 from chc.bookings x where x.id = 'ff3bd83c-68ca-5ca9-0926-915ef479bfb6'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '6484a572-b170-7fec-e7e1-b234a031583c'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, '9f51fb65-c30d-3258-f8c9-d467a752eab8'::uuid, v_d, (v_today - 7), 8, 'trip', 400, 3200, 1600, 'Sample hirer', v_v[17], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:521:chc:02:hire:04'
   where not exists (select 1 from chc.bookings x where x.id = '6484a572-b170-7fec-e7e1-b234a031583c'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'ec9099fb-151c-0516-ed93-17d8b12483e4'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, 'dfeb76a6-b10d-05bb-d2c7-876e38934eb4'::uuid, v_d, (v_today - 9), 7, 'hour', 800, 5600, 5600, null, v_v[18], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:521:chc:02:hire:05'
   where not exists (select 1 from chc.bookings x where x.id = 'ec9099fb-151c-0516-ed93-17d8b12483e4'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'd6c91e45-27ee-71ff-11d9-78783d016450'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, '79494961-b99c-021a-e898-2b7766274605'::uuid, v_d, (v_today - 11), 2, 'acre', 700, 1400, 1400, 'Sample hirer', v_v[13], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:521:chc:02:hire:06'
   where not exists (select 1 from chc.bookings x where x.id = 'd6c91e45-27ee-71ff-11d9-78783d016450'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'b284c953-bfd1-58eb-c6fb-a3d72daf76d5'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, '871da4a1-5f72-171a-b7a5-a7564c2948be'::uuid, v_d, (v_today - 13), 4, 'day', 250, 1000, 1000, null, v_v[14], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:521:chc:02:hire:07'
   where not exists (select 1 from chc.bookings x where x.id = 'b284c953-bfd1-58eb-c6fb-a3d72daf76d5'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '4e76f4c3-a26e-376c-941e-5d3df5086edc'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, '9f51fb65-c30d-3258-f8c9-d467a752eab8'::uuid, v_d, (v_today - 15), 1, 'trip', 400, 400, 200, 'Sample hirer', v_v[15], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:chc:02:hire:08'
   where not exists (select 1 from chc.bookings x where x.id = '4e76f4c3-a26e-376c-941e-5d3df5086edc'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '67eb9c01-2811-5ab7-b195-6069d666163f'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, 'dfeb76a6-b10d-05bb-d2c7-876e38934eb4'::uuid, v_d, (v_today - 17), 4, 'hour', 800, 0, 0, null, v_v[16], 'cancelled', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:chc:02:hire:09'
   where not exists (select 1 from chc.bookings x where x.id = '67eb9c01-2811-5ab7-b195-6069d666163f'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '52ee1f49-5996-2b51-1d87-aae847d1236d'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, '79494961-b99c-021a-e898-2b7766274605'::uuid, v_d, (v_today - 19), 7, 'acre', 700, 4900, 4900, 'Sample hirer', v_v[17], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:chc:02:hire:10'
   where not exists (select 1 from chc.bookings x where x.id = '52ee1f49-5996-2b51-1d87-aae847d1236d'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'eb39621c-ee3d-8beb-27f8-2b60caa46f32'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, '871da4a1-5f72-171a-b7a5-a7564c2948be'::uuid, v_d, (v_today - 21), 4, 'day', 250, 1000, 1000, null, v_v[18], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:chc:02:hire:11'
   where not exists (select 1 from chc.bookings x where x.id = 'eb39621c-ee3d-8beb-27f8-2b60caa46f32'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'ce9cd2a4-0bca-98cc-355c-cd54e3fbdac2'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, '9f51fb65-c30d-3258-f8c9-d467a752eab8'::uuid, v_d, (v_today - 23), 3, 'trip', 400, 1200, 600, 'Sample hirer', v_v[13], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:chc:02:hire:12'
   where not exists (select 1 from chc.bookings x where x.id = 'ce9cd2a4-0bca-98cc-355c-cd54e3fbdac2'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'cb55ade5-4615-a861-059b-aee8f8bae202'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, 'dfeb76a6-b10d-05bb-d2c7-876e38934eb4'::uuid, v_d, (v_today - 25), 4, 'hour', 800, 3200, 3200, null, v_v[14], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:chc:02:hire:13'
   where not exists (select 1 from chc.bookings x where x.id = 'cb55ade5-4615-a861-059b-aee8f8bae202'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'c5270d10-b196-0109-5fdc-916cc45a7d3b'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, '79494961-b99c-021a-e898-2b7766274605'::uuid, v_d, (v_today - 27), 4, 'acre', 700, 2800, 2800, 'Sample hirer', v_v[15], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:chc:02:hire:14'
   where not exists (select 1 from chc.bookings x where x.id = 'c5270d10-b196-0109-5fdc-916cc45a7d3b'::uuid);
  insert into chc.maintenance (id, centre_id, equipment_id, district_id, kind, started_on, completed_on, downtime_days, cost, description, done_by, source_system, source_record_id)
  select 'dfeb421b-334a-8e32-3a4d-52a7c0021602'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, 'dfeb76a6-b10d-05bb-d2c7-876e38934eb4'::uuid, v_d, 'service', (v_today - 45), (v_today - 44), 1, 3500, 'Routine service (sample). Sample data for demonstration', 'Sample workshop (demo)', 'demo', 'demo:521:chc:02:mnt:01'
   where not exists (select 1 from chc.maintenance x where x.id = 'dfeb421b-334a-8e32-3a4d-52a7c0021602'::uuid);
  insert into chc.maintenance (id, centre_id, equipment_id, district_id, kind, started_on, completed_on, downtime_days, cost, description, done_by, source_system, source_record_id)
  select 'deb3179c-57d4-bb6d-1a53-48f817e72526'::uuid, 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, 'a8e671fe-7ffc-ddeb-5051-7e34d1303d69'::uuid, v_d, 'repair', (v_today - 12), null, null, null, 'Repair awaited (sample). Sample data for demonstration', 'Sample workshop (demo)', 'demo', 'demo:521:chc:02:mnt:02'
   where not exists (select 1 from chc.maintenance x where x.id = 'deb3179c-57d4-bb6d-1a53-48f817e72526'::uuid);

  -- Integrated Farming Clusters: areas, the plan of the current quarter, achievements, an LSC with services (linked to demo FPOs).
  insert into ifc.clusters (id, district_id, geo_unit_id, cluster_code, name_en, name_te, phase, linked_fpo_institution_id, target_households, covered_households, covered_as_of, covered_source, notes, trust_level, verified_at, source_system, source_record_id)
  select 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, v_m[1], 'DEMO-521-IFC-01', 'Demo Integrated Farming Cluster 01 (sample)', 'డెమో సమీకృత వ్యవసాయ క్లస్టర్ 01 (నమూనా)', 'I', '3cc65c4a-ed29-0d9b-663e-af547dea16b8'::uuid, 600, 410, (v_today - 10), 'Sample data for demonstration', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:ifc:01'
   where not exists (select 1 from ifc.clusters x where x.id = 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid);
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select '0134acec-6856-20dc-0034-5c6d6172245b'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, v_m[2], 'demo', 'demo:521:ifc:01:area:01'
   where not exists (select 1 from ifc.cluster_areas x where x.id = '0134acec-6856-20dc-0034-5c6d6172245b'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid and y.area_unit_id = v_m[2] and y.deleted_at is null) and v_m[2] <> v_m[1];
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select '28b27eb3-40a7-e07f-2bb4-446810a4193f'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, v_v[4], 'demo', 'demo:521:ifc:01:area:02'
   where not exists (select 1 from ifc.cluster_areas x where x.id = '28b27eb3-40a7-e07f-2bb4-446810a4193f'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid and y.area_unit_id = v_v[4] and y.deleted_at is null) and v_v[4] <> v_m[1];
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select 'e4c74e3c-d7a8-641f-b387-fdc5340dd675'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, v_v[5], 'demo', 'demo:521:ifc:01:area:03'
   where not exists (select 1 from ifc.cluster_areas x where x.id = 'e4c74e3c-d7a8-641f-b387-fdc5340dd675'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid and y.area_unit_id = v_v[5] and y.deleted_at is null) and v_v[5] <> v_m[1];
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select '03d0cd04-ad88-c847-3924-741efaec678d'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, v_v[6], 'demo', 'demo:521:ifc:01:area:04'
   where not exists (select 1 from ifc.cluster_areas x where x.id = '03d0cd04-ad88-c847-3924-741efaec678d'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid and y.area_unit_id = v_v[6] and y.deleted_at is null) and v_v[6] <> v_m[1];
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'c1a32f9c-2cc7-e43f-3247-bc2947f89610'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 40, 'households', 'verified', now(), 'demo', 'demo:521:ifc:01:plan:01:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'c1a32f9c-2cc7-e43f-3247-bc2947f89610'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '80612a5a-fa6c-d922-c83b-f0d9d6c1e601'::uuid, 'c1a32f9c-2cc7-e43f-3247-bc2947f89610'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 26, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:521:ifc:01:plan:01:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '80612a5a-fa6c-d922-c83b-f0d9d6c1e601'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'd2f33f4a-7709-2e8b-b3ee-bdbcc3318ca1'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 40, 'households', 'reported', null, 'demo', 'demo:521:ifc:01:plan:01:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'd2f33f4a-7709-2e8b-b3ee-bdbcc3318ca1'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'a2d5bdd2-ddba-0ca0-4b5b-f54d7d61092f'::uuid, 'd2f33f4a-7709-2e8b-b3ee-bdbcc3318ca1'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 36, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:521:ifc:01:plan:01:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'a2d5bdd2-ddba-0ca0-4b5b-f54d7d61092f'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '7105df02-41eb-4979-c8de-9a317bdcd8e3'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 40, 'households', 'reported', null, 'demo', 'demo:521:ifc:01:plan:01:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '7105df02-41eb-4979-c8de-9a317bdcd8e3'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '63028530-0018-17c5-5272-f12e74b6b62b'::uuid, '7105df02-41eb-4979-c8de-9a317bdcd8e3'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 22, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:521:ifc:01:plan:01:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '63028530-0018-17c5-5272-f12e74b6b62b'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '7703f396-6f1b-aea2-7efd-c24c367153d4'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 25, 'number', 'verified', now(), 'demo', 'demo:521:ifc:01:plan:02:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = '7703f396-6f1b-aea2-7efd-c24c367153d4'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'e2e168f4-3702-ce31-8a3a-2d3d3036550b'::uuid, '7703f396-6f1b-aea2-7efd-c24c367153d4'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 17, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:521:ifc:01:plan:02:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'e2e168f4-3702-ce31-8a3a-2d3d3036550b'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '167a8bb8-058b-6cca-d17e-20d1a7f1dff9'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 25, 'number', 'reported', null, 'demo', 'demo:521:ifc:01:plan:02:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = '167a8bb8-058b-6cca-d17e-20d1a7f1dff9'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '9acf3a60-700c-afca-bc3b-f5c36c49822d'::uuid, '167a8bb8-058b-6cca-d17e-20d1a7f1dff9'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 19, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:521:ifc:01:plan:02:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '9acf3a60-700c-afca-bc3b-f5c36c49822d'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '51c77bbc-87bf-8e54-3ec0-365b4d96fd51'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 25, 'number', 'reported', null, 'demo', 'demo:521:ifc:01:plan:02:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '51c77bbc-87bf-8e54-3ec0-365b4d96fd51'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '7674d716-55f8-3a19-d847-d7079af26e4e'::uuid, '51c77bbc-87bf-8e54-3ec0-365b4d96fd51'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 15, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:521:ifc:01:plan:02:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '7674d716-55f8-3a19-d847-d7079af26e4e'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '09ac9075-3d12-e924-7208-a6daf03fcd16'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 15, 'number', 'verified', now(), 'demo', 'demo:521:ifc:01:plan:03:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = '09ac9075-3d12-e924-7208-a6daf03fcd16'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '7595737b-768c-c29e-fa5f-c2c3bd075690'::uuid, '09ac9075-3d12-e924-7208-a6daf03fcd16'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 10, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:521:ifc:01:plan:03:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '7595737b-768c-c29e-fa5f-c2c3bd075690'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'dcc03ad0-2fc7-3889-30c0-81e97d94bd3c'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 15, 'number', 'reported', null, 'demo', 'demo:521:ifc:01:plan:03:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'dcc03ad0-2fc7-3889-30c0-81e97d94bd3c'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '2dc79e7d-eff8-3745-2233-538c0b641896'::uuid, 'dcc03ad0-2fc7-3889-30c0-81e97d94bd3c'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 10, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:521:ifc:01:plan:03:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '2dc79e7d-eff8-3745-2233-538c0b641896'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '86ce2476-7fdb-3cbb-d6fe-7b57c22f026c'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 15, 'number', 'reported', null, 'demo', 'demo:521:ifc:01:plan:03:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '86ce2476-7fdb-3cbb-d6fe-7b57c22f026c'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '03dfde88-3b11-a22a-83fe-fc85161da178'::uuid, '86ce2476-7fdb-3cbb-d6fe-7b57c22f026c'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 10, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:521:ifc:01:plan:03:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '03dfde88-3b11-a22a-83fe-fc85161da178'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '9f253940-0551-1d12-c9a7-08f31b44cd88'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 8, 'tonnes', 'verified', now(), 'demo', 'demo:521:ifc:01:plan:04:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = '9f253940-0551-1d12-c9a7-08f31b44cd88'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '28a68843-5ef4-8ba7-cd1a-0431bbd70173'::uuid, '9f253940-0551-1d12-c9a7-08f31b44cd88'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 5, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:521:ifc:01:plan:04:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '28a68843-5ef4-8ba7-cd1a-0431bbd70173'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '6b376f8e-b348-b1ea-48be-d35dd5720e4f'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 8, 'tonnes', 'reported', null, 'demo', 'demo:521:ifc:01:plan:04:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = '6b376f8e-b348-b1ea-48be-d35dd5720e4f'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'c1db3811-9d5e-c9fe-fb30-0ec48d877254'::uuid, '6b376f8e-b348-b1ea-48be-d35dd5720e4f'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 4, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:521:ifc:01:plan:04:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'c1db3811-9d5e-c9fe-fb30-0ec48d877254'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '0d9ad2c7-ed4e-294c-1d1d-32b5073e328f'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 8, 'tonnes', 'reported', null, 'demo', 'demo:521:ifc:01:plan:04:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '0d9ad2c7-ed4e-294c-1d1d-32b5073e328f'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '03a58e2f-db1a-c0aa-eb09-4cfd797c0c42'::uuid, '0d9ad2c7-ed4e-294c-1d1d-32b5073e328f'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 4, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:521:ifc:01:plan:04:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '03a58e2f-db1a-c0aa-eb09-4cfd797c0c42'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.lscs (id, cluster_id, district_id, name_en, name_te, status, services, location_unit_id, location_note, opened_on, source_system, source_record_id)
  select 'd0455673-df1c-683c-9047-21377b1a5001'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'Demo Livelihood Service Centre 01 (sample)', 'డెమో జీవనోపాధి సేవా కేంద్రం 01 (నమూనా)', 'operational', array['inputs', 'advisory', 'chc_booking', 'market_linkage']::text[], v_v[4], 'Sample premises (demo)', (v_today - 200), 'demo', 'demo:521:ifc:01:lsc'
   where not exists (select 1 from ifc.lscs x where x.id = 'd0455673-df1c-683c-9047-21377b1a5001'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '884464b3-1477-b82d-7e9d-13e5b40590dc'::uuid, 'd0455673-df1c-683c-9047-21377b1a5001'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'inputs', (v_today - 7), 29, 23000, 'Sample data for demonstration', 'demo', 'demo:521:ifc:01:lsc:svc:01'
   where not exists (select 1 from ifc.lsc_services x where x.id = '884464b3-1477-b82d-7e9d-13e5b40590dc'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '8a874d6e-206b-9bfb-fd90-7c091ac12e03'::uuid, 'd0455673-df1c-683c-9047-21377b1a5001'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'advisory', (v_today - 14), 39, 17000, 'Sample data for demonstration', 'demo', 'demo:521:ifc:01:lsc:svc:02'
   where not exists (select 1 from ifc.lsc_services x where x.id = '8a874d6e-206b-9bfb-fd90-7c091ac12e03'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '2ff35b76-8521-a0c7-9779-6eb8a38488f9'::uuid, 'd0455673-df1c-683c-9047-21377b1a5001'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'chc_booking', (v_today - 21), 5, 5000, 'Sample data for demonstration', 'demo', 'demo:521:ifc:01:lsc:svc:03'
   where not exists (select 1 from ifc.lsc_services x where x.id = '2ff35b76-8521-a0c7-9779-6eb8a38488f9'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '38f8967f-a59a-4c3e-d560-0e5c589a0638'::uuid, 'd0455673-df1c-683c-9047-21377b1a5001'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'market_linkage', (v_today - 28), 29, 12000, 'Sample data for demonstration', 'demo', 'demo:521:ifc:01:lsc:svc:04'
   where not exists (select 1 from ifc.lsc_services x where x.id = '38f8967f-a59a-4c3e-d560-0e5c589a0638'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '57302afa-dc03-093f-e445-2f2de29ab88a'::uuid, 'd0455673-df1c-683c-9047-21377b1a5001'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'inputs', (v_today - 35), 35, 7000, 'Sample data for demonstration', 'demo', 'demo:521:ifc:01:lsc:svc:05'
   where not exists (select 1 from ifc.lsc_services x where x.id = '57302afa-dc03-093f-e445-2f2de29ab88a'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '4fbaed54-2d3b-1456-8c81-be407838b405'::uuid, 'd0455673-df1c-683c-9047-21377b1a5001'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'advisory', (v_today - 42), 27, 5000, 'Sample data for demonstration', 'demo', 'demo:521:ifc:01:lsc:svc:06'
   where not exists (select 1 from ifc.lsc_services x where x.id = '4fbaed54-2d3b-1456-8c81-be407838b405'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select 'bdddcb11-aea5-767e-0d3d-aea1a0920029'::uuid, 'd0455673-df1c-683c-9047-21377b1a5001'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'chc_booking', (v_today - 49), 30, 12000, 'Sample data for demonstration', 'demo', 'demo:521:ifc:01:lsc:svc:07'
   where not exists (select 1 from ifc.lsc_services x where x.id = 'bdddcb11-aea5-767e-0d3d-aea1a0920029'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '5ff79ddf-e72b-a010-daf2-80b5d04a0819'::uuid, 'd0455673-df1c-683c-9047-21377b1a5001'::uuid, 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, v_d, 'market_linkage', (v_today - 56), 18, 4000, 'Sample data for demonstration', 'demo', 'demo:521:ifc:01:lsc:svc:08'
   where not exists (select 1 from ifc.lsc_services x where x.id = '5ff79ddf-e72b-a010-daf2-80b5d04a0819'::uuid);
  insert into ifc.clusters (id, district_id, geo_unit_id, cluster_code, name_en, name_te, phase, linked_fpo_institution_id, target_households, covered_households, covered_as_of, covered_source, notes, trust_level, verified_at, source_system, source_record_id)
  select '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, v_m[4], 'DEMO-521-IFC-02', 'Demo Integrated Farming Cluster 02 (sample)', 'డెమో సమీకృత వ్యవసాయ క్లస్టర్ 02 (నమూనా)', 'II', 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid, 450, 120, (v_today - 10), 'Sample data for demonstration', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:521:ifc:02'
   where not exists (select 1 from ifc.clusters x where x.id = '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid);
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select '68f29c7c-4ba7-addc-0169-2aa7add24b05'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, v_v[19], 'demo', 'demo:521:ifc:02:area:01'
   where not exists (select 1 from ifc.cluster_areas x where x.id = '68f29c7c-4ba7-addc-0169-2aa7add24b05'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid and y.area_unit_id = v_v[19] and y.deleted_at is null) and v_v[19] <> v_m[4];
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select '4cfed045-1283-1644-4b94-1adf3918aaf8'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, v_v[20], 'demo', 'demo:521:ifc:02:area:02'
   where not exists (select 1 from ifc.cluster_areas x where x.id = '4cfed045-1283-1644-4b94-1adf3918aaf8'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid and y.area_unit_id = v_v[20] and y.deleted_at is null) and v_v[20] <> v_m[4];
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'bfd709e4-0e69-5644-62e5-151ca4d169fe'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 40, 'households', 'verified', now(), 'demo', 'demo:521:ifc:02:plan:01:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'bfd709e4-0e69-5644-62e5-151ca4d169fe'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '03063071-afdf-fb7f-b082-86bbc0519f5e'::uuid, 'bfd709e4-0e69-5644-62e5-151ca4d169fe'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 13, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:521:ifc:02:plan:01:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '03063071-afdf-fb7f-b082-86bbc0519f5e'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'ae213c0d-eb57-355d-b22a-b81335bc209d'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 40, 'households', 'reported', null, 'demo', 'demo:521:ifc:02:plan:01:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'ae213c0d-eb57-355d-b22a-b81335bc209d'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'c59d220e-6873-6457-be57-f7adcb9922ec'::uuid, 'ae213c0d-eb57-355d-b22a-b81335bc209d'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 11, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:521:ifc:02:plan:01:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'c59d220e-6873-6457-be57-f7adcb9922ec'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '23939282-7e8d-3cdb-0cef-95aac7f7dc4e'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 40, 'households', 'reported', null, 'demo', 'demo:521:ifc:02:plan:01:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '23939282-7e8d-3cdb-0cef-95aac7f7dc4e'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '11b11220-e668-36f9-f05e-71ac76eab61c'::uuid, '23939282-7e8d-3cdb-0cef-95aac7f7dc4e'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 11, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:521:ifc:02:plan:01:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '11b11220-e668-36f9-f05e-71ac76eab61c'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'd281ab6f-82cc-b65a-8b5e-2852a612606e'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 25, 'number', 'verified', now(), 'demo', 'demo:521:ifc:02:plan:02:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'd281ab6f-82cc-b65a-8b5e-2852a612606e'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '03304300-087b-f3b6-83bc-654fc7556fb7'::uuid, 'd281ab6f-82cc-b65a-8b5e-2852a612606e'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 8, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:521:ifc:02:plan:02:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '03304300-087b-f3b6-83bc-654fc7556fb7'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '047d83d7-8756-140d-e4c8-48b6b53d90cc'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 25, 'number', 'reported', null, 'demo', 'demo:521:ifc:02:plan:02:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = '047d83d7-8756-140d-e4c8-48b6b53d90cc'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '244f6ae9-fadf-d6e0-16e6-01a04d562d69'::uuid, '047d83d7-8756-140d-e4c8-48b6b53d90cc'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 11, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:521:ifc:02:plan:02:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '244f6ae9-fadf-d6e0-16e6-01a04d562d69'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '047cb072-30f6-73d4-54ac-2216e03702f2'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 25, 'number', 'reported', null, 'demo', 'demo:521:ifc:02:plan:02:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '047cb072-30f6-73d4-54ac-2216e03702f2'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'a0d9ecb3-84d5-6f41-f779-e97b5b96ee31'::uuid, '047cb072-30f6-73d4-54ac-2216e03702f2'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 10, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:521:ifc:02:plan:02:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'a0d9ecb3-84d5-6f41-f779-e97b5b96ee31'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '031476fc-7422-4197-38dc-06664d1017cd'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 15, 'number', 'verified', now(), 'demo', 'demo:521:ifc:02:plan:03:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = '031476fc-7422-4197-38dc-06664d1017cd'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '2a24d4b7-8901-a7f3-3c76-f8c32e8e1886'::uuid, '031476fc-7422-4197-38dc-06664d1017cd'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 8, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:521:ifc:02:plan:03:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '2a24d4b7-8901-a7f3-3c76-f8c32e8e1886'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'fc7ece1e-8422-77e3-ac7c-5746e740e05b'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 15, 'number', 'reported', null, 'demo', 'demo:521:ifc:02:plan:03:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'fc7ece1e-8422-77e3-ac7c-5746e740e05b'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'b905b87c-84c6-aa39-174a-b2d91a22b4bd'::uuid, 'fc7ece1e-8422-77e3-ac7c-5746e740e05b'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 8, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:521:ifc:02:plan:03:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'b905b87c-84c6-aa39-174a-b2d91a22b4bd'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '5bb9e433-f028-0d11-9b5f-1bd288ca3792'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 15, 'number', 'reported', null, 'demo', 'demo:521:ifc:02:plan:03:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '5bb9e433-f028-0d11-9b5f-1bd288ca3792'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'a0f3378c-212a-c9bc-1ef3-4afab8322164'::uuid, '5bb9e433-f028-0d11-9b5f-1bd288ca3792'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 5, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:521:ifc:02:plan:03:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'a0f3378c-212a-c9bc-1ef3-4afab8322164'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '27838858-9f86-6b8e-d7b9-3223ac5e094a'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 8, 'tonnes', 'verified', now(), 'demo', 'demo:521:ifc:02:plan:04:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = '27838858-9f86-6b8e-d7b9-3223ac5e094a'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '009b42ac-ac71-5cf7-5bf6-8b18ce38ba19'::uuid, '27838858-9f86-6b8e-d7b9-3223ac5e094a'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 4, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:521:ifc:02:plan:04:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '009b42ac-ac71-5cf7-5bf6-8b18ce38ba19'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'fe7855b0-abd3-f491-66a6-8eeca29abde7'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 8, 'tonnes', 'reported', null, 'demo', 'demo:521:ifc:02:plan:04:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'fe7855b0-abd3-f491-66a6-8eeca29abde7'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '91e5477a-0c3c-296c-306d-c8c2af7a767c'::uuid, 'fe7855b0-abd3-f491-66a6-8eeca29abde7'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 4, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:521:ifc:02:plan:04:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '91e5477a-0c3c-296c-306d-c8c2af7a767c'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '5de1c6b5-daa5-57f4-cbf7-4787c4d75670'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 8, 'tonnes', 'reported', null, 'demo', 'demo:521:ifc:02:plan:04:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '5de1c6b5-daa5-57f4-cbf7-4787c4d75670'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '7dbfb148-f028-5214-83da-1d78334f7666'::uuid, '5de1c6b5-daa5-57f4-cbf7-4787c4d75670'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 4, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:521:ifc:02:plan:04:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '7dbfb148-f028-5214-83da-1d78334f7666'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.lscs (id, cluster_id, district_id, name_en, name_te, status, services, location_unit_id, location_note, opened_on, source_system, source_record_id)
  select '204c144b-f0c9-0c3f-c73e-8aded90cffc0'::uuid, '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, v_d, 'Demo Livelihood Service Centre 02 (sample)', 'డెమో జీవనోపాధి సేవా కేంద్రం 02 (నమూనా)', 'premises_identified', array['inputs']::text[], v_v[20], 'Sample premises (demo)', null, 'demo', 'demo:521:ifc:02:lsc'
   where not exists (select 1 from ifc.lscs x where x.id = '204c144b-f0c9-0c3f-c73e-8aded90cffc0'::uuid);

  -- Projects (generic facility template): accepted stage moves, a late milestone with its delay reason, pending updates for review.
  insert into proj.projects (id, district_id, geo_unit_id, project_type_id, programme_id, name_en, name_te, description, source_reference, sanctioned_on, start_date, sanctioned_amount, details, source_system, source_record_id)
  select 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, v_d, v_m[1], v_type_fac, v_prog[1], 'Demo processing unit project (sample)', null, 'Sample data for demonstration. Not a real project.', 'Sample sanction letter (demo)', (v_today - 155), (v_today - 150), 2500000, '{"gramanidhi_proposal_id":"DEMO-REF-01 (sample)","capacity_mt_per_day":2}'::jsonb, 'demo', 'demo:521:prj:01'
   where not exists (select 1 from proj.projects x where x.id = 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid) and v_type_fac is not null;
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'ee84edbb-6fd4-8b0c-88c8-95d5191e63bf'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, null, v_d, 'status_change', 'funds_released', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 130)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'ee84edbb-6fd4-8b0c-88c8-95d5191e63bf'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '12e6f5a1-392a-17d8-64c4-a097da551a75'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, null, v_d, 'status_change', 'fpo_identified', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 120)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:ev:02'
   where not exists (select 1 from proj.events x where x.id = '12e6f5a1-392a-17d8-64c4-a097da551a75'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'd0beccd7-662e-fb7e-e051-02fab018ca4f'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, null, v_d, 'status_change', 'due_diligence', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 110)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:ev:03'
   where not exists (select 1 from proj.events x where x.id = 'd0beccd7-662e-fb7e-e051-02fab018ca4f'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '9b2f6e50-75fa-cc81-a672-2c54c6431fef'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, null, v_d, 'status_change', 'dpr_approved', 'other', 'Sample delay for demonstration: the DPR was revised once (demo).', '{}'::jsonb, (((v_today - 100)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:ev:04'
   where not exists (select 1 from proj.events x where x.id = '9b2f6e50-75fa-cc81-a672-2c54c6431fef'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '2c64cb27-6153-0086-49f6-fdadd85af83f'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, null, v_d, 'status_change', 'agreement', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 90)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:ev:05'
   where not exists (select 1 from proj.events x where x.id = '2c64cb27-6153-0086-49f6-fdadd85af83f'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'c7f2686e-95c9-f9ac-8d33-b5f7d98df1e2'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, null, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 75)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:ev:06'
   where not exists (select 1 from proj.events x where x.id = 'c7f2686e-95c9-f9ac-8d33-b5f7d98df1e2'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'e0d2f7b2-4c34-8889-14b3-c79412b06dbc'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, null, v_d, 'progress_update', null, null, 'Civil works about half done (sample update).', '{"percent_complete":50}'::jsonb, (((v_today - 30)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:ev:07'
   where not exists (select 1 from proj.events x where x.id = 'e0d2f7b2-4c34-8889-14b3-c79412b06dbc'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '8331dd02-a4ce-b879-e27a-4fe5c2dde8b0'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, null, v_d, 'issue', null, null, 'Sample issue: power connection awaited (demo).', '{}'::jsonb, (((v_today - 20)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:ev:08'
   where not exists (select 1 from proj.events x where x.id = '8331dd02-a4ce-b879-e27a-4fe5c2dde8b0'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '5a22d439-47a6-633e-84ce-e0f9d5acf102'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, null, v_d, 'status_change', 'installed', 'water_issue', 'Installed after the water connection (sample, awaiting review).', '{}'::jsonb, (((v_today - 2)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:521:prj:01:ev:09'
   where not exists (select 1 from proj.events x where x.id = '5a22d439-47a6-633e-84ce-e0f9d5acf102'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select 'a08df81d-19c4-f20b-03a6-4bf9f1522cfb'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, v_d, v_v[2], 'facility', 'Demo processing shed (sample)', 'Sample data for demonstration (unit)', 900000, (v_today - 140), 'demo', 'demo:521:prj:01:unit:01'
   where not exists (select 1 from proj.units x where x.id = 'a08df81d-19c4-f20b-03a6-4bf9f1522cfb'::uuid) and exists (select 1 from proj.projects y where y.id = 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '7760414b-6b04-e663-b4f6-854de92e2a85'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, 'a08df81d-19c4-f20b-03a6-4bf9f1522cfb'::uuid, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 70)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:unit:01:ev:01'
   where not exists (select 1 from proj.events x where x.id = '7760414b-6b04-e663-b4f6-854de92e2a85'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '72165651-606f-f3c1-a53d-3c9e420644e6'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, 'a08df81d-19c4-f20b-03a6-4bf9f1522cfb'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 15)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:unit:01:ev:02'
   where not exists (select 1 from proj.events x where x.id = '72165651-606f-f3c1-a53d-3c9e420644e6'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select '44b2c0b4-e416-70e0-cd7e-121b7adcfa03'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, v_d, v_v[3], 'asset', 'Demo grading machine (sample)', 'Sample data for demonstration (unit)', 400000, (v_today - 140), 'demo', 'demo:521:prj:01:unit:02'
   where not exists (select 1 from proj.units x where x.id = '44b2c0b4-e416-70e0-cd7e-121b7adcfa03'::uuid) and exists (select 1 from proj.projects y where y.id = 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '5f64e921-de43-e740-8756-de84ba45acd0'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, '44b2c0b4-e416-70e0-cd7e-121b7adcfa03'::uuid, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 60)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:01:unit:02:ev:01'
   where not exists (select 1 from proj.events x where x.id = '5f64e921-de43-e740-8756-de84ba45acd0'::uuid);
  insert into proj.projects (id, district_id, geo_unit_id, project_type_id, programme_id, name_en, name_te, description, source_reference, sanctioned_on, start_date, sanctioned_amount, details, source_system, source_record_id)
  select '22fb13a2-9d1f-d68d-405c-f1c325e94e9f'::uuid, v_d, v_m[3], v_type_fac, v_prog[2], 'Demo storage godown project (sample)', null, 'Sample data for demonstration. Not a real project.', 'Sample sanction letter (demo)', (v_today - 45), (v_today - 40), 1200000, '{"gramanidhi_proposal_id":"DEMO-REF-02 (sample)","capacity_mt_per_day":4}'::jsonb, 'demo', 'demo:521:prj:02'
   where not exists (select 1 from proj.projects x where x.id = '22fb13a2-9d1f-d68d-405c-f1c325e94e9f'::uuid) and v_type_fac is not null;
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '10cd9e94-7d16-cb6a-236d-1f6412a83b65'::uuid, '22fb13a2-9d1f-d68d-405c-f1c325e94e9f'::uuid, null, v_d, 'status_change', 'funds_released', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 15)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:02:ev:01'
   where not exists (select 1 from proj.events x where x.id = '10cd9e94-7d16-cb6a-236d-1f6412a83b65'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '7408f60b-bb86-e612-a8a8-dca6781170e7'::uuid, '22fb13a2-9d1f-d68d-405c-f1c325e94e9f'::uuid, null, v_d, 'status_change', 'fpo_identified', null, 'Sample update from the field, awaiting review.', '{}'::jsonb, (((v_today - 1)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:521:prj:02:ev:02'
   where not exists (select 1 from proj.events x where x.id = '7408f60b-bb86-e612-a8a8-dca6781170e7'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select 'e5f2469f-520a-4442-66be-8a025bb8586f'::uuid, '22fb13a2-9d1f-d68d-405c-f1c325e94e9f'::uuid, v_d, v_v[14], 'site', 'Demo godown site (sample)', 'Sample data for demonstration (unit)', 1200000, (v_today - 30), 'demo', 'demo:521:prj:02:unit:01'
   where not exists (select 1 from proj.units x where x.id = 'e5f2469f-520a-4442-66be-8a025bb8586f'::uuid) and exists (select 1 from proj.projects y where y.id = '22fb13a2-9d1f-d68d-405c-f1c325e94e9f'::uuid);
  insert into proj.projects (id, district_id, geo_unit_id, project_type_id, programme_id, name_en, name_te, description, source_reference, sanctioned_on, start_date, sanctioned_amount, details, source_system, source_record_id)
  select '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, v_d, v_root, v_type_fac, v_prog[3], 'Demo custom hiring equipment project (sample)', null, 'Sample data for demonstration. Not a real project.', 'Sample sanction letter (demo)', (v_today - 215), (v_today - 210), 1800000, '{"gramanidhi_proposal_id":"DEMO-REF-03 (sample)","capacity_mt_per_day":6}'::jsonb, 'demo', 'demo:521:prj:03'
   where not exists (select 1 from proj.projects x where x.id = '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid) and v_type_fac is not null;
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '24b9c27a-c831-b4c4-03f5-18e7e6245874'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, null, v_d, 'status_change', 'funds_released', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 185)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:ev:01'
   where not exists (select 1 from proj.events x where x.id = '24b9c27a-c831-b4c4-03f5-18e7e6245874'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '254abf30-4979-811f-5bff-b7a38a08b202'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, null, v_d, 'status_change', 'fpo_identified', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 175)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:ev:02'
   where not exists (select 1 from proj.events x where x.id = '254abf30-4979-811f-5bff-b7a38a08b202'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '7eafea2b-279c-e232-e0a2-6c0eb4e62467'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, null, v_d, 'status_change', 'due_diligence', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 165)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:ev:03'
   where not exists (select 1 from proj.events x where x.id = '7eafea2b-279c-e232-e0a2-6c0eb4e62467'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '868ae8f8-795a-e09b-f25f-3b237400432f'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, null, v_d, 'status_change', 'dpr_approved', 'other', 'Sample delay for demonstration: estimates were re-done (demo).', '{}'::jsonb, (((v_today - 155)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:ev:04'
   where not exists (select 1 from proj.events x where x.id = '868ae8f8-795a-e09b-f25f-3b237400432f'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'faab2528-7fc4-d991-3772-13ef62905bfa'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, null, v_d, 'status_change', 'agreement', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 140)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:ev:05'
   where not exists (select 1 from proj.events x where x.id = 'faab2528-7fc4-d991-3772-13ef62905bfa'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'ad603211-b236-41fe-c217-56377deb5cb9'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, null, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 130)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:ev:06'
   where not exists (select 1 from proj.events x where x.id = 'ad603211-b236-41fe-c217-56377deb5cb9'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'f2635c2f-7e24-455a-0e4b-667999a7b392'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, null, v_d, 'status_change', 'installed', 'water_issue', 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 105)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:ev:07'
   where not exists (select 1 from proj.events x where x.id = 'f2635c2f-7e24-455a-0e4b-667999a7b392'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'd9c02045-4e43-b83a-dcb1-c633e80b6d16'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, null, v_d, 'status_change', 'operating', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 60)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:ev:08'
   where not exists (select 1 from proj.events x where x.id = 'd9c02045-4e43-b83a-dcb1-c633e80b6d16'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select 'a9277e0d-5a3b-5e5b-1aa1-aa554a1ae079'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, v_d, v_m[3], 'asset', 'Demo tractor unit (sample)', 'Sample data for demonstration (unit)', 700000, (v_today - 200), 'demo', 'demo:521:prj:03:unit:01'
   where not exists (select 1 from proj.units x where x.id = 'a9277e0d-5a3b-5e5b-1aa1-aa554a1ae079'::uuid) and exists (select 1 from proj.projects y where y.id = '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'b95a419c-7dce-6245-8355-8e6e976479a0'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, 'a9277e0d-5a3b-5e5b-1aa1-aa554a1ae079'::uuid, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 125)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:unit:01:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'b95a419c-7dce-6245-8355-8e6e976479a0'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '1da4d7f3-e8f3-edc9-d55d-c950d2dc24bf'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, 'a9277e0d-5a3b-5e5b-1aa1-aa554a1ae079'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 104)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:unit:01:ev:02'
   where not exists (select 1 from proj.events x where x.id = '1da4d7f3-e8f3-edc9-d55d-c950d2dc24bf'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '77acd27f-9ad0-0e76-19cf-f1338b5ca70f'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, 'a9277e0d-5a3b-5e5b-1aa1-aa554a1ae079'::uuid, v_d, 'status_change', 'operating', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 58)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:unit:01:ev:03'
   where not exists (select 1 from proj.events x where x.id = '77acd27f-9ad0-0e76-19cf-f1338b5ca70f'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select '8bb3607f-af20-68d4-cdde-ef5834d54ab6'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, v_d, v_m[2], 'asset', 'Demo harvester unit (sample)', 'Sample data for demonstration (unit)', 600000, (v_today - 200), 'demo', 'demo:521:prj:03:unit:02'
   where not exists (select 1 from proj.units x where x.id = '8bb3607f-af20-68d4-cdde-ef5834d54ab6'::uuid) and exists (select 1 from proj.projects y where y.id = '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'aaf5ba5a-da59-6656-6c3a-43f3cb792db5'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, '8bb3607f-af20-68d4-cdde-ef5834d54ab6'::uuid, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 120)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:unit:02:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'aaf5ba5a-da59-6656-6c3a-43f3cb792db5'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'af47d292-d6b6-612a-40db-6a9217c88070'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, '8bb3607f-af20-68d4-cdde-ef5834d54ab6'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 100)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:03:unit:02:ev:02'
   where not exists (select 1 from proj.events x where x.id = 'af47d292-d6b6-612a-40db-6a9217c88070'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, institution_id, role, source_system, source_record_id)
  select '258d4c28-5794-6540-6673-8031bd09c96a'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'institution', 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid, 'implementing_body', 'demo', 'demo:521:prj:01:link:fpo'
   where not exists (select 1 from proj.links x where x.id = '258d4c28-5794-6540-6673-8031bd09c96a'::uuid) and exists (select 1 from proj.projects y where y.id = 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, programme_id, role, source_system, source_record_id)
  select '8b767700-9206-3005-4454-75012b58e24a'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'programme', v_prog[1], 'funded_by', 'demo', 'demo:521:prj:01:link:programme'
   where not exists (select 1 from proj.links x where x.id = '8b767700-9206-3005-4454-75012b58e24a'::uuid) and exists (select 1 from proj.projects y where y.id = 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid) and v_prog[1] is not null;
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, chc_centre_id, role, source_system, source_record_id)
  select 'ca673b68-1c3d-7411-54a0-0846e7e0fabe'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'chc_centre', '4b869d15-b59d-b5da-2b2f-9abe2e0813f8'::uuid, 'delivery_point', 'demo', 'demo:521:prj:01:link:chc'
   where not exists (select 1 from proj.links x where x.id = 'ca673b68-1c3d-7411-54a0-0846e7e0fabe'::uuid) and exists (select 1 from proj.projects y where y.id = 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, ifc_cluster_id, role, source_system, source_record_id)
  select 'a4647bbd-8097-c1e4-71aa-acd4a8bc4230'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'ifc_cluster', 'bcd810d8-0333-e219-5cfc-00bdd17e7490'::uuid, 'located_in', 'demo', 'demo:521:prj:01:link:ifc'
   where not exists (select 1 from proj.links x where x.id = 'a4647bbd-8097-c1e4-71aa-acd4a8bc4230'::uuid) and exists (select 1 from proj.projects y where y.id = 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, object_geo_unit_id, role, source_system, source_record_id)
  select 'ed86b3e1-36db-0efc-6eb0-3940f15a129d'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'geo_unit', v_v[2], 'location', 'demo', 'demo:521:prj:01:link:place'
   where not exists (select 1 from proj.links x where x.id = 'ed86b3e1-36db-0efc-6eb0-3940f15a129d'::uuid) and exists (select 1 from proj.projects y where y.id = 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, institution_id, role, source_system, source_record_id)
  select '05a2a01f-00f1-1210-ec5b-a6cdfdae8488'::uuid, '22fb13a2-9d1f-d68d-405c-f1c325e94e9f'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'institution', '3c51a551-8a50-4951-9718-8719047e51a2'::uuid, 'fund_recipient', 'demo', 'demo:521:prj:02:link:ms'
   where not exists (select 1 from proj.links x where x.id = '05a2a01f-00f1-1210-ec5b-a6cdfdae8488'::uuid) and exists (select 1 from proj.projects y where y.id = '22fb13a2-9d1f-d68d-405c-f1c325e94e9f'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, object_geo_unit_id, role, source_system, source_record_id)
  select 'f64657cb-e9b6-e4bf-3e90-16dcf78142f2'::uuid, '22fb13a2-9d1f-d68d-405c-f1c325e94e9f'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'geo_unit', v_m[3], 'coverage', 'demo', 'demo:521:prj:02:link:place'
   where not exists (select 1 from proj.links x where x.id = 'f64657cb-e9b6-e4bf-3e90-16dcf78142f2'::uuid) and exists (select 1 from proj.projects y where y.id = '22fb13a2-9d1f-d68d-405c-f1c325e94e9f'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, institution_id, role, members_covered, source_system, source_record_id)
  select '4ad06552-e6d0-2409-d022-a15f23ff5383'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'institution', '48b363d2-7935-6829-c3cc-c973e153aaf9'::uuid, 'beneficiary', 120, 'demo', 'demo:521:prj:03:link:vo'
   where not exists (select 1 from proj.links x where x.id = '4ad06552-e6d0-2409-d022-a15f23ff5383'::uuid) and exists (select 1 from proj.projects y where y.id = '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, programme_id, role, source_system, source_record_id)
  select '455ab9aa-824d-cd2f-591a-14934524feec'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'programme', v_prog[3], 'counts_towards', 'demo', 'demo:521:prj:03:link:programme'
   where not exists (select 1 from proj.links x where x.id = '455ab9aa-824d-cd2f-591a-14934524feec'::uuid) and exists (select 1 from proj.projects y where y.id = '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid) and v_prog[3] is not null;
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, ifc_cluster_id, role, source_system, source_record_id)
  select '7f65fa37-b08e-c21c-e8ad-cb94fad38107'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'ifc_cluster', '9737ae4a-3f95-af7d-470f-ccde15f43799'::uuid, 'covers', 'demo', 'demo:521:prj:03:link:ifc'
   where not exists (select 1 from proj.links x where x.id = '7f65fa37-b08e-c21c-e8ad-cb94fad38107'::uuid) and exists (select 1 from proj.projects y where y.id = '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, chc_centre_id, role, source_system, source_record_id)
  select '51df0f61-6c8f-5d20-2202-d4dd92bd19c3'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'chc_centre', 'ea585893-b492-0777-6960-2058ce2c5b1a'::uuid, 'created_by_project', 'demo', 'demo:521:prj:03:link:chc'
   where not exists (select 1 from proj.links x where x.id = '51df0f61-6c8f-5d20-2202-d4dd92bd19c3'::uuid) and exists (select 1 from proj.projects y where y.id = '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid);
  update chc.equipment set unit_id = 'a9277e0d-5a3b-5e5b-1aa1-aa554a1ae079'::uuid where id = 'dfeb76a6-b10d-05bb-d2c7-876e38934eb4'::uuid and unit_id is null
     and exists (select 1 from proj.units y where y.id = 'a9277e0d-5a3b-5e5b-1aa1-aa554a1ae079'::uuid);

  -- Women entrepreneurs pipeline: individual enterprises across the stages, each linked to a demo SHG (no names).
  insert into proj.projects (id, district_id, geo_unit_id, project_type_id, programme_id, name_en, name_te, description, source_reference, sanctioned_on, start_date, sanctioned_amount, details, source_system, source_record_id)
  select 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_root, v_type_ent, null, 'Demo women entrepreneurs pipeline (sample)', 'డెమో మహిళా వ్యవస్థాపకుల పైప్‌లైన్ (నమూనా)', 'Sample data for demonstration. Enterprises are known by their code only.', null, null, (v_today - 240), null, '{}'::jsonb, 'demo', 'demo:521:prj:ent'
   where not exists (select 1 from proj.projects x where x.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid) and v_type_ent is not null;
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '324bc7bc-9ef0-90a4-5d2e-b2f5191de648'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_v[1], 'individual_enterprise', null, 'agriculture', 'Sample agriculture enterprise (demo)', true, 300000, null, null, (v_today - 68), 'demo', 'demo:521:prj:ent:unit:01'
   where not exists (select 1 from proj.units x where x.id = '324bc7bc-9ef0-90a4-5d2e-b2f5191de648'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '27dae026-e26f-6912-d2d5-d54a674edd02'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '324bc7bc-9ef0-90a4-5d2e-b2f5191de648'::uuid, v_d, 'institution', 'd6a9f0c1-4938-9554-399c-184b105037b4'::uuid, 'enterprise_shg', (v_today - 68), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:01:shg'
   where not exists (select 1 from proj.links x where x.id = '27dae026-e26f-6912-d2d5-d54a674edd02'::uuid) and exists (select 1 from proj.units y where y.id = '324bc7bc-9ef0-90a4-5d2e-b2f5191de648'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '298f0767-9ece-f748-f43f-ae71c326460b'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_v[3], 'individual_enterprise', null, 'livestock', 'Sample livestock enterprise (demo)', true, 60000, null, null, (v_today - 76), 'demo', 'demo:521:prj:ent:unit:02'
   where not exists (select 1 from proj.units x where x.id = '298f0767-9ece-f748-f43f-ae71c326460b'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '48632cac-c601-3290-24ce-78d41c81582c'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '298f0767-9ece-f748-f43f-ae71c326460b'::uuid, v_d, 'institution', '16a760a6-e796-507c-6c94-6b876dcefab1'::uuid, 'enterprise_shg', (v_today - 76), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:02:shg'
   where not exists (select 1 from proj.links x where x.id = '48632cac-c601-3290-24ce-78d41c81582c'::uuid) and exists (select 1 from proj.units y where y.id = '298f0767-9ece-f748-f43f-ae71c326460b'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '1ce3fcbf-1f1d-44a0-d078-d7a829ac209f'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_v[5], 'individual_enterprise', null, 'manufacturing', 'Sample manufacturing enterprise (demo)', false, 210000, null, null, (v_today - 84), 'demo', 'demo:521:prj:ent:unit:03'
   where not exists (select 1 from proj.units x where x.id = '1ce3fcbf-1f1d-44a0-d078-d7a829ac209f'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '3db939df-42f5-bcc9-0140-5e2d4ffccfc6'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '1ce3fcbf-1f1d-44a0-d078-d7a829ac209f'::uuid, v_d, 'institution', '340d09e3-9897-dfa3-97a1-4966f68635ba'::uuid, 'enterprise_shg', (v_today - 84), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:03:shg'
   where not exists (select 1 from proj.links x where x.id = '3db939df-42f5-bcc9-0140-5e2d4ffccfc6'::uuid) and exists (select 1 from proj.units y where y.id = '1ce3fcbf-1f1d-44a0-d078-d7a829ac209f'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '93d4d466-00be-ad61-02e2-ede88375e12e'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_v[5], 'individual_enterprise', null, 'horticulture', 'Sample horticulture enterprise (demo)', true, 90000, null, null, (v_today - 92), 'demo', 'demo:521:prj:ent:unit:04'
   where not exists (select 1 from proj.units x where x.id = '93d4d466-00be-ad61-02e2-ede88375e12e'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'd270c376-f80b-4cf9-9a20-1af982cd3634'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '93d4d466-00be-ad61-02e2-ede88375e12e'::uuid, v_d, 'institution', '8162e31f-124b-9574-8a71-399c9bf22071'::uuid, 'enterprise_shg', (v_today - 92), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:04:shg'
   where not exists (select 1 from proj.links x where x.id = 'd270c376-f80b-4cf9-9a20-1af982cd3634'::uuid) and exists (select 1 from proj.units y where y.id = '93d4d466-00be-ad61-02e2-ede88375e12e'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '13d8cd23-e94a-49ed-92ec-3c3f88ecc5d5'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_v[7], 'individual_enterprise', null, 'services', 'Sample services enterprise (demo)', true, 120000, null, null, (v_today - 100), 'demo', 'demo:521:prj:ent:unit:05'
   where not exists (select 1 from proj.units x where x.id = '13d8cd23-e94a-49ed-92ec-3c3f88ecc5d5'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'c6ba7987-2920-331c-a74e-15366a212da7'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '13d8cd23-e94a-49ed-92ec-3c3f88ecc5d5'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Loan sanctioned (sample update, awaiting review).', '{}'::jsonb, (((v_today - 3)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:521:prj:ent:unit:05:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'c6ba7987-2920-331c-a74e-15366a212da7'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '3db860e7-f6b8-65dd-e415-fd88c7ec86d3'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '13d8cd23-e94a-49ed-92ec-3c3f88ecc5d5'::uuid, v_d, 'institution', 'b4a8be7d-9260-129d-25a4-d6d909345a44'::uuid, 'enterprise_shg', (v_today - 100), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:05:shg'
   where not exists (select 1 from proj.links x where x.id = '3db860e7-f6b8-65dd-e415-fd88c7ec86d3'::uuid) and exists (select 1 from proj.units y where y.id = '13d8cd23-e94a-49ed-92ec-3c3f88ecc5d5'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '7f693662-1e06-e863-c33d-73be14630253'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_v[9], 'individual_enterprise', null, 'fisheries', 'Sample fisheries enterprise (demo)', false, 250000, null, null, (v_today - 108), 'demo', 'demo:521:prj:ent:unit:06'
   where not exists (select 1 from proj.units x where x.id = '7f693662-1e06-e863-c33d-73be14630253'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '680af749-1aff-8055-5e6b-95eb40de529a'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '7f693662-1e06-e863-c33d-73be14630253'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Loan sanctioned (sample update, awaiting review).', '{}'::jsonb, (((v_today - 3)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:521:prj:ent:unit:06:ev:01'
   where not exists (select 1 from proj.events x where x.id = '680af749-1aff-8055-5e6b-95eb40de529a'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '09d45f27-6310-04bd-e1d7-7b8d17748fb6'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '7f693662-1e06-e863-c33d-73be14630253'::uuid, v_d, 'institution', '1bf110f3-86b1-8e14-1ca1-a87b8cd1e510'::uuid, 'enterprise_shg', (v_today - 108), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:06:shg'
   where not exists (select 1 from proj.links x where x.id = '09d45f27-6310-04bd-e1d7-7b8d17748fb6'::uuid) and exists (select 1 from proj.units y where y.id = '7f693662-1e06-e863-c33d-73be14630253'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '6add6c6d-0053-aad8-7541-7181b3c748fc'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_v[11], 'individual_enterprise', null, 'trading', 'Sample trading enterprise (demo)', true, 240000, 180000, v_credit[1], (v_today - 116), 'demo', 'demo:521:prj:ent:unit:07'
   where not exists (select 1 from proj.units x where x.id = '6add6c6d-0053-aad8-7541-7181b3c748fc'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '5ed3e9c6-6248-38c8-4de3-d190b96b3b09'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '6add6c6d-0053-aad8-7541-7181b3c748fc'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 96)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:07:ev:01'
   where not exists (select 1 from proj.events x where x.id = '5ed3e9c6-6248-38c8-4de3-d190b96b3b09'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '09293605-33da-1b1e-b3ba-49a356f0f6f3'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '6add6c6d-0053-aad8-7541-7181b3c748fc'::uuid, v_d, 'institution', '33eb1419-eb4c-821e-d222-f3e86fe77744'::uuid, 'enterprise_shg', (v_today - 116), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:07:shg'
   where not exists (select 1 from proj.links x where x.id = '09293605-33da-1b1e-b3ba-49a356f0f6f3'::uuid) and exists (select 1 from proj.units y where y.id = '6add6c6d-0053-aad8-7541-7181b3c748fc'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '85b57487-1c82-0d96-110f-b7f0da00dbe8'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_v[11], 'individual_enterprise', null, 'sericulture', 'Sample sericulture enterprise (demo)', true, 50000, 190000, v_credit[1], (v_today - 124), 'demo', 'demo:521:prj:ent:unit:08'
   where not exists (select 1 from proj.units x where x.id = '85b57487-1c82-0d96-110f-b7f0da00dbe8'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '36bbd7a0-0b46-da6e-fcab-e840f316c606'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '85b57487-1c82-0d96-110f-b7f0da00dbe8'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 104)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:08:ev:01'
   where not exists (select 1 from proj.events x where x.id = '36bbd7a0-0b46-da6e-fcab-e840f316c606'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '4eb10098-6d75-a14b-9c4d-1a7c5ac462c5'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '85b57487-1c82-0d96-110f-b7f0da00dbe8'::uuid, v_d, 'institution', '88abebeb-48f9-48fc-adb0-c5345d223470'::uuid, 'enterprise_shg', (v_today - 124), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:08:shg'
   where not exists (select 1 from proj.links x where x.id = '4eb10098-6d75-a14b-9c4d-1a7c5ac462c5'::uuid) and exists (select 1 from proj.units y where y.id = '85b57487-1c82-0d96-110f-b7f0da00dbe8'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '71242c8a-4e7f-ab84-db80-c0ac8328671f'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_v[13], 'individual_enterprise', null, 'apiculture', 'Sample apiculture enterprise (demo)', false, 110000, 60000, v_credit[1], (v_today - 132), 'demo', 'demo:521:prj:ent:unit:09'
   where not exists (select 1 from proj.units x where x.id = '71242c8a-4e7f-ab84-db80-c0ac8328671f'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '1e06a1c0-dcd9-858d-4397-3017bb0ca37a'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '71242c8a-4e7f-ab84-db80-c0ac8328671f'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 112)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:09:ev:01'
   where not exists (select 1 from proj.events x where x.id = '1e06a1c0-dcd9-858d-4397-3017bb0ca37a'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '640ba36c-c9eb-f294-61e5-3ebae2d2b867'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '71242c8a-4e7f-ab84-db80-c0ac8328671f'::uuid, v_d, 'status_change', 'dropped', 'fund_lapse', 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 92)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:09:ev:02'
   where not exists (select 1 from proj.events x where x.id = '640ba36c-c9eb-f294-61e5-3ebae2d2b867'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '34a842f0-0654-ca19-89ab-bc8b614e47da'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '71242c8a-4e7f-ab84-db80-c0ac8328671f'::uuid, v_d, 'institution', 'cde3e5db-c40b-cf69-77e0-bf300c3b0388'::uuid, 'enterprise_shg', (v_today - 132), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:09:shg'
   where not exists (select 1 from proj.links x where x.id = '34a842f0-0654-ca19-89ab-bc8b614e47da'::uuid) and exists (select 1 from proj.units y where y.id = '71242c8a-4e7f-ab84-db80-c0ac8328671f'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '7167da25-a87b-9ef3-3e81-bb41564edc2a'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_v[15], 'individual_enterprise', null, 'agriculture', 'Sample agriculture enterprise (demo)', true, 170000, 180000, v_credit[1], (v_today - 140), 'demo', 'demo:521:prj:ent:unit:10'
   where not exists (select 1 from proj.units x where x.id = '7167da25-a87b-9ef3-3e81-bb41564edc2a'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'f9d368d4-674b-565c-eb8c-ea4961525fdd'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '7167da25-a87b-9ef3-3e81-bb41564edc2a'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 120)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:10:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'f9d368d4-674b-565c-eb8c-ea4961525fdd'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '43ecb7da-eb2c-03a6-f083-72f54d72151d'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '7167da25-a87b-9ef3-3e81-bb41564edc2a'::uuid, v_d, 'status_change', 'grounded', null, 'Asset grounded (sample update, awaiting review).', '{}'::jsonb, (((v_today - 2)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:521:prj:ent:unit:10:ev:02'
   where not exists (select 1 from proj.events x where x.id = '43ecb7da-eb2c-03a6-f083-72f54d72151d'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'b7e5d8b3-7e33-d1ba-cdd7-3020d0987bb4'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '7167da25-a87b-9ef3-3e81-bb41564edc2a'::uuid, v_d, 'institution', 'ced413ea-db6d-abb8-094f-300e3c1c187b'::uuid, 'enterprise_shg', (v_today - 140), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:10:shg'
   where not exists (select 1 from proj.links x where x.id = 'b7e5d8b3-7e33-d1ba-cdd7-3020d0987bb4'::uuid) and exists (select 1 from proj.units y where y.id = '7167da25-a87b-9ef3-3e81-bb41564edc2a'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '0a57c7e0-2a6e-4ee0-d6c7-5f04ba8d2329'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_v[17], 'individual_enterprise', null, 'livestock', 'Sample livestock enterprise (demo)', true, 260000, 130000, v_credit[1], (v_today - 148), 'demo', 'demo:521:prj:ent:unit:11'
   where not exists (select 1 from proj.units x where x.id = '0a57c7e0-2a6e-4ee0-d6c7-5f04ba8d2329'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '942746c8-b574-07fc-b95d-a0ed439a5b41'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '0a57c7e0-2a6e-4ee0-d6c7-5f04ba8d2329'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 128)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:11:ev:01'
   where not exists (select 1 from proj.events x where x.id = '942746c8-b574-07fc-b95d-a0ed439a5b41'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'c3722c6c-4412-cd65-0749-123c5d3f5a8c'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '0a57c7e0-2a6e-4ee0-d6c7-5f04ba8d2329'::uuid, v_d, 'status_change', 'grounded', null, 'Asset grounded (sample update, awaiting review).', '{}'::jsonb, (((v_today - 2)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:521:prj:ent:unit:11:ev:02'
   where not exists (select 1 from proj.events x where x.id = 'c3722c6c-4412-cd65-0749-123c5d3f5a8c'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'f9cb7bd1-6988-cf40-b5e3-9edceb96f453'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '0a57c7e0-2a6e-4ee0-d6c7-5f04ba8d2329'::uuid, v_d, 'institution', '4df3f134-d295-7f86-3dfe-ae87063b313a'::uuid, 'enterprise_shg', (v_today - 148), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:11:shg'
   where not exists (select 1 from proj.links x where x.id = 'f9cb7bd1-6988-cf40-b5e3-9edceb96f453'::uuid) and exists (select 1 from proj.units y where y.id = '0a57c7e0-2a6e-4ee0-d6c7-5f04ba8d2329'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '55341880-1854-b435-0cf6-6d91ce0b131c'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_v[17], 'individual_enterprise', null, 'manufacturing', 'Sample manufacturing enterprise (demo)', false, 150000, 170000, v_credit[1], (v_today - 156), 'demo', 'demo:521:prj:ent:unit:12'
   where not exists (select 1 from proj.units x where x.id = '55341880-1854-b435-0cf6-6d91ce0b131c'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'e216afe2-4560-be98-fb32-3fa15314a6c9'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '55341880-1854-b435-0cf6-6d91ce0b131c'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 136)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:12:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'e216afe2-4560-be98-fb32-3fa15314a6c9'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '178eba59-21e8-a523-7aab-7a20fd4d8d67'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '55341880-1854-b435-0cf6-6d91ce0b131c'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 111)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:12:ev:02'
   where not exists (select 1 from proj.events x where x.id = '178eba59-21e8-a523-7aab-7a20fd4d8d67'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '139ace09-c460-b8dd-e1c9-6300a2721973'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '55341880-1854-b435-0cf6-6d91ce0b131c'::uuid, v_d, 'institution', '6442b4f1-fcf4-f76a-cb47-4dca1f89bbc6'::uuid, 'enterprise_shg', (v_today - 156), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:12:shg'
   where not exists (select 1 from proj.links x where x.id = '139ace09-c460-b8dd-e1c9-6300a2721973'::uuid) and exists (select 1 from proj.units y where y.id = '55341880-1854-b435-0cf6-6d91ce0b131c'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '52ba90db-50e4-99bb-70db-b509bc97b62d'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_v[19], 'individual_enterprise', null, 'horticulture', 'Sample horticulture enterprise (demo)', true, 130000, 120000, v_credit[1], (v_today - 164), 'demo', 'demo:521:prj:ent:unit:13'
   where not exists (select 1 from proj.units x where x.id = '52ba90db-50e4-99bb-70db-b509bc97b62d'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'c385c032-b2b2-d87b-bac5-23afe6543841'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '52ba90db-50e4-99bb-70db-b509bc97b62d'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 144)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:13:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'c385c032-b2b2-d87b-bac5-23afe6543841'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '0373a1c5-d6a0-ccd3-cc5a-fd68f3d06d12'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '52ba90db-50e4-99bb-70db-b509bc97b62d'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 119)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:13:ev:02'
   where not exists (select 1 from proj.events x where x.id = '0373a1c5-d6a0-ccd3-cc5a-fd68f3d06d12'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '47156eda-7df2-a4f5-6a78-79524405d1c9'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '52ba90db-50e4-99bb-70db-b509bc97b62d'::uuid, v_d, 'institution', '87d3126f-5cea-ed34-b401-93323bb0fe7d'::uuid, 'enterprise_shg', (v_today - 164), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:13:shg'
   where not exists (select 1 from proj.links x where x.id = '47156eda-7df2-a4f5-6a78-79524405d1c9'::uuid) and exists (select 1 from proj.units y where y.id = '52ba90db-50e4-99bb-70db-b509bc97b62d'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '389fe439-6fed-a7dc-9397-ee60f4e2dafe'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_v[21], 'individual_enterprise', null, 'services', 'Sample services enterprise (demo)', true, 110000, 170000, v_credit[1], (v_today - 172), 'demo', 'demo:521:prj:ent:unit:14'
   where not exists (select 1 from proj.units x where x.id = '389fe439-6fed-a7dc-9397-ee60f4e2dafe'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '06491c5b-122b-57d9-58a1-bddafb2293d3'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '389fe439-6fed-a7dc-9397-ee60f4e2dafe'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 152)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:14:ev:01'
   where not exists (select 1 from proj.events x where x.id = '06491c5b-122b-57d9-58a1-bddafb2293d3'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'a612ed83-ab31-038d-dd3b-d5ee68f084cb'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '389fe439-6fed-a7dc-9397-ee60f4e2dafe'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 127)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:14:ev:02'
   where not exists (select 1 from proj.events x where x.id = 'a612ed83-ab31-038d-dd3b-d5ee68f084cb'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'a852bcaa-09da-306a-a055-46208498e7cf'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, '389fe439-6fed-a7dc-9397-ee60f4e2dafe'::uuid, v_d, 'institution', 'f7b1836a-d0e7-b903-251c-657de80aaa5e'::uuid, 'enterprise_shg', (v_today - 172), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:14:shg'
   where not exists (select 1 from proj.links x where x.id = 'a852bcaa-09da-306a-a055-46208498e7cf'::uuid) and exists (select 1 from proj.units y where y.id = '389fe439-6fed-a7dc-9397-ee60f4e2dafe'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select 'bb9d281b-30b7-f7c0-f9de-7d1c0d33c189'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_v[23], 'individual_enterprise', null, 'fisheries', 'Sample fisheries enterprise (demo)', false, 170000, 140000, v_credit[1], (v_today - 180), 'demo', 'demo:521:prj:ent:unit:15'
   where not exists (select 1 from proj.units x where x.id = 'bb9d281b-30b7-f7c0-f9de-7d1c0d33c189'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '9fd67bf2-b771-b8c3-85bd-84934f687c29'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, 'bb9d281b-30b7-f7c0-f9de-7d1c0d33c189'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 160)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:15:ev:01'
   where not exists (select 1 from proj.events x where x.id = '9fd67bf2-b771-b8c3-85bd-84934f687c29'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'e20bba86-58ad-1a58-afdc-f153ad33fa36'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, 'bb9d281b-30b7-f7c0-f9de-7d1c0d33c189'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 135)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:15:ev:02'
   where not exists (select 1 from proj.events x where x.id = 'e20bba86-58ad-1a58-afdc-f153ad33fa36'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '11ea14e4-6a2c-d285-1940-f5fde54d6aba'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, 'bb9d281b-30b7-f7c0-f9de-7d1c0d33c189'::uuid, v_d, 'institution', '12b680c0-4d4b-7783-2484-8214b1ca4515'::uuid, 'enterprise_shg', (v_today - 180), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:15:shg'
   where not exists (select 1 from proj.links x where x.id = '11ea14e4-6a2c-d285-1940-f5fde54d6aba'::uuid) and exists (select 1 from proj.units y where y.id = 'bb9d281b-30b7-f7c0-f9de-7d1c0d33c189'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select 'e198b5ca-5275-b2ff-1b9e-6812b0d0d15e'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_v[23], 'individual_enterprise', null, 'trading', 'Sample trading enterprise (demo)', true, 120000, null, null, (v_today - 188), 'demo', 'demo:521:prj:ent:unit:16'
   where not exists (select 1 from proj.units x where x.id = 'e198b5ca-5275-b2ff-1b9e-6812b0d0d15e'::uuid) and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '3477a26b-7f12-5fa8-ec89-68df60dd442c'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, 'e198b5ca-5275-b2ff-1b9e-6812b0d0d15e'::uuid, v_d, 'status_change', 'on_hold', 'beneficiary_not_interested', 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 158)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:521:prj:ent:unit:16:ev:01'
   where not exists (select 1 from proj.events x where x.id = '3477a26b-7f12-5fa8-ec89-68df60dd442c'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '387fd99c-ac24-86b7-6f26-958ea0636fb3'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, 'e198b5ca-5275-b2ff-1b9e-6812b0d0d15e'::uuid, v_d, 'institution', 'a365cd2e-4a78-39f6-9c81-97f5ad1fe720'::uuid, 'enterprise_shg', (v_today - 188), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:unit:16:shg'
   where not exists (select 1 from proj.links x where x.id = '387fd99c-ac24-86b7-6f26-958ea0636fb3'::uuid) and exists (select 1 from proj.units y where y.id = 'e198b5ca-5275-b2ff-1b9e-6812b0d0d15e'::uuid);

  -- Assignments: only to people who already hold a current role in the district (looked up; skipped when none).
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select 'cb42eb9b-5e2c-7d3b-abff-19e45a9fac6c'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, v_d, v_owner, 'owner', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:521:prj:01:as:owner'
   where not exists (select 1 from proj.assignments x where x.id = 'cb42eb9b-5e2c-7d3b-abff-19e45a9fac6c'::uuid) and v_owner is not null and exists (select 1 from proj.projects y where y.id = 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '76881892-b24c-e428-2c0c-5957be0d8739'::uuid, 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, v_d, v_reviewer, 'reviewer', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:521:prj:01:as:reviewer'
   where not exists (select 1 from proj.assignments x where x.id = '76881892-b24c-e428-2c0c-5957be0d8739'::uuid) and v_reviewer is not null and exists (select 1 from proj.projects y where y.id = 'ede96a17-4f06-3158-c382-a1e72754c31e'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '1b8b5e74-4580-f4ba-1962-5b300f2dd980'::uuid, '22fb13a2-9d1f-d68d-405c-f1c325e94e9f'::uuid, v_d, v_owner, 'owner', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:521:prj:02:as:owner'
   where not exists (select 1 from proj.assignments x where x.id = '1b8b5e74-4580-f4ba-1962-5b300f2dd980'::uuid) and v_owner is not null and exists (select 1 from proj.projects y where y.id = '22fb13a2-9d1f-d68d-405c-f1c325e94e9f'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select 'a5217575-b73c-6e39-36ef-1802cd0e41a4'::uuid, '22fb13a2-9d1f-d68d-405c-f1c325e94e9f'::uuid, v_d, v_reviewer, 'reviewer', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:521:prj:02:as:reviewer'
   where not exists (select 1 from proj.assignments x where x.id = 'a5217575-b73c-6e39-36ef-1802cd0e41a4'::uuid) and v_reviewer is not null and exists (select 1 from proj.projects y where y.id = '22fb13a2-9d1f-d68d-405c-f1c325e94e9f'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '157d22b2-1022-6354-b07a-dbe6789f87ca'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, v_d, v_owner, 'owner', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:521:prj:03:as:owner'
   where not exists (select 1 from proj.assignments x where x.id = '157d22b2-1022-6354-b07a-dbe6789f87ca'::uuid) and v_owner is not null and exists (select 1 from proj.projects y where y.id = '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select 'a2f614be-6f64-d943-ecce-798c9e23d9be'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, v_d, v_reviewer, 'reviewer', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:521:prj:03:as:reviewer'
   where not exists (select 1 from proj.assignments x where x.id = 'a2f614be-6f64-d943-ecce-798c9e23d9be'::uuid) and v_reviewer is not null and exists (select 1 from proj.projects y where y.id = '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select 'd7cfa468-e409-1cce-88ac-82b6c420832d'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_owner, 'owner', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:as:owner'
   where not exists (select 1 from proj.assignments x where x.id = 'd7cfa468-e409-1cce-88ac-82b6c420832d'::uuid) and v_owner is not null and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '711932e1-4a8f-21b0-cdb6-450b242b9e6c'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid, v_d, v_reviewer, 'reviewer', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:521:prj:ent:as:reviewer'
   where not exists (select 1 from proj.assignments x where x.id = '711932e1-4a8f-21b0-cdb6-450b242b9e6c'::uuid) and v_reviewer is not null and exists (select 1 from proj.projects y where y.id = 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid);

  -- Legs and milestones are written by the spine from the template; tag them as demo rows of their demo project.
  update proj.legs l set source_system = 'demo', source_record_id = 'demo:521:leg:' || l.project_id::text || ':' || l.key
   where l.project_id in ('ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, '22fb13a2-9d1f-d68d-405c-f1c325e94e9f'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid) and l.source_system is distinct from 'demo';
  update proj.milestones m set source_system = 'demo', source_record_id = 'demo:521:milestone:' || m.project_id::text || ':' || coalesce(m.unit_id::text, 'project') || ':' || m.code
   where m.project_id in ('ede96a17-4f06-3158-c382-a1e72754c31e'::uuid, '22fb13a2-9d1f-d68d-405c-f1c325e94e9f'::uuid, '17e9eb08-ddd7-54ba-4ab2-4d519560e0a0'::uuid, 'b3dbd992-40be-02fc-79b0-29eddcb19fd1'::uuid) and m.source_system is distinct from 'demo';

  -- Produce and buyers: buyers, lots in draft and checked states (none published unless serp.demo_with_public = on), enquiries with matches.
  insert into mkt.buyers (id, district_id, name, buyer_type, place, contact_email, website, notes, source_system, source_record_id)
  select 'f8884c7b-0d33-63d7-a1be-c2f1978bb51b'::uuid, v_d, 'Demo buyer 01 — sample traders', 'trader', 'Sample place (demo)', 'demo.buyer01@example.com', null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:buyer:01'
   where not exists (select 1 from mkt.buyers x where x.id = 'f8884c7b-0d33-63d7-a1be-c2f1978bb51b'::uuid) and not exists (select 1 from mkt.buyers y where y.district_id = v_d and lower(btrim(y.name)) = lower('Demo buyer 01 — sample traders') and y.deleted_at is null);
  insert into mkt.buyers (id, district_id, name, buyer_type, place, contact_email, website, notes, source_system, source_record_id)
  select '53d964b9-34a0-1876-2ead-8dd9fdd3e086'::uuid, v_d, 'Demo buyer 02 — sample processors', 'processor', 'Sample place (demo)', 'demo.buyer02@example.com', null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:buyer:02'
   where not exists (select 1 from mkt.buyers x where x.id = '53d964b9-34a0-1876-2ead-8dd9fdd3e086'::uuid) and not exists (select 1 from mkt.buyers y where y.district_id = v_d and lower(btrim(y.name)) = lower('Demo buyer 02 — sample processors') and y.deleted_at is null);
  insert into mkt.buyers (id, district_id, name, buyer_type, place, contact_email, website, notes, source_system, source_record_id)
  select '555eec69-e2ec-2ac2-eb34-639001d17d89'::uuid, v_d, 'Demo buyer 03 — sample retail chain', 'retailer', 'Sample place (demo)', 'demo.buyer03@example.com', null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:buyer:03'
   where not exists (select 1 from mkt.buyers x where x.id = '555eec69-e2ec-2ac2-eb34-639001d17d89'::uuid) and not exists (select 1 from mkt.buyers y where y.district_id = v_d and lower(btrim(y.name)) = lower('Demo buyer 03 — sample retail chain') and y.deleted_at is null);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, trust_level, source_system, source_record_id)
  select '2c6fd394-6a4a-4141-4b33-e4be6f7fa12b'::uuid, v_d, v_m[1], v_ck[1], v_c[1], case when v_ck[1] = 'service' then null else 'expected' end, case when v_ck[1] <> 'service' and 'expected' = 'expected' then 40 end, case when v_ck[1] <> 'service' and 'expected' = 'expected' then 60 end, case when v_ck[1] <> 'service' and 'expected' = 'stock' then 60 end, case when v_ck[1] = 'service' then 'Sample capacity (demo)' end, 'Demo variety A (sample)', '{1,2,3}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration', 'draft', null, null, 'reported', 'demo', 'demo:521:mkt:lot:01'
   where not exists (select 1 from mkt.lots x where x.id = '2c6fd394-6a4a-4141-4b33-e4be6f7fa12b'::uuid) and v_c[1] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select 'da8ba0ba-f898-b62b-2003-0621aa590ceb'::uuid, '2c6fd394-6a4a-4141-4b33-e4be6f7fa12b'::uuid, 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:lot:01:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = 'da8ba0ba-f898-b62b-2003-0621aa590ceb'::uuid) and exists (select 1 from mkt.lots y where y.id = '2c6fd394-6a4a-4141-4b33-e4be6f7fa12b'::uuid);
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '6d458462-a00f-f4e3-4cac-807a24966f82'::uuid, '2c6fd394-6a4a-4141-4b33-e4be6f7fa12b'::uuid, 'd6a9f0c1-4938-9554-399c-184b105037b4'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:lot:01:producer:02'
   where not exists (select 1 from mkt.lot_producers x where x.id = '6d458462-a00f-f4e3-4cac-807a24966f82'::uuid) and exists (select 1 from mkt.lots y where y.id = '2c6fd394-6a4a-4141-4b33-e4be6f7fa12b'::uuid);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, trust_level, source_system, source_record_id)
  select 'acbe7b22-0de8-ad98-b4a3-d5ece427a253'::uuid, v_d, v_m[1], v_ck[2], v_c[2], case when v_ck[2] = 'service' then null else 'stock' end, case when v_ck[2] <> 'service' and 'stock' = 'expected' then 0 end, case when v_ck[2] <> 'service' and 'stock' = 'expected' then 12 end, case when v_ck[2] <> 'service' and 'stock' = 'stock' then 12 end, case when v_ck[2] = 'service' then 'Sample capacity (demo)' end, 'Demo variety B (sample)', '{11,12,1,2}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration', 'draft', now(), 'Sample check (demo)', 'verified', 'demo', 'demo:521:mkt:lot:02'
   where not exists (select 1 from mkt.lots x where x.id = 'acbe7b22-0de8-ad98-b4a3-d5ece427a253'::uuid) and v_c[2] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '42346311-f661-d506-27bc-633f602dbf12'::uuid, 'acbe7b22-0de8-ad98-b4a3-d5ece427a253'::uuid, '3cc65c4a-ed29-0d9b-663e-af547dea16b8'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:lot:02:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = '42346311-f661-d506-27bc-633f602dbf12'::uuid) and exists (select 1 from mkt.lots y where y.id = 'acbe7b22-0de8-ad98-b4a3-d5ece427a253'::uuid);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, trust_level, source_system, source_record_id)
  select 'fc85b182-60e9-5a23-fdbf-1b691d2266a9'::uuid, v_d, v_m[2], v_ck[3], v_c[3], case when v_ck[3] = 'service' then null else 'expected' end, case when v_ck[3] <> 'service' and 'expected' = 'expected' then 5 end, case when v_ck[3] <> 'service' and 'expected' = 'expected' then 8 end, case when v_ck[3] <> 'service' and 'expected' = 'stock' then 8 end, case when v_ck[3] = 'service' then 'Sample capacity (demo)' end, 'Demo variety C (sample)', '{3,4,5}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration', 'draft', null, null, 'reported', 'demo', 'demo:521:mkt:lot:03'
   where not exists (select 1 from mkt.lots x where x.id = 'fc85b182-60e9-5a23-fdbf-1b691d2266a9'::uuid) and v_c[3] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '46bd484b-9c22-33f2-5b90-e2d5ce0e4d2d'::uuid, 'fc85b182-60e9-5a23-fdbf-1b691d2266a9'::uuid, '16a760a6-e796-507c-6c94-6b876dcefab1'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:lot:03:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = '46bd484b-9c22-33f2-5b90-e2d5ce0e4d2d'::uuid) and exists (select 1 from mkt.lots y where y.id = 'fc85b182-60e9-5a23-fdbf-1b691d2266a9'::uuid);
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '5f280fd9-f209-373b-c648-56f609f46368'::uuid, 'fc85b182-60e9-5a23-fdbf-1b691d2266a9'::uuid, '340d09e3-9897-dfa3-97a1-4966f68635ba'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:lot:03:producer:02'
   where not exists (select 1 from mkt.lot_producers x where x.id = '5f280fd9-f209-373b-c648-56f609f46368'::uuid) and exists (select 1 from mkt.lots y where y.id = 'fc85b182-60e9-5a23-fdbf-1b691d2266a9'::uuid);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, trust_level, source_system, source_record_id)
  select 'd7425e20-9209-e1ce-2c29-5fa132a8eec9'::uuid, v_d, v_m[1], v_ck[1], v_c[1], case when v_ck[1] = 'service' then null else 'stock' end, case when v_ck[1] <> 'service' and 'stock' = 'expected' then 0 end, case when v_ck[1] <> 'service' and 'stock' = 'expected' then 20 end, case when v_ck[1] <> 'service' and 'stock' = 'stock' then 20 end, case when v_ck[1] = 'service' then 'Sample capacity (demo)' end, 'Demo variety D (sample)', '{11,12}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration', 'draft', now(), 'Sample check (demo)', 'verified', 'demo', 'demo:521:mkt:lot:04'
   where not exists (select 1 from mkt.lots x where x.id = 'd7425e20-9209-e1ce-2c29-5fa132a8eec9'::uuid) and v_c[1] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '43b22f3f-0c2b-48ed-feec-e1d570704706'::uuid, 'd7425e20-9209-e1ce-2c29-5fa132a8eec9'::uuid, 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:lot:04:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = '43b22f3f-0c2b-48ed-feec-e1d570704706'::uuid) and exists (select 1 from mkt.lots y where y.id = 'd7425e20-9209-e1ce-2c29-5fa132a8eec9'::uuid);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, published_at, trust_level, source_system, source_record_id)
  select '37fb41d8-82fb-4c10-bd94-74532f17a0a3'::uuid, v_d, v_m[1], v_ck[2], v_c[2], case when v_ck[2] = 'service' then null else 'stock' end, case when v_ck[2] <> 'service' and 'stock' = 'expected' then 0 end, case when v_ck[2] <> 'service' and 'stock' = 'expected' then 10 end, case when v_ck[2] <> 'service' and 'stock' = 'stock' then 10 end, case when v_ck[2] = 'service' then 'Sample capacity (demo)' end, 'Sample lot (demo)', '{1,2,3,4,5,6,7,8,9,10,11,12}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration. Published only because the demo pack was loaded with --with-public.', 'published', now(), 'Sample check (demo)', now(), 'published', 'demo', 'demo:521:mkt:lot:public'
   where not exists (select 1 from mkt.lots x where x.id = '37fb41d8-82fb-4c10-bd94-74532f17a0a3'::uuid) and v_public and v_c[2] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '59fa670e-5486-0f65-d6b3-f24f1021b6e8'::uuid, '37fb41d8-82fb-4c10-bd94-74532f17a0a3'::uuid, '3cc65c4a-ed29-0d9b-663e-af547dea16b8'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:lot:public:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = '59fa670e-5486-0f65-d6b3-f24f1021b6e8'::uuid) and exists (select 1 from mkt.lots y where y.id = '37fb41d8-82fb-4c10-bd94-74532f17a0a3'::uuid);
  insert into mkt.enquiries (id, district_id, lot_id, commodity_id, buyer_id, organisation, buyer_type, contact_name, contact_email, channel, received_on, quantity_t, delivery_place, preferred_from, preferred_to, quality_requirements, consent_at, buyer_checked_at, buyer_check_note, stage, introduced_at, notes, source_system, source_record_id)
  select 'bc08d25c-2418-d537-a066-c02043c055c4'::uuid, v_d, '2c6fd394-6a4a-4141-4b33-e4be6f7fa12b'::uuid, (select y.commodity_id from mkt.lots y where y.id = '2c6fd394-6a4a-4141-4b33-e4be6f7fa12b'::uuid), 'f8884c7b-0d33-63d7-a1be-c2f1978bb51b'::uuid, 'Demo buyer 01 — sample traders', 'trader', 'Sample contact (demo)', 'demo.buyer01@example.com', 'email', (v_today - 5), 20, 'Sample delivery place (demo)', (v_today - -15), (v_today - -60), 'Sample quality requirement (demo)', (((v_today - 5)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), null, null, 'enquiry', null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:enq:01'
   where not exists (select 1 from mkt.enquiries x where x.id = 'bc08d25c-2418-d537-a066-c02043c055c4'::uuid) and exists (select 1 from mkt.lots y where y.id = '2c6fd394-6a4a-4141-4b33-e4be6f7fa12b'::uuid);
  insert into mkt.enquiries (id, district_id, lot_id, commodity_id, buyer_id, organisation, buyer_type, contact_name, contact_email, channel, received_on, quantity_t, delivery_place, preferred_from, preferred_to, quality_requirements, consent_at, buyer_checked_at, buyer_check_note, stage, introduced_at, notes, source_system, source_record_id)
  select '1d678452-02ac-e42e-6ddf-814c1f547cf5'::uuid, v_d, 'acbe7b22-0de8-ad98-b4a3-d5ece427a253'::uuid, (select y.commodity_id from mkt.lots y where y.id = 'acbe7b22-0de8-ad98-b4a3-d5ece427a253'::uuid), '53d964b9-34a0-1876-2ead-8dd9fdd3e086'::uuid, 'Demo buyer 02 — sample processors', 'processor', 'Sample contact (demo)', 'demo.buyer02@example.com', 'phone', (v_today - 12), 12, 'Sample delivery place (demo)', (v_today - -15), (v_today - -60), 'Sample quality requirement (demo)', (((v_today - 12)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), (((v_today - 11)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'Sample call-back check (demo)', 'matched', null, 'Sample data for demonstration', 'demo', 'demo:521:mkt:enq:02'
   where not exists (select 1 from mkt.enquiries x where x.id = '1d678452-02ac-e42e-6ddf-814c1f547cf5'::uuid) and exists (select 1 from mkt.lots y where y.id = 'acbe7b22-0de8-ad98-b4a3-d5ece427a253'::uuid);
  insert into mkt.lot_matches (id, enquiry_id, lot_id, institution_id, district_id, qty_t, note, source_system, source_record_id)
  select '69d5003e-21ea-bcd5-2a3c-5f36c27223df'::uuid, '1d678452-02ac-e42e-6ddf-814c1f547cf5'::uuid, 'acbe7b22-0de8-ad98-b4a3-d5ece427a253'::uuid, '3cc65c4a-ed29-0d9b-663e-af547dea16b8'::uuid, v_d, 8, 'Sample data for demonstration', 'demo', 'demo:521:mkt:enq:02:match:01'
   where not exists (select 1 from mkt.lot_matches x where x.id = '69d5003e-21ea-bcd5-2a3c-5f36c27223df'::uuid) and exists (select 1 from mkt.enquiries y where y.id = '1d678452-02ac-e42e-6ddf-814c1f547cf5'::uuid);
  insert into mkt.lot_matches (id, enquiry_id, lot_id, institution_id, district_id, qty_t, note, source_system, source_record_id)
  select '567a43dd-7583-284f-3499-b40ac89c69ca'::uuid, '1d678452-02ac-e42e-6ddf-814c1f547cf5'::uuid, 'acbe7b22-0de8-ad98-b4a3-d5ece427a253'::uuid, '8162e31f-124b-9574-8a71-399c9bf22071'::uuid, v_d, 4, 'Sample data for demonstration', 'demo', 'demo:521:mkt:enq:02:match:02'
   where not exists (select 1 from mkt.lot_matches x where x.id = '567a43dd-7583-284f-3499-b40ac89c69ca'::uuid) and exists (select 1 from mkt.enquiries y where y.id = '1d678452-02ac-e42e-6ddf-814c1f547cf5'::uuid);
  insert into mkt.enquiries (id, district_id, lot_id, commodity_id, buyer_id, organisation, buyer_type, contact_name, contact_email, channel, received_on, quantity_t, delivery_place, preferred_from, preferred_to, quality_requirements, consent_at, buyer_checked_at, buyer_check_note, stage, introduced_at, notes, source_system, source_record_id)
  select '1ef8f354-42a8-d533-465c-d7133a8754cd'::uuid, v_d, 'd7425e20-9209-e1ce-2c29-5fa132a8eec9'::uuid, (select y.commodity_id from mkt.lots y where y.id = 'd7425e20-9209-e1ce-2c29-5fa132a8eec9'::uuid), '555eec69-e2ec-2ac2-eb34-639001d17d89'::uuid, 'Demo buyer 03 — sample retail chain', 'retailer', 'Sample contact (demo)', 'demo.buyer03@example.com', 'letter', (v_today - 20), 15, 'Sample delivery place (demo)', (v_today - -15), (v_today - -60), 'Sample quality requirement (demo)', (((v_today - 20)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), (((v_today - 19)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'Sample call-back check (demo)', 'introduced', (((v_today - 17)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'Sample data for demonstration', 'demo', 'demo:521:mkt:enq:03'
   where not exists (select 1 from mkt.enquiries x where x.id = '1ef8f354-42a8-d533-465c-d7133a8754cd'::uuid) and exists (select 1 from mkt.lots y where y.id = 'd7425e20-9209-e1ce-2c29-5fa132a8eec9'::uuid);
  insert into mkt.lot_matches (id, enquiry_id, lot_id, institution_id, district_id, qty_t, note, source_system, source_record_id)
  select '42727fe5-c004-36fe-2858-d3d45870d989'::uuid, '1ef8f354-42a8-d533-465c-d7133a8754cd'::uuid, 'd7425e20-9209-e1ce-2c29-5fa132a8eec9'::uuid, 'd7fef31d-a72c-aa1b-0d5b-31156477dceb'::uuid, v_d, 15, 'Sample data for demonstration', 'demo', 'demo:521:mkt:enq:03:match:01'
   where not exists (select 1 from mkt.lot_matches x where x.id = '42727fe5-c004-36fe-2858-d3d45870d989'::uuid) and exists (select 1 from mkt.enquiries y where y.id = '1ef8f354-42a8-d533-465c-d7133a8754cd'::uuid);

  -- Data Exchange: one committed demo batch (SHG register) in the history. Its rows point at demo SHGs with target_row_version -1,

  -- so the import rollback refuses it ("records changed"); the demo pack is removed with remove.sql, not by rollback.
  insert into exchange.import_batches (id, district_id, template_code, external_system, file_name, file_kind, file_sha256, file_bytes, sheet_name, headers, mapping, status, row_count, counts, source_system, source_record_id)
  select '26a97b1a-9fcd-4497-8881-f41ad86635f8'::uuid, v_d, 'inst.shg', 'district_register', 'demo-sample-shg-register-521.csv', 'csv', '216dac09c0c70361cb1dea139d14601b9e0f90560c25578b0cc83e964afe46ac', 1024, null, '["SHG code","SHG name","Village","Members","Members as of"]'::jsonb, '{"official_code":"SHG code","name_en":"SHG name","village":"Village","members_count":"Members","members_as_of":"Members as of"}'::jsonb, 'uploaded', 6, '{}'::jsonb, 'demo', 'demo:521:exchange:batch:01'
   where not exists (select 1 from exchange.import_batches x where x.id = '26a97b1a-9fcd-4497-8881-f41ad86635f8'::uuid) and exists (select 1 from exchange.templates t where t.code = 'inst.shg' and t.record_status = 'active') and exists (select 1 from exchange.external_systems s where s.code = 'district_register' and s.record_status = 'active');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '19da04da-efba-f16e-fb4d-beb2aaf7b2f2'::uuid, '26a97b1a-9fcd-4497-8881-f41ad86635f8'::uuid, v_d, v_v[1], 1, '{"SHG code":"DEMO-521-SHG-001","SHG name":"Demo SHG 001 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-521-SHG-001","name_en":"Demo SHG 001 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', '1800e687-8582-43cf-6581-1fd72d679423'::uuid, -1, 'demo', 'demo:521:exchange:batch:01:row:001'
   where not exists (select 1 from exchange.import_rows x where x.id = '19da04da-efba-f16e-fb4d-beb2aaf7b2f2'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '26a97b1a-9fcd-4497-8881-f41ad86635f8'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select 'd3a02263-2e1f-338f-e6fd-449e62a7f9a1'::uuid, '26a97b1a-9fcd-4497-8881-f41ad86635f8'::uuid, v_d, v_v[1], 2, '{"SHG code":"DEMO-521-SHG-002","SHG name":"Demo SHG 002 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-521-SHG-002","name_en":"Demo SHG 002 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', 'a15cd27f-a7e4-6b57-2ba5-70da12b449d1'::uuid, -1, 'demo', 'demo:521:exchange:batch:01:row:002'
   where not exists (select 1 from exchange.import_rows x where x.id = 'd3a02263-2e1f-338f-e6fd-449e62a7f9a1'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '26a97b1a-9fcd-4497-8881-f41ad86635f8'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select 'da090079-abbf-73d9-5a95-19f0e68c208e'::uuid, '26a97b1a-9fcd-4497-8881-f41ad86635f8'::uuid, v_d, v_v[1], 3, '{"SHG code":"DEMO-521-SHG-003","SHG name":"Demo SHG 003 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-521-SHG-003","name_en":"Demo SHG 003 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', 'd6a9f0c1-4938-9554-399c-184b105037b4'::uuid, -1, 'demo', 'demo:521:exchange:batch:01:row:003'
   where not exists (select 1 from exchange.import_rows x where x.id = 'da090079-abbf-73d9-5a95-19f0e68c208e'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '26a97b1a-9fcd-4497-8881-f41ad86635f8'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '9a29e42b-3c39-7443-04d2-6e551b658654'::uuid, '26a97b1a-9fcd-4497-8881-f41ad86635f8'::uuid, v_d, v_v[1], 4, '{"SHG code":"DEMO-521-SHG-004","SHG name":"Demo SHG 004 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-521-SHG-004","name_en":"Demo SHG 004 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', 'a861aafc-0d91-cdc6-4fd1-7c6ec50552a8'::uuid, -1, 'demo', 'demo:521:exchange:batch:01:row:004'
   where not exists (select 1 from exchange.import_rows x where x.id = '9a29e42b-3c39-7443-04d2-6e551b658654'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '26a97b1a-9fcd-4497-8881-f41ad86635f8'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '7c4e7ee4-5ec4-4ec5-b3bc-7d8875d2caaa'::uuid, '26a97b1a-9fcd-4497-8881-f41ad86635f8'::uuid, v_d, v_v[3], 5, '{"SHG code":"DEMO-521-SHG-005","SHG name":"Demo SHG 005 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-521-SHG-005","name_en":"Demo SHG 005 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', '45c7ce61-5f58-a21f-8584-1d1243249d88'::uuid, -1, 'demo', 'demo:521:exchange:batch:01:row:005'
   where not exists (select 1 from exchange.import_rows x where x.id = '7c4e7ee4-5ec4-4ec5-b3bc-7d8875d2caaa'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '26a97b1a-9fcd-4497-8881-f41ad86635f8'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select 'e5623266-150e-72cf-72b3-8b4a5f2b66e0'::uuid, '26a97b1a-9fcd-4497-8881-f41ad86635f8'::uuid, v_d, v_v[3], 6, '{"SHG code":"DEMO-521-SHG-006","SHG name":"Demo SHG 006 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-521-SHG-006","name_en":"Demo SHG 006 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', '16a760a6-e796-507c-6c94-6b876dcefab1'::uuid, -1, 'demo', 'demo:521:exchange:batch:01:row:006'
   where not exists (select 1 from exchange.import_rows x where x.id = 'e5623266-150e-72cf-72b3-8b4a5f2b66e0'::uuid) and exists (select 1 from exchange.import_batches y where y.id = '26a97b1a-9fcd-4497-8881-f41ad86635f8'::uuid and y.status = 'uploaded');
  update exchange.import_batches set status = 'validated', counts = '{"insert": 6}'::jsonb where id = '26a97b1a-9fcd-4497-8881-f41ad86635f8'::uuid and status = 'uploaded';
  update exchange.import_batches set status = 'committed', counts = '{"insert": 6, "inserted": 6, "updated": 0, "skipped": 0}'::jsonb where id = '26a97b1a-9fcd-4497-8881-f41ad86635f8'::uuid and status = 'validated';

  -- Schemes: enable demo programmes for the district (only where no row exists; tagged in settings) and set FY targets.
  insert into proj.programme_districts (district_id, programme_id, status, note_en, settings)
  select v_d, p.id, 'enabled', 'Enabled by the demo data pack (sample)', jsonb_build_object('demo_source_record_id', 'demo:521:scheme:' || p.code)
    from proj.programmes p
   where p.id = any (v_prog || v_credit)
     and not exists (select 1 from proj.programme_districts y where y.district_id = v_d and y.programme_id = p.id);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'b23aeef9-56d1-78d3-0bb8-185c74f17b68'::uuid, v_d, null, v_prog[1], v_fy, null, 470, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:521:target:01:district'
   where not exists (select 1 from proj.targets x where x.id = 'b23aeef9-56d1-78d3-0bb8-185c74f17b68'::uuid) and v_prog[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[1] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'c9fc0766-a508-38ba-1e22-1de649235715'::uuid, v_d, v_m[1], v_prog[1], v_fy, null, 118, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:521:target:01:mandal:1'
   where not exists (select 1 from proj.targets x where x.id = 'c9fc0766-a508-38ba-1e22-1de649235715'::uuid) and v_prog[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[1] and y.geo_unit_id = v_m[1] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'd45644fd-2271-0a79-1957-2e2e46da916a'::uuid, v_d, v_m[2], v_prog[1], v_fy, null, 118, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:521:target:01:mandal:2'
   where not exists (select 1 from proj.targets x where x.id = 'd45644fd-2271-0a79-1957-2e2e46da916a'::uuid) and v_prog[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[1] and y.geo_unit_id = v_m[2] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '4250e256-a3f0-1243-c9c8-911882994c69'::uuid, v_d, v_m[3], v_prog[1], v_fy, null, 118, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:521:target:01:mandal:3'
   where not exists (select 1 from proj.targets x where x.id = '4250e256-a3f0-1243-c9c8-911882994c69'::uuid) and v_prog[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[1] and y.geo_unit_id = v_m[3] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'bcfce222-337d-49e6-136b-e39bdbc57687'::uuid, v_d, v_m[4], v_prog[1], v_fy, null, 118, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:521:target:01:mandal:4'
   where not exists (select 1 from proj.targets x where x.id = 'bcfce222-337d-49e6-136b-e39bdbc57687'::uuid) and v_prog[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[1] and y.geo_unit_id = v_m[4] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '65a13b3c-043a-9cac-2e0d-d91593449f69'::uuid, v_d, null, v_prog[2], v_fy, null, 600, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:521:target:02:district'
   where not exists (select 1 from proj.targets x where x.id = '65a13b3c-043a-9cac-2e0d-d91593449f69'::uuid) and v_prog[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[2] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '796b039b-e866-b082-63fd-6affaf4d618e'::uuid, v_d, v_m[1], v_prog[2], v_fy, null, 150, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:521:target:02:mandal:1'
   where not exists (select 1 from proj.targets x where x.id = '796b039b-e866-b082-63fd-6affaf4d618e'::uuid) and v_prog[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[2] and y.geo_unit_id = v_m[1] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'f2da6070-14b7-0f54-3e02-8e53ab91854e'::uuid, v_d, v_m[2], v_prog[2], v_fy, null, 150, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:521:target:02:mandal:2'
   where not exists (select 1 from proj.targets x where x.id = 'f2da6070-14b7-0f54-3e02-8e53ab91854e'::uuid) and v_prog[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[2] and y.geo_unit_id = v_m[2] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '8b0d2c2b-ff6e-be0f-9ff7-ebe62a348868'::uuid, v_d, v_m[3], v_prog[2], v_fy, null, 150, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:521:target:02:mandal:3'
   where not exists (select 1 from proj.targets x where x.id = '8b0d2c2b-ff6e-be0f-9ff7-ebe62a348868'::uuid) and v_prog[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[2] and y.geo_unit_id = v_m[3] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '10201ca7-05ca-6cd4-5c1e-ef7e1ce4fc47'::uuid, v_d, v_m[4], v_prog[2], v_fy, null, 150, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:521:target:02:mandal:4'
   where not exists (select 1 from proj.targets x where x.id = '10201ca7-05ca-6cd4-5c1e-ef7e1ce4fc47'::uuid) and v_prog[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[2] and y.geo_unit_id = v_m[4] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '243462cb-ced7-7e3b-ae24-0919d9bd040f'::uuid, v_d, null, v_prog[3], v_fy, null, 300, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:521:target:03:district'
   where not exists (select 1 from proj.targets x where x.id = '243462cb-ced7-7e3b-ae24-0919d9bd040f'::uuid) and v_prog[3] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[3] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'd0ae3325-ed15-b1dd-b383-292725581323'::uuid, v_d, null, v_prog[4], v_fy, null, 380, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:521:target:04:district'
   where not exists (select 1 from proj.targets x where x.id = 'd0ae3325-ed15-b1dd-b383-292725581323'::uuid) and v_prog[4] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[4] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'bc6547b9-f1e8-47b8-c481-894e03fe49c7'::uuid, v_d, null, v_credit[1], v_fy, null, 5.81, 'inr_crore', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:521:target:05:district'
   where not exists (select 1 from proj.targets x where x.id = 'bc6547b9-f1e8-47b8-c481-894e03fe49c7'::uuid) and v_credit[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_credit[1] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'd1808763-6bc7-a1bf-9924-4282ceed07a2'::uuid, v_d, null, v_credit[2], v_fy, null, 18.18, 'inr_crore', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:521:target:06:district'
   where not exists (select 1 from proj.targets x where x.id = 'd1808763-6bc7-a1bf-9924-4282ceed07a2'::uuid) and v_credit[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_credit[2] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);

  -- Dashboard: only for a district WITHOUT reference figures, one reported "Demo" figure per indicator key the dashboards use

  -- (every key that has a figure for the state or another district, plus every indicator without breakdown). Counts that the

  -- Institution Registry can give are the demo register counts; the rest are fictional values derived from the key.
  if not v_has_ref then
    insert into proj.aggregate_reports (district_id, indicator_code, programme_id, sector_code, value, target_value, achieved_value, unit,
                                        as_of, period_label, captured_on, source_note_en, source_note_te, trust_level, verified_at,
                                        source_system, source_record_id)
    select v_d, k.code, k.programme_id, k.sector_code,
           case when k.shape = 'value' then k.v end,
           case when k.shape = 'pair' then k.t end,
           case when k.shape = 'pair' then k.a end,
           k.unit, v_today - 3, 'FY ' || v_fy || ' (demo)', v_today,
           'Demo figure — sample data for demonstration, not an official figure.', 'డెమో సంఖ్య — ప్రదర్శన కోసం నమూనా డేటా, అధికారిక సంఖ్య కాదు.',
           case when k.h % 3 = 0 then 'verified'::core.trust_level else 'reported'::core.trust_level end,
           case when k.h % 3 = 0 then now() end,
           'demo', k.src
      from (
        select x.*, 'demo:521:figure:' || x.code || ':' || coalesce(pr.code, '-') || ':' || coalesce(x.sector_code, '-') as src,
               case
                 when x.unit = 'percent' then (40 + x.h % 55)::numeric
                 when x.unit = 'inr_crore' then round((50 + x.h % 2000) / 100.0, 2)
                 when x.reg is not null then x.reg
                 else (20 + x.h % 480)::numeric
               end as v,
               case when x.unit = 'percent' then (60 + x.h % 40)::numeric
                    when x.unit = 'inr_crore' then round((200 + x.h % 2000) / 100.0, 2)
                    else (100 + x.h % 900)::numeric end as t,
               case when x.unit = 'percent' then round((60 + x.h % 40) * (40 + x.h % 55) / 100.0)
                    when x.unit = 'inr_crore' then round((200 + x.h % 2000) / 100.0 * (40 + x.h % 55) / 100.0, 2)
                    else round((100 + x.h % 900) * (40 + x.h % 55) / 100.0) end as a
          from (
            select i.code, i.unit, i.shape, kk.programme_id, kk.sector_code,
                   abs(hashtext('521:' || i.code || ':' || coalesce((select p2.code from proj.programmes p2 where p2.id = kk.programme_id), '-') || ':' || coalesce(kk.sector_code, '-'))::bigint) as h,
                   case
                     when exists (select 1 from inst.institution_types t where t.count_indicator_code = i.code)
                       then (select count(*)::numeric from inst.institutions s join inst.institution_types t on t.code = s.type_code
                              where s.district_id = v_d and s.source_system = 'demo' and s.status = 'active' and t.count_indicator_code = i.code)
                     when exists (select 1 from inst.institution_types t where t.members_indicator_code = i.code)
                       then (select coalesce(sum(sd.members_count), 0)::numeric from inst.shg_details sd join inst.institutions s on s.id = sd.institution_id
                              where s.district_id = v_d and s.source_system = 'demo' and s.status = 'active')
                   end as reg
              from (
                select r.indicator_code, r.programme_id, r.sector_code
                  from proj.aggregate_reports r
                 where r.geo_unit_id is null and r.deleted_at is null and r.record_status = 'active' and r.source_system <> 'demo'
                union
                select i2.code, null::uuid, null::text from config.indicators i2 where i2.dimension = 'none'
              ) kk
              join config.indicators i on i.code = kk.indicator_code and i.deleted_at is null and i.record_status = 'active'
             where (i.dimension = 'programme') = (kk.programme_id is not null)
               and (i.dimension = 'sector') = (kk.sector_code is not null)
          ) x
          left join proj.programmes pr on pr.id = x.programme_id
      ) k
     where not exists (select 1 from proj.aggregate_reports y where y.source_system = 'demo' and y.source_record_id = k.src);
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
  v_has_ref  boolean;
  v_public   boolean := coalesce(current_setting('serp.demo_with_public', true), '') = 'on';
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
  v_has_ref := exists (select 1 from proj.aggregate_reports r where r.district_id = v_d and r.trust_level = 'reference' and r.deleted_at is null);

  -- Institution Registry: a federation (ZS, one MS per mandal, VOs, SHGs with member COUNTS only), FPOs and FPGs.
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '90424cc5-2e3b-d6e1-dbdd-4fdf2b445be7'::uuid, v_d, 'zs', v_root, 'DEMO-743-ZS-01', 'Demo Zilla Samakhya (sample)', 'డెమో జిల్లా సమాఖ్య (నమూనా)', (v_today - 5200), 'active', 'demo', 'demo:743:inst:zs:01'
   where not exists (select 1 from inst.institutions x where x.id = '90424cc5-2e3b-d6e1-dbdd-4fdf2b445be7'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '47a93bfe-bb7f-3702-e3df-bc23994e504b'::uuid, v_d, '90424cc5-2e3b-d6e1-dbdd-4fdf2b445be7'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-743-ZS-01', (v_today - 5100), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:zs:01:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = '47a93bfe-bb7f-3702-e3df-bc23994e504b'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '736360a5-0e36-fc4a-5e52-08820ecb245e'::uuid, v_d, 'ms', v_m[1], 'DEMO-743-MS-01', 'Demo Mandal Samakhya 01 (sample)', 'డెమో మండల సమాఖ్య 01 (నమూనా)', (v_today - 4770), 'active', 'demo', 'demo:743:inst:ms:01'
   where not exists (select 1 from inst.institutions x where x.id = '736360a5-0e36-fc4a-5e52-08820ecb245e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ee4d8258-0687-9dab-de10-9af7b8ac4d56'::uuid, v_d, '90424cc5-2e3b-d6e1-dbdd-4fdf2b445be7'::uuid, '736360a5-0e36-fc4a-5e52-08820ecb245e'::uuid, 'member_of', (v_today - 4700), 'Sample data for demonstration', 'demo', 'demo:743:inst:ms:01:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ee4d8258-0687-9dab-de10-9af7b8ac4d56'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '59f709c8-5c45-b69c-912e-8a4bc5d7accf'::uuid, v_d, '736360a5-0e36-fc4a-5e52-08820ecb245e'::uuid, 'macs', 'Sample registering authority (demo)', 'DEMO-REG-743-MS-01', (v_today - 4600), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:ms:01:reg:macs'
   where not exists (select 1 from inst.registrations x where x.id = '59f709c8-5c45-b69c-912e-8a4bc5d7accf'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '2b690bd8-fea3-2319-a6f7-ed003eba211e'::uuid, v_d, 'vo', v_v[1], 'DEMO-743-VO-01', 'Demo VO 01 (sample)', 'డెమో గ్రామ సమాఖ్య 01 (నమూనా)', (v_today - 3880), 'active', 'demo', 'demo:743:inst:vo:01'
   where not exists (select 1 from inst.institutions x where x.id = '2b690bd8-fea3-2319-a6f7-ed003eba211e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '1e5f954a-a459-8be3-1adc-9ed89825dbce'::uuid, v_d, '736360a5-0e36-fc4a-5e52-08820ecb245e'::uuid, '2b690bd8-fea3-2319-a6f7-ed003eba211e'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:01:link'
   where not exists (select 1 from inst.institution_links x where x.id = '1e5f954a-a459-8be3-1adc-9ed89825dbce'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '5f075777-34f6-97b2-577d-79e50088ae8f'::uuid, v_d, '2b690bd8-fea3-2319-a6f7-ed003eba211e'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-743-VO-01', (v_today - 3700), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:01:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = '5f075777-34f6-97b2-577d-79e50088ae8f'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'd1f963ec-99e6-c0d1-1ae7-8b91238279db'::uuid, v_d, 'shg', v_v[1], 'DEMO-743-SHG-001', 'Demo SHG 001 (sample)', 'డెమో స్వయం సహాయక సంఘం 001 (నమూనా)', (v_today - 2712), 'active', 'demo', 'demo:743:inst:shg:001'
   where not exists (select 1 from inst.institutions x where x.id = 'd1f963ec-99e6-c0d1-1ae7-8b91238279db'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '7d02ebf7-29f4-232d-08e1-c71941c98fac'::uuid, v_d, '2b690bd8-fea3-2319-a6f7-ed003eba211e'::uuid, 'd1f963ec-99e6-c0d1-1ae7-8b91238279db'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:001:link'
   where not exists (select 1 from inst.institution_links x where x.id = '7d02ebf7-29f4-232d-08e1-c71941c98fac'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'd74bc0bf-19cb-d137-4fbc-11c19105670f'::uuid, v_d, 'd1f963ec-99e6-c0d1-1ae7-8b91238279db'::uuid, 12, (v_today - 55), 'C', 'fortnightly', true, 'demo', 'demo:743:inst:shg:001:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'd74bc0bf-19cb-d137-4fbc-11c19105670f'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'a5fa84f6-d98e-d7d4-5ae0-479dc67cb9f7'::uuid, v_d, 'shg', v_v[1], 'DEMO-743-SHG-002', 'Demo SHG 002 (sample)', 'డెమో స్వయం సహాయక సంఘం 002 (నమూనా)', (v_today - 2276), 'active', 'demo', 'demo:743:inst:shg:002'
   where not exists (select 1 from inst.institutions x where x.id = 'a5fa84f6-d98e-d7d4-5ae0-479dc67cb9f7'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'a281e534-df4c-f269-5550-b178f8b5873f'::uuid, v_d, '2b690bd8-fea3-2319-a6f7-ed003eba211e'::uuid, 'a5fa84f6-d98e-d7d4-5ae0-479dc67cb9f7'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:002:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'a281e534-df4c-f269-5550-b178f8b5873f'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'fffee2cf-ed9e-1dd3-1384-e8003e982d1d'::uuid, v_d, 'a5fa84f6-d98e-d7d4-5ae0-479dc67cb9f7'::uuid, 15, (v_today - 29), 'C', 'fortnightly', true, 'demo', 'demo:743:inst:shg:002:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'fffee2cf-ed9e-1dd3-1384-e8003e982d1d'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'd530e111-944f-7975-de91-3fb1ea432a5c'::uuid, v_d, 'shg', v_v[1], 'DEMO-743-SHG-003', 'Demo SHG 003 (sample)', 'డెమో స్వయం సహాయక సంఘం 003 (నమూనా)', (v_today - 2471), 'active', 'demo', 'demo:743:inst:shg:003'
   where not exists (select 1 from inst.institutions x where x.id = 'd530e111-944f-7975-de91-3fb1ea432a5c'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'cda1d712-82c1-744b-34b9-dcc60582caa9'::uuid, v_d, '2b690bd8-fea3-2319-a6f7-ed003eba211e'::uuid, 'd530e111-944f-7975-de91-3fb1ea432a5c'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:003:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'cda1d712-82c1-744b-34b9-dcc60582caa9'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '9e9d9b95-dc59-9462-8520-6b428c11a2ef'::uuid, v_d, 'd530e111-944f-7975-de91-3fb1ea432a5c'::uuid, 10, (v_today - 56), 'B', 'monthly', true, 'demo', 'demo:743:inst:shg:003:details'
   where not exists (select 1 from inst.shg_details x where x.id = '9e9d9b95-dc59-9462-8520-6b428c11a2ef'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '4366eb7c-e45a-6533-eeac-03ee03fa3d9d'::uuid, v_d, 'shg', v_v[1], 'DEMO-743-SHG-004', 'Demo SHG 004 (sample)', null, (v_today - 552), 'active', 'demo', 'demo:743:inst:shg:004'
   where not exists (select 1 from inst.institutions x where x.id = '4366eb7c-e45a-6533-eeac-03ee03fa3d9d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '87aff73d-fb6f-5b10-48e8-61045f5630c7'::uuid, v_d, '2b690bd8-fea3-2319-a6f7-ed003eba211e'::uuid, '4366eb7c-e45a-6533-eeac-03ee03fa3d9d'::uuid, 'member_of', (v_today - 552), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:004:link'
   where not exists (select 1 from inst.institution_links x where x.id = '87aff73d-fb6f-5b10-48e8-61045f5630c7'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'c13030a9-27a7-4a84-d225-7811be49d538'::uuid, v_d, '4366eb7c-e45a-6533-eeac-03ee03fa3d9d'::uuid, 14, (v_today - 18), 'C', 'weekly', true, 'demo', 'demo:743:inst:shg:004:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'c13030a9-27a7-4a84-d225-7811be49d538'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '178e2823-eb87-2f8f-0151-887686361db2'::uuid, v_d, 'vo', v_v[3], 'DEMO-743-VO-02', 'Demo VO 02 (sample)', 'డెమో గ్రామ సమాఖ్య 02 (నమూనా)', (v_today - 3860), 'active', 'demo', 'demo:743:inst:vo:02'
   where not exists (select 1 from inst.institutions x where x.id = '178e2823-eb87-2f8f-0151-887686361db2'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'b964fefc-be90-348a-c67e-ef2b522ab356'::uuid, v_d, '736360a5-0e36-fc4a-5e52-08820ecb245e'::uuid, '178e2823-eb87-2f8f-0151-887686361db2'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:02:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'b964fefc-be90-348a-c67e-ef2b522ab356'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '96345ff0-11f5-bcf5-b556-5831c75cd807'::uuid, v_d, 'shg', v_v[3], 'DEMO-743-SHG-005', 'Demo SHG 005 (sample)', 'డెమో స్వయం సహాయక సంఘం 005 (నమూనా)', null, 'active', 'demo', 'demo:743:inst:shg:005'
   where not exists (select 1 from inst.institutions x where x.id = '96345ff0-11f5-bcf5-b556-5831c75cd807'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '89442cbb-971e-cfd5-c659-d4979a65a49c'::uuid, v_d, '178e2823-eb87-2f8f-0151-887686361db2'::uuid, '96345ff0-11f5-bcf5-b556-5831c75cd807'::uuid, 'member_of', (v_today - 825), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:005:link'
   where not exists (select 1 from inst.institution_links x where x.id = '89442cbb-971e-cfd5-c659-d4979a65a49c'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '88e8d108-e1e4-7cfd-0efe-dcc71e9006d6'::uuid, v_d, '96345ff0-11f5-bcf5-b556-5831c75cd807'::uuid, 13, (v_today - 19), 'B', 'fortnightly', true, 'demo', 'demo:743:inst:shg:005:details'
   where not exists (select 1 from inst.shg_details x where x.id = '88e8d108-e1e4-7cfd-0efe-dcc71e9006d6'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '711c49e6-18e9-a2d7-ab69-0ba487c3626d'::uuid, v_d, 'shg', v_v[3], 'DEMO-743-SHG-006', 'Demo SHG 006 (sample)', 'డెమో స్వయం సహాయక సంఘం 006 (నమూనా)', (v_today - 2800), 'active', 'demo', 'demo:743:inst:shg:006'
   where not exists (select 1 from inst.institutions x where x.id = '711c49e6-18e9-a2d7-ab69-0ba487c3626d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '9b848d03-6002-9bc7-a0dc-ddc47f3b5abb'::uuid, v_d, '178e2823-eb87-2f8f-0151-887686361db2'::uuid, '711c49e6-18e9-a2d7-ab69-0ba487c3626d'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:006:link'
   where not exists (select 1 from inst.institution_links x where x.id = '9b848d03-6002-9bc7-a0dc-ddc47f3b5abb'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '8c6e1124-f2b5-b383-2897-36fa51e83d3c'::uuid, v_d, 'shg', v_v[3], null, 'Demo SHG 007 (sample)', 'డెమో స్వయం సహాయక సంఘం 007 (నమూనా)', (v_today - 3238), 'dormant', 'demo', 'demo:743:inst:shg:007'
   where not exists (select 1 from inst.institutions x where x.id = '8c6e1124-f2b5-b383-2897-36fa51e83d3c'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '30860291-385c-39a3-b234-94d55d30690a'::uuid, v_d, '178e2823-eb87-2f8f-0151-887686361db2'::uuid, '8c6e1124-f2b5-b383-2897-36fa51e83d3c'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:007:link'
   where not exists (select 1 from inst.institution_links x where x.id = '30860291-385c-39a3-b234-94d55d30690a'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '83d61c28-c51a-f19b-1db3-98db2db221bd'::uuid, v_d, '8c6e1124-f2b5-b383-2897-36fa51e83d3c'::uuid, 10, (v_today - 38), 'B', 'weekly', true, 'demo', 'demo:743:inst:shg:007:details'
   where not exists (select 1 from inst.shg_details x where x.id = '83d61c28-c51a-f19b-1db3-98db2db221bd'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '9a692c55-5b62-b7f0-edb3-3dab6a8de2ec'::uuid, v_d, 'shg', v_v[3], 'DEMO-743-SHG-008', 'Demo SHG 008 (sample)', null, (v_today - 2212), 'active', 'demo', 'demo:743:inst:shg:008'
   where not exists (select 1 from inst.institutions x where x.id = '9a692c55-5b62-b7f0-edb3-3dab6a8de2ec'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e153dbc0-38be-98af-0259-27ffbd59565d'::uuid, v_d, '178e2823-eb87-2f8f-0151-887686361db2'::uuid, '9a692c55-5b62-b7f0-edb3-3dab6a8de2ec'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:008:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e153dbc0-38be-98af-0259-27ffbd59565d'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'b2400410-4346-da1e-ae7b-df9be07ed7f3'::uuid, v_d, '9a692c55-5b62-b7f0-edb3-3dab6a8de2ec'::uuid, 13, (v_today - 17), 'C', 'monthly', true, 'demo', 'demo:743:inst:shg:008:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'b2400410-4346-da1e-ae7b-df9be07ed7f3'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '53e1270c-888b-c5f6-f0bb-c3c16e1a2123'::uuid, v_d, 'vo', v_v[5], 'DEMO-743-VO-03', 'Demo VO 03 (sample)', 'డెమో గ్రామ సమాఖ్య 03 (నమూనా)', (v_today - 3840), 'active', 'demo', 'demo:743:inst:vo:03'
   where not exists (select 1 from inst.institutions x where x.id = '53e1270c-888b-c5f6-f0bb-c3c16e1a2123'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '356e805b-eaf4-c296-cce4-4ef33824c8aa'::uuid, v_d, '736360a5-0e36-fc4a-5e52-08820ecb245e'::uuid, '53e1270c-888b-c5f6-f0bb-c3c16e1a2123'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:03:link'
   where not exists (select 1 from inst.institution_links x where x.id = '356e805b-eaf4-c296-cce4-4ef33824c8aa'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select 'a71fe2a8-3c4b-f19d-f9e1-980207d5e170'::uuid, v_d, '53e1270c-888b-c5f6-f0bb-c3c16e1a2123'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-743-VO-03', (v_today - 3700), 'overdue', 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:03:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = 'a71fe2a8-3c4b-f19d-f9e1-980207d5e170'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'abb38c9c-c988-f652-3e10-f19144365f9d'::uuid, v_d, 'shg', v_v[5], 'DEMO-743-SHG-009', 'Demo SHG 009 (sample)', 'డెమో స్వయం సహాయక సంఘం 009 (నమూనా)', (v_today - 2317), 'active', 'demo', 'demo:743:inst:shg:009'
   where not exists (select 1 from inst.institutions x where x.id = 'abb38c9c-c988-f652-3e10-f19144365f9d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'fa158e7c-c82d-9703-64e6-778387f2cd71'::uuid, v_d, '53e1270c-888b-c5f6-f0bb-c3c16e1a2123'::uuid, 'abb38c9c-c988-f652-3e10-f19144365f9d'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:009:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'fa158e7c-c82d-9703-64e6-778387f2cd71'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '0b8962c2-c74f-47aa-47d3-0d0a85ab3e06'::uuid, v_d, 'abb38c9c-c988-f652-3e10-f19144365f9d'::uuid, 11, (v_today - 19), 'A', 'fortnightly', true, 'demo', 'demo:743:inst:shg:009:details'
   where not exists (select 1 from inst.shg_details x where x.id = '0b8962c2-c74f-47aa-47d3-0d0a85ab3e06'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '90ab3b26-6133-a4d5-c2f3-de724449ae72'::uuid, v_d, 'shg', v_v[5], 'DEMO-743-SHG-010', 'Demo SHG 010 (sample)', 'డెమో స్వయం సహాయక సంఘం 010 (నమూనా)', null, 'active', 'demo', 'demo:743:inst:shg:010'
   where not exists (select 1 from inst.institutions x where x.id = '90ab3b26-6133-a4d5-c2f3-de724449ae72'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '7bbcc470-89ce-8556-6822-299ea71c52cf'::uuid, v_d, '53e1270c-888b-c5f6-f0bb-c3c16e1a2123'::uuid, '90ab3b26-6133-a4d5-c2f3-de724449ae72'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:010:link'
   where not exists (select 1 from inst.institution_links x where x.id = '7bbcc470-89ce-8556-6822-299ea71c52cf'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'eb68be3d-b665-772c-4dbf-fbb9dbbf1b14'::uuid, v_d, '90ab3b26-6133-a4d5-c2f3-de724449ae72'::uuid, 14, (v_today - 17), 'A', 'weekly', false, 'demo', 'demo:743:inst:shg:010:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'eb68be3d-b665-772c-4dbf-fbb9dbbf1b14'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'c99b201a-8544-1409-52db-8ac2c71de0d1'::uuid, v_d, 'shg', v_v[5], 'DEMO-743-SHG-011', 'Demo SHG 011 (sample)', 'డెమో స్వయం సహాయక సంఘం 011 (నమూనా)', (v_today - 1410), 'active', 'demo', 'demo:743:inst:shg:011'
   where not exists (select 1 from inst.institutions x where x.id = 'c99b201a-8544-1409-52db-8ac2c71de0d1'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '6b6ec0a4-9cd1-6b67-4d0a-16357ca39d83'::uuid, v_d, '53e1270c-888b-c5f6-f0bb-c3c16e1a2123'::uuid, 'c99b201a-8544-1409-52db-8ac2c71de0d1'::uuid, 'member_of', (v_today - 1410), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:011:link'
   where not exists (select 1 from inst.institution_links x where x.id = '6b6ec0a4-9cd1-6b67-4d0a-16357ca39d83'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'a470946c-7041-174c-9555-5c00ab4c639c'::uuid, v_d, 'c99b201a-8544-1409-52db-8ac2c71de0d1'::uuid, 12, (v_today - 58), 'B', 'monthly', true, 'demo', 'demo:743:inst:shg:011:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'a470946c-7041-174c-9555-5c00ab4c639c'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '30f8c7b5-a805-b72f-ace1-e9f6ba30e0a0'::uuid, v_d, 'shg', v_v[5], 'DEMO-743-SHG-012', 'Demo SHG 012 (sample)', null, (v_today - 2439), 'active', 'demo', 'demo:743:inst:shg:012'
   where not exists (select 1 from inst.institutions x where x.id = '30f8c7b5-a805-b72f-ace1-e9f6ba30e0a0'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'b776bfa4-4a34-490b-f49b-d9b02e093b7d'::uuid, v_d, '53e1270c-888b-c5f6-f0bb-c3c16e1a2123'::uuid, '30f8c7b5-a805-b72f-ace1-e9f6ba30e0a0'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:012:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'b776bfa4-4a34-490b-f49b-d9b02e093b7d'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '1bc6cf76-a2c2-c066-566c-271540b98614'::uuid, v_d, 'ms', v_m[2], 'DEMO-743-MS-02', 'Demo Mandal Samakhya 02 (sample)', 'డెమో మండల సమాఖ్య 02 (నమూనా)', (v_today - 4740), 'active', 'demo', 'demo:743:inst:ms:02'
   where not exists (select 1 from inst.institutions x where x.id = '1bc6cf76-a2c2-c066-566c-271540b98614'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'b33ff36a-f52f-9b0e-a565-96a8cc5be9d3'::uuid, v_d, '90424cc5-2e3b-d6e1-dbdd-4fdf2b445be7'::uuid, '1bc6cf76-a2c2-c066-566c-271540b98614'::uuid, 'member_of', (v_today - 4700), 'Sample data for demonstration', 'demo', 'demo:743:inst:ms:02:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'b33ff36a-f52f-9b0e-a565-96a8cc5be9d3'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '58da9724-5e11-0c11-cfdc-314b4c84f613'::uuid, v_d, '1bc6cf76-a2c2-c066-566c-271540b98614'::uuid, 'macs', 'Sample registering authority (demo)', 'DEMO-REG-743-MS-02', (v_today - 4600), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:ms:02:reg:macs'
   where not exists (select 1 from inst.registrations x where x.id = '58da9724-5e11-0c11-cfdc-314b4c84f613'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '611dea2f-e1ba-ab6a-ad0f-a7817ed40ba1'::uuid, v_d, 'vo', v_v[7], 'DEMO-743-VO-04', 'Demo VO 04 (sample)', 'డెమో గ్రామ సమాఖ్య 04 (నమూనా)', (v_today - 3820), 'active', 'demo', 'demo:743:inst:vo:04'
   where not exists (select 1 from inst.institutions x where x.id = '611dea2f-e1ba-ab6a-ad0f-a7817ed40ba1'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '9f84bfa5-306b-b63a-a7c6-c34c50a532e9'::uuid, v_d, '1bc6cf76-a2c2-c066-566c-271540b98614'::uuid, '611dea2f-e1ba-ab6a-ad0f-a7817ed40ba1'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:04:link'
   where not exists (select 1 from inst.institution_links x where x.id = '9f84bfa5-306b-b63a-a7c6-c34c50a532e9'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '90bb9bd9-afc0-734c-e11e-48e3652982f4'::uuid, v_d, 'shg', v_v[7], 'DEMO-743-SHG-013', 'Demo SHG 013 (sample)', 'డెమో స్వయం సహాయక సంఘం 013 (నమూనా)', (v_today - 1183), 'active', 'demo', 'demo:743:inst:shg:013'
   where not exists (select 1 from inst.institutions x where x.id = '90bb9bd9-afc0-734c-e11e-48e3652982f4'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'da2db725-0a34-6164-3aa4-a4198d949c0a'::uuid, v_d, '611dea2f-e1ba-ab6a-ad0f-a7817ed40ba1'::uuid, '90bb9bd9-afc0-734c-e11e-48e3652982f4'::uuid, 'member_of', (v_today - 1183), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:013:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'da2db725-0a34-6164-3aa4-a4198d949c0a'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '8a1460f4-347d-c517-3d9f-8ce761ce0556'::uuid, v_d, '90bb9bd9-afc0-734c-e11e-48e3652982f4'::uuid, 14, (v_today - 54), 'C', 'fortnightly', false, 'demo', 'demo:743:inst:shg:013:details'
   where not exists (select 1 from inst.shg_details x where x.id = '8a1460f4-347d-c517-3d9f-8ce761ce0556'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'fc7851f3-9765-a246-fa9d-2bd57d1b29d9'::uuid, v_d, 'shg', v_v[7], null, 'Demo SHG 014 (sample)', 'డెమో స్వయం సహాయక సంఘం 014 (నమూనా)', (v_today - 1162), 'active', 'demo', 'demo:743:inst:shg:014'
   where not exists (select 1 from inst.institutions x where x.id = 'fc7851f3-9765-a246-fa9d-2bd57d1b29d9'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '525e1e57-542a-f2cd-4b1f-b8891bd103ba'::uuid, v_d, '611dea2f-e1ba-ab6a-ad0f-a7817ed40ba1'::uuid, 'fc7851f3-9765-a246-fa9d-2bd57d1b29d9'::uuid, 'member_of', (v_today - 1162), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:014:link'
   where not exists (select 1 from inst.institution_links x where x.id = '525e1e57-542a-f2cd-4b1f-b8891bd103ba'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'e008db7f-f461-8f6b-d4a2-3f8b85e5ecf0'::uuid, v_d, 'fc7851f3-9765-a246-fa9d-2bd57d1b29d9'::uuid, 10, (v_today - 26), 'A', 'weekly', true, 'demo', 'demo:743:inst:shg:014:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'e008db7f-f461-8f6b-d4a2-3f8b85e5ecf0'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '7e7b5119-856a-773a-2f77-d12197ffd25b'::uuid, v_d, 'shg', v_v[7], 'DEMO-743-SHG-015', 'Demo SHG 015 (sample)', 'డెమో స్వయం సహాయక సంఘం 015 (నమూనా)', null, 'active', 'demo', 'demo:743:inst:shg:015'
   where not exists (select 1 from inst.institutions x where x.id = '7e7b5119-856a-773a-2f77-d12197ffd25b'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'f686163d-e9e6-e305-da5f-eb3dada37f4d'::uuid, v_d, '611dea2f-e1ba-ab6a-ad0f-a7817ed40ba1'::uuid, '7e7b5119-856a-773a-2f77-d12197ffd25b'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:015:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'f686163d-e9e6-e305-da5f-eb3dada37f4d'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'd5b255c5-a270-11f3-0572-2a5be8f4baa5'::uuid, v_d, '7e7b5119-856a-773a-2f77-d12197ffd25b'::uuid, 15, (v_today - 22), 'C', 'fortnightly', true, 'demo', 'demo:743:inst:shg:015:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'd5b255c5-a270-11f3-0572-2a5be8f4baa5'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '31d89834-9d52-6c01-2e67-57e066ba06b2'::uuid, v_d, 'shg', v_v[7], 'DEMO-743-SHG-016', 'Demo SHG 016 (sample)', null, (v_today - 1910), 'active', 'demo', 'demo:743:inst:shg:016'
   where not exists (select 1 from inst.institutions x where x.id = '31d89834-9d52-6c01-2e67-57e066ba06b2'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '02418edb-8fd7-0444-9887-365317eaf247'::uuid, v_d, '611dea2f-e1ba-ab6a-ad0f-a7817ed40ba1'::uuid, '31d89834-9d52-6c01-2e67-57e066ba06b2'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:016:link'
   where not exists (select 1 from inst.institution_links x where x.id = '02418edb-8fd7-0444-9887-365317eaf247'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '4a3a61e4-25d9-e9cd-9991-605352d24a77'::uuid, v_d, '31d89834-9d52-6c01-2e67-57e066ba06b2'::uuid, 10, (v_today - 47), 'C', 'fortnightly', true, 'demo', 'demo:743:inst:shg:016:details'
   where not exists (select 1 from inst.shg_details x where x.id = '4a3a61e4-25d9-e9cd-9991-605352d24a77'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'b23a28dd-c976-7f9b-9953-1c43556522d1'::uuid, v_d, 'vo', v_v[9], 'DEMO-743-VO-05', 'Demo VO 05 (sample)', 'డెమో గ్రామ సమాఖ్య 05 (నమూనా)', (v_today - 3800), 'active', 'demo', 'demo:743:inst:vo:05'
   where not exists (select 1 from inst.institutions x where x.id = 'b23a28dd-c976-7f9b-9953-1c43556522d1'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '2568a9de-51be-cffa-73e1-ba12d1dfcf4f'::uuid, v_d, '1bc6cf76-a2c2-c066-566c-271540b98614'::uuid, 'b23a28dd-c976-7f9b-9953-1c43556522d1'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:05:link'
   where not exists (select 1 from inst.institution_links x where x.id = '2568a9de-51be-cffa-73e1-ba12d1dfcf4f'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select 'a60e99d6-ebe9-9f63-d17f-74bdba24293c'::uuid, v_d, 'b23a28dd-c976-7f9b-9953-1c43556522d1'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-743-VO-05', (v_today - 3700), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:05:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = 'a60e99d6-ebe9-9f63-d17f-74bdba24293c'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '3fc35df7-9b7a-5bee-65c9-99a8e62700eb'::uuid, v_d, 'shg', v_v[9], 'DEMO-743-SHG-017', 'Demo SHG 017 (sample)', 'డెమో స్వయం సహాయక సంఘం 017 (నమూనా)', (v_today - 1752), 'active', 'demo', 'demo:743:inst:shg:017'
   where not exists (select 1 from inst.institutions x where x.id = '3fc35df7-9b7a-5bee-65c9-99a8e62700eb'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e3248935-8089-c293-99d6-bf364e72f8cb'::uuid, v_d, 'b23a28dd-c976-7f9b-9953-1c43556522d1'::uuid, '3fc35df7-9b7a-5bee-65c9-99a8e62700eb'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:017:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e3248935-8089-c293-99d6-bf364e72f8cb'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '64f853c7-4102-9713-1660-a81ceeb404fd'::uuid, v_d, '3fc35df7-9b7a-5bee-65c9-99a8e62700eb'::uuid, 10, (v_today - 36), 'A', 'weekly', true, 'demo', 'demo:743:inst:shg:017:details'
   where not exists (select 1 from inst.shg_details x where x.id = '64f853c7-4102-9713-1660-a81ceeb404fd'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'c840e56c-88d9-0082-2fad-289cf4600cc4'::uuid, v_d, 'shg', v_v[9], 'DEMO-743-SHG-018', 'Demo SHG 018 (sample)', 'డెమో స్వయం సహాయక సంఘం 018 (నమూనా)', (v_today - 3319), 'active', 'demo', 'demo:743:inst:shg:018'
   where not exists (select 1 from inst.institutions x where x.id = 'c840e56c-88d9-0082-2fad-289cf4600cc4'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e70f941d-b597-13ff-9e83-f07716cd7735'::uuid, v_d, 'b23a28dd-c976-7f9b-9953-1c43556522d1'::uuid, 'c840e56c-88d9-0082-2fad-289cf4600cc4'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:018:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e70f941d-b597-13ff-9e83-f07716cd7735'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'fac13876-a65b-a47b-fbbe-40604d32de6c'::uuid, v_d, 'shg', v_v[9], 'DEMO-743-SHG-019', 'Demo SHG 019 (sample)', 'డెమో స్వయం సహాయక సంఘం 019 (నమూనా)', (v_today - 2754), 'active', 'demo', 'demo:743:inst:shg:019'
   where not exists (select 1 from inst.institutions x where x.id = 'fac13876-a65b-a47b-fbbe-40604d32de6c'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '17ce36e2-5319-23c8-fb7f-bd2e334de7a3'::uuid, v_d, 'b23a28dd-c976-7f9b-9953-1c43556522d1'::uuid, 'fac13876-a65b-a47b-fbbe-40604d32de6c'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:019:link'
   where not exists (select 1 from inst.institution_links x where x.id = '17ce36e2-5319-23c8-fb7f-bd2e334de7a3'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '1fa8d284-8013-37ed-04a2-acb87ce65ba5'::uuid, v_d, 'fac13876-a65b-a47b-fbbe-40604d32de6c'::uuid, 11, (v_today - 45), 'A', 'fortnightly', true, 'demo', 'demo:743:inst:shg:019:details'
   where not exists (select 1 from inst.shg_details x where x.id = '1fa8d284-8013-37ed-04a2-acb87ce65ba5'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '0f9daca7-ec7f-8249-329d-a8144bfff1c0'::uuid, v_d, 'shg', v_v[9], 'DEMO-743-SHG-020', 'Demo SHG 020 (sample)', null, null, 'active', 'demo', 'demo:743:inst:shg:020'
   where not exists (select 1 from inst.institutions x where x.id = '0f9daca7-ec7f-8249-329d-a8144bfff1c0'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '16f7c0ae-37a3-b74b-ef20-d247e2d447d4'::uuid, v_d, 'b23a28dd-c976-7f9b-9953-1c43556522d1'::uuid, '0f9daca7-ec7f-8249-329d-a8144bfff1c0'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:020:link'
   where not exists (select 1 from inst.institution_links x where x.id = '16f7c0ae-37a3-b74b-ef20-d247e2d447d4'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'c21b1bd7-1984-910a-8ebb-8e0dd63dac2e'::uuid, v_d, '0f9daca7-ec7f-8249-329d-a8144bfff1c0'::uuid, 11, (v_today - 46), 'C', 'weekly', true, 'demo', 'demo:743:inst:shg:020:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'c21b1bd7-1984-910a-8ebb-8e0dd63dac2e'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '139da519-bf05-4d8a-40fd-e2ad0fe633c0'::uuid, v_d, 'vo', v_v[11], 'DEMO-743-VO-06', 'Demo VO 06 (sample)', 'డెమో గ్రామ సమాఖ్య 06 (నమూనా)', (v_today - 3780), 'active', 'demo', 'demo:743:inst:vo:06'
   where not exists (select 1 from inst.institutions x where x.id = '139da519-bf05-4d8a-40fd-e2ad0fe633c0'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '45eeacf8-0fec-5981-1ac9-8558e657b51e'::uuid, v_d, '1bc6cf76-a2c2-c066-566c-271540b98614'::uuid, '139da519-bf05-4d8a-40fd-e2ad0fe633c0'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:06:link'
   where not exists (select 1 from inst.institution_links x where x.id = '45eeacf8-0fec-5981-1ac9-8558e657b51e'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'b397866a-9554-c122-f196-e47790fb551c'::uuid, v_d, 'shg', v_v[11], null, 'Demo SHG 021 (sample)', 'డెమో స్వయం సహాయక సంఘం 021 (నమూనా)', (v_today - 2637), 'active', 'demo', 'demo:743:inst:shg:021'
   where not exists (select 1 from inst.institutions x where x.id = 'b397866a-9554-c122-f196-e47790fb551c'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'c898d1f1-7734-ff37-7add-007c4b8d6927'::uuid, v_d, '139da519-bf05-4d8a-40fd-e2ad0fe633c0'::uuid, 'b397866a-9554-c122-f196-e47790fb551c'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:021:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'c898d1f1-7734-ff37-7add-007c4b8d6927'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '5cbb5e49-34b8-a090-c9a9-c5c85ed55d06'::uuid, v_d, 'b397866a-9554-c122-f196-e47790fb551c'::uuid, 14, (v_today - 35), 'C', 'fortnightly', true, 'demo', 'demo:743:inst:shg:021:details'
   where not exists (select 1 from inst.shg_details x where x.id = '5cbb5e49-34b8-a090-c9a9-c5c85ed55d06'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '664a862d-fefb-14dd-bc81-94ac9a6e3f4b'::uuid, v_d, 'shg', v_v[11], 'DEMO-743-SHG-022', 'Demo SHG 022 (sample)', 'డెమో స్వయం సహాయక సంఘం 022 (నమూనా)', (v_today - 1995), 'active', 'demo', 'demo:743:inst:shg:022'
   where not exists (select 1 from inst.institutions x where x.id = '664a862d-fefb-14dd-bc81-94ac9a6e3f4b'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '12529519-183b-6920-95d1-764d6fdced10'::uuid, v_d, '139da519-bf05-4d8a-40fd-e2ad0fe633c0'::uuid, '664a862d-fefb-14dd-bc81-94ac9a6e3f4b'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:022:link'
   where not exists (select 1 from inst.institution_links x where x.id = '12529519-183b-6920-95d1-764d6fdced10'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '6b04882f-1694-cd25-bcc6-bbf3f4528e7a'::uuid, v_d, '664a862d-fefb-14dd-bc81-94ac9a6e3f4b'::uuid, 15, (v_today - 25), 'C', 'fortnightly', true, 'demo', 'demo:743:inst:shg:022:details'
   where not exists (select 1 from inst.shg_details x where x.id = '6b04882f-1694-cd25-bcc6-bbf3f4528e7a'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '29ad7a23-e496-eb0a-1c35-0c63f4a990d1'::uuid, v_d, 'shg', v_v[11], 'DEMO-743-SHG-023', 'Demo SHG 023 (sample)', 'డెమో స్వయం సహాయక సంఘం 023 (నమూనా)', (v_today - 1036), 'dormant', 'demo', 'demo:743:inst:shg:023'
   where not exists (select 1 from inst.institutions x where x.id = '29ad7a23-e496-eb0a-1c35-0c63f4a990d1'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'b0d0795a-0896-ee5b-48a4-628233b85f7d'::uuid, v_d, '139da519-bf05-4d8a-40fd-e2ad0fe633c0'::uuid, '29ad7a23-e496-eb0a-1c35-0c63f4a990d1'::uuid, 'member_of', (v_today - 1036), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:023:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'b0d0795a-0896-ee5b-48a4-628233b85f7d'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'ee79afd7-4cd4-c5c2-df65-80f7d21e73bc'::uuid, v_d, '29ad7a23-e496-eb0a-1c35-0c63f4a990d1'::uuid, 15, (v_today - 59), 'A', 'fortnightly', true, 'demo', 'demo:743:inst:shg:023:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'ee79afd7-4cd4-c5c2-df65-80f7d21e73bc'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '60f20bbb-9953-4fb6-565c-ae31231e2f6d'::uuid, v_d, 'shg', v_v[11], 'DEMO-743-SHG-024', 'Demo SHG 024 (sample)', null, (v_today - 1084), 'active', 'demo', 'demo:743:inst:shg:024'
   where not exists (select 1 from inst.institutions x where x.id = '60f20bbb-9953-4fb6-565c-ae31231e2f6d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e6ab9ae4-ae8f-8127-9689-ff6e022f00ac'::uuid, v_d, '139da519-bf05-4d8a-40fd-e2ad0fe633c0'::uuid, '60f20bbb-9953-4fb6-565c-ae31231e2f6d'::uuid, 'member_of', (v_today - 1084), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:024:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e6ab9ae4-ae8f-8127-9689-ff6e022f00ac'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '6520977d-0ba9-8485-d9d0-71e6d93c7311'::uuid, v_d, 'ms', v_m[3], 'DEMO-743-MS-03', 'Demo Mandal Samakhya 03 (sample)', 'డెమో మండల సమాఖ్య 03 (నమూనా)', (v_today - 4710), 'active', 'demo', 'demo:743:inst:ms:03'
   where not exists (select 1 from inst.institutions x where x.id = '6520977d-0ba9-8485-d9d0-71e6d93c7311'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '14d29093-7619-ec19-0a32-6d9172d0b2af'::uuid, v_d, '90424cc5-2e3b-d6e1-dbdd-4fdf2b445be7'::uuid, '6520977d-0ba9-8485-d9d0-71e6d93c7311'::uuid, 'member_of', (v_today - 4700), 'Sample data for demonstration', 'demo', 'demo:743:inst:ms:03:link'
   where not exists (select 1 from inst.institution_links x where x.id = '14d29093-7619-ec19-0a32-6d9172d0b2af'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select 'd4b9265a-7cfc-eced-e8bf-8973c1d89043'::uuid, v_d, '6520977d-0ba9-8485-d9d0-71e6d93c7311'::uuid, 'macs', 'Sample registering authority (demo)', 'DEMO-REG-743-MS-03', (v_today - 4600), 'due', 'Sample data for demonstration', 'demo', 'demo:743:inst:ms:03:reg:macs'
   where not exists (select 1 from inst.registrations x where x.id = 'd4b9265a-7cfc-eced-e8bf-8973c1d89043'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '7b916c23-b4e9-e14c-bb73-f7214957d74d'::uuid, v_d, 'vo', v_v[13], 'DEMO-743-VO-07', 'Demo VO 07 (sample)', 'డెమో గ్రామ సమాఖ్య 07 (నమూనా)', (v_today - 3760), 'active', 'demo', 'demo:743:inst:vo:07'
   where not exists (select 1 from inst.institutions x where x.id = '7b916c23-b4e9-e14c-bb73-f7214957d74d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '167c8c94-fddf-3dab-9a1a-bf9ee56c60bc'::uuid, v_d, '6520977d-0ba9-8485-d9d0-71e6d93c7311'::uuid, '7b916c23-b4e9-e14c-bb73-f7214957d74d'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:07:link'
   where not exists (select 1 from inst.institution_links x where x.id = '167c8c94-fddf-3dab-9a1a-bf9ee56c60bc'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select 'f679569e-13c4-733c-b1a3-c1eceb090c12'::uuid, v_d, '7b916c23-b4e9-e14c-bb73-f7214957d74d'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-743-VO-07', (v_today - 3700), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:07:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = 'f679569e-13c4-733c-b1a3-c1eceb090c12'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '092844c8-f360-38b0-04b7-9104db2a527b'::uuid, v_d, 'shg', v_v[13], 'DEMO-743-SHG-025', 'Demo SHG 025 (sample)', 'డెమో స్వయం సహాయక సంఘం 025 (నమూనా)', null, 'active', 'demo', 'demo:743:inst:shg:025'
   where not exists (select 1 from inst.institutions x where x.id = '092844c8-f360-38b0-04b7-9104db2a527b'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ce8bfe4f-360c-6c1d-1004-0ab3a6941baa'::uuid, v_d, '7b916c23-b4e9-e14c-bb73-f7214957d74d'::uuid, '092844c8-f360-38b0-04b7-9104db2a527b'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:025:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ce8bfe4f-360c-6c1d-1004-0ab3a6941baa'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'fccbeebe-ba4b-b8d7-c733-ffbdda6d0002'::uuid, v_d, '092844c8-f360-38b0-04b7-9104db2a527b'::uuid, 13, (v_today - 36), 'B', 'weekly', true, 'demo', 'demo:743:inst:shg:025:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'fccbeebe-ba4b-b8d7-c733-ffbdda6d0002'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '59c86679-a104-2e6b-dfab-08489ac67b65'::uuid, v_d, 'shg', v_v[13], 'DEMO-743-SHG-026', 'Demo SHG 026 (sample)', 'డెమో స్వయం సహాయక సంఘం 026 (నమూనా)', (v_today - 1682), 'active', 'demo', 'demo:743:inst:shg:026'
   where not exists (select 1 from inst.institutions x where x.id = '59c86679-a104-2e6b-dfab-08489ac67b65'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'd942cd8e-f510-85dd-392a-923f86c8f270'::uuid, v_d, '7b916c23-b4e9-e14c-bb73-f7214957d74d'::uuid, '59c86679-a104-2e6b-dfab-08489ac67b65'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:026:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'd942cd8e-f510-85dd-392a-923f86c8f270'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '98b9fcc5-82a6-1aaf-d1b0-861ae657a898'::uuid, v_d, '59c86679-a104-2e6b-dfab-08489ac67b65'::uuid, 11, (v_today - 37), 'C', 'weekly', true, 'demo', 'demo:743:inst:shg:026:details'
   where not exists (select 1 from inst.shg_details x where x.id = '98b9fcc5-82a6-1aaf-d1b0-861ae657a898'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '4cf6b26a-322a-e5e7-72ea-38011b431a9f'::uuid, v_d, 'shg', v_v[13], 'DEMO-743-SHG-027', 'Demo SHG 027 (sample)', 'డెమో స్వయం సహాయక సంఘం 027 (నమూనా)', (v_today - 523), 'active', 'demo', 'demo:743:inst:shg:027'
   where not exists (select 1 from inst.institutions x where x.id = '4cf6b26a-322a-e5e7-72ea-38011b431a9f'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '6fab141b-9f4a-e831-4681-1b70e0f63498'::uuid, v_d, '7b916c23-b4e9-e14c-bb73-f7214957d74d'::uuid, '4cf6b26a-322a-e5e7-72ea-38011b431a9f'::uuid, 'member_of', (v_today - 523), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:027:link'
   where not exists (select 1 from inst.institution_links x where x.id = '6fab141b-9f4a-e831-4681-1b70e0f63498'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '7d89caab-aa2a-263a-cb09-5a05c1c783cd'::uuid, v_d, '4cf6b26a-322a-e5e7-72ea-38011b431a9f'::uuid, 12, (v_today - 30), 'A', 'fortnightly', false, 'demo', 'demo:743:inst:shg:027:details'
   where not exists (select 1 from inst.shg_details x where x.id = '7d89caab-aa2a-263a-cb09-5a05c1c783cd'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'bb5b63d6-e56e-f552-23db-24c8c801f933'::uuid, v_d, 'shg', v_v[13], null, 'Demo SHG 028 (sample)', null, (v_today - 1854), 'active', 'demo', 'demo:743:inst:shg:028'
   where not exists (select 1 from inst.institutions x where x.id = 'bb5b63d6-e56e-f552-23db-24c8c801f933'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'c19179a6-1db4-64c5-b65b-00ef51fef2c1'::uuid, v_d, '7b916c23-b4e9-e14c-bb73-f7214957d74d'::uuid, 'bb5b63d6-e56e-f552-23db-24c8c801f933'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:028:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'c19179a6-1db4-64c5-b65b-00ef51fef2c1'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '3c5f18a7-0034-e3a7-0e05-3e1d8c23cff6'::uuid, v_d, 'bb5b63d6-e56e-f552-23db-24c8c801f933'::uuid, 11, (v_today - 35), 'C', 'monthly', true, 'demo', 'demo:743:inst:shg:028:details'
   where not exists (select 1 from inst.shg_details x where x.id = '3c5f18a7-0034-e3a7-0e05-3e1d8c23cff6'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '5c1fff1d-21bb-9f2d-5d14-5d57f3cd1808'::uuid, v_d, 'vo', v_v[15], 'DEMO-743-VO-08', 'Demo VO 08 (sample)', 'డెమో గ్రామ సమాఖ్య 08 (నమూనా)', (v_today - 3740), 'active', 'demo', 'demo:743:inst:vo:08'
   where not exists (select 1 from inst.institutions x where x.id = '5c1fff1d-21bb-9f2d-5d14-5d57f3cd1808'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'b54b3035-de7e-c97d-acd2-eae25711142b'::uuid, v_d, '6520977d-0ba9-8485-d9d0-71e6d93c7311'::uuid, '5c1fff1d-21bb-9f2d-5d14-5d57f3cd1808'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:08:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'b54b3035-de7e-c97d-acd2-eae25711142b'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'd8f89178-bcc2-3a90-3d2e-ac4dfc08316d'::uuid, v_d, 'shg', v_v[15], 'DEMO-743-SHG-029', 'Demo SHG 029 (sample)', 'డెమో స్వయం సహాయక సంఘం 029 (నమూనా)', (v_today - 1855), 'active', 'demo', 'demo:743:inst:shg:029'
   where not exists (select 1 from inst.institutions x where x.id = 'd8f89178-bcc2-3a90-3d2e-ac4dfc08316d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '9ad4ac63-af89-3e21-3d58-4a089e8f06b6'::uuid, v_d, '5c1fff1d-21bb-9f2d-5d14-5d57f3cd1808'::uuid, 'd8f89178-bcc2-3a90-3d2e-ac4dfc08316d'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:029:link'
   where not exists (select 1 from inst.institution_links x where x.id = '9ad4ac63-af89-3e21-3d58-4a089e8f06b6'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '0b7d3fe6-b4b6-f086-cc6d-c92e2d71a6b2'::uuid, v_d, 'd8f89178-bcc2-3a90-3d2e-ac4dfc08316d'::uuid, 11, (v_today - 36), 'C', 'monthly', true, 'demo', 'demo:743:inst:shg:029:details'
   where not exists (select 1 from inst.shg_details x where x.id = '0b7d3fe6-b4b6-f086-cc6d-c92e2d71a6b2'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'be2ce42b-7730-253d-18d4-f64b64bdf4f8'::uuid, v_d, 'shg', v_v[15], 'DEMO-743-SHG-030', 'Demo SHG 030 (sample)', 'డెమో స్వయం సహాయక సంఘం 030 (నమూనా)', null, 'active', 'demo', 'demo:743:inst:shg:030'
   where not exists (select 1 from inst.institutions x where x.id = 'be2ce42b-7730-253d-18d4-f64b64bdf4f8'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '91d984ca-4ebc-3785-909b-66b1d46f0df8'::uuid, v_d, '5c1fff1d-21bb-9f2d-5d14-5d57f3cd1808'::uuid, 'be2ce42b-7730-253d-18d4-f64b64bdf4f8'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:030:link'
   where not exists (select 1 from inst.institution_links x where x.id = '91d984ca-4ebc-3785-909b-66b1d46f0df8'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '426950f6-09ff-1446-eda0-ebb90890f577'::uuid, v_d, 'shg', v_v[15], 'DEMO-743-SHG-031', 'Demo SHG 031 (sample)', 'డెమో స్వయం సహాయక సంఘం 031 (నమూనా)', (v_today - 2982), 'active', 'demo', 'demo:743:inst:shg:031'
   where not exists (select 1 from inst.institutions x where x.id = '426950f6-09ff-1446-eda0-ebb90890f577'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '4ac39fb5-6297-ea00-494c-44add8fa064d'::uuid, v_d, '5c1fff1d-21bb-9f2d-5d14-5d57f3cd1808'::uuid, '426950f6-09ff-1446-eda0-ebb90890f577'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:031:link'
   where not exists (select 1 from inst.institution_links x where x.id = '4ac39fb5-6297-ea00-494c-44add8fa064d'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '622ed7fe-839f-135c-5200-ad28eafd4a07'::uuid, v_d, '426950f6-09ff-1446-eda0-ebb90890f577'::uuid, 15, (v_today - 39), 'A', 'weekly', false, 'demo', 'demo:743:inst:shg:031:details'
   where not exists (select 1 from inst.shg_details x where x.id = '622ed7fe-839f-135c-5200-ad28eafd4a07'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '16de6b22-8138-ac90-aaf8-e2ea5c2216fb'::uuid, v_d, 'shg', v_v[15], 'DEMO-743-SHG-032', 'Demo SHG 032 (sample)', null, (v_today - 822), 'active', 'demo', 'demo:743:inst:shg:032'
   where not exists (select 1 from inst.institutions x where x.id = '16de6b22-8138-ac90-aaf8-e2ea5c2216fb'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '59ff0b44-0ca2-20cb-3f92-30b7ef74a539'::uuid, v_d, '5c1fff1d-21bb-9f2d-5d14-5d57f3cd1808'::uuid, '16de6b22-8138-ac90-aaf8-e2ea5c2216fb'::uuid, 'member_of', (v_today - 822), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:032:link'
   where not exists (select 1 from inst.institution_links x where x.id = '59ff0b44-0ca2-20cb-3f92-30b7ef74a539'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '3d745240-1786-1131-42b3-f0fee24802fa'::uuid, v_d, '16de6b22-8138-ac90-aaf8-e2ea5c2216fb'::uuid, 13, (v_today - 38), 'A', 'fortnightly', false, 'demo', 'demo:743:inst:shg:032:details'
   where not exists (select 1 from inst.shg_details x where x.id = '3d745240-1786-1131-42b3-f0fee24802fa'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'ba8fc099-f198-87d2-594b-c3828fb305a4'::uuid, v_d, 'vo', v_v[17], 'DEMO-743-VO-09', 'Demo VO 09 (sample)', 'డెమో గ్రామ సమాఖ్య 09 (నమూనా)', (v_today - 3720), 'active', 'demo', 'demo:743:inst:vo:09'
   where not exists (select 1 from inst.institutions x where x.id = 'ba8fc099-f198-87d2-594b-c3828fb305a4'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e5392af5-4634-43cf-d78d-9a0f90a11162'::uuid, v_d, '6520977d-0ba9-8485-d9d0-71e6d93c7311'::uuid, 'ba8fc099-f198-87d2-594b-c3828fb305a4'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:09:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e5392af5-4634-43cf-d78d-9a0f90a11162'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '5b30dae2-705b-6378-99d4-09bf76eea4fb'::uuid, v_d, 'ba8fc099-f198-87d2-594b-c3828fb305a4'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-743-VO-09', (v_today - 3700), 'overdue', 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:09:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = '5b30dae2-705b-6378-99d4-09bf76eea4fb'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'aaa3bce4-5dfe-758b-7f96-b48e8dd2f12b'::uuid, v_d, 'shg', v_v[17], 'DEMO-743-SHG-033', 'Demo SHG 033 (sample)', 'డెమో స్వయం సహాయక సంఘం 033 (నమూనా)', (v_today - 2164), 'active', 'demo', 'demo:743:inst:shg:033'
   where not exists (select 1 from inst.institutions x where x.id = 'aaa3bce4-5dfe-758b-7f96-b48e8dd2f12b'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ba011896-e18a-6366-ed83-cf26dc9ff62f'::uuid, v_d, 'ba8fc099-f198-87d2-594b-c3828fb305a4'::uuid, 'aaa3bce4-5dfe-758b-7f96-b48e8dd2f12b'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:033:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ba011896-e18a-6366-ed83-cf26dc9ff62f'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '51506695-36af-4be7-3665-bf598da128a6'::uuid, v_d, 'aaa3bce4-5dfe-758b-7f96-b48e8dd2f12b'::uuid, 15, (v_today - 49), 'C', 'monthly', true, 'demo', 'demo:743:inst:shg:033:details'
   where not exists (select 1 from inst.shg_details x where x.id = '51506695-36af-4be7-3665-bf598da128a6'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '54674eaf-96d5-7c55-798d-81e6017ecb20'::uuid, v_d, 'shg', v_v[17], 'DEMO-743-SHG-034', 'Demo SHG 034 (sample)', 'డెమో స్వయం సహాయక సంఘం 034 (నమూనా)', (v_today - 1762), 'active', 'demo', 'demo:743:inst:shg:034'
   where not exists (select 1 from inst.institutions x where x.id = '54674eaf-96d5-7c55-798d-81e6017ecb20'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '41d29629-d6e3-f1d9-2354-1d738438f008'::uuid, v_d, 'ba8fc099-f198-87d2-594b-c3828fb305a4'::uuid, '54674eaf-96d5-7c55-798d-81e6017ecb20'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:034:link'
   where not exists (select 1 from inst.institution_links x where x.id = '41d29629-d6e3-f1d9-2354-1d738438f008'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '1dce2076-8762-bc32-19c9-2ada0f9391dc'::uuid, v_d, '54674eaf-96d5-7c55-798d-81e6017ecb20'::uuid, 10, (v_today - 15), 'A', 'fortnightly', true, 'demo', 'demo:743:inst:shg:034:details'
   where not exists (select 1 from inst.shg_details x where x.id = '1dce2076-8762-bc32-19c9-2ada0f9391dc'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '5d0ca239-12a7-85a7-0932-dfddf395d332'::uuid, v_d, 'shg', v_v[17], null, 'Demo SHG 035 (sample)', 'డెమో స్వయం సహాయక సంఘం 035 (నమూనా)', null, 'active', 'demo', 'demo:743:inst:shg:035'
   where not exists (select 1 from inst.institutions x where x.id = '5d0ca239-12a7-85a7-0932-dfddf395d332'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '78587084-9b3e-ccc3-8c15-94673deb559b'::uuid, v_d, 'ba8fc099-f198-87d2-594b-c3828fb305a4'::uuid, '5d0ca239-12a7-85a7-0932-dfddf395d332'::uuid, 'member_of', (v_today - 617), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:035:link'
   where not exists (select 1 from inst.institution_links x where x.id = '78587084-9b3e-ccc3-8c15-94673deb559b'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '62a39d46-21bc-5a06-5444-60b7a3736e52'::uuid, v_d, '5d0ca239-12a7-85a7-0932-dfddf395d332'::uuid, 11, (v_today - 22), 'A', 'weekly', true, 'demo', 'demo:743:inst:shg:035:details'
   where not exists (select 1 from inst.shg_details x where x.id = '62a39d46-21bc-5a06-5444-60b7a3736e52'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '6618cdab-d78a-f899-bf8e-c91c88a239c9'::uuid, v_d, 'shg', v_v[17], 'DEMO-743-SHG-036', 'Demo SHG 036 (sample)', null, (v_today - 3083), 'active', 'demo', 'demo:743:inst:shg:036'
   where not exists (select 1 from inst.institutions x where x.id = '6618cdab-d78a-f899-bf8e-c91c88a239c9'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '98ba3eda-f3c7-beca-4322-fe44f079fa7e'::uuid, v_d, 'ba8fc099-f198-87d2-594b-c3828fb305a4'::uuid, '6618cdab-d78a-f899-bf8e-c91c88a239c9'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:036:link'
   where not exists (select 1 from inst.institution_links x where x.id = '98ba3eda-f3c7-beca-4322-fe44f079fa7e'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '7b4f098c-b270-2f1b-4597-01041fa25724'::uuid, v_d, 'ms', v_m[4], 'DEMO-743-MS-04', 'Demo Mandal Samakhya 04 (sample)', 'డెమో మండల సమాఖ్య 04 (నమూనా)', (v_today - 4680), 'active', 'demo', 'demo:743:inst:ms:04'
   where not exists (select 1 from inst.institutions x where x.id = '7b4f098c-b270-2f1b-4597-01041fa25724'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '446e9e2a-55ae-b6a0-7d25-e1f244183b25'::uuid, v_d, '90424cc5-2e3b-d6e1-dbdd-4fdf2b445be7'::uuid, '7b4f098c-b270-2f1b-4597-01041fa25724'::uuid, 'member_of', (v_today - 4700), 'Sample data for demonstration', 'demo', 'demo:743:inst:ms:04:link'
   where not exists (select 1 from inst.institution_links x where x.id = '446e9e2a-55ae-b6a0-7d25-e1f244183b25'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '548341f0-3b76-e6e8-b281-d7f700c44aa5'::uuid, v_d, '7b4f098c-b270-2f1b-4597-01041fa25724'::uuid, 'macs', 'Sample registering authority (demo)', 'DEMO-REG-743-MS-04', (v_today - 4600), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:ms:04:reg:macs'
   where not exists (select 1 from inst.registrations x where x.id = '548341f0-3b76-e6e8-b281-d7f700c44aa5'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'b1a70fbc-71b7-2ddd-3f16-25f846e21a67'::uuid, v_d, 'vo', v_v[19], 'DEMO-743-VO-10', 'Demo VO 10 (sample)', 'డెమో గ్రామ సమాఖ్య 10 (నమూనా)', (v_today - 3700), 'active', 'demo', 'demo:743:inst:vo:10'
   where not exists (select 1 from inst.institutions x where x.id = 'b1a70fbc-71b7-2ddd-3f16-25f846e21a67'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e8f38f03-d5bc-43bf-006a-e0dbcccd7dae'::uuid, v_d, '7b4f098c-b270-2f1b-4597-01041fa25724'::uuid, 'b1a70fbc-71b7-2ddd-3f16-25f846e21a67'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:10:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e8f38f03-d5bc-43bf-006a-e0dbcccd7dae'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '83c1b0bc-29dc-6a4d-0c09-c954142d17b1'::uuid, v_d, 'shg', v_v[19], 'DEMO-743-SHG-037', 'Demo SHG 037 (sample)', 'డెమో స్వయం సహాయక సంఘం 037 (నమూనా)', (v_today - 3092), 'active', 'demo', 'demo:743:inst:shg:037'
   where not exists (select 1 from inst.institutions x where x.id = '83c1b0bc-29dc-6a4d-0c09-c954142d17b1'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'd83e7fdf-285b-44f2-b602-36e3f3a1a4f7'::uuid, v_d, 'b1a70fbc-71b7-2ddd-3f16-25f846e21a67'::uuid, '83c1b0bc-29dc-6a4d-0c09-c954142d17b1'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:037:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'd83e7fdf-285b-44f2-b602-36e3f3a1a4f7'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'abca46c0-0654-e35c-1098-527066c6dfca'::uuid, v_d, '83c1b0bc-29dc-6a4d-0c09-c954142d17b1'::uuid, 14, (v_today - 56), 'B', 'monthly', false, 'demo', 'demo:743:inst:shg:037:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'abca46c0-0654-e35c-1098-527066c6dfca'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '2b6936b7-6d94-43e6-741f-78d7503dac0c'::uuid, v_d, 'shg', v_v[19], 'DEMO-743-SHG-038', 'Demo SHG 038 (sample)', 'డెమో స్వయం సహాయక సంఘం 038 (నమూనా)', (v_today - 491), 'active', 'demo', 'demo:743:inst:shg:038'
   where not exists (select 1 from inst.institutions x where x.id = '2b6936b7-6d94-43e6-741f-78d7503dac0c'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'bd9360b7-9f1e-2615-3ad9-64b333024530'::uuid, v_d, 'b1a70fbc-71b7-2ddd-3f16-25f846e21a67'::uuid, '2b6936b7-6d94-43e6-741f-78d7503dac0c'::uuid, 'member_of', (v_today - 491), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:038:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'bd9360b7-9f1e-2615-3ad9-64b333024530'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'b4535d53-ea9c-2730-6e38-db2d7d5abb8b'::uuid, v_d, '2b6936b7-6d94-43e6-741f-78d7503dac0c'::uuid, 12, (v_today - 45), 'A', 'monthly', true, 'demo', 'demo:743:inst:shg:038:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'b4535d53-ea9c-2730-6e38-db2d7d5abb8b'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '540bfad0-54dc-ae61-b3fc-8857e26ab1a5'::uuid, v_d, 'shg', v_v[19], 'DEMO-743-SHG-039', 'Demo SHG 039 (sample)', 'డెమో స్వయం సహాయక సంఘం 039 (నమూనా)', (v_today - 2384), 'active', 'demo', 'demo:743:inst:shg:039'
   where not exists (select 1 from inst.institutions x where x.id = '540bfad0-54dc-ae61-b3fc-8857e26ab1a5'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e4cad876-8c5c-b4b7-d338-b039f8ef1e0f'::uuid, v_d, 'b1a70fbc-71b7-2ddd-3f16-25f846e21a67'::uuid, '540bfad0-54dc-ae61-b3fc-8857e26ab1a5'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:039:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e4cad876-8c5c-b4b7-d338-b039f8ef1e0f'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'a42cd743-cd7f-8f57-b75e-67d9d46bd4a1'::uuid, v_d, '540bfad0-54dc-ae61-b3fc-8857e26ab1a5'::uuid, 10, (v_today - 33), 'B', 'fortnightly', true, 'demo', 'demo:743:inst:shg:039:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'a42cd743-cd7f-8f57-b75e-67d9d46bd4a1'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '2ce9dce1-89de-c75a-93d8-1218f3eedb4e'::uuid, v_d, 'shg', v_v[19], 'DEMO-743-SHG-040', 'Demo SHG 040 (sample)', null, null, 'active', 'demo', 'demo:743:inst:shg:040'
   where not exists (select 1 from inst.institutions x where x.id = '2ce9dce1-89de-c75a-93d8-1218f3eedb4e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '659da07f-8c1f-9908-a23b-78fe42afef31'::uuid, v_d, 'b1a70fbc-71b7-2ddd-3f16-25f846e21a67'::uuid, '2ce9dce1-89de-c75a-93d8-1218f3eedb4e'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:040:link'
   where not exists (select 1 from inst.institution_links x where x.id = '659da07f-8c1f-9908-a23b-78fe42afef31'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '5de49438-9b10-1ded-c61c-578ff7d24c5e'::uuid, v_d, '2ce9dce1-89de-c75a-93d8-1218f3eedb4e'::uuid, 11, (v_today - 58), 'B', 'fortnightly', true, 'demo', 'demo:743:inst:shg:040:details'
   where not exists (select 1 from inst.shg_details x where x.id = '5de49438-9b10-1ded-c61c-578ff7d24c5e'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '81afddde-2002-e098-93cc-d0f804bf225a'::uuid, v_d, 'vo', v_v[21], 'DEMO-743-VO-11', 'Demo VO 11 (sample)', 'డెమో గ్రామ సమాఖ్య 11 (నమూనా)', (v_today - 3680), 'active', 'demo', 'demo:743:inst:vo:11'
   where not exists (select 1 from inst.institutions x where x.id = '81afddde-2002-e098-93cc-d0f804bf225a'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '0b151857-2191-6e3d-d698-850d2f089edc'::uuid, v_d, '7b4f098c-b270-2f1b-4597-01041fa25724'::uuid, '81afddde-2002-e098-93cc-d0f804bf225a'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:11:link'
   where not exists (select 1 from inst.institution_links x where x.id = '0b151857-2191-6e3d-d698-850d2f089edc'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select 'b183e943-45fb-a7ac-3073-2d86f6c0091a'::uuid, v_d, '81afddde-2002-e098-93cc-d0f804bf225a'::uuid, 'societies', 'Sample registering authority (demo)', 'DEMO-REG-743-VO-11', (v_today - 3700), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:11:reg:societies'
   where not exists (select 1 from inst.registrations x where x.id = 'b183e943-45fb-a7ac-3073-2d86f6c0091a'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'bd050fb0-a98a-51ca-8973-baf7ee421f46'::uuid, v_d, 'shg', v_v[21], 'DEMO-743-SHG-041', 'Demo SHG 041 (sample)', 'డెమో స్వయం సహాయక సంఘం 041 (నమూనా)', (v_today - 1350), 'active', 'demo', 'demo:743:inst:shg:041'
   where not exists (select 1 from inst.institutions x where x.id = 'bd050fb0-a98a-51ca-8973-baf7ee421f46'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e9762060-5523-abbb-41cc-56bbe1cbbc0c'::uuid, v_d, '81afddde-2002-e098-93cc-d0f804bf225a'::uuid, 'bd050fb0-a98a-51ca-8973-baf7ee421f46'::uuid, 'member_of', (v_today - 1350), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:041:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e9762060-5523-abbb-41cc-56bbe1cbbc0c'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '97ee4f3a-e5ba-179d-7bdc-abd30aaaea75'::uuid, v_d, 'bd050fb0-a98a-51ca-8973-baf7ee421f46'::uuid, 15, (v_today - 22), 'C', 'weekly', true, 'demo', 'demo:743:inst:shg:041:details'
   where not exists (select 1 from inst.shg_details x where x.id = '97ee4f3a-e5ba-179d-7bdc-abd30aaaea75'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '89a2cef6-d204-97b2-bded-f9766788d406'::uuid, v_d, 'shg', v_v[21], null, 'Demo SHG 042 (sample)', 'డెమో స్వయం సహాయక సంఘం 042 (నమూనా)', (v_today - 1811), 'active', 'demo', 'demo:743:inst:shg:042'
   where not exists (select 1 from inst.institutions x where x.id = '89a2cef6-d204-97b2-bded-f9766788d406'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '10fd4014-6048-0e25-657b-12b509a0757c'::uuid, v_d, '81afddde-2002-e098-93cc-d0f804bf225a'::uuid, '89a2cef6-d204-97b2-bded-f9766788d406'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:042:link'
   where not exists (select 1 from inst.institution_links x where x.id = '10fd4014-6048-0e25-657b-12b509a0757c'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '7af55833-38c0-e8fe-391a-438ac26a80c5'::uuid, v_d, 'shg', v_v[21], 'DEMO-743-SHG-043', 'Demo SHG 043 (sample)', 'డెమో స్వయం సహాయక సంఘం 043 (నమూనా)', (v_today - 2145), 'active', 'demo', 'demo:743:inst:shg:043'
   where not exists (select 1 from inst.institutions x where x.id = '7af55833-38c0-e8fe-391a-438ac26a80c5'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'ef72b166-48f1-a831-85b4-48a43722e5f9'::uuid, v_d, '81afddde-2002-e098-93cc-d0f804bf225a'::uuid, '7af55833-38c0-e8fe-391a-438ac26a80c5'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:043:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'ef72b166-48f1-a831-85b4-48a43722e5f9'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'ac643a30-4999-f291-3ca3-76a87346f0c4'::uuid, v_d, '7af55833-38c0-e8fe-391a-438ac26a80c5'::uuid, 11, (v_today - 29), 'B', 'monthly', true, 'demo', 'demo:743:inst:shg:043:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'ac643a30-4999-f291-3ca3-76a87346f0c4'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'ea65cd06-97dc-987f-957f-0d8d185a2b3d'::uuid, v_d, 'shg', v_v[21], 'DEMO-743-SHG-044', 'Demo SHG 044 (sample)', null, (v_today - 417), 'active', 'demo', 'demo:743:inst:shg:044'
   where not exists (select 1 from inst.institutions x where x.id = 'ea65cd06-97dc-987f-957f-0d8d185a2b3d'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'dfd0dcdd-98a8-e202-9e8f-1168832989d0'::uuid, v_d, '81afddde-2002-e098-93cc-d0f804bf225a'::uuid, 'ea65cd06-97dc-987f-957f-0d8d185a2b3d'::uuid, 'member_of', (v_today - 417), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:044:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'dfd0dcdd-98a8-e202-9e8f-1168832989d0'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'efe49d23-b003-047b-bfab-ece649f859ee'::uuid, v_d, 'ea65cd06-97dc-987f-957f-0d8d185a2b3d'::uuid, 10, (v_today - 54), 'B', 'weekly', true, 'demo', 'demo:743:inst:shg:044:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'efe49d23-b003-047b-bfab-ece649f859ee'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'dccc4b71-6976-61dc-3b0d-af210934139f'::uuid, v_d, 'vo', v_v[23], 'DEMO-743-VO-12', 'Demo VO 12 (sample)', 'డెమో గ్రామ సమాఖ్య 12 (నమూనా)', (v_today - 3660), 'active', 'demo', 'demo:743:inst:vo:12'
   where not exists (select 1 from inst.institutions x where x.id = 'dccc4b71-6976-61dc-3b0d-af210934139f'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '0889db16-8f90-8560-8cea-575fc8d0650c'::uuid, v_d, '7b4f098c-b270-2f1b-4597-01041fa25724'::uuid, 'dccc4b71-6976-61dc-3b0d-af210934139f'::uuid, 'member_of', (v_today - 3800), 'Sample data for demonstration', 'demo', 'demo:743:inst:vo:12:link'
   where not exists (select 1 from inst.institution_links x where x.id = '0889db16-8f90-8560-8cea-575fc8d0650c'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'a6513130-a98e-d5ba-777f-a7ee21a0cabd'::uuid, v_d, 'shg', v_v[23], 'DEMO-743-SHG-045', 'Demo SHG 045 (sample)', 'డెమో స్వయం సహాయక సంఘం 045 (నమూనా)', null, 'active', 'demo', 'demo:743:inst:shg:045'
   where not exists (select 1 from inst.institutions x where x.id = 'a6513130-a98e-d5ba-777f-a7ee21a0cabd'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '159e3d68-86ad-ed62-e086-f962becbcbd4'::uuid, v_d, 'dccc4b71-6976-61dc-3b0d-af210934139f'::uuid, 'a6513130-a98e-d5ba-777f-a7ee21a0cabd'::uuid, 'member_of', (v_today - 924), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:045:link'
   where not exists (select 1 from inst.institution_links x where x.id = '159e3d68-86ad-ed62-e086-f962becbcbd4'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'f020deb4-8eed-cc3f-1446-bccbc60efaaa'::uuid, v_d, 'a6513130-a98e-d5ba-777f-a7ee21a0cabd'::uuid, 15, (v_today - 18), 'C', 'weekly', true, 'demo', 'demo:743:inst:shg:045:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'f020deb4-8eed-cc3f-1446-bccbc60efaaa'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '6bdc3f34-7f98-28c1-ec17-ced8e4457eed'::uuid, v_d, 'shg', v_v[23], 'DEMO-743-SHG-046', 'Demo SHG 046 (sample)', 'డెమో స్వయం సహాయక సంఘం 046 (నమూనా)', (v_today - 1316), 'active', 'demo', 'demo:743:inst:shg:046'
   where not exists (select 1 from inst.institutions x where x.id = '6bdc3f34-7f98-28c1-ec17-ced8e4457eed'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'e3c0dd61-21ad-c402-b3c0-a32f2717c58f'::uuid, v_d, 'dccc4b71-6976-61dc-3b0d-af210934139f'::uuid, '6bdc3f34-7f98-28c1-ec17-ced8e4457eed'::uuid, 'member_of', (v_today - 1316), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:046:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'e3c0dd61-21ad-c402-b3c0-a32f2717c58f'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select 'ccd9ba7e-e76f-fa67-2b86-e95edfbb39eb'::uuid, v_d, '6bdc3f34-7f98-28c1-ec17-ced8e4457eed'::uuid, 10, (v_today - 22), 'B', 'weekly', false, 'demo', 'demo:743:inst:shg:046:details'
   where not exists (select 1 from inst.shg_details x where x.id = 'ccd9ba7e-e76f-fa67-2b86-e95edfbb39eb'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'a4162401-02dc-382b-281f-439932dd355a'::uuid, v_d, 'shg', v_v[23], 'DEMO-743-SHG-047', 'Demo SHG 047 (sample)', 'డెమో స్వయం సహాయక సంఘం 047 (నమూనా)', (v_today - 2578), 'active', 'demo', 'demo:743:inst:shg:047'
   where not exists (select 1 from inst.institutions x where x.id = 'a4162401-02dc-382b-281f-439932dd355a'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '125bff19-3395-ad10-fabf-ca232699c0d0'::uuid, v_d, 'dccc4b71-6976-61dc-3b0d-af210934139f'::uuid, 'a4162401-02dc-382b-281f-439932dd355a'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:047:link'
   where not exists (select 1 from inst.institution_links x where x.id = '125bff19-3395-ad10-fabf-ca232699c0d0'::uuid);
  insert into inst.shg_details (id, district_id, institution_id, members_count, members_as_of, grade, meeting_frequency, bank_linked, source_system, source_record_id)
  select '8d65d8f4-833c-53fb-82ab-579c54cf8f55'::uuid, v_d, 'a4162401-02dc-382b-281f-439932dd355a'::uuid, 11, (v_today - 17), 'B', 'weekly', true, 'demo', 'demo:743:inst:shg:047:details'
   where not exists (select 1 from inst.shg_details x where x.id = '8d65d8f4-833c-53fb-82ab-579c54cf8f55'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '12b01097-7783-0a7f-b81f-0ee4571fd8c7'::uuid, v_d, 'shg', v_v[23], 'DEMO-743-SHG-048', 'Demo SHG 048 (sample)', null, (v_today - 2594), 'active', 'demo', 'demo:743:inst:shg:048'
   where not exists (select 1 from inst.institutions x where x.id = '12b01097-7783-0a7f-b81f-0ee4571fd8c7'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '4ceaf4ff-8dd6-cb02-7f66-2ff5360bc965'::uuid, v_d, 'dccc4b71-6976-61dc-3b0d-af210934139f'::uuid, '12b01097-7783-0a7f-b81f-0ee4571fd8c7'::uuid, 'member_of', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:shg:048:link'
   where not exists (select 1 from inst.institution_links x where x.id = '4ceaf4ff-8dd6-cb02-7f66-2ff5360bc965'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid, v_d, 'fpo', v_m[1], 'DEMO-743-FPO-01', 'Demo FPO 01 — sample', 'డెమో రైతు ఉత్పత్తిదారుల సంస్థ 01 (నమూనా)', (v_today - 1600), 'active', 'demo', 'demo:743:inst:fpo:01'
   where not exists (select 1 from inst.institutions x where x.id = 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '44bf46e4-3d6b-560e-eed9-a24893498884'::uuid, v_d, '736360a5-0e36-fc4a-5e52-08820ecb245e'::uuid, 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid, 'promoted_by', (v_today - 1500), 'Sample data for demonstration', 'demo', 'demo:743:inst:fpo:01:link'
   where not exists (select 1 from inst.institution_links x where x.id = '44bf46e4-3d6b-560e-eed9-a24893498884'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '80a43604-9557-a4fb-2792-58608a9ceaa3'::uuid, v_d, 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid, 'companies_act_pc', 'Sample registering authority (demo)', 'DEMO-REG-743-FPO-01', (v_today - 1450), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:fpo:01:reg:company'
   where not exists (select 1 from inst.registrations x where x.id = '80a43604-9557-a4fb-2792-58608a9ceaa3'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '47d8d14a-8703-836c-3164-a36426e49ed0'::uuid, v_d, 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid, 'gst', 'Sample tax authority (demo)', 'DEMO-GST-743-FPO-01', (v_today - 1300), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:fpo:01:reg:gst'
   where not exists (select 1 from inst.registrations x where x.id = '47d8d14a-8703-836c-3164-a36426e49ed0'::uuid);
  insert into inst.fpo_details (id, district_id, institution_id, legal_form, shareholders_count, women_shareholders_count, shareholders_as_of, share_capital_inr, commodities, ceo_in_place, turnover_inr, turnover_fy, source_system, source_record_id)
  select 'ce6fd4b2-e7b1-2e95-84b2-f7496ccac42f'::uuid, v_d, 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid, 'producer_company', 771, 616, (v_today - 30), 771000, array['Sample millets (demo)', 'Sample pulses (demo)']::text[], true, 3400000, proj.financial_year_of(v_today - 365), 'demo', 'demo:743:inst:fpo:01:details'
   where not exists (select 1 from inst.fpo_details x where x.id = 'ce6fd4b2-e7b1-2e95-84b2-f7496ccac42f'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'fea16822-4265-bb1f-50b2-bc6a24e3f1a4'::uuid, v_d, 'fpg', v_v[2], null, 'Demo FPG 01 (sample)', 'డెమో రైతు ఉత్పత్తిదారుల బృందం 01 (నమూనా)', (v_today - 1110), 'active', 'demo', 'demo:743:inst:fpg:01'
   where not exists (select 1 from inst.institutions x where x.id = 'fea16822-4265-bb1f-50b2-bc6a24e3f1a4'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'a5ad8509-dc18-35d4-5790-2a5ac250818f'::uuid, v_d, 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid, 'fea16822-4265-bb1f-50b2-bc6a24e3f1a4'::uuid, 'member_of', (v_today - 1010), 'Sample data for demonstration', 'demo', 'demo:743:inst:fpg:01:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'a5ad8509-dc18-35d4-5790-2a5ac250818f'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select 'ef9a0274-180b-162e-cea8-75a5e5fb0f7e'::uuid, v_d, 'fpg', v_v[3], null, 'Demo FPG 02 (sample)', 'డెమో రైతు ఉత్పత్తిదారుల బృందం 02 (నమూనా)', (v_today - 1020), 'active', 'demo', 'demo:743:inst:fpg:02'
   where not exists (select 1 from inst.institutions x where x.id = 'ef9a0274-180b-162e-cea8-75a5e5fb0f7e'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select '57729788-17df-0aa8-d649-38385f55c8cc'::uuid, v_d, 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid, 'ef9a0274-180b-162e-cea8-75a5e5fb0f7e'::uuid, 'member_of', (v_today - 920), 'Sample data for demonstration', 'demo', 'demo:743:inst:fpg:02:link'
   where not exists (select 1 from inst.institution_links x where x.id = '57729788-17df-0aa8-d649-38385f55c8cc'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '63facfdc-3548-3f50-e79a-ec642a3a599f'::uuid, v_d, 'fpo', v_m[2], 'DEMO-743-FPO-02', 'Demo FPO 02 — sample', 'డెమో రైతు ఉత్పత్తిదారుల సంస్థ 02 (నమూనా)', (v_today - 1400), 'active', 'demo', 'demo:743:inst:fpo:02'
   where not exists (select 1 from inst.institutions x where x.id = '63facfdc-3548-3f50-e79a-ec642a3a599f'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'd1280c7f-0e34-8b23-0988-596137528345'::uuid, v_d, '1bc6cf76-a2c2-c066-566c-271540b98614'::uuid, '63facfdc-3548-3f50-e79a-ec642a3a599f'::uuid, 'promoted_by', (v_today - 1300), 'Sample data for demonstration', 'demo', 'demo:743:inst:fpo:02:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'd1280c7f-0e34-8b23-0988-596137528345'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select '80503333-4318-4f00-ff05-93ea9c8ccf80'::uuid, v_d, '63facfdc-3548-3f50-e79a-ec642a3a599f'::uuid, 'companies_act_pc', 'Sample registering authority (demo)', 'DEMO-REG-743-FPO-02', (v_today - 1250), 'compliant', 'Sample data for demonstration', 'demo', 'demo:743:inst:fpo:02:reg:company'
   where not exists (select 1 from inst.registrations x where x.id = '80503333-4318-4f00-ff05-93ea9c8ccf80'::uuid);
  insert into inst.registrations (id, district_id, institution_id, registration_type, authority, number, registered_on, compliance_status, note, source_system, source_record_id)
  select 'f43d4e36-8ea5-d9e1-75c0-a0e9bff28d7e'::uuid, v_d, '63facfdc-3548-3f50-e79a-ec642a3a599f'::uuid, 'gst', 'Sample tax authority (demo)', 'DEMO-GST-743-FPO-02', (v_today - 1100), 'due', 'Sample data for demonstration', 'demo', 'demo:743:inst:fpo:02:reg:gst'
   where not exists (select 1 from inst.registrations x where x.id = 'f43d4e36-8ea5-d9e1-75c0-a0e9bff28d7e'::uuid);
  insert into inst.fpo_details (id, district_id, institution_id, legal_form, shareholders_count, women_shareholders_count, shareholders_as_of, share_capital_inr, commodities, ceo_in_place, turnover_inr, turnover_fy, source_system, source_record_id)
  select '0829e38d-d454-376d-29be-56331062247c'::uuid, v_d, '63facfdc-3548-3f50-e79a-ec642a3a599f'::uuid, 'producer_company', 889, 837, (v_today - 30), 889000, array['Sample turmeric (demo)', 'Sample vegetables (demo)']::text[], false, 4600000, proj.financial_year_of(v_today - 365), 'demo', 'demo:743:inst:fpo:02:details'
   where not exists (select 1 from inst.fpo_details x where x.id = '0829e38d-d454-376d-29be-56331062247c'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '3d23708e-fafa-d972-0231-fb07fc6e3888'::uuid, v_d, 'fpg', v_v[8], null, 'Demo FPG 03 (sample)', 'డెమో రైతు ఉత్పత్తిదారుల బృందం 03 (నమూనా)', (v_today - 1110), 'active', 'demo', 'demo:743:inst:fpg:03'
   where not exists (select 1 from inst.institutions x where x.id = '3d23708e-fafa-d972-0231-fb07fc6e3888'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'dc81cf1b-43bb-f045-9ff0-bb57758131f8'::uuid, v_d, '63facfdc-3548-3f50-e79a-ec642a3a599f'::uuid, '3d23708e-fafa-d972-0231-fb07fc6e3888'::uuid, 'member_of', (v_today - 1010), 'Sample data for demonstration', 'demo', 'demo:743:inst:fpg:03:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'dc81cf1b-43bb-f045-9ff0-bb57758131f8'::uuid);
  insert into inst.institutions (id, district_id, type_code, geo_unit_id, official_code, name_en, name_te, formed_on, status, source_system, source_record_id)
  select '92c50308-e62e-9c85-42c9-7e593e553d35'::uuid, v_d, 'fpg', v_v[9], null, 'Demo FPG 04 (sample)', 'డెమో రైతు ఉత్పత్తిదారుల బృందం 04 (నమూనా)', (v_today - 1020), 'active', 'demo', 'demo:743:inst:fpg:04'
   where not exists (select 1 from inst.institutions x where x.id = '92c50308-e62e-9c85-42c9-7e593e553d35'::uuid);
  insert into inst.institution_links (id, district_id, parent_id, child_id, link_kind, valid_from, note, source_system, source_record_id)
  select 'd9f36980-674a-c823-8bbc-3623fa733295'::uuid, v_d, '63facfdc-3548-3f50-e79a-ec642a3a599f'::uuid, '92c50308-e62e-9c85-42c9-7e593e553d35'::uuid, 'member_of', (v_today - 920), 'Sample data for demonstration', 'demo', 'demo:743:inst:fpg:04:link'
   where not exists (select 1 from inst.institution_links x where x.id = 'd9f36980-674a-c823-8bbc-3623fa733295'::uuid);

  -- Verify a share of the records (no data change in the same step, as the trust guard requires).
  update inst.registrations set trust_level = 'verified' where institution_id in ('90424cc5-2e3b-d6e1-dbdd-4fdf2b445be7'::uuid, '736360a5-0e36-fc4a-5e52-08820ecb245e'::uuid, '1bc6cf76-a2c2-c066-566c-271540b98614'::uuid, 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid, '2b690bd8-fea3-2319-a6f7-ed003eba211e'::uuid, '53e1270c-888b-c5f6-f0bb-c3c16e1a2123'::uuid, 'b23a28dd-c976-7f9b-9953-1c43556522d1'::uuid, '7b916c23-b4e9-e14c-bb73-f7214957d74d'::uuid, 'ba8fc099-f198-87d2-594b-c3828fb305a4'::uuid, '81afddde-2002-e098-93cc-d0f804bf225a'::uuid, 'd530e111-944f-7975-de91-3fb1ea432a5c'::uuid, '711c49e6-18e9-a2d7-ab69-0ba487c3626d'::uuid, 'abb38c9c-c988-f652-3e10-f19144365f9d'::uuid, '30f8c7b5-a805-b72f-ace1-e9f6ba30e0a0'::uuid, '7e7b5119-856a-773a-2f77-d12197ffd25b'::uuid, 'c840e56c-88d9-0082-2fad-289cf4600cc4'::uuid, 'b397866a-9554-c122-f196-e47790fb551c'::uuid, '60f20bbb-9953-4fb6-565c-ae31231e2f6d'::uuid, '4cf6b26a-322a-e5e7-72ea-38011b431a9f'::uuid, 'be2ce42b-7730-253d-18d4-f64b64bdf4f8'::uuid, 'aaa3bce4-5dfe-758b-7f96-b48e8dd2f12b'::uuid, '6618cdab-d78a-f899-bf8e-c91c88a239c9'::uuid, '540bfad0-54dc-ae61-b3fc-8857e26ab1a5'::uuid, '89a2cef6-d204-97b2-bded-f9766788d406'::uuid, 'a6513130-a98e-d5ba-777f-a7ee21a0cabd'::uuid, '12b01097-7783-0a7f-b81f-0ee4571fd8c7'::uuid) and source_system = 'demo' and trust_level = 'reported';
  update inst.shg_details set trust_level = 'verified' where institution_id in ('90424cc5-2e3b-d6e1-dbdd-4fdf2b445be7'::uuid, '736360a5-0e36-fc4a-5e52-08820ecb245e'::uuid, '1bc6cf76-a2c2-c066-566c-271540b98614'::uuid, 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid, '2b690bd8-fea3-2319-a6f7-ed003eba211e'::uuid, '53e1270c-888b-c5f6-f0bb-c3c16e1a2123'::uuid, 'b23a28dd-c976-7f9b-9953-1c43556522d1'::uuid, '7b916c23-b4e9-e14c-bb73-f7214957d74d'::uuid, 'ba8fc099-f198-87d2-594b-c3828fb305a4'::uuid, '81afddde-2002-e098-93cc-d0f804bf225a'::uuid, 'd530e111-944f-7975-de91-3fb1ea432a5c'::uuid, '711c49e6-18e9-a2d7-ab69-0ba487c3626d'::uuid, 'abb38c9c-c988-f652-3e10-f19144365f9d'::uuid, '30f8c7b5-a805-b72f-ace1-e9f6ba30e0a0'::uuid, '7e7b5119-856a-773a-2f77-d12197ffd25b'::uuid, 'c840e56c-88d9-0082-2fad-289cf4600cc4'::uuid, 'b397866a-9554-c122-f196-e47790fb551c'::uuid, '60f20bbb-9953-4fb6-565c-ae31231e2f6d'::uuid, '4cf6b26a-322a-e5e7-72ea-38011b431a9f'::uuid, 'be2ce42b-7730-253d-18d4-f64b64bdf4f8'::uuid, 'aaa3bce4-5dfe-758b-7f96-b48e8dd2f12b'::uuid, '6618cdab-d78a-f899-bf8e-c91c88a239c9'::uuid, '540bfad0-54dc-ae61-b3fc-8857e26ab1a5'::uuid, '89a2cef6-d204-97b2-bded-f9766788d406'::uuid, 'a6513130-a98e-d5ba-777f-a7ee21a0cabd'::uuid, '12b01097-7783-0a7f-b81f-0ee4571fd8c7'::uuid) and source_system = 'demo' and trust_level = 'reported';
  update inst.fpo_details set trust_level = 'verified' where institution_id in ('90424cc5-2e3b-d6e1-dbdd-4fdf2b445be7'::uuid, '736360a5-0e36-fc4a-5e52-08820ecb245e'::uuid, '1bc6cf76-a2c2-c066-566c-271540b98614'::uuid, 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid, '2b690bd8-fea3-2319-a6f7-ed003eba211e'::uuid, '53e1270c-888b-c5f6-f0bb-c3c16e1a2123'::uuid, 'b23a28dd-c976-7f9b-9953-1c43556522d1'::uuid, '7b916c23-b4e9-e14c-bb73-f7214957d74d'::uuid, 'ba8fc099-f198-87d2-594b-c3828fb305a4'::uuid, '81afddde-2002-e098-93cc-d0f804bf225a'::uuid, 'd530e111-944f-7975-de91-3fb1ea432a5c'::uuid, '711c49e6-18e9-a2d7-ab69-0ba487c3626d'::uuid, 'abb38c9c-c988-f652-3e10-f19144365f9d'::uuid, '30f8c7b5-a805-b72f-ace1-e9f6ba30e0a0'::uuid, '7e7b5119-856a-773a-2f77-d12197ffd25b'::uuid, 'c840e56c-88d9-0082-2fad-289cf4600cc4'::uuid, 'b397866a-9554-c122-f196-e47790fb551c'::uuid, '60f20bbb-9953-4fb6-565c-ae31231e2f6d'::uuid, '4cf6b26a-322a-e5e7-72ea-38011b431a9f'::uuid, 'be2ce42b-7730-253d-18d4-f64b64bdf4f8'::uuid, 'aaa3bce4-5dfe-758b-7f96-b48e8dd2f12b'::uuid, '6618cdab-d78a-f899-bf8e-c91c88a239c9'::uuid, '540bfad0-54dc-ae61-b3fc-8857e26ab1a5'::uuid, '89a2cef6-d204-97b2-bded-f9766788d406'::uuid, 'a6513130-a98e-d5ba-777f-a7ee21a0cabd'::uuid, '12b01097-7783-0a7f-b81f-0ee4571fd8c7'::uuid) and source_system = 'demo' and trust_level = 'reported';
  update inst.institutions set trust_level = 'verified' where id in ('90424cc5-2e3b-d6e1-dbdd-4fdf2b445be7'::uuid, '736360a5-0e36-fc4a-5e52-08820ecb245e'::uuid, '1bc6cf76-a2c2-c066-566c-271540b98614'::uuid, 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid, '2b690bd8-fea3-2319-a6f7-ed003eba211e'::uuid, '53e1270c-888b-c5f6-f0bb-c3c16e1a2123'::uuid, 'b23a28dd-c976-7f9b-9953-1c43556522d1'::uuid, '7b916c23-b4e9-e14c-bb73-f7214957d74d'::uuid, 'ba8fc099-f198-87d2-594b-c3828fb305a4'::uuid, '81afddde-2002-e098-93cc-d0f804bf225a'::uuid, 'd530e111-944f-7975-de91-3fb1ea432a5c'::uuid, '711c49e6-18e9-a2d7-ab69-0ba487c3626d'::uuid, 'abb38c9c-c988-f652-3e10-f19144365f9d'::uuid, '30f8c7b5-a805-b72f-ace1-e9f6ba30e0a0'::uuid, '7e7b5119-856a-773a-2f77-d12197ffd25b'::uuid, 'c840e56c-88d9-0082-2fad-289cf4600cc4'::uuid, 'b397866a-9554-c122-f196-e47790fb551c'::uuid, '60f20bbb-9953-4fb6-565c-ae31231e2f6d'::uuid, '4cf6b26a-322a-e5e7-72ea-38011b431a9f'::uuid, 'be2ce42b-7730-253d-18d4-f64b64bdf4f8'::uuid, 'aaa3bce4-5dfe-758b-7f96-b48e8dd2f12b'::uuid, '6618cdab-d78a-f899-bf8e-c91c88a239c9'::uuid, '540bfad0-54dc-ae61-b3fc-8857e26ab1a5'::uuid, '89a2cef6-d204-97b2-bded-f9766788d406'::uuid, 'a6513130-a98e-d5ba-777f-a7ee21a0cabd'::uuid, '12b01097-7783-0a7f-b81f-0ee4571fd8c7'::uuid) and source_system = 'demo' and trust_level = 'reported';

  -- Custom Hiring Centres: equipment, rate cards, a month of hire log entries (hirer "Sample hirer" or blank), maintenance.
  insert into chc.centres (id, district_id, geo_unit_id, name_en, name_te, managed_by_kind, managed_by_institution_id, opened_on, committee_formed_on, committee_size, committee_note, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, v_d, v_m[1], 'Demo Custom Hiring Centre 01 (sample)', 'డెమో కస్టమ్ హైరింగ్ సెంటర్ 01 (నమూనా)', 'fpo', 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid, (v_today - 720), (v_today - 750), 7, 'Sample data for demonstration (counts only)', 'operational', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:01'
   where not exists (select 1 from chc.centres x where x.id = 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select '2cdfbbf7-d5a6-0d0b-1ab9-d54e36d4f46e'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, v_d, 'tractor', 'Demo tractor 01 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', 'DEMO-01', 330000, (v_today - 710), 'good', true, null, null, 'verified', now(), 'demo', 'demo:743:chc:01:eq:01'
   where not exists (select 1 from chc.equipment x where x.id = '2cdfbbf7-d5a6-0d0b-1ab9-d54e36d4f46e'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '801053de-de47-3b9e-5a4f-32e3f79a8701'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, v_d, 'tractor', 'hour', 800, 1000, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:01:rate:tractor'
   where not exists (select 1 from chc.rate_cards x where x.id = '801053de-de47-3b9e-5a4f-32e3f79a8701'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select '5b52addb-d002-c8fc-76e6-617adc935ae5'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, v_d, 'rotavator', 'Demo rotavator 02 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 550000, (v_today - 710), 'new', true, null, null, 'verified', now(), 'demo', 'demo:743:chc:01:eq:02'
   where not exists (select 1 from chc.equipment x where x.id = '5b52addb-d002-c8fc-76e6-617adc935ae5'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '981d58f4-8687-aaad-aa94-99956affe667'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, v_d, 'rotavator', 'acre', 1100, 1400, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:01:rate:rotavator'
   where not exists (select 1 from chc.rate_cards x where x.id = '981d58f4-8687-aaad-aa94-99956affe667'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select 'a0d22f85-2442-f8a3-0ed0-c3b2cb153384'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, v_d, 'power_tiller', 'Demo power tiller 03 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 220000, (v_today - 710), 'good', true, null, null, 'verified', now(), 'demo', 'demo:743:chc:01:eq:03'
   where not exists (select 1 from chc.equipment x where x.id = 'a0d22f85-2442-f8a3-0ed0-c3b2cb153384'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select 'd7839b5e-60a4-1604-c750-0c151108cc39'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, v_d, 'power_tiller', 'hour', 450, 600, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:01:rate:power_tiller'
   where not exists (select 1 from chc.rate_cards x where x.id = 'd7839b5e-60a4-1604-c750-0c151108cc39'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select 'a62c7c72-d0e7-6850-8252-6471ae532f70'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, v_d, 'sprayer', 'Demo sprayer 04 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 580000, (v_today - 710), 'new', true, null, null, 'verified', now(), 'demo', 'demo:743:chc:01:eq:04'
   where not exists (select 1 from chc.equipment x where x.id = 'a62c7c72-d0e7-6850-8252-6471ae532f70'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '812c400c-c912-da8c-be7b-7083ccd58725'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, v_d, 'sprayer', 'day', 250, 350, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:01:rate:sprayer'
   where not exists (select 1 from chc.rate_cards x where x.id = '812c400c-c912-da8c-be7b-7083ccd58725'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select 'bb55542e-cbb3-701d-f4e0-7f682804bb69'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, v_d, 'thresher', 'Demo thresher 05 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 310000, (v_today - 710), 'poor', false, 'repair_pending', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:01:eq:05'
   where not exists (select 1 from chc.equipment x where x.id = 'bb55542e-cbb3-701d-f4e0-7f682804bb69'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select 'f3b6eee2-3037-9e6a-c00d-7a5f950cf170'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, v_d, 'thresher', 'hour', 650, 800, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:01:rate:thresher'
   where not exists (select 1 from chc.rate_cards x where x.id = 'f3b6eee2-3037-9e6a-c00d-7a5f950cf170'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'c400927c-520d-f7f4-2e67-be5c440c8881'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, '2cdfbbf7-d5a6-0d0b-1ab9-d54e36d4f46e'::uuid, v_d, (v_today - 1), 7, 'hour', 800, 5600, 5600, null, v_v[2], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:01:hire:01'
   where not exists (select 1 from chc.bookings x where x.id = 'c400927c-520d-f7f4-2e67-be5c440c8881'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '2a8a21a6-0088-2de0-f4c5-b543e9716342'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, '5b52addb-d002-c8fc-76e6-617adc935ae5'::uuid, v_d, (v_today - 3), 3, 'acre', 1100, 3300, 3300, 'Sample hirer', v_v[3], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:01:hire:02'
   where not exists (select 1 from chc.bookings x where x.id = '2a8a21a6-0088-2de0-f4c5-b543e9716342'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '8d1414f6-bc91-22ed-136e-069c15368a20'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, 'a0d22f85-2442-f8a3-0ed0-c3b2cb153384'::uuid, v_d, (v_today - 5), 6, 'hour', 450, 2700, 2700, null, v_v[4], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:01:hire:03'
   where not exists (select 1 from chc.bookings x where x.id = '8d1414f6-bc91-22ed-136e-069c15368a20'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'e37780ae-633f-52a3-d018-001b4d283225'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, 'a62c7c72-d0e7-6850-8252-6471ae532f70'::uuid, v_d, (v_today - 7), 3, 'day', 250, 750, 375, 'Sample hirer', v_v[5], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:01:hire:04'
   where not exists (select 1 from chc.bookings x where x.id = 'e37780ae-633f-52a3-d018-001b4d283225'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '00517ab7-d305-99ba-097b-a87be73357cb'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, '2cdfbbf7-d5a6-0d0b-1ab9-d54e36d4f46e'::uuid, v_d, (v_today - 9), 2, 'hour', 800, 1600, 1600, null, v_v[6], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:01:hire:05'
   where not exists (select 1 from chc.bookings x where x.id = '00517ab7-d305-99ba-097b-a87be73357cb'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'aa8613f1-131e-71ea-213f-8d00d84b0528'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, '5b52addb-d002-c8fc-76e6-617adc935ae5'::uuid, v_d, (v_today - 11), 7, 'acre', 1100, 7700, 7700, 'Sample hirer', v_v[1], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:01:hire:06'
   where not exists (select 1 from chc.bookings x where x.id = 'aa8613f1-131e-71ea-213f-8d00d84b0528'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '68e766c2-6102-01be-0e93-8fdbda1865a7'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, 'a0d22f85-2442-f8a3-0ed0-c3b2cb153384'::uuid, v_d, (v_today - 13), 8, 'hour', 450, 3600, 3600, null, v_v[2], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:01:hire:07'
   where not exists (select 1 from chc.bookings x where x.id = '68e766c2-6102-01be-0e93-8fdbda1865a7'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '5972a6a9-606a-9e03-e746-5f8c16ea9d38'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, 'a62c7c72-d0e7-6850-8252-6471ae532f70'::uuid, v_d, (v_today - 15), 8, 'day', 250, 2000, 1000, 'Sample hirer', v_v[3], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:01:hire:08'
   where not exists (select 1 from chc.bookings x where x.id = '5972a6a9-606a-9e03-e746-5f8c16ea9d38'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '5058caa5-08ca-c0d3-aa7d-baeafa4b8eef'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, '2cdfbbf7-d5a6-0d0b-1ab9-d54e36d4f46e'::uuid, v_d, (v_today - 17), 6, 'hour', 800, 0, 0, null, v_v[4], 'cancelled', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:01:hire:09'
   where not exists (select 1 from chc.bookings x where x.id = '5058caa5-08ca-c0d3-aa7d-baeafa4b8eef'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'aab1f916-0c13-9633-cd72-9931c6149ab8'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, '5b52addb-d002-c8fc-76e6-617adc935ae5'::uuid, v_d, (v_today - 19), 7, 'acre', 1100, 7700, 7700, 'Sample hirer', v_v[5], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:01:hire:10'
   where not exists (select 1 from chc.bookings x where x.id = 'aab1f916-0c13-9633-cd72-9931c6149ab8'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '947c5fcd-8b11-50af-e587-cff05273c4ec'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, 'a0d22f85-2442-f8a3-0ed0-c3b2cb153384'::uuid, v_d, (v_today - 21), 4, 'hour', 450, 1800, 1800, null, v_v[6], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:01:hire:11'
   where not exists (select 1 from chc.bookings x where x.id = '947c5fcd-8b11-50af-e587-cff05273c4ec'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'f6777151-db8b-819e-233b-645cf425f210'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, 'a62c7c72-d0e7-6850-8252-6471ae532f70'::uuid, v_d, (v_today - 23), 1, 'day', 250, 250, 125, 'Sample hirer', v_v[1], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:01:hire:12'
   where not exists (select 1 from chc.bookings x where x.id = 'f6777151-db8b-819e-233b-645cf425f210'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '0f70441d-3703-1651-fc9f-c06b014f5d6f'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, '2cdfbbf7-d5a6-0d0b-1ab9-d54e36d4f46e'::uuid, v_d, (v_today - 25), 6, 'hour', 800, 4800, 4800, null, v_v[2], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:01:hire:13'
   where not exists (select 1 from chc.bookings x where x.id = '0f70441d-3703-1651-fc9f-c06b014f5d6f'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '38ed77f6-66df-fe90-fff3-f4e78e7f4d08'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, '5b52addb-d002-c8fc-76e6-617adc935ae5'::uuid, v_d, (v_today - 27), 2, 'acre', 1100, 2200, 2200, 'Sample hirer', v_v[3], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:01:hire:14'
   where not exists (select 1 from chc.bookings x where x.id = '38ed77f6-66df-fe90-fff3-f4e78e7f4d08'::uuid);
  insert into chc.maintenance (id, centre_id, equipment_id, district_id, kind, started_on, completed_on, downtime_days, cost, description, done_by, source_system, source_record_id)
  select '91167869-e469-f8ae-de2b-fc0cc2427899'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, '2cdfbbf7-d5a6-0d0b-1ab9-d54e36d4f46e'::uuid, v_d, 'service', (v_today - 45), (v_today - 44), 1, 3500, 'Routine service (sample). Sample data for demonstration', 'Sample workshop (demo)', 'demo', 'demo:743:chc:01:mnt:01'
   where not exists (select 1 from chc.maintenance x where x.id = '91167869-e469-f8ae-de2b-fc0cc2427899'::uuid);
  insert into chc.maintenance (id, centre_id, equipment_id, district_id, kind, started_on, completed_on, downtime_days, cost, description, done_by, source_system, source_record_id)
  select '0967370b-0b70-4a72-30e5-91981a7cd01f'::uuid, 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, 'bb55542e-cbb3-701d-f4e0-7f682804bb69'::uuid, v_d, 'repair', (v_today - 12), null, null, null, 'Repair awaited (sample). Sample data for demonstration', 'Sample workshop (demo)', 'demo', 'demo:743:chc:01:mnt:02'
   where not exists (select 1 from chc.maintenance x where x.id = '0967370b-0b70-4a72-30e5-91981a7cd01f'::uuid);
  insert into chc.centres (id, district_id, geo_unit_id, name_en, name_te, managed_by_kind, managed_by_institution_id, opened_on, committee_formed_on, committee_size, committee_note, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, v_d, v_m[3], 'Demo Custom Hiring Centre 02 (sample)', 'డెమో కస్టమ్ హైరింగ్ సెంటర్ 02 (నమూనా)', 'vo', '7b916c23-b4e9-e14c-bb73-f7214957d74d'::uuid, (v_today - 410), (v_today - 440), 7, 'Sample data for demonstration (counts only)', 'operational', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:02'
   where not exists (select 1 from chc.centres x where x.id = '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select 'a19ba9d2-a816-b950-d412-1c332013156a'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, v_d, 'tractor', 'Demo tractor 01 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', 'DEMO-02', 400000, (v_today - 400), 'good', true, null, null, 'verified', now(), 'demo', 'demo:743:chc:02:eq:01'
   where not exists (select 1 from chc.equipment x where x.id = 'a19ba9d2-a816-b950-d412-1c332013156a'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '33161916-1e74-589d-c2ba-9da00aa94523'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, v_d, 'tractor', 'hour', 800, 1000, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:02:rate:tractor'
   where not exists (select 1 from chc.rate_cards x where x.id = '33161916-1e74-589d-c2ba-9da00aa94523'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select 'fcad4165-ec1e-6f80-4825-f418499eea2f'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, v_d, 'cultivator', 'Demo cultivator 02 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 150000, (v_today - 400), 'new', true, null, null, 'verified', now(), 'demo', 'demo:743:chc:02:eq:02'
   where not exists (select 1 from chc.equipment x where x.id = 'fcad4165-ec1e-6f80-4825-f418499eea2f'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select 'a5238a63-71cc-0786-396e-ac96c62760ac'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, v_d, 'cultivator', 'acre', 700, 900, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:02:rate:cultivator'
   where not exists (select 1 from chc.rate_cards x where x.id = 'a5238a63-71cc-0786-396e-ac96c62760ac'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select 'f2a542c4-3347-b4c5-d603-552316235b90'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, v_d, 'seed_drill', 'Demo seed drill 03 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 430000, (v_today - 400), 'poor', false, 'no_driver', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:02:eq:03'
   where not exists (select 1 from chc.equipment x where x.id = 'f2a542c4-3347-b4c5-d603-552316235b90'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '361d39e9-e0bf-fe24-a0f5-79310020865e'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, v_d, 'seed_drill', 'acre', 600, 750, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:02:rate:seed_drill'
   where not exists (select 1 from chc.rate_cards x where x.id = '361d39e9-e0bf-fe24-a0f5-79310020865e'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select '3e9e845f-f19c-7b1e-70c2-2ac4c5132dd1'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, v_d, 'sprayer', 'Demo sprayer 04 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 550000, (v_today - 400), 'new', true, null, null, 'verified', now(), 'demo', 'demo:743:chc:02:eq:04'
   where not exists (select 1 from chc.equipment x where x.id = '3e9e845f-f19c-7b1e-70c2-2ac4c5132dd1'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '820b3f25-5a4a-de87-db69-3873707f1fe7'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, v_d, 'sprayer', 'day', 250, 350, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:02:rate:sprayer'
   where not exists (select 1 from chc.rate_cards x where x.id = '820b3f25-5a4a-de87-db69-3873707f1fe7'::uuid);
  insert into chc.equipment (id, centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note, trust_level, verified_at, source_system, source_record_id)
  select '4b7de9da-9f50-a471-a3c8-d37fbe72d308'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, v_d, 'trailer', 'Demo trailer 05 (sample)', 'Sample make (demo)', 'Sample model (demo)', 'Sample data for demonstration', null, 80000, (v_today - 400), 'good', true, null, null, 'verified', now(), 'demo', 'demo:743:chc:02:eq:05'
   where not exists (select 1 from chc.equipment x where x.id = '4b7de9da-9f50-a471-a3c8-d37fbe72d308'::uuid);
  insert into chc.rate_cards (id, centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from, approved_note, trust_level, verified_at, source_system, source_record_id)
  select '850ee2d2-7361-c94d-fba8-7d09549263f8'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, v_d, 'trailer', 'trip', 400, 500, (v_today - 365), 'Sample committee rate (demo)', 'verified', now(), 'demo', 'demo:743:chc:02:rate:trailer'
   where not exists (select 1 from chc.rate_cards x where x.id = '850ee2d2-7361-c94d-fba8-7d09549263f8'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'd3dab6c6-0a70-7f56-952a-bbf996dd9486'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, 'a19ba9d2-a816-b950-d412-1c332013156a'::uuid, v_d, (v_today - 1), 7, 'hour', 800, 5600, 5600, null, v_v[14], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:02:hire:01'
   where not exists (select 1 from chc.bookings x where x.id = 'd3dab6c6-0a70-7f56-952a-bbf996dd9486'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'f45c1ecc-43c9-1042-659f-8ed90fe972de'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, 'fcad4165-ec1e-6f80-4825-f418499eea2f'::uuid, v_d, (v_today - 3), 8, 'acre', 700, 5600, 5600, 'Sample hirer', v_v[15], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:02:hire:02'
   where not exists (select 1 from chc.bookings x where x.id = 'f45c1ecc-43c9-1042-659f-8ed90fe972de'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '27f7936c-5933-1030-949c-4363c2a1ee91'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, '3e9e845f-f19c-7b1e-70c2-2ac4c5132dd1'::uuid, v_d, (v_today - 5), 5, 'day', 250, 1250, 1250, null, v_v[16], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:02:hire:03'
   where not exists (select 1 from chc.bookings x where x.id = '27f7936c-5933-1030-949c-4363c2a1ee91'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '7ef2089b-429a-407a-7b04-441cb073b40b'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, '4b7de9da-9f50-a471-a3c8-d37fbe72d308'::uuid, v_d, (v_today - 7), 6, 'trip', 400, 2400, 1200, 'Sample hirer', v_v[17], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:02:hire:04'
   where not exists (select 1 from chc.bookings x where x.id = '7ef2089b-429a-407a-7b04-441cb073b40b'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'e23bf18f-fce1-5877-f0c7-c8803412dcec'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, 'a19ba9d2-a816-b950-d412-1c332013156a'::uuid, v_d, (v_today - 9), 2, 'hour', 800, 1600, 1600, null, v_v[18], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:02:hire:05'
   where not exists (select 1 from chc.bookings x where x.id = 'e23bf18f-fce1-5877-f0c7-c8803412dcec'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'e42a6d18-dfde-07e8-942e-23f96138a06e'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, 'fcad4165-ec1e-6f80-4825-f418499eea2f'::uuid, v_d, (v_today - 11), 6, 'acre', 700, 4200, 4200, 'Sample hirer', v_v[13], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:02:hire:06'
   where not exists (select 1 from chc.bookings x where x.id = 'e42a6d18-dfde-07e8-942e-23f96138a06e'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '2f465fde-f5ad-db25-0b69-9041032b6b93'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, '3e9e845f-f19c-7b1e-70c2-2ac4c5132dd1'::uuid, v_d, (v_today - 13), 8, 'day', 250, 2000, 2000, null, v_v[14], 'completed', 'Sample data for demonstration', 'reported', null, 'demo', 'demo:743:chc:02:hire:07'
   where not exists (select 1 from chc.bookings x where x.id = '2f465fde-f5ad-db25-0b69-9041032b6b93'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'fa1da02e-e380-4629-5703-ee0b2e6328c5'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, '4b7de9da-9f50-a471-a3c8-d37fbe72d308'::uuid, v_d, (v_today - 15), 8, 'trip', 400, 3200, 1600, 'Sample hirer', v_v[15], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:02:hire:08'
   where not exists (select 1 from chc.bookings x where x.id = 'fa1da02e-e380-4629-5703-ee0b2e6328c5'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '8c6eee98-802e-b709-dc75-5a2016b1b63b'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, 'a19ba9d2-a816-b950-d412-1c332013156a'::uuid, v_d, (v_today - 17), 8, 'hour', 800, 0, 0, null, v_v[16], 'cancelled', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:02:hire:09'
   where not exists (select 1 from chc.bookings x where x.id = '8c6eee98-802e-b709-dc75-5a2016b1b63b'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '31d43794-113c-b37c-790c-f3b98141ae70'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, 'fcad4165-ec1e-6f80-4825-f418499eea2f'::uuid, v_d, (v_today - 19), 7, 'acre', 700, 4900, 4900, 'Sample hirer', v_v[17], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:02:hire:10'
   where not exists (select 1 from chc.bookings x where x.id = '31d43794-113c-b37c-790c-f3b98141ae70'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '7c049ca0-df58-60c8-d10b-afb94e2940ee'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, '3e9e845f-f19c-7b1e-70c2-2ac4c5132dd1'::uuid, v_d, (v_today - 21), 6, 'day', 250, 1500, 1500, null, v_v[18], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:02:hire:11'
   where not exists (select 1 from chc.bookings x where x.id = '7c049ca0-df58-60c8-d10b-afb94e2940ee'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'a8ae54b3-4e5c-b2ba-8a47-b695c18bcdd5'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, '4b7de9da-9f50-a471-a3c8-d37fbe72d308'::uuid, v_d, (v_today - 23), 2, 'trip', 400, 800, 400, 'Sample hirer', v_v[13], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:02:hire:12'
   where not exists (select 1 from chc.bookings x where x.id = 'a8ae54b3-4e5c-b2ba-8a47-b695c18bcdd5'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select '38b91fa4-0ab0-074f-085e-464e9105609f'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, 'a19ba9d2-a816-b950-d412-1c332013156a'::uuid, v_d, (v_today - 25), 7, 'hour', 800, 5600, 5600, null, v_v[14], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:02:hire:13'
   where not exists (select 1 from chc.bookings x where x.id = '38b91fa4-0ab0-074f-085e-464e9105609f'::uuid);
  insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges, amount_received, requester_name, requester_village_id, status, notes, trust_level, verified_at, source_system, source_record_id)
  select 'ff46269b-e106-6382-18fc-8ab588e01f5c'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, 'fcad4165-ec1e-6f80-4825-f418499eea2f'::uuid, v_d, (v_today - 27), 3, 'acre', 700, 2100, 2100, 'Sample hirer', v_v[15], 'completed', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:chc:02:hire:14'
   where not exists (select 1 from chc.bookings x where x.id = 'ff46269b-e106-6382-18fc-8ab588e01f5c'::uuid);
  insert into chc.maintenance (id, centre_id, equipment_id, district_id, kind, started_on, completed_on, downtime_days, cost, description, done_by, source_system, source_record_id)
  select '520fc9dd-1772-8f2c-198f-f565b945023b'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, 'a19ba9d2-a816-b950-d412-1c332013156a'::uuid, v_d, 'service', (v_today - 45), (v_today - 44), 1, 3500, 'Routine service (sample). Sample data for demonstration', 'Sample workshop (demo)', 'demo', 'demo:743:chc:02:mnt:01'
   where not exists (select 1 from chc.maintenance x where x.id = '520fc9dd-1772-8f2c-198f-f565b945023b'::uuid);
  insert into chc.maintenance (id, centre_id, equipment_id, district_id, kind, started_on, completed_on, downtime_days, cost, description, done_by, source_system, source_record_id)
  select '0aae3c5a-8276-8fc3-2567-76756cc41b6c'::uuid, '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, 'f2a542c4-3347-b4c5-d603-552316235b90'::uuid, v_d, 'repair', (v_today - 12), null, null, null, 'Repair awaited (sample). Sample data for demonstration', 'Sample workshop (demo)', 'demo', 'demo:743:chc:02:mnt:02'
   where not exists (select 1 from chc.maintenance x where x.id = '0aae3c5a-8276-8fc3-2567-76756cc41b6c'::uuid);

  -- Integrated Farming Clusters: areas, the plan of the current quarter, achievements, an LSC with services (linked to demo FPOs).
  insert into ifc.clusters (id, district_id, geo_unit_id, cluster_code, name_en, name_te, phase, linked_fpo_institution_id, target_households, covered_households, covered_as_of, covered_source, notes, trust_level, verified_at, source_system, source_record_id)
  select 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, v_m[1], 'DEMO-743-IFC-01', 'Demo Integrated Farming Cluster 01 (sample)', 'డెమో సమీకృత వ్యవసాయ క్లస్టర్ 01 (నమూనా)', 'I', '63facfdc-3548-3f50-e79a-ec642a3a599f'::uuid, 600, 410, (v_today - 10), 'Sample data for demonstration', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:ifc:01'
   where not exists (select 1 from ifc.clusters x where x.id = 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid);
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select '498d830b-4071-80f5-9310-e1b9ee72e7fe'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, v_m[2], 'demo', 'demo:743:ifc:01:area:01'
   where not exists (select 1 from ifc.cluster_areas x where x.id = '498d830b-4071-80f5-9310-e1b9ee72e7fe'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid and y.area_unit_id = v_m[2] and y.deleted_at is null) and v_m[2] <> v_m[1];
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select '45488059-3955-cd5c-b8b2-7379b2e4ac4f'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, v_v[4], 'demo', 'demo:743:ifc:01:area:02'
   where not exists (select 1 from ifc.cluster_areas x where x.id = '45488059-3955-cd5c-b8b2-7379b2e4ac4f'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid and y.area_unit_id = v_v[4] and y.deleted_at is null) and v_v[4] <> v_m[1];
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select '65316793-bc1c-4a57-5f9b-4cf9154eada2'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, v_v[5], 'demo', 'demo:743:ifc:01:area:03'
   where not exists (select 1 from ifc.cluster_areas x where x.id = '65316793-bc1c-4a57-5f9b-4cf9154eada2'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid and y.area_unit_id = v_v[5] and y.deleted_at is null) and v_v[5] <> v_m[1];
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select 'dfba5ee3-7a9c-ca3c-ab04-0b29227c3013'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, v_v[6], 'demo', 'demo:743:ifc:01:area:04'
   where not exists (select 1 from ifc.cluster_areas x where x.id = 'dfba5ee3-7a9c-ca3c-ab04-0b29227c3013'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid and y.area_unit_id = v_v[6] and y.deleted_at is null) and v_v[6] <> v_m[1];
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'fb747968-9266-aa5f-c050-cdffca990f0f'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 40, 'households', 'verified', now(), 'demo', 'demo:743:ifc:01:plan:01:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'fb747968-9266-aa5f-c050-cdffca990f0f'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'f3a4a98b-399f-f0bc-bf2a-6ebe102a09b4'::uuid, 'fb747968-9266-aa5f-c050-cdffca990f0f'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 25, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:743:ifc:01:plan:01:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'f3a4a98b-399f-f0bc-bf2a-6ebe102a09b4'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '1ed9a8c8-d142-b3f3-195c-bb1fe5f6abc9'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 40, 'households', 'reported', null, 'demo', 'demo:743:ifc:01:plan:01:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = '1ed9a8c8-d142-b3f3-195c-bb1fe5f6abc9'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'c7a4d522-6bd6-e571-c764-57e2e8a11c9f'::uuid, '1ed9a8c8-d142-b3f3-195c-bb1fe5f6abc9'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 20, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:01:plan:01:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'c7a4d522-6bd6-e571-c764-57e2e8a11c9f'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'd747a46a-a146-9f25-e166-de46404b165b'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 40, 'households', 'reported', null, 'demo', 'demo:743:ifc:01:plan:01:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'd747a46a-a146-9f25-e166-de46404b165b'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'c05dada8-add8-f9a6-28b2-41a83431b421'::uuid, 'd747a46a-a146-9f25-e166-de46404b165b'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 20, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:01:plan:01:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'c05dada8-add8-f9a6-28b2-41a83431b421'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'a54a5b0f-96a5-54f1-9a39-a5602eeb9bf8'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 25, 'number', 'verified', now(), 'demo', 'demo:743:ifc:01:plan:02:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'a54a5b0f-96a5-54f1-9a39-a5602eeb9bf8'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '3b5b5264-3e3b-e2a2-1e35-95f8171f6724'::uuid, 'a54a5b0f-96a5-54f1-9a39-a5602eeb9bf8'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 21, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:743:ifc:01:plan:02:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '3b5b5264-3e3b-e2a2-1e35-95f8171f6724'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '0460e610-7baa-3cc5-6ad8-3999e34c5b63'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 25, 'number', 'reported', null, 'demo', 'demo:743:ifc:01:plan:02:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = '0460e610-7baa-3cc5-6ad8-3999e34c5b63'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'e20760e8-6426-7fbc-95c6-409383d9d92d'::uuid, '0460e610-7baa-3cc5-6ad8-3999e34c5b63'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 11, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:01:plan:02:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'e20760e8-6426-7fbc-95c6-409383d9d92d'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '4dfef311-f5f0-94af-bd69-c22bebd5a40a'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 25, 'number', 'reported', null, 'demo', 'demo:743:ifc:01:plan:02:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '4dfef311-f5f0-94af-bd69-c22bebd5a40a'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'ac3e56e7-4582-4e14-2028-7dcaa508e135'::uuid, '4dfef311-f5f0-94af-bd69-c22bebd5a40a'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 22, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:01:plan:02:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'ac3e56e7-4582-4e14-2028-7dcaa508e135'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'aac2c739-5cd6-9e76-6fbb-7b54818f5ab6'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 15, 'number', 'verified', now(), 'demo', 'demo:743:ifc:01:plan:03:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'aac2c739-5cd6-9e76-6fbb-7b54818f5ab6'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '7f3c1813-eb3b-03ce-ae3d-8897b3c5bc38'::uuid, 'aac2c739-5cd6-9e76-6fbb-7b54818f5ab6'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 8, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:743:ifc:01:plan:03:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '7f3c1813-eb3b-03ce-ae3d-8897b3c5bc38'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'e9602640-1af3-7526-b92e-f93b82aebcbc'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 15, 'number', 'reported', null, 'demo', 'demo:743:ifc:01:plan:03:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'e9602640-1af3-7526-b92e-f93b82aebcbc'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '96d30513-476b-7c68-aba2-47685fd5094b'::uuid, 'e9602640-1af3-7526-b92e-f93b82aebcbc'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 12, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:01:plan:03:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '96d30513-476b-7c68-aba2-47685fd5094b'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'f8b95e76-5c37-98db-4d4b-55012b994760'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 15, 'number', 'reported', null, 'demo', 'demo:743:ifc:01:plan:03:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'f8b95e76-5c37-98db-4d4b-55012b994760'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '47be1167-67c3-f740-2a69-198d6234fd33'::uuid, 'f8b95e76-5c37-98db-4d4b-55012b994760'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 14, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:01:plan:03:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '47be1167-67c3-f740-2a69-198d6234fd33'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '9d573fca-147e-e4b2-88e0-3a4e9fcfead4'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 8, 'tonnes', 'verified', now(), 'demo', 'demo:743:ifc:01:plan:04:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = '9d573fca-147e-e4b2-88e0-3a4e9fcfead4'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '39fec2df-c722-2087-fb82-016dfb662084'::uuid, '9d573fca-147e-e4b2-88e0-3a4e9fcfead4'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 5, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:743:ifc:01:plan:04:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '39fec2df-c722-2087-fb82-016dfb662084'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '6bca9407-6754-9ce2-455c-11d59923381b'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 8, 'tonnes', 'reported', null, 'demo', 'demo:743:ifc:01:plan:04:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = '6bca9407-6754-9ce2-455c-11d59923381b'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '01a53866-b9ab-49f5-aef7-ae35d0ba9523'::uuid, '6bca9407-6754-9ce2-455c-11d59923381b'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 7, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:01:plan:04:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '01a53866-b9ab-49f5-aef7-ae35d0ba9523'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '1a95f5a0-bce2-0c5c-e57f-a95e1d321ceb'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 8, 'tonnes', 'reported', null, 'demo', 'demo:743:ifc:01:plan:04:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '1a95f5a0-bce2-0c5c-e57f-a95e1d321ceb'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '29c9fb0d-b29b-28ef-89b3-a78705cd6752'::uuid, '1a95f5a0-bce2-0c5c-e57f-a95e1d321ceb'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 4, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:01:plan:04:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '29c9fb0d-b29b-28ef-89b3-a78705cd6752'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.lscs (id, cluster_id, district_id, name_en, name_te, status, services, location_unit_id, location_note, opened_on, source_system, source_record_id)
  select '356df33e-d1c1-57c2-d6e7-e8c344e893be'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'Demo Livelihood Service Centre 01 (sample)', 'డెమో జీవనోపాధి సేవా కేంద్రం 01 (నమూనా)', 'operational', array['inputs', 'advisory', 'chc_booking', 'market_linkage']::text[], v_v[4], 'Sample premises (demo)', (v_today - 200), 'demo', 'demo:743:ifc:01:lsc'
   where not exists (select 1 from ifc.lscs x where x.id = '356df33e-d1c1-57c2-d6e7-e8c344e893be'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '0c46be33-2fd2-782e-d18e-ec4615eaa665'::uuid, '356df33e-d1c1-57c2-d6e7-e8c344e893be'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'inputs', (v_today - 7), 36, 3000, 'Sample data for demonstration', 'demo', 'demo:743:ifc:01:lsc:svc:01'
   where not exists (select 1 from ifc.lsc_services x where x.id = '0c46be33-2fd2-782e-d18e-ec4615eaa665'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '8195b67c-6b33-dca3-399b-3298da115b3a'::uuid, '356df33e-d1c1-57c2-d6e7-e8c344e893be'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'advisory', (v_today - 14), 14, 6000, 'Sample data for demonstration', 'demo', 'demo:743:ifc:01:lsc:svc:02'
   where not exists (select 1 from ifc.lsc_services x where x.id = '8195b67c-6b33-dca3-399b-3298da115b3a'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '03cef207-34b4-ae07-3bd8-493b185a553d'::uuid, '356df33e-d1c1-57c2-d6e7-e8c344e893be'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'chc_booking', (v_today - 21), 21, 12000, 'Sample data for demonstration', 'demo', 'demo:743:ifc:01:lsc:svc:03'
   where not exists (select 1 from ifc.lsc_services x where x.id = '03cef207-34b4-ae07-3bd8-493b185a553d'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '4e8ff406-7c42-acba-80b3-72da49171549'::uuid, '356df33e-d1c1-57c2-d6e7-e8c344e893be'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'market_linkage', (v_today - 28), 26, 22000, 'Sample data for demonstration', 'demo', 'demo:743:ifc:01:lsc:svc:04'
   where not exists (select 1 from ifc.lsc_services x where x.id = '4e8ff406-7c42-acba-80b3-72da49171549'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '1211d530-236b-92ef-0e88-d442665e56de'::uuid, '356df33e-d1c1-57c2-d6e7-e8c344e893be'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'inputs', (v_today - 35), 17, 17000, 'Sample data for demonstration', 'demo', 'demo:743:ifc:01:lsc:svc:05'
   where not exists (select 1 from ifc.lsc_services x where x.id = '1211d530-236b-92ef-0e88-d442665e56de'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select 'e34f55f2-bb68-897e-5e06-a025efd816b8'::uuid, '356df33e-d1c1-57c2-d6e7-e8c344e893be'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'advisory', (v_today - 42), 37, 23000, 'Sample data for demonstration', 'demo', 'demo:743:ifc:01:lsc:svc:06'
   where not exists (select 1 from ifc.lsc_services x where x.id = 'e34f55f2-bb68-897e-5e06-a025efd816b8'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select '4f8f33a9-dc57-0544-f8fd-102f544546aa'::uuid, '356df33e-d1c1-57c2-d6e7-e8c344e893be'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'chc_booking', (v_today - 49), 20, 12000, 'Sample data for demonstration', 'demo', 'demo:743:ifc:01:lsc:svc:07'
   where not exists (select 1 from ifc.lsc_services x where x.id = '4f8f33a9-dc57-0544-f8fd-102f544546aa'::uuid);
  insert into ifc.lsc_services (id, lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description, source_system, source_record_id)
  select 'f06b5fd6-efdd-a35c-7c7f-3b0cdc050887'::uuid, '356df33e-d1c1-57c2-d6e7-e8c344e893be'::uuid, 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, v_d, 'market_linkage', (v_today - 56), 8, 15000, 'Sample data for demonstration', 'demo', 'demo:743:ifc:01:lsc:svc:08'
   where not exists (select 1 from ifc.lsc_services x where x.id = 'f06b5fd6-efdd-a35c-7c7f-3b0cdc050887'::uuid);
  insert into ifc.clusters (id, district_id, geo_unit_id, cluster_code, name_en, name_te, phase, linked_fpo_institution_id, target_households, covered_households, covered_as_of, covered_source, notes, trust_level, verified_at, source_system, source_record_id)
  select '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, v_m[4], 'DEMO-743-IFC-02', 'Demo Integrated Farming Cluster 02 (sample)', 'డెమో సమీకృత వ్యవసాయ క్లస్టర్ 02 (నమూనా)', 'II', 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid, 450, 120, (v_today - 10), 'Sample data for demonstration', 'Sample data for demonstration', 'verified', now(), 'demo', 'demo:743:ifc:02'
   where not exists (select 1 from ifc.clusters x where x.id = '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid);
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select '5cc948c2-db25-b09b-10e6-3af542c82392'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, v_v[19], 'demo', 'demo:743:ifc:02:area:01'
   where not exists (select 1 from ifc.cluster_areas x where x.id = '5cc948c2-db25-b09b-10e6-3af542c82392'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid and y.area_unit_id = v_v[19] and y.deleted_at is null) and v_v[19] <> v_m[4];
  insert into ifc.cluster_areas (id, cluster_id, district_id, area_unit_id, source_system, source_record_id)
  select '91bcc674-a207-326f-eda6-6a4430ceaf3a'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, v_v[20], 'demo', 'demo:743:ifc:02:area:02'
   where not exists (select 1 from ifc.cluster_areas x where x.id = '91bcc674-a207-326f-eda6-6a4430ceaf3a'::uuid) and not exists (select 1 from ifc.cluster_areas y where y.cluster_id = '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid and y.area_unit_id = v_v[20] and y.deleted_at is null) and v_v[20] <> v_m[4];
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'ef38acd5-9b1d-308e-c88d-4420321faad3'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 40, 'households', 'verified', now(), 'demo', 'demo:743:ifc:02:plan:01:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'ef38acd5-9b1d-308e-c88d-4420321faad3'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'd5a73732-3144-44ce-d8d1-87f9eb95b539'::uuid, 'ef38acd5-9b1d-308e-c88d-4420321faad3'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 21, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:743:ifc:02:plan:01:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'd5a73732-3144-44ce-d8d1-87f9eb95b539'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '9390deb2-7dcd-3c4e-7a36-9b1efe7a7a3c'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 40, 'households', 'reported', null, 'demo', 'demo:743:ifc:02:plan:01:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = '9390deb2-7dcd-3c4e-7a36-9b1efe7a7a3c'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '856bc6fb-7461-4565-cc6b-403993b0af30'::uuid, '9390deb2-7dcd-3c4e-7a36-9b1efe7a7a3c'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 15, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:02:plan:01:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '856bc6fb-7461-4565-cc6b-403993b0af30'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '708f8e0f-a730-f3d9-d9ff-70066f67233e'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, 'Demo kitchen gardens (sample)', 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', 'agri', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 40, 'households', 'reported', null, 'demo', 'demo:743:ifc:02:plan:01:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '708f8e0f-a730-f3d9-d9ff-70066f67233e'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '4367c834-ffa3-d5b7-f461-1a37c5f64750'::uuid, '708f8e0f-a730-f3d9-d9ff-70066f67233e'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 22, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:02:plan:01:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '4367c834-ffa3-d5b7-f461-1a37c5f64750'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '004ba7e3-9f57-1324-9194-01c7da24efed'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 25, 'number', 'verified', now(), 'demo', 'demo:743:ifc:02:plan:02:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = '004ba7e3-9f57-1324-9194-01c7da24efed'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'bd167e4a-6e2f-018b-3d87-d7b3564162d2'::uuid, '004ba7e3-9f57-1324-9194-01c7da24efed'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 11, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:743:ifc:02:plan:02:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'bd167e4a-6e2f-018b-3d87-d7b3564162d2'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '281342f0-bc9f-8c86-1e42-48c45ee77279'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 25, 'number', 'reported', null, 'demo', 'demo:743:ifc:02:plan:02:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = '281342f0-bc9f-8c86-1e42-48c45ee77279'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '08399871-6ed3-ee85-33f4-6c1bb128b46b'::uuid, '281342f0-bc9f-8c86-1e42-48c45ee77279'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 8, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:02:plan:02:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '08399871-6ed3-ee85-33f4-6c1bb128b46b'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '7d7a780a-664e-8b35-b5e5-444d9868c5c5'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, 'Demo backyard poultry units (sample)', 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', 'livestock', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 25, 'number', 'reported', null, 'demo', 'demo:743:ifc:02:plan:02:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '7d7a780a-664e-8b35-b5e5-444d9868c5c5'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'c4819fd0-389d-a1e2-0a09-49af01075611'::uuid, '7d7a780a-664e-8b35-b5e5-444d9868c5c5'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 8, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:02:plan:02:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'c4819fd0-389d-a1e2-0a09-49af01075611'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '340e69b2-addc-b763-19a2-4b8d117ddff1'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 15, 'number', 'verified', now(), 'demo', 'demo:743:ifc:02:plan:03:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = '340e69b2-addc-b763-19a2-4b8d117ddff1'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '2bbad2e3-25f3-c888-0b19-0a26728fbc3d'::uuid, '340e69b2-addc-b763-19a2-4b8d117ddff1'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 6, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:743:ifc:02:plan:03:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '2bbad2e3-25f3-c888-0b19-0a26728fbc3d'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'd209a5fd-d1f1-b08a-a633-a2ac398070b7'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 15, 'number', 'reported', null, 'demo', 'demo:743:ifc:02:plan:03:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'd209a5fd-d1f1-b08a-a633-a2ac398070b7'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '824d748b-f39f-e328-e9d5-ff94da259a0d'::uuid, 'd209a5fd-d1f1-b08a-a633-a2ac398070b7'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 5, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:02:plan:03:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '824d748b-f39f-e328-e9d5-ff94da259a0d'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select '33607b7a-5aa6-6429-a499-fd7bf244cb2a'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, 'Demo vermicompost pits (sample)', 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', 'production', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 15, 'number', 'reported', null, 'demo', 'demo:743:ifc:02:plan:03:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = '33607b7a-5aa6-6429-a499-fd7bf244cb2a'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '557ba02f-f7d4-7aae-0d1b-bacf36842118'::uuid, '33607b7a-5aa6-6429-a499-fd7bf244cb2a'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 4, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:02:plan:03:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '557ba02f-f7d4-7aae-0d1b-bacf36842118'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'e911de7b-ac0e-e27a-6e84-27116e665a4b'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '0 months')::date, 8, 'tonnes', 'verified', now(), 'demo', 'demo:743:ifc:02:plan:04:0'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'e911de7b-ac0e-e27a-6e84-27116e665a4b'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'd41045d6-38d7-09e2-3cd7-7021224816fa'::uuid, 'e911de7b-ac0e-e27a-6e84-27116e665a4b'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '0 months')::date + 12, v_today), 3, 'Sample data for demonstration', 'Demo achievement (sample)', 'verified', now(), 'demo', 'demo:743:ifc:02:plan:04:0:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'd41045d6-38d7-09e2-3cd7-7021224816fa'::uuid) and (v_qstart + interval '0 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'd787e923-bebf-30a1-8eb5-a69f8955c14c'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '1 months')::date, 8, 'tonnes', 'reported', null, 'demo', 'demo:743:ifc:02:plan:04:1'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'd787e923-bebf-30a1-8eb5-a69f8955c14c'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select '0b439b43-ff67-0ca7-ec54-038095e7ad1c'::uuid, 'd787e923-bebf-30a1-8eb5-a69f8955c14c'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '1 months')::date + 12, v_today), 4, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:02:plan:04:1:ach'
   where not exists (select 1 from ifc.achievements x where x.id = '0b439b43-ff67-0ca7-ec54-038095e7ad1c'::uuid) and (v_qstart + interval '1 months')::date <= v_today;
  insert into ifc.plan_lines (id, cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month, target_value, target_unit, trust_level, verified_at, source_system, source_record_id)
  select 'f4c90035-ebbc-2ed0-7ba3-c1b6c9341473'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, 'Demo produce aggregation (sample)', 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', 'marketing', 'Sample fund line (demo)', (v_qstart + interval '2 months')::date, 8, 'tonnes', 'reported', null, 'demo', 'demo:743:ifc:02:plan:04:2'
   where not exists (select 1 from ifc.plan_lines x where x.id = 'f4c90035-ebbc-2ed0-7ba3-c1b6c9341473'::uuid);
  insert into ifc.achievements (id, plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes, trust_level, verified_at, source_system, source_record_id)
  select 'e598eecf-7a6e-3526-42e6-5778dd148fae'::uuid, 'f4c90035-ebbc-2ed0-7ba3-c1b6c9341473'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, least((v_qstart + interval '2 months')::date + 12, v_today), 3, 'Sample data for demonstration', 'Demo achievement (sample)', 'reported', null, 'demo', 'demo:743:ifc:02:plan:04:2:ach'
   where not exists (select 1 from ifc.achievements x where x.id = 'e598eecf-7a6e-3526-42e6-5778dd148fae'::uuid) and (v_qstart + interval '2 months')::date <= v_today;
  insert into ifc.lscs (id, cluster_id, district_id, name_en, name_te, status, services, location_unit_id, location_note, opened_on, source_system, source_record_id)
  select 'bb508895-2bb4-3873-3952-ae82361663ab'::uuid, '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, v_d, 'Demo Livelihood Service Centre 02 (sample)', 'డెమో జీవనోపాధి సేవా కేంద్రం 02 (నమూనా)', 'premises_identified', array['inputs']::text[], v_v[20], 'Sample premises (demo)', null, 'demo', 'demo:743:ifc:02:lsc'
   where not exists (select 1 from ifc.lscs x where x.id = 'bb508895-2bb4-3873-3952-ae82361663ab'::uuid);

  -- Projects (generic facility template): accepted stage moves, a late milestone with its delay reason, pending updates for review.
  insert into proj.projects (id, district_id, geo_unit_id, project_type_id, programme_id, name_en, name_te, description, source_reference, sanctioned_on, start_date, sanctioned_amount, details, source_system, source_record_id)
  select '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, v_d, v_m[1], v_type_fac, v_prog[1], 'Demo processing unit project (sample)', null, 'Sample data for demonstration. Not a real project.', 'Sample sanction letter (demo)', (v_today - 155), (v_today - 150), 2500000, '{"gramanidhi_proposal_id":"DEMO-REF-01 (sample)","capacity_mt_per_day":2}'::jsonb, 'demo', 'demo:743:prj:01'
   where not exists (select 1 from proj.projects x where x.id = '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid) and v_type_fac is not null;
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '4773fa96-87e8-3da1-2b39-2f1ec716d261'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, null, v_d, 'status_change', 'funds_released', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 130)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:ev:01'
   where not exists (select 1 from proj.events x where x.id = '4773fa96-87e8-3da1-2b39-2f1ec716d261'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '326e2280-df41-a338-65da-227fa4ac15c2'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, null, v_d, 'status_change', 'fpo_identified', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 120)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:ev:02'
   where not exists (select 1 from proj.events x where x.id = '326e2280-df41-a338-65da-227fa4ac15c2'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'b8023b17-3960-2377-7111-dcf04b0ecac5'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, null, v_d, 'status_change', 'due_diligence', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 110)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:ev:03'
   where not exists (select 1 from proj.events x where x.id = 'b8023b17-3960-2377-7111-dcf04b0ecac5'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '1fe41c00-021b-ec1c-8a6c-cca4ff2da6e9'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, null, v_d, 'status_change', 'dpr_approved', 'other', 'Sample delay for demonstration: the DPR was revised once (demo).', '{}'::jsonb, (((v_today - 100)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:ev:04'
   where not exists (select 1 from proj.events x where x.id = '1fe41c00-021b-ec1c-8a6c-cca4ff2da6e9'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '7c436df8-575e-3eb9-d660-8a0ac7dffa7e'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, null, v_d, 'status_change', 'agreement', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 90)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:ev:05'
   where not exists (select 1 from proj.events x where x.id = '7c436df8-575e-3eb9-d660-8a0ac7dffa7e'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'e92b521e-a13b-b314-aa6b-8ae507510aec'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, null, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 75)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:ev:06'
   where not exists (select 1 from proj.events x where x.id = 'e92b521e-a13b-b314-aa6b-8ae507510aec'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '53dfdb89-0613-b526-8215-65775a92fd1c'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, null, v_d, 'progress_update', null, null, 'Civil works about half done (sample update).', '{"percent_complete":50}'::jsonb, (((v_today - 30)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:ev:07'
   where not exists (select 1 from proj.events x where x.id = '53dfdb89-0613-b526-8215-65775a92fd1c'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'b84ce6dc-c2ee-b805-f1b7-d56a3486a9c6'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, null, v_d, 'issue', null, null, 'Sample issue: power connection awaited (demo).', '{}'::jsonb, (((v_today - 20)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:ev:08'
   where not exists (select 1 from proj.events x where x.id = 'b84ce6dc-c2ee-b805-f1b7-d56a3486a9c6'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '9b03e79a-6d4a-a3c9-d73d-04e33f6e5560'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, null, v_d, 'status_change', 'installed', 'water_issue', 'Installed after the water connection (sample, awaiting review).', '{}'::jsonb, (((v_today - 2)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:743:prj:01:ev:09'
   where not exists (select 1 from proj.events x where x.id = '9b03e79a-6d4a-a3c9-d73d-04e33f6e5560'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select '0153c49c-8518-da4d-8809-3590b57f4a12'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, v_d, v_v[2], 'facility', 'Demo processing shed (sample)', 'Sample data for demonstration (unit)', 1000000, (v_today - 140), 'demo', 'demo:743:prj:01:unit:01'
   where not exists (select 1 from proj.units x where x.id = '0153c49c-8518-da4d-8809-3590b57f4a12'::uuid) and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'b78de7a3-7e1a-9542-22a7-cca42f2b58fb'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, '0153c49c-8518-da4d-8809-3590b57f4a12'::uuid, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 70)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:unit:01:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'b78de7a3-7e1a-9542-22a7-cca42f2b58fb'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '333c7ea8-b133-b3f2-1954-5ea257db2d68'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, '0153c49c-8518-da4d-8809-3590b57f4a12'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 15)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:unit:01:ev:02'
   where not exists (select 1 from proj.events x where x.id = '333c7ea8-b133-b3f2-1954-5ea257db2d68'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select '1cf99e50-747c-f964-c877-78bc8f453414'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, v_d, v_v[3], 'asset', 'Demo grading machine (sample)', 'Sample data for demonstration (unit)', 600000, (v_today - 140), 'demo', 'demo:743:prj:01:unit:02'
   where not exists (select 1 from proj.units x where x.id = '1cf99e50-747c-f964-c877-78bc8f453414'::uuid) and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'e69fd4d5-31ed-36a7-d5c3-9623638b13f1'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, '1cf99e50-747c-f964-c877-78bc8f453414'::uuid, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 60)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:01:unit:02:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'e69fd4d5-31ed-36a7-d5c3-9623638b13f1'::uuid);
  insert into proj.projects (id, district_id, geo_unit_id, project_type_id, programme_id, name_en, name_te, description, source_reference, sanctioned_on, start_date, sanctioned_amount, details, source_system, source_record_id)
  select 'af781e9b-1c2b-9232-7dfc-31d6f717ed23'::uuid, v_d, v_m[3], v_type_fac, v_prog[2], 'Demo storage godown project (sample)', null, 'Sample data for demonstration. Not a real project.', 'Sample sanction letter (demo)', (v_today - 45), (v_today - 40), 1200000, '{"gramanidhi_proposal_id":"DEMO-REF-02 (sample)","capacity_mt_per_day":4}'::jsonb, 'demo', 'demo:743:prj:02'
   where not exists (select 1 from proj.projects x where x.id = 'af781e9b-1c2b-9232-7dfc-31d6f717ed23'::uuid) and v_type_fac is not null;
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '4cbb1335-3d68-67fb-e424-432c8417151b'::uuid, 'af781e9b-1c2b-9232-7dfc-31d6f717ed23'::uuid, null, v_d, 'status_change', 'funds_released', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 15)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:02:ev:01'
   where not exists (select 1 from proj.events x where x.id = '4cbb1335-3d68-67fb-e424-432c8417151b'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'ee242325-02a7-5b01-b6e9-1d2843f37d32'::uuid, 'af781e9b-1c2b-9232-7dfc-31d6f717ed23'::uuid, null, v_d, 'status_change', 'fpo_identified', null, 'Sample update from the field, awaiting review.', '{}'::jsonb, (((v_today - 1)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:743:prj:02:ev:02'
   where not exists (select 1 from proj.events x where x.id = 'ee242325-02a7-5b01-b6e9-1d2843f37d32'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select '5f4a4e4b-525b-f17f-e030-0087fdae086d'::uuid, 'af781e9b-1c2b-9232-7dfc-31d6f717ed23'::uuid, v_d, v_v[14], 'site', 'Demo godown site (sample)', 'Sample data for demonstration (unit)', 500000, (v_today - 30), 'demo', 'demo:743:prj:02:unit:01'
   where not exists (select 1 from proj.units x where x.id = '5f4a4e4b-525b-f17f-e030-0087fdae086d'::uuid) and exists (select 1 from proj.projects y where y.id = 'af781e9b-1c2b-9232-7dfc-31d6f717ed23'::uuid);
  insert into proj.projects (id, district_id, geo_unit_id, project_type_id, programme_id, name_en, name_te, description, source_reference, sanctioned_on, start_date, sanctioned_amount, details, source_system, source_record_id)
  select 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, v_d, v_root, v_type_fac, v_prog[3], 'Demo custom hiring equipment project (sample)', null, 'Sample data for demonstration. Not a real project.', 'Sample sanction letter (demo)', (v_today - 215), (v_today - 210), 1800000, '{"gramanidhi_proposal_id":"DEMO-REF-03 (sample)","capacity_mt_per_day":6}'::jsonb, 'demo', 'demo:743:prj:03'
   where not exists (select 1 from proj.projects x where x.id = 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid) and v_type_fac is not null;
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '485dbee6-1708-fabe-04d0-b027f02be0d5'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, null, v_d, 'status_change', 'funds_released', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 185)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:ev:01'
   where not exists (select 1 from proj.events x where x.id = '485dbee6-1708-fabe-04d0-b027f02be0d5'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'b9ab430d-f037-07a9-fc0d-cff40ef4706e'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, null, v_d, 'status_change', 'fpo_identified', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 175)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:ev:02'
   where not exists (select 1 from proj.events x where x.id = 'b9ab430d-f037-07a9-fc0d-cff40ef4706e'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'c0efa483-2c1f-0c71-6c9d-c7c1bc7f0c4d'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, null, v_d, 'status_change', 'due_diligence', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 165)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:ev:03'
   where not exists (select 1 from proj.events x where x.id = 'c0efa483-2c1f-0c71-6c9d-c7c1bc7f0c4d'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '8c327a53-e44d-e667-9607-834f428cbbe6'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, null, v_d, 'status_change', 'dpr_approved', 'other', 'Sample delay for demonstration: estimates were re-done (demo).', '{}'::jsonb, (((v_today - 155)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:ev:04'
   where not exists (select 1 from proj.events x where x.id = '8c327a53-e44d-e667-9607-834f428cbbe6'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '57b57f10-7209-6e0b-098b-a068dbc1e941'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, null, v_d, 'status_change', 'agreement', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 140)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:ev:05'
   where not exists (select 1 from proj.events x where x.id = '57b57f10-7209-6e0b-098b-a068dbc1e941'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'd66cc8d1-cd09-5a74-71de-600b6808eb5e'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, null, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 130)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:ev:06'
   where not exists (select 1 from proj.events x where x.id = 'd66cc8d1-cd09-5a74-71de-600b6808eb5e'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '4adb6415-1fb3-a59f-777d-e39a934dbefe'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, null, v_d, 'status_change', 'installed', 'water_issue', 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 105)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:ev:07'
   where not exists (select 1 from proj.events x where x.id = '4adb6415-1fb3-a59f-777d-e39a934dbefe'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '0bb3235e-92d0-031d-eba8-35bf63ff1967'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, null, v_d, 'status_change', 'operating', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 60)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:ev:08'
   where not exists (select 1 from proj.events x where x.id = '0bb3235e-92d0-031d-eba8-35bf63ff1967'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select 'e4987cd9-2602-2ea5-a046-03082886c3c9'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, v_d, v_m[3], 'asset', 'Demo tractor unit (sample)', 'Sample data for demonstration (unit)', 300000, (v_today - 200), 'demo', 'demo:743:prj:03:unit:01'
   where not exists (select 1 from proj.units x where x.id = 'e4987cd9-2602-2ea5-a046-03082886c3c9'::uuid) and exists (select 1 from proj.projects y where y.id = 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '479cbe3d-a1dd-a735-574d-861c63442c74'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, 'e4987cd9-2602-2ea5-a046-03082886c3c9'::uuid, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 125)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:unit:01:ev:01'
   where not exists (select 1 from proj.events x where x.id = '479cbe3d-a1dd-a735-574d-861c63442c74'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '26b0baa6-758b-1d64-d8a5-aa367a361948'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, 'e4987cd9-2602-2ea5-a046-03082886c3c9'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 104)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:unit:01:ev:02'
   where not exists (select 1 from proj.events x where x.id = '26b0baa6-758b-1d64-d8a5-aa367a361948'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '97847919-b2a4-b2d8-0de7-5c484a8fe5e6'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, 'e4987cd9-2602-2ea5-a046-03082886c3c9'::uuid, v_d, 'status_change', 'operating', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 58)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:unit:01:ev:03'
   where not exists (select 1 from proj.events x where x.id = '97847919-b2a4-b2d8-0de7-5c484a8fe5e6'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, activity_en, investment_amount, start_date, source_system, source_record_id)
  select '81ef13b2-ea3d-0780-e9a0-1eee793e3b8c'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, v_d, v_m[2], 'asset', 'Demo harvester unit (sample)', 'Sample data for demonstration (unit)', 400000, (v_today - 200), 'demo', 'demo:743:prj:03:unit:02'
   where not exists (select 1 from proj.units x where x.id = '81ef13b2-ea3d-0780-e9a0-1eee793e3b8c'::uuid) and exists (select 1 from proj.projects y where y.id = 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '1f7eb132-c75b-2b5b-2395-1084324d7652'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, '81ef13b2-ea3d-0780-e9a0-1eee793e3b8c'::uuid, v_d, 'status_change', 'works', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 120)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:unit:02:ev:01'
   where not exists (select 1 from proj.events x where x.id = '1f7eb132-c75b-2b5b-2395-1084324d7652'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '097aff9e-dd38-62c8-18d2-05a629d842d9'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, '81ef13b2-ea3d-0780-e9a0-1eee793e3b8c'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 100)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:03:unit:02:ev:02'
   where not exists (select 1 from proj.events x where x.id = '097aff9e-dd38-62c8-18d2-05a629d842d9'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, institution_id, role, source_system, source_record_id)
  select '141b49d7-a92a-aaaf-3f82-f8f68653cf79'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'institution', 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid, 'implementing_body', 'demo', 'demo:743:prj:01:link:fpo'
   where not exists (select 1 from proj.links x where x.id = '141b49d7-a92a-aaaf-3f82-f8f68653cf79'::uuid) and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, programme_id, role, source_system, source_record_id)
  select '7197b445-9866-5421-4308-3d7a8a2bc3b1'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'programme', v_prog[1], 'funded_by', 'demo', 'demo:743:prj:01:link:programme'
   where not exists (select 1 from proj.links x where x.id = '7197b445-9866-5421-4308-3d7a8a2bc3b1'::uuid) and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid) and v_prog[1] is not null;
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, chc_centre_id, role, source_system, source_record_id)
  select 'c4c3127a-e293-1016-6be6-ade41f73cf67'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'chc_centre', 'fc423a3a-d9ae-7d37-15d4-4b7b68b5c7e0'::uuid, 'delivery_point', 'demo', 'demo:743:prj:01:link:chc'
   where not exists (select 1 from proj.links x where x.id = 'c4c3127a-e293-1016-6be6-ade41f73cf67'::uuid) and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, ifc_cluster_id, role, source_system, source_record_id)
  select '2109265c-2c39-9771-4f19-ba1532474d06'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'ifc_cluster', 'd61be33e-d1c8-c989-eb44-238cfe330a80'::uuid, 'located_in', 'demo', 'demo:743:prj:01:link:ifc'
   where not exists (select 1 from proj.links x where x.id = '2109265c-2c39-9771-4f19-ba1532474d06'::uuid) and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, object_geo_unit_id, role, source_system, source_record_id)
  select '6aeffe6f-9ffe-93d0-08bd-1d5c90138572'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'geo_unit', v_v[2], 'location', 'demo', 'demo:743:prj:01:link:place'
   where not exists (select 1 from proj.links x where x.id = '6aeffe6f-9ffe-93d0-08bd-1d5c90138572'::uuid) and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, institution_id, role, source_system, source_record_id)
  select '631650f1-aafd-601b-d5ef-37da7d857751'::uuid, 'af781e9b-1c2b-9232-7dfc-31d6f717ed23'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'institution', '6520977d-0ba9-8485-d9d0-71e6d93c7311'::uuid, 'fund_recipient', 'demo', 'demo:743:prj:02:link:ms'
   where not exists (select 1 from proj.links x where x.id = '631650f1-aafd-601b-d5ef-37da7d857751'::uuid) and exists (select 1 from proj.projects y where y.id = 'af781e9b-1c2b-9232-7dfc-31d6f717ed23'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, object_geo_unit_id, role, source_system, source_record_id)
  select 'c0323a13-db0c-aca6-559a-baa0698b92ca'::uuid, 'af781e9b-1c2b-9232-7dfc-31d6f717ed23'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'geo_unit', v_m[3], 'coverage', 'demo', 'demo:743:prj:02:link:place'
   where not exists (select 1 from proj.links x where x.id = 'c0323a13-db0c-aca6-559a-baa0698b92ca'::uuid) and exists (select 1 from proj.projects y where y.id = 'af781e9b-1c2b-9232-7dfc-31d6f717ed23'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, institution_id, role, members_covered, source_system, source_record_id)
  select '17d60b9e-5ce8-a2c9-eed2-6d6b91dadc07'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'institution', '611dea2f-e1ba-ab6a-ad0f-a7817ed40ba1'::uuid, 'beneficiary', 120, 'demo', 'demo:743:prj:03:link:vo'
   where not exists (select 1 from proj.links x where x.id = '17d60b9e-5ce8-a2c9-eed2-6d6b91dadc07'::uuid) and exists (select 1 from proj.projects y where y.id = 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, programme_id, role, source_system, source_record_id)
  select '5af98681-07d7-6e54-cd30-b7cc8103936e'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'programme', v_prog[3], 'counts_towards', 'demo', 'demo:743:prj:03:link:programme'
   where not exists (select 1 from proj.links x where x.id = '5af98681-07d7-6e54-cd30-b7cc8103936e'::uuid) and exists (select 1 from proj.projects y where y.id = 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid) and v_prog[3] is not null;
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, ifc_cluster_id, role, source_system, source_record_id)
  select 'bd65e3b7-3f47-491f-d6d7-a22dfcefca7b'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'ifc_cluster', '18fd16c1-cb00-f3bd-162d-3fce4e844588'::uuid, 'covers', 'demo', 'demo:743:prj:03:link:ifc'
   where not exists (select 1 from proj.links x where x.id = 'bd65e3b7-3f47-491f-d6d7-a22dfcefca7b'::uuid) and exists (select 1 from proj.projects y where y.id = 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid);
  insert into proj.links (id, project_id, district_id, valid_from, note, object_type, chc_centre_id, role, source_system, source_record_id)
  select 'ca02b3d5-6d17-c482-29f0-f6af07a5069d'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, v_d, (v_today - 100), 'Sample data for demonstration', 'chc_centre', '44a5d577-919d-aa1c-b96f-4108cc25a740'::uuid, 'created_by_project', 'demo', 'demo:743:prj:03:link:chc'
   where not exists (select 1 from proj.links x where x.id = 'ca02b3d5-6d17-c482-29f0-f6af07a5069d'::uuid) and exists (select 1 from proj.projects y where y.id = 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid);
  update chc.equipment set unit_id = 'e4987cd9-2602-2ea5-a046-03082886c3c9'::uuid where id = 'a19ba9d2-a816-b950-d412-1c332013156a'::uuid and unit_id is null
     and exists (select 1 from proj.units y where y.id = 'e4987cd9-2602-2ea5-a046-03082886c3c9'::uuid);

  -- Women entrepreneurs pipeline: individual enterprises across the stages, each linked to a demo SHG (no names).
  insert into proj.projects (id, district_id, geo_unit_id, project_type_id, programme_id, name_en, name_te, description, source_reference, sanctioned_on, start_date, sanctioned_amount, details, source_system, source_record_id)
  select 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_root, v_type_ent, null, 'Demo women entrepreneurs pipeline (sample)', 'డెమో మహిళా వ్యవస్థాపకుల పైప్‌లైన్ (నమూనా)', 'Sample data for demonstration. Enterprises are known by their code only.', null, null, (v_today - 240), null, '{}'::jsonb, 'demo', 'demo:743:prj:ent'
   where not exists (select 1 from proj.projects x where x.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid) and v_type_ent is not null;
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '4053b85a-7b71-11ec-3ee7-a20a831a20c2'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_v[1], 'individual_enterprise', null, 'agriculture', 'Sample agriculture enterprise (demo)', true, 270000, null, null, (v_today - 68), 'demo', 'demo:743:prj:ent:unit:01'
   where not exists (select 1 from proj.units x where x.id = '4053b85a-7b71-11ec-3ee7-a20a831a20c2'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '4cae4fc0-db89-2074-dac5-79d50e9467e1'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '4053b85a-7b71-11ec-3ee7-a20a831a20c2'::uuid, v_d, 'institution', 'd530e111-944f-7975-de91-3fb1ea432a5c'::uuid, 'enterprise_shg', (v_today - 68), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:01:shg'
   where not exists (select 1 from proj.links x where x.id = '4cae4fc0-db89-2074-dac5-79d50e9467e1'::uuid) and exists (select 1 from proj.units y where y.id = '4053b85a-7b71-11ec-3ee7-a20a831a20c2'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select 'be825383-bfd6-b588-3b73-836ecf96160d'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_v[3], 'individual_enterprise', null, 'livestock', 'Sample livestock enterprise (demo)', true, 220000, null, null, (v_today - 76), 'demo', 'demo:743:prj:ent:unit:02'
   where not exists (select 1 from proj.units x where x.id = 'be825383-bfd6-b588-3b73-836ecf96160d'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'f291c2d7-e73e-3be7-5b5c-4cb3ad8aaeea'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, 'be825383-bfd6-b588-3b73-836ecf96160d'::uuid, v_d, 'institution', '711c49e6-18e9-a2d7-ab69-0ba487c3626d'::uuid, 'enterprise_shg', (v_today - 76), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:02:shg'
   where not exists (select 1 from proj.links x where x.id = 'f291c2d7-e73e-3be7-5b5c-4cb3ad8aaeea'::uuid) and exists (select 1 from proj.units y where y.id = 'be825383-bfd6-b588-3b73-836ecf96160d'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '375b9877-37df-d667-7046-7e2265efc640'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_v[5], 'individual_enterprise', null, 'manufacturing', 'Sample manufacturing enterprise (demo)', false, 150000, null, null, (v_today - 84), 'demo', 'demo:743:prj:ent:unit:03'
   where not exists (select 1 from proj.units x where x.id = '375b9877-37df-d667-7046-7e2265efc640'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'b4b91455-b820-35b5-89ec-9adb1bbac05d'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '375b9877-37df-d667-7046-7e2265efc640'::uuid, v_d, 'institution', 'abb38c9c-c988-f652-3e10-f19144365f9d'::uuid, 'enterprise_shg', (v_today - 84), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:03:shg'
   where not exists (select 1 from proj.links x where x.id = 'b4b91455-b820-35b5-89ec-9adb1bbac05d'::uuid) and exists (select 1 from proj.units y where y.id = '375b9877-37df-d667-7046-7e2265efc640'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '2f649567-ff80-0499-4213-e327ea5e8ddf'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_v[5], 'individual_enterprise', null, 'horticulture', 'Sample horticulture enterprise (demo)', true, 230000, null, null, (v_today - 92), 'demo', 'demo:743:prj:ent:unit:04'
   where not exists (select 1 from proj.units x where x.id = '2f649567-ff80-0499-4213-e327ea5e8ddf'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '9a158ffe-4ee3-8162-469b-059e5fb35ebf'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '2f649567-ff80-0499-4213-e327ea5e8ddf'::uuid, v_d, 'institution', '30f8c7b5-a805-b72f-ace1-e9f6ba30e0a0'::uuid, 'enterprise_shg', (v_today - 92), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:04:shg'
   where not exists (select 1 from proj.links x where x.id = '9a158ffe-4ee3-8162-469b-059e5fb35ebf'::uuid) and exists (select 1 from proj.units y where y.id = '2f649567-ff80-0499-4213-e327ea5e8ddf'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select 'fa1742e5-4fe7-dc2a-cee8-c89c537a4f4b'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_v[7], 'individual_enterprise', null, 'services', 'Sample services enterprise (demo)', true, 260000, null, null, (v_today - 100), 'demo', 'demo:743:prj:ent:unit:05'
   where not exists (select 1 from proj.units x where x.id = 'fa1742e5-4fe7-dc2a-cee8-c89c537a4f4b'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '4d579594-d4d2-fb23-f22b-08cdd0ce47ec'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, 'fa1742e5-4fe7-dc2a-cee8-c89c537a4f4b'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Loan sanctioned (sample update, awaiting review).', '{}'::jsonb, (((v_today - 3)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:743:prj:ent:unit:05:ev:01'
   where not exists (select 1 from proj.events x where x.id = '4d579594-d4d2-fb23-f22b-08cdd0ce47ec'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'f7c612f4-80dc-db3e-73a5-e205197fc09b'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, 'fa1742e5-4fe7-dc2a-cee8-c89c537a4f4b'::uuid, v_d, 'institution', '7e7b5119-856a-773a-2f77-d12197ffd25b'::uuid, 'enterprise_shg', (v_today - 100), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:05:shg'
   where not exists (select 1 from proj.links x where x.id = 'f7c612f4-80dc-db3e-73a5-e205197fc09b'::uuid) and exists (select 1 from proj.units y where y.id = 'fa1742e5-4fe7-dc2a-cee8-c89c537a4f4b'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '75009a17-d49a-bb19-eb0e-08a1865cd022'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_v[9], 'individual_enterprise', null, 'fisheries', 'Sample fisheries enterprise (demo)', false, 230000, null, null, (v_today - 108), 'demo', 'demo:743:prj:ent:unit:06'
   where not exists (select 1 from proj.units x where x.id = '75009a17-d49a-bb19-eb0e-08a1865cd022'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '31580b4c-00ae-4f15-dafb-abd10bab140a'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '75009a17-d49a-bb19-eb0e-08a1865cd022'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Loan sanctioned (sample update, awaiting review).', '{}'::jsonb, (((v_today - 3)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:743:prj:ent:unit:06:ev:01'
   where not exists (select 1 from proj.events x where x.id = '31580b4c-00ae-4f15-dafb-abd10bab140a'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '575807ec-e631-5b0f-015e-d264b1d72b1f'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '75009a17-d49a-bb19-eb0e-08a1865cd022'::uuid, v_d, 'institution', 'c840e56c-88d9-0082-2fad-289cf4600cc4'::uuid, 'enterprise_shg', (v_today - 108), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:06:shg'
   where not exists (select 1 from proj.links x where x.id = '575807ec-e631-5b0f-015e-d264b1d72b1f'::uuid) and exists (select 1 from proj.units y where y.id = '75009a17-d49a-bb19-eb0e-08a1865cd022'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select 'cb8dafd8-615f-634e-9d5e-35c68d752ae5'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_v[11], 'individual_enterprise', null, 'trading', 'Sample trading enterprise (demo)', true, 220000, 70000, v_credit[1], (v_today - 116), 'demo', 'demo:743:prj:ent:unit:07'
   where not exists (select 1 from proj.units x where x.id = 'cb8dafd8-615f-634e-9d5e-35c68d752ae5'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'c80fbc86-3ec8-bfd7-4e1d-228a176c3254'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, 'cb8dafd8-615f-634e-9d5e-35c68d752ae5'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 96)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:07:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'c80fbc86-3ec8-bfd7-4e1d-228a176c3254'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'a54463ba-2099-e0cb-f441-e3e047a2ad6f'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, 'cb8dafd8-615f-634e-9d5e-35c68d752ae5'::uuid, v_d, 'institution', 'b397866a-9554-c122-f196-e47790fb551c'::uuid, 'enterprise_shg', (v_today - 116), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:07:shg'
   where not exists (select 1 from proj.links x where x.id = 'a54463ba-2099-e0cb-f441-e3e047a2ad6f'::uuid) and exists (select 1 from proj.units y where y.id = 'cb8dafd8-615f-634e-9d5e-35c68d752ae5'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '520c9c13-35ba-a571-6ab2-31c8c8f51e45'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_v[11], 'individual_enterprise', null, 'sericulture', 'Sample sericulture enterprise (demo)', true, 130000, 190000, v_credit[1], (v_today - 124), 'demo', 'demo:743:prj:ent:unit:08'
   where not exists (select 1 from proj.units x where x.id = '520c9c13-35ba-a571-6ab2-31c8c8f51e45'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '093f2447-36a6-ec26-dfca-2c697db62bc0'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '520c9c13-35ba-a571-6ab2-31c8c8f51e45'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 104)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:08:ev:01'
   where not exists (select 1 from proj.events x where x.id = '093f2447-36a6-ec26-dfca-2c697db62bc0'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '2d3005ae-ea19-2edc-0a36-0497688c33a8'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '520c9c13-35ba-a571-6ab2-31c8c8f51e45'::uuid, v_d, 'institution', '60f20bbb-9953-4fb6-565c-ae31231e2f6d'::uuid, 'enterprise_shg', (v_today - 124), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:08:shg'
   where not exists (select 1 from proj.links x where x.id = '2d3005ae-ea19-2edc-0a36-0497688c33a8'::uuid) and exists (select 1 from proj.units y where y.id = '520c9c13-35ba-a571-6ab2-31c8c8f51e45'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select 'b6551374-c5f2-6402-82fc-ffd32046fa3b'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_v[13], 'individual_enterprise', null, 'apiculture', 'Sample apiculture enterprise (demo)', false, 230000, 110000, v_credit[1], (v_today - 132), 'demo', 'demo:743:prj:ent:unit:09'
   where not exists (select 1 from proj.units x where x.id = 'b6551374-c5f2-6402-82fc-ffd32046fa3b'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '20fcbc05-d9ab-12f7-b976-220e64d8c7f5'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, 'b6551374-c5f2-6402-82fc-ffd32046fa3b'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 112)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:09:ev:01'
   where not exists (select 1 from proj.events x where x.id = '20fcbc05-d9ab-12f7-b976-220e64d8c7f5'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '8ef372f5-e907-9624-6287-1b1d0ee15c3e'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, 'b6551374-c5f2-6402-82fc-ffd32046fa3b'::uuid, v_d, 'status_change', 'dropped', 'fund_lapse', 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 92)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:09:ev:02'
   where not exists (select 1 from proj.events x where x.id = '8ef372f5-e907-9624-6287-1b1d0ee15c3e'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '4b4a0e2a-cc3f-37c7-c1b9-c82e6f6d2d50'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, 'b6551374-c5f2-6402-82fc-ffd32046fa3b'::uuid, v_d, 'institution', '4cf6b26a-322a-e5e7-72ea-38011b431a9f'::uuid, 'enterprise_shg', (v_today - 132), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:09:shg'
   where not exists (select 1 from proj.links x where x.id = '4b4a0e2a-cc3f-37c7-c1b9-c82e6f6d2d50'::uuid) and exists (select 1 from proj.units y where y.id = 'b6551374-c5f2-6402-82fc-ffd32046fa3b'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select 'e54badb6-2882-4d1d-625a-ebda2877af9a'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_v[15], 'individual_enterprise', null, 'agriculture', 'Sample agriculture enterprise (demo)', true, 210000, 80000, v_credit[1], (v_today - 140), 'demo', 'demo:743:prj:ent:unit:10'
   where not exists (select 1 from proj.units x where x.id = 'e54badb6-2882-4d1d-625a-ebda2877af9a'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'bbd1e9cc-8540-c6d4-82c3-be8aa4ea2422'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, 'e54badb6-2882-4d1d-625a-ebda2877af9a'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 120)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:10:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'bbd1e9cc-8540-c6d4-82c3-be8aa4ea2422'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '1a0aff21-2a45-6f9b-2dd8-6faa9738239a'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, 'e54badb6-2882-4d1d-625a-ebda2877af9a'::uuid, v_d, 'status_change', 'grounded', null, 'Asset grounded (sample update, awaiting review).', '{}'::jsonb, (((v_today - 2)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:743:prj:ent:unit:10:ev:02'
   where not exists (select 1 from proj.events x where x.id = '1a0aff21-2a45-6f9b-2dd8-6faa9738239a'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '31f3d7b0-ee4f-c374-991f-d1caef303d90'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, 'e54badb6-2882-4d1d-625a-ebda2877af9a'::uuid, v_d, 'institution', 'be2ce42b-7730-253d-18d4-f64b64bdf4f8'::uuid, 'enterprise_shg', (v_today - 140), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:10:shg'
   where not exists (select 1 from proj.links x where x.id = '31f3d7b0-ee4f-c374-991f-d1caef303d90'::uuid) and exists (select 1 from proj.units y where y.id = 'e54badb6-2882-4d1d-625a-ebda2877af9a'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '18afd218-9457-3476-ddd9-8434f3a16857'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_v[17], 'individual_enterprise', null, 'livestock', 'Sample livestock enterprise (demo)', true, 140000, 160000, v_credit[1], (v_today - 148), 'demo', 'demo:743:prj:ent:unit:11'
   where not exists (select 1 from proj.units x where x.id = '18afd218-9457-3476-ddd9-8434f3a16857'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '556611d5-d816-1188-ad0e-4bdae64e07fb'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '18afd218-9457-3476-ddd9-8434f3a16857'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 128)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:11:ev:01'
   where not exists (select 1 from proj.events x where x.id = '556611d5-d816-1188-ad0e-4bdae64e07fb'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '1e9e6338-c3bd-f335-d225-2348d4b966e4'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '18afd218-9457-3476-ddd9-8434f3a16857'::uuid, v_d, 'status_change', 'grounded', null, 'Asset grounded (sample update, awaiting review).', '{}'::jsonb, (((v_today - 2)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'pending', 'demo', 'demo:743:prj:ent:unit:11:ev:02'
   where not exists (select 1 from proj.events x where x.id = '1e9e6338-c3bd-f335-d225-2348d4b966e4'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '1a9cfb8c-35e1-6ba8-150c-47136d514719'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '18afd218-9457-3476-ddd9-8434f3a16857'::uuid, v_d, 'institution', 'aaa3bce4-5dfe-758b-7f96-b48e8dd2f12b'::uuid, 'enterprise_shg', (v_today - 148), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:11:shg'
   where not exists (select 1 from proj.links x where x.id = '1a9cfb8c-35e1-6ba8-150c-47136d514719'::uuid) and exists (select 1 from proj.units y where y.id = '18afd218-9457-3476-ddd9-8434f3a16857'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '21e25572-600f-a997-b0af-d0ecceb6d8c4'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_v[17], 'individual_enterprise', null, 'manufacturing', 'Sample manufacturing enterprise (demo)', false, 110000, 140000, v_credit[1], (v_today - 156), 'demo', 'demo:743:prj:ent:unit:12'
   where not exists (select 1 from proj.units x where x.id = '21e25572-600f-a997-b0af-d0ecceb6d8c4'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'b756b960-4087-9967-f831-d1108d5a0ac0'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '21e25572-600f-a997-b0af-d0ecceb6d8c4'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 136)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:12:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'b756b960-4087-9967-f831-d1108d5a0ac0'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'de36a995-d9e6-5851-3094-54a619a3634b'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '21e25572-600f-a997-b0af-d0ecceb6d8c4'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 111)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:12:ev:02'
   where not exists (select 1 from proj.events x where x.id = 'de36a995-d9e6-5851-3094-54a619a3634b'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '483d4422-948e-2707-b1f8-1d895a9a2047'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '21e25572-600f-a997-b0af-d0ecceb6d8c4'::uuid, v_d, 'institution', '6618cdab-d78a-f899-bf8e-c91c88a239c9'::uuid, 'enterprise_shg', (v_today - 156), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:12:shg'
   where not exists (select 1 from proj.links x where x.id = '483d4422-948e-2707-b1f8-1d895a9a2047'::uuid) and exists (select 1 from proj.units y where y.id = '21e25572-600f-a997-b0af-d0ecceb6d8c4'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '61c4e502-dd59-610a-ee88-e9626d067cad'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_v[19], 'individual_enterprise', null, 'horticulture', 'Sample horticulture enterprise (demo)', true, 50000, 50000, v_credit[1], (v_today - 164), 'demo', 'demo:743:prj:ent:unit:13'
   where not exists (select 1 from proj.units x where x.id = '61c4e502-dd59-610a-ee88-e9626d067cad'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '0126cb6d-7aa9-f627-28b3-49fd74bab8bc'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '61c4e502-dd59-610a-ee88-e9626d067cad'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 144)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:13:ev:01'
   where not exists (select 1 from proj.events x where x.id = '0126cb6d-7aa9-f627-28b3-49fd74bab8bc'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '79c4631a-c7a0-b209-c8e8-fc50f11791c6'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '61c4e502-dd59-610a-ee88-e9626d067cad'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 119)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:13:ev:02'
   where not exists (select 1 from proj.events x where x.id = '79c4631a-c7a0-b209-c8e8-fc50f11791c6'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'ee2d454d-d5b2-be5b-a498-dde59a99a275'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '61c4e502-dd59-610a-ee88-e9626d067cad'::uuid, v_d, 'institution', '540bfad0-54dc-ae61-b3fc-8857e26ab1a5'::uuid, 'enterprise_shg', (v_today - 164), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:13:shg'
   where not exists (select 1 from proj.links x where x.id = 'ee2d454d-d5b2-be5b-a498-dde59a99a275'::uuid) and exists (select 1 from proj.units y where y.id = '61c4e502-dd59-610a-ee88-e9626d067cad'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '49bbc2ae-2b37-e574-ca24-dd42dd11b0a9'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_v[21], 'individual_enterprise', null, 'services', 'Sample services enterprise (demo)', true, 250000, 30000, v_credit[1], (v_today - 172), 'demo', 'demo:743:prj:ent:unit:14'
   where not exists (select 1 from proj.units x where x.id = '49bbc2ae-2b37-e574-ca24-dd42dd11b0a9'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'cbe949e4-ede6-d22d-4f7e-eb3173a41ee6'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '49bbc2ae-2b37-e574-ca24-dd42dd11b0a9'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 152)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:14:ev:01'
   where not exists (select 1 from proj.events x where x.id = 'cbe949e4-ede6-d22d-4f7e-eb3173a41ee6'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '64084574-fd45-3c78-62d5-3fe27338dad3'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '49bbc2ae-2b37-e574-ca24-dd42dd11b0a9'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 127)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:14:ev:02'
   where not exists (select 1 from proj.events x where x.id = '64084574-fd45-3c78-62d5-3fe27338dad3'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'ca05ad3a-67e4-6c4e-61c2-b6e7ee62deb0'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '49bbc2ae-2b37-e574-ca24-dd42dd11b0a9'::uuid, v_d, 'institution', '89a2cef6-d204-97b2-bded-f9766788d406'::uuid, 'enterprise_shg', (v_today - 172), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:14:shg'
   where not exists (select 1 from proj.links x where x.id = 'ca05ad3a-67e4-6c4e-61c2-b6e7ee62deb0'::uuid) and exists (select 1 from proj.units y where y.id = '49bbc2ae-2b37-e574-ca24-dd42dd11b0a9'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '815ff867-298e-eb5a-2d40-326d47ff1e49'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_v[23], 'individual_enterprise', null, 'fisheries', 'Sample fisheries enterprise (demo)', false, 80000, 150000, v_credit[1], (v_today - 180), 'demo', 'demo:743:prj:ent:unit:15'
   where not exists (select 1 from proj.units x where x.id = '815ff867-298e-eb5a-2d40-326d47ff1e49'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '994591ab-5179-6ef7-cf84-765f4575e8e8'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '815ff867-298e-eb5a-2d40-326d47ff1e49'::uuid, v_d, 'status_change', 'credit_sanctioned', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 160)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:15:ev:01'
   where not exists (select 1 from proj.events x where x.id = '994591ab-5179-6ef7-cf84-765f4575e8e8'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select 'ee102beb-57dc-71b7-dc71-284bb1f3183f'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '815ff867-298e-eb5a-2d40-326d47ff1e49'::uuid, v_d, 'status_change', 'grounded', null, 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 135)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:15:ev:02'
   where not exists (select 1 from proj.events x where x.id = 'ee102beb-57dc-71b7-dc71-284bb1f3183f'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select '22251834-c266-d59a-6a23-a17d1edfb677'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '815ff867-298e-eb5a-2d40-326d47ff1e49'::uuid, v_d, 'institution', 'a6513130-a98e-d5ba-777f-a7ee21a0cabd'::uuid, 'enterprise_shg', (v_today - 180), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:15:shg'
   where not exists (select 1 from proj.links x where x.id = '22251834-c266-d59a-6a23-a17d1edfb677'::uuid) and exists (select 1 from proj.units y where y.id = '815ff867-298e-eb5a-2d40-326d47ff1e49'::uuid);
  insert into proj.units (id, project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date, source_system, source_record_id)
  select '1d15937c-8f67-5f0e-c22a-2ca8679d60b3'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_v[23], 'individual_enterprise', null, 'trading', 'Sample trading enterprise (demo)', true, 120000, null, null, (v_today - 188), 'demo', 'demo:743:prj:ent:unit:16'
   where not exists (select 1 from proj.units x where x.id = '1d15937c-8f67-5f0e-c22a-2ca8679d60b3'::uuid) and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);
  insert into proj.events (id, project_id, unit_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at, actor_type, source, review_state, source_system, source_record_id)
  select '5324e6d8-d606-cf7b-b85a-355b33e0ac04'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '1d15937c-8f67-5f0e-c22a-2ca8679d60b3'::uuid, v_d, 'status_change', 'on_hold', 'beneficiary_not_interested', 'Sample data for demonstration.', '{}'::jsonb, (((v_today - 158)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'system', 'portal', 'auto_accepted', 'demo', 'demo:743:prj:ent:unit:16:ev:01'
   where not exists (select 1 from proj.events x where x.id = '5324e6d8-d606-cf7b-b85a-355b33e0ac04'::uuid);
  insert into proj.links (id, project_id, unit_id, district_id, object_type, institution_id, role, valid_from, note, source_system, source_record_id)
  select 'fe41bc50-b747-adfb-91e2-b811db9cea39'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, '1d15937c-8f67-5f0e-c22a-2ca8679d60b3'::uuid, v_d, 'institution', '12b01097-7783-0a7f-b81f-0ee4571fd8c7'::uuid, 'enterprise_shg', (v_today - 188), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:unit:16:shg'
   where not exists (select 1 from proj.links x where x.id = 'fe41bc50-b747-adfb-91e2-b811db9cea39'::uuid) and exists (select 1 from proj.units y where y.id = '1d15937c-8f67-5f0e-c22a-2ca8679d60b3'::uuid);

  -- Assignments: only to people who already hold a current role in the district (looked up; skipped when none).
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '9fda2a79-3d5d-1ce1-702e-4b2af950b62b'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, v_d, v_owner, 'owner', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:743:prj:01:as:owner'
   where not exists (select 1 from proj.assignments x where x.id = '9fda2a79-3d5d-1ce1-702e-4b2af950b62b'::uuid) and v_owner is not null and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '4699eef2-8f5c-f7f2-4ea5-3de9ef3c4656'::uuid, '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, v_d, v_reviewer, 'reviewer', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:743:prj:01:as:reviewer'
   where not exists (select 1 from proj.assignments x where x.id = '4699eef2-8f5c-f7f2-4ea5-3de9ef3c4656'::uuid) and v_reviewer is not null and exists (select 1 from proj.projects y where y.id = '21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select 'f780e90c-2c05-7dc4-233b-31ac6550bfe6'::uuid, 'af781e9b-1c2b-9232-7dfc-31d6f717ed23'::uuid, v_d, v_owner, 'owner', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:743:prj:02:as:owner'
   where not exists (select 1 from proj.assignments x where x.id = 'f780e90c-2c05-7dc4-233b-31ac6550bfe6'::uuid) and v_owner is not null and exists (select 1 from proj.projects y where y.id = 'af781e9b-1c2b-9232-7dfc-31d6f717ed23'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select 'cf11af55-9fdb-2831-5694-745227c06e48'::uuid, 'af781e9b-1c2b-9232-7dfc-31d6f717ed23'::uuid, v_d, v_reviewer, 'reviewer', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:743:prj:02:as:reviewer'
   where not exists (select 1 from proj.assignments x where x.id = 'cf11af55-9fdb-2831-5694-745227c06e48'::uuid) and v_reviewer is not null and exists (select 1 from proj.projects y where y.id = 'af781e9b-1c2b-9232-7dfc-31d6f717ed23'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '1b3e8c3e-1fd3-7832-d87c-7efb55d02308'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, v_d, v_owner, 'owner', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:743:prj:03:as:owner'
   where not exists (select 1 from proj.assignments x where x.id = '1b3e8c3e-1fd3-7832-d87c-7efb55d02308'::uuid) and v_owner is not null and exists (select 1 from proj.projects y where y.id = 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '62810f9e-4f0e-521d-549c-c318acfbbb4e'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, v_d, v_reviewer, 'reviewer', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:743:prj:03:as:reviewer'
   where not exists (select 1 from proj.assignments x where x.id = '62810f9e-4f0e-521d-549c-c318acfbbb4e'::uuid) and v_reviewer is not null and exists (select 1 from proj.projects y where y.id = 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '8f7cfa50-b19f-2322-4279-53c655a1aded'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_owner, 'owner', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:as:owner'
   where not exists (select 1 from proj.assignments x where x.id = '8f7cfa50-b19f-2322-4279-53c655a1aded'::uuid) and v_owner is not null and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);
  insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
  select '086b1ce3-4ae2-bff1-e1cc-a4a12c15cdb7'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid, v_d, v_reviewer, 'reviewer', (v_today - 30), 'Sample data for demonstration', 'demo', 'demo:743:prj:ent:as:reviewer'
   where not exists (select 1 from proj.assignments x where x.id = '086b1ce3-4ae2-bff1-e1cc-a4a12c15cdb7'::uuid) and v_reviewer is not null and exists (select 1 from proj.projects y where y.id = 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid);

  -- Legs and milestones are written by the spine from the template; tag them as demo rows of their demo project.
  update proj.legs l set source_system = 'demo', source_record_id = 'demo:743:leg:' || l.project_id::text || ':' || l.key
   where l.project_id in ('21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, 'af781e9b-1c2b-9232-7dfc-31d6f717ed23'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid) and l.source_system is distinct from 'demo';
  update proj.milestones m set source_system = 'demo', source_record_id = 'demo:743:milestone:' || m.project_id::text || ':' || coalesce(m.unit_id::text, 'project') || ':' || m.code
   where m.project_id in ('21fe5897-4909-86ac-b44f-952d47c5de3a'::uuid, 'af781e9b-1c2b-9232-7dfc-31d6f717ed23'::uuid, 'f46a1ccd-5732-1b3e-da37-b59ecf12dc1e'::uuid, 'c4b380f8-2a43-d9b5-7786-b3e156c405ff'::uuid) and m.source_system is distinct from 'demo';

  -- Produce and buyers: buyers, lots in draft and checked states (none published unless serp.demo_with_public = on), enquiries with matches.
  insert into mkt.buyers (id, district_id, name, buyer_type, place, contact_email, website, notes, source_system, source_record_id)
  select '224333eb-2709-6118-d3e4-61131a5c0321'::uuid, v_d, 'Demo buyer 01 — sample traders', 'trader', 'Sample place (demo)', 'demo.buyer01@example.com', null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:buyer:01'
   where not exists (select 1 from mkt.buyers x where x.id = '224333eb-2709-6118-d3e4-61131a5c0321'::uuid) and not exists (select 1 from mkt.buyers y where y.district_id = v_d and lower(btrim(y.name)) = lower('Demo buyer 01 — sample traders') and y.deleted_at is null);
  insert into mkt.buyers (id, district_id, name, buyer_type, place, contact_email, website, notes, source_system, source_record_id)
  select '3ef702b3-9165-cd18-605f-a3b74ad2abf8'::uuid, v_d, 'Demo buyer 02 — sample processors', 'processor', 'Sample place (demo)', 'demo.buyer02@example.com', null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:buyer:02'
   where not exists (select 1 from mkt.buyers x where x.id = '3ef702b3-9165-cd18-605f-a3b74ad2abf8'::uuid) and not exists (select 1 from mkt.buyers y where y.district_id = v_d and lower(btrim(y.name)) = lower('Demo buyer 02 — sample processors') and y.deleted_at is null);
  insert into mkt.buyers (id, district_id, name, buyer_type, place, contact_email, website, notes, source_system, source_record_id)
  select 'a131e0b9-3802-119e-fbc7-e1555b06632b'::uuid, v_d, 'Demo buyer 03 — sample retail chain', 'retailer', 'Sample place (demo)', 'demo.buyer03@example.com', null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:buyer:03'
   where not exists (select 1 from mkt.buyers x where x.id = 'a131e0b9-3802-119e-fbc7-e1555b06632b'::uuid) and not exists (select 1 from mkt.buyers y where y.district_id = v_d and lower(btrim(y.name)) = lower('Demo buyer 03 — sample retail chain') and y.deleted_at is null);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, trust_level, source_system, source_record_id)
  select '477aaa9d-0285-2f72-3297-be94c85304a2'::uuid, v_d, v_m[1], v_ck[1], v_c[1], case when v_ck[1] = 'service' then null else 'expected' end, case when v_ck[1] <> 'service' and 'expected' = 'expected' then 40 end, case when v_ck[1] <> 'service' and 'expected' = 'expected' then 60 end, case when v_ck[1] <> 'service' and 'expected' = 'stock' then 60 end, case when v_ck[1] = 'service' then 'Sample capacity (demo)' end, 'Demo variety A (sample)', '{1,2,3}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration', 'draft', null, null, 'reported', 'demo', 'demo:743:mkt:lot:01'
   where not exists (select 1 from mkt.lots x where x.id = '477aaa9d-0285-2f72-3297-be94c85304a2'::uuid) and v_c[1] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '86a9d398-7dea-7a85-8d6f-87934702c563'::uuid, '477aaa9d-0285-2f72-3297-be94c85304a2'::uuid, 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:lot:01:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = '86a9d398-7dea-7a85-8d6f-87934702c563'::uuid) and exists (select 1 from mkt.lots y where y.id = '477aaa9d-0285-2f72-3297-be94c85304a2'::uuid);
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select 'a3b03185-1376-3591-dd88-298085c5d7be'::uuid, '477aaa9d-0285-2f72-3297-be94c85304a2'::uuid, 'd530e111-944f-7975-de91-3fb1ea432a5c'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:lot:01:producer:02'
   where not exists (select 1 from mkt.lot_producers x where x.id = 'a3b03185-1376-3591-dd88-298085c5d7be'::uuid) and exists (select 1 from mkt.lots y where y.id = '477aaa9d-0285-2f72-3297-be94c85304a2'::uuid);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, trust_level, source_system, source_record_id)
  select '95935d48-fc48-ddd1-bca5-9aca3e989304'::uuid, v_d, v_m[1], v_ck[2], v_c[2], case when v_ck[2] = 'service' then null else 'stock' end, case when v_ck[2] <> 'service' and 'stock' = 'expected' then 0 end, case when v_ck[2] <> 'service' and 'stock' = 'expected' then 12 end, case when v_ck[2] <> 'service' and 'stock' = 'stock' then 12 end, case when v_ck[2] = 'service' then 'Sample capacity (demo)' end, 'Demo variety B (sample)', '{11,12,1,2}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration', 'draft', now(), 'Sample check (demo)', 'verified', 'demo', 'demo:743:mkt:lot:02'
   where not exists (select 1 from mkt.lots x where x.id = '95935d48-fc48-ddd1-bca5-9aca3e989304'::uuid) and v_c[2] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '01a1733d-d5d3-51f5-240b-3e3c87cab5d7'::uuid, '95935d48-fc48-ddd1-bca5-9aca3e989304'::uuid, '63facfdc-3548-3f50-e79a-ec642a3a599f'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:lot:02:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = '01a1733d-d5d3-51f5-240b-3e3c87cab5d7'::uuid) and exists (select 1 from mkt.lots y where y.id = '95935d48-fc48-ddd1-bca5-9aca3e989304'::uuid);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, trust_level, source_system, source_record_id)
  select '29c48790-c770-fb7d-4910-36af311efe9c'::uuid, v_d, v_m[2], v_ck[3], v_c[3], case when v_ck[3] = 'service' then null else 'expected' end, case when v_ck[3] <> 'service' and 'expected' = 'expected' then 5 end, case when v_ck[3] <> 'service' and 'expected' = 'expected' then 8 end, case when v_ck[3] <> 'service' and 'expected' = 'stock' then 8 end, case when v_ck[3] = 'service' then 'Sample capacity (demo)' end, 'Demo variety C (sample)', '{3,4,5}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration', 'draft', null, null, 'reported', 'demo', 'demo:743:mkt:lot:03'
   where not exists (select 1 from mkt.lots x where x.id = '29c48790-c770-fb7d-4910-36af311efe9c'::uuid) and v_c[3] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '2d6c6ea0-9079-af72-42c9-ee8212a1edfb'::uuid, '29c48790-c770-fb7d-4910-36af311efe9c'::uuid, '711c49e6-18e9-a2d7-ab69-0ba487c3626d'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:lot:03:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = '2d6c6ea0-9079-af72-42c9-ee8212a1edfb'::uuid) and exists (select 1 from mkt.lots y where y.id = '29c48790-c770-fb7d-4910-36af311efe9c'::uuid);
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '519bdc6c-3f82-eb4f-5d21-46538554efa8'::uuid, '29c48790-c770-fb7d-4910-36af311efe9c'::uuid, 'abb38c9c-c988-f652-3e10-f19144365f9d'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:lot:03:producer:02'
   where not exists (select 1 from mkt.lot_producers x where x.id = '519bdc6c-3f82-eb4f-5d21-46538554efa8'::uuid) and exists (select 1 from mkt.lots y where y.id = '29c48790-c770-fb7d-4910-36af311efe9c'::uuid);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, trust_level, source_system, source_record_id)
  select 'a1c15f9f-5832-0da2-0f34-747050ed1bc8'::uuid, v_d, v_m[1], v_ck[1], v_c[1], case when v_ck[1] = 'service' then null else 'stock' end, case when v_ck[1] <> 'service' and 'stock' = 'expected' then 0 end, case when v_ck[1] <> 'service' and 'stock' = 'expected' then 20 end, case when v_ck[1] <> 'service' and 'stock' = 'stock' then 20 end, case when v_ck[1] = 'service' then 'Sample capacity (demo)' end, 'Demo variety D (sample)', '{11,12}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration', 'draft', now(), 'Sample check (demo)', 'verified', 'demo', 'demo:743:mkt:lot:04'
   where not exists (select 1 from mkt.lots x where x.id = 'a1c15f9f-5832-0da2-0f34-747050ed1bc8'::uuid) and v_c[1] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select '937a64c8-d35c-a2cd-67f2-9747140ad9c2'::uuid, 'a1c15f9f-5832-0da2-0f34-747050ed1bc8'::uuid, 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:lot:04:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = '937a64c8-d35c-a2cd-67f2-9747140ad9c2'::uuid) and exists (select 1 from mkt.lots y where y.id = 'a1c15f9f-5832-0da2-0f34-747050ed1bc8'::uuid);
  insert into mkt.lots (id, district_id, geo_unit_id, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, capacity_text, variety, months, season_year, grade, certifications, packing, notes, status, verified_at, check_note, published_at, trust_level, source_system, source_record_id)
  select '6871e8ae-055b-b863-764c-2e3ddd4e06c4'::uuid, v_d, v_m[1], v_ck[2], v_c[2], case when v_ck[2] = 'service' then null else 'stock' end, case when v_ck[2] <> 'service' and 'stock' = 'expected' then 0 end, case when v_ck[2] <> 'service' and 'stock' = 'expected' then 10 end, case when v_ck[2] <> 'service' and 'stock' = 'stock' then 10 end, case when v_ck[2] = 'service' then 'Sample capacity (demo)' end, 'Sample lot (demo)', '{1,2,3,4,5,6,7,8,9,10,11,12}'::smallint[], extract(year from v_today)::smallint, 'Sample grade (demo)', '{}'::text[], 'Sample packing (demo)', 'Sample data for demonstration. Published only because the demo pack was loaded with --with-public.', 'published', now(), 'Sample check (demo)', now(), 'published', 'demo', 'demo:743:mkt:lot:public'
   where not exists (select 1 from mkt.lots x where x.id = '6871e8ae-055b-b863-764c-2e3ddd4e06c4'::uuid) and v_public and v_c[2] is not null;
  insert into mkt.lot_producers (id, lot_id, institution_id, district_id, share_t, note, source_system, source_record_id)
  select 'dc9c09f6-5a68-8c7e-ad84-35593ef54e12'::uuid, '6871e8ae-055b-b863-764c-2e3ddd4e06c4'::uuid, '63facfdc-3548-3f50-e79a-ec642a3a599f'::uuid, v_d, null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:lot:public:producer:01'
   where not exists (select 1 from mkt.lot_producers x where x.id = 'dc9c09f6-5a68-8c7e-ad84-35593ef54e12'::uuid) and exists (select 1 from mkt.lots y where y.id = '6871e8ae-055b-b863-764c-2e3ddd4e06c4'::uuid);
  insert into mkt.enquiries (id, district_id, lot_id, commodity_id, buyer_id, organisation, buyer_type, contact_name, contact_email, channel, received_on, quantity_t, delivery_place, preferred_from, preferred_to, quality_requirements, consent_at, buyer_checked_at, buyer_check_note, stage, introduced_at, notes, source_system, source_record_id)
  select '929db475-2ac8-17ae-b6b0-9ca81126ba84'::uuid, v_d, '477aaa9d-0285-2f72-3297-be94c85304a2'::uuid, (select y.commodity_id from mkt.lots y where y.id = '477aaa9d-0285-2f72-3297-be94c85304a2'::uuid), '224333eb-2709-6118-d3e4-61131a5c0321'::uuid, 'Demo buyer 01 — sample traders', 'trader', 'Sample contact (demo)', 'demo.buyer01@example.com', 'email', (v_today - 5), 20, 'Sample delivery place (demo)', (v_today - -15), (v_today - -60), 'Sample quality requirement (demo)', (((v_today - 5)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), null, null, 'enquiry', null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:enq:01'
   where not exists (select 1 from mkt.enquiries x where x.id = '929db475-2ac8-17ae-b6b0-9ca81126ba84'::uuid) and exists (select 1 from mkt.lots y where y.id = '477aaa9d-0285-2f72-3297-be94c85304a2'::uuid);
  insert into mkt.enquiries (id, district_id, lot_id, commodity_id, buyer_id, organisation, buyer_type, contact_name, contact_email, channel, received_on, quantity_t, delivery_place, preferred_from, preferred_to, quality_requirements, consent_at, buyer_checked_at, buyer_check_note, stage, introduced_at, notes, source_system, source_record_id)
  select '96cebfb1-e52c-a9ce-8362-79f8a86c8d39'::uuid, v_d, '95935d48-fc48-ddd1-bca5-9aca3e989304'::uuid, (select y.commodity_id from mkt.lots y where y.id = '95935d48-fc48-ddd1-bca5-9aca3e989304'::uuid), '3ef702b3-9165-cd18-605f-a3b74ad2abf8'::uuid, 'Demo buyer 02 — sample processors', 'processor', 'Sample contact (demo)', 'demo.buyer02@example.com', 'phone', (v_today - 12), 12, 'Sample delivery place (demo)', (v_today - -15), (v_today - -60), 'Sample quality requirement (demo)', (((v_today - 12)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), (((v_today - 11)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'Sample call-back check (demo)', 'matched', null, 'Sample data for demonstration', 'demo', 'demo:743:mkt:enq:02'
   where not exists (select 1 from mkt.enquiries x where x.id = '96cebfb1-e52c-a9ce-8362-79f8a86c8d39'::uuid) and exists (select 1 from mkt.lots y where y.id = '95935d48-fc48-ddd1-bca5-9aca3e989304'::uuid);
  insert into mkt.lot_matches (id, enquiry_id, lot_id, institution_id, district_id, qty_t, note, source_system, source_record_id)
  select '1ead4eff-9bbf-48c0-d76d-a658e3666efb'::uuid, '96cebfb1-e52c-a9ce-8362-79f8a86c8d39'::uuid, '95935d48-fc48-ddd1-bca5-9aca3e989304'::uuid, '63facfdc-3548-3f50-e79a-ec642a3a599f'::uuid, v_d, 8, 'Sample data for demonstration', 'demo', 'demo:743:mkt:enq:02:match:01'
   where not exists (select 1 from mkt.lot_matches x where x.id = '1ead4eff-9bbf-48c0-d76d-a658e3666efb'::uuid) and exists (select 1 from mkt.enquiries y where y.id = '96cebfb1-e52c-a9ce-8362-79f8a86c8d39'::uuid);
  insert into mkt.lot_matches (id, enquiry_id, lot_id, institution_id, district_id, qty_t, note, source_system, source_record_id)
  select '12b1aa9a-1a9a-93d1-018c-b47ff3aae4cc'::uuid, '96cebfb1-e52c-a9ce-8362-79f8a86c8d39'::uuid, '95935d48-fc48-ddd1-bca5-9aca3e989304'::uuid, '30f8c7b5-a805-b72f-ace1-e9f6ba30e0a0'::uuid, v_d, 4, 'Sample data for demonstration', 'demo', 'demo:743:mkt:enq:02:match:02'
   where not exists (select 1 from mkt.lot_matches x where x.id = '12b1aa9a-1a9a-93d1-018c-b47ff3aae4cc'::uuid) and exists (select 1 from mkt.enquiries y where y.id = '96cebfb1-e52c-a9ce-8362-79f8a86c8d39'::uuid);
  insert into mkt.enquiries (id, district_id, lot_id, commodity_id, buyer_id, organisation, buyer_type, contact_name, contact_email, channel, received_on, quantity_t, delivery_place, preferred_from, preferred_to, quality_requirements, consent_at, buyer_checked_at, buyer_check_note, stage, introduced_at, notes, source_system, source_record_id)
  select 'dcdfbfb2-a9d9-10d6-779a-9aae115d80a7'::uuid, v_d, 'a1c15f9f-5832-0da2-0f34-747050ed1bc8'::uuid, (select y.commodity_id from mkt.lots y where y.id = 'a1c15f9f-5832-0da2-0f34-747050ed1bc8'::uuid), 'a131e0b9-3802-119e-fbc7-e1555b06632b'::uuid, 'Demo buyer 03 — sample retail chain', 'retailer', 'Sample contact (demo)', 'demo.buyer03@example.com', 'letter', (v_today - 20), 15, 'Sample delivery place (demo)', (v_today - -15), (v_today - -60), 'Sample quality requirement (demo)', (((v_today - 20)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), (((v_today - 19)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'Sample call-back check (demo)', 'introduced', (((v_today - 17)::timestamp + interval '11 hours') at time zone 'Asia/Kolkata'), 'Sample data for demonstration', 'demo', 'demo:743:mkt:enq:03'
   where not exists (select 1 from mkt.enquiries x where x.id = 'dcdfbfb2-a9d9-10d6-779a-9aae115d80a7'::uuid) and exists (select 1 from mkt.lots y where y.id = 'a1c15f9f-5832-0da2-0f34-747050ed1bc8'::uuid);
  insert into mkt.lot_matches (id, enquiry_id, lot_id, institution_id, district_id, qty_t, note, source_system, source_record_id)
  select '3dba3a38-e668-bb1e-c2a6-6e452a56ca99'::uuid, 'dcdfbfb2-a9d9-10d6-779a-9aae115d80a7'::uuid, 'a1c15f9f-5832-0da2-0f34-747050ed1bc8'::uuid, 'b625abbf-f2c5-4446-5657-e75b79d3f07e'::uuid, v_d, 15, 'Sample data for demonstration', 'demo', 'demo:743:mkt:enq:03:match:01'
   where not exists (select 1 from mkt.lot_matches x where x.id = '3dba3a38-e668-bb1e-c2a6-6e452a56ca99'::uuid) and exists (select 1 from mkt.enquiries y where y.id = 'dcdfbfb2-a9d9-10d6-779a-9aae115d80a7'::uuid);

  -- Data Exchange: one committed demo batch (SHG register) in the history. Its rows point at demo SHGs with target_row_version -1,

  -- so the import rollback refuses it ("records changed"); the demo pack is removed with remove.sql, not by rollback.
  insert into exchange.import_batches (id, district_id, template_code, external_system, file_name, file_kind, file_sha256, file_bytes, sheet_name, headers, mapping, status, row_count, counts, source_system, source_record_id)
  select 'be0154de-f260-c4e8-5249-9f1de719868b'::uuid, v_d, 'inst.shg', 'district_register', 'demo-sample-shg-register-743.csv', 'csv', '27e6706fca85a0d9512d27ed8acf4d9d0b6a4ab058c471ce75e783995337fbd0', 1024, null, '["SHG code","SHG name","Village","Members","Members as of"]'::jsonb, '{"official_code":"SHG code","name_en":"SHG name","village":"Village","members_count":"Members","members_as_of":"Members as of"}'::jsonb, 'uploaded', 6, '{}'::jsonb, 'demo', 'demo:743:exchange:batch:01'
   where not exists (select 1 from exchange.import_batches x where x.id = 'be0154de-f260-c4e8-5249-9f1de719868b'::uuid) and exists (select 1 from exchange.templates t where t.code = 'inst.shg' and t.record_status = 'active') and exists (select 1 from exchange.external_systems s where s.code = 'district_register' and s.record_status = 'active');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '6308e607-c321-82bf-0dc5-e143ad3684f5'::uuid, 'be0154de-f260-c4e8-5249-9f1de719868b'::uuid, v_d, v_v[1], 1, '{"SHG code":"DEMO-743-SHG-001","SHG name":"Demo SHG 001 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-743-SHG-001","name_en":"Demo SHG 001 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', 'd1f963ec-99e6-c0d1-1ae7-8b91238279db'::uuid, -1, 'demo', 'demo:743:exchange:batch:01:row:001'
   where not exists (select 1 from exchange.import_rows x where x.id = '6308e607-c321-82bf-0dc5-e143ad3684f5'::uuid) and exists (select 1 from exchange.import_batches y where y.id = 'be0154de-f260-c4e8-5249-9f1de719868b'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select 'e3c02119-2ab7-287b-88aa-452138539945'::uuid, 'be0154de-f260-c4e8-5249-9f1de719868b'::uuid, v_d, v_v[1], 2, '{"SHG code":"DEMO-743-SHG-002","SHG name":"Demo SHG 002 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-743-SHG-002","name_en":"Demo SHG 002 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', 'a5fa84f6-d98e-d7d4-5ae0-479dc67cb9f7'::uuid, -1, 'demo', 'demo:743:exchange:batch:01:row:002'
   where not exists (select 1 from exchange.import_rows x where x.id = 'e3c02119-2ab7-287b-88aa-452138539945'::uuid) and exists (select 1 from exchange.import_batches y where y.id = 'be0154de-f260-c4e8-5249-9f1de719868b'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select 'faa578cf-5004-ec30-ca72-b0a8512ba4f4'::uuid, 'be0154de-f260-c4e8-5249-9f1de719868b'::uuid, v_d, v_v[1], 3, '{"SHG code":"DEMO-743-SHG-003","SHG name":"Demo SHG 003 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-743-SHG-003","name_en":"Demo SHG 003 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', 'd530e111-944f-7975-de91-3fb1ea432a5c'::uuid, -1, 'demo', 'demo:743:exchange:batch:01:row:003'
   where not exists (select 1 from exchange.import_rows x where x.id = 'faa578cf-5004-ec30-ca72-b0a8512ba4f4'::uuid) and exists (select 1 from exchange.import_batches y where y.id = 'be0154de-f260-c4e8-5249-9f1de719868b'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select 'ba1f2556-63b7-612a-b86c-18ac87612158'::uuid, 'be0154de-f260-c4e8-5249-9f1de719868b'::uuid, v_d, v_v[1], 4, '{"SHG code":"DEMO-743-SHG-004","SHG name":"Demo SHG 004 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-743-SHG-004","name_en":"Demo SHG 004 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', '4366eb7c-e45a-6533-eeac-03ee03fa3d9d'::uuid, -1, 'demo', 'demo:743:exchange:batch:01:row:004'
   where not exists (select 1 from exchange.import_rows x where x.id = 'ba1f2556-63b7-612a-b86c-18ac87612158'::uuid) and exists (select 1 from exchange.import_batches y where y.id = 'be0154de-f260-c4e8-5249-9f1de719868b'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '3042f6fe-add3-b444-7d46-ae1b4a10a7d6'::uuid, 'be0154de-f260-c4e8-5249-9f1de719868b'::uuid, v_d, v_v[3], 5, '{"SHG code":"DEMO-743-SHG-005","SHG name":"Demo SHG 005 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-743-SHG-005","name_en":"Demo SHG 005 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', '96345ff0-11f5-bcf5-b556-5831c75cd807'::uuid, -1, 'demo', 'demo:743:exchange:batch:01:row:005'
   where not exists (select 1 from exchange.import_rows x where x.id = '3042f6fe-add3-b444-7d46-ae1b4a10a7d6'::uuid) and exists (select 1 from exchange.import_batches y where y.id = 'be0154de-f260-c4e8-5249-9f1de719868b'::uuid and y.status = 'uploaded');
  insert into exchange.import_rows (id, batch_id, district_id, geo_unit_id, row_no, raw, mapped, errors, match_kind, action, committed_action, target_id, target_row_version, source_system, source_record_id)
  select '40a92ea1-5297-3722-c9bf-6f252c939c97'::uuid, 'be0154de-f260-c4e8-5249-9f1de719868b'::uuid, v_d, v_v[3], 6, '{"SHG code":"DEMO-743-SHG-006","SHG name":"Demo SHG 006 (sample)","Village":"Sample village (demo)","Members":"12","Members as of":"sample"}'::jsonb, '{"official_code":"DEMO-743-SHG-006","name_en":"Demo SHG 006 (sample)","members_count":"12"}'::jsonb, '[]'::jsonb, 'none', 'insert', 'inserted', '711c49e6-18e9-a2d7-ab69-0ba487c3626d'::uuid, -1, 'demo', 'demo:743:exchange:batch:01:row:006'
   where not exists (select 1 from exchange.import_rows x where x.id = '40a92ea1-5297-3722-c9bf-6f252c939c97'::uuid) and exists (select 1 from exchange.import_batches y where y.id = 'be0154de-f260-c4e8-5249-9f1de719868b'::uuid and y.status = 'uploaded');
  update exchange.import_batches set status = 'validated', counts = '{"insert": 6}'::jsonb where id = 'be0154de-f260-c4e8-5249-9f1de719868b'::uuid and status = 'uploaded';
  update exchange.import_batches set status = 'committed', counts = '{"insert": 6, "inserted": 6, "updated": 0, "skipped": 0}'::jsonb where id = 'be0154de-f260-c4e8-5249-9f1de719868b'::uuid and status = 'validated';

  -- Schemes: enable demo programmes for the district (only where no row exists; tagged in settings) and set FY targets.
  insert into proj.programme_districts (district_id, programme_id, status, note_en, settings)
  select v_d, p.id, 'enabled', 'Enabled by the demo data pack (sample)', jsonb_build_object('demo_source_record_id', 'demo:743:scheme:' || p.code)
    from proj.programmes p
   where p.id = any (v_prog || v_credit)
     and not exists (select 1 from proj.programme_districts y where y.district_id = v_d and y.programme_id = p.id);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '5ca1c41d-c46e-132a-4fa0-22b508e0ee33'::uuid, v_d, null, v_prog[1], v_fy, null, 360, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:743:target:01:district'
   where not exists (select 1 from proj.targets x where x.id = '5ca1c41d-c46e-132a-4fa0-22b508e0ee33'::uuid) and v_prog[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[1] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'bcecd7b0-bae8-9654-5438-627dcfbe51ba'::uuid, v_d, v_m[1], v_prog[1], v_fy, null, 90, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:743:target:01:mandal:1'
   where not exists (select 1 from proj.targets x where x.id = 'bcecd7b0-bae8-9654-5438-627dcfbe51ba'::uuid) and v_prog[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[1] and y.geo_unit_id = v_m[1] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '42e27f5f-93b6-1dbc-5a00-08b0e4f08d8d'::uuid, v_d, v_m[2], v_prog[1], v_fy, null, 90, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:743:target:01:mandal:2'
   where not exists (select 1 from proj.targets x where x.id = '42e27f5f-93b6-1dbc-5a00-08b0e4f08d8d'::uuid) and v_prog[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[1] and y.geo_unit_id = v_m[2] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'cc033338-276c-8214-5642-fd32d2285029'::uuid, v_d, v_m[3], v_prog[1], v_fy, null, 90, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:743:target:01:mandal:3'
   where not exists (select 1 from proj.targets x where x.id = 'cc033338-276c-8214-5642-fd32d2285029'::uuid) and v_prog[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[1] and y.geo_unit_id = v_m[3] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '31ae18f1-3398-e1da-a952-419476758b98'::uuid, v_d, v_m[4], v_prog[1], v_fy, null, 90, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:743:target:01:mandal:4'
   where not exists (select 1 from proj.targets x where x.id = '31ae18f1-3398-e1da-a952-419476758b98'::uuid) and v_prog[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[1] and y.geo_unit_id = v_m[4] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'cea3028c-0fc8-73d9-0a23-a50b16ffc4a2'::uuid, v_d, null, v_prog[2], v_fy, null, 380, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:743:target:02:district'
   where not exists (select 1 from proj.targets x where x.id = 'cea3028c-0fc8-73d9-0a23-a50b16ffc4a2'::uuid) and v_prog[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[2] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'fcda4dfa-2e37-dc61-66bd-2eeb5bb6ba25'::uuid, v_d, v_m[1], v_prog[2], v_fy, null, 95, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:743:target:02:mandal:1'
   where not exists (select 1 from proj.targets x where x.id = 'fcda4dfa-2e37-dc61-66bd-2eeb5bb6ba25'::uuid) and v_prog[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[2] and y.geo_unit_id = v_m[1] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '8bf63284-0472-2755-8eb3-55a8bd108cb2'::uuid, v_d, v_m[2], v_prog[2], v_fy, null, 95, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:743:target:02:mandal:2'
   where not exists (select 1 from proj.targets x where x.id = '8bf63284-0472-2755-8eb3-55a8bd108cb2'::uuid) and v_prog[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[2] and y.geo_unit_id = v_m[2] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'cf64cde2-c177-a37e-e616-e1412bf04e63'::uuid, v_d, v_m[3], v_prog[2], v_fy, null, 95, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:743:target:02:mandal:3'
   where not exists (select 1 from proj.targets x where x.id = 'cf64cde2-c177-a37e-e616-e1412bf04e63'::uuid) and v_prog[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[2] and y.geo_unit_id = v_m[3] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'b9d6ddc5-8514-4201-a0a9-076d211a36e9'::uuid, v_d, v_m[4], v_prog[2], v_fy, null, 95, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:743:target:02:mandal:4'
   where not exists (select 1 from proj.targets x where x.id = 'b9d6ddc5-8514-4201-a0a9-076d211a36e9'::uuid) and v_prog[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[2] and y.geo_unit_id = v_m[4] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'fc3bd7f4-f21c-ff76-6dc8-d4194c6d6e69'::uuid, v_d, null, v_prog[3], v_fy, null, 200, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:743:target:03:district'
   where not exists (select 1 from proj.targets x where x.id = 'fc3bd7f4-f21c-ff76-6dc8-d4194c6d6e69'::uuid) and v_prog[3] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[3] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '8d4eb795-c761-a354-7b52-82100916044b'::uuid, v_d, null, v_prog[4], v_fy, null, 560, 'count', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:743:target:04:district'
   where not exists (select 1 from proj.targets x where x.id = '8d4eb795-c761-a354-7b52-82100916044b'::uuid) and v_prog[4] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_prog[4] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select '4711bca3-63a2-5241-bd5f-b8e69477b253'::uuid, v_d, null, v_credit[1], v_fy, null, 12.6, 'inr_crore', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'verified', now(), 'demo', 'demo:743:target:05:district'
   where not exists (select 1 from proj.targets x where x.id = '4711bca3-63a2-5241-bd5f-b8e69477b253'::uuid) and v_credit[1] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_credit[1] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);
  insert into proj.targets (id, district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en, source_note_te, trust_level, verified_at, source_system, source_record_id)
  select 'd6acc1cc-6466-42f1-118d-08bffe36dc9c'::uuid, v_d, null, v_credit[2], v_fy, null, 15.95, 'inr_crore', 'Demo target — sample data for demonstration, not an official target.', 'డెమో లక్ష్యం — ప్రదర్శన కోసం నమూనా డేటా', 'reported', null, 'demo', 'demo:743:target:06:district'
   where not exists (select 1 from proj.targets x where x.id = 'd6acc1cc-6466-42f1-118d-08bffe36dc9c'::uuid) and v_credit[2] is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = v_credit[2] and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null);

  -- Dashboard: only for a district WITHOUT reference figures, one reported "Demo" figure per indicator key the dashboards use

  -- (every key that has a figure for the state or another district, plus every indicator without breakdown). Counts that the

  -- Institution Registry can give are the demo register counts; the rest are fictional values derived from the key.
  if not v_has_ref then
    insert into proj.aggregate_reports (district_id, indicator_code, programme_id, sector_code, value, target_value, achieved_value, unit,
                                        as_of, period_label, captured_on, source_note_en, source_note_te, trust_level, verified_at,
                                        source_system, source_record_id)
    select v_d, k.code, k.programme_id, k.sector_code,
           case when k.shape = 'value' then k.v end,
           case when k.shape = 'pair' then k.t end,
           case when k.shape = 'pair' then k.a end,
           k.unit, v_today - 3, 'FY ' || v_fy || ' (demo)', v_today,
           'Demo figure — sample data for demonstration, not an official figure.', 'డెమో సంఖ్య — ప్రదర్శన కోసం నమూనా డేటా, అధికారిక సంఖ్య కాదు.',
           case when k.h % 3 = 0 then 'verified'::core.trust_level else 'reported'::core.trust_level end,
           case when k.h % 3 = 0 then now() end,
           'demo', k.src
      from (
        select x.*, 'demo:743:figure:' || x.code || ':' || coalesce(pr.code, '-') || ':' || coalesce(x.sector_code, '-') as src,
               case
                 when x.unit = 'percent' then (40 + x.h % 55)::numeric
                 when x.unit = 'inr_crore' then round((50 + x.h % 2000) / 100.0, 2)
                 when x.reg is not null then x.reg
                 else (20 + x.h % 480)::numeric
               end as v,
               case when x.unit = 'percent' then (60 + x.h % 40)::numeric
                    when x.unit = 'inr_crore' then round((200 + x.h % 2000) / 100.0, 2)
                    else (100 + x.h % 900)::numeric end as t,
               case when x.unit = 'percent' then round((60 + x.h % 40) * (40 + x.h % 55) / 100.0)
                    when x.unit = 'inr_crore' then round((200 + x.h % 2000) / 100.0 * (40 + x.h % 55) / 100.0, 2)
                    else round((100 + x.h % 900) * (40 + x.h % 55) / 100.0) end as a
          from (
            select i.code, i.unit, i.shape, kk.programme_id, kk.sector_code,
                   abs(hashtext('743:' || i.code || ':' || coalesce((select p2.code from proj.programmes p2 where p2.id = kk.programme_id), '-') || ':' || coalesce(kk.sector_code, '-'))::bigint) as h,
                   case
                     when exists (select 1 from inst.institution_types t where t.count_indicator_code = i.code)
                       then (select count(*)::numeric from inst.institutions s join inst.institution_types t on t.code = s.type_code
                              where s.district_id = v_d and s.source_system = 'demo' and s.status = 'active' and t.count_indicator_code = i.code)
                     when exists (select 1 from inst.institution_types t where t.members_indicator_code = i.code)
                       then (select coalesce(sum(sd.members_count), 0)::numeric from inst.shg_details sd join inst.institutions s on s.id = sd.institution_id
                              where s.district_id = v_d and s.source_system = 'demo' and s.status = 'active')
                   end as reg
              from (
                select r.indicator_code, r.programme_id, r.sector_code
                  from proj.aggregate_reports r
                 where r.geo_unit_id is null and r.deleted_at is null and r.record_status = 'active' and r.source_system <> 'demo'
                union
                select i2.code, null::uuid, null::text from config.indicators i2 where i2.dimension = 'none'
              ) kk
              join config.indicators i on i.code = kk.indicator_code and i.deleted_at is null and i.record_status = 'active'
             where (i.dimension = 'programme') = (kk.programme_id is not null)
               and (i.dimension = 'sector') = (kk.sector_code is not null)
          ) x
          left join proj.programmes pr on pr.id = x.programme_id
      ) k
     where not exists (select 1 from proj.aggregate_reports y where y.source_system = 'demo' and y.source_record_id = k.src);
  end if;

  -- The portal shows the demo banner for this district while this setting is true.
  insert into core.settings (key, district_id, value, description)
  values ('demo.data.present', v_d, 'true'::jsonb, 'Demo data pack loaded for this district (sample data for demonstration; removed with supabase/demo/remove.sql).')
  on conflict on constraint settings_key_district_uniq do update set value = 'true'::jsonb, deleted_at = null
   where core.settings.value is distinct from 'true'::jsonb or core.settings.deleted_at is not null;

  raise notice 'demo: loaded for district % (LGD 743)', v_dcode;
end
$demo$;
