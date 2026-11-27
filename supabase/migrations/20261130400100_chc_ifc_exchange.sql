-- Modules: chc + ifc · Data Exchange targets for Custom Hiring Centres and Integrated Farming Clusters (DATABASE_DESIGN
-- §9.1.1, §14.4.1, §14.5.1; OPEN_DECISIONS #72, #280-#299). Four templates and two sets of target functions:
--   chc.centre        centres, matched by name + mandal (chc.centres has no code, OPEN_DECISIONS #282); the managing FPO /
--                     VO / MS linked by its official code (link role chc_manager)
--   chc.equipment     implements of a centre (the centre by name + mandal), matched by registration number, then label
--   ifc.cluster       clusters, matched by cluster code, then name + primary mandal; the FPO by its official code
--   ifc.cluster_area  further mandals and villages of a cluster: villages by LGD name within the mandal, unmatched ones
--                     reported as row errors, never guessed
-- As for institutions (ADR-25): filling an empty field is an update; replacing a value, an ambiguous match or any change to
-- a verified record is a conflict; a record changed after validation stops the commit (40001); rollback only while
-- untouched (55000). The functions are SECURITY DEFINER; stage needs exchange.import.run, commit and rollback need
-- exchange.import.commit AND the module's write rights (template params.write_permissions: chc.centre.create /
-- chc.centre.update, ifc.cluster.create / ifc.cluster.update). Writes run with the committer's session, so the
-- registers' own guards (trust ladder, institution links) apply and the committer is the last editor (OPEN_DECISIONS #63).
-- Counts only: no member, household or personal data column (OPEN_DECISIONS #10).

-- ---------------------------------------------------------------------------------------------
-- CHC: stage
-- ---------------------------------------------------------------------------------------------
create function chc.exchange_stage(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch   exchange.import_batches%rowtype := exchange.stage_batch(p_batch_id);
  v_entity  text;
  v_today   date := (now() at time zone 'Asia/Kolkata')::date;
  r         record;
  m         jsonb;
  v_errors  jsonb;
  v_mandal  uuid;
  v_mpath   extensions.ltree;
  v_village uuid;
  v_n       integer;
  v_inst    record;
  v_ikind   text;
  v_centre  chc.centres%rowtype;
  v_cur     chc.centres%rowtype;
  v_eq      chc.equipment%rowtype;
  v_kind    text;
  v_cands   jsonb;
  v_changes jsonb;
  v_action  text;
  v_label   text;
  v_working text;
begin
  select t.params ->> 'entity' into v_entity from exchange.templates t where t.code = v_batch.template_code;
  if v_entity is null or v_entity not in ('centre', 'equipment') then
    raise exception using errcode = '22023', message = 'exchange: the template has no CHC entity';
  end if;

  -- Duplicates inside the file: the first occurrence stays, later ones are errors.
  update exchange.import_rows u
     set errors = u.errors || jsonb_build_array(jsonb_build_object('column', d.col, 'code', 'duplicate_in_file'))
    from (
      select id, case when v_entity = 'centre' then 'name_en' else 'label' end as col from (
        select id, row_number() over (
                 partition by lower(coalesce(mapped ->> 'mandal', '')),
                              exchange.norm_name(case when v_entity = 'centre' then mapped ->> 'name_en' else mapped ->> 'centre_name' end),
                              case when v_entity = 'equipment' then exchange.norm_name(mapped ->> 'label') else '' end
                 order by row_no) as rn
          from exchange.import_rows
         where batch_id = p_batch_id and (mapped ? 'name_en' or mapped ? 'label')) a where rn > 1
      union all
      select id, 'registration_no' from (
        select id, row_number() over (partition by lower(mapped ->> 'registration_no') order by row_no) as rn
          from exchange.import_rows where batch_id = p_batch_id and v_entity = 'equipment' and mapped ? 'registration_no') b where rn > 1
    ) d
   where u.id = d.id;

  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id order by x.row_no loop
    m := r.mapped;
    v_errors := r.errors;
    v_mandal := null; v_mpath := null; v_village := null; v_inst := null; v_ikind := null; v_centre := null; v_cur := null;
    v_eq := null; v_kind := 'none'; v_cands := '[]'::jsonb; v_changes := '[]'::jsonb; v_label := null; v_working := null; v_action := null;

    -- Place: the mandal (required by the dictionary), the village within it.
    if m ? 'mandal' then
      select g.unit_id, g.matches into v_mandal, v_n from exchange.geo_match(v_batch.district_id, 'mandal', null, m ->> 'mandal') g;
      if v_mandal is null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'mandal', 'code', case when v_n = 0 then 'mandal_not_found' else 'mandal_ambiguous' end));
      else
        select g.path into v_mpath from geo.geo_units g where g.id = v_mandal;
      end if;
    end if;
    if v_entity = 'centre' and m ? 'village' and v_mandal is not null then
      select g.unit_id, g.matches into v_village, v_n from exchange.geo_match(v_batch.district_id, 'village', v_mpath, m ->> 'village') g;
      if v_village is null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'village', 'code', case when v_n = 0 then 'village_not_found' else 'village_ambiguous' end));
      end if;
    end if;

    if v_entity = 'centre' then
      -- The managing institution by official code (a type that may run a CHC: link role chc_manager).
      if m ? 'managed_by_code' then
        select count(*) into v_n from inst.institutions i join inst.institution_types t on t.code = i.type_code
         where i.district_id = v_batch.district_id and i.deleted_at is null and lower(i.official_code) = lower(m ->> 'managed_by_code')
           and 'chc_manager' = any (t.link_roles);
        if v_n = 1 then
          select i.id, i.type_code, i.status, i.official_code into v_inst from inst.institutions i join inst.institution_types t on t.code = i.type_code
           where i.district_id = v_batch.district_id and i.deleted_at is null and lower(i.official_code) = lower(m ->> 'managed_by_code')
             and 'chc_manager' = any (t.link_roles);
          v_ikind := case when v_inst.type_code in ('fpo', 'vo', 'ms') then v_inst.type_code else 'other' end;
          if v_inst.status not in ('active', 'dormant') then
            v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'managed_by_code', 'code', 'institution_closed'));
          elsif m ? 'managed_by_kind' and m ->> 'managed_by_kind' <> v_ikind then
            v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'managed_by_kind', 'code', 'kind_mismatch'));
          end if;
        else
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'managed_by_code',
                        'code', case when v_n = 0 then 'institution_not_found' else 'institution_ambiguous' end));
        end if;
      end if;
      if (m ->> 'opened_on')::date > v_today then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'opened_on', 'code', 'future'));
      end if;
      if (m ->> 'committee_formed_on')::date > v_today then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'committee_formed_on', 'code', 'future'));
      end if;
      v_label := left(coalesce(m ->> 'name_en', '') || coalesce(' · ' || (m ->> 'mandal'), ''), 300);
    else
      -- The centre by name within the mandal (import the centres first).
      if v_mandal is not null and m ? 'centre_name' then
        select count(*) into v_n from chc.centres c
         where c.district_id = v_batch.district_id and c.deleted_at is null and c.geo_path operator(extensions.<@) v_mpath
           and (exchange.norm_name(c.name_en) = exchange.norm_name(m ->> 'centre_name') or exchange.norm_name(c.name_te) = exchange.norm_name(m ->> 'centre_name'));
        if v_n = 1 then
          select c.* into v_centre from chc.centres c
           where c.district_id = v_batch.district_id and c.deleted_at is null and c.geo_path operator(extensions.<@) v_mpath
             and (exchange.norm_name(c.name_en) = exchange.norm_name(m ->> 'centre_name') or exchange.norm_name(c.name_te) = exchange.norm_name(m ->> 'centre_name'));
        else
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'centre_name', 'code', case when v_n = 0 then 'centre_not_found' else 'centre_ambiguous' end));
        end if;
      end if;
      v_working := coalesce(m ->> 'working', case when m ? 'not_working_reason' then 'no' end);
      if v_working = 'no' and not (m ? 'not_working_reason') then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'not_working_reason', 'code', 'reason_required'));
      elsif v_working = 'yes' and (m ? 'not_working_reason' or m ? 'not_working_note') then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'not_working_reason', 'code', 'reason_not_allowed'));
      end if;
      if (m ->> 'purchased_on')::date > v_today then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'purchased_on', 'code', 'future'));
      end if;
      v_label := left(coalesce(m ->> 'label', '') || coalesce(' · ' || (m ->> 'centre_name'), ''), 300);
    end if;

    if jsonb_array_length(v_errors) > 0 then
      v_action := 'error';
      v_kind := null;
    elsif v_entity = 'centre' then
      select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'label', c.name_en) order by c.name_en), '[]'::jsonb), count(*)
        into v_cands, v_n
        from chc.centres c
       where c.district_id = v_batch.district_id and c.deleted_at is null and c.geo_path operator(extensions.<@) v_mpath
         and (exchange.norm_name(c.name_en) = exchange.norm_name(m ->> 'name_en')
              or (m ? 'name_te' and exchange.norm_name(c.name_te) = exchange.norm_name(m ->> 'name_te')));
      if v_n = 1 then
        select c.* into v_cur from chc.centres c where c.id = (v_cands -> 0 ->> 'id')::uuid;
        v_kind := 'name_geo'; v_cands := '[]'::jsonb;
      elsif v_n > 1 then
        v_kind := 'ambiguous';
      else
        v_cands := '[]'::jsonb;
      end if;
      if v_kind = 'ambiguous' then
        v_action := 'conflict';
      elsif v_cur.id is null then
        v_action := 'insert';
      else
        select coalesce(jsonb_agg(c) filter (where c is not null), '[]'::jsonb) into v_changes from (values
          (case when exchange.norm_name(m ->> 'name_en') is distinct from exchange.norm_name(v_cur.name_en)
                then exchange.change('name_en', v_cur.name_en, m ->> 'name_en') end),
          (case when exchange.norm_name(m ->> 'name_te') is distinct from exchange.norm_name(v_cur.name_te)
                then exchange.change('name_te', v_cur.name_te, m ->> 'name_te') end),
          (case when v_village is not null and v_village is distinct from v_cur.geo_unit_id
                then exchange.change('village', (select g.name_en from geo.geo_units g where g.id = v_cur.geo_unit_id and g.level = 'village'),
                                     (select g.name_en from geo.geo_units g where g.id = v_village)) end),
          (exchange.change('managed_by_kind', v_cur.managed_by_kind, coalesce(m ->> 'managed_by_kind', v_ikind))),
          (case when v_inst.id is not null and v_inst.id is distinct from v_cur.managed_by_institution_id
                then exchange.change('managed_by_code', (select i.official_code from inst.institutions i where i.id = v_cur.managed_by_institution_id),
                                     v_inst.official_code) end),
          (exchange.change('opened_on', v_cur.opened_on::text, m ->> 'opened_on')),
          (exchange.change('committee_formed_on', v_cur.committee_formed_on::text, m ->> 'committee_formed_on')),
          (exchange.change('committee_size', v_cur.committee_size::text, m ->> 'committee_size')),
          (exchange.change('status', v_cur.status, m ->> 'status')),
          (exchange.change('notes', v_cur.notes, m ->> 'notes'))
        ) as x(c);
      end if;
    else
      -- Match 1: registration number within the centre; match 2: label (implements with another number are different ones).
      v_n := 0;
      if m ? 'registration_no' then
        select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'label', e.label || coalesce(' (' || e.registration_no || ')', '')) order by e.label), '[]'::jsonb),
               count(*)
          into v_cands, v_n
          from chc.equipment e
         where e.centre_id = v_centre.id and e.deleted_at is null and lower(e.registration_no) = lower(m ->> 'registration_no');
      end if;
      if v_n = 0 then
        select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'label', e.label || coalesce(' (' || e.registration_no || ')', '')) order by e.label), '[]'::jsonb),
               count(*)
          into v_cands, v_n
          from chc.equipment e
         where e.centre_id = v_centre.id and e.deleted_at is null and exchange.norm_name(e.label) = exchange.norm_name(m ->> 'label')
           and (e.registration_no is null or not (m ? 'registration_no'));
      end if;
      if v_n = 1 then
        select e.* into v_eq from chc.equipment e where e.id = (v_cands -> 0 ->> 'id')::uuid;
        v_kind := case when m ? 'registration_no' and lower(v_eq.registration_no) = lower(m ->> 'registration_no') then 'official_code' else 'name_geo' end;
        v_cands := '[]'::jsonb;
      elsif v_n > 1 then
        v_kind := 'ambiguous';
      else
        v_cands := '[]'::jsonb;
      end if;
      if v_kind = 'ambiguous' then
        v_action := 'conflict';
      elsif v_eq.id is null then
        v_action := 'insert';
      else
        select coalesce(jsonb_agg(c) filter (where c is not null), '[]'::jsonb) into v_changes from (values
          (case when exchange.norm_name(m ->> 'label') is distinct from exchange.norm_name(v_eq.label) then exchange.change('label', v_eq.label, m ->> 'label') end),
          (exchange.change('equipment_type', v_eq.equipment_type, m ->> 'equipment_type')),
          (exchange.change('make', v_eq.make, m ->> 'make')),
          (exchange.change('model', v_eq.model, m ->> 'model')),
          (exchange.change('specification', v_eq.specification, m ->> 'specification')),
          (case when v_eq.registration_no is null then exchange.change('registration_no', null, m ->> 'registration_no') end),
          (exchange.change('purchase_value', v_eq.purchase_value::text, (m ->> 'purchase_value')::numeric(14, 2)::text)),
          (exchange.change('purchased_on', v_eq.purchased_on::text, m ->> 'purchased_on')),
          (exchange.change('condition', v_eq.condition, m ->> 'condition')),
          (exchange.change('working', case when v_eq.is_working then 'yes' else 'no' end, v_working)),
          (exchange.change('not_working_reason', v_eq.not_working_reason, m ->> 'not_working_reason')),
          (exchange.change('not_working_note', v_eq.not_working_note, m ->> 'not_working_note'))
        ) as x(c);
      end if;
    end if;

    if v_action is null then
      if jsonb_array_length(v_changes) = 0 then
        v_action := 'unchanged';
      elsif coalesce(v_cur.trust_level, v_eq.trust_level) = 'verified'
            or exists (select 1 from jsonb_array_elements(v_changes) c where c ->> 'kind' = 'replace') then
        v_action := 'conflict';
      else
        v_action := 'update';
      end if;
    end if;

    update exchange.import_rows x
       set errors = v_errors,
           geo_unit_id = case when v_action = 'error' then null else coalesce(v_village, v_centre.geo_unit_id, v_mandal) end,
           mapped = (m - '_geo_unit_id' - '_institution_id' - '_managed_by_kind' - '_centre_id' - '_label' - '_working')
                    || jsonb_strip_nulls(jsonb_build_object(
                         '_geo_unit_id', case when v_entity = 'centre' then coalesce(v_village, v_mandal) end,
                         '_institution_id', v_inst.id,
                         '_managed_by_kind', case when v_entity = 'centre' then coalesce(m ->> 'managed_by_kind', v_ikind) end,
                         '_centre_id', v_centre.id,
                         '_working', v_working,
                         '_label', v_label)),
           match_kind = v_kind,
           match_target_id = coalesce(v_cur.id, v_eq.id),
           match_row_version = coalesce(v_cur.row_version, v_eq.row_version),
           match_label = case when v_cur.id is not null then left(v_cur.name_en, 300)
                              when v_eq.id is not null then left(v_eq.label || coalesce(' (' || v_eq.registration_no || ')', ''), 300) end,
           candidates = v_cands,
           changes = case when coalesce(v_cur.trust_level, v_eq.trust_level) = 'verified' and v_action = 'conflict'
                          then v_changes || jsonb_build_array(jsonb_build_object('field', 'trust_level', 'from', 'verified', 'to', 'reported', 'kind', 'replace'))
                          else v_changes end,
           action = v_action,
           decision = null
     where x.id = r.id;
  end loop;
  return exchange.action_counts(p_batch_id);
