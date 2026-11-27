/**
 * Module SDK (ARCHITECTURE §5.2, ADR-17): every module exports one manifest; the portal builds its sidebar,
 * drawer and phone tab bar from the manifests, filtered by the user's effective permissions for the current
 * district. Code never checks role names: an item is shown when the user holds its permission (ADR-05).
 * Hidden is not secure: every route checks on the server and RLS is the real boundary (SECURITY_DESIGN §1).
 */

/** Sidebar groups in display order (PORTAL_SCREEN_INVENTORY §2.2). Labels are i18n keys `nav.groups.<key>`. */
export const NAV_GROUPS = [
  'overview', 'institutions', 'livelihoods', 'finance', 'fpo_agri', 'field_ops', 'approvals',
  'public_site', 'data_reports', 'integrations', 'ai_studio', 'administration', 'help',
] as const;
export type NavGroupKey = (typeof NAV_GROUPS)[number];

/** Icon names the portal knows how to draw (apps/portal/src/components/icon.tsx). */
export const ICON_NAMES = ['dashboard', 'map', 'users', 'userPlus', 'home', 'menu', 'settings', 'help', 'shield', 'globe', 'upload', 'target', 'chart', 'tractor', 'sprout', 'folder', 'briefcase', 'store', 'phone', 'sync', 'clipboard', 'checklist'] as const;
export type IconName = (typeof ICON_NAMES)[number];

export interface NavItemDefinition {
  /** Unique id, `<module>.<item>`. */
  id: string;
  group: NavGroupKey;
  /** i18n key of the label (portal catalogue), e.g. `nav.items.geography`. */
  labelKey: string;
  icon: IconName;
  /** Path below `/d/{district}`; '' is the district home. Must start with '/' unless empty. */
  href: string;
  /** Permission code required to see the item (checked against the district's effective permissions). */
  permission: string;
  /** Order inside the group (lower first). */
  order: number;
  /** The district home: always the first phone tab when permitted. */
  home?: boolean;
  /** Candidate for the phone bottom tab bar; lower priority first (DESIGN_DIRECTION §5.1.1). */
  tabPriority?: number;
  /** Contextual help article key (DOCUMENTATION_STRATEGY §3). */
  helpKey?: string;
}

export interface ModuleManifest {
  /** Module key, equal to core.modules.key. */
  key: string;
  version: string;
  /** Permission codes the module declares or relies on (iam.permissions). */
  permissions: readonly string[];
  nav: readonly NavItemDefinition[];
}

const PERMISSION = /^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/;
const MODULE_KEY = /^[a-z][a-z0-9-]*$/;

/** Validates a manifest at definition time so a broken manifest fails tests and builds, not users. */
export function defineModule<const M extends ModuleManifest>(manifest: M): M {
  if (!MODULE_KEY.test(manifest.key)) throw new Error(`module key "${manifest.key}" is not valid`);
  const ids = new Set<string>();
  for (const item of manifest.nav) {
    if (!item.id.startsWith(`${manifest.key}.`)) throw new Error(`nav item ${item.id} must start with "${manifest.key}."`);
    if (ids.has(item.id)) throw new Error(`nav item ${item.id} is declared twice`);
    ids.add(item.id);
    if (!PERMISSION.test(item.permission)) throw new Error(`nav item ${item.id}: permission "${item.permission}" is not a permission code`);
    if (!manifest.permissions.includes(item.permission)) {
      throw new Error(`nav item ${item.id}: permission ${item.permission} is not declared by module ${manifest.key}`);
    }
    if (item.href !== '' && !/^\/[a-z0-9/-]*$/.test(item.href)) throw new Error(`nav item ${item.id}: href "${item.href}" is not a portal path`);
    if (!(ICON_NAMES as readonly string[]).includes(item.icon)) throw new Error(`nav item ${item.id}: unknown icon ${item.icon}`);
  }
  return manifest;
}

export interface NavItem extends NavItemDefinition {
  module: string;
}

export interface NavGroup {
  key: NavGroupKey;
  labelKey: string;
  items: NavItem[];
}

/** Sidebar/drawer tree: permitted items only, grouped and ordered; empty groups disappear. */
export function buildNav(manifests: readonly ModuleManifest[], permissions: ReadonlySet<string>): NavGroup[] {
  const items: NavItem[] = manifests.flatMap((m) =>
    m.nav.filter((i) => permissions.has(i.permission)).map((i) => ({ ...i, module: m.key })));
  return NAV_GROUPS
    .map((key) => ({
      key,
      labelKey: `nav.groups.${key}`,
      items: items.filter((i) => i.group === key).sort((a, b) => a.order - b.order || a.id.localeCompare(b.id)),
    }))
    .filter((g) => g.items.length > 0);
}

export interface TabBar {
  home: NavItem | null;
  tabs: NavItem[];
}

/**
 * Phone bottom tab bar (DESIGN_DIRECTION §5.1.1): Home + the first `slots` permitted tab candidates (by
 * priority) + Menu (rendered by the portal). Built from permissions, never role names.
 */
export function buildTabBar(groups: readonly NavGroup[], slots = 3): TabBar {
  const all = groups.flatMap((g) => g.items);
  const home = all.find((i) => i.home) ?? null;
  const tabs = all
    .filter((i) => !i.home && i.tabPriority !== undefined)
    .sort((a, b) => (a.tabPriority ?? 0) - (b.tabPriority ?? 0) || a.id.localeCompare(b.id))
    .slice(0, slots);
  return { home, tabs };
}

/** The item that owns a path below `/d/{district}` (longest matching href wins; '' only matches exactly). */
export function activeItemId(groups: readonly { items: readonly Pick<NavItem, 'id' | 'href'>[] }[], subPath: string): string | null {
  const path = subPath === '/' ? '' : subPath.replace(/\/+$/, '');
  let best: Pick<NavItem, 'id' | 'href'> | null = null;
  for (const item of groups.flatMap((g) => g.items)) {
    const matches = item.href === '' ? path === '' : path === item.href || path.startsWith(`${item.href}/`);
    if (matches && (!best || item.href.length > best.href.length)) best = item;
  }
  return best?.id ?? null;
}

/** All permission codes declared by the manifests (cross-checked against iam.permissions in tests). */
export function declaredPermissions(manifests: readonly ModuleManifest[]): string[] {
  return [...new Set(manifests.flatMap((m) => m.permissions))].sort();
}
