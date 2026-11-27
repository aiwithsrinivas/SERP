import { z } from 'zod';

/**
 * Data Exchange slice 1 (DATABASE_DESIGN §9.1): vocabulary and the Zod result schemas of the portal.exchange_* functions.
 * Client-safe: client components import `@serp/db/exchange`, never the package root. Templates and sources are
 * configuration (exchange.templates, exchange.external_systems); nothing here names a district or a target module.
 */

export const BATCH_STATUSES = ['uploaded', 'validated', 'committed', 'rolled_back', 'discarded'] as const;
export type BatchStatus = (typeof BATCH_STATUSES)[number];

export const ROW_ACTIONS = ['insert', 'update', 'unchanged', 'conflict', 'error'] as const;
export type RowAction = (typeof ROW_ACTIONS)[number];

export const ROW_DECISIONS = ['update', 'skip', 'insert', 'clear'] as const;
export type RowDecision = (typeof ROW_DECISIONS)[number];

export const COLUMN_TYPES = ['text', 'code', 'date', 'integer', 'decimal', 'choice', 'geo_mandal', 'geo_village', 'parent_code'] as const;

/**
 * Platform ceilings of the upload, whatever core.settings say (the settings may only lower them): 5 MiB per file,
 * 5000 data rows, 100 columns, 1000 characters per cell, uncompressed xlsx content at most 50 MiB (zip-bomb guard).
 */
export const UPLOAD_CEILING = { bytes: 5 * 1024 * 1024, rows: 5000, columns: 100, cell: 1000, unzipped: 50 * 1024 * 1024 } as const;

/** Error codes of the CHC, IFC, unit, target and figure templates (i18n exchange.importKit.rowErrors.*). */
export const IMPORT_KIT_ERROR_CODES = [
  'institution_not_found', 'institution_ambiguous', 'institution_closed', 'kind_mismatch', 'centre_not_found', 'centre_ambiguous',
  'reason_required', 'reason_not_allowed', 'code_format', 'code_required', 'source_required', 'cluster_not_found', 'cluster_ambiguous',
  'cluster_required', 'project_not_found', 'project_required', 'project_ambiguous', 'outside_project', 'shg_not_found', 'shg_ambiguous',
  'shg_needs_village', 'shg_required', 'sector_not_found', 'programme_not_found', 'stage_not_found', 'stage_not_importable',
  'stage_date_beyond', 'stage_date_required', 'stage_order', 'stage_behind', 'stage_exception', 'unit_not_found', 'no_measure',
  'programme_not_enabled', 'financial_year', 'unit_mismatch', 'whole_number', 'percent_range', 'no_values', 'indicator_required',
  'indicator_not_found', 'programme_required', 'sector_required', 'no_breakdown', 'value_shape', 'pair_shape',
] as const;

/** Error codes a staged row can carry (i18n exchange.rowErrors.*); the import kit adds IMPORT_KIT_ERROR_CODES. */
export const ROW_ERROR_CODES = [
  'required', 'too_long', 'date', 'integer', 'decimal', 'choice', 'range', 'future', 'as_of_required', 'duplicate_in_file',
  'mandal_not_found', 'mandal_ambiguous', 'village_not_found', 'village_ambiguous', 'place_required', 'geo_level',
  'parent_not_found', 'parent_ambiguous',
] as const;

// ---------------------------------------------------------------------------------------------
// Result schemas
// ---------------------------------------------------------------------------------------------
const isoDateTime = z.union([z.string(), z.date()]).transform((v) => (typeof v === 'string' ? new Date(v).toISOString() : v.toISOString()));
const opt = <T extends z.ZodType>(t: T) => t.nullable().optional().transform((v) => v ?? null);
const text = opt(z.string());
const uuid = z.string().uuid();
const int = z.coerce.number().int();

export const templateColumnSchema = z.object({
  key: z.string().regex(/^[a-z][a-z0-9_]*$/),
  type: z.enum(COLUMN_TYPES),
  label_en: z.string(),
  label_te: text,
  required: z.boolean().optional().transform((v) => v ?? false),
  max: opt(int),
  max_value: opt(int),
  choices: z.array(z.string()).optional().transform((v) => v ?? []),
  aliases: z.array(z.string()).nullable().optional().transform((v) => v ?? []),
  help_en: text,
  help_te: text,
  /** Value of the clearly marked example row of the sample file (never real data). */
  example: text,
});
export type TemplateColumn = z.infer<typeof templateColumnSchema>;

