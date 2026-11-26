import { describe, expect, it } from 'vitest';
import { activeItemId, buildNav, buildTabBar, declaredPermissions, defineModule, type ModuleManifest } from '../src/index';

const alpha = defineModule({
  key: 'alpha',
  version: '1.0.0',
  permissions: ['alpha.home.read', 'alpha.thing.read', 'alpha.thing.create'],
  nav: [
    { id: 'alpha.home', group: 'overview', labelKey: 'nav.home', icon: 'dashboard', href: '', permission: 'alpha.home.read', order: 1, home: true },
    { id: 'alpha.things', group: 'administration', labelKey: 'nav.things', icon: 'map', href: '/things', permission: 'alpha.thing.read', order: 20, tabPriority: 20 },
    { id: 'alpha.new', group: 'administration', labelKey: 'nav.new', icon: 'userPlus', href: '/things/new', permission: 'alpha.thing.create', order: 30, tabPriority: 10 },
  ],
});
const beta = defineModule({
  key: 'beta',
  version: '1.0.0',
  permissions: ['beta.item.read'],
  nav: [
    { id: 'beta.items', group: 'field_ops', labelKey: 'nav.items', icon: 'users', href: '/items', permission: 'beta.item.read', order: 5, tabPriority: 15 },
  ],
});
const manifests: ModuleManifest[] = [alpha, beta];
const perms = (...codes: string[]) => new Set(codes);

describe('defineModule', () => {
  const base = { key: 'gamma', version: '1', permissions: ['gamma.x.read'] };
  const item = { id: 'gamma.x', group: 'overview', labelKey: 'k', icon: 'map', href: '/x', permission: 'gamma.x.read', order: 1 } as const;
  it('accepts a valid manifest', () => {
    expect(defineModule({ ...base, nav: [item] }).key).toBe('gamma');
  });
  it('rejects an item id outside the module', () => {
    expect(() => defineModule({ ...base, nav: [{ ...item, id: 'other.x' }] })).toThrow(/must start with/);
  });
  it('rejects a permission the module does not declare', () => {
    expect(() => defineModule({ ...base, nav: [{ ...item, permission: 'gamma.y.read' }] })).toThrow(/not declared/);
  });
  it('rejects something that is not a permission code (e.g. a role name)', () => {
    expect(() => defineModule({ ...base, permissions: ['project_director'], nav: [{ ...item, permission: 'project_director' }] })).toThrow(/not a permission code/);
  });
  it('rejects duplicate ids, bad hrefs and unknown icons', () => {
    expect(() => defineModule({ ...base, nav: [item, item] })).toThrow(/twice/);
    expect(() => defineModule({ ...base, nav: [{ ...item, href: 'https://evil.example' }] })).toThrow(/href/);
    expect(() => defineModule({ ...base, nav: [{ ...item, icon: 'nope' as 'map' }] })).toThrow(/icon/);
  });
});

describe('buildNav', () => {
  it('filters items by effective permission and drops empty groups', () => {
    const nav = buildNav(manifests, perms('alpha.home.read', 'alpha.thing.read'));
    expect(nav.map((g) => g.key)).toEqual(['overview', 'administration']);
    expect(nav.flatMap((g) => g.items.map((i) => i.id))).toEqual(['alpha.home', 'alpha.things']);
  });
  it('orders groups by the platform group order and items by order', () => {
    const nav = buildNav(manifests, perms('alpha.home.read', 'alpha.thing.read', 'alpha.thing.create', 'beta.item.read'));
    expect(nav.map((g) => g.key)).toEqual(['overview', 'field_ops', 'administration']);
    expect(nav.find((g) => g.key === 'administration')?.items.map((i) => i.id)).toEqual(['alpha.things', 'alpha.new']);
    expect(nav[0]?.labelKey).toBe('nav.groups.overview');
  });
  it('shows nothing without permissions', () => {
    expect(buildNav(manifests, perms())).toEqual([]);
  });
  it('records the module of each item', () => {
    expect(buildNav(manifests, perms('beta.item.read'))[0]?.items[0]?.module).toBe('beta');
  });
});

describe('buildTabBar', () => {
  it('Home + the first permitted tab candidates by priority', () => {
    const nav = buildNav(manifests, perms('alpha.home.read', 'alpha.thing.read', 'alpha.thing.create', 'beta.item.read'));
    const bar = buildTabBar(nav, 2);
    expect(bar.home?.id).toBe('alpha.home');
    expect(bar.tabs.map((t) => t.id)).toEqual(['alpha.new', 'beta.items']);
  });
  it('differs by permission', () => {
    const reader = buildTabBar(buildNav(manifests, perms('alpha.home.read', 'alpha.thing.read')));
    expect(reader.tabs.map((t) => t.id)).toEqual(['alpha.things']);
  });
  it('has no home tab when the home permission is missing', () => {
    expect(buildTabBar(buildNav(manifests, perms('beta.item.read'))).home).toBeNull();
  });
});

describe('activeItemId', () => {
  const nav = buildNav(manifests, perms('alpha.home.read', 'alpha.thing.read', 'alpha.thing.create'));
  it('matches the home only exactly', () => {
    expect(activeItemId(nav, '')).toBe('alpha.home');
    expect(activeItemId(nav, '/')).toBe('alpha.home');
    expect(activeItemId(nav, '/unknown')).toBeNull();
  });
  it('prefers the longest matching href', () => {
    expect(activeItemId(nav, '/things')).toBe('alpha.things');
    expect(activeItemId(nav, '/things/123')).toBe('alpha.things');
    expect(activeItemId(nav, '/things/new')).toBe('alpha.new');
    expect(activeItemId(nav, '/thingsx')).toBeNull();
  });
});

describe('declaredPermissions', () => {
  it('lists every declared code once', () => {
    expect(declaredPermissions(manifests)).toEqual(['alpha.home.read', 'alpha.thing.create', 'alpha.thing.read', 'beta.item.read']);
  });
});
