import { readFileSync, readdirSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { strToU8, zipSync } from 'fflate';
import readXlsxFile from 'read-excel-file/universal';
import { describe, expect, it } from 'vitest';
import { ROW_ERROR_CODES, UPLOAD_CEILING, actionCounts, portalRpc, resultCounts, templateColumnSchema } from '@serp/db';
import en from '../../../packages/i18n/messages/en.json';
import te from '../../../packages/i18n/messages/te.json';
import {
  FileProblem, assertXlsxSize, buildXlsx, cellText, decodeText, escapeCell, fileKind, normName, parseCsv, suggestMapping, templateSheets,
  toCsv, toTable,
} from '@/lib/exchange-file';
import { errorParam, exchangeErrorKey, readMapping, rowFilter } from '@/lib/exchange-forms';
import { currentStep, formatBytes, rowsToWrite } from '@/lib/exchange-view';
import { safeFileName } from '@/server/exchange-upload';

/** Data Exchange file logic: parser, cell normalisation, header detection, mapping suggestions, guards and writers. */
const lookup = (catalogue: unknown, key: string) => key.split('.').reduce<unknown>((o, k) => (o as Record<string, unknown> | undefined)?.[k], catalogue);
const problem = (fn: () => unknown) => {
  try {
    fn();
  } catch (e) {
    return e instanceof FileProblem ? e.code : 'other';
  }
  return null;
};

const columns = [
  { key: 'official_code', type: 'code', label_en: 'Official code', label_te: 'అధికారిక కోడ్', aliases: ['code', 'SHG code', 'serp code'] },
  { key: 'name_en', type: 'text', label_en: 'Name (English)', label_te: 'పేరు (ఇంగ్లీష్)', aliases: ['name', 'SHG name'], required: true },
  { key: 'mandal', type: 'geo_mandal', label_en: 'Mandal', label_te: 'మండలం', aliases: ['mandal name'], required: true },
  { key: 'members_count', type: 'integer', label_en: 'Members (count)', label_te: 'సభ్యుల సంఖ్య', aliases: ['no of members', 'members'] },
].map((c) => templateColumnSchema.parse(c));

describe('CSV and text', () => {
  it('reads quoted cells, doubled quotes, line breaks inside quotes and CRLF', () => {
    expect(parseCsv('a,b\r\n"x, y","say ""hi"""\r\n"two\nlines",3')).toEqual([['a', 'b'], ['x, y', 'say "hi"'], ['two\nlines', '3']]);
  });
  it('detects semicolon and tab delimiters from the header line', () => {
    expect(parseCsv('a;b;c\n1;2;3')).toEqual([['a', 'b', 'c'], ['1', '2', '3']]);
    expect(parseCsv('a\tb\n1\t2')).toEqual([['a', 'b'], ['1', '2']]);
  });
  it('decodes UTF-8 with or without BOM (Telugu kept) and refuses other encodings', () => {
    expect(decodeText(new TextEncoder().encode('\ufeffపేరు,a'))).toBe('పేరు,a');
    expect(decodeText(new TextEncoder().encode('plain'))).toBe('plain');
    expect(problem(() => decodeText(new Uint8Array([0xff, 0xfe, 0x41, 0x00])))).toBe('encoding');
  });
  it('turns cells into text: dates as ISO, numbers without exponent, control characters removed', () => {
    expect(cellText(new Date(Date.UTC(2020, 1, 5)))).toBe('2020-02-05');
    expect(cellText(12)).toBe('12');
    expect(cellText(1e21)).toBe('1000000000000000000000');
    expect(cellText(0.1 + 0.2)).toBe('0.3');
    expect(cellText(true)).toBe('true');
    expect(cellText(null)).toBe('');
    expect(cellText(' a\u0007b\tc ')).toBe('ab c');
  });
  it('knows the accepted file kinds and strips paths from file names', () => {
    expect(fileKind('Register.XLSX')).toBe('xlsx');
    expect(fileKind('a.csv')).toBe('csv');
    expect(fileKind('a.xls')).toBeNull();
    expect(safeFileName('C:\\Users\\x\\SHG list.xlsx')).toBe('SHG list.xlsx');
    expect(safeFileName('../../etc/passwd')).toBe('passwd');
  });
});

describe('header row and limits', () => {
  it('takes the first non-empty row as header and drops empty rows and trailing empty columns', () => {
    const t = toTable([[], ['Code', 'Name', ''], ['1', 'A', ''], ['', '', ''], ['2', 'B', 'x']]);
    expect(t.headers).toEqual(['Code', 'Name']);
    expect(t.rows).toEqual([['1', 'A'], ['2', 'B']]);
  });
  it('refuses duplicate or empty headers, no rows, too many rows, long cells', () => {
    expect(problem(() => toTable([['A', 'a'], ['1', '2']]))).toBe('duplicate_header');
    expect(problem(() => toTable([['A', '', 'C'], ['1', '2', '3']]))).toBe('no_header');
    expect(problem(() => toTable([['A']]))).toBe('no_rows');
    expect(problem(() => toTable([[]]))).toBe('no_header');
    expect(problem(() => toTable([['A'], ['1'], ['2']], { rows: 1 }))).toBe('too_many_rows');
    expect(problem(() => toTable([['A'], ['x'.repeat(UPLOAD_CEILING.cell + 1)]]))).toBe('cell_too_long');
    expect(problem(() => toTable([Array.from({ length: 101 }, (_, i) => `c${i}`), ['1']]))).toBe('too_many_columns');
  });
});

describe('mapping suggestions (column matcher)', () => {
  it('pairs headers with columns by key, label (te or en) or alias, ignoring case, spaces and punctuation', () => {
    expect(suggestMapping(columns, ['S.H.G. Code', 'SHG Name', 'మండలం', 'No. of members', 'Remarks'])).toEqual({
      official_code: 'S.H.G. Code', name_en: 'SHG Name', mandal: 'మండలం', members_count: 'No. of members',
    });
  });
  it('uses each header once and leaves unknown columns unmapped', () => {
    expect(suggestMapping(columns, ['name', 'Name (English)'])).toEqual({ name_en: 'Name (English)' });
    expect(suggestMapping([...columns, { ...columns[1]!, key: 'name_again' }], ['Name'])).toEqual({ name_en: 'Name' });
    expect(suggestMapping(columns, ['Something else'])).toEqual({});
  });
  it('normalises names the same way as exchange.norm_name in the database (pgTAP 141 uses the same vectors)', () => {
    expect(normName('Sri Lakshmi S.H.G.')).toBe(normName('  sri  lakshmi shg'));
    expect(normName('శ్రీ లక్ష్మి')).toBe('శ్రీలక్ష్మి');
    expect(normName('Twin  group.')).toBe('twingroup');
    expect(normName(null)).toBe('');
  });
  it('reads the chosen mapping: required columns, unknown headers, a header used twice', () => {
    const fd = (o: Record<string, string>) => { const f = new FormData(); for (const [k, v] of Object.entries(o)) f.set(k, v); return f; };
    const headers = ['Code', 'Name', 'Mandal'];
    expect(readMapping(fd({ 'map.name_en': 'Name', 'map.mandal': 'Mandal', 'map.official_code': '' }), columns, headers))
      .toEqual({ ok: true, mapping: { name_en: 'Name', mandal: 'Mandal' } });
    expect(readMapping(fd({ 'map.name_en': 'Name' }), columns, headers)).toEqual({ ok: false, errors: { mandal: 'exchange.validation.requiredColumn' } });
    expect(readMapping(fd({ 'map.name_en': 'Nope', 'map.mandal': 'Mandal' }), columns, headers))
      .toEqual({ ok: false, errors: { name_en: 'exchange.validation.unknownHeader' } });
    expect(readMapping(fd({ 'map.name_en': 'Name', 'map.mandal': 'Name' }), columns, headers))
      .toEqual({ ok: false, errors: { mandal: 'exchange.validation.headerTwice' } });
  });
});

describe('formula injection and file writers', () => {
  it('escapes cells a spreadsheet would run as a formula', () => {
    for (const v of ['=1+1', '+91', '-2', '@SUM(A1)', '\tx', '\rx']) expect(escapeCell(v).startsWith("'")).toBe(true);
    expect(escapeCell('Sri Lakshmi')).toBe('Sri Lakshmi');
    expect(escapeCell(12)).toBe('12');
  });
  it('writes CSV with a BOM, quoting and escaping', () => {
    expect(toCsv([['a', 'b,c'], ['=cmd|calc', 'say "x"']])).toBe('\ufeffa,"b,c"\r\n\'=cmd|calc,"say ""x"""\r\n');
  });
  it('writes an xlsx that reads back as the same text cells (Telugu kept, formulas never evaluated)', async () => {
    const bytes = buildXlsx([{ name: 'Data', rows: [['Code', 'పేరు'], ['=1+1', 'శ్రీ లక్ష్మి'], ['007', '<b>&']] }, { name: 'Columns', rows: [['x']] }]);
    expect(() => assertXlsxSize(bytes)).not.toThrow();
    const sheets = await readXlsxFile<string>(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer, { parseNumber: (s) => s });
    expect(sheets.map((s) => s.sheet)).toEqual(['Data', 'Columns']);
    expect(sheets[0]!.data).toEqual([['Code', 'పేరు'], ["'=1+1", 'శ్రీ లక్ష్మి'], ['007', '<b>&']]);
  });
  it('builds the template sheets from the column dictionary in the chosen language', () => {
    const labels = { dataSheet: 'Data', columnsSheet: 'Columns', column: 'Column', required: 'Required', type: 'Type', help: 'Help', yes: 'Yes', no: 'No' };
    const [data, dict] = templateSheets(columns, 'te', labels);
    expect(data!.rows).toEqual([['అధికారిక కోడ్', 'పేరు (ఇంగ్లీష్)', 'మండలం', 'సభ్యుల సంఖ్య']]);
    expect(dict!.rows[2]).toEqual(['పేరు (ఇంగ్లీష్)', 'Yes', 'text', '']);
  });
  it('the zip-bomb guard refuses an xlsx whose content is too large uncompressed, and anything that is not a zip', () => {
    const big = zipSync({ 'xl/worksheets/sheet1.xml': new Uint8Array(200_000) });
    expect(problem(() => assertXlsxSize(big, 100_000))).toBe('too_large');
    expect(problem(() => assertXlsxSize(strToU8('not a zip')))).toBe('unreadable');
  });
});

describe('batch screens', () => {
  it('maps database refusals to messages, never SQL text', () => {
    expect(exchangeErrorKey('42501', 'exchange: a batch that writes more than 200 rows must be committed by someone other than the uploader')).toBe('exchange.errors.second_person');
    expect(exchangeErrorKey('42501', 'whatever')).toBe('exchange.errors.forbidden');
    expect(exchangeErrorKey('40001')).toBe('exchange.errors.stale');
    expect(exchangeErrorKey('55000')).toBe('exchange.errors.touched');
    expect(exchangeErrorKey('22023', 'exchange: decide every conflict before committing')).toBe('exchange.errors.undecided');
    expect(exchangeErrorKey('22023', 'exchange: the file has more than 5000 data rows')).toBe('exchange.errors.too_many_rows');
    expect(exchangeErrorKey('XX000')).toBe('exchange.errors.unavailable');
    expect(errorParam('touched')).toBe('exchange.errors.touched');
    expect(errorParam('<script>')).toBeNull();
  });
  it('reads the row filter, steps, sizes and counts', () => {
    expect(rowFilter('conflict')).toBe('conflict');
    expect(rowFilter('undecided')).toBe('undecided');
    expect(rowFilter('drop table')).toBeNull();
    expect(currentStep('uploaded')).toBe('map');
    expect(currentStep('validated')).toBe('review');
    expect(currentStep('committed')).toBe('commit');
    expect(formatBytes(2048, 'en')).toBe('2 KB');
    expect(formatBytes(5 * 1024 * 1024, 'en')).toBe('5 MB');
    expect(rowsToWrite({ insert: 2, update: 3, conflict: 4 }, { update: 1, insert: 1 })).toBe(7);
    expect(actionCounts({ insert: 2, error: '3' })).toEqual({ insert: 2, update: 0, unchanged: 0, conflict: 0, error: 3 });
    expect(resultCounts({ result: { inserted: 1, updated: 2, skipped: 3 } })).toEqual({ inserted: 1, updated: 2, skipped: 3 });
    expect(resultCounts({})).toBeNull();
  });
  it('every row error code, status and step has a te and en label', () => {
    const keys = [...ROW_ERROR_CODES.map((c) => `exchange.rowErrors.${c}`),
      ...['uploaded', 'validated', 'committed', 'rolled_back', 'discarded'].map((s) => `exchange.status.${s}`),
      ...['upload', 'map', 'validate', 'review', 'commit'].map((s) => `exchange.steps.${s}`)];
    for (const key of keys) {
      expect(typeof lookup(en, key), key).toBe('string');
      expect(typeof lookup(te, key), key).toBe('string');
    }
  });
});

describe('RPC catalogue matches the migrations', () => {
  const dir = resolve(__dirname, '..', '..', '..', 'supabase', 'migrations');
  const sql = readdirSync(dir).filter((f) => f.startsWith('20261127')).map((f) => readFileSync(join(dir, f), 'utf8')).join('\n');
  const signature = (name: string) => {
    const m = new RegExp(`create function portal\\.${name}\\(([^)]*)\\)`, 'm').exec(sql);
    return m ? m[1]!.split(',').map((a) => a.trim().split(/\s+/)[0]!).filter(Boolean) : null;
  };
  it('every inst_* and exchange_* entry has the same argument names as its SQL function', () => {
    const names = Object.keys(portalRpc).filter((n) => n.startsWith('inst_') || n.startsWith('exchange_'));
    expect(names.length).toBe(23); // + inst_link_options (20261127400100)
    for (const n of names) expect(signature(n), n).toEqual([...portalRpc[n as keyof typeof portalRpc].args]);
  });
});
