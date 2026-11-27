-- Project spine slice 1 (DATABASE_DESIGN §14.1.2; ADR-17): structure, configuration (canonical statuses, delay reasons,
-- versioned templates), and the RLS matrix role x own/other district x action for projects, legs and units through the
-- portal.proj_* functions: who may create, who sees what (APM: district-wide projects and own mandal; units by place),
-- the read model protected from direct writes, codes, legs and milestones from the template, district fields.
-- No district, mandal or role literal: pilots and units come from configuration (tests.setup_cast); template codes are
-- the seeded configuration under test.
begin;
select no_plan();
select tests.setup_cast();

select tests.create_user('dc_a');     select tests.assign('dc_a', 'district_coordinator', tests.id('A'), tests.id('M1'));
select tests.create_user('ma_a');     select tests.assign('ma_a', 'module_admin', tests.id('A'));
select tests.create_user('dpm_b');    select tests.assign('dpm_b', 'dpm', tests.id('B'));
select tests.create_user('apm2_a');   select tests.assign('apm2_a', 'apm', tests.id('A'), tests.id('M2'));
select tests.create_user('anchor_a'); select tests.assign('anchor_a', 'ifc_anchor', tests.id('A'), tests.id('M1'));

create or replace function tests.pj_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.pj_today()
returns date language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Kolkata')::date $$;
create or replace function tests.pj_type(p_code text)
returns uuid language sql stable security definer set search_path = ''
as $$ select id from proj.project_types where code = p_code and status = 'published' order by version desc limit 1 $$;
create or replace function tests.pj_row(p_id uuid)
returns proj.projects language sql stable security definer set search_path = ''
as $$ select * from proj.projects where id = p_id $$;
create or replace function tests.pj_unit_row(p_id uuid)
returns proj.units language sql stable security definer set search_path = ''
as $$ select * from proj.units where id = p_id $$;

-- Security invoker wrappers: they run as the role under test.
create or replace function tests.pj_save(p_district uuid, p_id uuid, p_name text, p_geo uuid, p_type text default 'generic.facility_project',
                                         p_rv integer default null, p_details jsonb default '{}'::jsonb, p_start date default null)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.proj_save_project(tests.pj_dcode(p_district), p_id, p_rv, tests.pj_type(p_type), null, p_name, null,
        p_geo, null, 'Letter 1', tests.pj_today() - 20, coalesce(p_start, tests.pj_today() - 20), 4000000, p_details, null) $$;
create or replace function tests.pj_unit(p_district uuid, p_project uuid, p_kind text, p_label text, p_geo uuid,
                                         p_sector text default null, p_shg uuid default null)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.proj_save_unit(tests.pj_dcode(p_district), null, null, p_project, p_kind, p_label, p_geo, p_sector,
        'Activity', null, true, 50000, 40000, null, null, p_shg) $$;
create or replace function tests.pj_count(p_district uuid)
returns bigint language sql stable set search_path = ''
as $$ select count(*) from portal.proj_projects(tests.pj_dcode(p_district), null) $$;
create or replace function tests.pj_units(p_district uuid, p_project uuid)
returns bigint language sql stable set search_path = ''
as $$ select count(*) from portal.proj_units(tests.pj_dcode(p_district), p_project, null, null) $$;
create or replace function tests.pj_inst(p_district uuid, p_type text, p_unit uuid, p_name text)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.inst_save(tests.pj_dcode(p_district), null, null, p_type, p_unit, null, p_name, null, null,
                                            'active', null, null) $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== structure =================================================================================
select has_table('proj', t, format('proj.%s exists', t))
  from unnest(array['canonical_statuses', 'delay_reasons', 'project_types', 'projects', 'legs', 'units', 'events', 'milestones',
                    'assignments', 'links']) t;
select is((select count(*) from pg_policies where schemaname = 'proj'
            and tablename in ('canonical_statuses', 'delay_reasons', 'project_types', 'projects', 'legs', 'units', 'events',
                              'milestones', 'assignments', 'links')), 30::bigint, 'select, insert and update policy on each of the ten spine tables');