end;
$$;

comment on function chc.exchange_stage(uuid) is 'Data Exchange stage function of the CHC templates (security definer; exchange.import.run). Centres: place = mandal (+ village within it), managing institution by official code (link role chc_manager, kind derived from its type), dates not in the future; matched by name (English or Telugu) inside the mandal. Equipment: the centre by name inside the mandal, working / reason rule, purchase date not in the future; matched by registration number, then label within the centre. Duplicates inside the file are errors. Action insert | update (fills only) | unchanged | conflict (replaces a value, ambiguous or verified) | error.';

-- ---------------------------------------------------------------------------------------------
-- CHC: commit
-- ---------------------------------------------------------------------------------------------
create function chc.exchange_commit(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch  exchange.import_batches%rowtype := exchange.commit_batch(p_batch_id);
  v_entity text;
  r        record;
  m        jsonb;
  ch       jsonb;
  v_id     uuid;
  v_undo   jsonb;
  v_result text;
  v_c      chc.centres%rowtype;
  v_e      chc.equipment%rowtype;
  v_counts jsonb := jsonb_build_object('inserted', 0, 'updated', 0, 'skipped', 0);
begin
  select t.params ->> 'entity' into v_entity from exchange.templates t where t.code = v_batch.template_code;
  -- Never overwrite a record that changed after validation.
  if exists (
       select 1 from exchange.import_rows x
         left join chc.centres c on v_entity = 'centre' and c.id = x.match_target_id
         left join chc.equipment e on v_entity = 'equipment' and e.id = x.match_target_id
        where x.batch_id = p_batch_id and x.match_target_id is not null
          and (x.action = 'update' or (x.action = 'conflict' and x.decision = 'update'))
          and (coalesce(c.id, e.id) is null or coalesce(c.deleted_at, e.deleted_at) is not null
               or coalesce(c.row_version, e.row_version) <> x.match_row_version)) then
    raise exception using errcode = '40001', message = 'exchange: records changed after validation; validate the batch again';
  end if;
  if v_entity = 'equipment' and exists (
       select 1 from exchange.import_rows x left join chc.centres c on c.id = (x.mapped ->> '_centre_id')::uuid
        where x.batch_id = p_batch_id and (x.action = 'insert' or x.decision in ('insert', 'update') or x.action = 'update')
          and (c.id is null or c.deleted_at is not null)) then
    raise exception using errcode = '40001', message = 'exchange: records changed after validation; validate the batch again';
  end if;

  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id order by x.row_no loop
    m := r.mapped;
    ch := r.changes;
    v_id := null; v_undo := null;
    if r.action in ('error', 'unchanged') or r.decision = 'skip' or r.action is null then
      v_result := 'skipped';
    elsif v_entity = 'centre' and (r.action = 'insert' or r.decision = 'insert') then
      insert into chc.centres (district_id, geo_unit_id, name_en, name_te, managed_by_kind, managed_by_institution_id, opened_on,
                               committee_formed_on, committee_size, status, notes, source_system, import_batch_id)
      values (v_batch.district_id, (m ->> '_geo_unit_id')::uuid, m ->> 'name_en', m ->> 'name_te', m ->> '_managed_by_kind',
              (m ->> '_institution_id')::uuid, (m ->> 'opened_on')::date, (m ->> 'committee_formed_on')::date,
              (m ->> 'committee_size')::smallint, coalesce(m ->> 'status', 'operational'), m ->> 'notes', v_batch.external_system, v_batch.id)
      returning id into v_id;
      v_undo := jsonb_build_object('kind', 'insert');
      v_result := 'inserted';
    elsif v_entity = 'equipment' and (r.action = 'insert' or r.decision = 'insert') then
      insert into chc.equipment (centre_id, district_id, equipment_type, label, make, model, specification, registration_no, purchase_value,
                                 purchased_on, condition, is_working, not_working_reason, not_working_note, source_system, import_batch_id)
      values ((m ->> '_centre_id')::uuid, v_batch.district_id, m ->> 'equipment_type', m ->> 'label', m ->> 'make', m ->> 'model',
              m ->> 'specification', m ->> 'registration_no', (m ->> 'purchase_value')::numeric, (m ->> 'purchased_on')::date, m ->> 'condition',
              coalesce(m ->> '_working', 'yes') = 'yes',
              m ->> 'not_working_reason', m ->> 'not_working_note', v_batch.external_system, v_batch.id)
      returning id into v_id;
      v_undo := jsonb_build_object('kind', 'insert');
      v_result := 'inserted';
    elsif v_entity = 'centre' then
      v_id := r.match_target_id;
      select * into v_c from chc.centres where id = v_id;
      v_undo := jsonb_build_object('kind', 'update', 'before', jsonb_build_object(
        'name_en', v_c.name_en, 'name_te', v_c.name_te, 'geo_unit_id', v_c.geo_unit_id, 'managed_by_kind', v_c.managed_by_kind,
        'managed_by_institution_id', v_c.managed_by_institution_id, 'opened_on', v_c.opened_on, 'committee_formed_on', v_c.committee_formed_on,
        'committee_size', v_c.committee_size, 'status', v_c.status, 'notes', v_c.notes, 'import_batch_id', v_c.import_batch_id));
      update chc.centres c
         set name_en = case when exchange.has_change(ch, 'name_en') then m ->> 'name_en' else c.name_en end,
             name_te = case when exchange.has_change(ch, 'name_te') then m ->> 'name_te' else c.name_te end,
             geo_unit_id = case when exchange.has_change(ch, 'village') then (m ->> '_geo_unit_id')::uuid else c.geo_unit_id end,
             managed_by_kind = case when exchange.has_change(ch, 'managed_by_kind') then m ->> '_managed_by_kind' else c.managed_by_kind end,
             managed_by_institution_id = case when exchange.has_change(ch, 'managed_by_code') then (m ->> '_institution_id')::uuid
                                              else c.managed_by_institution_id end,
             opened_on = case when exchange.has_change(ch, 'opened_on') then (m ->> 'opened_on')::date else c.opened_on end,
             committee_formed_on = case when exchange.has_change(ch, 'committee_formed_on') then (m ->> 'committee_formed_on')::date else c.committee_formed_on end,
             committee_size = case when exchange.has_change(ch, 'committee_size') then (m ->> 'committee_size')::smallint else c.committee_size end,
             status = case when exchange.has_change(ch, 'status') then m ->> 'status' else c.status end,
             notes = case when exchange.has_change(ch, 'notes') then m ->> 'notes' else c.notes end,
             import_batch_id = v_batch.id
       where c.id = v_id;
      v_result := 'updated';
    else
      v_id := r.match_target_id;
      select * into v_e from chc.equipment where id = v_id;
      v_undo := jsonb_build_object('kind', 'update', 'before', jsonb_build_object(
        'equipment_type', v_e.equipment_type, 'label', v_e.label, 'make', v_e.make, 'model', v_e.model, 'specification', v_e.specification,
        'registration_no', v_e.registration_no, 'purchase_value', v_e.purchase_value, 'purchased_on', v_e.purchased_on,
        'condition', v_e.condition, 'is_working', v_e.is_working, 'not_working_reason', v_e.not_working_reason,
        'not_working_note', v_e.not_working_note, 'import_batch_id', v_e.import_batch_id));
      update chc.equipment e
         set label = case when exchange.has_change(ch, 'label') then m ->> 'label' else e.label end,
             equipment_type = case when exchange.has_change(ch, 'equipment_type') then m ->> 'equipment_type' else e.equipment_type end,
             make = case when exchange.has_change(ch, 'make') then m ->> 'make' else e.make end,
             model = case when exchange.has_change(ch, 'model') then m ->> 'model' else e.model end,
             specification = case when exchange.has_change(ch, 'specification') then m ->> 'specification' else e.specification end,
             registration_no = case when exchange.has_change(ch, 'registration_no') then m ->> 'registration_no' else e.registration_no end,
             purchase_value = case when exchange.has_change(ch, 'purchase_value') then (m ->> 'purchase_value')::numeric else e.purchase_value end,
             purchased_on = case when exchange.has_change(ch, 'purchased_on') then (m ->> 'purchased_on')::date else e.purchased_on end,
             condition = case when exchange.has_change(ch, 'condition') then m ->> 'condition' else e.condition end,
             -- Working again clears the reason; not working takes the file's reason (required by the stage).
             is_working = case when exchange.has_change(ch, 'working') then m ->> '_working' = 'yes' else e.is_working end,
             not_working_reason = case when exchange.has_change(ch, 'working') and m ->> '_working' = 'yes' then null
                                       when exchange.has_change(ch, 'not_working_reason') then m ->> 'not_working_reason' else e.not_working_reason end,
             not_working_note = case when exchange.has_change(ch, 'working') and m ->> '_working' = 'yes' then null
                                     when exchange.has_change(ch, 'not_working_note') then m ->> 'not_working_note' else e.not_working_note end,
             import_batch_id = v_batch.id
       where e.id = v_id;
      v_result := 'updated';
    end if;

    update exchange.import_rows x
       set committed_action = v_result,
           target_id = v_id,
           target_row_version = coalesce((select c.row_version from chc.centres c where v_entity = 'centre' and c.id = v_id),
                                         (select e.row_version from chc.equipment e where v_entity = 'equipment' and e.id = v_id)),
           undo = v_undo
     where x.id = r.id;
    v_counts := jsonb_set(v_counts, array[v_result], to_jsonb((v_counts ->> v_result)::int + 1));
  end loop;
  return v_counts;
end;
$$;

comment on function chc.exchange_commit(uuid) is 'Data Exchange commit function of the CHC templates (security definer; exchange.import.commit plus chc.centre.create / chc.centre.update, exchange.commit_batch). Refuses undecided conflicts, the uploader above the self-commit limit and records (or the equipment''s centre) changed after validation (40001). Inserts centres / equipment (source_system = the batch''s external system, trust reported) and applies only the listed changes to matched ones, storing the previous values for rollback. Writes run with the committer''s session, so the trust guard and the institution-link rule apply.';

-- ---------------------------------------------------------------------------------------------
-- CHC: rollback (only while untouched)
-- ---------------------------------------------------------------------------------------------
create function chc.exchange_rollback(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch  exchange.import_batches%rowtype := exchange.rollback_batch(p_batch_id);
  v_entity text;
  r        record;
  b        jsonb;
  v_n      integer := 0;
begin
  select t.params ->> 'entity' into v_entity from exchange.templates t where t.code = v_batch.template_code;
  if exists (
       select 1 from exchange.import_rows x
         left join chc.centres c on v_entity = 'centre' and c.id = x.target_id
         left join chc.equipment e on v_entity = 'equipment' and e.id = x.target_id
        where x.batch_id = p_batch_id and x.committed_action in ('inserted', 'updated')
          and (coalesce(c.id, e.id) is null or coalesce(c.deleted_at, e.deleted_at) is not null
               or coalesce(c.row_version, e.row_version) <> x.target_row_version)) then
    raise exception using errcode = '55000', message = 'exchange: records of this batch changed after the import; it can no longer be rolled back';
  end if;
  if exists (
       select 1 from exchange.import_rows x
        where x.batch_id = p_batch_id and x.committed_action = 'inserted'
          and ((v_entity = 'centre' and (exists (select 1 from chc.equipment q where q.centre_id = x.target_id and q.deleted_at is null)
                                         or exists (select 1 from chc.rate_cards q where q.centre_id = x.target_id and q.deleted_at is null)
                                         or exists (select 1 from chc.bookings q where q.centre_id = x.target_id and q.deleted_at is null)
                                         or exists (select 1 from chc.maintenance q where q.centre_id = x.target_id and q.deleted_at is null)
                                         or exists (select 1 from proj.links q where q.chc_centre_id = x.target_id and q.deleted_at is null)))
               or (v_entity = 'equipment' and (exists (select 1 from chc.bookings q where q.equipment_id = x.target_id and q.deleted_at is null)
                                               or exists (select 1 from chc.maintenance q where q.equipment_id = x.target_id and q.deleted_at is null))))) then
    raise exception using errcode = '55000', message = 'exchange: other records now link to records of this batch; it can no longer be rolled back';
  end if;

  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id and x.committed_action in ('inserted', 'updated')
            order by x.row_no desc loop
    b := r.undo -> 'before';
    if r.committed_action = 'inserted' and v_entity = 'centre' then
      update chc.centres set deleted_at = now(), record_status = 'deleted' where id = r.target_id;
    elsif r.committed_action = 'inserted' then
      update chc.equipment set deleted_at = now(), record_status = 'deleted' where id = r.target_id;
    elsif v_entity = 'centre' then
      update chc.centres c
         set name_en = b ->> 'name_en', name_te = b ->> 'name_te', geo_unit_id = (b ->> 'geo_unit_id')::uuid,
             managed_by_kind = b ->> 'managed_by_kind', managed_by_institution_id = (b ->> 'managed_by_institution_id')::uuid,
             opened_on = (b ->> 'opened_on')::date, committee_formed_on = (b ->> 'committee_formed_on')::date,
             committee_size = (b ->> 'committee_size')::smallint, status = b ->> 'status', notes = b ->> 'notes',
             import_batch_id = (b ->> 'import_batch_id')::uuid
       where c.id = r.target_id;
    else
      update chc.equipment e
         set equipment_type = b ->> 'equipment_type', label = b ->> 'label', make = b ->> 'make', model = b ->> 'model',
             specification = b ->> 'specification', registration_no = b ->> 'registration_no',
             purchase_value = (b ->> 'purchase_value')::numeric, purchased_on = (b ->> 'purchased_on')::date, condition = b ->> 'condition',
             is_working = (b ->> 'is_working')::boolean, not_working_reason = b ->> 'not_working_reason',
             not_working_note = b ->> 'not_working_note', import_batch_id = (b ->> 'import_batch_id')::uuid
       where e.id = r.target_id;
    end if;
    v_n := v_n + 1;
  end loop;
  return jsonb_build_object('reverted', v_n);
end;
$$;

comment on function chc.exchange_rollback(uuid) is 'Data Exchange rollback function of the CHC templates (security definer; exchange.import.commit plus the CHC write rights). Only while untouched: every centre / implement the batch wrote still has the version it left, and nothing (equipment, rates, hires, maintenance, project links) now refers to a record it created (else 55000). Soft-deletes what it inserted and restores the previous values of what it updated.';

-- ---------------------------------------------------------------------------------------------
-- IFC: stage
-- ---------------------------------------------------------------------------------------------
create function ifc.exchange_stage(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch   exchange.import_batches%rowtype := exchange.stage_batch(p_batch_id);
  v_entity  text;
  v_today   date := (now() at time zone 'Asia/Kolkata')::date;
  r         record;
  m         jsonb;
  v_errors  jsonb;
  v_mandal  uuid;
  v_mpath   extensions.ltree;
  v_cmandal uuid;
  v_village uuid;
  v_area    uuid;
  v_n       integer;
  v_phase   text;
  v_inst    record;
  v_cl      ifc.clusters%rowtype;
  v_cur     ifc.clusters%rowtype;
  v_kind    text;
  v_cands   jsonb;
  v_changes jsonb;
  v_action  text;
  v_label   text;
  v_code    text;
begin
  select t.params ->> 'entity' into v_entity from exchange.templates t where t.code = v_batch.template_code;
  if v_entity is null or v_entity not in ('cluster', 'area') then
    raise exception using errcode = '22023', message = 'exchange: the template has no IFC entity';
  end if;

  -- Duplicates inside the file.
  update exchange.import_rows u
     set errors = u.errors || jsonb_build_array(jsonb_build_object('column', d.col, 'code', 'duplicate_in_file'))
    from (
      select id, 'cluster_code' as col from (
        select id, row_number() over (partition by upper(mapped ->> 'cluster_code') order by row_no) as rn
          from exchange.import_rows where batch_id = p_batch_id and v_entity = 'cluster' and mapped ? 'cluster_code') a where rn > 1
      union all
      select id, 'name_en' from (
        select id, row_number() over (partition by exchange.norm_name(mapped ->> 'name_en'), lower(coalesce(mapped ->> 'mandal', '')) order by row_no) as rn
          from exchange.import_rows where batch_id = p_batch_id and v_entity = 'cluster' and mapped ? 'name_en') b where rn > 1
      union all
      select id, case when mapped ? 'village' then 'village' else 'mandal' end from (
        select id, mapped, row_number() over (
                 partition by upper(coalesce(mapped ->> 'cluster_code', '')), exchange.norm_name(coalesce(mapped ->> 'cluster_name', '')),
                              lower(coalesce(mapped ->> 'cluster_mandal', '')), lower(coalesce(mapped ->> 'mandal', '')),
                              lower(coalesce(mapped ->> 'village', ''))
                 order by row_no) as rn
          from exchange.import_rows where batch_id = p_batch_id and v_entity = 'area') c where rn > 1
    ) d
   where u.id = d.id;

  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id order by x.row_no loop
    m := r.mapped;
    v_errors := r.errors;
    v_mandal := null; v_mpath := null; v_cmandal := null; v_village := null; v_area := null; v_phase := null; v_inst := null;
    v_cl := null; v_cur := null; v_kind := 'none'; v_cands := '[]'::jsonb; v_changes := '[]'::jsonb; v_label := null;
    v_code := upper(m ->> 'cluster_code');

    if m ? 'mandal' then
      select g.unit_id, g.matches into v_mandal, v_n from exchange.geo_match(v_batch.district_id, 'mandal', null, m ->> 'mandal') g;
      if v_mandal is null then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'mandal', 'code', case when v_n = 0 then 'mandal_not_found' else 'mandal_ambiguous' end));
      else
        select g.path into v_mpath from geo.geo_units g where g.id = v_mandal;
      end if;
    end if;

    if v_entity = 'cluster' then
      if v_code is not null and v_code !~ '^[A-Z0-9][A-Z0-9/_.-]{0,39}$' then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'cluster_code', 'code', 'code_format'));
      end if;
      -- Phase I / II / III (also written 1 / 2 / 3 or "Phase 2").
      if m ? 'phase' then
        v_phase := case regexp_replace(upper(m ->> 'phase'), '^PHASE[ -]*', '')
                     when 'I' then 'I' when '1' then 'I' when 'II' then 'II' when '2' then 'II' when 'III' then 'III' when '3' then 'III' end;
        if v_phase is null then
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'phase', 'code', 'choice'));
        end if;
      end if;
      if m ? 'fpo_code' then
        select count(*) into v_n from inst.institutions i join inst.institution_types t on t.code = i.type_code
         where i.district_id = v_batch.district_id and i.deleted_at is null and lower(i.official_code) = lower(m ->> 'fpo_code')
           and 'ifc_fpo' = any (t.link_roles);
        if v_n = 1 then
          select i.id, i.status, i.official_code into v_inst from inst.institutions i join inst.institution_types t on t.code = i.type_code
           where i.district_id = v_batch.district_id and i.deleted_at is null and lower(i.official_code) = lower(m ->> 'fpo_code')
             and 'ifc_fpo' = any (t.link_roles);
          if v_inst.status not in ('active', 'dormant') then
            v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'fpo_code', 'code', 'institution_closed'));
          end if;
        else
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'fpo_code',
                        'code', case when v_n = 0 then 'institution_not_found' else 'institution_ambiguous' end));
        end if;
      end if;
      if (m ->> 'covered_as_of')::date > v_today then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'covered_as_of', 'code', 'future'));
      end if;
      if m ? 'covered_households' and not (m ? 'covered_as_of') then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'covered_as_of', 'code', 'as_of_required'));
      end if;
      if m ? 'covered_households' and not (m ? 'covered_source') then
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'covered_source', 'code', 'source_required'));
      end if;
      v_label := left(coalesce(v_code || ' · ', '') || coalesce(m ->> 'name_en', ''), 300);

      if jsonb_array_length(v_errors) = 0 then
        -- Match 1: cluster code; match 2: name inside the primary mandal.
        if v_code is not null then
          select c.* into v_cur from ifc.clusters c
           where c.district_id = v_batch.district_id and c.deleted_at is null and upper(c.cluster_code) = v_code;
          if v_cur.id is not null then v_kind := 'official_code'; end if;
        end if;
        if v_cur.id is null then
          select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'label', c.cluster_code || ' · ' || c.name_en) order by c.cluster_code), '[]'::jsonb), count(*)
            into v_cands, v_n
            from ifc.clusters c
           where c.district_id = v_batch.district_id and c.deleted_at is null and c.geo_unit_id = v_mandal
             and (exchange.norm_name(c.name_en) = exchange.norm_name(m ->> 'name_en')
                  or (m ? 'name_te' and exchange.norm_name(c.name_te) = exchange.norm_name(m ->> 'name_te')));
          if v_n = 1 then
            select c.* into v_cur from ifc.clusters c where c.id = (v_cands -> 0 ->> 'id')::uuid;
            v_kind := 'name_geo'; v_cands := '[]'::jsonb;
          elsif v_n > 1 then
            v_kind := 'ambiguous';
          else
            v_cands := '[]'::jsonb;
          end if;
        end if;
        if v_cur.id is null and v_kind <> 'ambiguous' then
          if v_code is null then
            v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'cluster_code', 'code', 'code_required'));
          end if;
          if v_phase is null and not (m ? 'phase') then
            v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'phase', 'code', 'required'));
          end if;
        end if;
      end if;

      if jsonb_array_length(v_errors) > 0 then
        v_action := 'error'; v_kind := null; v_cands := '[]'::jsonb; v_cur := null;
      elsif v_kind = 'ambiguous' then
        v_action := 'conflict';
      elsif v_cur.id is null then
        v_action := 'insert';
      else
        select coalesce(jsonb_agg(c) filter (where c is not null), '[]'::jsonb) into v_changes from (values
          (exchange.change('cluster_code', v_cur.cluster_code, case when upper(v_cur.cluster_code) <> v_code then v_code end)),
          (case when exchange.norm_name(m ->> 'name_en') is distinct from exchange.norm_name(v_cur.name_en)
                then exchange.change('name_en', v_cur.name_en, m ->> 'name_en') end),
          (case when exchange.norm_name(m ->> 'name_te') is distinct from exchange.norm_name(v_cur.name_te)
                then exchange.change('name_te', v_cur.name_te, m ->> 'name_te') end),
          (case when v_mandal is distinct from v_cur.geo_unit_id
                then exchange.change('mandal', (select g.name_en from geo.geo_units g where g.id = v_cur.geo_unit_id),
                                     (select g.name_en from geo.geo_units g where g.id = v_mandal)) end),
          (exchange.change('phase', v_cur.phase, v_phase)),
          (case when v_inst.id is not null and v_inst.id is distinct from v_cur.linked_fpo_institution_id
                then exchange.change('fpo_code', (select i.official_code from inst.institutions i where i.id = v_cur.linked_fpo_institution_id),
                                     v_inst.official_code) end),
          (exchange.change('target_households', v_cur.target_households::text, m ->> 'target_households')),
          (exchange.change('covered_households', v_cur.covered_households::text, m ->> 'covered_households',
             case when v_cur.covered_as_of is not null and (m ->> 'covered_as_of')::date > v_cur.covered_as_of then 'newer' end)),
          (exchange.change('covered_as_of', v_cur.covered_as_of::text, m ->> 'covered_as_of',
             case when v_cur.covered_as_of is not null and (m ->> 'covered_as_of')::date > v_cur.covered_as_of then 'newer' end)),
          (exchange.change('covered_source', v_cur.covered_source, m ->> 'covered_source',
             case when v_cur.covered_as_of is not null and (m ->> 'covered_as_of')::date > v_cur.covered_as_of then 'newer' end)),
          (exchange.change('notes', v_cur.notes, m ->> 'notes'))
        ) as x(c);
        if jsonb_array_length(v_changes) = 0 then
          v_action := 'unchanged';
        elsif v_cur.trust_level = 'verified' or exists (select 1 from jsonb_array_elements(v_changes) c where c ->> 'kind' = 'replace') then
          v_action := 'conflict';
        else
          v_action := 'update';
        end if;
      end if;
    else
      -- Area: the cluster by code, else by name inside its primary mandal (cluster_mandal, or the area's mandal).
      if v_code is not null then
        select count(*) into v_n from ifc.clusters c where c.district_id = v_batch.district_id and c.deleted_at is null and upper(c.cluster_code) = v_code;
        if v_n = 1 then
          select c.* into v_cl from ifc.clusters c where c.district_id = v_batch.district_id and c.deleted_at is null and upper(c.cluster_code) = v_code;
        else
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'cluster_code', 'code', 'cluster_not_found'));
        end if;
      elsif m ? 'cluster_name' then
        if m ? 'cluster_mandal' then
          select g.unit_id, g.matches into v_cmandal, v_n from exchange.geo_match(v_batch.district_id, 'mandal', null, m ->> 'cluster_mandal') g;
          if v_cmandal is null then
            v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'cluster_mandal', 'code', case when v_n = 0 then 'mandal_not_found' else 'mandal_ambiguous' end));
          end if;
        else
          v_cmandal := v_mandal;
        end if;
        if v_cmandal is not null then
          select count(*) into v_n from ifc.clusters c
           where c.district_id = v_batch.district_id and c.deleted_at is null and c.geo_unit_id = v_cmandal
             and (exchange.norm_name(c.name_en) = exchange.norm_name(m ->> 'cluster_name') or exchange.norm_name(c.name_te) = exchange.norm_name(m ->> 'cluster_name'));
          if v_n = 1 then
            select c.* into v_cl from ifc.clusters c
             where c.district_id = v_batch.district_id and c.deleted_at is null and c.geo_unit_id = v_cmandal
               and (exchange.norm_name(c.name_en) = exchange.norm_name(m ->> 'cluster_name') or exchange.norm_name(c.name_te) = exchange.norm_name(m ->> 'cluster_name'));
          else
            v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'cluster_name', 'code', case when v_n = 0 then 'cluster_not_found' else 'cluster_ambiguous' end));
          end if;
        end if;
      else
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'cluster_code', 'code', 'cluster_required'));
      end if;
      -- The covered village by its LGD name (or code) inside the mandal; never guessed.
      if m ? 'village' and v_mandal is not null then
        select g.unit_id, g.matches into v_village, v_n from exchange.geo_match(v_batch.district_id, 'village', v_mpath, m ->> 'village') g;
        if v_village is null then
          v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'village', 'code', case when v_n = 0 then 'village_not_found' else 'village_ambiguous' end));
        end if;
      end if;
      v_area := coalesce(v_village, v_mandal);
      v_label := left(coalesce(v_cl.cluster_code || ' · ', '') || coalesce(m ->> 'village', m ->> 'mandal', ''), 300);
      if jsonb_array_length(v_errors) > 0 then
        v_action := 'error'; v_kind := null;
      elsif v_village is null and v_area = v_cl.geo_unit_id then
        -- The primary mandal is the cluster itself, not an extra area.
        v_action := 'unchanged';
        v_kind := 'name_geo';
      elsif exists (select 1 from ifc.cluster_areas a where a.cluster_id = v_cl.id and a.area_unit_id = v_area and a.deleted_at is null) then
        v_action := 'unchanged';
        v_kind := 'name_geo';
      else
        v_action := 'insert';
      end if;
    end if;

    update exchange.import_rows x
       set errors = v_errors,
           geo_unit_id = case when v_action = 'error' then null else coalesce(v_area, v_mandal) end,
           mapped = (m - '_geo_unit_id' - '_institution_id' - '_phase' - '_cluster_id' - '_area_unit_id' - '_label' - '_code')
                    || jsonb_strip_nulls(jsonb_build_object(
                         '_geo_unit_id', v_mandal, '_institution_id', v_inst.id, '_phase', v_phase, '_cluster_id', v_cl.id,
                         '_area_unit_id', case when v_entity = 'area' then v_area end, '_label', v_label, '_code', v_code)),
           match_kind = v_kind,
           match_target_id = case when v_entity = 'cluster' then v_cur.id
                                  else (select a.id from ifc.cluster_areas a where a.cluster_id = v_cl.id and a.area_unit_id = v_area and a.deleted_at is null limit 1) end,
           match_row_version = v_cur.row_version,
           match_label = case when v_cur.id is not null then left(v_cur.cluster_code || ' · ' || v_cur.name_en, 300)
                              when v_entity = 'area' and v_cl.id is not null then left(v_cl.cluster_code || ' · ' || v_cl.name_en, 300) end,
           candidates = v_cands,
           changes = case when v_cur.trust_level = 'verified' and v_action = 'conflict'
                          then v_changes || jsonb_build_array(jsonb_build_object('field', 'trust_level', 'from', 'verified', 'to', 'reported', 'kind', 'replace'))
                          else v_changes end,
           action = v_action,
           decision = null
     where x.id = r.id;
  end loop;
  return exchange.action_counts(p_batch_id);
