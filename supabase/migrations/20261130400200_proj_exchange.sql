-- Modules: projects + schemes + programmes · Data Exchange targets on the project spine (DATABASE_DESIGN §9.1.1,
-- §14.1.1-§14.1.4; ADR-17; OPEN_DECISIONS #108, #280-#299). Four templates and three sets of target functions:
--   proj.women_entrepreneur  units of the published women-entrepreneur project type: the SHG by official code or by name
--                            + village, sector and activity, credit; the stage reached becomes ONE accepted import event
--                            per step, each with its own date (OPEN_DECISIONS #108). No member name or personal data.
--   proj.target              proj.targets: programme x place (district or mandal) x financial year (x quarter); trust
--                            reported; committing needs proj.target.set and the delegated capability target.set.
--   proj.figure              proj.aggregate_reports, long layout: indicator, programme / sector, place, value or target +
--                            achieved, as-of date, source note (required); trust reported.
--   proj.figure_pair         proj.aggregate_reports, the DRDA's mandal-wise "target & achievement" layout: Mandal | Target
--                            members | Target amount | Achievement members | Achievement amount, with the two indicators,
--                            the programme, the as-of date and the source given once for the file (fixed values, ADR-25 note).
-- Never silently overwrite (ADR-25): a different value for an existing target or figure is a conflict; for a figure,
-- "use the file" corrects a REPORTED figure in place and records a NEW reported figure next to a verified one (a verified
-- figure is never changed). Writes run with the committer's session (the targets' and figures' guards accept rows of a
-- batch that is being committed, exchange.write_allowed); spine events are system events (exchange.session_suspend).
-- The guards proj.tg_target_guard and proj.tg_aggregate_guard are replaced with the same behaviour plus that one case.

-- ---------------------------------------------------------------------------------------------
-- Guards: accept import rows of a batch that is being committed (otherwise unchanged)
-- ---------------------------------------------------------------------------------------------
create or replace function proj.tg_target_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid  uuid := auth.uid();
  v_prog proj.programmes%rowtype;
  v_unit text;
  v_key  text[] := array['district_id', 'programme_id', 'geo_unit_id', 'financial_year', 'quarter', 'unit',
                         'source_system', 'source_record_id', 'import_batch_id', 'data_class'];
begin
  if tg_op = 'UPDATE' and v_uid is not null then
    if (select jsonb_object_agg(k, to_jsonb(new) -> k) from unnest(v_key) k)
       is distinct from (select jsonb_object_agg(k, to_jsonb(old) -> k) from unnest(v_key) k) then
      raise exception using errcode = '42501', message = 'targets: the scheme, place and period of a target cannot change; set a new target instead';
    end if;
    if (new.target_value, new.source_note_en, new.source_note_te, new.record_status, new.deleted_at)
       is distinct from (old.target_value, old.source_note_en, old.source_note_te, old.record_status, old.deleted_at)
       and not (authz.can('proj.target.set', new.district_id, new.geo_path) and authz.delegated('target.set', new.district_id)) then
      raise exception using errcode = '42501', message = 'targets: changing a target needs proj.target.set (delegated target.set)';
    end if;
  end if;

  select * into v_prog from proj.programmes p where p.id = new.programme_id and p.deleted_at is null;
  if not found then
    raise exception using errcode = '23503', message = 'targets: unknown programme';
  end if;
  select i.unit into v_unit from config.indicators i where i.code = v_prog.measure_indicator_code and i.deleted_at is null;
  if v_unit is null then
    raise exception using errcode = '22023', message = 'targets: this scheme has no measure yet, so no target can be set';
  end if;
  if tg_op = 'INSERT' then
    new.unit := v_unit;
  end if;
  if new.unit = 'count' and new.target_value <> trunc(new.target_value) then
    raise exception using errcode = '22023', message = 'targets: a count target is a whole number';
  end if;
  if new.unit = 'percent' and new.target_value > 100 then
    raise exception using errcode = '22023', message = 'targets: a percentage target is at most 100';
  end if;
  if new.geo_unit_id is not null and not exists (
       select 1 from geo.geo_units g
        where g.id = new.geo_unit_id and g.district_id = new.district_id and g.level = 'mandal'
          and g.deleted_at is null and g.valid_to is null) then
    raise exception using errcode = '22023', message = 'targets: a target is for the district or one of its mandals';
  end if;
  if tg_op = 'INSERT' and v_uid is not null then
    -- Portal rows are source_system portal; an approved import stamps its batch while that batch is being committed.
    if (new.source_system <> 'portal' or new.import_batch_id is not null)
       and not exchange.write_allowed(new.import_batch_id, new.source_system, new.district_id, 'proj.targets') then
      raise exception using errcode = '42501', message = 'targets: targets set in the portal have source_system portal';
    end if;
    if not exists (select 1 from proj.programme_districts pd
                    where pd.district_id = new.district_id and pd.programme_id = new.programme_id
                      and pd.status = 'enabled' and pd.deleted_at is null) then
      raise exception using errcode = '22023', message = 'targets: enable the scheme for the district first';
    end if;
  end if;
  return new;
end;
$$;

comment on function proj.tg_target_guard() is 'BEFORE INSERT/UPDATE on proj.targets: the programme needs a measure indicator (unit copied from it on insert; whole counts; % <= 100); the place is the district or one of its current mandals; signed-in users insert portal rows (or rows of a Data Exchange batch while it is being committed, exchange.write_allowed) for programmes enabled in the district only, cannot change place, programme, period or unit afterwards, and change values only with proj.target.set plus delegated target.set. The trust ladder is core.tg_trust_verify_guard.';

create or replace function proj.tg_aggregate_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid       uuid := auth.uid();
  -- What a correction may change, what a withdrawal may change, and what the triggers maintain.
  v_content   text[] := array['value', 'target_value', 'achieved_value', 'as_of', 'period_label', 'source_note_en', 'source_note_te'];
  v_withdraw  text[] := array['record_status', 'withdrawn_at', 'withdrawn_by', 'withdrawn_reason'];
  v_system    text[] := array['trust_level', 'verified_by', 'verified_at', 'created_at', 'created_by', 'updated_at',
                              'updated_by', 'row_version', 'corrected_at', 'corrected_by'];
  v_corrects  boolean;
  v_withdraws boolean;
  v_verifies  boolean;
begin
  if tg_op = 'UPDATE' then
    if v_uid is not null then
      if old.trust_level = 'reference' then
        raise exception using errcode = '42501', message = 'figures: reference figures are read-only';
      end if;
      if old.record_status <> 'active' or old.deleted_at is not null then
        raise exception using errcode = '42501', message = 'figures: a withdrawn figure cannot be changed; record a new figure instead';
      end if;
      -- Indicator, place, breakdown, unit, capture date, source system and quality flag never change after insert.
      if (to_jsonb(new) - (v_content || v_withdraw || v_system)) is distinct from (to_jsonb(old) - (v_content || v_withdraw || v_system)) then
        raise exception using errcode = '42501', message = 'figures: a recorded figure keeps its indicator, place and breakdown; record a new figure instead';
      end if;
      v_corrects := (select jsonb_object_agg(k, to_jsonb(new) -> k) from unnest(v_content) k)
                    is distinct from (select jsonb_object_agg(k, to_jsonb(old) -> k) from unnest(v_content) k);
      v_withdraws := new.record_status is distinct from old.record_status;
      v_verifies := new.trust_level is distinct from old.trust_level;
      if (v_corrects::int + v_withdraws::int + v_verifies::int) > 1 then
        raise exception using errcode = '42501', message = 'figures: correct, withdraw or verify, one step at a time';
      end if;

      if v_verifies then
        if not (old.trust_level = 'reported' and new.trust_level = 'verified') then
          raise exception using errcode = '42501', message = 'figures: only reported -> verified is possible here';
        end if;
        if not authz.can('proj.aggregate.verify', new.district_id, new.geo_path) then
          raise exception using errcode = '42501', message = 'figures: verifying needs proj.aggregate.verify';
        end if;
        if old.created_by is not distinct from v_uid then
          raise exception using errcode = '42501', message = 'figures: you cannot verify a figure you recorded';
        end if;
        if old.corrected_by is not distinct from v_uid then
          raise exception using errcode = '42501', message = 'figures: you cannot verify a figure you corrected';
        end if;
        new.verified_by := v_uid;
        new.verified_at := now();
      else
        new.verified_by := old.verified_by;
        new.verified_at := old.verified_at;
      end if;

      if v_corrects then
        if old.trust_level <> 'reported' then
          raise exception using errcode = '42501', message = 'figures: only a reported figure can be corrected; record a new figure instead';
        end if;
        if not authz.can('proj.aggregate.create', new.district_id, new.geo_path) then
          raise exception using errcode = '42501', message = 'figures: correcting a figure needs proj.aggregate.create';
        end if;
        perform proj.aggregate_check_values(new.indicator_code, new.programme_id, new.sector_code, new.value,
                                            new.target_value, new.achieved_value);
        if new.as_of > (now() at time zone 'Asia/Kolkata')::date then
          raise exception using errcode = '22023', message = 'figures: the as-of date cannot be in the future';
        end if;
        new.corrected_by := v_uid;
        new.corrected_at := now();
      else
        new.corrected_by := old.corrected_by;
        new.corrected_at := old.corrected_at;
      end if;

      if v_withdraws then
        if new.record_status <> 'inactive' then
          raise exception using errcode = '42501', message = 'figures: a figure can only be withdrawn here';
        end if;
        if length(btrim(coalesce(new.withdrawn_reason, ''))) < 3 then
          raise exception using errcode = '22023', message = 'figures: withdrawing a figure needs a reason';
        end if;
        if not (authz.can('proj.aggregate.verify', new.district_id, new.geo_path)
                or (old.trust_level = 'reported' and authz.can('proj.aggregate.create', new.district_id, new.geo_path))) then
          raise exception using errcode = '42501', message = 'figures: withdrawing needs proj.aggregate.create (reported) or proj.aggregate.verify';
        end if;
        new.withdrawn_reason := btrim(new.withdrawn_reason);
        new.withdrawn_by := v_uid;
        new.withdrawn_at := now();
      else
        new.withdrawn_reason := old.withdrawn_reason;
        new.withdrawn_by := old.withdrawn_by;
        new.withdrawn_at := old.withdrawn_at;
      end if;
    end if;
    return new;
  end if;

  -- INSERT
  new.unit := proj.aggregate_check_values(new.indicator_code, new.programme_id, new.sector_code, new.value,
                                          new.target_value, new.achieved_value);
  if v_uid is not null then
    -- Staff enter reported figures from the portal (or through a Data Exchange batch while it is being committed);
    -- reference figures come only from the seed / approved system loads.
    if new.trust_level is distinct from 'reported'::core.trust_level then
      raise exception using errcode = '42501', message = 'figures: a new figure starts as reported';
    end if;
    if (new.source_system <> 'portal' or new.import_batch_id is not null)
       and not exchange.write_allowed(new.import_batch_id, new.source_system, new.district_id, 'proj.aggregate_reports') then
      raise exception using errcode = '42501', message = 'figures: figures entered in the portal have source_system portal';
    end if;
    if new.as_of > (now() at time zone 'Asia/Kolkata')::date then
      raise exception using errcode = '22023', message = 'figures: the as-of date cannot be in the future';
    end if;
    if new.record_status <> 'active' then
      raise exception using errcode = '42501', message = 'figures: a new figure starts active';
    end if;
    new.verified_by := null;
    new.verified_at := null;
    new.quality_flag := null;
    new.quality_note_en := null;
    new.corrected_by := null;
    new.corrected_at := null;
    new.withdrawn_by := null;
    new.withdrawn_at := null;
    new.withdrawn_reason := null;
  end if;
  return new;
end;
$$;

comment on function proj.tg_aggregate_guard() is 'BEFORE INSERT/UPDATE on proj.aggregate_reports: values must match the indicator (proj.aggregate_check_values; unit from the indicator). A signed-in user inserts only active reported rows with source_system portal, or rows of a Data Exchange batch while it is being committed (exchange.write_allowed); no future as-of date, no quality flag. Reference and withdrawn rows are read-only; indicator, place and breakdown never change. One step per update: correct a REPORTED row in place (value, as-of, period, source; proj.aggregate.create; corrected_by/at from the session), withdraw it with a reason (record_status inactive; reported: proj.aggregate.create or .verify, verified: .verify; withdrawn_by/at from the session), or verify it (reported -> verified; proj.aggregate.verify; not the creator, not the last corrector). System loads (no session) are not restricted.';

-- ---------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------
-- Value of a cell in the target unit: ₹ lakh in the file becomes ₹ crore (÷ 100) when the measure is in ₹ crore.
create function proj.exchange_scale(p_value numeric, p_file_unit text, p_unit text)
returns numeric
language sql
immutable
set search_path = ''
as $$ select case when p_value is null then null when p_file_unit = 'inr_lakh' and p_unit = 'inr_crore' then p_value / 100 else p_value end $$;

comment on function proj.exchange_scale(numeric, text, text) is 'A file value in the unit of the indicator or measure: ₹ lakh in the file is ₹ crore ÷ 100 (DRDA sheets state some amounts in lakh, docs/data/DRDA_VIZIANAGARAM_2026-11-26.md §3); otherwise unchanged.';

-- Problem with a file unit for an indicator / measure unit: null = fine.
create function proj.exchange_unit_problem(p_file_unit text, p_unit text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case when p_file_unit is null or p_file_unit = p_unit or (p_file_unit = 'inr_lakh' and p_unit = 'inr_crore') then null
              else 'unit_mismatch' end
$$;

comment on function proj.exchange_unit_problem(text, text) is 'unit_mismatch unless the file unit is empty, the same as the indicator / measure unit, or ₹ lakh for a ₹ crore measure.';

-- Problem with a value in a unit: whole counts, percentages at most 100.
create function proj.exchange_value_problem(p_value numeric, p_unit text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case when p_value is null then null
              when p_unit = 'count' and p_value <> trunc(p_value) then 'whole_number'
              when p_unit = 'percent' and p_value > 100 then 'percent_range' end
$$;

comment on function proj.exchange_value_problem(numeric, text) is 'whole_number (a count with decimals) | percent_range (a percentage above 100) | null.';

-- A financial year as written (2026-27, 2026-2027, 2026/27) in the canonical YYYY-YY form, or null.
create function proj.exchange_financial_year(p_text text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case when proj.valid_financial_year(v) then v end
    from (select regexp_replace(btrim(coalesce(p_text, '')), '^(20[0-9]{2})\s*[-/–]\s*(?:20)?([0-9]{2})$', '\1-\2') as v) x
$$;

comment on function proj.exchange_financial_year(text) is 'Financial year written 2026-27, 2026-2027 or 2026/27 as YYYY-YY (proj.valid_financial_year), else null.';

-- Spine events of an import: one accepted status change per step, each with its own date, as SYSTEM events (no session
-- user: no review step, the stage order still applies; OPEN_DECISIONS #108). The session is restored afterwards.
create function proj.exchange_write_steps(p_batch exchange.import_batches, p_project_id uuid, p_unit_id uuid, p_steps jsonb,
                                          p_reason text default null, p_note text default null)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_saved jsonb;
  s       jsonb;
  v_n     integer := 0;
begin
  if p_steps is null or jsonb_array_length(p_steps) = 0 then
    return 0;
  end if;
  v_saved := exchange.session_suspend();
  for s in select e from jsonb_array_elements(p_steps) e loop
    insert into proj.events (project_id, unit_id, district_id, kind, to_stage, reason_code, note, occurred_at, actor_type, source,
                             review_state, source_system, import_batch_id)
    values (p_project_id, p_unit_id, p_batch.district_id, 'status_change', s ->> 'stage', p_reason,
            left(coalesce(p_note, 'Imported from ' || p_batch.file_name), 2000),
            ((s ->> 'on')::date + time '12:00') at time zone 'Asia/Kolkata', 'import', 'import', 'auto_accepted',
            p_batch.external_system, p_batch.id);
    v_n := v_n + 1;
  end loop;
  perform exchange.session_resume(v_saved);
  return v_n;
end;
$$;

comment on function proj.exchange_write_steps(exchange.import_batches, uuid, uuid, jsonb, text, text) is 'Writes the stage history of an imported unit: per step {stage, on} one auto-accepted status_change event dated at noon IST of its day, actor and source import, as a system event (exchange.session_suspend; proj.tg_event_guard still checks the stage order). Called only by the security-definer target functions after their permission checks.';

revoke execute on function proj.exchange_scale(numeric, text, text), proj.exchange_unit_problem(text, text),
  proj.exchange_value_problem(numeric, text), proj.exchange_financial_year(text),
  proj.exchange_write_steps(exchange.import_batches, uuid, uuid, jsonb, text, text) from public;
grant execute on function proj.exchange_scale(numeric, text, text), proj.exchange_unit_problem(text, text),
  proj.exchange_value_problem(numeric, text), proj.exchange_financial_year(text) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Women-entrepreneur units: stage
-- ---------------------------------------------------------------------------------------------
create function proj.exchange_unit_stage(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch    exchange.import_batches%rowtype := exchange.stage_batch(p_batch_id);
  v_type     text;
  v_today    date := (now() at time zone 'Asia/Kolkata')::date;
  r          record;
  m          jsonb;
  v_errors   jsonb;
  v_n        integer;
  v_project_id uuid;
  v_project_path extensions.ltree;
  v_template jsonb;
  v_mandal   uuid;
  v_mpath    extensions.ltree;
  v_village  uuid;
  v_place    uuid;
  v_ppath    extensions.ltree;
  v_shg      inst.institutions%rowtype;
  v_sector   text;
  v_credit   uuid;
  v_stage_seq integer;
  v_stage_exc boolean;
  v_reach    integer;
  v_cur_seq  integer;
  v_steps    jsonb;
  v_prev     date;
  v_on       date;
  st         record;
  v_unit     proj.units%rowtype;
  v_cur_shg_id uuid;
  v_cur_shg_label text;
  v_kind     text;
  v_cands    jsonb;
  v_changes  jsonb;
  v_action   text;
  v_label    text;
  v_exc      boolean;
begin
  select t.params ->> 'project_type' into v_type from exchange.templates t where t.code = v_batch.template_code;
  if v_type is null then
    raise exception using errcode = '22023', message = 'exchange: the template has no project type';
  end if;

  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id order by x.row_no loop
    m := r.mapped;
    v_errors := r.errors;
    v_project_id := null; v_project_path := null; v_template := null; v_mandal := null; v_mpath := null; v_village := null; v_place := null; v_ppath := null; v_shg := null;
    v_sector := null; v_credit := null; v_stage_seq := null; v_stage_exc := null; v_reach := 1; v_cur_seq := null; v_steps := '[]'::jsonb; v_unit := null;
    v_cur_shg_id := null; v_cur_shg_label := null; v_kind := 'none'; v_cands := '[]'::jsonb; v_changes := '[]'::jsonb; v_action := null; v_exc := false;

    -- The project (of the template's project type) by code, else the district's only open one.
    if m ? 'project_code' then
      select p.id, p.geo_path, t.template into v_project_id, v_project_path, v_template
        from proj.projects p join proj.project_types t on t.id = p.project_type_id
       where p.district_id = v_batch.district_id and p.deleted_at is null and upper(p.code) = upper(m ->> 'project_code') and t.code = v_type;
      if v_project_id is null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'project_code', 'code', 'project_not_found'));
      end if;
    else
      select count(*) into v_n from proj.projects p join proj.project_types t on t.id = p.project_type_id
       where p.district_id = v_batch.district_id and p.deleted_at is null and t.code = v_type and p.canonical_status not in ('closed', 'cancelled');
      if v_n = 1 then
        select p.id, p.geo_path, t.template into v_project_id, v_project_path, v_template
          from proj.projects p join proj.project_types t on t.id = p.project_type_id
         where p.district_id = v_batch.district_id and p.deleted_at is null and t.code = v_type and p.canonical_status not in ('closed', 'cancelled');
      else
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'project_code', 'code', case when v_n = 0 then 'project_required' else 'project_ambiguous' end));
      end if;
    end if;

    -- Place: mandal (required) and village within it.
    if m ? 'mandal' then
      select g.unit_id, g.matches into v_mandal, v_n from exchange.geo_match(v_batch.district_id, 'mandal', null, m ->> 'mandal') g;
      if v_mandal is null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'mandal', 'code', case when v_n = 0 then 'mandal_not_found' else 'mandal_ambiguous' end));
      else
        select g.path into v_mpath from geo.geo_units g where g.id = v_mandal;
      end if;
    end if;
    if m ? 'village' and v_mandal is not null then
      select g.unit_id, g.matches into v_village, v_n from exchange.geo_match(v_batch.district_id, 'village', v_mpath, m ->> 'village') g;
      if v_village is null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'village', 'code', case when v_n = 0 then 'village_not_found' else 'village_ambiguous' end));
      end if;
    end if;
    v_place := coalesce(v_village, v_mandal);
    if v_place is not null then
      select g.path into v_ppath from geo.geo_units g where g.id = v_place;
      if v_project_id is not null and not (v_ppath operator(extensions.<@) v_project_path) then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'mandal', 'code', 'outside_project'));
      end if;
    end if;

    -- The SHG: official code, else name + village (never by name alone). Its type must allow enterprise links.
    if m ? 'shg_code' then
      select count(*) into v_n from inst.institutions i join inst.institution_types t on t.code = i.type_code
       where i.district_id = v_batch.district_id and i.deleted_at is null and lower(i.official_code) = lower(m ->> 'shg_code')
         and 'proj_enterprise_shg' = any (t.link_roles);
      if v_n = 1 then
        select i.* into v_shg from inst.institutions i join inst.institution_types t on t.code = i.type_code
         where i.district_id = v_batch.district_id and i.deleted_at is null and lower(i.official_code) = lower(m ->> 'shg_code')
           and 'proj_enterprise_shg' = any (t.link_roles);
      else
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'shg_code', 'code', case when v_n = 0 then 'shg_not_found' else 'shg_ambiguous' end));
      end if;
    elsif m ? 'shg_name' then
      if v_village is null then
        if not exists (select 1 from jsonb_array_elements(v_errors) e where e ->> 'column' in ('mandal', 'village')) then
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'village', 'code', 'shg_needs_village'));
        end if;
      else
        select count(*) into v_n from inst.institutions i join inst.institution_types t on t.code = i.type_code
         where i.district_id = v_batch.district_id and i.deleted_at is null and i.geo_unit_id = v_village
           and (exchange.norm_name(i.name_en) = exchange.norm_name(m ->> 'shg_name') or exchange.norm_name(i.name_te) = exchange.norm_name(m ->> 'shg_name'))
           and 'proj_enterprise_shg' = any (t.link_roles);
        if v_n = 1 then
          select i.* into v_shg from inst.institutions i join inst.institution_types t on t.code = i.type_code
           where i.district_id = v_batch.district_id and i.deleted_at is null and i.geo_unit_id = v_village
             and (exchange.norm_name(i.name_en) = exchange.norm_name(m ->> 'shg_name') or exchange.norm_name(i.name_te) = exchange.norm_name(m ->> 'shg_name'))
             and 'proj_enterprise_shg' = any (t.link_roles);
        else
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'shg_name', 'code', case when v_n = 0 then 'shg_not_found' else 'shg_ambiguous' end));
        end if;
      end if;
    else
      v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'shg_code', 'code', 'shg_required'));
    end if;
    if v_shg.id is not null and v_shg.status not in ('active', 'dormant') then
      v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', case when m ? 'shg_code' then 'shg_code' else 'shg_name' end, 'code', 'institution_closed'));
    end if;

    -- Sector of the project type (code or name), credit fund line, start date.
    if v_project_id is not null and m ? 'sector' then
      select s ->> 'code' into v_sector from jsonb_array_elements(coalesce(v_template #> '{unit,sectors}', '[]'::jsonb)) s
       where lower(s ->> 'code') = lower(replace(m ->> 'sector', ' ', '_')) or lower(s ->> 'name_en') = lower(m ->> 'sector')
          or (s ->> 'name_te') = (m ->> 'sector')
       limit 1;
      if v_sector is null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'sector', 'code', 'sector_not_found'));
      end if;
    end if;
    if m ? 'credit_fund_line' then
      select p.id into v_credit from proj.programmes p where lower(p.code) = lower(m ->> 'credit_fund_line') and p.deleted_at is null;
      if v_credit is null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'credit_fund_line', 'code', 'programme_not_found'));
      end if;
    end if;
    if (m ->> 'start_date')::date > v_today then
      v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'start_date', 'code', 'future'));
    end if;

    -- Stage reached: the stage column, else the furthest step with a date; only forward stages are imported.
    if v_project_id is not null then
      if m ? 'stage' then
        select s.seq, s.is_exception into v_stage_seq, v_stage_exc from proj.stage_list(v_template, 'unit') s
         where lower(s.code) = lower(replace(m ->> 'stage', ' ', '_')) or lower(s.name_en) = lower(m ->> 'stage') or s.name_te = (m ->> 'stage')
         limit 1;
        if v_stage_exc is null then
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'stage', 'code', 'stage_not_found'));
        elsif v_stage_exc then
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'stage', 'code', 'stage_not_importable'));
        else
          v_reach := v_stage_seq;
        end if;
      else
        select coalesce(max(s.seq), 1) into v_reach from proj.stage_list(v_template, 'unit') s
         where not s.is_exception and m ? (s.code || '_on');
      end if;
      for st in select s.* from proj.stage_list(v_template, 'unit') s
                 where not s.is_exception and s.seq > 1 order by s.seq loop
        if (m ->> (st.code || '_on'))::date > v_today then
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', st.code || '_on', 'code', 'future'));
        end if;
        if st.seq > v_reach and m ? (st.code || '_on') then
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', st.code || '_on', 'code', 'stage_date_beyond'));
        end if;
        if st.seq = v_reach and not (m ? (st.code || '_on')) then
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', st.code || '_on', 'code', 'stage_date_required'));
        end if;
      end loop;
    end if;

    v_label := left(concat_ws(' · ', coalesce(v_shg.official_code, v_shg.name_en, m ->> 'shg_code', m ->> 'shg_name'), coalesce(v_sector, m ->> 'sector'),
                              m ->> 'activity_en'), 300);

    if jsonb_array_length(v_errors) = 0 then
      -- Match 1: unit code in the project; match 2: same SHG, sector and activity in the project.
      if m ? 'unit_code' then
        select u.* into v_unit from proj.units u
         where u.project_id = v_project_id and u.deleted_at is null and upper(u.code) = upper(m ->> 'unit_code');
        if v_unit.id is null then
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'unit_code', 'code', 'unit_not_found'));
        else
          v_kind := 'official_code';
        end if;
      else
        select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'label', u.code || coalesce(' · ' || u.activity_en, '')) order by u.code), '[]'::jsonb), count(*)
          into v_cands, v_n
          from proj.units u
         where u.project_id = v_project_id and u.deleted_at is null and u.unit_kind = 'individual_enterprise'
           and u.sector_code is not distinct from v_sector
           and coalesce(exchange.norm_name(u.activity_en), '') = coalesce(exchange.norm_name(m ->> 'activity_en'), '')
           and exists (select 1 from proj.links k where k.unit_id = u.id and k.role = 'enterprise_shg' and k.institution_id = v_shg.id
                          and k.deleted_at is null and (k.valid_to is null or k.valid_to > v_today));
        if v_n = 1 then
          select u.* into v_unit from proj.units u where u.id = (v_cands -> 0 ->> 'id')::uuid;
          v_kind := 'name_geo'; v_cands := '[]'::jsonb;
        elsif v_n > 1 then
          v_kind := 'ambiguous';
        else
          v_cands := '[]'::jsonb;
        end if;
      end if;
    end if;

    -- Steps to record: from the next stage of the unit (or the second stage of a new one) up to the stage reached, each
    -- dated by its own column or else by the next later date given; dates in order, not before the previous stage.
    if jsonb_array_length(v_errors) = 0 and v_kind <> 'ambiguous' then
      if v_unit.id is not null then
        select s.seq, s.is_exception into v_cur_seq, v_exc from proj.stage_list(v_template, 'unit') s where s.code = v_unit.progress_stage_code;
        select s.is_exception into v_exc from proj.stage_list(v_template, 'unit') s where s.code = v_unit.stage_code;
        v_prev := (v_unit.stage_changed_at at time zone 'Asia/Kolkata')::date;
        if v_reach < v_cur_seq and m ? 'stage' then
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'stage', 'code', 'stage_behind'));
        elsif v_reach > v_cur_seq and v_exc then
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'stage', 'code', 'stage_exception'));
        end if;
      else
        v_cur_seq := 1;
        v_prev := (m ->> 'start_date')::date;
      end if;
      for st in select s.* from proj.stage_list(v_template, 'unit') s
                 where not s.is_exception and s.seq > v_cur_seq and s.seq <= v_reach order by s.seq loop
        select (m ->> (s2.code || '_on'))::date into v_on from proj.stage_list(v_template, 'unit') s2
         where not s2.is_exception and s2.seq >= st.seq and s2.seq <= v_reach and m ? (s2.code || '_on') order by s2.seq limit 1;
        if v_on is null or (v_prev is not null and v_on < v_prev) then
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', st.code || '_on', 'code', 'stage_order'));
          exit;
        end if;
        v_steps := v_steps || jsonb_build_array(jsonb_build_object('stage', st.code, 'on', v_on));
        v_prev := v_on;
      end loop;
    end if;

    if jsonb_array_length(v_errors) > 0 then
      v_action := 'error'; v_kind := null; v_cands := '[]'::jsonb; v_unit := null; v_steps := '[]'::jsonb;
    elsif v_kind = 'ambiguous' then
      v_action := 'conflict';
    elsif v_unit.id is null then
      v_action := 'insert';
    else
      select k.institution_id, coalesce(i.official_code, i.name_en) into v_cur_shg_id, v_cur_shg_label from proj.links k join inst.institutions i on i.id = k.institution_id
       where k.unit_id = v_unit.id and k.role = 'enterprise_shg' and k.deleted_at is null and (k.valid_to is null or k.valid_to > v_today)
       order by k.valid_from desc limit 1;
      select coalesce(jsonb_agg(c) filter (where c is not null), '[]'::jsonb) into v_changes from (values
        (case when v_shg.id is distinct from v_cur_shg_id
              then exchange.change(case when m ? 'shg_code' then 'shg_code' else 'shg_name' end, v_cur_shg_label,
                                   coalesce(v_shg.official_code, v_shg.name_en)) end),
        (case when v_place is distinct from v_unit.geo_unit_id
              then exchange.change(case when v_village is not null then 'village' else 'mandal' end,
                                   (select g.name_en from geo.geo_units g where g.id = v_unit.geo_unit_id),
                                   (select g.name_en from geo.geo_units g where g.id = v_place)) end),
        (exchange.change('sector', v_unit.sector_code, v_sector)),
        (case when exchange.norm_name(m ->> 'activity_te') is distinct from exchange.norm_name(v_unit.activity_te)
              then exchange.change('activity_te', v_unit.activity_te, m ->> 'activity_te') end),
        (exchange.change('new_enterprise', case v_unit.is_new_enterprise when true then 'yes' when false then 'no' end, m ->> 'new_enterprise')),
        (exchange.change('investment_amount', v_unit.investment_amount::text, (m ->> 'investment_amount')::numeric(14, 2)::text)),
        (exchange.change('credit_amount', v_unit.credit_amount::text, (m ->> 'credit_amount')::numeric(14, 2)::text)),
        (case when v_credit is not null and v_credit is distinct from v_unit.credit_programme_id
              then exchange.change('credit_fund_line', (select p.code from proj.programmes p where p.id = v_unit.credit_programme_id), m ->> 'credit_fund_line') end),
        (case when jsonb_array_length(v_steps) > 0
              then jsonb_build_object('field', 'stage', 'from', v_unit.progress_stage_code, 'to', v_steps -> -1 ->> 'stage', 'kind', 'newer') end)
      ) as x(c);
      if jsonb_array_length(v_changes) = 0 then
        v_action := 'unchanged';
      elsif v_unit.trust_level = 'verified' or exists (select 1 from jsonb_array_elements(v_changes) c where c ->> 'kind' = 'replace') then
        v_action := 'conflict';
      else
        v_action := 'update';
      end if;
    end if;

    update exchange.import_rows x
       set errors = v_errors,
           geo_unit_id = case when v_action = 'error' then null else v_place end,
           mapped = (m - '_project_id' - '_geo_unit_id' - '_shg_id' - '_sector' - '_credit_programme_id' - '_steps' - '_label')
                    || jsonb_strip_nulls(jsonb_build_object(
                         '_project_id', v_project_id, '_geo_unit_id', v_place, '_shg_id', v_shg.id, '_sector', v_sector,
                         '_credit_programme_id', v_credit, '_steps', v_steps, '_label', v_label)),
           match_kind = v_kind,
           match_target_id = v_unit.id,
           match_row_version = v_unit.row_version,
           match_label = case when v_unit.id is not null then left(v_unit.code || coalesce(' · ' || v_unit.activity_en, ''), 300) end,
           candidates = v_cands,
           changes = case when v_unit.trust_level = 'verified' and v_action = 'conflict'
                          then v_changes || jsonb_build_array(jsonb_build_object('field', 'trust_level', 'from', 'verified', 'to', 'reported', 'kind', 'replace'))
                          else v_changes end,
           action = v_action,
           decision = null
     where x.id = r.id;
  end loop;
  return exchange.action_counts(p_batch_id);
