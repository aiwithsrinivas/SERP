import chcManifest from '@serp/module-chc';
import contentManifest from '@serp/module-content';
import exchangeManifest from '@serp/module-exchange';
import institutionsManifest from '@serp/module-institutions';
import coreManifest from '@serp/module-core';
import dashboardManifest from '@serp/module-dashboard';
import geographyManifest from '@serp/module-geography';
import identityManifest from '@serp/module-identity';
import programmesManifest from '@serp/module-programmes';
import ifcManifest from '@serp/module-ifc';
import projectsManifest from '@serp/module-projects';
import schemesManifest from '@serp/module-schemes';
import marketManifest from '@serp/module-market';
import fieldappManifest from '@serp/module-fieldapp';
import fieldManifest from '@serp/module-field';
import workManifest from '@serp/module-work';
import { activeItemId, type ModuleManifest, type NavItem } from '@serp/module-sdk';

/** Installed module manifests (ARCHITECTURE §5.2). New modules add their manifest here; nothing else changes. */
export const manifests: readonly ModuleManifest[] = [
  coreManifest, geographyManifest, identityManifest, contentManifest, institutionsManifest, exchangeManifest,
  dashboardManifest, programmesManifest, ifcManifest, chcManifest, projectsManifest, schemesManifest, marketManifest,
  fieldappManifest, fieldManifest, workManifest,
];

/** Permission a screen requires, taken from its manifest nav item (no permission literals in pages). */
export function permissionOf(itemId: string): string {
  const item = manifests.flatMap((m) => m.nav).find((i) => i.id === itemId);
  if (!item) throw new Error(`unknown nav item ${itemId}`);
  return item.permission;
}

export function districtHref(district: string, item: Pick<NavItem, 'href'>): string {
  return `/d/${district}${item.href}`;
}

/**
 * Module lifecycle per district (ADR-26): the manifests without the modules the district has DISABLED (from
 * portal.module_states). Archived modules stay (read-only, enforced in the database). Hiding is not security: the route
 * guard refuses a disabled module's pages and RLS refuses its writes.
 */
export function enabledManifests(disabled: ReadonlySet<string>): readonly ModuleManifest[] {
  return disabled.size === 0 ? manifests : manifests.filter((m) => !disabled.has(m.key));
}

/** The module owning a path below `/d/{district}` (longest matching nav href of any installed manifest), or null. */
export function moduleOfPath(subPath: string): string | null {
  const items = manifests.flatMap((m) => m.nav.map((i) => ({ id: i.id, href: i.href, module: m.key })));
  const id = activeItemId([{ items }], subPath);
  return items.find((i) => i.id === id)?.module ?? null;
}
