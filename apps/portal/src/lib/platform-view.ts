import type { DistrictStatus, MaintenanceMode, ModuleStatus } from '@serp/db/platform';

/**
 * Presentation rules of Platform Control (DATABASE_DESIGN §3.5; ADR-26). Pure, client-safe, unit-tested. Tabs and buttons
 * follow PERMISSION CODES held in the district (portal.my_context), never role names; hiding is not security, every
 * portal.platform_* function checks again and RLS decides.
 */
export const PLATFORM_PERMISSIONS = {
  districts: 'platform.district.manage',
  modulesRegistry: 'platform.module.manage',
  modulesDistrict: 'core.module.enable',
  flags: 'platform.feature_flag.manage',
  maintenance: 'platform.maintenance.manage',
} as const;

/** Request header the proxy sets to the requested path (never trusted from the client: always overwritten). */
export const PATH_HEADER = 'x-serp-path';

export const PLATFORM_TABS = ['overview', 'districts', 'modules', 'flags', 'maintenance'] as const;
export type PlatformTab = (typeof PLATFORM_TABS)[number];

/** Which Platform Control tabs open for a permission set (the Modules tab also for core.module.enable holders). */
export function platformTabs(permissions: ReadonlySet<string>): PlatformTab[] {
  const tabs: PlatformTab[] = [];
  if (permissions.has(PLATFORM_PERMISSIONS.districts)) tabs.push('overview', 'districts');
  if (permissions.has(PLATFORM_PERMISSIONS.modulesRegistry) || permissions.has(PLATFORM_PERMISSIONS.modulesDistrict)) tabs.push('modules');
  if (permissions.has(PLATFORM_PERMISSIONS.flags)) tabs.push('flags');
  if (permissions.has(PLATFORM_PERMISSIONS.maintenance)) tabs.push('maintenance');
  return tabs;
}

export type Tone = 'ok' | 'warn' | 'bad' | 'info' | 'muted';

export function districtStatusTone(status: DistrictStatus): Tone {
  switch (status) {
    case 'live': return 'ok';
    case 'pilot': return 'info';
    case 'suspended': return 'bad';
    case 'onboarding': return 'warn';
    default: return 'muted';
  }
}

export function moduleStatusTone(status: ModuleStatus): Tone {
  return status === 'enabled' ? 'ok' : status === 'archived' ? 'warn' : 'muted';
}

export function maintenanceTone(mode: MaintenanceMode): Tone {
  return mode === 'read_only' ? 'bad' : mode === 'banner' ? 'warn' : 'ok';
}

/** Whether the public site may serve a district at all (ADR-24: pilot and live only). */
export function publiclyVisible(status: DistrictStatus): boolean {
  return status === 'pilot' || status === 'live';
}

/**
 * The status changes offered from a status. Every change needs a reason; suspension also the typed district code. The
 * database accepts any change from the Super Admin; the screen offers the forward steps, suspension and reinstatement.
 */
export function nextStatuses(status: DistrictStatus): DistrictStatus[] {
  switch (status) {
    case 'planned': return ['onboarding', 'pilot', 'suspended'];
    case 'onboarding': return ['pilot', 'live', 'planned', 'suspended'];
    case 'pilot': return ['live', 'onboarding', 'suspended'];
    case 'live': return ['pilot', 'suspended'];
    case 'suspended': return ['planned', 'onboarding', 'pilot', 'live'];
  }
}

/** Lifecycle moves offered for a module in a district (core modules: none). */
export function moduleMoves(status: ModuleStatus, isCore: boolean): ModuleStatus[] {
  if (isCore) return [];
  switch (status) {
    case 'enabled': return ['disabled', 'archived'];
    case 'disabled': return ['enabled', 'archived'];
    case 'archived': return ['enabled', 'disabled'];
  }
}

/** A path below /d/{district} of a portal URL path, or null when the path is not a district page. */
export function districtSubPath(pathname: string): { district: string; subPath: string } | null {
  const m = /^\/d\/([a-z0-9]+(?:-[a-z0-9]+)*)(\/.*)?$/.exec(pathname);
  if (!m) return null;
  return { district: m[1]!, subPath: m[2] ?? '' };
}
