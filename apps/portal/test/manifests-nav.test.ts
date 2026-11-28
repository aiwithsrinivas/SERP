import { describe, expect, it } from 'vitest';
import { buildNav, buildTabBar, declaredPermissions } from '@serp/module-sdk';
import en from '../../../packages/i18n/messages/en.json';
import te from '../../../packages/i18n/messages/te.json';
import permissions from '../../../supabase/seed/data/permissions.json';
import roles from '../../../supabase/seed/data/roles.json';
import { enabledManifests, manifests, moduleOfPath, permissionOf } from '@/lib/nav';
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
    expect(manifests.map((m) => m.key).sort()).toEqual(['chc', 'content', 'core', 'dashboard', 'exchange', 'field', 'fieldapp', 'geography', 'identity', 'ifc', 'institutions', 'market', 'programmes', 'projects', 'schemes', 'work']);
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
  it('District Admin: dashboard, institutions, strategic targets, IFCs and CHCs (read), public website, aggregate figures, data exchange, geography, staff and Add user', () => {
    expect(ids(bundle('district_admin'))).toEqual(['core.dashboard', 'projects.projects', 'institutions.registry', 'schemes.catalogue', 'programmes.targets', 'projects.entrepreneurs', 'ifc.clusters', 'chc.centres', 'market.hub', 'field.overview', 'fieldapp.open', 'work.tasks', 'fieldapp.sync', 'content.website', 'programmes.figures', 'exchange.centre', 'geography.units', 'identity.staff', 'identity.add_user', 'dashboard.designer', 'field.forms', 'core.settings', 'core.delegation', 'core.audit', 'core.recycle_bin']);
  });
  it('the Forms entry (form builder) needs field.form.manage: State and District Admin templates only', () => {
    expect(permissionOf('field.forms')).toBe('field.form.manage');
    for (const key of ['state_admin', 'district_admin']) expect(ids(bundle(key)), key).toContain('field.forms');
    for (const key of ['project_director', 'dpm', 'apm', 'crp', 'ifc_anchor', 'viewer']) expect(ids(bundle(key)), key).not.toContain('field.forms');
  });
  it('the Dashboard designer needs dashboard.layout.manage: District Admin and State Admin, nobody else by default', () => {
    expect(permissionOf('dashboard.designer')).toBe('dashboard.layout.manage');
    for (const role of ['district_admin', 'state_admin']) expect(ids(bundle(role)), role).toContain('dashboard.designer');
    for (const role of ['project_director', 'dpm', 'apm', 'crp', 'viewer', 'partner_user', 'content_editor']) expect(ids(bundle(role)), role).not.toContain('dashboard.designer');
  });
  it('PD and DPM: no Add user item', () => {
    expect(ids(bundle('project_director'))).toEqual(['core.dashboard', 'projects.projects', 'institutions.registry', 'schemes.catalogue', 'programmes.targets', 'projects.entrepreneurs', 'ifc.clusters', 'chc.centres', 'market.hub', 'field.overview', 'fieldapp.open', 'work.tasks', 'fieldapp.sync', 'projects.review', 'field.review', 'content.website', 'programmes.figures', 'exchange.centre', 'geography.units', 'identity.staff', 'core.settings', 'core.audit']);
    expect(ids(bundle('dpm'))).toEqual(['core.dashboard', 'projects.projects', 'institutions.registry', 'schemes.catalogue', 'programmes.targets', 'projects.entrepreneurs', 'ifc.clusters', 'chc.centres', 'market.hub', 'field.overview', 'fieldapp.open', 'work.tasks', 'fieldapp.sync', 'projects.review', 'field.review', 'content.website', 'programmes.figures', 'exchange.centre', 'geography.units', 'identity.staff']);
  });
  it('CRP: dashboard, institutions, schemes, IFCs and CHCs, public website (own area) and geography; no data exchange', () => {
    expect(ids(bundle('crp'))).toEqual(['core.dashboard', 'projects.projects', 'institutions.registry', 'schemes.catalogue', 'projects.entrepreneurs', 'ifc.clusters', 'chc.centres', 'fieldapp.open', 'work.tasks', 'field.mine', 'content.website', 'geography.units']);
  });
  it('the field app entry needs fieldapp.use and the Sync monitor fieldapp.sync.monitor (ROLE_PERMISSION_MATRIX §3)', () => {
    expect(permissionOf('fieldapp.open')).toBe('fieldapp.use');
    expect(permissionOf('fieldapp.sync')).toBe('fieldapp.sync.monitor');
    for (const key of ['crp', 'ifc_anchor', 'district_coordinator']) {
      expect(ids(bundle(key)), key).toContain('fieldapp.open');
      expect(ids(bundle(key)), key).not.toContain('fieldapp.sync');
    }
    for (const key of ['apm', 'dpm', 'project_director', 'district_admin', 'state_admin']) expect(ids(bundle(key)), key).toContain('fieldapp.sync');
    for (const key of ['module_admin', 'partner_user', 'content_editor', 'viewer']) expect(ids(bundle(key)), key).not.toContain('fieldapp.open');
  });
  it('the Produce and buyers entry needs mkt.lot.read: the APM gets it, the CRP, partner and website editor do not', () => {
    expect(permissionOf('market.hub')).toBe('mkt.lot.read');
    expect(ids(bundle('apm'))).toContain('market.hub');
    for (const key of ['crp', 'partner_user', 'content_editor', 'viewer']) expect(ids(bundle(key)), key).not.toContain('market.hub');
  });
  it('the Institutions entry needs inst.institution.read and Data Exchange exchange.import.read', () => {
    expect(permissionOf('institutions.registry')).toBe('inst.institution.read');
    expect(permissionOf('exchange.centre')).toBe('exchange.import.read');
    expect(ids(bundle('apm'))).toContain('institutions.registry');
    expect(ids(bundle('apm'))).not.toContain('exchange.centre');
    expect(ids(bundle('content_editor'))).not.toContain('institutions.registry');
  });
  it('the Website entry needs content.page.read: viewers and partners do not get it', () => {
    expect(ids(bundle('viewer'))).not.toContain('content.website');
    expect(ids(bundle('partner_user'))).not.toContain('content.website');
    expect(permissionOf('content.website')).toBe('content.page.read');
  });
  it('strategic targets and aggregate figures need proj.aggregate.read: CRPs, IFC Anchors, viewers and partners do not get them', () => {
    for (const role of ['crp', 'ifc_anchor', 'viewer', 'partner_user', 'content_editor']) {
      expect(ids(bundle(role)), role).not.toContain('programmes.figures');
      expect(ids(bundle(role)), role).not.toContain('programmes.targets');
    }
    expect(permissionOf('programmes.figures')).toBe('proj.aggregate.read');
    expect(ids(bundle('apm'))).toContain('programmes.figures');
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
  it('projects and the entrepreneur pipeline need proj.project.read / proj.unit.read; the review queue proj.event.review', () => {
    expect(permissionOf('projects.projects')).toBe('proj.project.read');
    expect(permissionOf('projects.entrepreneurs')).toBe('proj.unit.read');
    expect(permissionOf('projects.review')).toBe('proj.event.review');
    for (const key of ['viewer', 'partner_user', 'content_editor']) {
      expect(ids(bundle(key)), key).not.toContain('projects.projects');
      expect(ids(bundle(key)), key).not.toContain('projects.entrepreneurs');
    }
    expect(ids(bundle('apm'))).toEqual(expect.arrayContaining(['projects.projects', 'projects.entrepreneurs']));
    expect(ids(bundle('apm'))).not.toContain('projects.review');
    expect(ids(bundle('crp'))).not.toContain('projects.review');
  });
  it('the Schemes entry needs proj.programme.read; the state catalogue entry proj.programme.manage (State Admin, Super Admin)', () => {
    expect(permissionOf('schemes.catalogue')).toBe('proj.programme.read');
    expect(permissionOf('schemes.state')).toBe('proj.programme.manage');
    for (const role of ['viewer', 'partner_user', 'content_editor']) expect(ids(bundle(role)), role).not.toContain('schemes.catalogue');
    for (const role of ['district_admin', 'project_director', 'dpm', 'apm', 'crp']) expect(ids(bundle(role)), role).not.toContain('schemes.state');
    expect(ids(bundle('state_admin'))).toEqual(expect.arrayContaining(['schemes.catalogue', 'schemes.state']));
  });
  it('Settings needs core.setting.read (State Admin, District Admin, PD) and Delegation core.delegation.read (State Admin, District Admin)', () => {
    expect(permissionOf('core.settings')).toBe('core.setting.read');
    expect(permissionOf('core.delegation')).toBe('core.delegation.read');
    for (const role of ['state_admin', 'district_admin', 'project_director']) expect(ids(bundle(role)), role).toContain('core.settings');
    for (const role of ['dpm', 'apm', 'crp', 'viewer', 'partner_user', 'content_editor']) expect(ids(bundle(role)), role).not.toContain('core.settings');
    expect(ids(bundle('project_director'))).not.toContain('core.delegation');
    expect(ids(bundle('state_admin'))).toContain('core.delegation');
  });
  it('My tasks needs work.task.mine: every staff role of a district gets it; partners, viewers and the website editor do not', () => {
    expect(permissionOf('work.tasks')).toBe('work.task.mine');
    for (const key of ['district_admin', 'project_director', 'dpm', 'module_admin', 'apm', 'district_coordinator', 'ifc_anchor', 'crp', 'state_admin']) {
      expect(ids(bundle(key)), key).toContain('work.tasks');
    }
    for (const key of ['partner_user', 'viewer', 'content_editor']) expect(ids(bundle(key)), key).not.toContain('work.tasks');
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
    expect(da.tabs.map((t) => t.id)).toEqual(['identity.add_user', 'geography.units', 'identity.staff']);
    const crp = buildTabBar(buildNav(manifests, bundle('crp')));
    expect(crp.tabs.map((t) => t.id)).toEqual(['geography.units', 'field.mine', 'institutions.registry']);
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

describe('module lifecycle per district (Platform Control, ADR-26)', () => {
  const all = new Set(declaredPermissions(manifests));
  it('a disabled module leaves the navigation; the others stay', () => {
    const before = buildNav(manifests, all).flatMap((g) => g.items.map((i) => i.id));
    const after = buildNav(enabledManifests(new Set(['market'])), all).flatMap((g) => g.items.map((i) => i.id));
    expect(before).toContain('market.hub');
    expect(after).not.toContain('market.hub');
    expect(after).toEqual(before.filter((id) => id !== 'market.hub'));
  });
  it('nothing disabled = every installed manifest', () => {
    expect(enabledManifests(new Set())).toBe(manifests);
    expect(enabledManifests(new Set(['no-such-module']))).toEqual(manifests);
  });
  it('the route of a page belongs to the module of its nav item (longest href wins)', () => {
    expect(moduleOfPath('/market')).toBe('market');
    expect(moduleOfPath('/market/lots/abc')).toBe('market');
    expect(moduleOfPath('/chc/centres')).toBe('chc');
    expect(moduleOfPath('/settings/delegation')).toBe('core');
    expect(moduleOfPath('/platform/modules')).toBe('core');
    expect(moduleOfPath('')).toBe('core');
    expect(moduleOfPath('/marketing')).toBeNull();
    expect(moduleOfPath('/institution-options')).toBeNull();
  });
  it('the Platform control entry needs platform.district.manage: only the Super Admin template holds it', () => {
    expect(permissionOf('core.platform')).toBe('platform.district.manage');
    for (const r of roles.roles) expect(ids(bundle(r.key)).includes('core.platform'), r.key).toBe(r.key === 'platform_super_admin');
  });
});

describe('audit explorer and recycle bin in the sidebar (DATABASE_DESIGN §11.1-§11.2)', () => {
  it('Audit log for audit.event.read holders; Recycle bin for core.recycle.restore holders only', () => {
    for (const key of ['district_admin', 'project_director', 'state_admin']) expect(ids(bundle(key)), key).toContain('core.audit');
    for (const key of ['dpm', 'apm', 'crp', 'viewer', 'partner_user']) expect(ids(bundle(key)), key).not.toContain('core.audit');
    for (const key of ['district_admin', 'state_admin']) expect(ids(bundle(key)), key).toContain('core.recycle_bin');
    for (const key of ['project_director', 'dpm', 'apm', 'crp']) expect(ids(bundle(key)), key).not.toContain('core.recycle_bin');
    expect(permissionOf('core.audit')).toBe('audit.event.read');
    expect(permissionOf('core.recycle_bin')).toBe('core.recycle.restore');
  });
});