select is((select count(*) from information_schema.columns where table_schema = 'proj'
            and column_name ~ '(phone|mobile|aadhaar|aadhar|bank|account_no|ifsc|member_name|person_name)'), 0::bigint,
  'no phone, Aadhaar, bank or member-name column in proj');
select ok(exists (select 1 from pg_constraint where conname = 'units_owner_member_blocked'), 'the owner-member column is blocked by a check (#100)');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'portal' and p.proname like 'proj\_%'),
  20::bigint, 'twenty portal.proj_* functions');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'proj\_%' and p.prosecdef), 0::bigint, 'every portal.proj_* function is SECURITY INVOKER');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'proj\_%' and has_function_privilege('anon', p.oid, 'execute')),
  0::bigint, 'anon cannot call any portal.proj_* function');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'proj\_%' and not has_function_privilege('authenticated', p.oid, 'execute')),
  0::bigint, 'signed-in users can call every portal.proj_* function (RLS decides)');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where (n.nspname = 'proj' or (n.nspname = 'portal' and p.proname like 'proj\_%'))
              and not coalesce(p.proconfig, '{}') @> array['search_path=""']), 0::bigint, 'every proj function pins search_path');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'proj' and p.prosecdef and p.proname in ('check_details', 'district_id', 'mandal_of', 'unit_achievement_values')),
  0::bigint,
  'the read helpers and the achievement function are security invoker (RLS applies)');
select ok(not has_function_privilege('anon', 'proj.unit_achievement_values(uuid)', 'execute'), 'anon cannot read unit achievement');
select is((select count(*) from iam.permissions where code like 'proj.project.%' or code like 'proj.unit.%' or code like 'proj.event.%'),
  8::bigint, 'eight project-spine permission codes are seeded');
select ok(exists (select 1 from core.modules where key = 'projects'), 'module projects is registered');
select is((select count(*) from information_schema.role_table_grants where table_schema = 'proj' and grantee in ('anon', 'authenticated')
            and privilege_type in ('DELETE', 'TRUNCATE')), 0::bigint, 'no delete or truncate grant on proj tables');

-- ===== configuration ============================================================================
select is((select count(*) from proj.canonical_statuses where deleted_at is null), 10::bigint, 'ten canonical statuses (CORE_FOUNDATION §3)');
select is((select array_agg(code order by sort_order) from proj.canonical_statuses where reason_required), array['on_hold', 'cancelled'],
  'on hold and cancelled need a reason');
select ok((select count(*) from proj.delay_reasons where deleted_at is null) >= 4, 'delay reasons are seeded');
select is((select count(*) from proj.project_types where district_id is null and status = 'published'), 2::bigint, 'two published state templates');
select is((select array_agg(s.code order by s.ord) from proj.project_types t, proj.stage_list(t.template, 'unit') s
            where t.id = tests.pj_type('ent.women_entrepreneurs')),
  array['identified', 'credit_sanctioned', 'grounded', 'on_hold', 'dropped'], 'women entrepreneurs: SERP''s stages plus hold and dropped');
select is((select array_agg(s.code) from proj.project_types t, proj.stage_list(t.template, 'unit') s
            where t.id = tests.pj_type('ent.women_entrepreneurs') and s.achieves), array['grounded'], 'only Grounded counts as achievement');
select is((select array_agg(s.seq order by s.ord) from proj.project_types t, proj.stage_list(t.template, 'unit') s
            where t.id = tests.pj_type('ent.women_entrepreneurs')), array[1, 2, 3, null, null]::integer[], 'exception stages have no sequence');
