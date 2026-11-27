import 'server-only';
import { forbidden } from 'next/navigation';
import { cache } from 'react';
import {
  batchSchema, exchangeOverviewSchema, importRowSchema, sourceSchema, templateSchema,
  type ExchangeOverview, type ImportBatch, type ImportRow, type ImportSource, type ImportTemplate, type MappingValue, type RowAction, type RowDecision,
} from '@serp/db';
import { permissionOf } from '@/lib/nav';
import type { Backend } from './backend';
import type { ParsedUpload } from './exchange-upload';
import { requireDistrict, type DistrictSession } from './session';

/**
 * Data Exchange data access (DATABASE_DESIGN §9.1): typed calls of the portal.exchange_* functions, validated with Zod.
 * RLS, the batch guard and the target module's functions decide every step.
 */
export interface ExchangeSession extends DistrictSession {
  overview: ExchangeOverview;
}

const s = (v: string | number | boolean | null | undefined): string | null => (v === null || v === undefined ? null : String(v));

export const exchangeOverview = cache(async (be: Backend, district: string): Promise<ExchangeOverview | null> => {
  const raw = await be.rpc('exchange_overview', { p_district_code: district });
  return raw === null ? null : exchangeOverviewSchema.parse(raw);
});

export async function requireExchange(district: string, permission = permissionOf('exchange.centre')): Promise<ExchangeSession> {
  const session = await requireDistrict(district);
  if (!session.permissions.has(permission)) forbidden();
  const overview = await exchangeOverview(session.be, district);
  if (!overview) forbidden();
  return { ...session, overview };
}

export const listTemplates = cache(async (be: Backend, district: string): Promise<ImportTemplate[]> =>
  templateSchema.array().parse(await be.rpc('exchange_templates', { p_district_code: district })));

export const listSources = cache(async (be: Backend): Promise<ImportSource[]> =>
  sourceSchema.array().parse(await be.rpc('exchange_sources', {})));

export async function listBatches(be: Backend, district: string, id: string | null = null): Promise<ImportBatch[]> {
  return batchSchema.array().parse(await be.rpc('exchange_batches', { p_district_code: district, p_id: id }));
}

export async function batchRows(be: Backend, district: string, batchId: string, action: RowAction | 'undecided' | null,
                                limit: number, offset = 0): Promise<ImportRow[]> {
  return importRowSchema.array().parse(await be.rpc('exchange_rows', {
    p_district_code: district, p_batch_id: batchId, p_action: action, p_limit: s(limit), p_offset: s(offset),
  }));
}

export async function uploadBatch(be: Backend, district: string, template: string, source: string, file: ParsedUpload): Promise<string> {
  return String(await be.rpc('exchange_upload', {
    p_district_code: district, p_template_code: template, p_external_system: source, p_file_name: file.fileName, p_file_kind: file.kind,
    p_file_sha256: file.sha256, p_file_bytes: s(file.bytes), p_sheet_name: file.sheetName,
    p_headers: JSON.stringify(file.headers), p_rows: JSON.stringify(file.rows),
  }));
}

export async function mapBatch(be: Backend, district: string, batchId: string, mapping: Record<string, MappingValue>): Promise<void> {
  await be.rpc('exchange_map', { p_district_code: district, p_batch_id: batchId, p_mapping: JSON.stringify(mapping) });
}

export async function decideRow(be: Backend, district: string, batchId: string, rowId: string | null, decision: RowDecision): Promise<void> {
  await be.rpc('exchange_decide', { p_district_code: district, p_batch_id: batchId, p_row_id: rowId, p_decision: decision });
}

export async function commitBatch(be: Backend, district: string, batchId: string): Promise<void> {
  await be.rpc('exchange_commit', { p_district_code: district, p_batch_id: batchId });
}

export async function rollbackBatch(be: Backend, district: string, batchId: string, reason: string): Promise<void> {
  await be.rpc('exchange_rollback', { p_district_code: district, p_batch_id: batchId, p_reason: reason });
}

export async function discardBatch(be: Backend, district: string, batchId: string): Promise<void> {
  await be.rpc('exchange_discard', { p_district_code: district, p_batch_id: batchId });
}
