-- Module: identity configuration · designation vocabulary (DATABASE_DESIGN §7.3; OPEN_DECISIONS #11, #209).
-- Staff designations of the DRDA-Velugu offices as CONFIGURATION (CLAUDE.md principle 4): code, names, office, the level
-- the post works at, and the permission role template suggested as the default when a person holding the designation
-- is invited (a suggestion only: access always comes from iam.user_assignments, never from a designation; principle 3).
-- Seeded from the DRDA-Velugu Vizianagaram district staff organogram of 26-11-2026 (designations only, no names).
-- Platform table (no district): members read, the Super Admin writes. Insert-if-missing, so a Super Admin edit is never
-- reverted. Additive only.

create table config.designations (
  code                 text primary key check (code ~ '^[a-z][a-z0-9_]*$' and length(code) <= 60),
  name_en              text not null check (length(btrim(name_en)) between 1 and 160),
  name_te              text check (name_te is null or length(name_te) <= 200),
  short_en             text check (short_en is null or length(short_en) <= 40),
  office               text not null check (office in ('leadership', 'velugu_hq', 'drda_office', 'field')),
  work_level           text not null check (work_level in ('district', 'cluster', 'mandal', 'village')),
  description_en       text check (description_en is null or length(description_en) <= 500),
  suggested_role_key   text check (suggested_role_key is null or suggested_role_key ~ '^[a-z][a-z0-9_]*$'),
  suggestion_status    text not null default 'to_confirm' check (suggestion_status in ('to_confirm', 'confirmed')),
  source_note_en       text check (source_note_en is null or length(source_note_en) <= 500),
  sort_order           integer not null default 100,
  record_status        text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system        text not null default 'platform',
  source_record_id     text,
  created_at           timestamptz not null default now(),
  created_by           uuid references auth.users (id) on delete set null,
  updated_at           timestamptz not null default now(),
  updated_by           uuid references auth.users (id) on delete set null,
  row_version          integer not null default 1,
  deleted_at           timestamptz
);

comment on table config.designations is 'Staff designation vocabulary of the DRDA-Velugu offices (DATABASE_DESIGN §7.3): names, office, working level and the role template suggested by default when a holder is invited. Configuration, not access: permissions come only from iam.user_assignments (CLAUDE.md principle 3). Platform table; members read, the Super Admin writes.';
comment on column config.designations.code is 'Stable designation code (e.g. project_director, dpm_non_farm).';
comment on column config.designations.name_en is 'Designation in English, as in the DRDA organogram (abbreviations expanded).';
comment on column config.designations.name_te is 'Designation in Telugu (working translation pending native-speaker review); null = the English name is shown.';
comment on column config.designations.short_en is 'Short form used in DRDA documents (e.g. DPM LH Farm).';
comment on column config.designations.office is 'leadership (Collector, PD, APD) | velugu_hq (Velugu district headquarters) | drda_office (DRDA establishment) | field (cluster, mandal and village staff).';
comment on column config.designations.work_level is 'Level the post works at: district | cluster (a group of mandals) | mandal | village.';
comment on column config.designations.description_en is 'What the post covers, where the organogram says it (e.g. a cluster of 5 to 9 villages).';
comment on column config.designations.suggested_role_key is 'Key of the state role template (iam.roles.key with district_id null) offered by default when a holder is invited; null = no portal role suggested. A suggestion only. No foreign key: roles are seed data loaded after the migrations; pgTAP checks every key against the seeded templates.';
comment on column config.designations.suggestion_status is 'to_confirm (proposed by the platform team, OPEN_DECISIONS #209) | confirmed (by the platform owner).';
comment on column config.designations.source_note_en is 'Where the designation comes from (document and date).';
comment on column config.designations.sort_order is 'Display order (organogram order: leadership, headquarters, DRDA office, field).';
comment on column config.designations.record_status is 'active | inactive (not offered for new invitations) | merged | deleted.';
comment on column config.designations.source_system is 'Origin of the row: platform (this migration) unless added in the portal.';
comment on column config.designations.source_record_id is 'Id in the source, when imported.';
comment on column config.designations.created_at is 'When the row was created.';
comment on column config.designations.created_by is 'auth.users id that created the row; null for migrations and system processes.';
comment on column config.designations.updated_at is 'When the row was last changed.';
comment on column config.designations.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column config.designations.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column config.designations.deleted_at is 'Soft-delete time; designations are retired by record_status, not deleted.';

create unique index designations_source_idx on config.designations (source_system, source_record_id) where source_record_id is not null;
create index designations_order_idx on config.designations (office, sort_order);

create trigger designations_20_housekeeping before insert or update on config.designations for each row execute function core.tg_row_housekeeping();
create trigger designations_90_audit after insert or update or delete on config.designations for each row execute function audit.tg_row_change('code', '', '');

alter table config.designations enable row level security;
create policy designations_select on config.designations for select to authenticated using (authz.is_member());
create policy designations_insert on config.designations for insert to authenticated with check (authz.has_full_control());
create policy designations_update on config.designations for update to authenticated
  using (authz.has_full_control()) with check (authz.has_full_control());

grant select, insert, update on config.designations to authenticated;
grant all on config.designations to service_role;

-- ---------------------------------------------------------------------------------------------
-- Seed: the DRDA-Velugu Vizianagaram district staff organogram (26-11-2026). Telugu: working translations.
-- Suggested role templates are proposals to confirm (OPEN_DECISIONS #209).
-- ---------------------------------------------------------------------------------------------
insert into config.designations (code, sort_order, office, work_level, name_en, short_en, name_te, description_en, suggested_role_key, source_note_en)
select v.code, v.sort_order, v.office, v.work_level, v.name_en, v.short_en, v.name_te, v.description_en, v.role,
       'DRDA-Velugu Vizianagaram, district level staff organogram (submission of 26-11-2026)'
  from (values
    ('collector_executive_chairman', 10, 'leadership', 'district', 'District Collector & Executive Chairman, DRDA', 'Collector', 'జిల్లా కలెక్టర్ & కార్యనిర్వాహక చైర్మన్, డీఆర్‌డీఏ', null, 'viewer'),
    ('project_director', 20, 'leadership', 'district', 'Project Director, DRDA', 'PD', 'ప్రాజెక్ట్ డైరెక్టర్, డీఆర్‌డీఏ', null, 'project_director'),
    ('additional_project_director', 30, 'leadership', 'district', 'Additional Project Director', 'APD', 'అదనపు ప్రాజెక్ట్ డైరెక్టర్', null, 'dpm'),
    ('dpm_livelihoods_farm', 40, 'velugu_hq', 'district', 'District Project Manager, Livelihoods (Farm)', 'DPM LH Farm', 'జిల్లా ప్రాజెక్ట్ మేనేజర్, జీవనోపాధులు (వ్యవసాయం)', null, 'dpm'),
    ('dpm_hr_finance', 50, 'velugu_hq', 'district', 'District Project Manager, HR & Finance', 'DPM HR & Fin', 'జిల్లా ప్రాజెక్ట్ మేనేజర్, మానవ వనరులు & ఆర్థికం', null, 'dpm'),
    ('dpm_non_farm', 60, 'velugu_hq', 'district', 'District Project Manager, Non-Farm', 'DPM Non-Farm', 'జిల్లా ప్రాజెక్ట్ మేనేజర్, వ్యవసాయేతర జీవనోపాధులు', null, 'dpm'),
    ('dpm_bank_linkage_cbo_finance', 70, 'velugu_hq', 'district', 'District Project Manager, Bank Linkage & CBO Finance', 'DPM BL & CBO Fin', 'జిల్లా ప్రాజెక్ట్ మేనేజర్, బ్యాంక్ లింకేజీ & సీబీఓ ఆర్థికం', null, 'dpm'),
    ('dpm_institution_building', 80, 'velugu_hq', 'district', 'District Project Manager, Institution Building', 'DPM IB', 'జిల్లా ప్రాజెక్ట్ మేనేజర్, సంస్థాగత నిర్మాణం', null, 'dpm'),
    ('dpm_pensions_human_development', 90, 'velugu_hq', 'district', 'District Project Manager, Pensions & Human Development', 'DPM Pensions & HD', 'జిల్లా ప్రాజెక్ట్ మేనేజర్, పెన్షన్లు & మానవాభివృద్ధి', null, 'dpm'),
    ('agm_sthreenidhi', 100, 'velugu_hq', 'district', 'Assistant General Manager, Sthreenidhi', 'AGM Sthreenidhi', 'అసిస్టెంట్ జనరల్ మేనేజర్, స్త్రీనిధి', null, 'module_admin'),
    ('apm_farm_hq', 110, 'velugu_hq', 'district', 'Assistant Project Manager, Farm (district office)', 'APM Farm', 'అసిస్టెంట్ ప్రాజెక్ట్ మేనేజర్, వ్యవసాయం (జిల్లా కార్యాలయం)', null, 'district_coordinator'),
    ('apm_institution_building_hq', 120, 'velugu_hq', 'district', 'Assistant Project Manager, Institution Building (district office)', 'APM IB', 'అసిస్టెంట్ ప్రాజెక్ట్ మేనేజర్, సంస్థాగత నిర్మాణం (జిల్లా కార్యాలయం)', null, 'district_coordinator'),
    ('apm_non_farm_hq', 130, 'velugu_hq', 'district', 'Assistant Project Manager, Non-Farm (district office)', 'APM Non-Farm', 'అసిస్టెంట్ ప్రాజెక్ట్ మేనేజర్, వ్యవసాయేతర (జిల్లా కార్యాలయం)', null, 'district_coordinator'),
    ('apm_human_development_hq', 140, 'velugu_hq', 'district', 'Assistant Project Manager, Human Development (district office)', 'APM HD', 'అసిస్టెంట్ ప్రాజెక్ట్ మేనేజర్, మానవాభివృద్ధి (జిల్లా కార్యాలయం)', null, 'district_coordinator'),
    ('apm_cbo_finance_hq', 150, 'velugu_hq', 'district', 'Assistant Project Manager, CBO Finance (district office)', 'APM CBO Fin', 'అసిస్టెంట్ ప్రాజెక్ట్ మేనేజర్, సీబీఓ ఆర్థికం (జిల్లా కార్యాలయం)', null, 'district_coordinator'),
    ('apm_hr_finance_hq', 160, 'velugu_hq', 'district', 'Assistant Project Manager, HR & Finance (district office)', 'APM HR & Fin', 'అసిస్టెంట్ ప్రాజెక్ట్ మేనేజర్, మానవ వనరులు & ఆర్థికం (జిల్లా కార్యాలయం)', null, 'district_coordinator'),
    ('administrative_assistant', 170, 'velugu_hq', 'district', 'Administrative Assistant', null, 'పరిపాలనా సహాయకులు', null, 'viewer'),
    ('office_assistant', 180, 'velugu_hq', 'district', 'Office Assistant', null, 'కార్యాలయ సహాయకులు', null, 'viewer'),
    ('apo_pensions', 190, 'drda_office', 'district', 'Assistant Project Officer, Pensions', 'APO Pensions', 'అసిస్టెంట్ ప్రాజెక్ట్ ఆఫీసర్, పెన్షన్లు', null, 'district_coordinator'),
    ('superintendent', 200, 'drda_office', 'district', 'Superintendent', null, 'సూపరింటెండెంట్', null, 'viewer'),
    ('senior_assistant', 210, 'drda_office', 'district', 'Senior Assistant', 'Sr. Assistant', 'సీనియర్ అసిస్టెంట్', null, 'viewer'),
    ('junior_assistant', 220, 'drda_office', 'district', 'Junior Assistant', 'Jr. Assistant', 'జూనియర్ అసిస్టెంట్', null, 'viewer'),
    ('record_assistant', 230, 'drda_office', 'district', 'Record Assistant', null, 'రికార్డ్ అసిస్టెంట్', null, 'viewer'),
    ('office_subordinate', 240, 'drda_office', 'district', 'Office Subordinate', null, 'ఆఫీస్ సబార్డినేట్', null, null),
    ('apm_svep', 250, 'field', 'cluster', 'Assistant Project Manager, SVEP (Start-up Village Entrepreneurship Programme)', 'APM SVEP', 'అసిస్టెంట్ ప్రాజెక్ట్ మేనేజర్, SVEP (స్టార్టప్ విలేజ్ ఎంటర్‌ప్రెన్యూర్‌షిప్ ప్రోగ్రాం)', null, 'apm'),
    ('apm_cc_legal_compliance', 260, 'field', 'cluster', 'Assistant Project Manager / Cluster Coordinator, Legal Compliance', 'APM / CC LC', 'అసిస్టెంట్ ప్రాజెక్ట్ మేనేజర్ / క్లస్టర్ కోఆర్డినేటర్, చట్టపరమైన అనుసరణ', null, 'apm'),
    ('apm_cc_sthreenidhi_manager', 270, 'field', 'cluster', 'Assistant Project Manager / Cluster Coordinator, Sthreenidhi Manager', 'APM / CC Sthreenidhi', 'అసిస్టెంట్ ప్రాజెక్ట్ మేనేజర్ / క్లస్టర్ కోఆర్డినేటర్, స్త్రీనిధి మేనేజర్', null, 'apm'),
    ('apm_ms_coordination', 280, 'field', 'mandal', 'Assistant Project Manager (Mandal Samakhya coordination)', 'APM (MS)', 'అసిస్టెంట్ ప్రాజెక్ట్ మేనేజర్ (మండల సమాఖ్య సమన్వయం)', 'One per mandal.', 'apm'),
    ('apm_fpo', 290, 'field', 'mandal', 'Assistant Project Manager, Farmer Producer Organisations', 'APM FPO', 'అసిస్టెంట్ ప్రాజెక్ట్ మేనేజర్, రైతు ఉత్పత్తిదారుల సంస్థలు', null, 'apm'),
    ('cluster_coordinator', 300, 'field', 'mandal', 'Cluster Coordinator', 'CC', 'క్లస్టర్ కోఆర్డినేటర్', 'Covers a cluster of 5 to 9 villages / VOs within a mandal.', 'crp'),
    ('voa', 310, 'field', 'village', 'Village Organisation Assistant', 'VOA', 'గ్రామ సమాఖ్య సహాయకులు (VOA)', 'Works under the administrative control of the Village Organisation.', 'crp')
  ) as v(code, sort_order, office, work_level, name_en, short_en, name_te, description_en, role)
on conflict (code) do nothing;