select is((select template #> '{unit,kinds}' from proj.project_types where id = tests.pj_type('ent.women_entrepreneurs')),
  '["individual_enterprise"]'::jsonb, 'its units are individual enterprises');
select ok((select 'proj_enterprise_shg' = any (link_roles) from inst.institution_types where code = 'shg'),
  'SHGs may be linked as the SHG of an enterprise (configuration)');
select ok((select 'proj_beneficiary' = any (link_roles) from inst.institution_types where code = 'fpo'), 'FPOs may be linked as beneficiaries');
select ok((select 'chc_manager' = any (link_roles) from inst.institution_types where code = 'fpo'), 'existing link roles are kept');

select tests.authenticate_as('dpm_a');
select is((select count(*) from portal.proj_types(tests.pj_dcode(tests.id('A')))), 2::bigint, 'DPM A: both templates offered');
select ok((select enterprise_pipeline from portal.proj_types(tests.pj_dcode(tests.id('A'))) where code = 'ent.women_entrepreneurs'),
  'the entrepreneur template is flagged as a pipeline (from its unit kinds, not a code)');
select is(jsonb_array_length(portal.proj_vocab() -> 'canonical'), 10, 'vocabulary: canonical statuses');
select throws_ok($$insert into proj.project_types (code, version, name_en, status, template) values ('x.y', 1, 'X', 'draft',
  '{"legs": [{"key": "a", "name_en": "A", "lead": true}], "project_stages": [{"code": "s", "name_en": "S", "canonical": "sanctioned"}]}')$$,
  '42501', null, 'DPM: cannot write templates (Super Admin only)');

select tests.authenticate_as('super');
select throws_ok($$insert into proj.project_types (code, version, name_en, status, template) values ('test.bad', 1, 'Bad', 'draft',
  '{"legs": [{"key": "a", "name_en": "A", "lead": true}, {"key": "b", "name_en": "B", "lead": true}], "project_stages": [{"code": "s", "name_en": "S", "canonical": "sanctioned"}]}')$$,
  '22023', 'template: exactly one leg is the lead', 'a template needs exactly one lead leg');
select throws_ok($$insert into proj.project_types (code, version, name_en, status, template) values ('test.bad', 1, 'Bad', 'draft',
  '{"legs": [{"key": "a", "name_en": "A", "lead": true}], "project_stages": [{"code": "s", "name_en": "S", "canonical": "nowhere"}]}')$$,
  '22023', null, 'every stage maps to a known canonical status');
select throws_ok($$insert into proj.project_types (code, version, name_en, status, template) values ('test.bad', 1, 'Bad', 'draft',
  '{"legs": [{"key": "a", "name_en": "A", "lead": true}], "project_stages": [{"code": "h", "name_en": "H", "canonical": "on_hold"}]}')$$,
  '22023', null, 'the first stage cannot be an exception');
select throws_ok($$insert into proj.project_types (code, version, name_en, status, template) values ('test.bad', 1, 'Bad', 'draft',
  '{"legs": [{"key": "a", "name_en": "A", "lead": true}], "project_stages": [{"code": "s", "name_en": "S", "canonical": "sanctioned"}],
    "milestones": [{"code": "m", "name_en": "M", "applies_to": "project", "stage": "nope"}]}')$$,
  '22023', null, 'a milestone names a stage of its level');
select throws_ok($$insert into proj.project_types (code, version, name_en, status, template) values ('test.bad', 1, 'Bad', 'draft',
  '{"legs": [{"key": "a", "name_en": "A", "lead": true}], "project_stages": [{"code": "s", "name_en": "S", "canonical": "sanctioned"}],
    "unit": {"kinds": ["individual_enterprise"], "label": "required"}}')$$,
  '22023', null, 'individual enterprises carry no label');
select throws_ok($$update proj.project_types set name_en = 'Renamed' where id = tests.pj_type('generic.facility_project')$$,
  '42501', null, 'a published version is immutable');
select lives_ok($$insert into proj.project_types (code, version, district_id, name_en, status, template) values ('test.district_only', 1,
  tests.id('B'), 'B only', 'published', '{"legs": [{"key": "a", "name_en": "A", "lead": true}], "project_stages": [{"code": "s", "name_en": "S", "canonical": "sanctioned"}]}')$$,
  'Super Admin: publishes a district template of B');
select lives_ok($$insert into proj.project_types (code, version, name_en, status, template) values ('test.draft', 1, 'Draft', 'draft',
  '{"legs": [{"key": "a", "name_en": "A", "lead": true}], "project_stages": [{"code": "s", "name_en": "S", "canonical": "sanctioned"}]}')$$,
  'Super Admin: keeps a draft');
select tests.remember('T_DRAFT', (select id from proj.project_types where code = 'test.draft'));
select tests.authenticate_as('dpm_a');
select is((select count(*) from portal.proj_types(tests.pj_dcode(tests.id('A')))), 2::bigint, 'DPM A: drafts and templates of B are not offered');
select tests.authenticate_as('dpm_b');
select is((select count(*) from portal.proj_types(tests.pj_dcode(tests.id('B')))), 3::bigint, 'DPM B: the B template is offered too');

-- ===== who may create a project ==================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('P_DIST', tests.pj_save(tests.id('A'), null, 'District project', tests.id('DA')));
select tests.remember('P_M1', tests.pj_save(tests.id('A'), null, 'Mandal one project', tests.id('M1')));
select tests.remember('P_M2', tests.pj_save(tests.id('A'), null, 'Mandal two project', tests.id('M2')));
select tests.remember('P_ENT', tests.pj_save(tests.id('A'), null, 'Entrepreneurs A', tests.id('DA'), 'ent.women_entrepreneurs'));
select matches((tests.pj_row(tests.id('P_DIST'))).code, '^PRJ-[0-9]+-[0-9]{4}-0001$', 'the first project of the year gets 0001');
select ok((tests.pj_row(tests.id('P_M1'))).code like (select 'PRJ-' || lgd_code || '-%' from core.districts where id = tests.id('A')),
  'the code carries the district''s LGD code');
select is((tests.pj_row(tests.id('P_M2'))).code, regexp_replace((tests.pj_row(tests.id('P_DIST'))).code, '0001$', '0003'), 'codes run on per district');
select is((tests.pj_row(tests.id('P_DIST'))).stage_code, 'sanctioned', 'a new project starts at the first stage of its template');
select is((tests.pj_row(tests.id('P_DIST'))).canonical_status, 'sanctioned', 'with that stage''s canonical status');
select is((tests.pj_row(tests.id('P_ENT'))).stage_code, 'open', 'an entrepreneur pipeline project is Open');
select is((select count(*) from portal.proj_legs(tests.pj_dcode(tests.id('A')), tests.id('P_DIST'))), 1::bigint, 'one leg from the template');
select is((select status from portal.proj_legs(tests.pj_dcode(tests.id('A')), tests.id('P_DIST'))), 'active', 'the first leg is active');
select ok((select is_lead from portal.proj_legs(tests.pj_dcode(tests.id('A')), tests.id('P_DIST'))), 'and it is the lead');
select is((select array_agg(code order by seq) from portal.proj_milestones(tests.pj_dcode(tests.id('A')), tests.id('P_DIST'), null)),
  array['dpr_approved', 'funds_released', 'grounded'], 'project milestones from the template');
select is((select planned_on from portal.proj_milestones(tests.pj_dcode(tests.id('A')), tests.id('P_DIST'), null) where code = 'grounded'),
  tests.pj_today() - 20 + 90, 'planned date = start date + SLA days');
select is((select state from portal.proj_milestones(tests.pj_dcode(tests.id('A')), tests.id('P_DIST'), null) where code = 'dpr_approved'),
  'overdue', 'an unreached milestone past its planned date is overdue');
select throws_ok($$select tests.pj_save(tests.id('B'), null, 'Other district', tests.id('MB1'))$$, '42501', null, 'DPM A: cannot create in B');
select throws_ok($$select tests.pj_save(tests.id('A'), null, 'Foreign place', tests.id('MB1'))$$, '22023', null, 'DPM A: a place of another district is refused');
select throws_ok($$select saved_id from portal.proj_save_project(tests.pj_dcode(tests.id('A')), null, null, tests.id('T_DRAFT'), null, 'Draft type',
  null, tests.id('M1'), null, null, null, tests.pj_today(), null, '{}', null)$$, '22023', null, 'a draft template cannot be used');
select throws_ok($$select tests.pj_save(tests.id('A'), null, 'B template', tests.id('M1'), 'test.district_only')$$, '22023', null,
  'a template of another district cannot be used');
select throws_ok($$select tests.pj_save(tests.id('A'), null, 'Bad field', tests.id('M1'), 'generic.facility_project', null, '{"unknown_field": 1}')$$,
  '22023', null, 'an unknown district field is refused');
select throws_ok($$select tests.pj_save(tests.id('A'), null, 'Bad kind', tests.id('M1'), 'generic.facility_project', null, '{"capacity_mt_per_day": "ten"}')$$,
  '22023', null, 'a field value of the wrong kind is refused');
select lives_ok($$select tests.pj_save(tests.id('A'), null, 'Good fields', tests.id('M1'), 'generic.facility_project', null,
  '{"capacity_mt_per_day": 10, "gramanidhi_proposal_id": "GN-1"}')$$, 'district fields of the template are kept');
select throws_ok($$select saved_id from portal.proj_save_project(tests.pj_dcode(tests.id('A')), null, null, tests.pj_type('generic.facility_project'),
  null, 'Future sanction', null, tests.id('M1'), null, null, tests.pj_today() + 2, tests.pj_today(), null, '{}', null)$$, '22023', null,
  'a sanction date in the future is refused');

select tests.authenticate_as('ma_a');
select lives_ok($$select tests.pj_save(tests.id('A'), null, 'Module admin project', tests.id('M1'))$$, 'Module Admin A: creates a project');
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.pj_save(tests.id('A'), null, 'PD project', tests.id('M1'))$$, '42501', null, 'PD A: cannot create a project');
select tests.authenticate_as('apm_a');
select throws_ok($$select tests.pj_save(tests.id('A'), null, 'APM project', tests.id('M1'))$$, '42501', null, 'APM A: cannot create a project');
select tests.authenticate_as('da_a');
select throws_ok($$select tests.pj_save(tests.id('A'), null, 'DA project', tests.id('M1'))$$, '42501', null, 'District Admin A: cannot create a project');
select tests.authenticate_as('state');
select throws_ok($$select tests.pj_save(tests.id('A'), null, 'State project', tests.id('M1'))$$, '42501', null, 'State Admin: cannot create a project');
select tests.authenticate_as('crp_a');
select throws_ok($$select tests.pj_save(tests.id('A'), null, 'CRP project', tests.id('V1'))$$, '42501', null, 'CRP A: cannot create a project');
select tests.authenticate_as('super');
select lives_ok($$select tests.remember('P_B', tests.pj_save(tests.id('B'), null, 'Super project in B', tests.id('MB1')))$$, 'Super Admin: creates in B');
select matches((tests.pj_row(tests.id('P_B'))).code, '^PRJ-[0-9]+-[0-9]{4}-0001$', 'B numbers its own projects');

