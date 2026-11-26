import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import type { PGlite } from '@electric-sql/pglite';
import { parseCsv } from '@serp/seed-gen';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { applyFiles, freshDatabase, seedFiles } from '../src/database.ts';
import { generateTypes } from '../src/gen-types.ts';
import { paths, repoRoot } from '../src/paths.ts';

/**
 * Seeds are idempotent and the loaded geography matches the LGD CSV snapshot, both statewide
 * (data/lgd/andhra_pradesh) and per pilot district pack (districts/<key>/geography).
 */

/** Rows as arrays of field values in header order (RFC 4180 parser from tools/seed-gen). */
function csvRows(file: string): string[][] {
  return parseCsv(readFileSync(file, 'utf8')).map((row) => Object.values(row));
}

const lgdDir = join(repoRoot, 'data', 'lgd', 'andhra_pradesh');
const csvMandals = csvRows(join(lgdDir, 'mandals.csv')); // subdistrict_code,subdistrict_name,district_code,...
const csvVillages = csvRows(join(lgdDir, 'villages.csv'));
const csvDistricts = csvRows(join(lgdDir, 'districts.csv'));
const districtConfig = JSON.parse(readFileSync(join(paths.seeds, 'data', 'districts.json'), 'utf8')) as {
  status: Record<string, string>;
};
const pilotLgdCodes = Object.entries(districtConfig.status).filter(([, s]) => s === 'pilot').map(([c]) => c).sort();

/** District packs (districts/<key>/geography) carry their own LGD district code in mandals.csv. */
function districtPacks(): { key: string; lgd: string; mandals: number; villages: number }[] {
  const root = join(repoRoot, 'districts');
  return readdirSync(root).map((key) => {
    const mandals = csvRows(join(root, key, 'geography', 'mandals.csv')); // lgd_code,name,district_lgd_code,...
    const villages = csvRows(join(root, key, 'geography', 'villages.csv'));
    return { key, lgd: mandals[0]?.[2] ?? '', mandals: mandals.length, villages: villages.length };
  });
}

let db: PGlite;

beforeAll(async () => {
  db = await freshDatabase({ seed: true, cache: false });
}, 180_000);

afterAll(async () => {
  await db?.close();
});

const count = async (sql: string, params: unknown[] = []) =>
  Number((await db.query<{ n: number | string }>(sql, params)).rows[0]?.n ?? 0);

async function snapshotCounts() {
  const tables = ['core.modules', 'core.districts', 'core.delegation_policies', 'geo.geo_units', 'iam.permissions',
    'iam.roles', 'iam.role_permissions', 'audit.events',
    'config.indicators', 'proj.programmes', 'config.dashboards', 'config.dashboard_widgets', 'proj.aggregate_reports'];
  const out: Record<string, number> = {};
  for (const t of tables) out[t] = await count(`select count(*) as n from ${t}`);
  out['row_versions'] = await count('select sum(row_version) as n from geo.geo_units');
  out['figure_row_versions'] = await count('select sum(row_version) as n from proj.aggregate_reports');
  return out;
}

describe('seeds', () => {
  it('are idempotent: running them again changes no row and writes no audit event', async () => {
    const before = await snapshotCounts();
    await applyFiles(db, seedFiles());
    const after = await snapshotCounts();
    expect(after).toEqual(before);
  }, 120_000);

  it('leave planner statistics for the geography (without them the mandal list scans every unit per row)', async () => {
    const n = await count(`select count(*) as n from pg_stats where schemaname = 'geo' and tablename = 'geo_units' and attname in ('parent_id', 'district_id', 'level')`);
    expect(n).toBe(3);
  });

  it('register every LGD district with the configured pilots', async () => {
    expect(await count(`select count(*) as n from core.districts where source_system = 'lgd'`)).toBe(csvDistricts.length);
    const pilots = (await db.query<{ lgd_code: string }>(`select lgd_code from core.districts where status = 'pilot' order by lgd_code`)).rows;
    expect(pilots.map((p) => p.lgd_code)).toEqual(pilotLgdCodes);
  });

  it('load the statewide geography exactly as in the LGD CSVs', async () => {
    expect(await count(`select count(*) as n from geo.geo_units where level = 'district'`)).toBe(csvDistricts.length);
    expect(await count(`select count(*) as n from geo.geo_units where level = 'mandal'`)).toBe(csvMandals.length);
    expect(await count(`select count(*) as n from geo.geo_units where level = 'village'`)).toBe(csvVillages.length);
  });

  it('match the per-district counts of the LGD snapshot for every district', async () => {
    const expected = new Map<string, { m: number; v: number }>();
    for (const m of csvMandals) expected.set(m[2] as string, { m: (expected.get(m[2] as string)?.m ?? 0) + 1, v: 0 });
    const mandalDistrict = new Map(csvMandals.map((m) => [m[0] as string, m[2] as string]));
    for (const v of csvVillages) {
      const d = mandalDistrict.get(v[3] as string) as string;
      const e = expected.get(d) ?? { m: 0, v: 0 };
      expected.set(d, { ...e, v: e.v + 1 });
    }
    const actual = (await db.query<{ lgd_code: string; m: number; v: number }>(
      `select d.lgd_code, count(*) filter (where g.level = 'mandal')::int as m, count(*) filter (where g.level = 'village')::int as v
         from core.districts d join geo.geo_units g on g.district_id = d.id group by d.lgd_code`)).rows;
    for (const row of actual) expect({ m: row.m, v: row.v }, row.lgd_code).toEqual(expected.get(row.lgd_code));
  });

  it('pilot geography matches the district packs (districts/<key>/geography)', async () => {
    const packs = districtPacks();
    expect(packs.map((p) => p.lgd).sort()).toEqual(pilotLgdCodes);
    for (const pack of packs) {
      const m = await count(`select count(*) as n from geo.geo_units g join core.districts d on d.id = g.district_id
                              where d.lgd_code = $1 and g.level = 'mandal'`, [pack.lgd]);
      const v = await count(`select count(*) as n from geo.geo_units g join core.districts d on d.id = g.district_id
                              where d.lgd_code = $1 and g.level = 'village'`, [pack.lgd]);
      expect({ key: pack.key, mandals: m, villages: v }).toEqual({ key: pack.key, mandals: pack.mandals, villages: pack.villages });
      console.log(`pilot ${pack.key} (LGD ${pack.lgd}): ${m} mandals, ${v} villages`);
    }
  });
});

describe('generated database types', () => {
  it('packages/db/src/database.types.ts matches the migrated schema (no drift)', async () => {
    const generated = await generateTypes(db);
    expect(readFileSync(paths.dbTypes, 'utf8') === generated, 'database.types.ts drifted: run pnpm db:types').toBe(true);
  });
});
