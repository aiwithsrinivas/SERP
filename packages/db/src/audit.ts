import { z } from 'zod';
import { isoDateTime, opt, text, uuid } from './agri-common';

/**
 * Audit explorer and recycle bin (migrations 20261201300000_audit_explorer.sql and 20261201300100_core_recycle_bin.sql;
 * DATABASE_DESIGN §11.1, §11.2). Catalogue entries for the portal.audit_* / recycle_* functions and their Zod result schemas.
 * Client-safe (zod only). Who may read which event or restore which row is never decided here: the database answers
 * (audit.reader_mode, each table's RLS and guards).
 */
export const auditRpc = {
  audit_scope: { returns: 'json', args: ['p_district_code'], service: false },
  audit_events: {
    returns: 'rows',
    args: ['p_district_code', 'p_all', 'p_from', 'p_to', 'p_entity', 'p_action', 'p_actor', 'p_record', 'p_before_at', 'p_before_id', 'p_limit'],
    service: false,
  },
  audit_event: { returns: 'rows', args: ['p_district_code', 'p_all', 'p_id'], service: false },
  audit_export: {
    returns: 'rows',
    args: ['p_district_code', 'p_all', 'p_from', 'p_to', 'p_entity', 'p_action', 'p_actor', 'p_record'],
    service: false,
  },
  audit_entity_types: { returns: 'rows', args: [], service: false },
  recycle_scope: { returns: 'json', args: ['p_district_code'], service: false },
  recycle_tables: { returns: 'rows', args: [], service: false },
  recycle_items: { returns: 'rows', args: ['p_district_code', 'p_table', 'p_before_at', 'p_before_id', 'p_limit'], service: false },
  recycle_counts: { returns: 'rows', args: ['p_district_code'], service: false },
  recycle_restore: { returns: 'scalar', args: ['p_district_code', 'p_table', 'p_id', 'p_reason'], service: false },
  recycle_purge: { returns: 'scalar', args: ['p_district_code', 'p_table', 'p_id', 'p_confirm'], service: false },
  // "Delete" of a draft or withdrawn product (Website Manager) into the recycle bin.
  product_delete: { returns: 'scalar', args: ['p_district_code', 'p_id', 'p_reason'], service: false },
} as const;

/** Reading modes of audit.reader_mode: one district (whole or part of it), or every district (state / platform). */
export const AUDIT_DISTRICT_MODES = ['district', 'geography'] as const;
export const AUDIT_ALL_MODES = ['state', 'platform'] as const;

const json = z.unknown().transform((v): Record<string, unknown> | null =>
  (v !== null && typeof v === 'object' && !Array.isArray(v) ? (v as Record<string, unknown>) : null));

export const auditScopeSchema = z.object({
  district: z.enum(AUDIT_DISTRICT_MODES).nullable().optional().transform((v) => v ?? null),
  all_districts: z.enum(AUDIT_ALL_MODES).nullable().optional().transform((v) => v ?? null),
  export_max_rows: z.coerce.number().int().positive(),
});
export type AuditScope = z.infer<typeof auditScopeSchema>;

export const auditEventSchema = z.object({
  id: uuid,
  at: isoDateTime,
  district_id: opt(uuid),
  district_code: text,
  action: z.string(),
  entity_type: z.string(),
  entity_id: text,
  actor_user_id: opt(uuid),
  actor_name: text,
  actor_role_keys: opt(z.array(z.string())),
  before: json,
  after: json,
  request_id: text,
});
export type AuditEvent = z.infer<typeof auditEventSchema>;

export const auditEntityTypeSchema = z.object({ entity_type: z.string(), module: z.string() });
export type AuditEntityType = z.infer<typeof auditEntityTypeSchema>;

export const recycleScopeSchema = z.object({
  restore: z.boolean(),
  purge: z.boolean(),
  retention_days: z.coerce.number().int().positive(),
});
export type RecycleScope = z.infer<typeof recycleScopeSchema>;

export const recycleTableSchema = z.object({
  table_name: z.string(),
  module_key: z.string(),
  name_en: z.string(),
  name_te: text,
  sort_order: z.coerce.number().int(),
});
export type RecycleTable = z.infer<typeof recycleTableSchema>;

export const recycleItemSchema = z.object({
  table_name: z.string(),
  id: uuid,
  title: text,
  title_te: text,
  details: z.record(z.string(), z.string().nullable()).nullable().optional().transform((v) => v ?? {}),
  deleted_at: isoDateTime,
  deleted_by_name: text,
  purge_after: isoDateTime,
  can_restore: z.boolean().nullable().transform((v) => v === true),
});
export type RecycleItem = z.infer<typeof recycleItemSchema>;

export const recycleCountSchema = z.object({ table_name: z.string(), n: z.coerce.number().int().nonnegative() });
export type RecycleCount = z.infer<typeof recycleCountSchema>;
