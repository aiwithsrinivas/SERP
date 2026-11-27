import { strToU8, unzipSync, zipSync } from 'fflate';
import { UPLOAD_CEILING, type TemplateColumn } from '@serp/db/exchange';

/**
 * Data Exchange file logic (DATABASE_DESIGN §9.1), pure and unit-tested (test/exchange-file.test.ts): reading CSV text,
 * turning spreadsheet cells into text, finding the header row, suggesting a column mapping, the zip-bomb guard for xlsx,
 * and writing template and problem files with every cell escaped against formula injection (CLAUDE.md coding standards).
 * Validation of the VALUES and matching against the registry happen in the database (exchange.apply_mapping and the
 * template's stage function), so a direct call of the RPC cannot skip them.
 */

export class FileProblem extends Error {
  constructor(public readonly code: 'empty' | 'too_large' | 'encoding' | 'unreadable' | 'no_header' | 'duplicate_header'
    | 'too_many_columns' | 'too_many_rows' | 'cell_too_long' | 'no_rows' | 'kind', message?: string) {
    super(message ?? code);
    this.name = 'FileProblem';
  }
}

/** Decodes CSV bytes as UTF-8 (with or without BOM); anything else is refused so Telugu text is never garbled. */
export function decodeText(bytes: Uint8Array): string {
  try {
    const text = new TextDecoder('utf-8', { fatal: true }).decode(bytes);
    return text.charCodeAt(0) === 0xfeff ? text.slice(1) : text;
  } catch {
    throw new FileProblem('encoding');
  }
}

/** RFC 4180 CSV (quotes, doubled quotes, line breaks inside quotes); the delimiter (comma, semicolon or tab) is taken from the first line. */
export function parseCsv(text: string): string[][] {
  const firstLine = text.split(/\r?\n/, 1)[0] ?? '';
  const delimiter = [',', ';', '\t'].map((d) => ({ d, n: firstLine.split(d).length })).sort((a, b) => b.n - a.n)[0]!.d;
  const rows: string[][] = [];
  let row: string[] = [];
  let cell = '';
  let quoted = false;
  for (let i = 0; i < text.length; i += 1) {
    const ch = text[i]!;
    if (quoted) {
      if (ch === '"') {
        if (text[i + 1] === '"') { cell += '"'; i += 1; } else quoted = false;
      } else cell += ch;
    } else if (ch === '"' && cell === '') {
      quoted = true;
    } else if (ch === delimiter) {
      row.push(cell); cell = '';
    } else if (ch === '\n' || ch === '\r') {
      if (ch === '\r' && text[i + 1] === '\n') i += 1;
      row.push(cell); rows.push(row); row = []; cell = '';
    } else cell += ch;
  }
  if (cell !== '' || row.length > 0) { row.push(cell); rows.push(row); }
  return rows;
}

const pad = (n: number) => String(n).padStart(2, '0');

/** One spreadsheet cell as text: dates as YYYY-MM-DD, numbers without exponent, booleans as true/false, control characters removed. */
export function cellText(value: unknown): string {
  if (value === null || value === undefined) return '';
  if (value instanceof Date) {
    if (Number.isNaN(value.getTime())) return '';
    return `${value.getUTCFullYear()}-${pad(value.getUTCMonth() + 1)}-${pad(value.getUTCDate())}`;
  }
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) return '';
    if (Number.isInteger(value)) return Number.isSafeInteger(value) ? String(value) : BigInt(value).toString();
    return String(Number(value.toPrecision(15)));
  }
  if (typeof value === 'boolean') return value ? 'true' : 'false';
  return String(value).replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/g, '').replace(/[\r\n\t]+/g, ' ').trim();
}

export interface Table {
  headers: string[];
  rows: string[][];
}

/**
 * The first non-empty row is the header; fully empty rows and trailing empty columns are dropped; every row is cut to the
 * header length. Limits (columns, rows, cell length) are checked here and again in the database.
 */
