import { describe, expect, it } from 'vitest';
import { effectiveDelegation, settingRowSchema, type DelegationRow, type SettingDefinition } from '@serp/db';
import {
  delegationSaveSchema, designationConfirmSchema, parseSettingInput, settingInputText, settingSaveSchema, settingsErrorKey,
} from '@/lib/settings-forms';
import { choiceValues, districtWho, groupByModule } from '@/lib/settings-view';

/**
 * The typed settings editor (DATABASE_DESIGN §7.1): rules come from the definition (type, allowed values, range, length,
 * nullable), mirroring the database check core.setting_value_problem (pgTAP 290). No setting key decides a rule.
 */
const def = (over: Partial<SettingDefinition>): SettingDefinition => ({
  key: 'x.y', value_type: 'text', allowed_values: null, min_value: null, max_value: null, max_length: null, nullable: false, ...over,
});

describe('parseSettingInput: the typed editor', () => {
  it('integer: whole numbers within the range', () => {
    const d = def({ value_type: 'integer', min_value: 0, max_value: 100 });
    expect(parseSettingInput(d, ' 80 ')).toEqual({ ok: true, value: 80 });
    expect(parseSettingInput(d, '0')).toEqual({ ok: true, value: 0 });
    expect(parseSettingInput(d, '101')).toEqual({ ok: false, error: 'range' });
    expect(parseSettingInput(d, '-1')).toEqual({ ok: false, error: 'range' });
    expect(parseSettingInput(d, '70.5')).toEqual({ ok: false, error: 'type' });
    expect(parseSettingInput(d, 'eighty')).toEqual({ ok: false, error: 'type' });
    expect(parseSettingInput(d, '1e3')).toEqual({ ok: false, error: 'type' });
    expect(parseSettingInput(d, '')).toEqual({ ok: false, error: 'required' });
  });
  it('number: decimals allowed, range still applies', () => {
    const d = def({ value_type: 'number', min_value: 0.5, max_value: 2 });
    expect(parseSettingInput(d, '1.25')).toEqual({ ok: true, value: 1.25 });
    expect(parseSettingInput(d, '0.1')).toEqual({ ok: false, error: 'range' });
  });
  it('integer with listed values (e.g. hours 12 / 24 / 48)', () => {
    const d = def({ value_type: 'integer', allowed_values: [12, 24, 48] });
    expect(parseSettingInput(d, '24')).toEqual({ ok: true, value: 24 });
    expect(parseSettingInput(d, '36')).toEqual({ ok: false, error: 'allowed' });
  });
  it('boolean: only true or false', () => {
    const d = def({ value_type: 'boolean' });
    expect(parseSettingInput(d, 'true')).toEqual({ ok: true, value: true });
    expect(parseSettingInput(d, 'false')).toEqual({ ok: true, value: false });
    expect(parseSettingInput(d, 'yes')).toEqual({ ok: false, error: 'type' });
  });
  it('enum: one of the allowed values', () => {
    const d = def({ value_type: 'enum', allowed_values: ['district', 'state'], max_length: 20 });
    expect(parseSettingInput(d, 'state')).toEqual({ ok: true, value: 'state' });
    expect(parseSettingInput(d, 'mandal')).toEqual({ ok: false, error: 'allowed' });
  });
  it('url: https only; empty is "not set" when nullable', () => {
    const d = def({ value_type: 'url', max_length: 300, nullable: true });
    expect(parseSettingInput(d, 'https://example.invalid/pgrs')).toEqual({ ok: true, value: 'https://example.invalid/pgrs' });
    expect(parseSettingInput(d, 'http://example.invalid')).toEqual({ ok: false, error: 'format' });
    expect(parseSettingInput(d, 'javascript:alert(1)')).toEqual({ ok: false, error: 'format' });
    expect(parseSettingInput(d, '  ')).toEqual({ ok: true, value: null });
    expect(parseSettingInput(def({ value_type: 'url', max_length: 20 }), 'https://example.invalid/a/long/path')).toEqual({ ok: false, error: 'length' });
  });
  it('phone: digits, spaces, + ( ) -', () => {
    const d = def({ value_type: 'phone', max_length: 20 });
    expect(parseSettingInput(d, '1800 000 000')).toEqual({ ok: true, value: '1800 000 000' });
    expect(parseSettingInput(d, '+91 (891) 2-345')).toEqual({ ok: true, value: '+91 (891) 2-345' });
    expect(parseSettingInput(d, 'call us')).toEqual({ ok: false, error: 'format' });
  });
  it('json settings are never edited in the portal', () => {
    expect(parseSettingInput(def({ value_type: 'json' }), '{"a":1}')).toEqual({ ok: false, error: 'not_editable' });
  });
  it('editor text from a stored value', () => {
    expect(settingInputText(null)).toBe('');
    expect(settingInputText(70)).toBe('70');
    expect(settingInputText(false)).toBe('false');
    expect(settingInputText('state')).toBe('state');
    expect(settingInputText({ a: 1 })).toBe('{"a":1}');
  });
});