-- ===== who sees what =============================================================================
select tests.authenticate_as('dpm_a');
select is(tests.pj_count(tests.id('A')), 6::bigint, 'DPM A: every project of A');
select tests.authenticate_as('pd_a');
select is(tests.pj_count(tests.id('A')), 6::bigint, 'PD A: every project of A');
select is(tests.pj_count(tests.id('B')), 0::bigint, 'PD A: no project of B');
select is(portal.proj_overview(tests.pj_dcode(tests.id('B'))), null, 'PD A: no overview of B');
select tests.authenticate_as('da_a');
select is(tests.pj_count(tests.id('A')), 6::bigint, 'District Admin A: reads every project of A');
select tests.authenticate_as('state');
select is(tests.pj_count(tests.id('A')), 6::bigint, 'State Admin: reads A');
select is(tests.pj_count(tests.id('B')), 1::bigint, 'State Admin: reads B');
select tests.authenticate_as('apm_a');
select is((select array_agg(name_en order by name_en) from portal.proj_projects(tests.pj_dcode(tests.id('A')), null)),
  array['District project', 'Entrepreneurs A', 'Good fields', 'Mandal one project', 'Module admin project'],
  'APM A: district-wide projects and those of own mandal, not of M2');
select tests.authenticate_as('crp_a');
select is(tests.pj_count(tests.id('A')), 5::bigint, 'CRP A (village): district-wide projects and those of the mandal above');
select tests.authenticate_as('apm2_a');
select ok(not exists (select 1 from portal.proj_projects(tests.pj_dcode(tests.id('A')), null) where name_en = 'Mandal one project'),
  'APM of M2: not the project of M1');
