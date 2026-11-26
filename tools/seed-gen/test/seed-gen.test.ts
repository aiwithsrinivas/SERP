import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { parseCsv } from '../src/csv.ts';
import { districtCode, generateSeeds } from '../src/generate.ts';
import { inputPaths, loadInputs } from '../src/inputs.ts';
import { referenceRows } from '../src/programmes.ts';
import { chunk, sqlIdent, sqlJsonb, sqlLiteral, sqlRow, sqlString, sqlTextArray } from '../src/sql.ts';

describe('sql literal encoding', () => {
  it('doubles single quotes so input cannot end the literal', () => {
    expect(sqlString("O'Brien")).toBe("'O''Brien'");
    expect(sqlString("x'); drop table core.districts; --")).toBe("'x''); drop table core.districts; --'");
  });
  it('keeps backslashes literal (standard_conforming_strings = on)', () => {
    expect(sqlString('a\\b')).toBe("'a\\b'");
  });
  it('keeps Telugu text unchanged', () => {
    expect(sqlString('విజయనగరం')).toBe("'విజయనగరం'");
  });
  it('rejects NUL bytes and malformed Unicode', () => {
    expect(() => sqlString('a\u0000b')).toThrow(/NUL/);
    expect(() => sqlString('a\uD800b')).toThrow(/Unicode/);
  });
  it('encodes null, booleans, numbers, arrays and jsonb', () => {
    expect(sqlLiteral(null)).toBe('null');
    expect(sqlLiteral(undefined)).toBe('null');
    expect(sqlLiteral(true)).toBe('true');
    expect(sqlLiteral(42)).toBe('42');
    expect(() => sqlLiteral(Number.NaN)).toThrow();
    expect(sqlTextArray([])).toBe("'{}'::text[]");
    expect(sqlTextArray(['a', "b'c"])).toBe("array['a', 'b''c']::text[]");
    expect(sqlJsonb({ q: "it's" })).toBe(`'{"q":"it''s"}'::jsonb`);
    expect(sqlRow(['a', null, 1])).toBe("('a', null, 1)");
  });
  it('allows only plain identifiers', () => {
    expect(sqlIdent('geo_units')).toBe('geo_units');
    expect(() => sqlIdent('geo_units; drop')).toThrow();
  });
  it('chunks lists', () => {
    expect(chunk([1, 2, 3, 4, 5], 2)).toEqual([[1, 2], [3, 4], [5]]);
  });
});

describe('csv parser', () => {
  it('handles quotes, embedded commas, escaped quotes and CRLF', () => {
    const rows = parseCsv('﻿a,b\r\n"x, y","say ""hi"""\r\n1,\n');
    expect(rows).toEqual([{ a: 'x, y', b: 'say "hi"' }, { a: '1', b: '' }]);
  });
  it('rejects ragged rows and unterminated quotes', () => {
    expect(() => parseCsv('a,b\n1,2,3\n')).toThrow(/fields/);
    expect(() => parseCsv('a\n"open\n')).toThrow(/unterminated/);
  });
});

describe('district codes', () => {
  it('derives URL-safe codes from LGD names', () => {
    expect(districtCode('Y.S.R. Kadapa')).toBe('ysr-kadapa');
    expect(districtCode('Dr. B.R. Ambedkar Konaseema')).toBe('dr-br-ambedkar-konaseema');
    expect(districtCode('Sri Potti Sriramulu Nellore')).toBe('sri-potti-sriramulu-nellore');
  });
});

describe('generated seeds', () => {
  const inputs = loadInputs();
  const files = generateSeeds(inputs);

  it('the committed seed files match the generator (no drift)', () => {
    for (const file of files) {
      const path = join(inputPaths.seedDir, file.name);
      expect(existsSync(path), file.name).toBe(true);
      expect(readFileSync(path, 'utf8') === file.content, `${file.name} drifted: run pnpm db:seed:gen`).toBe(true);
    }
  });

  it('covers every LGD district, mandal and village of the snapshot', () => {
    const geo = files.find((f) => f.name.startsWith('20_'))?.content ?? '';
    expect(inputs.lgd.districts).toHaveLength(inputs.lgd.manifest.ap_counts.districts);
    expect(inputs.lgd.mandals).toHaveLength(inputs.lgd.manifest.ap_counts.subdistricts);
    expect(inputs.lgd.villages).toHaveLength(inputs.lgd.manifest.ap_counts.villages);
    expect((geo.match(/'village:' \|\| v\.lgd_code/g) ?? []).length).toBe(Math.ceil(inputs.lgd.villages.length / 1000));
    for (const v of inputs.lgd.villages.slice(0, 50)) expect(geo).toContain(`'v${v.village_code}'`);
  });

  it('every statement is idempotent (upsert or insert-if-missing)', () => {
    for (const file of files) {
      const inserts = (file.content.match(/^insert into /gm) ?? []).length;
      const conflicts = (file.content.match(/^on conflict /gm) ?? []).length;
      expect(conflicts, file.name).toBe(inserts);
    }
  });

  it('pilot status comes from configuration, not code', () => {
    const districts = files.find((f) => f.name.startsWith('10_'))?.content ?? '';
    const pilots = Object.entries(inputs.districtsConfig.status).filter(([, s]) => s === 'pilot').map(([code]) => code);
    for (const code of pilots) expect(districts).toMatch(new RegExp(`'${code}', 'pilot'`));
    expect((districts.match(/'pilot'/g) ?? []).length).toBe(pilots.length);
  });

  it('rejects inconsistent catalogue input', () => {
    const broken = structuredClone(inputs);
    broken.roles[0]?.permissions.push('nope.not.real');
    expect(() => generateSeeds(broken)).toThrow(/unknown permission/);
  });
});

describe('SERP reference figures (PD dashboard slice 1)', () => {
  const inputs = loadInputs();
  const lgd = new Set(inputs.lgd.districts.map((d) => d.district_code));
  const rows = referenceRows(inputs.programmes, lgd);
  it('load only the state view and the configured district columns (never an unidentified column)', () => {
    const scopes = new Set(rows.map((r) => r.lgd ?? 'state'));
    const configured = new Set(Object.values(inputs.programmes.reference.scopes).map((v) => v ?? 'state'));
    expect([...scopes].sort()).toEqual([...configured].sort());
    expect(rows.length).toBe(243);
  });
  it('give every figure a stable source id, a source system and a source note', () => {
    expect(new Set(rows.map((r) => `${r.sourceSystem}|${r.sourceRecordId}`)).size).toBe(rows.length);
    for (const r of rows) {
      expect(r.sourceRecordId).toMatch(/^[a-z_]+:(state|[0-9]+):[a-z0-9_.]+:[a-z0-9_.-]+:[a-z0-9_-]+$/);
      expect(['serp_pd_dashboard', 'serp_public_site']).toContain(r.sourceSystem);
      expect(r.noteEn).toMatch(/REFERENCE_DATA_SERP/);
    }
  });
  it('keep both values where SERP sources disagree, flagged', () => {
    const shg = rows.filter((r) => r.indicator === 'cbo.shg_count' && r.lgd === null);
    expect(shg.map((r) => r.sourceSystem).sort()).toEqual(['serp_pd_dashboard', 'serp_public_site']);
    expect(shg.every((r) => r.flag === 'sources_disagree')).toBe(true);
  });
  it('refuse a figure whose shape does not match its indicator', () => {
    const broken = structuredClone(inputs.programmes);
    (broken.reference.sections[0]!.rows[0] as Record<string, unknown>).state = [1, 2];
    expect(() => referenceRows(broken, lgd)).toThrow(/shape/);
  });
});
