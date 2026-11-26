import chcManifest from '@serp/module-chc';
import contentManifest from '@serp/module-content';
import coreManifest from '@serp/module-core';
import geographyManifest from '@serp/module-geography';
import identityManifest from '@serp/module-identity';
import ifcManifest from '@serp/module-ifc';
import type { ModuleManifest, NavItem } from '@serp/module-sdk';

/** Installed module manifests (ARCHITECTURE §5.2). New modules add their manifest here; nothing else changes. */
export const manifests: readonly ModuleManifest[] = [coreManifest, geographyManifest, identityManifest, contentManifest, ifcManifest, chcManifest];

/** Permission a screen requires, taken from its manifest nav item (no permission literals in pages). */
export function permissionOf(itemId: string): string {
  const item = manifests.flatMap((m) => m.nav).find((i) => i.id === itemId);
  if (!item) throw new Error(`unknown nav item ${itemId}`);
  return item.permission;
}

export function districtHref(district: string, item: Pick<NavItem, 'href'>): string {
  return `/d/${district}${item.href}`;
}