end;
$$;

comment on function proj.exchange_unit_stage(uuid) is 'Data Exchange stage function of the women-entrepreneur template (security definer; exchange.import.run). The project of the template''s type by code or the district''s only open one; mandal and village (inside the project''s place); the SHG by official code, else by name inside the village (a type with link role proj_enterprise_shg); sector of the project type; credit fund line; the stage reached (stage column or the furthest dated step; forward stages only) with one date per step (its own column, else the next later date; in order; not in the future). Matched by unit code, else by SHG + sector + activity in the project. An existing unit never moves back (stage_behind) or out of an exception stage. Action insert | update (fills, later stage) | unchanged | conflict | error.';

-- ---------------------------------------------------------------------------------------------
-- Women-entrepreneur units: commit
-- ---------------------------------------------------------------------------------------------
create function proj.exchange_unit_commit(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch  exchange.import_batches%rowtype := exchange.commit_batch(p_batch_id);
  v_today  date := (now() at time zone 'Asia/Kolkata')::date;
  r        record;
  m        jsonb;
  ch       jsonb;
  v_id     uuid;
  v_u      proj.units%rowtype;
  v_link   uuid;
  v_closed uuid;
  v_steps  integer;
  v_undo   jsonb;
  v_result text;
  v_counts jsonb := jsonb_build_object('inserted', 0, 'updated', 0, 'skipped', 0);
begin
  if exists (
       select 1 from exchange.import_rows x left join proj.units u on u.id = x.match_target_id
        where x.batch_id = p_batch_id and x.match_target_id is not null
          and (x.action = 'update' or (x.action = 'conflict' and x.decision = 'update'))
          and (u.id is null or u.deleted_at is not null or u.row_version <> x.match_row_version)) then
    raise exception using errcode = '40001', message = 'exchange: records changed after validation; validate the batch again';
  end if;

  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id order by x.row_no loop
    m := r.mapped;
    ch := r.changes;
    v_id := null; v_undo := null; v_link := null; v_closed := null; v_steps := 0;
    if r.action in ('error', 'unchanged') or r.decision = 'skip' or r.action is null then
      v_result := 'skipped';
    elsif r.action = 'insert' or r.decision = 'insert' then
      insert into proj.units (project_id, district_id, geo_unit_id, unit_kind, sector_code, activity_en, activity_te, is_new_enterprise,
                              investment_amount, credit_amount, credit_programme_id, start_date, source_system, import_batch_id)
      values ((m ->> '_project_id')::uuid, v_batch.district_id, (m ->> '_geo_unit_id')::uuid, 'individual_enterprise', m ->> '_sector',
              m ->> 'activity_en', m ->> 'activity_te', case m ->> 'new_enterprise' when 'yes' then true when 'no' then false end,
              (m ->> 'investment_amount')::numeric, (m ->> 'credit_amount')::numeric, (m ->> '_credit_programme_id')::uuid,
              coalesce((m ->> 'start_date')::date, (m #>> '{_steps,0,on}')::date, v_today), v_batch.external_system, v_batch.id)
      returning id into v_id;
      insert into proj.links (project_id, unit_id, district_id, object_type, institution_id, role, source_system, import_batch_id)
      values ((m ->> '_project_id')::uuid, v_id, v_batch.district_id, 'institution', (m ->> '_shg_id')::uuid, 'enterprise_shg',
              v_batch.external_system, v_batch.id)
      returning id into v_link;
      v_steps := proj.exchange_write_steps(v_batch, (m ->> '_project_id')::uuid, v_id, m -> '_steps');
      v_undo := jsonb_build_object('kind', 'insert', 'link_id', v_link, 'steps', v_steps);
      v_result := 'inserted';
    else
      v_id := r.match_target_id;
      select * into v_u from proj.units where id = v_id;
      v_undo := jsonb_build_object('kind', 'update', 'stage', v_u.progress_stage_code, 'before', jsonb_build_object(
        'geo_unit_id', v_u.geo_unit_id, 'sector_code', v_u.sector_code, 'activity_te', v_u.activity_te,
        'is_new_enterprise', v_u.is_new_enterprise, 'investment_amount', v_u.investment_amount, 'credit_amount', v_u.credit_amount,
        'credit_programme_id', v_u.credit_programme_id, 'import_batch_id', v_u.import_batch_id));
      update proj.units u
         set geo_unit_id = case when exchange.has_change(ch, 'village') or exchange.has_change(ch, 'mandal') then (m ->> '_geo_unit_id')::uuid else u.geo_unit_id end,
             sector_code = case when exchange.has_change(ch, 'sector') then m ->> '_sector' else u.sector_code end,
             activity_te = case when exchange.has_change(ch, 'activity_te') then m ->> 'activity_te' else u.activity_te end,
             is_new_enterprise = case when exchange.has_change(ch, 'new_enterprise') then m ->> 'new_enterprise' = 'yes' else u.is_new_enterprise end,
             investment_amount = case when exchange.has_change(ch, 'investment_amount') then (m ->> 'investment_amount')::numeric else u.investment_amount end,
             credit_amount = case when exchange.has_change(ch, 'credit_amount') then (m ->> 'credit_amount')::numeric else u.credit_amount end,
             credit_programme_id = case when exchange.has_change(ch, 'credit_fund_line') then (m ->> '_credit_programme_id')::uuid else u.credit_programme_id end,
             import_batch_id = v_batch.id
       where u.id = v_id;
      -- Another SHG: end the current link and add the new one (history kept).
      if exchange.has_change(ch, 'shg_code') or exchange.has_change(ch, 'shg_name') then
        update proj.links k set valid_to = greatest(v_today, k.valid_from)
         where k.unit_id = v_id and k.role = 'enterprise_shg' and k.deleted_at is null and (k.valid_to is null or k.valid_to > v_today)
        returning k.id into v_closed;
        insert into proj.links (project_id, unit_id, district_id, object_type, institution_id, role, source_system, import_batch_id)
        values (v_u.project_id, v_id, v_batch.district_id, 'institution', (m ->> '_shg_id')::uuid, 'enterprise_shg', v_batch.external_system, v_batch.id)
        returning id into v_link;
      end if;
      v_steps := proj.exchange_write_steps(v_batch, v_u.project_id, v_id, m -> '_steps');
      v_undo := v_undo || jsonb_build_object('link_id', v_link, 'link_closed', v_closed, 'steps', v_steps);
      v_result := 'updated';
    end if;

    update exchange.import_rows x
       set committed_action = v_result,
           target_id = v_id,
           target_row_version = (select u.row_version from proj.units u where u.id = v_id),
           undo = v_undo || jsonb_build_object('events', (select count(*) from proj.events e where e.unit_id = v_id))
     where x.id = r.id;
    v_counts := jsonb_set(v_counts, array[v_result], to_jsonb((v_counts ->> v_result)::int + 1));
  end loop;
  return v_counts;
end;
$$;

comment on function proj.exchange_unit_commit(uuid) is 'Data Exchange commit function of the women-entrepreneur template (security definer; exchange.import.commit plus proj.unit.create / proj.unit.update). Refuses undecided conflicts, the uploader above the self-commit limit and units changed after validation (40001). Inserts the unit (code generated, trust reported, source_system = the batch''s external system), links its SHG (enterprise_shg) and writes one auto-accepted system event per stage step with its own date; updates only the listed fields of a matched unit, moves the SHG link (history kept) and records later steps. Stores what rollback needs.';

-- ---------------------------------------------------------------------------------------------
-- Women-entrepreneur units: rollback (only while untouched)
-- ---------------------------------------------------------------------------------------------
create function proj.exchange_unit_rollback(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch exchange.import_batches%rowtype := exchange.rollback_batch(p_batch_id);
  r       record;
  u       jsonb;
  b       jsonb;
  v_saved jsonb;
  v_n     integer := 0;
begin
  -- Untouched: the unit still has the version the batch left, and nobody recorded an event on it since (pending ones included).
  if exists (
       select 1 from exchange.import_rows x left join proj.units t on t.id = x.target_id
        where x.batch_id = p_batch_id and x.committed_action in ('inserted', 'updated')
          and (t.id is null or t.deleted_at is not null or t.row_version <> x.target_row_version
               or (select count(*) from proj.events e where e.unit_id = x.target_id) <> coalesce((x.undo ->> 'events')::integer, 0)
               or (x.undo ->> 'link_id' is not null and not exists (
                     select 1 from proj.links k where k.id = (x.undo ->> 'link_id')::uuid and k.deleted_at is null and k.valid_to is null)))) then
    raise exception using errcode = '55000', message = 'exchange: records of this batch changed after the import; it can no longer be rolled back';
  end if;
  if exists (
       select 1 from exchange.import_rows x
        where x.batch_id = p_batch_id and x.committed_action = 'inserted'
          and exists (select 1 from proj.links k where k.unit_id = x.target_id and k.deleted_at is null and k.id is distinct from (x.undo ->> 'link_id')::uuid)) then
    raise exception using errcode = '55000', message = 'exchange: other records now link to records of this batch; it can no longer be rolled back';
  end if;

  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id and x.committed_action in ('inserted', 'updated')
            order by x.row_no desc loop
    u := r.undo;
    b := u -> 'before';
    if u ->> 'link_id' is not null then
      update proj.links set deleted_at = now(), record_status = 'deleted' where id = (u ->> 'link_id')::uuid;
    end if;
    if u ->> 'link_closed' is not null then
      update proj.links set valid_to = null where id = (u ->> 'link_closed')::uuid;
    end if;
    if r.committed_action = 'inserted' then
      -- Its milestones go with it (milestones are written by the spine: system context); its events stay as history.
      v_saved := exchange.session_suspend();
      update proj.milestones set deleted_at = now(), record_status = 'deleted' where unit_id = r.target_id and deleted_at is null;
      perform exchange.session_resume(v_saved);
      update proj.units set deleted_at = now(), record_status = 'deleted' where id = r.target_id;
    else
      update proj.units t
         set geo_unit_id = (b ->> 'geo_unit_id')::uuid, sector_code = b ->> 'sector_code', activity_te = b ->> 'activity_te',
             is_new_enterprise = (b ->> 'is_new_enterprise')::boolean, investment_amount = (b ->> 'investment_amount')::numeric,
             credit_amount = (b ->> 'credit_amount')::numeric, credit_programme_id = (b ->> 'credit_programme_id')::uuid,
             import_batch_id = (b ->> 'import_batch_id')::uuid
       where t.id = r.target_id;
      -- Steps the batch recorded are reversed by one recorded move back (events are never deleted).
      if coalesce((u ->> 'steps')::integer, 0) > 0 then
        perform proj.exchange_write_steps(v_batch, (select t.project_id from proj.units t where t.id = r.target_id), r.target_id,
                                          jsonb_build_array(jsonb_build_object('stage', u ->> 'stage', 'on', (now() at time zone 'Asia/Kolkata')::date)),
                                          'other', 'Import batch rolled back: ' || v_batch.file_name);
      end if;
    end if;
    v_n := v_n + 1;
  end loop;
  return jsonb_build_object('reverted', v_n);
end;
$$;

comment on function proj.exchange_unit_rollback(uuid) is 'Data Exchange rollback function of the women-entrepreneur template (security definer; exchange.import.commit plus the unit write rights). Only while untouched: every unit the batch wrote still has its version, nobody recorded an event on it since and its SHG link is current; no other link refers to a unit it created (else 55000). Soft-deletes inserted units with their link and milestones (their import events stay as history), restores updated fields and links, and records one move back for steps it added.';

-- ---------------------------------------------------------------------------------------------
-- Targets: stage, commit, rollback
-- ---------------------------------------------------------------------------------------------
create function proj.exchange_target_stage(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch  exchange.import_batches%rowtype := exchange.stage_batch(p_batch_id);
  v_params jsonb;
  r        record;
  m        jsonb;
  v_errors jsonb;
  v_n      integer;
  v_prog   proj.programmes%rowtype;
  v_unit   text;
  v_fy     text;
  v_q      integer;
  v_place  uuid;
  v_value  numeric;
  v_note   text;
  v_cur    proj.targets%rowtype;
  v_kind   text;
  v_changes jsonb;
  v_action text;
  v_seen   jsonb := '{}'::jsonb;
  v_key    text;
begin
  select t.params into v_params from exchange.templates t where t.code = v_batch.template_code;
  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id order by x.row_no loop
    m := r.mapped;
    v_errors := r.errors;
    v_prog := null; v_unit := null; v_fy := null; v_q := (m ->> 'quarter')::integer; v_place := null; v_value := null; v_note := m ->> 'source_note';
    v_cur := null; v_kind := 'none'; v_changes := '[]'::jsonb; v_action := null;

    if m ? 'programme' then
      select p.* into v_prog from proj.programmes p where lower(p.code) = lower(m ->> 'programme') and p.deleted_at is null;
      if v_prog.id is null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'programme', 'code', 'programme_not_found'));
      else
        select i.unit into v_unit from config.indicators i where i.code = v_prog.measure_indicator_code and i.deleted_at is null;
        if v_unit is null then
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'programme', 'code', 'no_measure'));
        elsif not exists (select 1 from proj.programme_districts pd where pd.district_id = v_batch.district_id and pd.programme_id = v_prog.id
                             and pd.status = 'enabled' and pd.deleted_at is null) then
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'programme', 'code', 'programme_not_enabled'));
        end if;
      end if;
    end if;
    if m ? 'financial_year' then
      v_fy := proj.exchange_financial_year(m ->> 'financial_year');
      if v_fy is null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'financial_year', 'code', 'financial_year'));
      end if;
    end if;
    if v_q is not null and v_q < 1 then
      v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'quarter', 'code', 'range'));
    end if;
    -- Place: empty or a total label = the district; else a current mandal.
    if m ? 'mandal' and not exchange.is_total(v_params, m ->> 'mandal') then
      select g.unit_id, g.matches into v_place, v_n from exchange.geo_match(v_batch.district_id, 'mandal', null, m ->> 'mandal') g;
      if v_place is null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'mandal', 'code', case when v_n = 0 then 'mandal_not_found' else 'mandal_ambiguous' end));
      end if;
    end if;
    if v_unit is not null and m ? 'target_value' then
      if proj.exchange_unit_problem(m ->> 'unit', v_unit) is not null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'unit', 'code', proj.exchange_unit_problem(m ->> 'unit', v_unit)));
      else
        v_value := proj.exchange_scale((m ->> 'target_value')::numeric, m ->> 'unit', v_unit);
        if proj.exchange_value_problem(v_value, v_unit) is not null then
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'target_value', 'code', proj.exchange_value_problem(v_value, v_unit)));
        end if;
        if m ->> 'unit' = 'inr_lakh' and v_unit = 'inr_crore' then
          v_note := left(v_note || format(' (₹%s lakh in the file)', m ->> 'target_value'), 1000);
        end if;
      end if;
    end if;
    -- One target per programme, place and period in a file.
    if jsonb_array_length(v_errors) = 0 then
      v_key := concat_ws('|', v_prog.id, coalesce(v_place::text, '-'), v_fy, coalesce(v_q, 0));
      if v_seen ? v_key then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'target_value', 'code', 'duplicate_in_file'));
      else
        v_seen := v_seen || jsonb_build_object(v_key, true);
      end if;
    end if;

    if jsonb_array_length(v_errors) > 0 then
      v_action := 'error'; v_kind := null;
    else
      select t.* into v_cur from proj.targets t
       where t.district_id = v_batch.district_id and t.programme_id = v_prog.id and t.geo_unit_id is not distinct from v_place
         and t.financial_year = v_fy and coalesce(t.quarter, 0) = coalesce(v_q, 0) and t.deleted_at is null;
      if v_cur.id is null then
        v_action := 'insert';
      else
        v_kind := 'name_geo';
        if v_cur.target_value = v_value then
          v_action := 'unchanged';
        else
          v_changes := jsonb_build_array(exchange.change('target_value', v_cur.target_value::text, v_value::text));
          v_action := 'conflict';
          if v_cur.trust_level = 'verified' then
            v_changes := v_changes || jsonb_build_array(jsonb_build_object('field', 'trust_level', 'from', 'verified', 'to', 'reported', 'kind', 'replace'));
          end if;
        end if;
      end if;
    end if;

    update exchange.import_rows x
       set errors = v_errors,
           geo_unit_id = case when v_action = 'error' then null else v_place end,
           mapped = (m - '_programme_id' - '_geo_unit_id' - '_fy' - '_value' - '_note' - '_label')
                    || jsonb_strip_nulls(jsonb_build_object('_programme_id', v_prog.id, '_geo_unit_id', v_place, '_fy', v_fy,
                         '_value', v_value, '_note', v_note,
                         '_label', left(concat_ws(' · ', coalesce(v_prog.code, m ->> 'programme'),
                                                  coalesce((select g.name_en from geo.geo_units g where g.id = v_place), m ->> 'mandal'),
                                                  coalesce(v_fy, m ->> 'financial_year') || coalesce(' Q' || v_q, '')), 300))),
           match_kind = v_kind,
           match_target_id = v_cur.id,
           match_row_version = v_cur.row_version,
           match_label = case when v_cur.id is not null then left(format('%s · %s %s', v_prog.code, v_cur.target_value, v_cur.unit), 300) end,
           candidates = '[]'::jsonb,
           changes = v_changes,
           action = v_action,
           decision = null
     where x.id = r.id;
  end loop;
  return exchange.action_counts(p_batch_id);
