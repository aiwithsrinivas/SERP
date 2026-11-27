import { readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { z } from 'zod';
import { commoditiesBlock, districtBlock, type DistrictCounts } from './load.ts';
import { removeSql } from './remove.ts';

const here = dirname(fileURLToPath(import.meta.url));
export const repoRoot = resolve(here, '..', '..', '..');
export const demoDir = join(repoRoot, 'supabase', 'demo');

/** Districts come from configuration: the LGD codes whose public site is switched on (districts.json public_site). */
const DistrictsFile = z.object({ public_site: z.array(z.string().regex(/^[0-9]+$/)).min(1) });

export function demoDistricts(): string[] {
  const file = DistrictsFile.parse(JSON.parse(readFileSync(join(repoRoot, 'supabase', 'seed', 'data', 'districts.json'), 'utf8')));
  return [...new Set(file.public_site)].sort();
}

export interface DemoFile {
  name: string;
  content: string;
}

export interface DemoPack {
  files: DemoFile[];
  counts: Record<string, DistrictCounts>;
}

export function generateDemo(lgdCodes: readonly string[] = demoDistricts()): DemoPack {
  const counts: Record<string, DistrictCounts> = {};
  const blocks = lgdCodes.map((lgd) => {
    const r = districtBlock(lgd);
    counts[lgd] = r.counts;
    return r.sql;
  });
  const summary = lgdCodes.map((lgd) => `--   LGD ${lgd}: ${Object.entries(counts[lgd]!).map(([k, v]) => `${k} ${v}`).join(', ')}`).join('\n');
  const load = `-- GENERATED FILE: do not edit by hand. Regenerate with \`pnpm demo:gen\` (tools/demo-data).
-- DEMO DATA PACK — load. SAMPLE DATA FOR DEMONSTRATION ONLY: not official data (CLAUDE.md principle 7). Every row has
-- source_system = 'demo', source_record_id = 'demo:<lgd>:<key>' and a name that says "Demo" / "(sample)". No person
-- names, phone numbers, Aadhaar or bank account numbers. Remove everything with supabase/demo/remove.sql.
-- Districts: the LGD codes of supabase/seed/data/districts.json public_site, looked up in core.districts at run time;
-- geography is read from geo.geo_units (no district or mandal name in this file). Dates are relative to the day of loading.
-- Run as the database owner in ONE transaction (node tools/demo-data/apply.mjs --load does). Idempotent: a second run
-- writes nothing. Triggers stay on: with no session user the guards treat these writes as system writes.
-- No buyer lot is published unless serp.demo_with_public = 'on' (apply.mjs --load --with-public): then one sample lot
-- per district, titled "Sample lot (demo)", appears on the public "For buyers" page.
-- Rows written per district (upper bound; parts that need configuration are skipped when it is missing):
${summary}
set standard_conforming_strings = on;

${commoditiesBlock()}
${blocks.join('\n')}`;
  return { files: [{ name: 'load.sql', content: load }, { name: 'remove.sql', content: removeSql() }], counts };
}
