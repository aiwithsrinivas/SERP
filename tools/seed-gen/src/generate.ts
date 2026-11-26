import type { SeedInputs } from './inputs.ts';
import { programmesSeed } from './programmes.ts';
import { schemesSeed } from './schemes.ts';
import { chunk, sqlJsonb, sqlLiteral, sqlRow, sqlString, sqlTextArray } from './sql.ts';

/**
 * Builds the seed files. Every statement is idempotent:
 *  - catalogue rows owned by code (modules, permission descriptions, LGD names) are upserted and updated
 *    only when something actually changed (no no-op updates, so no spurious audit events);
 *  - configurable defaults (role bundles, delegation rows, district status) are insert-if-missing so a
 *    re-run never overwrites what the Super Admin changed in the portal.
 */

export interface SeedFile {
  name: string;
  content: string;
}

const HEADER = (title: string, source: string) =>
  [
    '-- GENERATED FILE: do not edit by hand.',
    '-- Regenerate with `pnpm db:seed:gen` (tools/seed-gen). Re-running this seed is safe (idempotent).',
    `-- ${title}`,
    `-- Source: ${source}`,
    'set standard_conforming_strings = on;',
    '',
  ].join('\n');

/** URL-safe district code from the LGD name, e.g. "Y.S.R. Kadapa" -> "ysr-kadapa". */
export function districtCode(name: string): string {
  const code = name
    .normalize('NFKD')
    .toLowerCase()
    .replaceAll('&', ' and ')
    .replaceAll('.', '')
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '');
  if (!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(code)) throw new Error(`Cannot derive a district code from "${name}"`);
  return code;
}

export const geoCode = {
  district: (lgd: string) => `d${lgd}`,
  mandal: (lgd: string) => `m${lgd}`,
  village: (lgd: string) => `v${lgd}`,
};

function validate(inputs: SeedInputs): void {
  const moduleKeys = new Set(inputs.modules.map((m) => m.key));
  for (const m of inputs.modules) {
    for (const dep of m.depends_on) if (!moduleKeys.has(dep)) throw new Error(`module ${m.key}: unknown dependency ${dep}`);
  }
  const codes = new Set<string>();
  for (const p of inputs.permissions) {
    if (!moduleKeys.has(p.module_key)) throw new Error(`permission ${p.code}: unknown module ${p.module_key}`);
    if (codes.has(p.code)) throw new Error(`permission ${p.code}: duplicate`);
    codes.add(p.code);
  }
  const roleKeys = new Set<string>();
  for (const r of inputs.roles) {
    if (roleKeys.has(r.key)) throw new Error(`role ${r.key}: duplicate`);
    roleKeys.add(r.key);
    for (const code of r.permissions) if (!codes.has(code)) throw new Error(`role ${r.key}: unknown permission ${code}`);
  }
  for (const d of inputs.delegation) {
    if (!roleKeys.has(d.grantee_role_key)) throw new Error(`delegation ${d.capability}: unknown role ${d.grantee_role_key}`);
  }
}

