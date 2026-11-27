import { readFileSync, readdirSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { EQUIPMENT_TYPES, NOT_WORKING_REASONS } from '@serp/db/chc';
import { FIXED_CHOICE, IMPORT_KIT_ERROR_CODES, ROW_ERROR_CODES, batchSchema, mappedHeader, templateColumnSchema } from '@serp/db/exchange';
import en from '../../../packages/i18n/messages/en.json';
import te from '../../../packages/i18n/messages/te.json';
import { templateSheets, toCsv } from '@/lib/exchange-file';
import { readMapping, rowErrorKey } from '@/lib/exchange-forms';

/**
 * Import templates for CHC, IFC, units, targets and figures (DATABASE_DESIGN §9.1.1): fixed values in the Map step, the
 * sample file's example row, error labels, and that the migrations' dictionaries and error codes match the vocabularies.
 */
const lookup = (catalogue: unknown, key: string) => key.split('.').reduce<unknown>((o, k) => (o as Record<string, unknown> | undefined)?.[k], catalogue);
const form = (entries: Record<string, string>) => {
  const fd = new FormData();
  for (const [k, v] of Object.entries(entries)) fd.set(k, v);
  return fd;
};
const dir = resolve(__dirname, '..', '..', '..', 'supabase', 'migrations');
const kitSql = readdirSync(dir).filter((f) => /^202611304\d{5}_/.test(f)).map((f) => readFileSync(join(dir, f), 'utf8')).join('\n');

/** The column dictionary of a template as the migration seeds it (the $cols$ … $cols$ literal after its code). */
function dictionary(code: string): { key: string; choices?: string[] }[] {
  const at = kitSql.indexOf(`('${code}',`);
  const start = kitSql.indexOf('$cols$', at) + '$cols$'.length;
  return JSON.parse(kitSql.slice(start, kitSql.indexOf('$cols$', start))) as { key: string; choices?: string[] }[];
}

describe('fixed values in the Map step', () => {
  const columns = [{ key: 'mandal', required: true }, { key: 'as_of', required: true }, { key: 'note', required: false }] as const;
  it('reads a header or a fixed value per column', () => {
    const r = readMapping(form({ 'map.mandal': 'Mandal', 'map.as_of': FIXED_CHOICE, 'fixed.as_of': ' 26/11/2026 ' }), columns, ['Mandal', 'Target']);
    expect(r).toEqual({ ok: true, mapping: { mandal: 'Mandal', as_of: { value: '26/11/2026' } } });
  });
  it('a fixed value satisfies a required column only when it is not empty', () => {
    const r = readMapping(form({ 'map.mandal': 'Mandal', 'map.as_of': FIXED_CHOICE, 'fixed.as_of': '   ' }), columns, ['Mandal']);
    expect(r).toEqual({ ok: false, errors: { as_of: 'exchange.importKit.validation.fixedRequired' } });
  });
  it('a fixed value has at most 1000 characters', () => {
    const r = readMapping(form({ 'map.mandal': FIXED_CHOICE, 'fixed.mandal': 'x'.repeat(1001), 'map.as_of': 'Date' }), columns, ['Date']);
    expect(r).toEqual({ ok: false, errors: { mandal: 'exchange.validation.tooLong' } });
  });
  it('a header is still used for one column only', () => {
    const r = readMapping(form({ 'map.mandal': 'Mandal', 'map.as_of': 'Mandal' }), columns, ['Mandal']);
    expect(r.ok).toBe(false);
  });
  it('batches accept both kinds of mapping values', () => {
    const shape = batchSchema.shape.mapping;
    expect(shape.parse({ mandal: 'Mandal', as_of: { value: '2026-11-26' } })).toEqual({ mandal: 'Mandal', as_of: { value: '2026-11-26' } });
    expect(mappedHeader('Mandal')).toBe('Mandal');
    expect(mappedHeader({ value: 'x' })).toBeNull();
    expect(mappedHeader(undefined)).toBeNull();
  });
});

describe('sample files', () => {
  const labels = { dataSheet: 'Data', columnsSheet: 'Columns', column: 'Column', required: 'Required', type: 'Type', help: 'Help', yes: 'Yes', no: 'No', example: 'Example' };
  it('a dictionary with examples gives the header and ONE example row', () => {
    const cols = templateColumnSchema.array().parse(dictionary('chc.centre'));
    const [data, dict] = templateSheets(cols, 'en', labels);
    expect(data!.rows).toHaveLength(2);
    expect(data!.rows[1]![0]).toMatch(/^EXAMPLE/);
    expect(dict!.rows[0]).toContain('Example');
  });
  it('a dictionary without examples gives the header only (institution templates)', () => {
    const cols = templateColumnSchema.array().parse([{ key: 'name_en', type: 'text', label_en: 'Name' }]);
    expect(templateSheets(cols, 'en', labels)[0]!.rows).toHaveLength(1);
  });
  it('the CSV sample is escaped against formula injection', () => {
    expect(toCsv([['=SUM(A1)', 'EXAMPLE']])).toContain("'=SUM(A1)");
  });
  it('every place, name and code example of the new templates is marked EXAMPLE (never real data)', () => {
    for (const code of ['chc.centre', 'chc.equipment', 'ifc.cluster', 'ifc.cluster_area', 'proj.target', 'proj.figure', 'proj.figure_pair']) {
      for (const c of dictionary(code) as { key: string; type?: string; example?: string }[]) {
        if (['mandal', 'village', 'name_en', 'centre_name', 'cluster_code', 'programme', 'indicator', 'managed_by_code', 'fpo_code'].includes(c.key)
            && c.example) expect(c.example, `${code}.${c.key}`).toMatch(/EXAMPLE/);
      }
    }
  });
  it('the DRDA template starts with the sheet layout', () => {
    expect(dictionary('proj.figure_pair').slice(0, 5).map((c) => c.key))
      .toEqual(['mandal', 'target_members', 'target_amount', 'achieved_members', 'achieved_amount']);
  });
});

describe('vocabularies and labels', () => {
  it('the equipment dictionary uses the CHC vocabularies', () => {
    const cols = dictionary('chc.equipment');
    expect(cols.find((c) => c.key === 'equipment_type')!.choices).toEqual([...EQUIPMENT_TYPES]);
    expect(cols.find((c) => c.key === 'not_working_reason')!.choices).toEqual([...NOT_WORKING_REASONS]);
  });
  it('every error code the new target functions raise has a label', () => {
    const raised = new Set([...kitSql.matchAll(/'code', (?:case when [^']*'[^']*' )?'([a-z_]+)'/g)].map((m) => m[1]!));
    for (const m of kitSql.matchAll(/when v_n = 0 then '([a-z_]+)' else '([a-z_]+)' end/g)) { raised.add(m[1]!); raised.add(m[2]!); }
    for (const m of kitSql.matchAll(/'(?:whole_number|percent_range|unit_mismatch)'/g)) raised.add(m[0].slice(1, -1));
    const known = new Set<string>([...ROW_ERROR_CODES, ...IMPORT_KIT_ERROR_CODES]);
    for (const code of raised) expect(known.has(code), code).toBe(true);
    expect(raised.size).toBeGreaterThan(30);
  });
  it('every kit error code has a te and en label', () => {
    for (const code of [...IMPORT_KIT_ERROR_CODES, 'other']) {
      expect(typeof lookup(en, `exchange.importKit.rowErrors.${code}`), code).toBe('string');
      expect(typeof lookup(te, `exchange.importKit.rowErrors.${code}`), code).toBe('string');
    }
  });
  it('error codes resolve to the right namespace', () => {
    expect(rowErrorKey('mandal_not_found')).toBe('rowErrors.mandal_not_found');
    expect(rowErrorKey('stage_order')).toBe('importKit.rowErrors.stage_order');
    expect(rowErrorKey('made_up')).toBe('importKit.rowErrors.other');
  });
});
