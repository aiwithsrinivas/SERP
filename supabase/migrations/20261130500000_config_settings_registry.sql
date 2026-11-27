-- Module: platform-control · Settings registry, delegable capabilities, designation confirmation
-- (DATABASE_DESIGN §7.1, §7.2, §7.3; ADR-11; OPEN_DECISIONS #300-#319).
--
-- 1. config.setting_definitions: one row per core.settings key, as DATA (CLAUDE.md principle 4): the module that owns it,
--    the value type and its allowed values or range, te + en label and help, whether a district may have its own value and
--    which permission (plus the delegated capability settings.write:<key>) a non-Super-Admin needs to write that district
--    value. Nothing in code says which role may edit a setting.
-- 2. core.setting_value_problem + a validation trigger on core.settings: every write is checked against its definition
--    (the "database check function" of §7.1); keys without a definition are not checked (as before).
-- 3. authz.can_write_setting is replaced (same signature): platform rows stay with the Super Admin; a district row needs
--    the definition's district permission in that district AND an allow for settings.write:<key> in core.delegation_policies;
--    definitions marked not editable in the portal (demo.data.present, auth.signin.backoff) are written by nobody through
--    RLS (the demo pack and seeds write as the database owner). Keys without a definition: Super Admin only (unchanged).
-- 4. config.delegable_capabilities: the catalogue of delegable powers (code, te + en name) so the Delegation screen can
--    list and add them from data. settings.write:<key> capabilities are derived from config.setting_definitions.
-- 5. config.designations: who confirmed the suggested role template and when (OPEN_DECISIONS #209); the update policy also
--    admits holders of config.designation.manage with the delegated designation.confirm (State Admin when delegated).
-- Additive only (expand): new tables, new columns, a new trigger, a replaced function and a widened policy; no drop.

-- ---------------------------------------------------------------------------------------------
-- 1. Settings definitions
-- ---------------------------------------------------------------------------------------------
create table config.setting_definitions (
  key                 text primary key check (key ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'),
  module_key          text not null check (module_key ~ '^[a-z][a-z0-9-]*$'),
  value_type          text not null check (value_type in ('boolean', 'integer', 'number', 'text', 'enum', 'url', 'phone', 'json')),
  allowed_values      jsonb check (allowed_values is null or (jsonb_typeof(allowed_values) = 'array' and jsonb_array_length(allowed_values) > 0)),
  min_value           numeric,
  max_value           numeric,
  max_length          integer check (max_length is null or max_length between 1 and 2000),
  nullable            boolean not null default false,
  unit_en             text check (unit_en is null or length(unit_en) <= 40),
  unit_te             text check (unit_te is null or length(unit_te) <= 80),
  label_en            text not null check (length(btrim(label_en)) between 1 and 160),
  label_te            text check (label_te is null or length(label_te) <= 300),
  help_en             text check (help_en is null or length(help_en) <= 1000),
  help_te             text check (help_te is null or length(help_te) <= 2000),
  district_override   boolean not null default false,
  district_permission text check (district_permission is null or district_permission ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'),
  editable_in_portal  boolean not null default true,
  sort_order          integer not null default 100,
  source_note_en      text check (source_note_en is null or length(source_note_en) <= 500),
  record_status       text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system       text not null default 'platform',
  source_record_id    text,
  created_at          timestamptz not null default now(),
  created_by          uuid references auth.users (id) on delete set null,
  updated_at          timestamptz not null default now(),
  updated_by          uuid references auth.users (id) on delete set null,
  row_version         integer not null default 1,
  deleted_at          timestamptz,
  constraint setting_definitions_enum_values check (value_type <> 'enum' or allowed_values is not null),
  constraint setting_definitions_range check (min_value is null or max_value is null or min_value <= max_value),
  constraint setting_definitions_district_permission check (district_override or district_permission is null)
);

comment on table config.setting_definitions is 'Settings catalogue (DATABASE_DESIGN §7.1): for every core.settings key the owning module, value type with allowed values or range, te + en label and help, and who may write a district value. Configuration, not code. Platform table; members read, the Super Admin writes.';
comment on column config.setting_definitions.key is 'The core.settings key this row describes (dotted, e.g. inst.completeness.low_threshold).';
comment on column config.setting_definitions.module_key is 'Module that owns the setting (core.modules.key); the Settings screen groups by it. No foreign key: modules are seed data loaded after the migrations; pgTAP checks every key.';
comment on column config.setting_definitions.value_type is 'boolean | integer | number | text | enum (one of allowed_values) | url (https only) | phone (digits, spaces, + ( ) -) | json (an object; shown, not edited).';
comment on column config.setting_definitions.allowed_values is 'JSON array of the only values allowed (required for enum; optional for integer or text); null = any value of the type within the range.';
comment on column config.setting_definitions.min_value is 'Smallest allowed number (integer, number); null = no lower limit.';
comment on column config.setting_definitions.max_value is 'Largest allowed number (integer, number); null = no upper limit.';
comment on column config.setting_definitions.max_length is 'Longest allowed text in characters (text, enum, url, phone).';
comment on column config.setting_definitions.nullable is 'True when "not set" (JSON null) is a valid value, e.g. the grievance link before it is approved.';
comment on column config.setting_definitions.unit_en is 'Unit shown after the value in English (e.g. hours, %, rows); null = none.';
comment on column config.setting_definitions.unit_te is 'Unit shown after the value in Telugu; null = the English unit.';
comment on column config.setting_definitions.label_en is 'Name of the setting on the Settings screen (English).';
comment on column config.setting_definitions.label_te is 'Name of the setting in Telugu (working translation pending review); null = the English label.';
comment on column config.setting_definitions.help_en is 'What the setting changes, in plain English.';
comment on column config.setting_definitions.help_te is 'What the setting changes, in Telugu; null = the English help.';
comment on column config.setting_definitions.district_override is 'True when a district may have its own value (a core.settings row with district_id); false = platform-wide only, the same in every district.';
comment on column config.setting_definitions.district_permission is 'Permission (iam.permissions.code) a non-Super-Admin needs in the district to write its value, in addition to an allow for the delegated capability settings.write:<key> (core.delegation_policies). null = only the Super Admin.';
comment on column config.setting_definitions.editable_in_portal is 'False = shown read-only and written by nobody through RLS (e.g. demo.data.present, written only by the demo data pack as the database owner).';
comment on column config.setting_definitions.sort_order is 'Display order inside the module group.';
comment on column config.setting_definitions.source_note_en is 'Where the setting and its limits are specified (document and section).';
comment on column config.setting_definitions.record_status is 'active | inactive (shown as not described) | merged | deleted.';
comment on column config.setting_definitions.source_system is 'Origin of the row: platform (migrations) unless added later.';
comment on column config.setting_definitions.source_record_id is 'Id in the source, when imported.';
comment on column config.setting_definitions.created_at is 'When the row was created.';
comment on column config.setting_definitions.created_by is 'auth.users id that created the row; null for migrations and system processes.';
comment on column config.setting_definitions.updated_at is 'When the row was last changed.';
comment on column config.setting_definitions.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column config.setting_definitions.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column config.setting_definitions.deleted_at is 'Soft-delete time; a deleted definition leaves its key undescribed (Super Admin only).';

create unique index setting_definitions_source_idx on config.setting_definitions (source_system, source_record_id) where source_record_id is not null;
create index setting_definitions_module_idx on config.setting_definitions (module_key, sort_order);

create trigger setting_definitions_10_housekeeping before insert or update on config.setting_definitions
  for each row execute function core.tg_row_housekeeping();
create trigger setting_definitions_90_audit after insert or update or delete on config.setting_definitions
  for each row execute function audit.tg_row_change('key', '', '');

alter table config.setting_definitions enable row level security;
create policy setting_definitions_select on config.setting_definitions for select to authenticated using (authz.is_member());
create policy setting_definitions_insert on config.setting_definitions for insert to authenticated with check (authz.has_full_control());
create policy setting_definitions_update on config.setting_definitions for update to authenticated
  using (authz.has_full_control()) with check (authz.has_full_control());

grant select, insert, update on config.setting_definitions to authenticated;
grant all on config.setting_definitions to service_role;

-- Seed: the keys seeded today (supabase/seed/data/settings.json). Insert-if-missing: a Super Admin edit is never reverted.
-- Telugu: working translations pending native-speaker review.
insert into config.setting_definitions (key, module_key, sort_order, value_type, allowed_values, min_value, max_value, max_length,
  nullable, unit_en, unit_te, district_override, district_permission, editable_in_portal, label_en, label_te, help_en, help_te, source_note_en)
select v.key, v.module_key, v.sort_order, v.value_type, v.allowed_values::jsonb, v.min_value, v.max_value, v.max_length,
       v.nullable, v.unit_en, v.unit_te, v.district_override, v.district_permission, v.editable, v.label_en, v.label_te, v.help_en, v.help_te, v.source
  from (values
    ('public_site.enabled', 'content', 10, 'boolean', null, null::numeric, null::numeric, null::integer, false, null, null, true, 'core.setting.update', true,
     'Public website switched on', 'పబ్లిక్ వెబ్‌సైట్ ఆన్‌లో ఉంది',
     'Whether the district''s public website is live. Off: visitors see that the site is not available yet.',
     'జిల్లా పబ్లిక్ వెబ్‌సైట్ అందుబాటులో ఉందా లేదా. ఆఫ్ అయితే, సైట్ ఇంకా అందుబాటులో లేదని సందర్శకులకు కనిపిస్తుంది.',
     'DATABASE_DESIGN §10.1, ADR-24'),
    ('public_site.helpline', 'content', 20, 'phone', null, null, null, 20, false, null, null, true, 'core.setting.update', true,
     'Helpline number', 'హెల్ప్‌లైన్ నంబర్',
     'Shown on every public page. Digits, spaces, +, ( ) and - only. The site claims nothing else about the number.',
     'ప్రతి పబ్లిక్ పేజీలో చూపబడుతుంది. అంకెలు, ఖాళీలు, +, ( ) మరియు - మాత్రమే.',
     'PUBLIC_WEBSITE_SITEMAP §1-2; OPEN_DECISIONS #56'),
    ('public_site.grievance_url', 'content', 30, 'url', null, null, null, 300, true, null, null, true, 'core.setting.update', true,
     'Grievance portal link', 'ఫిర్యాదుల పోర్టల్ లింక్',
     'Link to the State grievance portal in the Need help band and footer. An https address, or not set until the approved address is known.',
     'సహాయం విభాగం మరియు ఫుటర్‌లో రాష్ట్ర ఫిర్యాదుల పోర్టల్ లింక్. https చిరునామా, లేదా ఆమోదించిన చిరునామా తెలిసే వరకు ఖాళీ.',
     'PUBLIC_WEBSITE_SITEMAP §1-2; OPEN_DECISIONS #56'),
    ('dashboard.register_counts.enabled', 'dashboard', 10, 'boolean', null, null, null, null, false, null, null, true, 'core.setting.update', true,
     'Live counts from the Institution Registry', 'సంస్థల రిజిస్టర్ నుండి ప్రత్యక్ష గణనలు',
     'Whether the dashboard shows live counts of SHGs, VOs, MSs and members from the Institution Registry ahead of reported figures. Switch on once the district''s register is complete.',
     'డాష్‌బోర్డ్ సంస్థల రిజిస్టర్ నుండి SHGలు, VOలు, MSలు మరియు సభ్యుల ప్రత్యక్ష గణనలను చూపాలా. జిల్లా రిజిస్టర్ పూర్తయిన తర్వాత ఆన్ చేయండి.',
     'DATABASE_DESIGN §14.1.1; OPEN_DECISIONS #94'),
    ('mkt.buyer.reveal_level', 'market', 10, 'enum', '["district","state"]', null, null, 20, false, null, null, true, 'core.setting.update', true,
     'Where a lot is shown to buyers', 'కొనుగోలుదారులకు లాట్ ప్రదేశం',
     'How precisely the public "For buyers" pages show where a lot is before the DRDA introduces the producer: the district, or only the state.',
     'DRDA ఉత్పత్తిదారుని పరిచయం చేసే ముందు పబ్లిక్ "కొనుగోలుదారుల కోసం" పేజీలు లాట్ ప్రదేశాన్ని ఎంత వివరంగా చూపాలి: జిల్లా, లేదా రాష్ట్రం మాత్రమే.',
     'ADR-19; DATABASE_DESIGN §14.6.1; OPEN_DECISIONS #150'),
    ('inst.completeness.low_threshold', 'institutions', 10, 'integer', null, 0, 100, null, false, '%', '%', true, 'core.setting.update', true,
     'Incomplete record threshold', 'అసంపూర్తి రికార్డు పరిమితి',
     'Profile completeness below which an institution record counts as incomplete in the Institution Registry overview, lists and data-quality flags.',
     'సంస్థల రిజిస్టర్‌లో ఒక రికార్డు అసంపూర్తిగా పరిగణించబడే ప్రొఫైల్ పూర్తి శాతం.',
     'DATABASE_DESIGN §4.5'),
    ('exchange.import.max_rows', 'exchange', 10, 'integer', null, 1, 5000, null, false, 'rows', 'వరుసలు', false, null, true,
     'Most rows in one import file', 'ఒక ఇంపోర్ట్ ఫైల్‌లో గరిష్ఠ వరుసలు',
     'Largest number of data rows one import file may have. The portal never accepts more than 5000.',
     'ఒక ఇంపోర్ట్ ఫైల్‌లో ఉండగల గరిష్ఠ డేటా వరుసలు. పోర్టల్ 5000 కంటే ఎక్కువ ఎప్పుడూ అంగీకరించదు.',
     'DATABASE_DESIGN §9.1'),
    ('exchange.import.max_bytes', 'exchange', 20, 'integer', null, 1024, 5242880, null, false, 'bytes', 'బైట్లు', false, null, true,
     'Largest import file', 'గరిష్ఠ ఇంపోర్ట్ ఫైల్ పరిమాణం',
     'Largest import file in bytes. The portal never accepts more than 5 MiB (5242880 bytes).',
     'బైట్లలో గరిష్ఠ ఇంపోర్ట్ ఫైల్ పరిమాణం. పోర్టల్ 5 MiB (5242880 బైట్లు) కంటే ఎక్కువ అంగీకరించదు.',
     'DATABASE_DESIGN §9.1'),
    ('exchange.commit.self_max_rows', 'exchange', 30, 'integer', null, 0, 5000, null, false, 'rows', 'వరుసలు', false, null, true,
     'Rows the uploader may commit alone', 'అప్‌లోడ్ చేసినవారు స్వయంగా ఖరారు చేయగల వరుసలు',
     'Separation of duties: a batch that writes more rows than this must be committed by someone other than the uploader.',
     'విధుల విభజన: ఇంతకంటే ఎక్కువ వరుసలు రాసే బ్యాచ్‌ను అప్‌లోడ్ చేసినవారు కాకుండా వేరొకరు ఖరారు చేయాలి.',
     'ROLE_PERMISSION_MATRIX §4; DATABASE_DESIGN §9.1'),
    ('iam.invitation.ttl_hours', 'identity', 10, 'integer', null, 1, 720, null, false, 'hours', 'గంటలు', false, null, true,
     'Invitation link valid for', 'ఆహ్వాన లింక్ చెల్లుబాటు',
     'Hours an invitation link stays valid after it is created.',
     'ఆహ్వాన లింక్ సృష్టించిన తర్వాత చెల్లుబాటులో ఉండే గంటలు.',
     'SECURITY_DESIGN §3'),
    ('auth.reset.ttl_minutes', 'identity', 20, 'integer', null, 5, 1440, null, false, 'minutes', 'నిమిషాలు', false, null, true,
     'Password reset link valid for (local stand-in)', 'పాస్‌వర్డ్ రీసెట్ లింక్ చెల్లుబాటు (లోకల్)',
     'Minutes a password-reset link of the local stand-in stays valid. Supabase Auth uses its own link expiry.',
     'లోకల్ స్టాండ్-ఇన్ పాస్‌వర్డ్ రీసెట్ లింక్ చెల్లుబాటులో ఉండే నిమిషాలు. Supabase Auth తన స్వంత గడువును వాడుతుంది.',
     'ADR-22'),
    ('auth.signin.backoff', 'identity', 30, 'json', null, null, null, null, false, null, null, false, null, false,
     'Wait after failed sign-ins (local stand-in)', 'విఫల సైన్-ఇన్‌ల తర్వాత నిరీక్షణ (లోకల్)',
     'Back-off of the local stand-in after repeated failed sign-ins (free failures, base and maximum wait, window). Changed by the platform team with the seed; Supabase Auth applies its own limits.',
     'పదే పదే విఫలమైన సైన్-ఇన్‌ల తర్వాత లోకల్ స్టాండ్-ఇన్ నిరీక్షణ. ప్లాట్‌ఫామ్ బృందం సీడ్ ద్వారా మారుస్తుంది.',
     'ADR-22'),
    ('geo.lgd.snapshot', 'geography', 10, 'json', null, null, null, null, false, null, null, false, null, false,
     'Geography source (LGD snapshot)', 'భౌగోళిక మూలం (LGD స్నాప్‌షాట్)',
     'Source and extraction time of the loaded Local Government Directory geography, shown with LGD facts on the public site. Written by the geography seed.',
     'లోడ్ చేసిన స్థానిక ప్రభుత్వ డైరెక్టరీ (LGD) భౌగోళిక సమాచారం మూలం మరియు తీసిన సమయం. భౌగోళిక సీడ్ రాస్తుంది.',
     'DATABASE_DESIGN §10.1'),
    ('demo.data.present', 'core', 90, 'boolean', null, null, null, null, false, null, null, true, null, false,
     'Demo data loaded', 'డెమో డేటా లోడ్ చేయబడింది',
     'True while the removable demo data pack is loaded for the district: every page shows the "Demo data" banner. Written only by the pack, never from a screen.',
     'జిల్లాకు తొలగించగల డెమో డేటా ప్యాక్ లోడ్ అయి ఉన్నంత వరకు నిజం: ప్రతి పేజీలో "డెమో డేటా" బ్యానర్ కనిపిస్తుంది. ప్యాక్ మాత్రమే రాస్తుంది.',
     'OPEN_DECISIONS #180-#189')
  ) as v(key, module_key, sort_order, value_type, allowed_values, min_value, max_value, max_length, nullable, unit_en, unit_te,
         district_override, district_permission, editable, label_en, label_te, help_en, help_te, source)
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------
-- 2. Value check: the database side of the typed editor (the portal checks the same rules with Zod first)
-- ---------------------------------------------------------------------------------------------
create function core.setting_value_problem(p_key text, p_value jsonb)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  d config.setting_definitions%rowtype;
  t text := jsonb_typeof(p_value);
  n numeric;
  s text;
begin
  select * into d from config.setting_definitions x where x.key = p_key and x.deleted_at is null and x.record_status = 'active';
  if not found then
    return null;
  end if;
  if p_value is null or t = 'null' then
    return case when d.nullable then null else 'required' end;
  end if;
  case d.value_type
    when 'boolean' then
      if t <> 'boolean' then return 'type'; end if;
    when 'integer', 'number' then
      if t <> 'number' then return 'type'; end if;
      n := (p_value #>> '{}')::numeric;
      if d.value_type = 'integer' and n <> trunc(n) then return 'type'; end if;
      if d.min_value is not null and n < d.min_value then return 'range'; end if;
      if d.max_value is not null and n > d.max_value then return 'range'; end if;
    when 'json' then
      if t <> 'object' then return 'type'; end if;
    else
      if t <> 'string' then return 'type'; end if;
      s := p_value #>> '{}';
      if length(btrim(s)) = 0 then return 'required'; end if;
      if d.max_length is not null and length(s) > d.max_length then return 'length'; end if;
      if d.value_type = 'url' and s !~ '^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/[^[:space:]]*)?$' then return 'format'; end if;
      if d.value_type = 'phone' and s !~ '^[0-9 +()-]{3,20}$' then return 'format'; end if;
  end case;
  if d.allowed_values is not null and not (d.allowed_values @> jsonb_build_array(p_value)) then
    return 'allowed';
  end if;
  return null;
end;
$$;

comment on function core.setting_value_problem(text, jsonb) is 'Checks a setting value against its definition (config.setting_definitions): null when valid or the key has no definition, else required | type | range | length | format | allowed. Used by the core.settings validation trigger and portal.settings_save.';

create function core.tg_settings_validate()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_problem text;
begin
  if new.deleted_at is null then
    v_problem := core.setting_value_problem(new.key, new.value);
    if v_problem is not null then
      raise exception using errcode = '22023', message = format('settings: the value of %s is not valid (%s)', new.key, v_problem);
    end if;
  end if;
  return new;
end;
$$;

comment on function core.tg_settings_validate() is 'BEFORE INSERT/UPDATE on core.settings: refuses a live value that breaks its definition (core.setting_value_problem), whoever writes it (DATABASE_DESIGN §7.1).';

create trigger settings_20_validate before insert or update on core.settings
  for each row execute function core.tg_settings_validate();

revoke execute on function core.setting_value_problem(text, jsonb) from public;
grant execute on function core.setting_value_problem(text, jsonb) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- 3. Write rule (replaces the Super-Admin-only rule of 20261126100000_core_settings.sql; same signature)
-- ---------------------------------------------------------------------------------------------
create or replace function authz.can_write_setting(p_key text, p_district_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
           when d.key is null then authz.has_full_control()
           when not d.editable_in_portal then false
           when p_district_id is null then authz.has_full_control()
           when not d.district_override then false
           when authz.has_full_control() then true
           else d.district_permission is not null
                and authz.can(d.district_permission, p_district_id, null)
                and authz.delegated('settings.write:' || p_key, p_district_id)
         end
    from (select 1) as one
    left join config.setting_definitions d on d.key = p_key and d.deleted_at is null and d.record_status = 'active';
$$;

comment on function authz.can_write_setting(text, uuid) is 'Write rule for core.settings (DATABASE_DESIGN §7.1): platform rows = Super Admin; a district row = the Super Admin, or the definition''s district_permission district-wide in that district AND an allow for settings.write:<key> (core.delegation_policies). Platform-wide keys take no district row; keys not editable in the portal are written by nobody through RLS; keys without a definition stay Super Admin only.';

-- ---------------------------------------------------------------------------------------------
-- 4. Delegable capabilities (catalogue; settings.write:<key> are derived from the definitions)
-- ---------------------------------------------------------------------------------------------
create table config.delegable_capabilities (
  code             text primary key check (code ~ '^[a-z][a-z0-9_.:-]*$' and length(code) <= 120),
  module_key       text not null check (module_key ~ '^[a-z][a-z0-9-]*$'),
  name_en          text not null check (length(btrim(name_en)) between 1 and 160),
  name_te          text check (name_te is null or length(name_te) <= 300),
  description_en   text check (description_en is null or length(description_en) <= 1000),
  description_te   text check (description_te is null or length(description_te) <= 2000),
  sort_order       integer not null default 100,
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system    text not null default 'platform',
  source_record_id text,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz
);

comment on table config.delegable_capabilities is 'Catalogue of delegable powers (DATABASE_DESIGN §7.2): the codes core.delegation_policies.capability may take besides settings.write:<key> (derived from config.setting_definitions), with te + en names for the Delegation screen. Platform table; members read, the Super Admin writes. Modules add their capabilities here with their migration.';
comment on column config.delegable_capabilities.code is 'Capability code checked by authz.delegated(code, district), e.g. user.manage, target.set.';
comment on column config.delegable_capabilities.module_key is 'Module that checks the capability (core.modules.key).';
comment on column config.delegable_capabilities.name_en is 'What the capability allows, as shown on the Delegation screen (English).';
comment on column config.delegable_capabilities.name_te is 'Name in Telugu (working translation pending review); null = the English name.';
comment on column config.delegable_capabilities.description_en is 'Longer explanation, including the permission it is paired with.';
comment on column config.delegable_capabilities.description_te is 'Longer explanation in Telugu; null = the English text.';
comment on column config.delegable_capabilities.sort_order is 'Display order on the Delegation screen.';
comment on column config.delegable_capabilities.record_status is 'active | inactive (not offered for new rows) | merged | deleted.';
comment on column config.delegable_capabilities.source_system is 'Origin of the row: platform (migrations) unless added later.';
comment on column config.delegable_capabilities.source_record_id is 'Id in the source, when imported.';
comment on column config.delegable_capabilities.created_at is 'When the row was created.';
comment on column config.delegable_capabilities.created_by is 'auth.users id that created the row; null for migrations and system processes.';
comment on column config.delegable_capabilities.updated_at is 'When the row was last changed.';
comment on column config.delegable_capabilities.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column config.delegable_capabilities.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column config.delegable_capabilities.deleted_at is 'Soft-delete time.';

create unique index delegable_capabilities_source_idx on config.delegable_capabilities (source_system, source_record_id) where source_record_id is not null;

create trigger delegable_capabilities_10_housekeeping before insert or update on config.delegable_capabilities
  for each row execute function core.tg_row_housekeeping();
create trigger delegable_capabilities_90_audit after insert or update or delete on config.delegable_capabilities
  for each row execute function audit.tg_row_change('code', '', '');

alter table config.delegable_capabilities enable row level security;
create policy delegable_capabilities_select on config.delegable_capabilities for select to authenticated using (authz.is_member());
create policy delegable_capabilities_insert on config.delegable_capabilities for insert to authenticated with check (authz.has_full_control());
create policy delegable_capabilities_update on config.delegable_capabilities for update to authenticated
  using (authz.has_full_control()) with check (authz.has_full_control());

grant select, insert, update on config.delegable_capabilities to authenticated;
grant all on config.delegable_capabilities to service_role;

-- The capabilities checked by authz.delegated() in the migrations so far, plus designation.confirm (below).
insert into config.delegable_capabilities (code, module_key, sort_order, name_en, name_te, description_en)
select v.code, v.module_key, v.sort_order, v.name_en, v.name_te, v.description_en
  from (values
    ('district.create', 'core', 10, 'Create districts', 'జిల్లాలను సృష్టించడం',
     'Register a new district (core.district.create). Seeded as request for the State Admin: the Super Admin creates districts.'),
    ('module.enable', 'core', 20, 'Enable or disable modules for a district', 'జిల్లాకు మాడ్యూల్‌లను ప్రారంభించడం లేదా ఆపడం',
     'With core.module.enable: switch a module on or off for a district (core.district_modules).'),
    ('user.manage', 'identity', 30, 'Manage users', 'వినియోగదారుల నిర్వహణ',
     'With iam.user.invite / iam.user.update / iam.assignment.manage: add, invite, reset and deactivate users and grant roles below one''s own level.'),
    ('role.create', 'identity', 40, 'Create custom roles', 'కొత్త పాత్రలను సృష్టించడం',
     'With iam.role.manage: create roles from permissions one holds (state templates or district roles, per limits).'),
    ('programme.enable', 'schemes', 50, 'Enable or disable schemes for a district', 'జిల్లాకు పథకాలను ప్రారంభించడం లేదా ఆపడం',
     'With proj.programme_district.manage: run a scheme in the district, with local labels and a reason.'),
    ('programme.catalogue.manage', 'schemes', 60, 'Change the state scheme catalogue', 'రాష్ట్ర పథకాల జాబితాను మార్చడం',
     'With proj.programme.manage: add or change schemes in the state catalogue. No row is seeded: the Super Admin alone until delegated.'),
    ('target.set', 'schemes', 70, 'Set scheme targets', 'పథకాల లక్ష్యాలను నిర్ణయించడం',
     'With proj.target.set: set or change a target for the district or a mandal, with its source.'),
    ('designation.confirm', 'identity', 80, 'Confirm designation role suggestions', 'హోదాలకు సూచించిన పాత్రలను నిర్ధారించడం',
     'With config.designation.manage: confirm or change the role template suggested for a designation (OPEN_DECISIONS #209). No row is seeded: the Super Admin alone until delegated.')
  ) as v(code, module_key, sort_order, name_en, name_te, description_en)
on conflict (code) do nothing;

-- ---------------------------------------------------------------------------------------------
-- 5. Designations: who confirmed the suggestion, and who may confirm
-- ---------------------------------------------------------------------------------------------
alter table config.designations
  add column suggestion_confirmed_by uuid references auth.users (id) on delete set null,
  add column suggestion_confirmed_at timestamptz;

comment on column config.designations.suggestion_confirmed_by is 'auth.users id of the person who confirmed (or changed and confirmed) the suggested role template; null while to_confirm.';
comment on column config.designations.suggestion_confirmed_at is 'When the suggestion was confirmed; null while to_confirm.';

create function authz.can_confirm_designations()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select authz.has_full_control()
      or (authz.can('config.designation.manage', null, null) and authz.delegated('designation.confirm', null));
$$;

comment on function authz.can_confirm_designations() is 'Who may confirm or change the role template suggested for a designation (OPEN_DECISIONS #209): the Super Admin, or a state-wide holder of config.designation.manage with an allow for designation.confirm (core.delegation_policies).';

revoke execute on function authz.can_confirm_designations() from public;
grant execute on function authz.can_confirm_designations() to authenticated, service_role;

alter policy designations_update on config.designations
  using (authz.can_confirm_designations()) with check (authz.can_confirm_designations());

-- A delegated confirmer changes only the suggestion; everything else of a designation stays with the Super Admin.
create function config.tg_designations_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if authz.has_full_control() or auth.uid() is null then
    return new;
  end if;
  if (to_jsonb(new) - array['suggested_role_key', 'suggestion_status', 'suggestion_confirmed_by', 'suggestion_confirmed_at',
                            'updated_at', 'updated_by', 'row_version'])
     is distinct from
     (to_jsonb(old) - array['suggested_role_key', 'suggestion_status', 'suggestion_confirmed_by', 'suggestion_confirmed_at',
                            'updated_at', 'updated_by', 'row_version']) then
    raise exception using errcode = '42501', message = 'designations: only the suggested role template may be changed';
  end if;
  return new;
end;
$$;

comment on function config.tg_designations_guard() is 'BEFORE UPDATE on config.designations: a delegated confirmer (not the Super Admin) may change only the suggested role template and its confirmation columns.';

create trigger designations_30_guard before update on config.designations
  for each row execute function config.tg_designations_guard();