function catalogueSeed(inputs: SeedInputs): string {
  const out: string[] = [HEADER('Platform catalogue: modules, permissions, role templates, role bundles, settings defaults, delegation defaults.',
    'supabase/seed/data/{modules,permissions,roles,settings,delegation_policies}.json')];

  out.push('insert into core.modules (key, name_en, kind, is_core, depends_on, version) values');
  out.push(inputs.modules
    .map((m) => `  (${[sqlString(m.key), sqlString(m.name_en), sqlString(m.kind), sqlLiteral(m.is_core), sqlTextArray(m.depends_on), sqlString(m.version)].join(', ')})`)
    .join(',\n'));
  out.push(`on conflict (key) do update
  set name_en = excluded.name_en, kind = excluded.kind, is_core = excluded.is_core,
      depends_on = excluded.depends_on, version = excluded.version
  where (core.modules.name_en, core.modules.kind, core.modules.is_core, core.modules.depends_on, core.modules.version)
        is distinct from (excluded.name_en, excluded.kind, excluded.is_core, excluded.depends_on, excluded.version);
`);

  out.push('insert into iam.permissions (code, module_key, action, description) values');
  out.push(inputs.permissions.map((p) => `  ${sqlRow([p.code, p.module_key, p.action, p.description])}`).join(',\n'));
  out.push(`on conflict (code) do update
  set module_key = excluded.module_key, action = excluded.action, description = excluded.description
  where (iam.permissions.module_key, iam.permissions.action, iam.permissions.description)
        is distinct from (excluded.module_key, excluded.action, excluded.description);
`);

  out.push('-- Role templates (district_id null). Level and bundle are configuration: inserted once, then owned by the Super Admin.');
  out.push('insert into iam.roles (key, district_id, name_en, level, is_system, mfa_required, idle_timeout_minutes) values');
  out.push(inputs.roles.map((r) => {
    const mfa = r.mfa_required ?? inputs.roleDefaults.mfa_required;
    const idle = r.idle_timeout_minutes ?? inputs.roleDefaults.idle_timeout_minutes;
    return `  (${sqlString(r.key)}, null, ${sqlString(r.name_en)}, ${sqlLiteral(r.level)}, true, ${sqlLiteral(mfa)}, ${sqlLiteral(idle)})`;
  }).join(',\n'));
  out.push('on conflict on constraint roles_key_district_uniq do nothing;\n');

  const bundle = inputs.roles.flatMap((r) => r.permissions.map((code) => [r.key, code] as const));
  out.push('insert into iam.role_permissions (role_id, permission_code)');
  out.push('select r.id, v.permission_code');
  out.push('  from (values');
  out.push(bundle.map(([role, code]) => `    ${sqlRow([role, code])}`).join(',\n'));
  out.push('  ) as v(role_key, permission_code)');
  out.push('  join iam.roles r on r.key = v.role_key and r.district_id is null');
  out.push('on conflict (role_id, permission_code) do nothing;\n');

  out.push('-- Platform settings defaults (core.settings, district_id null). Insert-if-missing: the Super Admin owns the values.');
  out.push('insert into core.settings (key, district_id, value, description) values');
  out.push(inputs.settings.map((x) => `  (${sqlString(x.key)}, null, ${sqlJsonb(x.value)}, ${sqlString(x.description)})`).join(',\n'));
  out.push('on conflict on constraint settings_key_district_uniq do nothing;\n');

  out.push('insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, limits, reason)');
  out.push('select v.capability, r.id, null, v.effect, v.limits, v.reason');
  out.push('  from (values');
  out.push(inputs.delegation
    .map((d) => `    (${[sqlString(d.capability), sqlString(d.grantee_role_key), sqlString(d.effect), sqlJsonb(d.limits), sqlString(d.reason)].join(', ')})`)
    .join(',\n'));
  out.push('  ) as v(capability, role_key, effect, limits, reason)');
  out.push('  join iam.roles r on r.key = v.role_key and r.district_id is null');
  out.push('on conflict on constraint delegation_policies_uniq do nothing;\n');

  out.push(`do $$
begin
  if (select count(*) from core.settings where district_id is null and key = any (${sqlTextArray(inputs.settings.map((x) => x.key))})) <> ${inputs.settings.length}
  then
    raise exception 'seed: platform settings incomplete';
  end if;
  if (select count(*) from core.modules where key = any (${sqlTextArray(inputs.modules.map((m) => m.key))})) <> ${inputs.modules.length}
     or (select count(*) from iam.permissions where code = any (${sqlTextArray(inputs.permissions.map((p) => p.code))})) <> ${inputs.permissions.length}
     or (select count(*) from iam.roles where district_id is null and key = any (${sqlTextArray(inputs.roles.map((r) => r.key))})) <> ${inputs.roles.length}
  then
    raise exception 'seed: platform catalogue incomplete';
  end if;
end $$;
`);
  return out.join('\n');
}