describe('settings forms', () => {
  it('save: a dotted key, district or platform scope, optional row version', () => {
    expect(settingSaveSchema.safeParse({ district: 'vzm', key: 'inst.completeness.low_threshold', scope: 'district', value: '80', rowVersion: '' }).success).toBe(true);
    expect(settingSaveSchema.safeParse({ district: 'vzm', key: 'Bad Key', scope: 'district', value: '80' }).success).toBe(false);
    expect(settingSaveSchema.safeParse({ district: 'vzm', key: 'a.b', scope: 'state', value: '80' }).success).toBe(false);
    expect(settingSaveSchema.parse({ district: 'vzm', key: 'a.b', scope: 'platform', value: '1', rowVersion: '3' }).rowVersion).toBe(3);
  });
  it('designation confirm: empty role = no portal role', () => {
    expect(designationConfirmSchema.parse({ district: 'vzm', code: 'voa', roleKey: '', rowVersion: '2' }).roleKey).toBeNull();
    expect(designationConfirmSchema.safeParse({ district: 'vzm', code: 'voa', roleKey: 'crp' }).success).toBe(false);
  });
  it('delegation: a change needs id + version; a new row needs capability, role and scope; always a reason', () => {
    const id = '00000000-0000-4000-8000-000000000001';
    expect(delegationSaveSchema.safeParse({ district: 'vzm', id, rowVersion: '1', effect: 'deny', reason: 'State sets it' }).success).toBe(true);
    expect(delegationSaveSchema.safeParse({ district: 'vzm', id, rowVersion: '1', effect: 'deny', reason: 'x' }).success).toBe(false);
    const add = delegationSaveSchema.safeParse({ district: 'vzm', capability: 'target.set', roleId: id, scope: 'district', effect: 'allow', reason: 'pilot' });
    expect(add.success).toBe(true);
    const missing = delegationSaveSchema.safeParse({ district: 'vzm', effect: 'allow', reason: 'pilot' });
    expect(missing.success).toBe(false);
    expect(missing.error?.issues.map((i) => i.path[0]).sort()).toEqual(['capability', 'roleId', 'scope']);
    expect(delegationSaveSchema.safeParse({ district: 'vzm', id, rowVersion: '1', effect: 'maybe', reason: 'pilot' }).success).toBe(false);
  });
  it('database refusals become message keys, never SQL text', () => {
    expect(settingsErrorKey('42501', 'settings: this setting is platform-wide only')).toBe('settings.errors.platform_only');
    expect(settingsErrorKey('42501', 'settings: you are not allowed to change this setting')).toBe('settings.errors.forbidden');
    expect(settingsErrorKey('42501', 'settings: this setting is not changed in the portal')).toBe('settings.errors.not_editable');
    expect(settingsErrorKey('40001')).toBe('settings.errors.stale');
    expect(settingsErrorKey('22023')).toBe('settings.errors.invalid');
    expect(settingsErrorKey(undefined)).toBe('settings.errors.unavailable');
  });
});

