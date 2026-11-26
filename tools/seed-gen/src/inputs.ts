import { readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { z } from 'zod';
import { parseCsv } from './csv.ts';
import { loadProgrammeInputs, type ProgrammeInputs } from './programmes.ts';
import { loadSchemeInputs, type SchemeInputs } from './schemes.ts';

const here = dirname(fileURLToPath(import.meta.url));
export const repoRoot = resolve(here, '..', '..', '..');

export const inputPaths = {
  catalogueDir: join(repoRoot, 'supabase', 'seed', 'data'),
  seedDir: join(repoRoot, 'supabase', 'seed'),
  lgdDir: join(repoRoot, 'data', 'lgd', 'andhra_pradesh'),
} as const;

const codePattern = /^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/;
const lgdCode = z.string().regex(/^[0-9]+$/);

export const ModulesFile = z.object({
  modules: z.array(z.object({
    key: z.string().regex(/^[a-z][a-z0-9-]*$/),
    name_en: z.string().min(1),
    kind: z.enum(['platform', 'domain', 'operations', 'public']),
    is_core: z.boolean(),
    depends_on: z.array(z.string()),
    version: z.string().min(1),
  })).min(1),
});

export const PermissionsFile = z.object({
  permissions: z.array(z.object({
    code: z.string().regex(codePattern),
    module_key: z.string(),
    action: z.enum(['read', 'create', 'update', 'delete', 'verify', 'approve', 'publish', 'import', 'export', 'admin']),
    description: z.string().min(1),
  })).min(1),
});

const idleMinutes = z.number().int().min(5).max(1440);
export const RolesFile = z.object({
  defaults: z.object({ mfa_required: z.boolean(), idle_timeout_minutes: idleMinutes }),
  roles: z.array(z.object({
    key: z.string().regex(/^[a-z][a-z0-9_]*$/),
    name_en: z.string().min(1),
    level: z.number().int().min(0).max(100),
    mfa_required: z.boolean().optional(),
    idle_timeout_minutes: idleMinutes.optional(),
    permissions: z.array(z.string().regex(codePattern)),
  })).min(1),
});

export const SettingsFile = z.object({
  settings: z.array(z.object({
    key: z.string().regex(/^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/),
    value: z.unknown().refine((v) => v !== undefined, 'value is required'),
    description: z.string().min(1),
  })),
});

export const DelegationFile = z.object({
  policies: z.array(z.object({
    capability: z.string().regex(/^[a-z][a-z0-9_.:-]*$/),
    grantee_role_key: z.string(),
    effect: z.enum(['allow', 'request', 'deny']),
    limits: z.record(z.string(), z.unknown()),
    reason: z.string().min(1),
  })),
});

const districtStatus = z.enum(['planned', 'onboarding', 'pilot', 'live', 'suspended']);
export const DistrictsFile = z.object({
  default_status: districtStatus,
  default_locale: z.enum(['te', 'en']),
  status: z.record(lgdCode, districtStatus),
  code_overrides: z.record(lgdCode, z.string().regex(/^[a-z0-9]+(-[a-z0-9]+)*$/)),
  /** LGD codes of districts whose public site is switched on by seed (core.settings public_site.enabled = true). */
  public_site: z.array(lgdCode).default([]),
});

export const LgdDistrictRow = z.object({ district_code: lgdCode, district_name: z.string().min(1) });
export const LgdMandalRow = z.object({ subdistrict_code: lgdCode, subdistrict_name: z.string().min(1), district_code: lgdCode });
export const LgdVillageRow = z.object({
  village_code: lgdCode,
  village_name: z.string().min(1),
  village_name_local: z.string(),
  subdistrict_code: lgdCode,
  district_code: lgdCode,
});

export const LgdManifest = z.looseObject({
  source: z.string(),
  official_site: z.string(),
  extracted_at: z.string(),
  ap_counts: z.object({ districts: z.number(), subdistricts: z.number(), villages: z.number() }),
});

export interface SeedInputs {
  modules: z.infer<typeof ModulesFile>['modules'];
  permissions: z.infer<typeof PermissionsFile>['permissions'];
  roles: z.infer<typeof RolesFile>['roles'];
  roleDefaults: z.infer<typeof RolesFile>['defaults'];
  settings: z.infer<typeof SettingsFile>['settings'];
  delegation: z.infer<typeof DelegationFile>['policies'];
  districtsConfig: z.infer<typeof DistrictsFile>;
  /** PD dashboard slice 1: indicators, programmes, dashboards, SERP reference figures (programmes.ts). */
  programmes: ProgrammeInputs;
  /** Scheme catalogue slice 1: stage pipelines and measure indicators per programme category (schemes.ts). */
  schemes: SchemeInputs;
  lgd: {
    manifest: z.infer<typeof LgdManifest>;
    districts: z.infer<typeof LgdDistrictRow>[];
    mandals: z.infer<typeof LgdMandalRow>[];
    villages: z.infer<typeof LgdVillageRow>[];
  };
}

function json<T>(schema: z.ZodType<T>, file: string): T {
  return schema.parse(JSON.parse(readFileSync(file, 'utf8')));
}

function csv<T>(schema: z.ZodType<T>, file: string): T[] {
  return parseCsv(readFileSync(file, 'utf8')).map((row, i) => {
    const parsed = schema.safeParse(row);
    if (!parsed.success) throw new Error(`${file}: row ${i + 2}: ${parsed.error.message}`);
    return parsed.data;
  });
}

export function loadInputs(): SeedInputs {
  const c = inputPaths.catalogueDir;
  const l = inputPaths.lgdDir;
  return {
    modules: json(ModulesFile, join(c, 'modules.json')).modules,
    permissions: json(PermissionsFile, join(c, 'permissions.json')).permissions,
    roles: json(RolesFile, join(c, 'roles.json')).roles,
    roleDefaults: json(RolesFile, join(c, 'roles.json')).defaults,
    settings: json(SettingsFile, join(c, 'settings.json')).settings,
    delegation: json(DelegationFile, join(c, 'delegation_policies.json')).policies,
    districtsConfig: json(DistrictsFile, join(c, 'districts.json')),
    programmes: loadProgrammeInputs(c),
    schemes: loadSchemeInputs(c),
    lgd: {
      manifest: json(LgdManifest, join(l, 'manifest.json')),
      districts: csv(LgdDistrictRow, join(l, 'districts.csv')),
      mandals: csv(LgdMandalRow, join(l, 'mandals.csv')),
      villages: csv(LgdVillageRow, join(l, 'villages.csv')),
    },
  };
}