select tests.authenticate_as('partner_a');
select is(tests.pj_count(tests.id('A')), 0::bigint, 'partner: sees no project');
select tests.authenticate_as('ce_a');
select is(tests.pj_count(tests.id('A')), 0::bigint, 'public website editor: sees no project');
select tests.authenticate_as('da_b');
select is(tests.pj_count(tests.id('A')), 0::bigint, 'District Admin B: sees no project of A');
select tests.authenticate_as('ended_a');
select is(tests.pj_count(tests.id('A')), 0::bigint, 'ended assignment: sees nothing');

-- ===== who may change a project; the read model ==================================================
select tests.authenticate_as('dpm_a');
select lives_ok($$select tests.pj_save(tests.id('A'), tests.id('P_M1'), 'Mandal one project (renamed)', tests.id('M1'), 'generic.facility_project',
  (tests.pj_row(tests.id('P_M1'))).row_version)$$, 'DPM A: changes a project');
select throws_ok($$select tests.pj_save(tests.id('A'), tests.id('P_M1'), 'Stale', tests.id('M1'), 'generic.facility_project', 1)$$,
  '40001', null, 'a stale row version is refused');
select throws_ok($$update proj.projects set stage_code = 'works' where id = tests.id('P_M1')$$, '42501', null,
  'the stage cannot be written directly');