end;
$$;

comment on function proj.exchange_target_stage(uuid) is 'Data Exchange stage function of the targets template (security definer; exchange.import.run). Programme by code (with a measure indicator, enabled for the district), financial year (2026-27, 2026-2027 or 2026/27), quarter 1-4 or none, place = the district (empty or a total label) or a mandal, value in the measure unit (₹ lakh becomes ₹ crore, noted in the source; whole counts; % <= 100), one target per programme, place and period in the file. Matched with the live target of the same programme, place and period: the same value = unchanged, another value = conflict (never overwritten without a decision).';

create function proj.exchange_target_commit(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch  exchange.import_batches%rowtype := exchange.commit_batch(p_batch_id);
  r        record;
  m        jsonb;
  v_id     uuid;
  v_t      proj.targets%rowtype;
  v_undo   jsonb;
  v_result text;
  v_counts jsonb := jsonb_build_object('inserted', 0, 'updated', 0, 'skipped', 0);
begin
  if exists (
       select 1 from exchange.import_rows x left join proj.targets t on t.id = x.match_target_id
        where x.batch_id = p_batch_id and x.match_target_id is not null and x.action = 'conflict' and x.decision = 'update'
          and (t.id is null or t.deleted_at is not null or t.row_version <> x.match_row_version))
     or exists (
       select 1 from exchange.import_rows x join proj.targets t
           on t.district_id = v_batch.district_id and t.programme_id = (x.mapped ->> '_programme_id')::uuid
          and t.geo_unit_id is not distinct from (x.mapped ->> '_geo_unit_id')::uuid and t.financial_year = x.mapped ->> '_fy'
          and coalesce(t.quarter, 0) = coalesce((x.mapped ->> 'quarter')::integer, 0) and t.deleted_at is null
        where x.batch_id = p_batch_id and x.action = 'insert') then
    raise exception using errcode = '40001', message = 'exchange: records changed after validation; validate the batch again';
  end if;

  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id order by x.row_no loop
    m := r.mapped;
    v_id := null; v_undo := null;
    if r.action in ('error', 'unchanged') or r.decision = 'skip' or r.action is null then
      v_result := 'skipped';
    elsif r.action = 'insert' then
      insert into proj.targets (district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, source_note_en, source_note_te,
                                source_system, import_batch_id)
      values (v_batch.district_id, (m ->> '_geo_unit_id')::uuid, (m ->> '_programme_id')::uuid, m ->> '_fy', (m ->> 'quarter')::smallint,
              (m ->> '_value')::numeric, m ->> '_note', m ->> 'source_note_te', v_batch.external_system, v_batch.id)
      returning id into v_id;
      v_undo := jsonb_build_object('kind', 'insert');
      v_result := 'inserted';
    else
      v_id := r.match_target_id;
      select * into v_t from proj.targets where id = v_id;
      v_undo := jsonb_build_object('kind', 'update', 'before', jsonb_build_object(
        'target_value', v_t.target_value, 'source_note_en', v_t.source_note_en, 'source_note_te', v_t.source_note_te));
      update proj.targets t
         set target_value = (m ->> '_value')::numeric, source_note_en = m ->> '_note', source_note_te = coalesce(m ->> 'source_note_te', t.source_note_te)
       where t.id = v_id;
      v_result := 'updated';
    end if;
    update exchange.import_rows x
       set committed_action = v_result, target_id = v_id,
           target_row_version = (select t.row_version from proj.targets t where t.id = v_id), undo = v_undo
     where x.id = r.id;
    v_counts := jsonb_set(v_counts, array[v_result], to_jsonb((v_counts ->> v_result)::int + 1));
  end loop;
  return v_counts;
end;
$$;

comment on function proj.exchange_target_commit(uuid) is 'Data Exchange commit function of the targets template (security definer; exchange.import.commit plus proj.target.set and the delegated capability target.set: an importer without them cannot commit targets). Refuses undecided conflicts, the uploader above the self-commit limit, targets changed (or set for the same programme, place and period) after validation (40001). Inserts reported targets (source_system = the batch''s external system) and, on an explicit "use the file" decision, replaces the value and source note of the matched target (a verified one goes back to reported through the trust guard).';

create function proj.exchange_target_rollback(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch exchange.import_batches%rowtype := exchange.rollback_batch(p_batch_id);
  r       record;
  b       jsonb;
  v_n     integer := 0;
begin
  if exists (
       select 1 from exchange.import_rows x left join proj.targets t on t.id = x.target_id
        where x.batch_id = p_batch_id and x.committed_action in ('inserted', 'updated')
          and (t.id is null or t.deleted_at is not null or t.row_version <> x.target_row_version)) then
    raise exception using errcode = '55000', message = 'exchange: records of this batch changed after the import; it can no longer be rolled back';
  end if;
  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id and x.committed_action in ('inserted', 'updated')
            order by x.row_no desc loop
    b := r.undo -> 'before';
    if r.committed_action = 'inserted' then
      update proj.targets set deleted_at = now(), record_status = 'deleted' where id = r.target_id;
    else
      update proj.targets t
         set target_value = (b ->> 'target_value')::numeric, source_note_en = b ->> 'source_note_en', source_note_te = b ->> 'source_note_te'
       where t.id = r.target_id;
    end if;
    v_n := v_n + 1;
  end loop;
  return jsonb_build_object('reverted', v_n);
end;
$$;

comment on function proj.exchange_target_rollback(uuid) is 'Data Exchange rollback function of the targets template (security definer; exchange.import.commit plus proj.target.set and delegated target.set). Only while every target the batch wrote still has the version it left (else 55000): soft-deletes the targets it inserted and restores the value and source note of the ones it replaced.';

-- ---------------------------------------------------------------------------------------------
-- Figures (long and DRDA pair layouts): stage, commit, rollback
-- ---------------------------------------------------------------------------------------------
create function proj.exchange_figure_stage(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch   exchange.import_batches%rowtype := exchange.stage_batch(p_batch_id);
  v_params  jsonb;
  v_layout  text;
  v_today   date := (now() at time zone 'Asia/Kolkata')::date;
  r         record;
  m         jsonb;
  v_errors  jsonb;
  v_n       integer;
  v_place   uuid;
  v_prog    uuid;
  v_specs   jsonb;
  sp        jsonb;
  v_ind     config.indicators%rowtype;
  v_fig     jsonb;
  v_figs    jsonb;
  v_value   numeric;
  v_target  numeric;
  v_ach     numeric;
  v_cur     proj.aggregate_reports%rowtype;
  v_note    text;
  v_kind    text;
  v_changes jsonb;
  v_action  text;
  v_conv    text[];
  v_first   uuid;
  v_first_rv integer;
  v_seen    jsonb := '{}'::jsonb;
  v_key     text;
begin
  select t.params into v_params from exchange.templates t where t.code = v_batch.template_code;
  v_layout := coalesce(v_params ->> 'layout', 'long');

  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id order by x.row_no loop
    m := r.mapped;
    v_errors := r.errors;
    v_place := null; v_prog := null; v_figs := '[]'::jsonb; v_kind := 'none'; v_changes := '[]'::jsonb; v_action := null;
    v_conv := '{}'; v_first := null; v_first_rv := null; v_note := m ->> 'source_note';

    if m ? 'mandal' and not exchange.is_total(v_params, m ->> 'mandal') then
      select g.unit_id, g.matches into v_place, v_n from exchange.geo_match(v_batch.district_id, 'mandal', null, m ->> 'mandal') g;
      if v_place is null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'mandal', 'code', case when v_n = 0 then 'mandal_not_found' else 'mandal_ambiguous' end));
      end if;
    end if;
    if (m ->> 'as_of')::date > v_today then
      v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'as_of', 'code', 'future'));
    end if;
    if m ? 'programme' then
      select p.id into v_prog from proj.programmes p where lower(p.code) = lower(m ->> 'programme') and p.deleted_at is null;
      if v_prog is null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'programme', 'code', 'programme_not_found'));
      end if;
    end if;

    -- The figures of the row: one (long layout) or a members pair and an amount pair (DRDA layout). Each spec names the
    -- columns its problems are reported on and whether the file's amount unit applies to it.
    if v_layout = 'pair' then
      v_specs := '[]'::jsonb;
      if m ? 'target_members' or m ? 'achieved_members' then
        v_specs := v_specs || jsonb_build_array(jsonb_build_object('indicator', m ->> 'members_indicator', 'ind_col', 'members_indicator',
          'target', m ->> 'target_members', 'achieved', m ->> 'achieved_members', 'target_col', 'target_members', 'achieved_col', 'achieved_members',
          'value_col', 'target_members', 'scaled', false));
      end if;
      if m ? 'target_amount' or m ? 'achieved_amount' then
        v_specs := v_specs || jsonb_build_array(jsonb_build_object('indicator', m ->> 'amount_indicator', 'ind_col', 'amount_indicator',
          'target', m ->> 'target_amount', 'achieved', m ->> 'achieved_amount', 'target_col', 'target_amount', 'achieved_col', 'achieved_amount',
          'value_col', 'target_amount', 'scaled', true));
      end if;
      if jsonb_array_length(v_specs) = 0 then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'target_members', 'code', 'no_values'));
      end if;
    else
      v_specs := jsonb_build_array(jsonb_build_object('indicator', m ->> 'indicator', 'ind_col', 'indicator', 'value', m ->> 'value',
        'target', m ->> 'target', 'achieved', m ->> 'achieved', 'target_col', 'target', 'achieved_col', 'achieved', 'value_col', 'value',
        'scaled', true));
    end if;

    for sp in select e from jsonb_array_elements(v_specs) e loop
      v_ind := null;
      if sp ->> 'indicator' is null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', sp ->> 'ind_col', 'code', 'indicator_required'));
        continue;
      end if;
      select i.* into v_ind from config.indicators i where lower(i.code) = lower(sp ->> 'indicator') and i.deleted_at is null;
      if v_ind.code is null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', sp ->> 'ind_col', 'code', 'indicator_not_found'));
        continue;
      end if;
      -- Breakdown of the indicator: programme, sector or none.
      if v_ind.dimension = 'programme' and v_prog is null and not (m ? 'programme') then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'programme', 'code', 'programme_required'));
      elsif v_ind.dimension = 'sector' and not (m ? 'sector') then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'sector', 'code', 'sector_required'));
      elsif v_ind.dimension <> 'programme' and m ? 'programme' then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'programme', 'code', 'no_breakdown'));
      elsif v_ind.dimension <> 'sector' and m ? 'sector' then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'sector', 'code', 'no_breakdown'));
      elsif v_ind.dimension = 'sector' and (m ->> 'sector') !~ '^[a-z][a-z0-9_]*$' then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'sector', 'code', 'code_format'));
      end if;
      -- Unit of the file (amounts only in the DRDA layout).
      if (sp ->> 'scaled')::boolean and proj.exchange_unit_problem(m ->> 'unit', v_ind.unit) is not null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'unit', 'code', 'unit_mismatch'));
        continue;
      end if;
      v_value := case when (sp ->> 'scaled')::boolean then proj.exchange_scale((sp ->> 'value')::numeric, m ->> 'unit', v_ind.unit) else (sp ->> 'value')::numeric end;
      v_target := case when (sp ->> 'scaled')::boolean then proj.exchange_scale((sp ->> 'target')::numeric, m ->> 'unit', v_ind.unit) else (sp ->> 'target')::numeric end;
      v_ach := case when (sp ->> 'scaled')::boolean then proj.exchange_scale((sp ->> 'achieved')::numeric, m ->> 'unit', v_ind.unit) else (sp ->> 'achieved')::numeric end;
      -- Shape of the indicator: one value, or a target and an achieved value.
      if v_ind.shape = 'value' and (v_value is null or v_target is not null or v_ach is not null) then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', sp ->> 'value_col', 'code', 'value_shape'));
        continue;
      elsif v_ind.shape = 'pair' and (v_value is not null or v_target is null or v_ach is null) then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', case when v_target is null then sp ->> 'target_col' else sp ->> 'achieved_col' end,
                                                                     'code', 'pair_shape'));
        continue;
      end if;
      if coalesce(proj.exchange_value_problem(v_value, v_ind.unit), proj.exchange_value_problem(v_target, v_ind.unit),
                  proj.exchange_value_problem(v_ach, v_ind.unit)) is not null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', sp ->> 'value_col',
                      'code', coalesce(proj.exchange_value_problem(v_value, v_ind.unit), proj.exchange_value_problem(v_target, v_ind.unit),
                                       proj.exchange_value_problem(v_ach, v_ind.unit))));
        continue;
      end if;
      if (sp ->> 'scaled')::boolean and m ->> 'unit' = 'inr_lakh' and v_ind.unit = 'inr_crore' then
        v_conv := v_conv || format('%s ₹%s lakh', v_ind.code, concat_ws(' / ', sp ->> 'value', sp ->> 'target', sp ->> 'achieved'));
      end if;
      -- One figure per indicator, breakdown, place and date in a file.
      v_key := concat_ws('|', v_ind.code, coalesce(v_prog::text, '-'), coalesce(m ->> 'sector', '-'), coalesce(v_place::text, '-'), m ->> 'as_of');
      if jsonb_array_length(v_errors) = 0 and v_seen ? v_key then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', sp ->> 'value_col', 'code', 'duplicate_in_file'));
        continue;
      end if;
      if jsonb_array_length(v_errors) = 0 then
        v_seen := v_seen || jsonb_build_object(v_key, true);
      end if;
      v_figs := v_figs || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'indicator', v_ind.code, 'unit', v_ind.unit, 'programme_id', case when v_ind.dimension = 'programme' then v_prog end,
        'sector', case when v_ind.dimension = 'sector' then m ->> 'sector' end, 'value', v_value, 'target', v_target, 'achieved', v_ach,
        'target_col', sp ->> 'target_col', 'achieved_col', sp ->> 'achieved_col', 'value_col', sp ->> 'value_col')));
    end loop;
    if array_length(v_conv, 1) > 0 then
      v_note := left(v_note || ' (' || array_to_string(v_conv, '; ') || ' in the file)', 1000);
    end if;

    -- Match every figure with the district's own live figures of the same indicator, breakdown, place and date
    -- (SERP reference figures are another source and never conflict).
    if jsonb_array_length(v_errors) = 0 then
      v_fig := '[]'::jsonb;
      for sp in select e from jsonb_array_elements(v_figs) e loop
        select count(*) into v_n from proj.aggregate_reports a
         where a.district_id = v_batch.district_id and a.indicator_code = sp ->> 'indicator'
           and a.programme_id is not distinct from (sp ->> 'programme_id')::uuid and a.sector_code is not distinct from sp ->> 'sector'
           and a.geo_unit_id is not distinct from v_place and a.as_of = (m ->> 'as_of')::date
           and a.record_status = 'active' and a.deleted_at is null and a.trust_level <> 'reference';
        if v_n = 0 then
          sp := sp || jsonb_build_object('action', 'insert');
        elsif v_n > 1 then
          sp := sp || jsonb_build_object('action', 'ambiguous');
          v_kind := 'ambiguous';
        else
          select a.* into v_cur from proj.aggregate_reports a
           where a.district_id = v_batch.district_id and a.indicator_code = sp ->> 'indicator'
             and a.programme_id is not distinct from (sp ->> 'programme_id')::uuid and a.sector_code is not distinct from sp ->> 'sector'
             and a.geo_unit_id is not distinct from v_place and a.as_of = (m ->> 'as_of')::date
             and a.record_status = 'active' and a.deleted_at is null and a.trust_level <> 'reference';
          if v_kind = 'none' then v_kind := 'name_geo'; end if;
          v_first := coalesce(v_first, v_cur.id);
          v_first_rv := coalesce(v_first_rv, v_cur.row_version);
          if v_cur.value is not distinct from (sp ->> 'value')::numeric and v_cur.target_value is not distinct from (sp ->> 'target')::numeric
             and v_cur.achieved_value is not distinct from (sp ->> 'achieved')::numeric then
            sp := sp || jsonb_build_object('action', 'unchanged', 'match_id', v_cur.id);
          else
            sp := sp || jsonb_build_object('action', 'conflict', 'match_id', v_cur.id, 'match_rv', v_cur.row_version, 'match_trust', v_cur.trust_level);
            select v_changes || coalesce(jsonb_agg(c) filter (where c is not null), '[]'::jsonb) into v_changes from (values
              (exchange.change(sp ->> 'value_col', v_cur.value::text, sp ->> 'value', 'replace')),
              (exchange.change(sp ->> 'target_col', v_cur.target_value::text, sp ->> 'target', 'replace')),
              (exchange.change(sp ->> 'achieved_col', v_cur.achieved_value::text, sp ->> 'achieved', 'replace'))
            ) as x(c) where c is not null and (c ->> 'from')::numeric is distinct from (c ->> 'to')::numeric;
          end if;
        end if;
        v_fig := v_fig || jsonb_build_array(sp);
      end loop;
      v_figs := v_fig;
      if v_kind = 'ambiguous' or exists (select 1 from jsonb_array_elements(v_figs) f where f ->> 'action' = 'conflict') then
        v_action := 'conflict';
      elsif exists (select 1 from jsonb_array_elements(v_figs) f where f ->> 'action' = 'insert') then
        v_action := 'insert';
      else
        v_action := 'unchanged';
      end if;
    else
      v_action := 'error'; v_kind := null; v_figs := '[]'::jsonb; v_first := null; v_first_rv := null;
    end if;

    update exchange.import_rows x
       set errors = v_errors,
           geo_unit_id = case when v_action = 'error' then null else v_place end,
           mapped = (m - '_figures' - '_geo_unit_id' - '_note' - '_label')
                    || jsonb_strip_nulls(jsonb_build_object('_figures', v_figs, '_geo_unit_id', v_place, '_note', v_note,
                         '_label', left(concat_ws(' · ', coalesce((select g.name_en from geo.geo_units g where g.id = v_place), m ->> 'mandal'),
                                                  coalesce(m ->> 'indicator', concat_ws(' / ', m ->> 'members_indicator', m ->> 'amount_indicator')),
                                                  m ->> 'as_of'), 300))),
           match_kind = v_kind,
           match_target_id = v_first,
           match_row_version = v_first_rv,
           match_label = (select left(string_agg(format('%s %s', f ->> 'indicator', coalesce(f ->> 'action', '')), '; '), 300)
                            from jsonb_array_elements(v_figs) f where f ? 'match_id'),
           candidates = '[]'::jsonb,
           changes = v_changes,
           action = v_action,
           decision = null
     where x.id = r.id;
  end loop;
  return exchange.action_counts(p_batch_id);