const row = (over: Record<string, unknown>) => settingRowSchema.parse({
  key: 'a.b', module_key: 'core', module_name_en: 'Core', defined: true, value_type: 'integer', allowed_values: null, min_value: '0',
  max_value: '100', max_length: null, nullable: false, unit_en: null, unit_te: null, label_en: 'A', label_te: null, help_en: null, help_te: null,
  district_override: true, editable: true, sort_order: 10, district_permission: 'core.setting.update', platform_value: 70, platform_row_version: 1,
  platform_updated_at: '2026-11-30T05:00:00Z', platform_updated_by: null, district_value: null, district_overridden: false,
  district_row_version: null, district_updated_at: null, district_updated_by: null, effective_value: 70, can_write_platform: false,
  can_write_district: true, delegated_roles: [], ...over,
});

describe('settings view', () => {
  it('parses a list row (numerics as strings from PGlite)', () => {
    const r = row({});
    expect(r.min_value).toBe(0);
    expect(r.max_value).toBe(100);
    expect(r.delegated_roles).toEqual([]);
  });
  it('who may change the district value comes from the database answer', () => {
    expect(districtWho(row({}))).toBe('you');
    expect(districtWho(row({ can_write_district: false }))).toBe('superAdmin');
    expect(districtWho(row({ district_override: false, can_write_district: false }))).toBe('platformWide');
    expect(districtWho(row({ editable: false }))).toBe('notEditable');
    expect(districtWho(row({ defined: false }))).toBe('notEditable');
  });
  it('groups by module in the order given', () => {
    const g = groupByModule([row({ key: 'b.x', module_key: 'market' }), row({ key: 'a.x', module_key: 'content' }), row({ key: 'b.y', module_key: 'market' })]);
    expect(g.map((x) => [x.module, x.rows.length])).toEqual([['market', 2], ['content', 1]]);
  });
  it('choices: booleans and listed values', () => {
    expect(choiceValues({ value_type: 'boolean', allowed_values: null })).toEqual(['true', 'false']);
    expect(choiceValues({ value_type: 'enum', allowed_values: ['district', 'state'] })).toEqual(['district', 'state']);
  });
});

describe('effectiveDelegation', () => {
  const base: Omit<DelegationRow, 'role_key' | 'scope' | 'effect'> = {
    id: '00000000-0000-4000-8000-000000000001', capability: 'target.set', capability_name_en: 'Set targets', capability_name_te: null,
    capability_kind: 'capability', module_key: 'schemes', grantee_role_id: '00000000-0000-4000-8000-000000000002', role_name_en: 'R',
    role_name_te: null, role_level: 60, limits: {}, valid_from: null, valid_to: null, in_force: true, overridden: false, reason: null,
    updated_at: '2026-11-30T00:00:00.000Z', row_version: 1, can_manage: false,
  };
  it('the district exception wins over the all-district row; rows not in force are ignored', () => {
    const m = effectiveDelegation([
      { ...base, role_key: 'dpm', scope: 'district', effect: 'deny' },
      { ...base, role_key: 'dpm', scope: 'all', effect: 'allow' },
      { ...base, role_key: 'district_admin', scope: 'all', effect: 'allow' },
      { ...base, role_key: 'apm', scope: 'all', effect: 'allow', in_force: false },
    ]);
    expect(m.get('target.set')?.get('dpm')).toEqual({ effect: 'deny', exception: true });
    expect(m.get('target.set')?.get('district_admin')).toEqual({ effect: 'allow', exception: false });
    expect(m.get('target.set')?.has('apm')).toBe(false);
  });
});
