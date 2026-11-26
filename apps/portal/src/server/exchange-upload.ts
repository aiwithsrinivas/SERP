import 'server-only';
import { createHash } from 'node:crypto';
import readXlsxFile from 'read-excel-file/universal';
import { UPLOAD_CEILING } from '@serp/db/exchange';
import { assertXlsxSize, decodeText, FileProblem, fileKind, parseCsv, toTable, type Table } from '@/lib/exchange-file';

/**
 * Server-side reading of an uploaded import file (DATABASE_DESIGN §9.1): size and kind checked first, the xlsx zip-bomb
 * guard, then the FIRST worksheet (read-excel-file, MIT; numbers kept as their cell text) or UTF-8 CSV. The result is plain
 * text cells; the database maps, validates and matches them.
 */
export interface ParsedUpload extends Table {
  kind: 'xlsx' | 'csv';
  sha256: string;
  bytes: number;
  sheetName: string | null;
  fileName: string;
}

export function safeFileName(name: string): string {
  const base = name.split(/[\\/]/).pop()!.replace(/[\u0000-\u001f\u007f]/g, '').trim();
  return base.slice(0, 255) || 'upload';
}

export async function parseUpload(file: File, limits: { maxBytes: number; maxRows: number }): Promise<ParsedUpload> {
  const kind = fileKind(file.name);
  if (!kind) throw new FileProblem('kind');
  if (file.size === 0) throw new FileProblem('empty');
  if (file.size > Math.min(limits.maxBytes, UPLOAD_CEILING.bytes)) throw new FileProblem('too_large');
  const buffer = await file.arrayBuffer();
  const bytes = new Uint8Array(buffer);
  const sha256 = createHash('sha256').update(bytes).digest('hex');
  let raw: unknown[][];
  let sheetName: string | null = null;
  if (kind === 'xlsx') {
    assertXlsxSize(bytes);
    try {
      const sheets = await readXlsxFile<string>(buffer, { parseNumber: (s) => s, trim: true });
      const first = sheets[0];
      if (!first) throw new FileProblem('no_header');
      sheetName = first.sheet;
      raw = first.data as unknown[][];
    } catch (error) {
      if (error instanceof FileProblem) throw error;
      throw new FileProblem('unreadable');
    }
  } else {
    raw = parseCsv(decodeText(bytes));
  }
  const table = toTable(raw, { rows: limits.maxRows });
  return { ...table, kind, sha256, bytes: file.size, sheetName, fileName: safeFileName(file.name) };
}
