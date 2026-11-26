import { describe, expect, it } from 'vitest';
import { buildNav, buildTabBar, declaredPermissions } from '@serp/module-sdk';
import en from '../../../packages/i18n/messages/en.json';
import te from '../../../packages/i18n/messages/te.json';
import permissions from '../../../supabase/seed/data/permissions.json';
import roles from '../../../supabase/seed/data/roles.json';
import { manifests, permissionOf } from '@/lib/nav';
import { initials, localName } from '@/lib/names';

/**
 * The installed manifests against the seeded catalogue. Role bundles are read as DATA here only to show which
 * navigation each template's permissions produce; the portal itself never looks at a role key.
 */
const bundle = (key: string) => new Set(roles.roles.find((r) => r.key === key)?.permissions ?? []);
const ids = (perms: ReadonlySet<string>) => buildNav(manifests, perms).flatMap((g) => g.items.map((i) => i.id));
const lookup = (catalogue: unknown, key: string) => key.split('.').reduce<unknown>((o, k) => (o as Record<string, unknown> | undefined)?.[k], catalogue);

describe('installed module manifests', () => {
  it('declare only permission codes that exist in iam.permissions (seed catalogue)', () => {
    const known = new Set(permissions.permissions.map((p) => p.code));
    expect(declaredPermissions(manifests).filter((c) => !known.has(c))).toEqual([]);
  });
  it('use module keys registered in core.modules', () => {
    expect(manifests.map((m) => m.key).sort()).toEqual(['chc', 'content', 'core', 'geography', 'identity', 'ifc']);
  });
  it('have a te and en label for every nav item and group', () => {
    const all = buildNav(manifests, new Set(declaredPermissions(manifests)));
    for (const key of [...all.map((g) => g.labelKey), ...all.flatMap((g) => g.items.map((i) => i.labelKey))]) {
      expect(typeof lookup(en, key), key).toBe('string');
      expect(typeof lookup(te, key), key).toBe('string');
    }
  });
  it('permissionOf reads the permission from the manifest', () => {
    expect(permissionOf('geography.units')).toBe('geo.unit.read');
    expect(() => permissionOf('nope.item')).toThrow();
  });
});

describe('navigation per permission set (role templates as data)', () => {
  it('District Admin: dashboard, IFCs and CHCs (read), public website, geography, staff and invite', () => {
    expect(ids(bundle('district_admin'))).toEqual(['core.dashboard', 'ifc.clusters', 'chc.centres', 'content.website', 'geography.units', 'identity.staff', 'identity.invite']);
  });
  it('PD and DPM: no invite item', () => {
    expect(ids(bundle('project_director'))).toEqual(['core.dashboard', 'ifc.clusters', 'chc.centres', 'content.website', 'geography.units', 'identity.staff']);
    expect(ids(bundle('dpm'))).toEqual(['core.dashboard', 'ifc.clusters', 'chc.centres', 'content.website', 'geography.units', 'identity.staff']);
  });
  it('CRP: dashboard, IFCs and CHCs, public website (own area) and geography', () => {
    expect(ids(bundle('crp'))).toEqual(['core.dashboard', 'ifc.clusters', 'chc.centres', 'content.website', 'geography.units']);
  });
  it('the Website entry needs content.page.read: viewers and partners do not get it', () => {
    expect(ids(bundle('viewer'))).not.toContain('content.website');
    expect(ids(bundle('partner_user'))).not.toContain('content.website');
    expect(permissionOf('content.website')).toBe('content.page.read');
  });
  it('the CHC and IFC entries need chc.centre.read / ifc.cluster.read: viewers, partners and website editors do not get them', () => {
    expect(permissionOf('chc.centres')).toBe('chc.centre.read');
    expect(permissionOf('ifc.clusters')).toBe('ifc.cluster.read');
    for (const key of ['viewer', 'partner_user', 'content_editor']) {
      expect(ids(bundle(key))).not.toContain('chc.centres');
      expect(ids(bundle(key))).not.toContain('ifc.clusters');
    }
    expect(ids(bundle('ifc_anchor'))).toEqual(expect.arrayContaining(['ifc.clusters', 'chc.centres']));
  });
  it('partner user: nothing (no foundation permission)', () => {
    expect(ids(bundle('partner_user'))).toEqual([]);
  });
  it('an aal1 session of an MFA role has no permissions, so no navigation', () => {
    expect(ids(new Set())).toEqual([]);
  });
  it('phone tabs: Home + up to three permitted pages', () => {
    const da = buildTabBar(buildNav(manifests, bundle('district_admin')));
    expect(da.home?.id).toBe('core.dashboard');
    expect(da.tabs.map((t) => t.id)).toEqual(['identity.invite', 'geography.units', 'identity.staff']);
    const crp = buildTabBar(buildNav(manifests, bundle('crp')));
    expect(crp.tabs.map((t) => t.id)).toEqual(['geography.units']);
  });
});

describe('display helpers', () => {
  it('prefers the Telugu name only in Telugu and when present', () => {
    expect(localName('te', 'Name', 'పేరు')).toBe('పేరు');
    expect(localName('te', 'Name', null)).toBe('Name');
    expect(localName('en', 'Name', 'పేరు')).toBe('Name');
  });
  it('derives initials from data', () => {
    expect(initials('Demo PD One')).toBe('DP');
    expect(initials('')).toBe('?');
  });
});