function districtsSeed(inputs: SeedInputs): string {
  const cfg = inputs.districtsConfig;
  const m = inputs.lgd.manifest;
  const out: string[] = [HEADER(`District registry: all ${inputs.lgd.districts.length} LGD districts of the state; status and locale from configuration.`,
    `data/lgd/andhra_pradesh/districts.csv (${m.source}; extracted ${m.extracted_at}) + supabase/seed/data/districts.json`)];

  const codes = new Map<string, string>();
  const rows = inputs.lgd.districts.map((d) => {
    const code = cfg.code_overrides[d.district_code] ?? districtCode(d.district_name);
    if (codes.has(code)) throw new Error(`district code ${code} derived twice (${codes.get(code)}, ${d.district_name})`);
    codes.set(code, d.district_name);
    const status = cfg.status[d.district_code] ?? cfg.default_status;
    return sqlRow([code, d.district_name, d.district_code, status, cfg.default_locale, 'lgd', `district:${d.district_code}`]);
  });
  for (const lgd of Object.keys(cfg.status)) {
    if (!inputs.lgd.districts.some((d) => d.district_code === lgd)) throw new Error(`districts.json: unknown LGD code ${lgd}`);
  }

  out.push('insert into core.districts (code, name_en, lgd_code, status, default_locale, source_system, source_record_id) values');
  out.push(rows.map((r) => `  ${r}`).join(',\n'));
  out.push(`on conflict (lgd_code) do update
  set name_en = excluded.name_en, source_system = excluded.source_system, source_record_id = excluded.source_record_id
  where (core.districts.name_en, core.districts.source_system, core.districts.source_record_id)
        is distinct from (excluded.name_en, excluded.source_system, excluded.source_record_id);
`);
  for (const lgd of cfg.public_site) {
    if (!inputs.lgd.districts.some((d) => d.district_code === lgd)) throw new Error(`districts.json public_site: unknown LGD code ${lgd}`);
  }
  if (cfg.public_site.length > 0) {
    out.push('-- Public site switched on for the configured districts (core.settings district override; DATABASE_DESIGN §10.1).');
    out.push('-- Insert-if-missing: switching a site off later in the portal is never reverted by re-seeding.');
    out.push('insert into core.settings (key, district_id, value, description)');
    out.push(`select 'public_site.enabled', d.id, 'true'::jsonb, 'Public site switched on by configuration (supabase/seed/data/districts.json public_site).'`);
    out.push(`  from core.districts d where d.lgd_code = any (${sqlTextArray(cfg.public_site)})`);
    out.push('on conflict on constraint settings_key_district_uniq do nothing;\n');
  }
  out.push(`do $$
begin
  if (select count(*) from core.districts where source_system = 'lgd') < ${inputs.lgd.districts.length} then
    raise exception 'seed: expected ${inputs.lgd.districts.length} LGD districts';
  end if;
end $$;
`);
  return out.join('\n');
}

const GEO_CONFLICT = `on conflict (level, lgd_code) where lgd_code is not null and valid_to is null and deleted_at is null
do update set name_en = excluded.name_en,
              name_te = coalesce(excluded.name_te, geo.geo_units.name_te),
              parent_id = excluded.parent_id
  where (geo.geo_units.name_en, geo.geo_units.parent_id) is distinct from (excluded.name_en, excluded.parent_id)
     or (excluded.name_te is not null and excluded.name_te is distinct from geo.geo_units.name_te);
`;