end;
$$;

comment on function proj.exchange_figure_stage(uuid) is 'Data Exchange stage function of the figure templates (security definer; exchange.import.run). Long layout: one figure per row; DRDA pair layout (params.layout pair): a members pair (target / achieved) and an amount pair per mandal row with the two indicators, programme, as-of date and source usually given once (fixed values). Place = the district (empty or a total label) or a mandal; the indicator''s breakdown (programme / sector / none), shape (value / pair), unit (₹ lakh becomes ₹ crore, noted in the source), whole counts, % <= 100, as-of date not in the future, one figure per indicator, breakdown, place and date in the file. Each figure is matched with the district''s own live figures of the same key (SERP reference figures never conflict): none = insert, same values = unchanged, other values = conflict, several = ambiguous. Row action: error | conflict | insert | unchanged.';

create function proj.exchange_figure_commit(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch  exchange.import_batches%rowtype := exchange.commit_batch(p_batch_id);
  v_today  date := (now() at time zone 'Asia/Kolkata')::date;
  r        record;
  m        jsonb;
  f        jsonb;
  v_id     uuid;
  v_first  uuid;
  v_done   jsonb;
  v_cur    proj.aggregate_reports%rowtype;
  v_ins    integer;
  v_cor    integer;
  v_result text;
  v_counts jsonb := jsonb_build_object('inserted', 0, 'updated', 0, 'skipped', 0);
begin
  -- A figure decided "use the file" must still be the active figure it was at validation.
  if exists (
       select 1 from exchange.import_rows x cross join lateral jsonb_array_elements(x.mapped -> '_figures') fe
         left join proj.aggregate_reports a on a.id = (fe ->> 'match_id')::uuid
        where x.batch_id = p_batch_id and x.action = 'conflict' and x.decision = 'update' and fe ->> 'action' = 'conflict'
          and (a.id is null or a.deleted_at is not null or a.record_status <> 'active' or a.row_version <> (fe ->> 'match_rv')::integer)) then
    raise exception using errcode = '40001', message = 'exchange: records changed after validation; validate the batch again';
  end if;

  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id order by x.row_no loop
    m := r.mapped;
    v_first := null; v_done := '[]'::jsonb; v_ins := 0; v_cor := 0;
    if r.action in ('insert', 'update', 'conflict') and r.decision is distinct from 'skip' then
      for f in select e from jsonb_array_elements(coalesce(m -> '_figures', '[]'::jsonb)) e loop
        v_id := null;
        if f ->> 'action' = 'conflict' and r.decision = 'update'
           and (select a.trust_level from proj.aggregate_reports a where a.id = (f ->> 'match_id')::uuid) = 'reported' then
          -- Correct the district's reported figure in place (proj.tg_aggregate_guard: proj.aggregate.create).
          select * into v_cur from proj.aggregate_reports where id = (f ->> 'match_id')::uuid;
          update proj.aggregate_reports a
             set value = (f ->> 'value')::numeric, target_value = (f ->> 'target')::numeric, achieved_value = (f ->> 'achieved')::numeric,
                 period_label = coalesce(m ->> 'period_label', a.period_label), source_note_en = m ->> '_note'
           where a.id = v_cur.id;
          v_id := v_cur.id;
          v_done := v_done || jsonb_build_array(jsonb_build_object('id', v_id, 'kind', 'correct', 'before', jsonb_build_object(
            'value', v_cur.value, 'target_value', v_cur.target_value, 'achieved_value', v_cur.achieved_value,
            'period_label', v_cur.period_label, 'source_note_en', v_cur.source_note_en)));
          v_cor := v_cor + 1;
        elsif f ->> 'action' = 'insert' or (f ->> 'action' in ('conflict', 'ambiguous') and r.decision in ('update', 'insert')) then
          -- A new reported figure (next to a verified one, which is never changed).
          insert into proj.aggregate_reports (district_id, geo_unit_id, indicator_code, programme_id, sector_code, value, target_value,
                                              achieved_value, unit, as_of, period_label, captured_on, source_note_en, source_note_te,
                                              trust_level, source_system, import_batch_id)
          values (v_batch.district_id, (m ->> '_geo_unit_id')::uuid, f ->> 'indicator', (f ->> 'programme_id')::uuid, f ->> 'sector',
                  (f ->> 'value')::numeric, (f ->> 'target')::numeric, (f ->> 'achieved')::numeric, f ->> 'unit', (m ->> 'as_of')::date,
                  m ->> 'period_label', v_today, m ->> '_note', m ->> 'source_note_te', 'reported', v_batch.external_system, v_batch.id)
          returning id into v_id;
          v_done := v_done || jsonb_build_array(jsonb_build_object('id', v_id, 'kind', 'insert'));
          v_ins := v_ins + 1;
        end if;
        v_first := coalesce(v_first, v_id);
      end loop;
    end if;
    v_result := case when v_cor > 0 then 'updated' when v_ins > 0 then 'inserted' else 'skipped' end;
    -- Versions right after the commit (rollback needs them unchanged).
    v_done := coalesce((select jsonb_agg(d || jsonb_build_object('rv', a.row_version) order by o)
                          from jsonb_array_elements(v_done) with ordinality as e(d, o)
                          join proj.aggregate_reports a on a.id = (d ->> 'id')::uuid), '[]'::jsonb);
    update exchange.import_rows x
       set committed_action = v_result, target_id = v_first,
           target_row_version = (select a.row_version from proj.aggregate_reports a where a.id = v_first),
           undo = case when v_result = 'skipped' then null else jsonb_build_object('figures', v_done) end
     where x.id = r.id;
    v_counts := jsonb_set(v_counts, array[v_result], to_jsonb((v_counts ->> v_result)::int + 1));
  end loop;
  return v_counts;
end;
$$;

comment on function proj.exchange_figure_commit(uuid) is 'Data Exchange commit function of the figure templates (security definer; exchange.import.commit plus proj.aggregate.create). Refuses undecided conflicts, the uploader above the self-commit limit and matched figures changed after validation (40001). Inserts reported figures (captured today, source_system = the batch''s external system, the source note required); "use the file" corrects a matched REPORTED figure in place and adds a new reported figure next to a verified one; "new record" adds one next to ambiguous matches. Stores what rollback needs per figure.';

create function proj.exchange_figure_rollback(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch exchange.import_batches%rowtype := exchange.rollback_batch(p_batch_id);
  r       record;
  f       jsonb;
  v_n     integer := 0;
begin
  if exists (
       select 1 from exchange.import_rows x cross join lateral jsonb_array_elements(x.undo -> 'figures') fe
         left join proj.aggregate_reports a on a.id = (fe ->> 'id')::uuid
        where x.batch_id = p_batch_id and x.committed_action in ('inserted', 'updated')
          and (a.id is null or a.deleted_at is not null or a.record_status <> 'active' or a.trust_level <> 'reported'
               or a.row_version <> (fe ->> 'rv')::integer)) then
    raise exception using errcode = '55000', message = 'exchange: records of this batch changed after the import; it can no longer be rolled back';
  end if;
  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id and x.committed_action in ('inserted', 'updated')
            order by x.row_no desc loop
    for f in select e from jsonb_array_elements(r.undo -> 'figures') e loop
      if f ->> 'kind' = 'insert' then
        -- Figures are never deleted: the imported figure is withdrawn with the reason (proj.tg_aggregate_guard).
        update proj.aggregate_reports set record_status = 'inactive',
               withdrawn_reason = left('Import rolled back (' || v_batch.file_name || ')', 500)
         where id = (f ->> 'id')::uuid;
      else
        update proj.aggregate_reports a
           set value = (f #>> '{before,value}')::numeric, target_value = (f #>> '{before,target_value}')::numeric,
               achieved_value = (f #>> '{before,achieved_value}')::numeric, period_label = f #>> '{before,period_label}',
               source_note_en = f #>> '{before,source_note_en}'
         where a.id = (f ->> 'id')::uuid;
      end if;
    end loop;
    v_n := v_n + 1;
  end loop;
  return jsonb_build_object('reverted', v_n);
end;
$$;

comment on function proj.exchange_figure_rollback(uuid) is 'Data Exchange rollback function of the figure templates (security definer; exchange.import.commit plus proj.aggregate.create). Only while every figure the batch wrote is still active, reported and of the version it left (else 55000): withdraws the figures it added (figures are never deleted; reason "Import rolled back") and corrects the ones it corrected back to their previous values.';

revoke execute on function proj.exchange_unit_stage(uuid), proj.exchange_unit_commit(uuid), proj.exchange_unit_rollback(uuid),
  proj.exchange_target_stage(uuid), proj.exchange_target_commit(uuid), proj.exchange_target_rollback(uuid),
  proj.exchange_figure_stage(uuid), proj.exchange_figure_commit(uuid), proj.exchange_figure_rollback(uuid) from public;
grant execute on function proj.exchange_unit_stage(uuid), proj.exchange_unit_commit(uuid), proj.exchange_unit_rollback(uuid),
  proj.exchange_target_stage(uuid), proj.exchange_target_commit(uuid), proj.exchange_target_rollback(uuid),
  proj.exchange_figure_stage(uuid), proj.exchange_figure_commit(uuid), proj.exchange_figure_rollback(uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Templates (insert-if-missing). The entrepreneur template's step-date columns come from the published project type
-- (its forward unit stages after the first), so they follow configuration, not code.
-- ---------------------------------------------------------------------------------------------
insert into exchange.templates (code, module_key, target, name_en, name_te, description_en, description_te, columns, params,
                                read_permission, stage_function, commit_function, rollback_function, sort_order)
select 'proj.women_entrepreneur', 'projects', 'proj.units', 'Women entrepreneurs (enterprise units)', 'మహిళా వ్యవస్థాపకులు (సంస్థ యూనిట్లు)',
       'One row per enterprise of an SHG woman: the SHG (official code, or name and village), sector and activity, credit and the stage reached with its dates. Each step becomes one recorded event with its own date. No member name or personal data is asked for or kept: remove such columns before uploading.',
       'SHG మహిళ ప్రతి సంస్థకు ఒక వరుస: SHG (అధికారిక కోడ్, లేదా పేరు మరియు గ్రామం), రంగం, కార్యకలాపం, రుణం, చేరిన దశ మరియు తేదీలు. ప్రతి దశ తన తేదీతో ఒక నమోదిత ఘటన అవుతుంది. సభ్యుల పేర్లు లేదా వ్యక్తిగత వివరాలు అడగము, ఉంచము: అప్‌లోడ్ ముందు అలాంటి నిలువు వరుసలు తొలగించండి.',
       (select jsonb_agg(c order by ord) from (
          select 1 as ord, jsonb_build_object('key', 'project_code', 'type', 'code', 'required', false, 'max', 40,
                   'label_en', 'Project code', 'label_te', 'ప్రాజెక్టు కోడ్', 'aliases', jsonb_build_array('project', 'prj code'),
                   'help_en', 'PRJ-… code of the entrepreneurs project. Empty = the district''s only open project of this type.',
                   'help_te', 'వ్యవస్థాపకుల ప్రాజెక్టు PRJ-… కోడ్. ఖాళీ = ఈ రకం జిల్లా ఏకైక ప్రాజెక్టు.', 'example', '') as c
          union all select 2, jsonb_build_object('key', 'unit_code', 'type', 'code', 'required', false, 'max', 40,
                   'label_en', 'Enterprise code', 'label_te', 'సంస్థ కోడ్', 'aliases', jsonb_build_array('unit code', 'enterprise id'),
                   'help_en', 'UNT-… code of an enterprise already recorded (to update it). Empty for new enterprises.',
                   'help_te', 'ఇప్పటికే నమోదైన సంస్థ UNT-… కోడ్ (మార్చడానికి). కొత్త వాటికి ఖాళీ.', 'example', '')
          union all select 3, jsonb_build_object('key', 'shg_code', 'type', 'code', 'required', false, 'max', 60,
                   'label_en', 'SHG code', 'label_te', 'SHG కోడ్', 'aliases', jsonb_build_array('shg id', 'shg official code', 'group code'),
                   'help_en', 'Official code of the SHG (already in the registry). Or give the SHG name and village.',
                   'help_te', 'SHG అధికారిక కోడ్ (రిజిస్టర్‌లో ఇప్పటికే ఉండాలి). లేదా SHG పేరు మరియు గ్రామం ఇవ్వండి.', 'example', 'EXAMPLE-SHG-001')
          union all select 4, jsonb_build_object('key', 'shg_name', 'type', 'text', 'required', false, 'max', 200,
                   'label_en', 'SHG name', 'label_te', 'SHG పేరు', 'aliases', jsonb_build_array('name of the shg', 'group name'),
                   'help_en', 'Name of the SHG, with its village, when the code is not known.',
                   'help_te', 'కోడ్ తెలియనప్పుడు SHG పేరు, గ్రామంతో.', 'example', '')
          union all select 5, jsonb_build_object('key', 'mandal', 'type', 'geo_mandal', 'required', true, 'max', 200,
                   'label_en', 'Mandal', 'label_te', 'మండలం', 'aliases', jsonb_build_array('mandal name'),
                   'help_en', 'Mandal as in LGD, or its LGD code.', 'help_te', 'LGD లో ఉన్న మండలం లేదా LGD కోడ్.', 'example', 'EXAMPLE mandal')
          union all select 6, jsonb_build_object('key', 'village', 'type', 'geo_village', 'required', false, 'max', 200,
                   'label_en', 'Village', 'label_te', 'గ్రామం', 'aliases', jsonb_build_array('village name'),
                   'help_en', 'Village of the enterprise (LGD name or code, inside the mandal); needed to find an SHG by name.',
                   'help_te', 'సంస్థ గ్రామం (మండలంలో LGD పేరు లేదా కోడ్); SHG ను పేరుతో కనుగొనడానికి అవసరం.', 'example', '')
          union all select 7, jsonb_build_object('key', 'sector', 'type', 'code', 'required', true, 'max', 60,
                   'label_en', 'Sector', 'label_te', 'రంగం', 'aliases', jsonb_build_array('livelihood sector', 'sector of activity'),
                   'help_en', 'A sector of the project type, by code or name: ' || coalesce((select string_agg(s ->> 'name_en', ', ')
                                 from jsonb_array_elements(t.template #> '{unit,sectors}') s), '') || '.',
                   'help_te', 'ప్రాజెక్టు రకంలోని రంగం (కోడ్ లేదా పేరు).',
                   'example', coalesce(t.template #>> '{unit,sectors,0,name_en}', ''))
          union all select 8, jsonb_build_object('key', 'activity_en', 'type', 'text', 'required', false, 'max', 300,
                   'label_en', 'Activity (English)', 'label_te', 'కార్యకలాపం (ఇంగ్లీష్)', 'aliases', jsonb_build_array('activity', 'enterprise activity', 'unit activity'),
                   'help_en', 'What the enterprise does, e.g. tailoring unit.', 'help_te', 'సంస్థ ఏమి చేస్తుంది, ఉదా. టైలరింగ్ యూనిట్.',
                   'example', 'EXAMPLE activity')
          union all select 9, jsonb_build_object('key', 'activity_te', 'type', 'text', 'required', false, 'max', 300,
                   'label_en', 'Activity (Telugu)', 'label_te', 'కార్యకలాపం (తెలుగు)', 'aliases', jsonb_build_array('activity in telugu'),
                   'help_en', 'Activity in Telugu script.', 'help_te', 'తెలుగు లిపిలో కార్యకలాపం.', 'example', '')
          union all select 10, jsonb_build_object('key', 'new_enterprise', 'type', 'choice', 'required', false, 'choices', jsonb_build_array('yes', 'no'),
                   'label_en', 'New enterprise', 'label_te', 'కొత్త సంస్థ', 'aliases', jsonb_build_array('new or existing'),
                   'help_en', 'yes = a new enterprise, no = an existing one expanded.', 'help_te', 'yes = కొత్త సంస్థ, no = ఉన్న సంస్థ విస్తరణ.', 'example', 'yes')
          union all select 11, jsonb_build_object('key', 'investment_amount', 'type', 'decimal', 'required', false,
                   'label_en', 'Investment (₹)', 'label_te', 'పెట్టుబడి (₹)', 'aliases', jsonb_build_array('unit cost', 'investment'),
                   'help_en', 'In rupees.', 'help_te', 'రూపాయల్లో.', 'example', '100000')
          union all select 12, jsonb_build_object('key', 'credit_amount', 'type', 'decimal', 'required', false,
                   'label_en', 'Credit (₹)', 'label_te', 'రుణం (₹)', 'aliases', jsonb_build_array('loan amount', 'credit'),
                   'help_en', 'Loan sanctioned, in rupees.', 'help_te', 'మంజూరైన రుణం, రూపాయల్లో.', 'example', '75000')
          union all select 13, jsonb_build_object('key', 'credit_fund_line', 'type', 'code', 'required', false, 'max', 80,
                   'label_en', 'Credit fund line (code)', 'label_te', 'రుణ నిధి (కోడ్)', 'aliases', jsonb_build_array('fund line', 'loan source'),
                   'help_en', 'Programme code of the fund line (see Schemes).', 'help_te', 'నిధి ప్రోగ్రామ్ కోడ్ (పథకాలు చూడండి).', 'example', '')
          union all select 14, jsonb_build_object('key', 'start_date', 'type', 'date', 'required', false,
                   'label_en', 'Identified on', 'label_te', 'గుర్తించిన తేదీ', 'aliases', jsonb_build_array('start date', 'date identified'),
                   'help_en', 'Date the enterprise was identified (the first stage). Empty = the first step date, else today.',
                   'help_te', 'సంస్థను గుర్తించిన తేదీ (మొదటి దశ). ఖాళీ = మొదటి దశ తేదీ, లేకపోతే ఈ రోజు.', 'example', '01/06/2026')
          union all select 15, jsonb_build_object('key', 'stage', 'type', 'code', 'required', false, 'max', 60,
                   'label_en', 'Stage reached', 'label_te', 'చేరిన దశ', 'aliases', jsonb_build_array('status', 'current stage'),
                   'help_en', 'Stage by code or name: ' || (select string_agg(s.name_en, ', ' order by s.seq) from proj.stage_list(t.template, 'unit') s
                                                             where not s.is_exception) || '. Empty = the furthest step with a date.',
                   'help_te', 'దశ కోడ్ లేదా పేరు. ఖాళీ = తేదీ ఉన్న చివరి దశ.',
                   'example', (select s.name_en from proj.stage_list(t.template, 'unit') s where not s.is_exception order by s.seq desc limit 1))
          union all
          select 20 + s.seq, jsonb_build_object('key', s.code || '_on', 'type', 'date', 'required', false,
                   'label_en', s.name_en || ' on', 'label_te', coalesce(s.name_te, s.name_en) || ' తేదీ',
                   'aliases', jsonb_build_array(s.name_en || ' date', 'date of ' || lower(s.name_en)),
                   'help_en', 'Date the enterprise reached ' || s.name_en || ' (DD/MM/YYYY). One event is recorded per step.',
                   'help_te', s.name_en || ' దశకు చేరిన తేదీ (DD/MM/YYYY). ప్రతి దశకు ఒక ఘటన నమోదవుతుంది.',
                   'example', case when s.seq = (select max(q.seq) from proj.stage_list(t.template, 'unit') q where not q.is_exception)
                                   then '15/09/2026' else '' end)
            from proj.stage_list(t.template, 'unit') s
           where not s.is_exception and s.seq > 1
        ) cols),
       jsonb_build_object('project_type', t.code, 'write_permissions', jsonb_build_array('proj.unit.create', 'proj.unit.update')),
       'proj.unit.read', 'proj.exchange_unit_stage(uuid)'::regprocedure, 'proj.exchange_unit_commit(uuid)'::regprocedure,
       'proj.exchange_unit_rollback(uuid)'::regprocedure, 310
  from proj.project_types t
 where t.code = 'ent.women_entrepreneurs' and t.status = 'published' and t.district_id is null
   and t.version = (select max(v.version) from proj.project_types v where v.code = t.code and v.status = 'published' and v.district_id is null)
on conflict (code) do nothing;

insert into exchange.templates (code, module_key, target, name_en, name_te, description_en, description_te, columns, params,
                                read_permission, stage_function, commit_function, rollback_function, sort_order)
values
('proj.target', 'schemes', 'proj.targets', 'Scheme targets (district and mandal)', 'పథకాల లక్ష్యాలు (జిల్లా, మండలం)',
 'One row per target: programme code, financial year, optional quarter, the mandal (empty or "Total" = the whole district) and the value in the scheme''s unit. A different value for an existing target is shown for your decision. Committing needs the right to set targets.',
 'ప్రతి లక్ష్యానికి ఒక వరుస: ప్రోగ్రామ్ కోడ్, ఆర్థిక సంవత్సరం, త్రైమాసికం (ఐచ్ఛికం), మండలం (ఖాళీ లేదా "Total" = మొత్తం జిల్లా), పథకం యూనిట్‌లో విలువ. ఉన్న లక్ష్యానికి వేరే విలువ మీ నిర్ణయానికి చూపిస్తాం. కమిట్‌కు లక్ష్యాలు నిర్ణయించే హక్కు అవసరం.',
 $cols$[
  {"key": "programme", "type": "code", "required": true, "max": 80, "label_en": "Programme code", "label_te": "ప్రోగ్రామ్ కోడ్",
   "aliases": ["scheme", "scheme code", "programme", "fund line"], "help_en": "Code of the scheme or fund line (see Schemes), e.g. as listed in the scheme catalogue.",
   "help_te": "పథకం లేదా నిధి కోడ్ (పథకాలు చూడండి).", "example": "EXAMPLE.programme"},
  {"key": "financial_year", "type": "text", "required": true, "max": 9, "label_en": "Financial year", "label_te": "ఆర్థిక సంవత్సరం",
   "aliases": ["fy", "year"], "help_en": "2026-27 (also 2026-2027 or 2026/27).", "help_te": "2026-27 (2026-2027 లేదా 2026/27 కూడా).", "example": "2026-27"},
  {"key": "quarter", "type": "integer", "required": false, "max_value": 4, "label_en": "Quarter", "label_te": "త్రైమాసికం", "aliases": ["qtr"],
   "help_en": "1 (Apr-Jun) to 4 (Jan-Mar); empty = the whole year.", "help_te": "1 (ఏప్రి-జూన్) నుండి 4 (జన-మార్చి); ఖాళీ = మొత్తం సంవత్సరం.", "example": ""},
  {"key": "mandal", "type": "geo_mandal", "required": false, "max": 200, "label_en": "Mandal", "label_te": "మండలం", "aliases": ["mandal name", "place"],
   "help_en": "Mandal as in LGD; empty or Total = the whole district.", "help_te": "LGD లో ఉన్న మండలం; ఖాళీ లేదా Total = మొత్తం జిల్లా.", "example": "EXAMPLE mandal"},
  {"key": "target_value", "type": "decimal", "required": true, "label_en": "Target", "label_te": "లక్ష్యం", "aliases": ["target", "value", "physical target", "financial target"],
   "help_en": "The target in the scheme's unit (whole number for counts).", "help_te": "పథకం యూనిట్‌లో లక్ష్యం (సంఖ్యలకు పూర్ణ సంఖ్య).", "example": "120"},
  {"key": "unit", "type": "choice", "required": false, "choices": ["count", "percent", "inr_crore", "inr_lakh", "acres", "tonnes"],
   "label_en": "Unit", "label_te": "యూనిట్", "aliases": ["units", "in"], "help_en": "Optional check: must match the scheme's unit; inr lakh is converted to ₹ crore.",
   "help_te": "ఐచ్ఛికం: పథకం యూనిట్‌తో సరిపోవాలి; ₹ లక్షలు ₹ కోట్లుగా మారుస్తాం.", "example": ""},
  {"key": "source_note", "type": "text", "required": true, "max": 900, "label_en": "Source note", "label_te": "మూలం",
   "aliases": ["source", "reference", "letter"], "help_en": "Where the target comes from: letter, action plan or decision and its date (often the same for the whole file).",
   "help_te": "లక్ష్యం ఎక్కడి నుండి: లేఖ, కార్యాచరణ ప్రణాళిక లేదా నిర్ణయం మరియు తేదీ (తరచుగా మొత్తం ఫైల్‌కు ఒకటే).", "example": "EXAMPLE – action plan letter and date"},
  {"key": "source_note_te", "type": "text", "required": false, "max": 1500, "label_en": "Source note (Telugu)", "label_te": "మూలం (తెలుగు)", "aliases": [],
   "help_en": "Optional.", "help_te": "ఐచ్ఛికం.", "example": ""}
 ]$cols$::jsonb,
 '{"write_permissions": ["proj.target.set"], "delegation": "target.set", "total_labels": ["Total", "Grand total", "District total", "District", "మొత్తం"]}'::jsonb,
 'proj.target.read', 'proj.exchange_target_stage(uuid)'::regprocedure, 'proj.exchange_target_commit(uuid)'::regprocedure,
 'proj.exchange_target_rollback(uuid)'::regprocedure, 320),
('proj.figure', 'programmes', 'proj.aggregate_reports', 'Figures (one figure per row)', 'గణాంకాలు (వరుసకు ఒకటి)',
 'One figure per row: indicator code, programme or sector when the indicator is broken down, the mandal (empty or "Total" = the district), the value or target and achieved, the as-of date and the source (required). Figures enter as reported; a different value for an existing district figure is shown for your decision.',
 'వరుసకు ఒక గణాంకం: సూచిక కోడ్, సూచిక విభజన ఉంటే ప్రోగ్రామ్ లేదా రంగం, మండలం (ఖాళీ లేదా "Total" = జిల్లా), విలువ లేదా లక్ష్యం మరియు సాధన, తేదీ, మూలం (తప్పనిసరి). గణాంకాలు reported గా చేరతాయి; ఉన్న జిల్లా గణాంకానికి వేరే విలువ మీ నిర్ణయానికి చూపిస్తాం.',
 $cols$[
  {"key": "indicator", "type": "code", "required": true, "max": 80, "label_en": "Indicator code", "label_te": "సూచిక కోడ్", "aliases": ["indicator", "kpi"],
   "help_en": "Code from the indicator registry (see Figures).", "help_te": "సూచికల రిజిస్ట్రీ నుండి కోడ్ (గణాంకాలు చూడండి).", "example": "EXAMPLE.indicator"},
  {"key": "programme", "type": "code", "required": false, "max": 80, "label_en": "Programme code", "label_te": "ప్రోగ్రామ్ కోడ్", "aliases": ["scheme", "fund line"],
   "help_en": "For indicators broken down by programme.", "help_te": "ప్రోగ్రామ్ వారీ సూచికలకు.", "example": ""},
  {"key": "sector", "type": "code", "required": false, "max": 40, "label_en": "Sector code", "label_te": "రంగం కోడ్", "aliases": ["sector"],
   "help_en": "For indicators broken down by sector (e.g. livestock).", "help_te": "రంగం వారీ సూచికలకు (ఉదా. livestock).", "example": ""},
  {"key": "mandal", "type": "geo_mandal", "required": false, "max": 200, "label_en": "Mandal", "label_te": "మండలం", "aliases": ["mandal name", "place"],
   "help_en": "Mandal as in LGD; empty or Total = the whole district.", "help_te": "LGD లో ఉన్న మండలం; ఖాళీ లేదా Total = మొత్తం జిల్లా.", "example": "EXAMPLE mandal"},
  {"key": "value", "type": "decimal", "required": false, "label_en": "Value", "label_te": "విలువ", "aliases": ["count", "number", "figure"],
   "help_en": "For indicators with one value.", "help_te": "ఒక విలువ ఉన్న సూచికలకు.", "example": "25"},
  {"key": "target", "type": "decimal", "required": false, "label_en": "Target / identified", "label_te": "లక్ష్యం / గుర్తించినవి", "aliases": ["target", "identified"],
   "help_en": "For indicators with a target and an achieved value.", "help_te": "లక్ష్యం మరియు సాధన ఉన్న సూచికలకు.", "example": ""},
  {"key": "achieved", "type": "decimal", "required": false, "label_en": "Achieved / grounded", "label_te": "సాధించినవి / గ్రౌండ్ అయినవి",
   "aliases": ["achievement", "achieved", "grounded"], "help_en": "With the target.", "help_te": "లక్ష్యంతో పాటు.", "example": ""},
  {"key": "unit", "type": "choice", "required": false, "choices": ["count", "percent", "inr_crore", "inr_lakh", "acres", "tonnes"],
   "label_en": "Unit", "label_te": "యూనిట్", "aliases": ["units"], "help_en": "Optional check: must match the indicator's unit; inr lakh is converted to ₹ crore.",
   "help_te": "ఐచ్ఛికం: సూచిక యూనిట్‌తో సరిపోవాలి; ₹ లక్షలు ₹ కోట్లుగా మారుస్తాం.", "example": ""},
  {"key": "as_of", "type": "date", "required": true, "label_en": "As of", "label_te": "తేదీ నాటికి", "aliases": ["as on", "date", "as of date"],
   "help_en": "Date the figure describes (not in the future).", "help_te": "గణాంకం ఏ తేదీ నాటిదో (భవిష్యత్ కాదు).", "example": "31/10/2026"},
  {"key": "period_label", "type": "text", "required": false, "max": 120, "label_en": "Period", "label_te": "కాలం", "aliases": ["period"],
   "help_en": "Period wording, e.g. Cumulative to Oct 2026.", "help_te": "కాలం, ఉదా. అక్టోబర్ 2026 వరకు మొత్తం.", "example": ""},
  {"key": "source_note", "type": "text", "required": true, "max": 900, "label_en": "Source note", "label_te": "మూలం", "aliases": ["source", "reference"],
   "help_en": "Document, sheet and date the figure comes from (required).", "help_te": "గణాంకం ఏ పత్రం, షీట్, తేదీ నుండి (తప్పనిసరి).",
   "example": "EXAMPLE – DRDA report and date"},
  {"key": "source_note_te", "type": "text", "required": false, "max": 1500, "label_en": "Source note (Telugu)", "label_te": "మూలం (తెలుగు)", "aliases": [],
   "help_en": "Optional.", "help_te": "ఐచ్ఛికం.", "example": ""}
 ]$cols$::jsonb,
 '{"layout": "long", "write_permissions": ["proj.aggregate.create"], "total_labels": ["Total", "Grand total", "District total", "District", "మొత్తం"]}'::jsonb,
 'proj.aggregate.read', 'proj.exchange_figure_stage(uuid)'::regprocedure, 'proj.exchange_figure_commit(uuid)'::regprocedure,
 'proj.exchange_figure_rollback(uuid)'::regprocedure, 330),
('proj.figure_pair', 'programmes', 'proj.aggregate_reports', 'Mandal-wise target & achievement (DRDA sheet)', 'మండలాల వారీ లక్ష్యం & సాధన (DRDA షీట్)',
 'The DRDA''s mandal-wise "target & achievement" sheet as it is: Mandal | Target members | Target amount | Achievement members | Achievement amount (the Total row = the district). Give the members indicator, the amount indicator, the programme, the as-of date and the source once for the whole file in the Map step ("same value for every row"), and the amount unit when the sheet is in ₹ lakh.',
 'DRDA మండలాల వారీ "లక్ష్యం & సాధన" షీట్ ఉన్నట్లే: మండలం | లక్ష్య సభ్యులు | లక్ష్య మొత్తం | సాధించిన సభ్యులు | సాధించిన మొత్తం (Total వరుస = జిల్లా). సభ్యుల సూచిక, మొత్తం సూచిక, ప్రోగ్రామ్, తేదీ, మూలాన్ని మ్యాప్ దశలో మొత్తం ఫైల్‌కు ఒకసారి ఇవ్వండి ("ప్రతి వరుసకు ఒకే విలువ"); షీట్ ₹ లక్షల్లో ఉంటే మొత్తం యూనిట్ ఇవ్వండి.',
 $cols$[
  {"key": "mandal", "type": "geo_mandal", "required": true, "max": 200, "label_en": "Mandal", "label_te": "మండలం", "aliases": ["mandal name", "name of the mandal"],
   "help_en": "Mandal as in LGD; the Total row = the whole district.", "help_te": "LGD లో ఉన్న మండలం; Total వరుస = మొత్తం జిల్లా.", "example": "EXAMPLE mandal"},
  {"key": "target_members", "type": "decimal", "required": false, "label_en": "Target members", "label_te": "లక్ష్య సభ్యులు",
   "aliases": ["target no of members", "target (members)", "members target"], "help_en": "Target, members (a count).", "help_te": "లక్ష్యం, సభ్యులు (సంఖ్య).", "example": "1200"},
  {"key": "target_amount", "type": "decimal", "required": false, "label_en": "Target amount", "label_te": "లక్ష్య మొత్తం",
   "aliases": ["target (amount)", "amount target", "target amount in crores", "target amount in lakhs"], "help_en": "Target, amount (₹ crore, or ₹ lakh with the unit).",
   "help_te": "లక్ష్యం, మొత్తం (₹ కోట్లు, లేదా యూనిట్‌తో ₹ లక్షలు).", "example": "15.5"},
  {"key": "achieved_members", "type": "decimal", "required": false, "label_en": "Achievement members", "label_te": "సాధించిన సభ్యులు",
   "aliases": ["achievement no of members", "achievement (members)", "members achieved"], "help_en": "Achievement, members (a count).",
   "help_te": "సాధన, సభ్యులు (సంఖ్య).", "example": "800"},
  {"key": "achieved_amount", "type": "decimal", "required": false, "label_en": "Achievement amount", "label_te": "సాధించిన మొత్తం",
   "aliases": ["achievement (amount)", "amount achieved", "achievement amount in crores", "achievement amount in lakhs"],
   "help_en": "Achievement, amount (same unit as the target amount).", "help_te": "సాధన, మొత్తం (లక్ష్య మొత్తం యూనిట్‌లోనే).", "example": "10.25"},
  {"key": "members_indicator", "type": "code", "required": false, "max": 80, "label_en": "Members indicator (code)", "label_te": "సభ్యుల సూచిక (కోడ్)", "aliases": [],
   "help_en": "Indicator code of the members pair (target / achieved), usually the same for the whole file.",
   "help_te": "సభ్యుల జత సూచిక కోడ్ (లక్ష్యం / సాధన), సాధారణంగా మొత్తం ఫైల్‌కు ఒకటే.", "example": "EXAMPLE.members_indicator"},
  {"key": "amount_indicator", "type": "code", "required": false, "max": 80, "label_en": "Amount indicator (code)", "label_te": "మొత్తం సూచిక (కోడ్)", "aliases": [],
   "help_en": "Indicator code of the amount pair, usually the same for the whole file.", "help_te": "మొత్తం జత సూచిక కోడ్, సాధారణంగా మొత్తం ఫైల్‌కు ఒకటే.",
   "example": "EXAMPLE.amount_indicator"},
  {"key": "programme", "type": "code", "required": false, "max": 80, "label_en": "Programme code", "label_te": "ప్రోగ్రామ్ కోడ్", "aliases": ["scheme", "fund line"],
   "help_en": "Programme or fund line when the indicators are broken down by programme.", "help_te": "సూచికలు ప్రోగ్రామ్ వారీ అయితే ప్రోగ్రామ్ లేదా నిధి.", "example": ""},
  {"key": "unit", "type": "choice", "required": false, "choices": ["inr_crore", "inr_lakh"], "label_en": "Amount unit", "label_te": "మొత్తం యూనిట్",
   "aliases": ["amount in"], "help_en": "inr crore (default) or inr lakh (converted to ₹ crore; the lakh values are kept in the source note).",
   "help_te": "inr crore (డిఫాల్ట్) లేదా inr lakh (₹ కోట్లుగా మారుస్తాం; లక్షల విలువలు మూలంలో ఉంటాయి).", "example": ""},
  {"key": "as_of", "type": "date", "required": true, "label_en": "As of", "label_te": "తేదీ నాటికి", "aliases": ["as on", "date"],
   "help_en": "Date the sheet describes (often in its title).", "help_te": "షీట్ ఏ తేదీ నాటిదో (తరచుగా శీర్షికలో).", "example": "26/11/2026"},
  {"key": "period_label", "type": "text", "required": false, "max": 120, "label_en": "Period", "label_te": "కాలం", "aliases": ["period"],
   "help_en": "E.g. Target to Mar 2027, achievement to Nov 2026.", "help_te": "ఉదా. మార్చి 2027 వరకు లక్ష్యం, నవంబర్ 2026 వరకు సాధన.", "example": ""},
  {"key": "source_note", "type": "text", "required": true, "max": 900, "label_en": "Source note", "label_te": "మూలం", "aliases": ["source"],
   "help_en": "The report and its date (required).", "help_te": "నివేదిక మరియు తేదీ (తప్పనిసరి).", "example": "EXAMPLE – Target & achievement report and date"}
 ]$cols$::jsonb,
 '{"layout": "pair", "write_permissions": ["proj.aggregate.create"], "total_labels": ["Total", "Grand total", "District total", "District", "మొత్తం"]}'::jsonb,
 'proj.aggregate.read', 'proj.exchange_figure_stage(uuid)'::regprocedure, 'proj.exchange_figure_commit(uuid)'::regprocedure,
 'proj.exchange_figure_rollback(uuid)'::regprocedure, 340)
on conflict (code) do nothing;
