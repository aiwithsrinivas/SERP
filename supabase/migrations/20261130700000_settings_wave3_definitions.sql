-- Module: core + fieldapp + content · Settings catalogue entries for keys seeded by parallel slices (Wave 3 merge; OPEN_DECISIONS #266, #316, #320-#339).
-- The field app slice (20261130300000) seeded the setting; the settings registry slice (20261130500000) describes every
-- seeded key in config.setting_definitions. This adds the missing definition. Additive; insert-if-missing.

insert into config.setting_definitions (key, module_key, sort_order, value_type, allowed_values, min_value, max_value, max_length,
  nullable, unit_en, unit_te, district_override, district_permission, editable_in_portal, label_en, label_te, help_en, help_te, source_note_en)
values ('field.sync.stale_hours', 'fieldapp', 10, 'integer', '[12, 24, 48, 72, 168]'::jsonb, 12, 168, null, false, 'hours', 'గంటలు',
        true, 'core.setting.update', true,
        'Phone not synced warning (hours)', 'ఫోన్ సింక్ కాలేదు హెచ్చరిక (గంటలు)',
        'After how many hours without a sync a field phone is shown as stale on the Sync monitor (MOBILE_ARCHITECTURE §6.4).',
        'ఎన్ని గంటలు సింక్ కాకపోతే ఫీల్డ్ ఫోన్ సింక్ మానిటర్‌లో ఆలస్యంగా చూపబడుతుంది (MOBILE_ARCHITECTURE §6.4).',
        'MOBILE_ARCHITECTURE §6.4; OPEN_DECISIONS #266, #316')
on conflict (key) do nothing;

-- The json value type accepts an object or an array (public_site.product_categories is an ordered list of categories).
-- core.setting_value_problem replaced with the same signature; only the json branch changes.
-- The json value type accepts an object or an array (public_site.product_categories is an ordered list of categories).
-- core.setting_value_problem replaced with the same signature; only the json branch changes.
create or replace function core.setting_value_problem(p_key text, p_value jsonb)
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
      if t not in ('object', 'array') then return 'type'; end if;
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

-- Settings catalogue entry for public_site.product_categories (product catalogue slice; OPEN_DECISIONS #320-#339).
insert into config.setting_definitions (key, module_key, sort_order, value_type, allowed_values, min_value, max_value, max_length,
  nullable, unit_en, unit_te, district_override, district_permission, editable_in_portal, label_en, label_te, help_en, help_te, source_note_en)
values ('public_site.product_categories', 'content', 40, 'json', null, null, null, null, false, null, null,
        false, null, true,
        'Product categories', 'ఉత్పత్తి వర్గాలు',
        'Categories of the public "Buy from SHGs" pages and the product form, in display order: key, English and Telugu name, icon, tone. Platform-wide; set by the Super Admin.',
        'పబ్లిక్ "SHGల నుండి కొనండి" పేజీలు మరియు ఉత్పత్తి ఫారమ్ వర్గాలు, చూపే క్రమంలో. అన్ని జిల్లాలకు ఒకటే; సూపర్ అడ్మిన్ నిర్ణయిస్తారు.',
        'DATABASE_DESIGN §10.3; PUBLIC_WEBSITE_SITEMAP /products')
on conflict (key) do nothing;

-- Settings catalogue entries for the field visits and reports slice (OPEN_DECISIONS #249, #251).
insert into config.setting_definitions (key, module_key, sort_order, value_type, allowed_values, min_value, max_value, max_length,
  nullable, unit_en, unit_te, district_override, district_permission, editable_in_portal, label_en, label_te, help_en, help_te, source_note_en)
values
  ('field.evidence.max_bytes', 'field', 10, 'integer', null, 102400, 4194304, null, false, 'bytes', 'బైట్లు',
   true, null, true,
   'Largest evidence file', 'గరిష్ఠ ఆధార ఫైల్ పరిమాణం',
   'Largest photo or PDF a field visit or report accepts, in bytes. Platform default 4 MiB (the hosting request limit); a district may set a lower value. Set by the Super Admin until delegated.',
   'ఫీల్డ్ సందర్శన లేదా నివేదికకు జత చేసే ఫోటో లేదా PDF గరిష్ఠ పరిమాణం (బైట్లలో). డిఫాల్ట్ 4 MiB; జిల్లా తక్కువ విలువ పెట్టవచ్చు.',
   'DATABASE_DESIGN §8.2; OPEN_DECISIONS #249'),
  ('field.report.review_due_days', 'field', 20, 'integer', null, 1, 60, null, false, 'days', 'రోజులు',
   true, 'core.setting.update', true,
   'Report review due (days)', 'నివేదిక సమీక్ష గడువు (రోజులు)',
   'Days a sent field report may wait for review before the field overview and the review queue show it as overdue.',
   'పంపిన ఫీల్డ్ నివేదిక సమీక్ష కోసం ఎన్ని రోజులు వేచి ఉంటే గడువు మీరినట్లు చూపాలి.',
   'MOBILE_ARCHITECTURE §6.1; OPEN_DECISIONS #251')
on conflict (key) do nothing;

-- Delegable capability added by the tasks slice (OPEN_DECISIONS #220-#238): listed on the Delegation screen.
insert into config.delegable_capabilities (code, module_key, sort_order, name_en, name_te, description_en)
values ('task_templates.manage', 'work', 10, 'Manage recurring task templates', 'పునరావృత పని టెంప్లేట్‌ల నిర్వహణ',
        'With work.template.manage: create, change, switch on or off the district''s recurring task templates (work.task_templates).')
on conflict (code) do nothing;
insert into config.delegable_capabilities (code, module_key, sort_order, name_en, name_te, description_en)
values ('reminder_rules.override', 'work', 20, 'Override task reminder rules for the district', 'జిల్లాకు పని రిమైండర్ నియమాలను మార్చడం',
        'With work.reminder_rule.manage: set the district''s own reminder and escalation days and channels, only for the fields and channels the delegation limits allow (work.reminder_rules).')
on conflict (code) do nothing;
