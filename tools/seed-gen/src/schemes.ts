import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { z } from 'zod';
import type { ProgrammeInputs } from './programmes.ts';
import { sqlJsonb, sqlRow, sqlString } from './sql.ts';

/**
 * Scheme catalogue slice 1 (DATABASE_DESIGN §14.1.3): per programme category, the stage pipeline and the measure
 * indicator from SCHEME_CATALOGUE (supabase/seed/data/schemes.json). Written onto proj.programmes rows that are still
 * at the default (stages [] and no measure), so the file fills both a fresh database (after 30_programmes_reference.sql)
 * and one seeded before this slice, and never overwrites the Super Admin's edits. No programme, district or literal
 * fact is invented here: sector, beneficiary type, funding source and eligibility are not seeded (OPEN_DECISIONS #125).
 */

const word = z.string().regex(/^[a-z][a-z0-9_]*$/).max(40);
const category = z.string().regex(/^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$/);
const code = z.string().regex(/^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/);

export const SchemesFile = z.object({
  categories: z.array(z.object({
    category,
    source_ref: z.string().min(1).max(200),
    measure_indicator: code,
    stages: z.array(z.object({
      code: word,
      name_en: z.string().min(1).max(80),
      name_te: z.string().min(1).max(120).optional(),
      counts_as_achievement: z.boolean().optional(),
    }).strict()).min(1).max(20),
  })).min(1),
});

export type SchemeInputs = z.infer<typeof SchemesFile>['categories'];

export function loadSchemeInputs(catalogueDir: string): SchemeInputs {
  return SchemesFile.parse(JSON.parse(readFileSync(join(catalogueDir, 'schemes.json'), 'utf8'))).categories;
}

function validate(schemes: SchemeInputs, programmes: ProgrammeInputs): void {
  const categories = new Set(programmes.programmes.map((p) => p.category));
  const indicators = new Map(programmes.indicators.map((i) => [i.code, i]));
  const seen = new Set<string>();
  for (const c of schemes) {
    if (seen.has(c.category)) throw new Error(`schemes.json ${c.category}: duplicate category`);
    seen.add(c.category);
    if (!categories.has(c.category)) throw new Error(`schemes.json ${c.category}: no programme has this category`);
    const ind = indicators.get(c.measure_indicator);
    if (!ind) throw new Error(`schemes.json ${c.category}: unknown indicator ${c.measure_indicator}`);
    if (ind.dimension !== 'programme') throw new Error(`schemes.json ${c.category}: ${c.measure_indicator} is not broken down by programme`);
    const stageCodes = new Set<string>();
    for (const s of c.stages) {
      if (stageCodes.has(s.code)) throw new Error(`schemes.json ${c.category}: duplicate stage ${s.code}`);
      stageCodes.add(s.code);
    }
  }
}

export function schemesSeed(schemes: SchemeInputs, programmes: ProgrammeInputs): string {
  validate(schemes, programmes);
  const out: string[] = [
    '-- GENERATED FILE: do not edit by hand.',
    '-- Regenerate with `pnpm db:seed:gen` (tools/seed-gen). Re-running this seed is safe (idempotent).',
    `-- Scheme catalogue slice 1: stage pipelines and measure indicators for ${schemes.length} programme categories (DATABASE_DESIGN §14.1.3).`,
    '-- Source: supabase/seed/data/schemes.json (docs/SCHEME_CATALOGUE.md §4-6). Runs after 30_programmes_reference.sql.',
    'set standard_conforming_strings = on;',
    '',
    '-- Only programmes still at the default (no stages, no measure) are filled: the Super Admin owns the rows afterwards.',
    'update proj.programmes p',
    '   set stages = v.stages, measure_indicator_code = v.measure_indicator_code',
    '  from (values',
    schemes.map((c) => `    (${[sqlString(c.category), sqlJsonb(c.stages), sqlString(c.measure_indicator)].join(', ')})`).join(',\n'),
    '  ) as v(category_code, stages, measure_indicator_code)',
    ' where p.category_code = v.category_code',
    "   and p.stages = '[]'::jsonb",
    '   and p.measure_indicator_code is null',
    '   and p.deleted_at is null;',
    '',
    'do $$',
    'begin',
    `  if exists (select 1 from (values ${schemes.map((c) => sqlRow([c.measure_indicator])).join(', ')}) as v(code)`,
    '              where not exists (select 1 from config.indicators i where i.code = v.code)) then',
    "    raise exception 'seed: a measure indicator of schemes.json is missing from config.indicators';",
    '  end if;',
    'end $$;',
    '',
  ];
  return out.join('\n');
}
