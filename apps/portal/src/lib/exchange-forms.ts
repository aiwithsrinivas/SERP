import { districtCodeSchema, uuidSchema } from '@serp/auth';
import {
  FIXED_CHOICE, IMPORT_KIT_ERROR_CODES, ROW_ACTIONS, ROW_DECISIONS, ROW_ERROR_CODES, type MappingValue, type RowAction, type TemplateColumn,
} from '@serp/db/exchange';
import { z } from 'zod';
import type { FileProblem } from './exchange-file';

/**
 * Zod schemas of the Data Exchange forms (the database checks everything again, DATABASE_DESIGN §9.1). Messages are i18n
 * keys (`exchange.*`). Pure: unit-tested in test/exchange-file.test.ts.
 */
const code = z.string().regex(/^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$/);

export const uploadFormSchema = z.object({
  district: districtCodeSchema,
  template: code,
  source: z.string().regex(/^[a-z][a-z0-9_]*$/),
});

export const batchFormSchema = z.object({ district: districtCodeSchema, batch: uuidSchema });

export const decideFormSchema = z.object({
  district: districtCodeSchema,
  batch: uuidSchema,
  row: z.union([uuidSchema, z.literal('')]).optional().transform((v) => (v ? v : null)),
  decision: z.enum(ROW_DECISIONS),
});

export const rollbackFormSchema = z.object({
  district: districtCodeSchema,
  batch: uuidSchema,
  reason: z.string().trim().min(1, 'exchange.validation.reasonRequired').max(500, 'exchange.validation.tooLong'),
});

export { FIXED_CHOICE };
const FIXED_MAX = 1000;

/**
 * The mapping chosen in the Map step (`map.<column key>` = header, or FIXED_CHOICE with `fixed.<column key>` = one value for
 * every row): only template columns and headers of the file, each header once, fixed values of 1-1000 characters, every
 * required column mapped or fixed. Returns the mapping or the column keys with a problem.
 */
export function readMapping(fd: FormData, columns: readonly Pick<TemplateColumn, 'key' | 'required'>[], headers: readonly string[]):
  { ok: true; mapping: Record<string, MappingValue> } | { ok: false; errors: Record<string, string> } {
  const mapping: Record<string, MappingValue> = {};
  const errors: Record<string, string> = {};
  const used = new Map<string, string>();
  for (const col of columns) {
    const v = fd.get(`map.${col.key}`);
    const header = typeof v === 'string' ? v : '';
    if (header === FIXED_CHOICE) {
      const raw = fd.get(`fixed.${col.key}`);
      const value = typeof raw === 'string' ? raw.trim() : '';
      if (value === '') errors[col.key] = 'exchange.importKit.validation.fixedRequired';
      else if (value.length > FIXED_MAX) errors[col.key] = 'exchange.validation.tooLong';
      else mapping[col.key] = { value };
      continue;
    }
    if (header === '') {
      if (col.required) errors[col.key] = 'exchange.validation.requiredColumn';
      continue;
    }
    if (!headers.includes(header)) {
      errors[col.key] = 'exchange.validation.unknownHeader';
      continue;
    }
    const other = used.get(header);
    if (other) {
      errors[col.key] = 'exchange.validation.headerTwice';
      continue;
    }
    used.set(header, col.key);
    mapping[col.key] = header;
  }
  return Object.keys(errors).length > 0 ? { ok: false, errors } : { ok: true, mapping };
}

/** A database refusal reduced to a message key (never the raw SQL message). */
export function exchangeErrorKey(code: string | undefined, message = ''): string {
  switch (code) {
    case '42501':
      if (/someone other than the uploader/i.test(message)) return 'exchange.errors.second_person';
      return 'exchange.errors.forbidden';
    case '40001': return 'exchange.errors.stale';
    case '55000': return 'exchange.errors.touched';
    case 'P0002': return 'exchange.errors.not_found';
    case '22023':
      if (/decide every conflict/i.test(message)) return 'exchange.errors.undecided';
      if (/more than \d+ data rows/i.test(message)) return 'exchange.errors.too_many_rows';
      if (/too large|empty/i.test(message)) return 'exchange.errors.too_large';
      if (/only an? (uploaded|validated|committed)|cannot become/i.test(message)) return 'exchange.errors.wrong_status';
      if (/required column/i.test(message)) return 'exchange.errors.mapping';
      if (/decision is not possible/i.test(message)) return 'exchange.errors.decision';
      return 'exchange.errors.invalid';
    default: return 'exchange.errors.unavailable';
  }
}

export const EXCHANGE_ERROR_KEYS = [
  'forbidden', 'second_person', 'stale', 'touched', 'not_found', 'undecided', 'too_many_rows', 'too_large', 'wrong_status', 'mapping',
  'decision', 'invalid', 'unavailable',
] as const;
export function errorParam(value: string | string[] | undefined): string | null {
  return typeof value === 'string' && (EXCHANGE_ERROR_KEYS as readonly string[]).includes(value) ? `exchange.errors.${value}` : null;
}

/** Message key of a file the portal could not read. */
export function fileProblemKey(problem: FileProblem): string {
  return `exchange.fileProblems.${problem.code}`;
}

/** Which rows a batch page shows (`?show=`). */
export function rowFilter(value: string | string[] | undefined): RowAction | 'undecided' | null {
  if (value === 'undecided') return 'undecided';
  return typeof value === 'string' && (ROW_ACTIONS as readonly string[]).includes(value) ? (value as RowAction) : null;
}

/**
 * Message key of a staged row's error code, relative to the `exchange` namespace: the framework codes live in
 * `rowErrors`, the codes of the CHC, IFC, unit, target and figure templates in `importKit.rowErrors`. Unknown codes fall
 * back to a generic text.
 */
export function rowErrorKey(code: string): string {
  if ((IMPORT_KIT_ERROR_CODES as readonly string[]).includes(code)) return `importKit.rowErrors.${code}`;
  if ((ROW_ERROR_CODES as readonly string[]).includes(code)) return `rowErrors.${code}`;
  return 'importKit.rowErrors.other';
}
