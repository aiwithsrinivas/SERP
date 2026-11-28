import 'server-only';
import { headers } from 'next/headers';
import { forbidden } from 'next/navigation';
import { cache } from 'react';
import { RpcError } from '@serp/db';
import {
  districtModuleSchema, flagRowSchema, maintenanceRowSchema, maintenanceStatusSchema, moduleStateSchema, onboardOptionSchema,
  platformDistrictRowSchema, platformDistrictSchema, platformOverviewSchema, registryModuleSchema,
  type DistrictModule, type FlagRow, type MaintenanceRow, type MaintenanceStatus, type ModuleState, type OnboardOption,
  type PlatformDistrict, type PlatformDistrictRow, type PlatformOverview, type RegistryModule,
} from '@serp/db/platform';
import { moduleOfPath } from '@/lib/nav';
import { PATH_HEADER, PLATFORM_PERMISSIONS, districtSubPath, platformTabs, type PlatformTab } from '@/lib/platform-view';
import type { Backend } from './backend';

/**
 * Platform Control data access and the module / maintenance guards of the shell (DATABASE_DESIGN §3.5; ADR-26). Typed calls
 * of the portal.platform_* functions, validated with Zod; the database decides who may read and write.
 */

// ---------------------------------------------------------------------------------------------
// Module states and maintenance for the shell (cached per request; a failed read fails OPEN for the UI only — the
// database still refuses writes to a disabled or archived module and during read-only maintenance).
// ---------------------------------------------------------------------------------------------
export const moduleStates = cache(async (be: Backend, district: string): Promise<ModuleState[]> => {
  try {
    return moduleStateSchema.array().parse(await be.rpc('module_states', { p_district_code: district }));
  } catch {
    return [];
  }
});

export const maintenanceStatus = cache(async (be: Backend, district: string): Promise<MaintenanceStatus | null> => {
  try {
    const rows = maintenanceStatusSchema.array().parse(await be.rpc('maintenance_status', { p_district_code: district }));
    return rows[0] ?? null;
  } catch {
    return null;
  }
});

/** Why a district request is refused by Platform Control, or null: the route's module is disabled, or read-only maintenance. */
export type PlatformBlock = { kind: 'module'; module: string } | { kind: 'maintenance' };

/**
 * The guard every `/d/{district}/…` page and server action passes (called by requireDistrict): a route of a module the
 * district has DISABLED is refused (403 with a "not enabled in this district" notice), and while read-only maintenance
 * applies to the user every server action is refused. The path comes from the proxy (PATH_HEADER, always overwritten).
 */
export async function platformBlock(be: Backend, district: string): Promise<PlatformBlock | null> {
  const h = await headers();
  const path = districtSubPath(h.get(PATH_HEADER) ?? '');
  if (path && path.district === district) {
    const key = moduleOfPath(path.subPath);
    if (key) {
      const state = (await moduleStates(be, district)).find((s) => s.module_key === key);
      if (state?.status === 'disabled') return { kind: 'module', module: key };
    }
  }
  if (h.get('next-action')) {
    const m = await maintenanceStatus(be, district);
    if (m?.read_only_for_me) return { kind: 'maintenance' };
  }
  return null;
}

/** The current request's path below /d/{district} (for the access-denied page). */
export async function requestedDistrictPath(): Promise<{ district: string; subPath: string } | null> {
  return districtSubPath((await headers()).get(PATH_HEADER) ?? '');
}

/**
 * Feature flags (core.feature_flags): whether a flag is on in a district the user can see. Server helper; off when the
 * flag is unknown or the read fails (flags only ever switch optional features).
 */
export async function featureEnabled(be: Backend, key: string, district: string): Promise<boolean> {
  try {
    return (await be.rpc('feature_enabled', { p_district_code: district, p_key: key })) === true;
  } catch {
    return false;
  }
}

// ---------------------------------------------------------------------------------------------
// Screens
// ---------------------------------------------------------------------------------------------
/** A Platform Control tab opens only with its permission (the database checks again). */
export function requirePlatformTab(permissions: ReadonlySet<string>, tab: PlatformTab): void {
  if (!platformTabs(permissions).includes(tab)) forbidden();
}

export function canManageRegistry(permissions: ReadonlySet<string>): boolean {
  return permissions.has(PLATFORM_PERMISSIONS.modulesRegistry);
}

export async function platformOverview(be: Backend): Promise<PlatformOverview> {
  return platformOverviewSchema.parse(await be.rpc('platform_overview', {}));
}

