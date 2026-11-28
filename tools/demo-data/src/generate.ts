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

const ScopeFile = z.object({ limited: z.array(z.string().regex(/^[0-9]+$/)) });

/** LGD codes that get the limited demo scope (tools/demo-data/scope.json): real data is loaded there. */
export function limitedDistricts(): Set<string> {
  return new Set(ScopeFile.parse(JSON.parse(readFileSync(join(here, '..', 'scope.json'), 'utf8'))).limited);
}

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

export function generateDemo(lgdCodes: readonly string[] = demoDistricts(), limited: ReadonlySet<string> = limitedDistricts()): DemoPack {
  const counts: Record<string, DistrictCounts> = {};
  const blocks = lgdCodes.map((lgd) => {
    const r = districtBlock(lgd, !limited.has(lgd));
    counts[lgd] = r.counts;
    return r.sql;
  });
  const summary = lgdCodes.map((lgd) => `--   LGD ${lgd} (${limited.has(lgd) ? 'limited' : 'full'} scope): ${Object.entries(counts[lgd]!).map(([k, v]) => `${k} ${v}`).join(', ')}`).join('\n');
  const load = `-- GENERATED FILE: do not edit by hand. Regenerate with \`pnpm demo:gen\` (tools/demo-data).
-- DEMO DATA PACK — load. SAMPLE DATA FOR DEMONSTRATION ONLY: not official data (CLAUDE.md principle 7). Every row has
-- source_system = 'demo', source_record_id = 'demo:<lgd>:<key>' and a name that says "Demo" / "(sample)". No person
-- names, phone numbers, Aadhaar or bank account numbers. Remove everything with supabase/demo/remove.sql.
-- Districts: the LGD codes of supabase/seed/data/districts.json public_site, looked up in core.districts at run time;
-- geography is read from geo.geo_units (no district or mandal name in this file). Dates are relative to the day of loading.
-- Run as the database owner in ONE transaction (node tools/demo-data/apply.mjs --load does). Idempotent: a second run
-- writes nothing. Triggers stay on: with no session user the guards treat these writes as system writes.
-- No buyer lot is published unless serp.demo_with_public = 'on' (apply.mjs --load --with-public): then one sample lot
-- per district, titled "Sample lot (demo)", appears on the public "For buyers" page, and (full scope only) two
-- "Demo product — … (sample)" products appear on the public products page.
-- Scope per district: tools/demo-data/scope.json. Limited = only VOs/SHGs, projects, women entrepreneurs, market, the demo
-- batches and the Wave 3 working records (tasks, field visits and reports, sync log; real data is loaded there); full =
-- every module, products included. No district gets demo dashboard figures.
-- Demo TASKS and PROJECTS name no person (owner decision 28-Nov-2026): no project assignment (a reload removes the earlier
-- pack's), task owners = permission groups, no watcher, escalations without a
-- target, record_status inactive so the daily job ignores them. serp.demo_assign_staff = on (local stack
-- SERP_LOCAL_DEMO_ASSIGN=1 and the tests only; apply.mjs has no such option) gives them person owners instead.
-- Field reporters, visitors and phones are users who already hold a role in the district, found by permission; nobody is
-- created, and the loader never acts as a person (reviews are system steps). Without them field reports and sync rows
-- are skipped (a notice says so).
-- Rows written per district (upper bound; parts that need configuration are skipped when it is missing):
${summary}
set standard_conforming_strings = on;

${commoditiesBlock()}
${blocks.join('\n')}`;
  return { files: [{ name: 'load.sql', content: load }, { name: 'remove.sql', content: removeSql() }], counts };
}