select throws_ok($$update proj.projects set trust_level = 'verified' where id = tests.id('P_M1')$$, '42501', null,
  'the trust level cannot be written directly');
select throws_ok($$insert into proj.legs (project_id, district_id, seq, key, name_en) values (tests.id('P_M1'), tests.id('A'), 2, 'extra', 'Extra')$$,
  '42501', null, 'legs come only from the template');
select throws_ok($$insert into proj.milestones (project_id, district_id, code, name_en, stage_code, seq) values (tests.id('P_M1'), tests.id('A'), 'x', 'X', 'works', 9)$$,
  '42501', null, 'milestones come only from the template');
select throws_ok($$update proj.milestones set planned_on = planned_on + 30 where project_id = tests.id('P_M1')$$, '42501', null,
  'a planned date cannot be moved');
select throws_ok($$update proj.projects set project_type_id = tests.pj_type('ent.women_entrepreneurs') where id = tests.id('P_M1')$$, '42501', null,
  'the pinned template is fixed');
select tests.authenticate_as('apm_a');
select throws_ok($$select tests.pj_save(tests.id('A'), tests.id('P_M1'), 'APM rename', tests.id('M1'))$$, '42501', null,
  'APM A: cannot change a project (no proj.project.update)');
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.pj_save(tests.id('A'), tests.id('P_M1'), 'PD rename', tests.id('M1'))$$, '42501', null, 'PD A: cannot change a project');
select tests.authenticate_as('dpm_b');
select throws_ok($$select tests.pj_save(tests.id('A'), tests.id('P_M1'), 'Cross', tests.id('M1'))$$, '42501', null, 'DPM B: cannot change a project of A');

-- ===== units: who may add and see ================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('SHG_V1', tests.pj_inst(tests.id('A'), 'shg', tests.id('V1'), 'Test SHG one'));
select tests.remember('SHG_V2', tests.pj_inst(tests.id('A'), 'shg', tests.id('V2'), 'Test SHG two'));
select tests.remember('VO_V1', tests.pj_inst(tests.id('A'), 'vo', tests.id('V1'), 'Test VO one'));
select tests.remember('U_SITE', tests.pj_unit(tests.id('A'), tests.id('P_DIST'), 'facility', 'Site 1', tests.id('V1')));
select matches((tests.pj_unit_row(tests.id('U_SITE'))).code, '^UNT-[0-9]+-[0-9]{4}-000001$', 'the first unit of the year gets 000001');
select is((tests.pj_unit_row(tests.id('U_SITE'))).stage_code, 'planned', 'a unit starts at the first unit stage');
select is((select count(*) from portal.proj_milestones(tests.pj_dcode(tests.id('A')), tests.id('P_DIST'), tests.id('U_SITE'))), 1::bigint,
  'unit milestones from the template');
