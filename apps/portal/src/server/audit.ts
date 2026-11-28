import 'server-only';
import { forbidden } from 'next/navigation';
import { cache } from 'react';
import {
  auditEntityTypeSchema, auditEventSchema, auditScopeSchema, recycleCountSchema, recycleItemSchema, recycleScopeSchema, recycleTableSchema,
  type AuditEntityType, type AuditEvent, type AuditScope, type RecycleCount, type RecycleItem, type RecycleScope, type RecycleTable,
} from '@serp/db/audit';
import { AUDIT_PAGE_SIZE, RECYCLE_PAGE_SIZE, type AuditFilter } from '@/lib/audit-view';
import { permissionOf } from '@/lib/nav';
import type { Backend } from './backend';
import { requireDistrict, type DistrictSession } from './session';

/**
 * Audit explorer and recycle bin data access (DATABASE_DESIGN §11.1-§11.2): typed calls of the portal.audit_* and
 * portal.recycle_* functions, results validated with Zod. Who reads which event and who restores which row is decided in
 * the database (audit.reader_mode; each table's RLS and guards); the screens only gate on the manifest permission.
 */

/** `/d/[district]/audit/…`: the district must be the user's and the user needs the Audit log permission (manifest). */
export async function requireAudit(district: string): Promise<DistrictSession> {
  const s = await requireDistrict(district);
  if (!s.permissions.has(permissionOf('core.audit'))) forbidden();
  return s;
}

/** `/d/[district]/recycle-bin/…`: the Recycle bin permission (manifest). */
export async function requireRecycleBin(district: string): Promise<DistrictSession> {
  const s = await requireDistrict(district);
  if (!s.permissions.has(permissionOf('core.recycle_bin'))) forbidden();
  return s;
}

const str = (v: string | number | boolean | null | undefined): string | null => (v === null || v === undefined ? null : String(v));

export const auditScope = cache(async (be: Backend, district: string): Promise<AuditScope> =>
  auditScopeSchema.parse(await be.rpc('audit_scope', { p_district_code: district })));

export async function auditEvents(be: Backend, district: string, f: AuditFilter & { from: string; to: string },
  cursor: { at: string; id: string } | null, limit = AUDIT_PAGE_SIZE + 1): Promise<AuditEvent[]> {
  return auditEventSchema.array().parse(await be.rpc('audit_events', {
    p_district_code: district, p_all: f.all === '1' ? 'true' : 'false', p_from: f.from, p_to: f.to, p_entity: f.type ?? null,
    p_action: f.action ?? null, p_actor: f.actor ?? null, p_record: f.record ?? null, p_before_at: cursor?.at ?? null,
    p_before_id: cursor?.id ?? null, p_limit: str(limit),
  }));
}

export async function auditEvent(be: Backend, district: string, id: string, all: boolean): Promise<AuditEvent | null> {
  const rows = auditEventSchema.array().parse(await be.rpc('audit_event', { p_district_code: district, p_all: all ? 'true' : 'false', p_id: id }));
  return rows[0] ?? null;
}

/** The export (capped and audited in the database). */
export async function auditExport(be: Backend, district: string, f: AuditFilter & { from: string; to: string }): Promise<AuditEvent[]> {
  return auditEventSchema.array().parse(await be.rpc('audit_export', {
    p_district_code: district, p_all: f.all === '1' ? 'true' : 'false', p_from: f.from, p_to: f.to, p_entity: f.type ?? null,
    p_action: f.action ?? null, p_actor: f.actor ?? null, p_record: f.record ?? null,
  }));
}

export const auditEntityTypes = cache(async (be: Backend): Promise<AuditEntityType[]> =>
  auditEntityTypeSchema.array().parse(await be.rpc('audit_entity_types', {})));

export const recycleScope = cache(async (be: Backend, district: string): Promise<RecycleScope> =>
  recycleScopeSchema.parse(await be.rpc('recycle_scope', { p_district_code: district })));

export const recycleTables = cache(async (be: Backend): Promise<RecycleTable[]> =>
  recycleTableSchema.array().parse(await be.rpc('recycle_tables', {})));

export async function recycleItems(be: Backend, district: string, table: string | null, cursor: { at: string; id: string } | null,
  limit = RECYCLE_PAGE_SIZE + 1): Promise<RecycleItem[]> {
  return recycleItemSchema.array().parse(await be.rpc('recycle_items', {
    p_district_code: district, p_table: table, p_before_at: cursor?.at ?? null, p_before_id: cursor?.id ?? null, p_limit: str(limit),
  }));
}

export async function recycleCounts(be: Backend, district: string): Promise<RecycleCount[]> {
  return recycleCountSchema.array().parse(await be.rpc('recycle_counts', { p_district_code: district }));
}

export async function restoreRecord(be: Backend, district: string, table: string, id: string, reason: string | null): Promise<void> {
  await be.rpc('recycle_restore', { p_district_code: district, p_table: table, p_id: id, p_reason: reason });
}

export async function purgeRecord(be: Backend, district: string, table: string, id: string, confirm: string): Promise<void> {
  await be.rpc('recycle_purge', { p_district_code: district, p_table: table, p_id: id, p_confirm: confirm });
}

export async function deleteProduct(be: Backend, district: string, id: string, reason: string): Promise<void> {
  await be.rpc('product_delete', { p_district_code: district, p_id: id, p_reason: reason });
}
