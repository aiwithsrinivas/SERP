-- Module: core + fieldapp · Settings catalogue entry for field.sync.stale_hours (Wave 3 merge; OPEN_DECISIONS #266, #316).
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