export function toTable(raw: readonly (readonly unknown[])[], limits: { rows: number } = { rows: UPLOAD_CEILING.rows }): Table {
  const text = raw.map((r) => r.map(cellText));
  const nonEmpty = text.filter((r) => r.some((c) => c !== ''));
  const head = nonEmpty[0];
  if (!head) throw new FileProblem('no_header');
  let width = head.length;
  while (width > 0 && head[width - 1] === '') width -= 1;
  const headers = head.slice(0, width);
  if (headers.length === 0) throw new FileProblem('no_header');
  if (headers.length > UPLOAD_CEILING.columns) throw new FileProblem('too_many_columns');
  if (headers.some((h) => h === '')) throw new FileProblem('no_header');
  const seen = new Set<string>();
  for (const h of headers) {
    const k = h.trim().toLowerCase();
    if (seen.has(k)) throw new FileProblem('duplicate_header', h);
    seen.add(k);
  }
  const rows = nonEmpty.slice(1).map((r) => r.slice(0, headers.length));
  if (rows.length === 0) throw new FileProblem('no_rows');
  if (rows.length > Math.min(limits.rows, UPLOAD_CEILING.rows)) throw new FileProblem('too_many_rows');
  if (rows.some((r) => r.some((c) => c.length > UPLOAD_CEILING.cell)) || headers.some((h) => h.length > 200)) {
    throw new FileProblem('cell_too_long');
  }
  return { headers, rows };
}

/**
 * Zip-bomb guard for xlsx: the uncompressed size of all entries must stay under the ceiling (nothing is extracted here,
 * only the central directory is read).
 */
export function assertXlsxSize(bytes: Uint8Array, limit = UPLOAD_CEILING.unzipped): void {
  let total = 0;
  try {
    unzipSync(bytes, {
      filter: (f) => {
        total += f.originalSize;
        return false;
      },
    });
  } catch {
    throw new FileProblem('unreadable');
  }
  if (total === 0) throw new FileProblem('unreadable');
  if (total > limit) throw new FileProblem('too_large');
}

/** File kind from the name (only xlsx and csv are accepted). */
export function fileKind(name: string): 'xlsx' | 'csv' | null {
  const n = name.toLowerCase();
  if (n.endsWith('.xlsx')) return 'xlsx';
  if (n.endsWith('.csv')) return 'csv';
  return null;
}