select ok((tests.pj_unit_row(tests.id('U_SITE'))).leg_id is not null, 'the unit is on the lead leg');
select throws_ok($$select tests.pj_unit(tests.id('A'), tests.id('P_DIST'), 'facility', null, tests.id('V1'))$$, '22023', null,
  'this template needs a label');
select throws_ok($$select tests.pj_unit(tests.id('A'), tests.id('P_DIST'), 'individual_enterprise', null, tests.id('V1'), null, tests.id('SHG_V1'))$$,
  '22023', null, 'a kind the template does not allow is refused');
select throws_ok($$select tests.pj_unit(tests.id('A'), tests.id('P_M1'), 'facility', 'Outside', tests.id('V2'))$$, '23514', null,
  'a unit lies inside its project''s place');
select throws_ok($$select tests.pj_unit(tests.id('A'), tests.id('P_DIST'), 'facility', 'District unit', tests.id('DA'))$$, '22023', null,
  'a unit is in a mandal or village');
select throws_ok($$update proj.units set stage_code = 'grounded' where id = tests.id('U_SITE')$$, '42501', null,
  'a unit''s stage cannot be written directly');
select throws_ok($$update proj.units set unit_kind = 'asset' where id = tests.id('U_SITE')$$, '42501', null, 'the kind of a unit is fixed');

select tests.remember('E_V1', tests.pj_unit(tests.id('A'), tests.id('P_ENT'), 'individual_enterprise', 'A name must not stay', tests.id('V1'),
  'livestock', tests.id('SHG_V1')));
select is((tests.pj_unit_row(tests.id('E_V1'))).label, null, 'an individual enterprise keeps no label (no names)');
select is((tests.pj_unit_row(tests.id('E_V1'))).stage_code, 'identified', 'an entrepreneur starts as Identified');
select is((select shg_name_en from portal.proj_units(tests.pj_dcode(tests.id('A')), null, tests.id('E_V1'), null)), 'Test SHG one',
  'the enterprise''s SHG is linked');
select is((select sector_group from portal.proj_units(tests.pj_dcode(tests.id('A')), null, tests.id('E_V1'), null)), 'farm',
  'the sector''s group comes from the template');
select throws_ok($$select tests.pj_unit(tests.id('A'), tests.id('P_ENT'), 'individual_enterprise', null, tests.id('V1'), 'livestock', null)$$,
  '22023', null, 'an individual enterprise needs its SHG');
select throws_ok($$select tests.pj_unit(tests.id('A'), tests.id('P_ENT'), 'individual_enterprise', null, tests.id('V1'), null, tests.id('SHG_V1'))$$,
  '22023', null, 'the sector is required for an entrepreneur');
select throws_ok($$select tests.pj_unit(tests.id('A'), tests.id('P_ENT'), 'individual_enterprise', null, tests.id('V1'), 'space_travel', tests.id('SHG_V1'))$$,
  '22023', null, 'a sector outside the template is refused');
select throws_ok($$select tests.pj_unit(tests.id('A'), tests.id('P_ENT'), 'individual_enterprise', null, tests.id('V1'), 'trading', tests.id('VO_V1'))$$,
  '23514', null, 'a VO cannot be an enterprise''s SHG (type link role from configuration)');
select throws_ok($$insert into proj.units (project_id, district_id, geo_unit_id, unit_kind, start_date, sector_code, owner_member_id)
  values (tests.id('P_ENT'), tests.id('A'), tests.id('V1'), 'individual_enterprise', tests.pj_today(), 'trading', gen_random_uuid())$$,
  '23514', null, 'no member can be named on a unit (blocked until the DPDP review)');

select tests.authenticate_as('apm_a');
select lives_ok($$select tests.remember('E_APM', tests.pj_unit(tests.id('A'), tests.id('P_ENT'), 'individual_enterprise', null, tests.id('V1'),
  'trading', tests.id('SHG_V1')))$$, 'APM A: adds an entrepreneur of own mandal to a district-wide pipeline');