export const templateSchema = z.object({
  code: z.string(),
  module_key: z.string(),
  target: z.string(),
  name_en: z.string(),
  name_te: text,
  description_en: text,
  description_te: text,
  columns: z.array(templateColumnSchema),
  params: z.record(z.string(), z.unknown()),
  sort_order: int,
  usable: z.boolean(),
});
export type ImportTemplate = z.infer<typeof templateSchema>;

export const sourceSchema = z.object({
  code: z.string(), name_en: z.string(), name_te: text, exchange_mode: z.string(), description_en: text, description_te: text,
});
export type ImportSource = z.infer<typeof sourceSchema>;

export const exchangeOverviewSchema = z.object({
  district: z.object({ id: uuid, code: z.string(), name_en: z.string(), name_te: text }),
  can: z.object({ read: z.boolean(), run: z.boolean(), commit: z.boolean() }),
  limits: z.object({ max_rows: int, max_bytes: int, self_max_rows: int }),
  counts: z.record(z.string(), int),
});
export type ExchangeOverview = z.infer<typeof exchangeOverviewSchema>;

/** Choice in the Map step that gives a column one value for every row instead of a file header. */
export const FIXED_CHOICE = '__fixed__';

/** A template column is paired with a file header, or given one fixed value for every row ({value}). */
export const mappingValueSchema = z.union([z.string(), z.object({ value: z.string() })]);
export type MappingValue = z.infer<typeof mappingValueSchema>;

/** The header a column is paired with (null for a fixed value or no pairing). */
export function mappedHeader(value: MappingValue | undefined): string | null {
  return typeof value === 'string' ? value : null;
}

export const batchSchema = z.object({
  id: uuid,
  template_code: z.string(),
  template_name_en: z.string(),
  template_name_te: text,
  external_system: z.string(),
  source_name_en: z.string(),
  source_name_te: text,
  file_name: z.string(),
  file_kind: z.enum(['xlsx', 'csv']),
  file_sha256: z.string(),
  file_bytes: int,
  sheet_name: text,
  headers: z.array(z.string()),
  mapping: z.record(z.string(), mappingValueSchema),
  status: z.enum(BATCH_STATUSES),
  row_count: int,
  counts: z.record(z.string(), z.unknown()),
  created_at: isoDateTime,
  created_by_name: text,
  own_batch: z.boolean(),
  staged_at: opt(isoDateTime),
  staged_by_name: text,
  committed_at: opt(isoDateTime),
  committed_by_name: text,
  rolled_back_at: opt(isoDateTime),
  rolled_back_by_name: text,
  rollback_reason: text,
  discarded_at: opt(isoDateTime),
  row_version: int,
});
export type ImportBatch = z.infer<typeof batchSchema>;

export const rowErrorSchema = z.object({ column: z.string(), code: z.string() });
export const rowChangeSchema = z.object({
  field: z.string(), from: z.string().nullable().optional().transform((v) => v ?? null), to: z.string(),
  kind: z.enum(['fill', 'replace', 'newer']),
});
export type RowChange = z.infer<typeof rowChangeSchema>;

export const importRowSchema = z.object({
  id: uuid,
  row_no: int,
  raw: z.record(z.string(), z.unknown()),
  mapped: z.record(z.string(), z.unknown()),
  errors: z.array(rowErrorSchema),
  match_kind: opt(z.enum(['none', 'official_code', 'name_geo', 'ambiguous'])),
  match_target_id: opt(uuid),
  match_label: text,
  candidates: z.array(z.object({ id: uuid, label: z.string() })),
  changes: z.array(rowChangeSchema),
  action: opt(z.enum(ROW_ACTIONS)),
  decision: opt(z.enum(['update', 'skip', 'insert'])),
  committed_action: opt(z.enum(['inserted', 'updated', 'skipped'])),
  target_id: opt(uuid),
  total_count: int,
});
export type ImportRow = z.infer<typeof importRowSchema>;

/** Counts per proposed action from a batch's counts object (validation), zero when absent. */
export function actionCounts(counts: Record<string, unknown>): Record<RowAction, number> {
  const out = { insert: 0, update: 0, unchanged: 0, conflict: 0, error: 0 } as Record<RowAction, number>;
  for (const a of ROW_ACTIONS) {
    const v = Number(counts[a] ?? 0);
    out[a] = Number.isFinite(v) ? v : 0;
  }
  return out;
}

/** Result counts of a committed batch (counts.result), or null before commit. */
export function resultCounts(counts: Record<string, unknown>): { inserted: number; updated: number; skipped: number } | null {
  const r = counts.result;
  if (!r || typeof r !== 'object') return null;
  const o = r as Record<string, unknown>;
  return { inserted: Number(o.inserted ?? 0), updated: Number(o.updated ?? 0), skipped: Number(o.skipped ?? 0) };
}