/** Matching key of a name, the same rule as exchange.norm_name in the database (case, spaces and punctuation ignored). */
export function normName(value: string | null | undefined): string {
  return (value ?? '').toLowerCase().replace(/[\s.,;:'"`()[\]{}/\\_&+-]+/g, '');
}

/**
 * Suggested mapping (template column key -> file header): a header is suggested when it equals, ignoring case, spaces and
 * punctuation, the column key, its English or Telugu label or one of its aliases. Each header is used once; columns
 * without a match stay unmapped for the user to choose.
 */
export function suggestMapping(columns: readonly Pick<TemplateColumn, 'key' | 'label_en' | 'label_te' | 'aliases'>[],
                               headers: readonly string[]): Record<string, string> {
  const out: Record<string, string> = {};
  const used = new Set<string>();
  const byKey = new Map(headers.map((h) => [normName(h), h] as const));
  for (const col of columns) {
    const names = [col.key, col.label_en, col.label_te ?? '', ...col.aliases].map(normName).filter(Boolean);
    for (const n of names) {
      const h = byKey.get(n);
      if (h && !used.has(h)) {
        out[col.key] = h;
        used.add(h);
        break;
      }
    }
  }
  return out;
}

/** Cell text that a spreadsheet will never run as a formula (OWASP CSV injection): a leading = + - @ tab or CR gets a quote. */
export function escapeCell(value: string | number | null | undefined): string {
  const s = value === null || value === undefined ? '' : String(value);
  return /^[=+\-@\t\r]/.test(s) ? `'${s}` : s;
}

/** CSV with a UTF-8 BOM (so spreadsheet programs read Telugu correctly); every cell escaped and quoted when needed. */
export function toCsv(rows: readonly (readonly (string | number | null | undefined)[])[]): string {
  const quote = (v: string) => (/[",\r\n;\t]/.test(v) ? `"${v.replace(/"/g, '""')}"` : v);
  return `﻿${rows.map((r) => r.map((c) => quote(escapeCell(c))).join(',')).join('\r\n')}\r\n`;
}

const xml = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

function columnName(i: number): string {
  let n = i + 1;
  let s = '';
  while (n > 0) {
    const m = (n - 1) % 26;
    s = String.fromCharCode(65 + m) + s;
    n = Math.floor((n - 1) / 26);
  }
  return s;
}

function sheetXml(rows: readonly (readonly string[])[]): string {
  const body = rows.map((r, ri) => `<row r="${ri + 1}">${r.map((c, ci) =>
    `<c r="${columnName(ci)}${ri + 1}" t="inlineStr"${ri === 0 ? ' s="1"' : ''}><is><t xml:space="preserve">${xml(escapeCell(c))}</t></is></c>`).join('')}</row>`).join('');
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>${body}</sheetData></worksheet>`;
}

/**
 * A minimal xlsx workbook (text cells only, bold first row) built with fflate: used for template downloads. No macros, no
 * formulas; every value is written as an inline string and escaped like CSV cells.
 */
export function buildXlsx(sheets: readonly { name: string; rows: readonly (readonly string[])[] }[]): Uint8Array {
  const safeName = (n: string) => n.replace(/[\\/?*[\]:]/g, ' ').slice(0, 31) || 'Sheet';
  const files: Record<string, Uint8Array> = {
    '[Content_Types].xml': strToU8(`<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>${sheets.map((_, i) => `<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>`).join('')}</Types>`),
    '_rels/.rels': strToU8('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>'),
    'xl/workbook.xml': strToU8(`<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>${sheets.map((s, i) => `<sheet name="${xml(safeName(s.name))}" sheetId="${i + 1}" r:id="rId${i + 1}"/>`).join('')}</sheets></workbook>`),
    'xl/_rels/workbook.xml.rels': strToU8(`<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">${sheets.map((_, i) => `<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>`).join('')}<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>`),
    'xl/styles.xml': strToU8('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts><fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills><borders count="1"><border/></borders><cellStyleXfs count="1"><xf/></cellStyleXfs><cellXfs count="2"><xf fontId="0"/><xf fontId="1" applyFont="1"/></cellXfs></styleSheet>'),
  };
  sheets.forEach((s, i) => { files[`xl/worksheets/sheet${i + 1}.xml`] = strToU8(sheetXml(s.rows)); });
  return zipSync(files, { level: 6, mtime: new Date('2026-01-01T00:00:00Z') });
}

/**
 * The template's file rows: the header row (labels in the chosen language) and, when the dictionary has examples, ONE
 * example row (synthetic values marked EXAMPLE, never real data; an example place or code is never found, so a row left in
 * the file cannot be committed); on a second sheet the column dictionary (with the example values when given).
 */
export function templateSheets(columns: readonly TemplateColumn[], locale: 'te' | 'en', labels: {
  dataSheet: string; columnsSheet: string; column: string; required: string; type: string; help: string; yes: string; no: string;
  example?: string;
}): { name: string; rows: string[][] }[] {
  const label = (c: TemplateColumn) => (locale === 'te' && c.label_te) || c.label_en;
  const help = (c: TemplateColumn) => (locale === 'te' && c.help_te) || c.help_en || '';
  const withExample = columns.some((c) => (c.example ?? '') !== '');
  const dictionaryHead = [labels.column, labels.required, labels.type, labels.help, ...(withExample ? [labels.example ?? 'Example'] : [])];
  return [
    { name: labels.dataSheet, rows: [columns.map(label), ...(withExample ? [columns.map((c) => c.example ?? '')] : [])] },
    {
      name: labels.columnsSheet,
      rows: [dictionaryHead,
        ...columns.map((c) => [label(c), c.required ? labels.yes : labels.no, c.type,
          [help(c), c.choices.length ? c.choices.join(', ') : ''].filter(Boolean).join(' '), ...(withExample ? [c.example ?? ''] : [])])],
    },
  ];
}
