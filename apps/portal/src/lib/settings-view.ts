import type { SettingRow, SettingValue } from '@serp/db/settings';

/**
 * View helpers of the Settings screen (pure; unit-tested in test/settings-forms.test.ts). Grouping and display follow the
 * definitions (config.setting_definitions) returned by the database; no setting key is named here.
 */
export interface SettingGroup { module: string; moduleNameEn: string | null; rows: SettingRow[] }

/** Settings grouped by owning module, in the database's order (module, then sort order). */
export function groupByModule(rows: readonly SettingRow[]): SettingGroup[] {
  const groups: SettingGroup[] = [];
  for (const r of rows) {
    let g = groups.find((x) => x.module === r.module_key);
    if (!g) {
      g = { module: r.module_key, moduleNameEn: r.module_name_en, rows: [] };
      groups.push(g);
    }
    g.rows.push(r);
  }
  return groups;
}

/** i18n key segment for a setting key (next-intl nests on dots). */
export const keySegment = (key: string) => key.replace(/\./g, '_');

/** Who may change the district value, as a message key of `settings.who` (the database's answers, never a role name). */
export function districtWho(r: SettingRow): 'notEditable' | 'platformWide' | 'you' | 'superAdmin' {
  if (!r.editable || !r.defined) return 'notEditable';
  if (!r.district_override) return 'platformWide';
  return r.can_write_district ? 'you' : 'superAdmin';
}

/** Plain text of a value for display (booleans and enums are translated by the caller). */
export function rawText(value: SettingValue): string {
  if (value === null) return '';
  if (typeof value === 'object') return JSON.stringify(value);
  return String(value);
}

/** Choices of a boolean or listed-value setting (the caller translates labels). */
export function choiceValues(r: Pick<SettingRow, 'value_type' | 'allowed_values'>): string[] {
  if (r.value_type === 'boolean') return ['true', 'false'];
  return (r.allowed_values ?? []).map((v) => String(v));
}