export async function platformDistricts(be: Backend): Promise<PlatformDistrictRow[]> {
  return platformDistrictRowSchema.array().parse(await be.rpc('platform_districts', {}));
}

/** Null when the district is unknown (P0002); other refusals propagate. */
export async function platformDistrict(be: Backend, code: string): Promise<PlatformDistrict | null> {
  try {
    return platformDistrictSchema.parse(await be.rpc('platform_district', { p_district_code: code }));
  } catch (error) {
    if (error instanceof RpcError && error.code === 'P0002') return null;
    throw error;
  }
}

export async function onboardOptions(be: Backend): Promise<OnboardOption[]> {
  return onboardOptionSchema.array().parse(await be.rpc('platform_onboard_options', {}));
}

export async function registryModules(be: Backend): Promise<RegistryModule[]> {
  return registryModuleSchema.array().parse(await be.rpc('platform_modules', {}));
}

export async function districtModules(be: Backend, code: string): Promise<DistrictModule[]> {
  return districtModuleSchema.array().parse(await be.rpc('district_modules', { p_district_code: code }));
}

export async function platformFlags(be: Backend, code: string): Promise<FlagRow[]> {
  return flagRowSchema.array().parse(await be.rpc('platform_flags', { p_district_code: code }));
}

export async function platformMaintenance(be: Backend): Promise<MaintenanceRow[]> {
  return maintenanceRowSchema.array().parse(await be.rpc('platform_maintenance', {}));
}

const str = (v: number | null): string | null => (v === null ? null : String(v));

export async function saveDistrictProfile(be: Backend, a: {
  district: string; rowVersion: number; nameEn: string; nameTe: string | null; defaultLocale: string; branding: string; contact: string;
}): Promise<void> {
  await be.rpc('platform_district_save', {
    p_district_code: a.district, p_row_version: String(a.rowVersion), p_name_en: a.nameEn, p_name_te: a.nameTe,
    p_default_locale: a.defaultLocale, p_branding: a.branding, p_contact: a.contact,
  });
}

export async function setDistrictStatus(be: Backend, a: { district: string; rowVersion: number; status: string; reason: string; confirm: string | null }): Promise<void> {
  await be.rpc('platform_district_status', {
    p_district_code: a.district, p_row_version: String(a.rowVersion), p_status: a.status, p_reason: a.reason, p_confirm: a.confirm,
  });
}

export async function saveDomain(be: Backend, a: { district: string; hostname: string; rowVersion: number | null; primary: boolean; status: string }): Promise<void> {
  await be.rpc('platform_domain_save', {
    p_district_code: a.district, p_hostname: a.hostname, p_row_version: str(a.rowVersion), p_is_primary: String(a.primary), p_status: a.status,
  });
}

export async function onboardDistrict(be: Backend, a: { district: string; nameTe: string | null; defaultLocale: string; modules: string[] | null }): Promise<number> {
  return Number(await be.rpc('platform_onboard', {
    p_district_code: a.district, p_name_te: a.nameTe, p_default_locale: a.defaultLocale,
    p_modules: a.modules === null ? null : JSON.stringify(a.modules),
  }));
}

export async function setDistrictModule(be: Backend, a: { district: string; module: string; status: string; rowVersion: number | null; confirm: string | null }): Promise<void> {
  await be.rpc('district_module_set', {
    p_district_code: a.district, p_module_key: a.module, p_status: a.status, p_row_version: str(a.rowVersion), p_confirm: a.confirm,
  });
}

export async function setFlag(be: Backend, a: { district: string; key: string; scope: string; enabled: boolean; reason: string; rowVersion: number | null }): Promise<void> {
  await be.rpc('platform_flag_set', {
    p_district_code: a.district, p_key: a.key, p_scope: a.scope, p_enabled: String(a.enabled), p_reason: a.reason, p_row_version: str(a.rowVersion),
  });
}

export async function resetFlag(be: Backend, a: { district: string; key: string; reason: string; rowVersion: number }): Promise<void> {
  await be.rpc('platform_flag_reset', { p_district_code: a.district, p_key: a.key, p_reason: a.reason, p_row_version: String(a.rowVersion) });
}

export async function setMaintenance(be: Backend, a: { district: string; scope: string; mode: string; messageEn: string | null; messageTe: string | null }): Promise<void> {
  await be.rpc('platform_maintenance_set', {
    p_district_code: a.district, p_scope: a.scope, p_mode: a.mode, p_message_en: a.messageEn, p_message_te: a.messageTe,
  });
}

export async function clearMaintenance(be: Backend, district: string): Promise<void> {
  await be.rpc('platform_maintenance_clear', { p_district_code: district });
}
