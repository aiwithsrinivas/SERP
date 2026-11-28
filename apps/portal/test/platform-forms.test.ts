import { describe, expect, it } from 'vitest';
import {
  dependencyOf, districtProfileSchema, districtStatusSchema, domainSaveSchema, flagSetSchema, formFields, moduleSetSchema, onboardSchema,
  platformErrorKey, profileJson,
} from '@/lib/platform-forms';
import { districtSubPath, moduleMoves, nextStatuses, platformTabs, publiclyVisible } from '@/lib/platform-view';

/** Platform Control forms and view rules (DATABASE_DESIGN §3.5). The database checks everything again (pgTAP 330-334). */
describe('platform forms', () => {
  const base = { ctx: 'd-one', district: 'd-two', rowVersion: '3' };
  it('district profile: named fields only; empty fields become null (removed keys)', () => {
    const f = districtProfileSchema.parse({ ...base, nameEn: ' Test ', nameTe: '', defaultLocale: 'te', accent: 'mango', phone: '08922 123456', email: '' });
    expect(f.nameEn).toBe('Test');
    expect(f.nameTe).toBeNull();
    const json = profileJson(f);
    expect(JSON.parse(json.branding)).toEqual({ accent: 'mango', tagline_en: null, tagline_te: null });
    expect(JSON.parse(json.contact)).toMatchObject({ phone: '08922 123456', email: null });
  });
  it('district profile: refuses an unknown accent, a bad phone or e-mail', () => {
    expect(districtProfileSchema.safeParse({ ...base, nameEn: 'X Y', defaultLocale: 'te', accent: 'neon' }).success).toBe(false);
    expect(districtProfileSchema.safeParse({ ...base, nameEn: 'X Y', defaultLocale: 'te', phone: 'call me' }).success).toBe(false);
    expect(districtProfileSchema.safeParse({ ...base, nameEn: 'X Y', defaultLocale: 'te', email: 'nobody' }).success).toBe(false);
  });
  it('suspending needs the district code typed; other changes do not', () => {
    expect(districtStatusSchema.safeParse({ ...base, status: 'suspended', reason: 'Audit' }).success).toBe(false);
    expect(districtStatusSchema.safeParse({ ...base, status: 'suspended', reason: 'Audit', confirm: 'd-two' }).success).toBe(true);
    expect(districtStatusSchema.safeParse({ ...base, status: 'live', reason: 'Go live' }).success).toBe(true);
    expect(districtStatusSchema.safeParse({ ...base, status: 'live', reason: 'no' }).success).toBe(false);
  });
  it('archiving needs the module key typed', () => {
    const m = { district: 'd-two', module: 'market' };
    expect(moduleSetSchema.safeParse({ ...m, status: 'archived' }).success).toBe(false);
    expect(moduleSetSchema.safeParse({ ...m, status: 'archived', confirm: 'market' }).success).toBe(true);
    expect(moduleSetSchema.safeParse({ ...m, status: 'disabled' }).success).toBe(true);
  });
  it('hostnames are lower-cased and checked', () => {
    expect(domainSaveSchema.parse({ district: 'd', hostname: 'Site.Example.ORG', status: 'pending' }).hostname).toBe('site.example.org');
    expect(domainSaveSchema.safeParse({ district: 'd', hostname: 'not a host', status: 'pending' }).success).toBe(false);
  });
  it('flags need a reason; onboarding collects ticked modules', () => {
    expect(flagSetSchema.safeParse({ district: 'd', key: 'fieldapp.install_hint', scope: 'platform', enabled: 'false', reason: '' }).success).toBe(false);
    const fd = new FormData();
    fd.append('district', 'd');
    fd.append('defaultLocale', 'te');
    fd.append('modules[]', 'market');
    fd.append('modules[]', 'chc');
    expect(onboardSchema.parse(formFields(fd)).modules).toEqual(['market', 'chc']);
  });
  it('database refusals become message keys, never SQL text', () => {
    expect(platformErrorKey('23514', 'modules: programmes is needed by projects, which is still on in this district')).toBe('platform.errors.neededBy');
    expect(platformErrorKey('23514', 'modules: work needs projects, which is not enabled in this district')).toBe('platform.errors.needs');
    expect(platformErrorKey('23514', 'modules: geography is a core module and is always on')).toBe('platform.errors.coreModule');
    expect(platformErrorKey('40001')).toBe('platform.errors.stale');
    expect(platformErrorKey('23505')).toBe('platform.errors.hostnameTaken');
    expect(platformErrorKey('XX000')).toBe('platform.errors.unavailable');
    expect(dependencyOf('modules: programmes is needed by projects, which is still on')).toBe('projects');
    expect(dependencyOf('modules: work needs projects, which is not enabled')).toBe('projects');
  });
});

describe('platform view rules', () => {
  it('tabs follow permission codes', () => {
    expect(platformTabs(new Set(['platform.district.manage', 'platform.module.manage', 'platform.feature_flag.manage', 'platform.maintenance.manage'])))
      .toEqual(['overview', 'districts', 'modules', 'flags', 'maintenance']);
    expect(platformTabs(new Set(['core.module.enable']))).toEqual(['modules']);
    expect(platformTabs(new Set(['core.district.read']))).toEqual([]);
  });
  it('only pilot and live are public', () => {
    expect(publiclyVisible('planned')).toBe(false);
    expect(publiclyVisible('pilot')).toBe(true);
    expect(publiclyVisible('suspended')).toBe(false);
  });
  it('offers suspension and reinstatement, and no move for core modules', () => {
    expect(nextStatuses('live')).toContain('suspended');
    expect(nextStatuses('suspended')).toContain('live');
    expect(moduleMoves('enabled', true)).toEqual([]);
    expect(moduleMoves('archived', false)).toEqual(['enabled', 'disabled']);
  });
  it('reads the district and sub-path of a portal path', () => {
    expect(districtSubPath('/d/some-code/market/lots')).toEqual({ district: 'some-code', subPath: '/market/lots' });
    expect(districtSubPath('/d/some-code')).toEqual({ district: 'some-code', subPath: '' });
    expect(districtSubPath('/f/some-code/settings')).toBeNull();
  });
});
