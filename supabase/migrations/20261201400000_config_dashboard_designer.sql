-- Module: dashboard · Dashboard designer (Phase 6 dynamic admin; DATABASE_DESIGN §14.1.5; DESIGN_DIRECTION §5.2.1;
-- OPEN_DECISIONS #395-#409).
--
-- 1. config.dashboard_widget_kinds: the widget catalogue as DATA: which sizes a kind takes, whether it shows an indicator
--    (and of which shape and breakdown), how many sub-indicators, which settings keys, whether it has a title or a text
--    body (te + en), and how often it may appear on one layout. The portal draws a widget by its kind; the catalogue
--    decides what may be configured.
-- 2. config.dashboard_layouts: one layout per role default dashboard (config.dashboards, placement home, chosen by its
--    view permission) and scope: district_id null = the STATE TEMPLATE, else a DISTRICT VARIANT (beats the template for
--    that district's viewers).
-- 3. config.dashboard_layout_versions: draft -> published -> superseded. A published or superseded version is immutable;
--    a change is a new version; a restore copies an earlier version into a new published one (history is never lost).
--    At most one draft and one published version per layout.
-- 4. config.dashboard_layout_widgets: the widgets of a version in display order with their size and settings, checked by
--    config.dashboard_widget_problem against the catalogue and the registries (allowed indicators only); they change only
--    while their version is a draft.
-- 5. Who designs: authz.can_design_dashboard(district) = the Super Admin, or dashboard.layout.manage in that scope (state
--    scope for the state template) AND an allow for the delegated capability dashboard.customise (core.delegation_policies;
--    seeded for State Admin and District Admin). Published versions are read by the members of their scope; drafts and
--    superseded versions only by designers.
-- 6. The layouts of today: config.dashboard_seed_layouts() copies each home dashboard's config.dashboard_widgets into a
--    published version 1 of its state template (insert-if-missing; called here and by the seed), so the District overview
--    looks exactly as before until a designer changes something. config.dashboard_widgets stays (section pages, fallback).
-- Additive only (expand): new tables, functions, policies and catalogue rows; nothing is dropped, renamed or narrowed.

-- ---------------------------------------------------------------------------------------------
-- 1. Widget catalogue
-- ---------------------------------------------------------------------------------------------
create table config.dashboard_widget_kinds (
  code                 text primary key check (code ~ '^[a-z][a-z0-9_]*$' and length(code) <= 60),
  name_en              text not null check (length(btrim(name_en)) between 1 and 120),
  name_te              text check (name_te is null or length(name_te) <= 240),
  description_en       text check (description_en is null or length(description_en) <= 1000),
  description_te       text check (description_te is null or length(description_te) <= 2000),
  sizes                text[] not null check (cardinality(sizes) between 1 and 3 and sizes <@ array['small', 'medium', 'large']),
  default_size         text not null check (default_size in ('small', 'medium', 'large')),
  indicator_mode       text not null check (indicator_mode in ('required', 'none')),
  indicator_shapes     text[] not null default '{}'::text[] check (indicator_shapes <@ array['value', 'pair']),
  indicator_dimensions text[] not null default '{}'::text[] check (indicator_dimensions <@ array['none', 'programme', 'sector']),
  of_allowed           boolean not null default false,
  sub_min              integer not null default 0 check (sub_min between 0 and 30),
  sub_max              integer not null default 0 check (sub_max between 0 and 30),
  sub_dimensions       text[] not null default '{}'::text[] check (sub_dimensions <@ array['none', 'programme', 'sector']),
  settings_keys        text[] not null default '{}'::text[] check (settings_keys <@ array['programme_categories', 'limit', 'sector_indicator', 'programme_category']),
  settings_required    text[] not null default '{}'::text[],
  title_mode           text not null default 'none' check (title_mode in ('none', 'optional', 'required')),
  body_mode            text not null default 'none' check (body_mode in ('none', 'required')),
  max_per_layout       integer check (max_per_layout is null or max_per_layout between 1 and 40),
  sort_order           integer not null default 100,
  record_status        text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system        text not null default 'platform',
  source_record_id     text,
  created_at           timestamptz not null default now(),
  created_by           uuid references auth.users (id) on delete set null,
  updated_at           timestamptz not null default now(),
  updated_by           uuid references auth.users (id) on delete set null,
  row_version          integer not null default 1,
  deleted_at           timestamptz,
  constraint dashboard_widget_kinds_default_size check (default_size = any (sizes)),
  constraint dashboard_widget_kinds_sub_range check (sub_min <= sub_max),
  constraint dashboard_widget_kinds_required_keys check (settings_required <@ settings_keys),
  constraint dashboard_widget_kinds_indicator_rules check (
    (indicator_mode = 'required' and cardinality(indicator_shapes) > 0 and cardinality(indicator_dimensions) > 0)
    or (indicator_mode = 'none' and cardinality(indicator_shapes) = 0 and cardinality(indicator_dimensions) = 0 and not of_allowed))
);

comment on table config.dashboard_widget_kinds is 'Widget catalogue of the dashboard designer (DATABASE_DESIGN §14.1.5): what each widget kind may show and how it may be configured, as data. The portal draws a widget by its kind (code); the catalogue and config.dashboard_widget_problem decide what a designer may choose. Platform table; members read, the Super Admin writes.';
comment on column config.dashboard_widget_kinds.code is 'Kind code, the same as config.dashboard_layout_widgets.kind (kpi, targets_board, livelihood_sectors, entrepreneur_split, credit_linkages, fnhw, indicator_table, text_note). A new code needs portal code to draw it.';
comment on column config.dashboard_widget_kinds.name_en is 'Name in the designer palette (English).';
comment on column config.dashboard_widget_kinds.name_te is 'Name in Telugu (working translation pending review); null = the English name.';
comment on column config.dashboard_widget_kinds.description_en is 'What the widget shows, in the palette (English).';
comment on column config.dashboard_widget_kinds.description_te is 'What the widget shows, in Telugu; null = the English text.';
comment on column config.dashboard_widget_kinds.sizes is 'Sizes a widget of this kind may take: small (a third of the row on wide screens; a KPI tile column), medium (half), large (the full row). Phones always show one column.';
comment on column config.dashboard_widget_kinds.default_size is 'Size of a newly added widget; one of sizes.';
comment on column config.dashboard_widget_kinds.indicator_mode is 'required = the widget names its main indicator (indicator_code); none = it has none (a note, a table of chosen indicators).';
comment on column config.dashboard_widget_kinds.indicator_shapes is 'Allowed shapes (config.indicators.shape) of the main indicator: value, pair.';
comment on column config.dashboard_widget_kinds.indicator_dimensions is 'Allowed breakdowns (config.indicators.dimension) of the main indicator: none, programme, sector. A KPI over a programme indicator also names the programme.';
comment on column config.dashboard_widget_kinds.of_allowed is 'True when a second indicator may be named as the denominator of a progress bar (of_indicator_code; breakdown none).';
comment on column config.dashboard_widget_kinds.sub_min is 'Fewest sub-indicators (sub_indicator_codes) a widget of this kind needs.';
comment on column config.dashboard_widget_kinds.sub_max is 'Most sub-indicators a widget of this kind may list (0 = none).';
comment on column config.dashboard_widget_kinds.sub_dimensions is 'Allowed breakdowns of the sub-indicators.';
comment on column config.dashboard_widget_kinds.settings_keys is 'Settings keys a widget of this kind may carry: programme_categories (programme categories of the board), limit (cards per group, 1-50), sector_indicator (an indicator with breakdown sector), programme_category (programme categories of the credit table).';
comment on column config.dashboard_widget_kinds.settings_required is 'Settings keys that must be present (subset of settings_keys).';
comment on column config.dashboard_widget_kinds.title_mode is 'none | optional | required: whether the widget carries its own title (title_en / title_te).';
comment on column config.dashboard_widget_kinds.body_mode is 'none | required: whether the widget carries a text body (body_en, Telugu optional): the text note.';
comment on column config.dashboard_widget_kinds.max_per_layout is 'Most widgets of this kind on one layout version; null = no limit besides the 40 widgets of a version.';
comment on column config.dashboard_widget_kinds.sort_order is 'Order in the designer palette.';
comment on column config.dashboard_widget_kinds.record_status is 'active | inactive (not offered; existing widgets keep drawing until changed) | merged | deleted.';
comment on column config.dashboard_widget_kinds.source_system is 'Origin of the row: platform (migrations) unless added later.';
comment on column config.dashboard_widget_kinds.source_record_id is 'Id in the source, when imported.';
comment on column config.dashboard_widget_kinds.created_at is 'When the row was created.';
comment on column config.dashboard_widget_kinds.created_by is 'auth.users id that created the row; null for migrations and system processes.';
comment on column config.dashboard_widget_kinds.updated_at is 'When the row was last changed.';
comment on column config.dashboard_widget_kinds.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column config.dashboard_widget_kinds.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column config.dashboard_widget_kinds.deleted_at is 'Soft-delete time.';

create unique index dashboard_widget_kinds_source_idx on config.dashboard_widget_kinds (source_system, source_record_id) where source_record_id is not null;

create trigger dashboard_widget_kinds_20_housekeeping before insert or update on config.dashboard_widget_kinds
  for each row execute function core.tg_row_housekeeping();
create trigger dashboard_widget_kinds_90_audit after insert or update or delete on config.dashboard_widget_kinds
  for each row execute function audit.tg_row_change('code', '', '');

alter table config.dashboard_widget_kinds enable row level security;
create policy dashboard_widget_kinds_select on config.dashboard_widget_kinds for select to authenticated using (authz.is_member());
create policy dashboard_widget_kinds_insert on config.dashboard_widget_kinds for insert to authenticated with check (authz.has_full_control());
create policy dashboard_widget_kinds_update on config.dashboard_widget_kinds for update to authenticated
  using (authz.has_full_control()) with check (authz.has_full_control());

grant select, insert, update on config.dashboard_widget_kinds to authenticated;
grant all on config.dashboard_widget_kinds to service_role;

-- The kinds the District overview draws today, plus a table of chosen indicators and a text note (te + en).
-- Telugu: working translations pending native-speaker review. Insert-if-missing.
insert into config.dashboard_widget_kinds (code, sort_order, name_en, name_te, description_en, description_te, sizes, default_size,
  indicator_mode, indicator_shapes, indicator_dimensions, of_allowed, sub_min, sub_max, sub_dimensions, settings_keys,
  settings_required, title_mode, body_mode, max_per_layout)
values
  ('kpi', 10, 'KPI tile', 'కీలక సూచిక టైల్',
   'One indicator as a large number with its trust badge and source; optionally a progress bar against a second indicator and up to four smaller figures.',
   'ఒక సూచికను పెద్ద సంఖ్యగా, దాని విశ్వసనీయత బ్యాడ్జ్ మరియు మూలంతో చూపుతుంది.',
   array['small', 'medium', 'large'], 'small', 'required', array['value', 'pair'], array['none', 'programme'], true, 0, 4,
   array['none', 'programme'], '{}', '{}', 'none', 'none', null),
  ('targets_board', 20, 'Strategic-targets board', 'వ్యూహాత్మక లక్ష్యాల బోర్డు',
   'Programmes of the chosen categories with identified vs achieved, grouped, sortable, each with its trust badge.',
   'ఎంచుకున్న వర్గాల కార్యక్రమాలు, గుర్తించినవి మరియు సాధించినవి, ప్రతిదానికి విశ్వసనీయత బ్యాడ్జ్‌తో.',
   array['medium', 'large'], 'large', 'required', array['pair'], array['programme'], false, 0, 0, '{}',
   array['programme_categories', 'limit'], array['programme_categories'], 'none', 'none', 1),
  ('livelihood_sectors', 30, 'Livelihoods by sector', 'రంగాల వారీగా జీవనోపాధులు',
   'A sector table of a target-and-achievement indicator, with progress and source per sector.',
   'రంగాల వారీగా లక్ష్యం మరియు సాధన పట్టిక, ప్రతి రంగానికి మూలంతో.',
   array['medium', 'large'], 'large', 'required', array['pair'], array['sector'], false, 0, 0, '{}', '{}', '{}', 'none', 'none', 1),
  ('entrepreneur_split', 40, 'Women entrepreneurs', 'మహిళా వ్యవస్థాపకులు',
   'Entrepreneur indicators (district and state), optionally with a breakdown by sector.',
   'వ్యవస్థాపకుల సూచికలు (జిల్లా మరియు రాష్ట్రం), రంగాల వారీ విభజనతో.',
   array['medium', 'large'], 'large', 'required', array['value', 'pair'], array['none'], false, 0, 12, array['none'],
   array['sector_indicator'], '{}', 'none', 'none', 1),
  ('credit_linkages', 50, 'Credit linkages', 'రుణ అనుసంధానాలు',
   'Target and achievement per fund line of the chosen programme categories, with one more figure such as recovery %.',
   'ఎంచుకున్న నిధి వనరుల వారీగా లక్ష్యం మరియు సాధన, రికవరీ శాతం వంటి మరో సంఖ్యతో.',
   array['medium', 'large'], 'large', 'required', array['pair'], array['programme'], false, 0, 1, array['programme'],
   array['programme_category'], array['programme_category'], 'none', 'none', 1),
  ('fnhw', 60, 'Food, nutrition, health and WASH', 'ఆహారం, పోషణ, ఆరోగ్యం మరియు పారిశుద్ధ్యం',
   'FNHW interventions (district and state) with their source.',
   'FNHW కార్యక్రమాలు (జిల్లా మరియు రాష్ట్రం) మూలంతో.',
   array['medium', 'large'], 'large', 'required', array['value', 'pair'], array['none'], false, 0, 12, array['none'],
   '{}', '{}', 'none', 'none', 1),
  ('indicator_table', 70, 'Table of indicators', 'సూచికల పట్టిక',
   'Any indicators from the registry in one table: district value, state value and source, with your own title.',
   'రిజిస్టర్ నుండి ఎంచుకున్న సూచికలు ఒకే పట్టికలో: జిల్లా విలువ, రాష్ట్ర విలువ మరియు మూలం, మీ శీర్షికతో.',
   array['medium', 'large'], 'large', 'none', '{}', '{}', false, 1, 20, array['none'], '{}', '{}', 'required', 'none', null),
  ('text_note', 80, 'Text note', 'వచన గమనిక',
   'A short note in English and Telugu (plain text, no figures): a reminder, a definition or what the district is working on.',
   'ఆంగ్లం మరియు తెలుగులో చిన్న గమనిక (సాధారణ వచనం, సంఖ్యలు కాదు).',
   array['small', 'medium', 'large'], 'medium', 'none', '{}', '{}', false, 0, 0, '{}', '{}', '{}', 'optional', 'required', null)
on conflict (code) do nothing;

-- ---------------------------------------------------------------------------------------------
-- 2. Who designs
-- ---------------------------------------------------------------------------------------------
create function authz.can_design_dashboard(p_district_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select authz.has_full_control()
      or (authz.can('dashboard.layout.manage', p_district_id, null) and authz.delegated('dashboard.customise', p_district_id));
$$;

comment on function authz.can_design_dashboard(uuid) is 'Who may change dashboard layouts (DATABASE_DESIGN §14.1.5): the Super Admin, or a holder of dashboard.layout.manage in that scope (district_id null = the state template: a state-level assignment only, because authz.can(p, null, null) matches state scopes) AND an allow for dashboard.customise in core.delegation_policies.';

revoke execute on function authz.can_design_dashboard(uuid) from public;
grant execute on function authz.can_design_dashboard(uuid) to authenticated, service_role;

insert into config.delegable_capabilities (code, module_key, sort_order, name_en, name_te, description_en)
values ('dashboard.customise', 'dashboard', 90, 'Design dashboard layouts', 'డాష్‌బోర్డ్ లేఅవుట్‌లను రూపొందించడం',
        'With dashboard.layout.manage: arrange the widgets of the role default dashboards, publish a version and restore an earlier one. State scope: the state templates and every district variant; district scope: that district''s variant.')
on conflict (code) do nothing;

-- ---------------------------------------------------------------------------------------------
-- 3. Layouts (state template or district variant of a role default dashboard)
-- ---------------------------------------------------------------------------------------------
create table config.dashboard_layouts (
  id               uuid primary key default gen_random_uuid(),
  dashboard_id     uuid not null references config.dashboards (id),
  district_id      uuid references core.districts (id),
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system    text not null default 'portal',
  source_record_id text,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz
);

comment on table config.dashboard_layouts is 'Dashboard designer (DATABASE_DESIGN §14.1.5): one layout per role default dashboard (config.dashboards, placement home; chosen by its view permission, never a role name) and scope. district_id null = the state template; else the district variant, which beats the template for that district''s viewers once it has a published version. Its content lives in config.dashboard_layout_versions.';
comment on column config.dashboard_layouts.id is 'Row id.';
comment on column config.dashboard_layouts.dashboard_id is 'The role default dashboard (config.dashboards, placement home) this layout arranges. Fixed after insert.';
comment on column config.dashboard_layouts.district_id is 'null = the state template of the dashboard; else the district whose variant this is. Fixed after insert.';
comment on column config.dashboard_layouts.record_status is 'active | inactive (the district falls back to the state template) | merged | deleted.';
comment on column config.dashboard_layouts.source_system is 'Origin of the row: platform (copied from config.dashboard_widgets by config.dashboard_seed_layouts) or portal (created in the designer).';
comment on column config.dashboard_layouts.source_record_id is 'Stable id of a seeded layout (dashboard:<key>); null for designer rows.';
comment on column config.dashboard_layouts.created_at is 'When the layout was created.';
comment on column config.dashboard_layouts.created_by is 'auth.users id that created the layout (the designer); null for the seed.';
comment on column config.dashboard_layouts.updated_at is 'When the row was last changed.';
comment on column config.dashboard_layouts.updated_by is 'auth.users id that last changed the row.';
comment on column config.dashboard_layouts.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column config.dashboard_layouts.deleted_at is 'Soft-delete time.';

create unique index dashboard_layouts_scope_idx on config.dashboard_layouts
  (dashboard_id, coalesce(district_id, '00000000-0000-0000-0000-000000000000'::uuid)) where deleted_at is null;
create unique index dashboard_layouts_source_idx on config.dashboard_layouts (source_system, source_record_id) where source_record_id is not null;
create index dashboard_layouts_district_idx on config.dashboard_layouts (district_id);

create function config.tg_dashboard_layout_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and (new.dashboard_id is distinct from old.dashboard_id or new.district_id is distinct from old.district_id) then
    raise exception using errcode = '22023', message = 'dashboards: a layout keeps its dashboard and district';
  end if;
  if tg_op = 'INSERT' and not exists (select 1 from config.dashboards d where d.id = new.dashboard_id and d.placement = 'home'
                                         and d.deleted_at is null and d.record_status = 'active') then
    raise exception using errcode = '22023', message = 'dashboards: only a live role default dashboard (placement home) has layouts';
  end if;
  return new;
end;
$$;

comment on function config.tg_dashboard_layout_guard() is 'BEFORE INSERT/UPDATE on config.dashboard_layouts: a layout belongs to a live home dashboard; dashboard and district are fixed.';

create trigger dashboard_layouts_10_guard before insert or update on config.dashboard_layouts
  for each row execute function config.tg_dashboard_layout_guard();
create trigger dashboard_layouts_20_housekeeping before insert or update on config.dashboard_layouts
  for each row execute function core.tg_row_housekeeping();
create trigger dashboard_layouts_90_audit after insert or update or delete on config.dashboard_layouts
  for each row execute function audit.tg_row_change('id', 'district_id', '');

-- ---------------------------------------------------------------------------------------------
-- 4. Versions
-- ---------------------------------------------------------------------------------------------
create table config.dashboard_layout_versions (
  id                  uuid primary key default gen_random_uuid(),
  layout_id           uuid not null references config.dashboard_layouts (id),
  district_id         uuid references core.districts (id),
  version_no          integer not null check (version_no between 1 and 100000),
  status              text not null default 'draft' check (status in ('draft', 'published', 'superseded')),
  based_on_version_id uuid references config.dashboard_layout_versions (id),
  change_note         text check (change_note is null or length(change_note) <= 500),
  published_at        timestamptz,
  published_by        uuid references auth.users (id) on delete set null,
  record_status       text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system       text not null default 'portal',
  source_record_id    text,
  created_at          timestamptz not null default now(),
  created_by          uuid references auth.users (id) on delete set null,
  updated_at          timestamptz not null default now(),
  updated_by          uuid references auth.users (id) on delete set null,
  row_version         integer not null default 1,
  deleted_at          timestamptz,
  constraint dashboard_layout_versions_no unique (layout_id, version_no),
  constraint dashboard_layout_versions_stamped check (status = 'draft' or published_at is not null),
  constraint dashboard_layout_versions_live_draft check (deleted_at is null or status = 'draft')
);

comment on table config.dashboard_layout_versions is 'Versions of a dashboard layout (DATABASE_DESIGN §14.1.5): draft -> published -> superseded. A published or superseded version is immutable (config.tg_dashboard_version_guard); a change is a new draft, a restore copies an earlier version into a new published one. At most one draft and one published version per layout. Published versions are read by the members of their scope; drafts and superseded versions by designers only.';
comment on column config.dashboard_layout_versions.id is 'Row id.';
comment on column config.dashboard_layout_versions.layout_id is 'The layout (config.dashboard_layouts). Fixed after insert.';
comment on column config.dashboard_layout_versions.district_id is 'Copied from the layout by the guard (null = state template), so RLS and the audit log see the scope. Fixed.';
comment on column config.dashboard_layout_versions.version_no is 'Version number, 1, 2, 3 … per layout, set by the guard (the next after every version ever created, discarded drafts included). Fixed.';
comment on column config.dashboard_layout_versions.status is 'draft (being edited; one per layout) | published (what viewers see; one per layout) | superseded (an earlier published version, kept for history and restore).';
comment on column config.dashboard_layout_versions.based_on_version_id is 'The version this one was copied from (the published one when a draft starts; the restored one on a restore; the state template''s version when a district variant starts). Fixed.';
comment on column config.dashboard_layout_versions.change_note is 'Optional note of what changed (shown in the version history).';
comment on column config.dashboard_layout_versions.published_at is 'When the version was published (stamped by the guard).';
comment on column config.dashboard_layout_versions.published_by is 'auth.users id of who published it (from the session; null for the seed).';
comment on column config.dashboard_layout_versions.record_status is 'active | inactive | merged | deleted.';
comment on column config.dashboard_layout_versions.source_system is 'Origin of the row: platform (seeded version 1) or portal (designer).';
comment on column config.dashboard_layout_versions.source_record_id is 'Stable id of a seeded version; null for designer rows.';
comment on column config.dashboard_layout_versions.created_at is 'When the version was created.';
comment on column config.dashboard_layout_versions.created_by is 'auth.users id that created the version.';
comment on column config.dashboard_layout_versions.updated_at is 'When the row was last changed.';
comment on column config.dashboard_layout_versions.updated_by is 'auth.users id that last changed the row.';
comment on column config.dashboard_layout_versions.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column config.dashboard_layout_versions.deleted_at is 'Soft-delete time: a discarded draft (only drafts are discarded).';

create unique index dashboard_layout_versions_draft_idx on config.dashboard_layout_versions (layout_id)
  where status = 'draft' and deleted_at is null;
create unique index dashboard_layout_versions_published_idx on config.dashboard_layout_versions (layout_id)
  where status = 'published' and deleted_at is null;
create unique index dashboard_layout_versions_source_idx on config.dashboard_layout_versions (source_system, source_record_id) where source_record_id is not null;
create index dashboard_layout_versions_district_idx on config.dashboard_layout_versions (district_id);

create function config.tg_dashboard_version_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_fixed text[] := array['id', 'layout_id', 'district_id', 'version_no', 'based_on_version_id', 'created_at', 'created_by',
                          'source_system', 'source_record_id'];
  v_house text[] := array['status', 'published_at', 'published_by', 'updated_at', 'updated_by', 'row_version'];
begin
  if tg_op = 'INSERT' then
    select l.district_id into new.district_id from config.dashboard_layouts l where l.id = new.layout_id;
    if not found then
      raise exception using errcode = '22023', message = 'dashboards: unknown layout';
    end if;
    perform pg_advisory_xact_lock(hashtext('config.dashboard_layout_versions'), hashtext(new.layout_id::text));
    new.version_no := coalesce((select max(v.version_no) from config.dashboard_layout_versions v where v.layout_id = new.layout_id), 0) + 1;
    if new.status <> 'draft' or new.deleted_at is not null then
      raise exception using errcode = '22023', message = 'dashboards: a version starts as a draft';
    end if;
    new.published_at := null;
    new.published_by := null;
    return new;
  end if;

  if exists (select 1 from jsonb_each(to_jsonb(new)) n where n.key = any (v_fixed) and n.value is distinct from to_jsonb(old) -> n.key) then
    raise exception using errcode = '22023', message = 'dashboards: the layout, district and number of a version are fixed';
  end if;

  if old.status in ('published', 'superseded') then
    if (to_jsonb(new) - v_house) is distinct from (to_jsonb(old) - v_house)
       or new.published_at is distinct from old.published_at or new.published_by is distinct from old.published_by then
      raise exception using errcode = '42501', message = 'dashboards: a published version is fixed; start a new draft instead';
    end if;
    if new.status is distinct from old.status and not (old.status = 'published' and new.status = 'superseded') then
      raise exception using errcode = '22023', message = 'dashboards: a published version can only be superseded';
    end if;
    return new;
  end if;

  -- old.status = 'draft'
  if old.deleted_at is not null then
    raise exception using errcode = '22023', message = 'dashboards: a discarded draft cannot change';
  end if;
  if new.status = 'superseded' then
    raise exception using errcode = '22023', message = 'dashboards: a draft is published or discarded, never superseded';
  end if;
  if new.status = 'published' then
    if new.deleted_at is not null then
      raise exception using errcode = '22023', message = 'dashboards: a discarded draft cannot be published';
    end if;
    if not exists (select 1 from config.dashboard_layout_widgets w where w.version_id = new.id and w.deleted_at is null) then
      raise exception using errcode = '22023', message = 'dashboards: a version needs at least one widget to be published';
    end if;
    new.published_at := now();
    new.published_by := auth.uid();
  else
    new.published_at := null;
    new.published_by := null;
  end if;
  return new;
end;
$$;

comment on function config.tg_dashboard_version_guard() is 'BEFORE INSERT/UPDATE on config.dashboard_layout_versions: a version starts as a draft numbered after every earlier version of its layout (district copied from the layout); layout, district, number and origin are fixed; a draft is published (needs a widget; published_at/by stamped from the session) or discarded (soft delete); a published version can only be superseded; published and superseded versions never change otherwise.';

create trigger dashboard_layout_versions_10_guard before insert or update on config.dashboard_layout_versions
  for each row execute function config.tg_dashboard_version_guard();
create trigger dashboard_layout_versions_20_housekeeping before insert or update on config.dashboard_layout_versions
  for each row execute function core.tg_row_housekeeping();
create trigger dashboard_layout_versions_90_audit after insert or update or delete on config.dashboard_layout_versions
  for each row execute function audit.tg_row_change('id', 'district_id', '');

-- ---------------------------------------------------------------------------------------------
-- 5. Widgets of a version
-- ---------------------------------------------------------------------------------------------
create table config.dashboard_layout_widgets (
  id                  uuid primary key default gen_random_uuid(),
  version_id          uuid not null references config.dashboard_layout_versions (id),
  district_id         uuid references core.districts (id),
  seq                 integer not null check (seq between 1 and 1000000),
  kind                text not null references config.dashboard_widget_kinds (code),
  size                text not null check (size in ('small', 'medium', 'large')),
  indicator_code      text references config.indicators (code),
  of_indicator_code   text references config.indicators (code),
  sub_indicator_codes text[] not null default '{}'::text[] check (cardinality(sub_indicator_codes) <= 30),
  programme_code      text references proj.programmes (code),
  settings            jsonb not null default '{}'::jsonb check (jsonb_typeof(settings) = 'object'),
  title_en            text check (title_en is null or length(title_en) <= 120),
  title_te            text check (title_te is null or length(title_te) <= 240),
  body_en             text check (body_en is null or length(body_en) <= 2000),
  body_te             text check (body_te is null or length(body_te) <= 4000),
  record_status       text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system       text not null default 'portal',
  source_record_id    text,
  created_at          timestamptz not null default now(),
  created_by          uuid references auth.users (id) on delete set null,
  updated_at          timestamptz not null default now(),
  updated_by          uuid references auth.users (id) on delete set null,
  row_version         integer not null default 1,
  deleted_at          timestamptz
);

comment on table config.dashboard_layout_widgets is 'Widgets of a layout version in display order (DATABASE_DESIGN §14.1.5): kind (config.dashboard_widget_kinds), size and which indicators, programme and settings it shows, checked by config.dashboard_widget_problem (allowed indicators only). Change only while their version is a draft. The designer arranges and chooses; it never changes a figure, trust level or source.';
comment on column config.dashboard_layout_widgets.id is 'Row id.';
comment on column config.dashboard_layout_widgets.version_id is 'The version (config.dashboard_layout_versions). Fixed after insert.';
comment on column config.dashboard_layout_widgets.district_id is 'Copied from the version by the guard (null = state template). Fixed.';
comment on column config.dashboard_layout_widgets.seq is 'Display order inside the version (unique among live widgets; moved up or down by swapping with the neighbour).';
comment on column config.dashboard_layout_widgets.kind is 'Widget kind (config.dashboard_widget_kinds.code).';
comment on column config.dashboard_layout_widgets.size is 'small | medium | large; one of the kind''s sizes. Phones show one column.';
comment on column config.dashboard_layout_widgets.indicator_code is 'Main indicator (config.indicators), when the kind shows one; shape and breakdown allowed by the kind.';
comment on column config.dashboard_layout_widgets.of_indicator_code is 'Denominator of a KPI progress bar (an indicator with breakdown none); only for kinds with of_allowed.';
comment on column config.dashboard_layout_widgets.sub_indicator_codes is 'Further indicators the widget lists, in order (count and breakdown allowed by the kind).';
comment on column config.dashboard_layout_widgets.programme_code is 'Programme (proj.programmes.code) of a KPI over an indicator with breakdown programme; required then, otherwise null.';
comment on column config.dashboard_layout_widgets.settings is 'Kind settings (keys allowed by the kind): programme_categories [codes], limit 1-50, sector_indicator code, programme_category code(s).';
comment on column config.dashboard_layout_widgets.title_en is 'Own title (English) of a table of indicators or a note.';
comment on column config.dashboard_layout_widgets.title_te is 'Own title in Telugu; null = the English title.';
comment on column config.dashboard_layout_widgets.body_en is 'Text of a note (English; plain text, shown as written, never as HTML).';
comment on column config.dashboard_layout_widgets.body_te is 'Text of a note in Telugu; null = the English text.';
comment on column config.dashboard_layout_widgets.record_status is 'active | inactive | merged | deleted.';
comment on column config.dashboard_layout_widgets.source_system is 'Origin of the row: platform (seeded version 1) or portal (designer).';
comment on column config.dashboard_layout_widgets.source_record_id is 'Id of the config.dashboard_widgets row a seeded widget was copied from; null otherwise.';
comment on column config.dashboard_layout_widgets.created_at is 'When the widget was added.';
comment on column config.dashboard_layout_widgets.created_by is 'auth.users id that added it.';
comment on column config.dashboard_layout_widgets.updated_at is 'When the row was last changed.';
comment on column config.dashboard_layout_widgets.updated_by is 'auth.users id that last changed the row.';
comment on column config.dashboard_layout_widgets.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column config.dashboard_layout_widgets.deleted_at is 'Soft-delete time: the widget was removed from the draft.';

create unique index dashboard_layout_widgets_seq_idx on config.dashboard_layout_widgets (version_id, seq) where deleted_at is null;
create unique index dashboard_layout_widgets_source_idx on config.dashboard_layout_widgets (source_system, source_record_id, version_id) where source_record_id is not null;
create index dashboard_layout_widgets_district_idx on config.dashboard_layout_widgets (district_id);

-- The database side of the widget settings panel (the portal checks the same rules with Zod first). null = valid.
create function config.dashboard_widget_problem(
  p_kind text, p_size text, p_indicator_code text, p_of_indicator_code text, p_sub_indicator_codes text[],
  p_programme_code text, p_settings jsonb, p_title_en text, p_title_te text, p_body_en text, p_body_te text)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  k      config.dashboard_widget_kinds%rowtype;
  ind    config.indicators%rowtype;
  v_code text;
  v_key  text;
  v_val  jsonb;
  v_subs text[] := coalesce(p_sub_indicator_codes, '{}'::text[]);
begin
  select * into k from config.dashboard_widget_kinds x where x.code = p_kind and x.deleted_at is null and x.record_status = 'active';
  if not found then return 'kind'; end if;
  if p_size is null or not (p_size = any (k.sizes)) then return 'size'; end if;

  -- main indicator
  if k.indicator_mode = 'none' then
    if p_indicator_code is not null then return 'indicator_not_allowed'; end if;
  else
    if p_indicator_code is null then return 'indicator_required'; end if;
    select * into ind from config.indicators i where i.code = p_indicator_code and i.deleted_at is null and i.record_status = 'active';
    if not found then return 'indicator_unknown'; end if;
    if not (ind.shape = any (k.indicator_shapes)) then return 'indicator_shape'; end if;
    if not (ind.dimension = any (k.indicator_dimensions)) then return 'indicator_dimension'; end if;
  end if;

  -- programme: exactly when a KPI-like widget shows an indicator broken down by programme
  if k.indicator_mode = 'required' and ind.dimension = 'programme' and 'none' = any (k.indicator_dimensions) then
    if p_programme_code is null then return 'programme_required'; end if;
    if not exists (select 1 from proj.programmes p where p.code = p_programme_code and p.deleted_at is null and p.record_status = 'active') then
      return 'programme_unknown';
    end if;
  elsif p_programme_code is not null then
    return 'programme_not_allowed';
  end if;

  -- denominator
  if p_of_indicator_code is not null then
    if not k.of_allowed then return 'of_not_allowed'; end if;
    if not exists (select 1 from config.indicators i where i.code = p_of_indicator_code and i.deleted_at is null
                     and i.record_status = 'active' and i.dimension = 'none') then
      return 'of_unknown';
    end if;
  end if;

  -- sub-indicators
  if cardinality(v_subs) < k.sub_min or cardinality(v_subs) > k.sub_max then return 'sub_count'; end if;
  if (select count(distinct s) from unnest(v_subs) s) <> cardinality(v_subs) then return 'sub_duplicate'; end if;
  foreach v_code in array v_subs loop
    if not exists (select 1 from config.indicators i where i.code = v_code and i.deleted_at is null and i.record_status = 'active') then
      return 'sub_unknown';
    end if;
    if not exists (select 1 from config.indicators i where i.code = v_code and i.dimension = any (k.sub_dimensions)) then
      return 'sub_dimension';
    end if;
  end loop;

  -- settings
  if p_settings is null or jsonb_typeof(p_settings) <> 'object' then return 'setting_value'; end if;
  for v_key, v_val in select e.key, e.value from jsonb_each(p_settings) e loop
    if not (v_key = any (k.settings_keys)) then return 'setting_unknown'; end if;
    case v_key
      when 'programme_categories', 'programme_category' then
        if jsonb_typeof(v_val) = 'string' then v_val := jsonb_build_array(v_val); end if;
        if jsonb_typeof(v_val) <> 'array' or jsonb_array_length(v_val) = 0 or jsonb_array_length(v_val) > 10 then return 'setting_value'; end if;
        if exists (select 1 from jsonb_array_elements(v_val) c
                    where jsonb_typeof(c) <> 'string'
                       or not exists (select 1 from proj.programmes p where p.category_code = c #>> '{}' and p.deleted_at is null)) then
          return 'setting_value';
        end if;
      when 'limit' then
        if jsonb_typeof(v_val) <> 'number' or (v_val #>> '{}')::numeric <> trunc((v_val #>> '{}')::numeric)
           or (v_val #>> '{}')::numeric not between 1 and 50 then
          return 'setting_value';
        end if;
      when 'sector_indicator' then
        if jsonb_typeof(v_val) <> 'string' or not exists (
             select 1 from config.indicators i where i.code = v_val #>> '{}' and i.dimension = 'sector'
                and i.deleted_at is null and i.record_status = 'active') then
          return 'setting_value';
        end if;
      else
        return 'setting_unknown';
    end case;
  end loop;
  foreach v_key in array k.settings_required loop
    if not (p_settings ? v_key) then return 'setting_required'; end if;
  end loop;

  -- own title and text body
  if k.title_mode = 'none' and (nullif(btrim(p_title_en), '') is not null or nullif(btrim(p_title_te), '') is not null) then
    return 'title_not_allowed';
  end if;
  if k.title_mode = 'required' and nullif(btrim(p_title_en), '') is null then return 'title_required'; end if;
  if k.body_mode = 'none' and (nullif(btrim(p_body_en), '') is not null or nullif(btrim(p_body_te), '') is not null) then
    return 'body_not_allowed';
  end if;
  if k.body_mode = 'required' and nullif(btrim(p_body_en), '') is null then return 'body_required'; end if;
  return null;
end;
$$;

comment on function config.dashboard_widget_problem(text, text, text, text, text[], text, jsonb, text, text, text, text) is 'Checks a widget against the catalogue (config.dashboard_widget_kinds) and the live registries (config.indicators, proj.programmes): null when valid, else kind | size | indicator_required | indicator_not_allowed | indicator_unknown | indicator_shape | indicator_dimension | programme_required | programme_unknown | programme_not_allowed | of_not_allowed | of_unknown | sub_count | sub_duplicate | sub_unknown | sub_dimension | setting_unknown | setting_value | setting_required | title_not_allowed | title_required | body_not_allowed | body_required. Used by the widget guard; the portal mirrors it with Zod.';

revoke execute on function config.dashboard_widget_problem(text, text, text, text, text[], text, jsonb, text, text, text, text) from public;
grant execute on function config.dashboard_widget_problem(text, text, text, text, text[], text, jsonb, text, text, text, text) to authenticated, service_role;

create function config.tg_dashboard_widget_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_version config.dashboard_layout_versions%rowtype;
  v_problem text;
  v_max     integer;
begin
  if tg_op = 'UPDATE' and (new.version_id is distinct from old.version_id or new.district_id is distinct from old.district_id
                           or new.source_system is distinct from old.source_system or new.source_record_id is distinct from old.source_record_id) then
    raise exception using errcode = '22023', message = 'dashboards: a widget stays in its version';
  end if;
  if tg_op = 'UPDATE' and old.deleted_at is not null then
    raise exception using errcode = '22023', message = 'dashboards: a removed widget cannot change';
  end if;
  select * into v_version from config.dashboard_layout_versions v where v.id = new.version_id;
  if not found then
    raise exception using errcode = '22023', message = 'dashboards: unknown version';
  end if;
  if v_version.status <> 'draft' or v_version.deleted_at is not null then
    raise exception using errcode = '42501', message = 'dashboards: widgets change only in a draft; a published version is fixed';
  end if;
  new.district_id := v_version.district_id;
  if new.deleted_at is not null then
    return new; -- removing a widget from the draft
  end if;
  new.title_en := nullif(btrim(new.title_en), '');
  new.title_te := nullif(btrim(new.title_te), '');
  new.body_en := nullif(btrim(new.body_en), '');
  new.body_te := nullif(btrim(new.body_te), '');
  v_problem := config.dashboard_widget_problem(new.kind, new.size, new.indicator_code, new.of_indicator_code, new.sub_indicator_codes,
                                               new.programme_code, new.settings, new.title_en, new.title_te, new.body_en, new.body_te);
  if v_problem is not null then
    raise exception using errcode = '22023', message = format('dashboards: the widget is not valid (%s)', v_problem);
  end if;
  if (select count(*) from config.dashboard_layout_widgets w
       where w.version_id = new.version_id and w.deleted_at is null and w.id <> new.id) >= 40 then
    raise exception using errcode = '22023', message = 'dashboards: the widget is not valid (too_many_widgets)';
  end if;
  select k.max_per_layout into v_max from config.dashboard_widget_kinds k where k.code = new.kind;
  if v_max is not null and (select count(*) from config.dashboard_layout_widgets w
                             where w.version_id = new.version_id and w.deleted_at is null and w.kind = new.kind and w.id <> new.id) >= v_max then
    raise exception using errcode = '22023', message = 'dashboards: the widget is not valid (too_many)';
  end if;
  return new;
end;
$$;

comment on function config.tg_dashboard_widget_guard() is 'BEFORE INSERT/UPDATE on config.dashboard_layout_widgets: a widget changes only while its version is a live draft (42501 otherwise); district copied from the version; version and origin fixed; a live widget must pass config.dashboard_widget_problem, at most 40 per version and the kind''s max_per_layout (22023 with the problem code). Removing (deleted_at) skips the content check.';

create trigger dashboard_layout_widgets_10_guard before insert or update on config.dashboard_layout_widgets
  for each row execute function config.tg_dashboard_widget_guard();
create trigger dashboard_layout_widgets_20_housekeeping before insert or update on config.dashboard_layout_widgets
  for each row execute function core.tg_row_housekeeping();
create trigger dashboard_layout_widgets_90_audit after insert or update or delete on config.dashboard_layout_widgets
  for each row execute function audit.tg_row_change('id', 'district_id', '');

-- ---------------------------------------------------------------------------------------------
-- 6. RLS
-- ---------------------------------------------------------------------------------------------
create function authz.dashboard_version_visible(p_version_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from config.dashboard_layout_versions v
     where v.id = p_version_id and v.deleted_at is null
       and ((v.status = 'published' and authz.can_read_setting(v.district_id)) or authz.can_design_dashboard(v.district_id)));
$$;

comment on function authz.dashboard_version_visible(uuid) is 'Read rule for a layout version and its widgets: a published version for the members of its scope (authz.can_read_setting: members for the state template, the district''s reach for a variant); drafts and superseded versions for designers of that scope (authz.can_design_dashboard).';

revoke execute on function authz.dashboard_version_visible(uuid) from public;
grant execute on function authz.dashboard_version_visible(uuid) to authenticated, service_role;

alter table config.dashboard_layouts enable row level security;
create policy dashboard_layouts_select on config.dashboard_layouts for select to authenticated
  using (authz.can_read_setting(district_id) or authz.can_design_dashboard(district_id));
create policy dashboard_layouts_insert on config.dashboard_layouts for insert to authenticated
  with check (authz.can_design_dashboard(district_id));
create policy dashboard_layouts_update on config.dashboard_layouts for update to authenticated
  using (authz.can_design_dashboard(district_id)) with check (authz.can_design_dashboard(district_id));

alter table config.dashboard_layout_versions enable row level security;
create policy dashboard_layout_versions_select on config.dashboard_layout_versions for select to authenticated
  using ((status = 'published' and deleted_at is null and authz.can_read_setting(district_id)) or authz.can_design_dashboard(district_id));
create policy dashboard_layout_versions_insert on config.dashboard_layout_versions for insert to authenticated
  with check (authz.can_design_dashboard(district_id));
create policy dashboard_layout_versions_update on config.dashboard_layout_versions for update to authenticated
  using (authz.can_design_dashboard(district_id)) with check (authz.can_design_dashboard(district_id));

alter table config.dashboard_layout_widgets enable row level security;
create policy dashboard_layout_widgets_select on config.dashboard_layout_widgets for select to authenticated
  using (authz.dashboard_version_visible(version_id));
create policy dashboard_layout_widgets_insert on config.dashboard_layout_widgets for insert to authenticated
  with check (authz.can_design_dashboard(district_id));
create policy dashboard_layout_widgets_update on config.dashboard_layout_widgets for update to authenticated
  using (authz.can_design_dashboard(district_id)) with check (authz.can_design_dashboard(district_id));

grant select, insert, update on config.dashboard_layouts, config.dashboard_layout_versions, config.dashboard_layout_widgets to authenticated;
grant all on config.dashboard_layouts, config.dashboard_layout_versions, config.dashboard_layout_widgets to service_role;

-- ---------------------------------------------------------------------------------------------
-- 7. Today's layouts as version 1 of the state templates
-- ---------------------------------------------------------------------------------------------
create function config.dashboard_seed_layouts()
returns integer
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  d         record;
  v_layout  uuid;
  v_version uuid;
  v_count   integer := 0;
begin
  for d in select db.id, db.key from config.dashboards db
            where db.placement = 'home' and db.deleted_at is null and db.record_status = 'active'
              and exists (select 1 from config.dashboard_widgets w where w.dashboard_id = db.id and w.deleted_at is null and w.record_status = 'active')
              and not exists (select 1 from config.dashboard_layouts l where l.dashboard_id = db.id and l.district_id is null and l.deleted_at is null)
            order by db.priority, db.key loop
    insert into config.dashboard_layouts (dashboard_id, district_id, source_system, source_record_id)
    values (d.id, null, 'platform', 'dashboard:' || d.key)
    returning id into v_layout;
    insert into config.dashboard_layout_versions (layout_id, source_system, source_record_id, change_note)
    values (v_layout, 'platform', 'dashboard:' || d.key || ':v1', 'The District overview as configured before the designer (config.dashboard_widgets).')
    returning id into v_version;
    insert into config.dashboard_layout_widgets (version_id, seq, kind, size, indicator_code, of_indicator_code, sub_indicator_codes,
                                                 programme_code, settings, source_system, source_record_id)
    select v_version, w.seq, w.kind, k.default_size, w.indicator_code, w.of_indicator_code, w.sub_indicator_codes, w.programme_code,
           w.settings, 'platform', w.id::text
      from config.dashboard_widgets w
      join config.dashboard_widget_kinds k on k.code = w.kind
     where w.dashboard_id = d.id and w.deleted_at is null and w.record_status = 'active'
     order by w.seq;
    update config.dashboard_layout_versions set status = 'published' where id = v_version;
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

comment on function config.dashboard_seed_layouts() is 'Insert-if-missing: for every live home dashboard with widgets and no state template layout yet, a state template whose published version 1 is a copy of its config.dashboard_widgets (each widget at its kind''s default size). Run by this migration and by the seed (30_programmes_reference.sql), so today''s District overview is "version 1". Owner only.';

revoke execute on function config.dashboard_seed_layouts() from public;

select config.dashboard_seed_layouts();