select throws_ok($$select tests.pj_unit(tests.id('A'), tests.id('P_ENT'), 'individual_enterprise', null, tests.id('V2'), 'trading', tests.id('SHG_V2'))$$,
  '22023', null, 'APM A: not in another mandal (the place is not in scope)');
select tests.authenticate_as('crp_a');
select lives_ok($$select tests.pj_unit(tests.id('A'), tests.id('P_ENT'), 'individual_enterprise', null, tests.id('V1'), 'services', tests.id('SHG_V1'))$$,
  'CRP A: adds an entrepreneur in own village');
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.pj_unit(tests.id('A'), tests.id('P_ENT'), 'individual_enterprise', null, tests.id('V1'), 'trading', tests.id('SHG_V1'))$$,
  '42501', null, 'PD A: cannot add a unit');
select tests.authenticate_as('dpm_a');
select tests.remember('E_V2', tests.pj_unit(tests.id('A'), tests.id('P_ENT'), 'individual_enterprise', null, tests.id('V2'), 'manufacturing', tests.id('SHG_V2')));
select is(tests.pj_units(tests.id('A'), tests.id('P_ENT')), 4::bigint, 'DPM A: every entrepreneur of the pipeline');
select tests.authenticate_as('apm_a');
select is(tests.pj_units(tests.id('A'), tests.id('P_ENT')), 3::bigint, 'APM A: the entrepreneurs of own mandal only');
select tests.authenticate_as('crp_a');
select is(tests.pj_units(tests.id('A'), tests.id('P_ENT')), 3::bigint, 'CRP A: the entrepreneurs of own village only');
select tests.authenticate_as('anchor_a');
select is(tests.pj_units(tests.id('A'), tests.id('P_ENT')), 3::bigint, 'IFC Anchor A: reads the units of own mandal');
select tests.authenticate_as('pd_a');
select is(tests.pj_units(tests.id('A'), tests.id('P_ENT')), 4::bigint, 'PD A: every unit');
select tests.authenticate_as('state');
select is(tests.pj_units(tests.id('A'), tests.id('P_ENT')), 4::bigint, 'State Admin: reads the units of A');
select tests.authenticate_as('partner_a');
select is(tests.pj_units(tests.id('A'), tests.id('P_ENT')), 0::bigint, 'partner: no unit');
select tests.authenticate_as('dpm_b');
select is(tests.pj_units(tests.id('A'), tests.id('P_ENT')), 0::bigint, 'DPM B: no unit of A');
select throws_ok($$select tests.pj_unit(tests.id('A'), tests.id('P_ENT'), 'individual_enterprise', null, tests.id('V1'), 'trading', tests.id('SHG_V1'))$$,
  '42501', null, 'DPM B: cannot add to a project of A');

-- A change of the SHG ends the old link and keeps it as history.
select tests.authenticate_as('dpm_a');
select lives_ok($$select saved_id from portal.proj_save_unit(tests.pj_dcode(tests.id('A')), tests.id('E_V1'), null, tests.id('P_ENT'), null, null,
  tests.id('V1'), 'livestock', 'Dairy', null, false, 60000, 45000, null, null, tests.id('SHG_V2'))$$, 'DPM A: changes an entrepreneur''s SHG');
select is((select shg_name_en from portal.proj_units(tests.pj_dcode(tests.id('A')), null, tests.id('E_V1'), null)), 'Test SHG two', 'the new SHG is current');
select is((select count(*) from portal.proj_links(tests.pj_dcode(tests.id('A')), tests.id('P_ENT'), tests.id('E_V1'))), 2::bigint,
  'both links are kept (history)');
select is((select count(*) from portal.proj_links(tests.pj_dcode(tests.id('A')), tests.id('P_ENT'), tests.id('E_V1')) where is_current), 1::bigint,
  'one is current');

-- A moved project may not leave its units outside.
select throws_ok($$select tests.pj_save(tests.id('A'), tests.id('P_DIST'), 'District project', tests.id('M2'), 'generic.facility_project',
  (tests.pj_row(tests.id('P_DIST'))).row_version)$$, '23514', null, 'a project cannot move away from its units');

select * from finish();
rollback;