function geographySeed(inputs: SeedInputs): string {
  const { districts, mandals, villages, manifest } = inputs.lgd;
  const out: string[] = [HEADER(
    `Geography master from LGD: ${districts.length} district units, ${mandals.length} mandals (sub-districts), ${villages.length} villages.`,
    `data/lgd/andhra_pradesh/{districts,mandals,villages}.csv (${manifest.source}; extracted ${manifest.extracted_at}). trust_level = reference until cross-checked against an official LGD download (OPEN_DECISIONS #5).`,
  )];

  const districtCodes = new Set(districts.map((d) => d.district_code));
  const mandalDistrict = new Map<string, string>();
  for (const mandal of mandals) {
    if (!districtCodes.has(mandal.district_code)) throw new Error(`mandal ${mandal.subdistrict_code}: unknown district ${mandal.district_code}`);
    mandalDistrict.set(mandal.subdistrict_code, mandal.district_code);
  }
  for (const v of villages) {
    const d = mandalDistrict.get(v.subdistrict_code);
    if (d === undefined) throw new Error(`village ${v.village_code}: unknown mandal ${v.subdistrict_code}`);
    if (d !== v.district_code) throw new Error(`village ${v.village_code}: district ${v.district_code} does not match its mandal's district ${d}`);
  }

  out.push('-- District-level units (one per district).');
  out.push('insert into geo.geo_units (district_id, level, parent_id, code, lgd_code, name_en, name_te, trust_level, data_class, source_system, source_record_id)');
  out.push(`select d.id, 'district', null, v.code, v.lgd_code, v.name_en, null, 'reference', 'public', 'lgd', 'district:' || v.lgd_code`);
  out.push('  from (values');
  out.push(districts.map((d) => `    ${sqlRow([d.district_code, geoCode.district(d.district_code), d.district_name])}`).join(',\n'));
  out.push('  ) as v(lgd_code, code, name_en)');
  out.push('  join core.districts d on d.lgd_code = v.lgd_code');
  out.push(GEO_CONFLICT);

  out.push('-- Mandals (LGD sub-districts).');
  for (const part of chunk(mandals, 1000)) {
    out.push('insert into geo.geo_units (district_id, level, parent_id, code, lgd_code, name_en, name_te, trust_level, data_class, source_system, source_record_id)');
    out.push(`select p.district_id, 'mandal', p.id, v.code, v.lgd_code, v.name_en, null, 'reference', 'public', 'lgd', 'mandal:' || v.lgd_code`);
    out.push('  from (values');
    out.push(part.map((x) => `    ${sqlRow([x.district_code, x.subdistrict_code, geoCode.mandal(x.subdistrict_code), x.subdistrict_name])}`).join(',\n'));
    out.push('  ) as v(parent_lgd, lgd_code, code, name_en)');
    out.push(`  join geo.geo_units p on p.level = 'district' and p.lgd_code = v.parent_lgd and p.valid_to is null and p.deleted_at is null`);
    out.push(GEO_CONFLICT);
  }

  out.push('-- Villages.');
  for (const part of chunk(villages, 1000)) {
    out.push('insert into geo.geo_units (district_id, level, parent_id, code, lgd_code, name_en, name_te, trust_level, data_class, source_system, source_record_id)');
    out.push(`select p.district_id, 'village', p.id, v.code, v.lgd_code, v.name_en, v.name_te, 'reference', 'public', 'lgd', 'village:' || v.lgd_code`);
    out.push('  from (values');
    out.push(part
      .map((x) => `    ${sqlRow([x.subdistrict_code, x.village_code, geoCode.village(x.village_code), x.village_name, x.village_name_local.trim() === '' ? null : x.village_name_local.trim()])}`)
      .join(',\n'));
    out.push('  ) as v(parent_lgd, lgd_code, code, name_en, name_te)');
    out.push(`  join geo.geo_units p on p.level = 'mandal' and p.lgd_code = v.parent_lgd and p.valid_to is null and p.deleted_at is null`);
    out.push(GEO_CONFLICT);
  }

  out.push(`do $$
begin
  if (select count(*) from geo.geo_units where source_system = 'lgd' and level = 'district' and valid_to is null and deleted_at is null) <> ${districts.length}
     or (select count(*) from geo.geo_units where source_system = 'lgd' and level = 'mandal' and valid_to is null and deleted_at is null) <> ${mandals.length}
     or (select count(*) from geo.geo_units where source_system = 'lgd' and level = 'village' and valid_to is null and deleted_at is null) <> ${villages.length}
  then
    raise exception 'seed: LGD geography counts do not match the snapshot (${districts.length} / ${mandals.length} / ${villages.length})';
  end if;
end $$;
`);
  // A bulk load leaves the planner without statistics, and RLS-filtered geography queries then scan every
  // unit once per row (12 s instead of 0.1 s for the mandal list). Refresh them as the last step of the load.
  out.push('-- Source and extraction time of the loaded LGD snapshot, shown with LGD facts on the public site (DATABASE_DESIGN §10.1).');
  out.push('insert into core.settings (key, district_id, value, description) values');
  out.push(`  ('geo.lgd.snapshot', null, ${sqlJsonb({ source: manifest.source, official_site: manifest.official_site, extracted_at: manifest.extracted_at })}, ${sqlString('Source and extraction time of the LGD geography snapshot loaded by the seed (data/lgd/andhra_pradesh/manifest.json). Owned by the seed; updated when the snapshot changes.')})`);
  out.push(`on conflict on constraint settings_key_district_uniq do update
  set value = excluded.value, description = excluded.description
  where (core.settings.value, core.settings.description) is distinct from (excluded.value, excluded.description);
`);
  out.push(`-- Planner statistics after the bulk load (re-running is harmless).
analyze geo.geo_units;
analyze core.districts;
`);
  return out.join('\n');
}

export function generateSeeds(inputs: SeedInputs): SeedFile[] {
  validate(inputs);
  return [
    { name: '00_platform_catalogue.sql', content: catalogueSeed(inputs) },
    { name: '10_core_districts.sql', content: districtsSeed(inputs) },
    { name: '20_geo_lgd_units.sql', content: geographySeed(inputs) },
    {
      name: '30_programmes_reference.sql',
      content: programmesSeed(inputs.programmes, new Set(inputs.permissions.map((p) => p.code)), new Set(inputs.lgd.districts.map((d) => d.district_code))),
    },
    { name: '40_schemes_catalogue.sql', content: schemesSeed(inputs.schemes, inputs.programmes) },
  ];
}