end;
$$;

comment on function ifc.exchange_stage(uuid) is 'Data Exchange stage function of the IFC templates (security definer; exchange.import.run). Clusters: primary mandal, phase I/II/III (also 1/2/3), FPO by official code (link role ifc_fpo), a covered count with its as-of date and source; matched by cluster code, then name inside the primary mandal; a new cluster needs a code and a phase. Areas: the cluster by code or by name inside its primary mandal; the mandal and the village by LGD name or code inside the mandal (unmatched = row error, never guessed); an area already recorded, or the primary mandal itself, is unchanged. Duplicates inside the file are errors.';

-- ---------------------------------------------------------------------------------------------
-- IFC: commit
-- ---------------------------------------------------------------------------------------------
create function ifc.exchange_commit(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch  exchange.import_batches%rowtype := exchange.commit_batch(p_batch_id);
  v_entity text;
  r        record;
  m        jsonb;
  ch       jsonb;
  v_id     uuid;
  v_undo   jsonb;
  v_result text;
  v_c      ifc.clusters%rowtype;
  v_counts jsonb := jsonb_build_object('inserted', 0, 'updated', 0, 'skipped', 0);
begin
  select t.params ->> 'entity' into v_entity from exchange.templates t where t.code = v_batch.template_code;
  if exists (
       select 1 from exchange.import_rows x left join ifc.clusters c on c.id = x.match_target_id
        where x.batch_id = p_batch_id and v_entity = 'cluster' and x.match_target_id is not null
          and (x.action = 'update' or (x.action = 'conflict' and x.decision = 'update'))
          and (c.id is null or c.deleted_at is not null or c.row_version <> x.match_row_version))
     or exists (
       select 1 from exchange.import_rows x left join ifc.clusters c on c.id = (x.mapped ->> '_cluster_id')::uuid
        where x.batch_id = p_batch_id and v_entity = 'area' and x.action = 'insert' and (c.id is null or c.deleted_at is not null)) then
    raise exception using errcode = '40001', message = 'exchange: records changed after validation; validate the batch again';
  end if;

  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id order by x.row_no loop
    m := r.mapped;
    ch := r.changes;
    v_id := null; v_undo := null;
    if r.action in ('error', 'unchanged') or r.decision = 'skip' or r.action is null then
      v_result := 'skipped';
    elsif v_entity = 'area' then
      -- Another row of this batch (or of another one) may have added the same area since validation.
      select a.id into v_id from ifc.cluster_areas a
       where a.cluster_id = (m ->> '_cluster_id')::uuid and a.area_unit_id = (m ->> '_area_unit_id')::uuid and a.deleted_at is null;
      if v_id is not null then
        v_result := 'skipped';
        v_id := null;
      else
        insert into ifc.cluster_areas (cluster_id, district_id, area_unit_id, source_system, import_batch_id)
        values ((m ->> '_cluster_id')::uuid, v_batch.district_id, (m ->> '_area_unit_id')::uuid, v_batch.external_system, v_batch.id)
        returning id into v_id;
        v_undo := jsonb_build_object('kind', 'insert');
        v_result := 'inserted';
      end if;
    elsif r.action = 'insert' or r.decision = 'insert' then
      insert into ifc.clusters (district_id, geo_unit_id, cluster_code, name_en, name_te, phase, linked_fpo_institution_id, target_households,
                                covered_households, covered_as_of, covered_source, notes, source_system, import_batch_id)
      values (v_batch.district_id, (m ->> '_geo_unit_id')::uuid, m ->> '_code', m ->> 'name_en', m ->> 'name_te', m ->> '_phase',
              (m ->> '_institution_id')::uuid, (m ->> 'target_households')::integer, (m ->> 'covered_households')::integer,
              (m ->> 'covered_as_of')::date, m ->> 'covered_source', m ->> 'notes', v_batch.external_system, v_batch.id)
      returning id into v_id;
      v_undo := jsonb_build_object('kind', 'insert');
      v_result := 'inserted';
    else
      v_id := r.match_target_id;
      select * into v_c from ifc.clusters where id = v_id;
      v_undo := jsonb_build_object('kind', 'update', 'before', jsonb_build_object(
        'cluster_code', v_c.cluster_code, 'name_en', v_c.name_en, 'name_te', v_c.name_te, 'geo_unit_id', v_c.geo_unit_id, 'phase', v_c.phase,
        'linked_fpo_institution_id', v_c.linked_fpo_institution_id, 'target_households', v_c.target_households,
        'covered_households', v_c.covered_households, 'covered_as_of', v_c.covered_as_of, 'covered_source', v_c.covered_source,
        'notes', v_c.notes, 'import_batch_id', v_c.import_batch_id));
      update ifc.clusters c
         set cluster_code = case when exchange.has_change(ch, 'cluster_code') then m ->> '_code' else c.cluster_code end,
             name_en = case when exchange.has_change(ch, 'name_en') then m ->> 'name_en' else c.name_en end,
             name_te = case when exchange.has_change(ch, 'name_te') then m ->> 'name_te' else c.name_te end,
             geo_unit_id = case when exchange.has_change(ch, 'mandal') then (m ->> '_geo_unit_id')::uuid else c.geo_unit_id end,
             phase = case when exchange.has_change(ch, 'phase') then m ->> '_phase' else c.phase end,
             linked_fpo_institution_id = case when exchange.has_change(ch, 'fpo_code') then (m ->> '_institution_id')::uuid else c.linked_fpo_institution_id end,
             target_households = case when exchange.has_change(ch, 'target_households') then (m ->> 'target_households')::integer else c.target_households end,
             covered_households = case when exchange.has_change(ch, 'covered_households') then (m ->> 'covered_households')::integer else c.covered_households end,
             covered_as_of = case when exchange.has_change(ch, 'covered_as_of') then (m ->> 'covered_as_of')::date else c.covered_as_of end,
             covered_source = case when exchange.has_change(ch, 'covered_source') then m ->> 'covered_source' else c.covered_source end,
             notes = case when exchange.has_change(ch, 'notes') then m ->> 'notes' else c.notes end,
             import_batch_id = v_batch.id
       where c.id = v_id;
      v_result := 'updated';
    end if;

    update exchange.import_rows x
       set committed_action = v_result,
           target_id = v_id,
           target_row_version = coalesce((select c.row_version from ifc.clusters c where v_entity = 'cluster' and c.id = v_id),
                                         (select a.row_version from ifc.cluster_areas a where v_entity = 'area' and a.id = v_id)),
           undo = v_undo
     where x.id = r.id;
    v_counts := jsonb_set(v_counts, array[v_result], to_jsonb((v_counts ->> v_result)::int + 1));
  end loop;
  -- A moved primary mandal moves the cluster's rows (ifc.tg_cluster_cascade); record the final versions.
  update exchange.import_rows x set target_row_version = c.row_version
    from ifc.clusters c where x.batch_id = p_batch_id and v_entity = 'cluster' and c.id = x.target_id and x.committed_action <> 'skipped';
  return v_counts;
end;
$$;

comment on function ifc.exchange_commit(uuid) is 'Data Exchange commit function of the IFC templates (security definer; exchange.import.commit plus ifc.cluster.create / ifc.cluster.update). Refuses undecided conflicts, the uploader above the self-commit limit and clusters changed after validation (40001). Inserts clusters and cluster areas (source_system = the batch''s external system, trust reported), applies only the listed changes to matched clusters (previous values kept for rollback); an area recorded since validation is skipped.';

-- ---------------------------------------------------------------------------------------------
-- IFC: rollback (only while untouched)
-- ---------------------------------------------------------------------------------------------
create function ifc.exchange_rollback(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch  exchange.import_batches%rowtype := exchange.rollback_batch(p_batch_id);
  v_entity text;
  r        record;
  b        jsonb;
  v_n      integer := 0;
begin
  select t.params ->> 'entity' into v_entity from exchange.templates t where t.code = v_batch.template_code;
  if exists (
       select 1 from exchange.import_rows x
         left join ifc.clusters c on v_entity = 'cluster' and c.id = x.target_id
         left join ifc.cluster_areas a on v_entity = 'area' and a.id = x.target_id
        where x.batch_id = p_batch_id and x.committed_action in ('inserted', 'updated')
          and (coalesce(c.id, a.id) is null or coalesce(c.deleted_at, a.deleted_at) is not null
               or coalesce(c.row_version, a.row_version) <> x.target_row_version)) then
    raise exception using errcode = '55000', message = 'exchange: records of this batch changed after the import; it can no longer be rolled back';
  end if;
  if exists (
       select 1 from exchange.import_rows x
        where x.batch_id = p_batch_id and x.committed_action = 'inserted' and v_entity = 'cluster'
          and (exists (select 1 from ifc.cluster_areas q where q.cluster_id = x.target_id and q.deleted_at is null)
               or exists (select 1 from ifc.plan_lines q where q.cluster_id = x.target_id and q.deleted_at is null)
               or exists (select 1 from ifc.lscs q where q.cluster_id = x.target_id and q.deleted_at is null)
               or exists (select 1 from proj.links q where q.ifc_cluster_id = x.target_id and q.deleted_at is null))) then
    raise exception using errcode = '55000', message = 'exchange: other records now link to records of this batch; it can no longer be rolled back';
  end if;

  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id and x.committed_action in ('inserted', 'updated')
            order by x.row_no desc loop
    b := r.undo -> 'before';
    if r.committed_action = 'inserted' and v_entity = 'cluster' then
      update ifc.clusters set deleted_at = now(), record_status = 'deleted' where id = r.target_id;
    elsif r.committed_action = 'inserted' then
      update ifc.cluster_areas set deleted_at = now(), record_status = 'deleted' where id = r.target_id;
    else
      update ifc.clusters c
         set cluster_code = b ->> 'cluster_code', name_en = b ->> 'name_en', name_te = b ->> 'name_te', geo_unit_id = (b ->> 'geo_unit_id')::uuid,
             phase = b ->> 'phase', linked_fpo_institution_id = (b ->> 'linked_fpo_institution_id')::uuid,
             target_households = (b ->> 'target_households')::integer, covered_households = (b ->> 'covered_households')::integer,
             covered_as_of = (b ->> 'covered_as_of')::date, covered_source = b ->> 'covered_source', notes = b ->> 'notes',
             import_batch_id = (b ->> 'import_batch_id')::uuid
       where c.id = r.target_id;
    end if;
    v_n := v_n + 1;
  end loop;
  return jsonb_build_object('reverted', v_n);
end;
$$;

comment on function ifc.exchange_rollback(uuid) is 'Data Exchange rollback function of the IFC templates (security definer; exchange.import.commit plus the IFC write rights). Only while untouched: every cluster / area the batch wrote still has the version it left, and no area, plan line, LSC or project link now refers to a cluster it created (else 55000). Soft-deletes what it inserted and restores previous values of what it updated.';

revoke execute on function chc.exchange_stage(uuid), chc.exchange_commit(uuid), chc.exchange_rollback(uuid),
  ifc.exchange_stage(uuid), ifc.exchange_commit(uuid), ifc.exchange_rollback(uuid) from public;
grant execute on function chc.exchange_stage(uuid), chc.exchange_commit(uuid), chc.exchange_rollback(uuid),
  ifc.exchange_stage(uuid), ifc.exchange_commit(uuid), ifc.exchange_rollback(uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Templates (insert-if-missing; the Super Admin owns the rows afterwards). Labels are generic: real SERP / DRDA headers
-- become aliases once known (OPEN_DECISIONS #62). Examples are the clearly marked example row of the sample file, never
-- real data: an example place or code is never found, so an example row left in a file can never be committed.
-- ---------------------------------------------------------------------------------------------
insert into exchange.templates (code, module_key, target, name_en, name_te, description_en, description_te, columns, params,
                                read_permission, stage_function, commit_function, rollback_function, sort_order)
values
('chc.centre', 'chc', 'chc.centres', 'Custom Hiring Centres (register import)', 'కస్టమ్ హైరింగ్ కేంద్రాలు (రిజిస్టర్ దిగుమతి)',
 'One row per Custom Hiring Centre. Rows are matched by centre name inside the mandal; the managing FPO, VO or MS is linked by its official code (import the institutions first). Nothing is overwritten without your decision.',
 'ప్రతి కస్టమ్ హైరింగ్ కేంద్రానికి ఒక వరుస. మండలంలో కేంద్రం పేరుతో సరిపోల్చుతాం; నిర్వహించే FPO, VO లేదా MS ను దాని అధికారిక కోడ్‌తో కలుపుతాం (ముందుగా సంస్థలను దిగుమతి చేయండి). మీ నిర్ణయం లేకుండా ఏదీ మార్చబడదు.',
 $cols$[
  {"key": "name_en", "type": "text", "required": true, "max": 200, "label_en": "Centre name (English)", "label_te": "కేంద్రం పేరు (ఇంగ్లీష్)",
   "aliases": ["chc name", "centre name", "center name", "name of the chc", "name"], "help_en": "Name of the centre as known in the district.",
   "help_te": "జిల్లాలో తెలిసిన కేంద్రం పేరు.", "example": "EXAMPLE – Sample CHC (delete this row)"},
  {"key": "name_te", "type": "text", "required": false, "max": 200, "label_en": "Centre name (Telugu)", "label_te": "కేంద్రం పేరు (తెలుగు)",
   "aliases": ["telugu name", "name in telugu"], "help_en": "Name in Telugu script.", "help_te": "తెలుగు లిపిలో పేరు.", "example": ""},
  {"key": "mandal", "type": "geo_mandal", "required": true, "max": 200, "label_en": "Mandal", "label_te": "మండలం",
   "aliases": ["mandal name", "mandal code", "block"], "help_en": "Mandal name as in LGD, or its LGD code.", "help_te": "LGD లో ఉన్న మండలం పేరు లేదా LGD కోడ్.",
   "example": "EXAMPLE mandal"},
  {"key": "village", "type": "geo_village", "required": false, "max": 200, "label_en": "Village", "label_te": "గ్రామం",
   "aliases": ["village name", "village code", "location"], "help_en": "Village where the centre is (LGD name or code, inside the mandal). Empty = the mandal.",
   "help_te": "కేంద్రం ఉన్న గ్రామం (మండలంలో LGD పేరు లేదా కోడ్). ఖాళీ = మండలం.", "example": ""},
  {"key": "managed_by_kind", "type": "choice", "required": false, "choices": ["fpo", "vo", "ms", "other"], "label_en": "Managed by (kind)",
   "label_te": "నిర్వహించేది (రకం)", "aliases": ["managed by", "run by"], "help_en": "fpo, vo, ms or other. Taken from the institution when its code is given.",
   "help_te": "fpo, vo, ms లేదా other. కోడ్ ఇస్తే సంస్థ నుండి తీసుకుంటాం.", "example": "fpo"},
  {"key": "managed_by_code", "type": "code", "required": false, "max": 60, "label_en": "Managing institution (official code)",
   "label_te": "నిర్వహించే సంస్థ (అధికారిక కోడ్)", "aliases": ["fpo code", "vo code", "ms code", "institution code"],
   "help_en": "Official code of the FPO, VO or MS that runs the centre (already in the registry).",
   "help_te": "కేంద్రాన్ని నడిపే FPO, VO లేదా MS అధికారిక కోడ్ (రిజిస్టర్‌లో ఇప్పటికే ఉండాలి).", "example": "EXAMPLE-FPO-01"},
  {"key": "opened_on", "type": "date", "required": false, "label_en": "Opened on", "label_te": "ప్రారంభ తేదీ",
   "aliases": ["date of opening", "established on", "start date"], "help_en": "DD/MM/YYYY or YYYY-MM-DD.", "help_te": "DD/MM/YYYY లేదా YYYY-MM-DD.",
   "example": "01/04/2025"},
  {"key": "committee_formed_on", "type": "date", "required": false, "label_en": "Committee formed on", "label_te": "కమిటీ ఏర్పడిన తేదీ",
   "aliases": ["committee date"], "help_en": "Date the CHC committee was formed.", "help_te": "CHC కమిటీ ఏర్పడిన తేదీ.", "example": ""},
  {"key": "committee_size", "type": "integer", "required": false, "max_value": 100, "label_en": "Committee members (count)",
   "label_te": "కమిటీ సభ్యుల సంఖ్య", "aliases": ["committee members", "committee size"], "help_en": "A count; no names.",
   "help_te": "సంఖ్య మాత్రమే; పేర్లు కాదు.", "example": "5"},
  {"key": "status", "type": "choice", "required": false, "choices": ["proposed", "operational", "not_operational", "closed"],
   "label_en": "Status", "label_te": "స్థితి", "aliases": ["state", "chc status"],
   "help_en": "proposed, operational, not operational or closed (empty = operational for new centres).",
   "help_te": "proposed, operational, not operational లేదా closed (ఖాళీ = కొత్త కేంద్రాలకు operational).", "example": "proposed"},
  {"key": "notes", "type": "text", "required": false, "max": 2000, "label_en": "Notes", "label_te": "గమనికలు", "aliases": ["remarks"],
   "help_en": "Notes for staff (no personal data).", "help_te": "సిబ్బందికి గమనికలు (వ్యక్తిగత వివరాలు వద్దు).", "example": ""}
 ]$cols$::jsonb,
 '{"entity": "centre", "write_permissions": ["chc.centre.create", "chc.centre.update"]}'::jsonb,
 'chc.centre.read', 'chc.exchange_stage(uuid)'::regprocedure, 'chc.exchange_commit(uuid)'::regprocedure,
 'chc.exchange_rollback(uuid)'::regprocedure, 210),
('chc.equipment', 'chc', 'chc.equipment', 'CHC equipment (register import)', 'CHC పరికరాలు (రిజిస్టర్ దిగుమతి)',
 'One row per implement of a centre, tractors included. The centre is found by its name inside the mandal (import the centres first); implements are matched by registration number, then by label within the centre.',
 'కేంద్రంలోని ప్రతి పరికరానికి ఒక వరుస (ట్రాక్టర్లతో సహా). మండలంలో కేంద్రం పేరుతో కేంద్రాన్ని కనుగొంటాం (ముందుగా కేంద్రాలను దిగుమతి చేయండి); రిజిస్ట్రేషన్ నంబర్‌తో, లేకపోతే లేబుల్‌తో సరిపోల్చుతాం.',
 $cols$[
  {"key": "centre_name", "type": "text", "required": true, "max": 200, "label_en": "Centre name", "label_te": "కేంద్రం పేరు",
   "aliases": ["chc name", "centre", "center name", "chc"], "help_en": "Name of the centre (already in the register).",
   "help_te": "కేంద్రం పేరు (రిజిస్టర్‌లో ఇప్పటికే ఉండాలి).", "example": "EXAMPLE – Sample CHC (delete this row)"},
  {"key": "mandal", "type": "geo_mandal", "required": true, "max": 200, "label_en": "Mandal of the centre", "label_te": "కేంద్రం మండలం",
   "aliases": ["mandal", "mandal name"], "help_en": "Mandal name as in LGD, or its LGD code.", "help_te": "LGD లో ఉన్న మండలం పేరు లేదా LGD కోడ్.",
   "example": "EXAMPLE mandal"},
  {"key": "equipment_type", "type": "choice", "required": true,
   "choices": ["tractor", "power_tiller", "rotavator", "cultivator", "plough", "disc_harrow", "seed_drill", "planter", "transplanter", "sprayer",
               "power_weeder", "reaper", "harvester", "thresher", "trailer", "other"],
   "label_en": "Equipment type", "label_te": "పరికరం రకం", "aliases": ["type", "implement", "machinery", "equipment"],
   "help_en": "One of the listed types (e.g. tractor, power weeder, trailer for a trolley).", "help_te": "జాబితాలోని రకాల్లో ఒకటి (ఉదా. tractor, power weeder, trolley కి trailer).",
   "example": "tractor"},
  {"key": "label", "type": "text", "required": true, "max": 120, "label_en": "Label", "label_te": "లేబుల్", "aliases": ["name", "implement name", "item"],
   "help_en": "How staff tell implements apart, e.g. Tractor 1.", "help_te": "పరికరాలను వేరుగా గుర్తించే పేరు, ఉదా. Tractor 1.", "example": "Tractor 1"},
  {"key": "make", "type": "text", "required": false, "max": 120, "label_en": "Make", "label_te": "తయారీదారు", "aliases": ["manufacturer", "brand"],
   "help_en": "Manufacturer.", "help_te": "తయారీదారు.", "example": ""},
  {"key": "model", "type": "text", "required": false, "max": 120, "label_en": "Model", "label_te": "మోడల్", "aliases": [], "help_en": "Model.",
   "help_te": "మోడల్.", "example": ""},
  {"key": "specification", "type": "text", "required": false, "max": 500, "label_en": "Specification", "label_te": "వివరణ",
   "aliases": ["hp", "capacity", "specs"], "help_en": "E.g. horsepower or working width.", "help_te": "ఉదా. హార్స్‌పవర్ లేదా పని వెడల్పు.", "example": "45 HP"},
  {"key": "registration_no", "type": "code", "required": false, "max": 30, "label_en": "Registration number", "label_te": "రిజిస్ట్రేషన్ నంబర్",
   "aliases": ["vehicle number", "reg no", "registration"], "help_en": "Vehicle registration (tractors, trailers). Used first to match.",
   "help_te": "వాహన రిజిస్ట్రేషన్ (ట్రాక్టర్లు, ట్రెయిలర్లు). సరిపోల్చడానికి ముందుగా వాడతాం.", "example": ""},
  {"key": "purchase_value", "type": "decimal", "required": false, "label_en": "Purchase value (₹)", "label_te": "కొనుగోలు విలువ (₹)",
   "aliases": ["cost", "value", "amount"], "help_en": "In rupees.", "help_te": "రూపాయల్లో.", "example": "650000"},
  {"key": "purchased_on", "type": "date", "required": false, "label_en": "Purchased on", "label_te": "కొనుగోలు తేదీ",
   "aliases": ["date of purchase", "handed over on"], "help_en": "Purchase or handover date.", "help_te": "కొనుగోలు లేదా అప్పగింత తేదీ.", "example": ""},
  {"key": "condition", "type": "choice", "required": false, "choices": ["new", "good", "fair", "poor"], "label_en": "Condition", "label_te": "స్థితి",
   "aliases": [], "help_en": "new, good, fair or poor.", "help_te": "new, good, fair లేదా poor.", "example": "good"},
  {"key": "working", "type": "choice", "required": false, "choices": ["yes", "no"], "label_en": "Working", "label_te": "పనిచేస్తోందా",
   "aliases": ["is working", "working condition"], "help_en": "yes or no (empty = yes). No needs a reason.", "help_te": "yes లేదా no (ఖాళీ = yes). no కి కారణం తప్పనిసరి.",
   "example": "yes"},
  {"key": "not_working_reason", "type": "choice", "required": false,
   "choices": ["repair_pending", "no_driver", "low_demand", "registration_pending", "no_shed", "decision_pending", "other"],
   "label_en": "Why not working", "label_te": "పనిచేయకపోవడానికి కారణం", "aliases": ["reason"],
   "help_en": "repair pending, no driver, low demand, registration pending, no shed, decision pending or other.",
   "help_te": "repair pending, no driver, low demand, registration pending, no shed, decision pending లేదా other.", "example": ""},
  {"key": "not_working_note", "type": "text", "required": false, "max": 500, "label_en": "Details of the reason", "label_te": "కారణం వివరాలు",
   "aliases": [], "help_en": "Details (no personal data).", "help_te": "వివరాలు (వ్యక్తిగత వివరాలు వద్దు).", "example": ""}
 ]$cols$::jsonb,
 '{"entity": "equipment", "write_permissions": ["chc.centre.update"]}'::jsonb,
 'chc.centre.read', 'chc.exchange_stage(uuid)'::regprocedure, 'chc.exchange_commit(uuid)'::regprocedure,
 'chc.exchange_rollback(uuid)'::regprocedure, 220),
('ifc.cluster', 'ifc', 'ifc.clusters', 'Integrated Farming Clusters (register import)', 'సమీకృత వ్యవసాయ క్లస్టర్లు (రిజిస్టర్ దిగుమతి)',
 'One row per cluster. Rows are matched by cluster code, then by name inside the primary mandal; the FPO is linked by its official code. A new cluster needs a code and a phase. Further mandals and villages go in the cluster areas template.',
 'ప్రతి క్లస్టర్‌కు ఒక వరుస. క్లస్టర్ కోడ్‌తో, లేకపోతే ప్రధాన మండలంలో పేరుతో సరిపోల్చుతాం; FPO ను అధికారిక కోడ్‌తో కలుపుతాం. కొత్త క్లస్టర్‌కు కోడ్ మరియు దశ తప్పనిసరి. ఇతర మండలాలు, గ్రామాలు క్లస్టర్ ప్రాంతాల టెంప్లేట్‌లో.',
 $cols$[
  {"key": "cluster_code", "type": "code", "required": false, "max": 40, "label_en": "Cluster code", "label_te": "క్లస్టర్ కోడ్",
   "aliases": ["ifc code", "code", "cluster id"], "help_en": "Code used by SERP or the district (needed for a new cluster). Used first to match.",
   "help_te": "సెర్ప్ లేదా జిల్లా వాడే కోడ్ (కొత్త క్లస్టర్‌కు తప్పనిసరి). సరిపోల్చడానికి ముందుగా వాడతాం.", "example": "EXAMPLE-IFC-01"},
  {"key": "name_en", "type": "text", "required": true, "max": 200, "label_en": "Cluster name (English)", "label_te": "క్లస్టర్ పేరు (ఇంగ్లీష్)",
   "aliases": ["cluster name", "ifc name", "name"], "help_en": "Name of the cluster.", "help_te": "క్లస్టర్ పేరు.", "example": "EXAMPLE – Sample cluster (delete this row)"},
  {"key": "name_te", "type": "text", "required": false, "max": 200, "label_en": "Cluster name (Telugu)", "label_te": "క్లస్టర్ పేరు (తెలుగు)",
   "aliases": ["telugu name"], "help_en": "Name in Telugu script.", "help_te": "తెలుగు లిపిలో పేరు.", "example": ""},
  {"key": "mandal", "type": "geo_mandal", "required": true, "max": 200, "label_en": "Primary mandal", "label_te": "ప్రధాన మండలం",
   "aliases": ["mandal", "mandal name"], "help_en": "Primary mandal as in LGD, or its LGD code.", "help_te": "LGD లో ఉన్న ప్రధాన మండలం లేదా LGD కోడ్.",
   "example": "EXAMPLE mandal"},
  {"key": "phase", "type": "code", "required": false, "max": 10, "label_en": "Phase", "label_te": "దశ", "aliases": ["ifc phase"],
   "help_en": "I, II or III (also 1, 2, 3). Needed for a new cluster.", "help_te": "I, II లేదా III (1, 2, 3 కూడా). కొత్త క్లస్టర్‌కు తప్పనిసరి.", "example": "II"},
  {"key": "fpo_code", "type": "code", "required": false, "max": 60, "label_en": "Linked FPO (official code)", "label_te": "అనుసంధాన FPO (అధికారిక కోడ్)",
   "aliases": ["fpo code", "fpo registration no"], "help_en": "Official code of the FPO linked to the cluster (already in the registry).",
   "help_te": "క్లస్టర్‌కు అనుసంధానమైన FPO అధికారిక కోడ్ (రిజిస్టర్‌లో ఇప్పటికే ఉండాలి).", "example": "EXAMPLE-FPO-01"},
  {"key": "target_households", "type": "integer", "required": false, "max_value": 100000, "label_en": "Target households (count)",
   "label_te": "లక్ష్య కుటుంబాల సంఖ్య", "aliases": ["target households", "mahila kisans", "target"], "help_en": "A count; no names.",
   "help_te": "సంఖ్య మాత్రమే; పేర్లు కాదు.", "example": "300"},
  {"key": "covered_households", "type": "integer", "required": false, "max_value": 100000, "label_en": "Households covered (count)",
   "label_te": "కవర్ అయిన కుటుంబాల సంఖ్య", "aliases": ["covered", "households covered"], "help_en": "A count, with its as-of date and source.",
   "help_te": "సంఖ్య, దాని తేదీ మరియు మూలంతో.", "example": ""},
  {"key": "covered_as_of", "type": "date", "required": false, "label_en": "Covered as of", "label_te": "కవరేజ్ తేదీ", "aliases": ["as on", "as of"],
   "help_en": "Date the covered count refers to (needed with the count).", "help_te": "కవర్ సంఖ్య ఏ తేదీ నాటిదో (సంఖ్యతో తప్పనిసరి).", "example": ""},
  {"key": "covered_source", "type": "text", "required": false, "max": 300, "label_en": "Source of the covered count", "label_te": "కవర్ సంఖ్య మూలం",
   "aliases": ["source"], "help_en": "Where the count comes from (needed with the count).", "help_te": "సంఖ్య ఎక్కడి నుండి (సంఖ్యతో తప్పనిసరి).", "example": ""},
  {"key": "notes", "type": "text", "required": false, "max": 2000, "label_en": "Notes", "label_te": "గమనికలు", "aliases": ["remarks"],
   "help_en": "Notes for staff (no personal data).", "help_te": "సిబ్బందికి గమనికలు (వ్యక్తిగత వివరాలు వద్దు).", "example": ""}
 ]$cols$::jsonb,
 '{"entity": "cluster", "write_permissions": ["ifc.cluster.create", "ifc.cluster.update"]}'::jsonb,
 'ifc.cluster.read', 'ifc.exchange_stage(uuid)'::regprocedure, 'ifc.exchange_commit(uuid)'::regprocedure,
 'ifc.exchange_rollback(uuid)'::regprocedure, 230),
('ifc.cluster_area', 'ifc', 'ifc.cluster_areas', 'IFC cluster areas (villages and mandals)', 'IFC క్లస్టర్ ప్రాంతాలు (గ్రామాలు, మండలాలు)',
 'One row per village (or further mandal) a cluster covers. The cluster is found by its code, or by its name inside its primary mandal (import the clusters first). Villages are matched by their LGD name or code inside the mandal; a village that is not found is reported, never guessed.',
 'క్లస్టర్ కవర్ చేసే ప్రతి గ్రామానికి (లేదా అదనపు మండలానికి) ఒక వరుస. క్లస్టర్‌ను కోడ్‌తో, లేకపోతే ప్రధాన మండలంలో పేరుతో కనుగొంటాం (ముందుగా క్లస్టర్లను దిగుమతి చేయండి). గ్రామాలను మండలంలో LGD పేరు లేదా కోడ్‌తో సరిపోల్చుతాం; దొరకని గ్రామాన్ని చూపిస్తాం, ఊహించము.',
 $cols$[
  {"key": "cluster_code", "type": "code", "required": false, "max": 40, "label_en": "Cluster code", "label_te": "క్లస్టర్ కోడ్",
   "aliases": ["ifc code", "code"], "help_en": "Code of the cluster (or give its name and primary mandal).", "help_te": "క్లస్టర్ కోడ్ (లేదా పేరు మరియు ప్రధాన మండలం ఇవ్వండి).",
   "example": "EXAMPLE-IFC-01"},
  {"key": "cluster_name", "type": "text", "required": false, "max": 200, "label_en": "Cluster name", "label_te": "క్లస్టర్ పేరు",
   "aliases": ["ifc name", "cluster"], "help_en": "Name of the cluster when the code is not given.", "help_te": "కోడ్ లేనప్పుడు క్లస్టర్ పేరు.", "example": ""},
  {"key": "cluster_mandal", "type": "geo_mandal", "required": false, "max": 200, "label_en": "Primary mandal of the cluster", "label_te": "క్లస్టర్ ప్రధాన మండలం",
   "aliases": ["cluster mandal"], "help_en": "With the cluster name, when it differs from the area's mandal.", "help_te": "క్లస్టర్ పేరుతో, ప్రాంతం మండలం వేరైతే.", "example": ""},
  {"key": "mandal", "type": "geo_mandal", "required": true, "max": 200, "label_en": "Mandal", "label_te": "మండలం", "aliases": ["mandal name", "area mandal"],
   "help_en": "Mandal of the area (LGD name or code).", "help_te": "ప్రాంతం మండలం (LGD పేరు లేదా కోడ్).", "example": "EXAMPLE mandal"},
  {"key": "village", "type": "geo_village", "required": false, "max": 200, "label_en": "Village", "label_te": "గ్రామం", "aliases": ["village name", "villages covered"],
   "help_en": "Village as in LGD (name or code), inside the mandal. Empty = the whole mandal is an area of the cluster.",
   "help_te": "మండలంలో LGD గ్రామం (పేరు లేదా కోడ్). ఖాళీ = మొత్తం మండలం క్లస్టర్ ప్రాంతం.", "example": "EXAMPLE village"}
 ]$cols$::jsonb,
 '{"entity": "area", "write_permissions": ["ifc.cluster.update"]}'::jsonb,
 'ifc.cluster.read', 'ifc.exchange_stage(uuid)'::regprocedure, 'ifc.exchange_commit(uuid)'::regprocedure,
 'ifc.exchange_rollback(uuid)'::regprocedure, 240)
on conflict (code) do nothing;
