import { z } from 'zod';
import { isoDateTime, num, opt, optNum, text, uuid } from './agri-common';

/**
 * Field app slice 1 (DATABASE_DESIGN §8; MOBILE_ARCHITECTURE §3, §6.2-§6.4; ADR-09): the portal.fieldapp_* RPC catalogue
 * entries and their Zod result schemas. Client-safe subpath `@serp/db/fieldapp` (zod only, never the secret key).
 */
export const fieldappRpc = {
  fieldapp_capabilities: { returns: 'json', args: ['p_district_code', 'p_functions'], service: false },
  fieldapp_log_sync: { returns: 'scalar', args: ['p_district_code', 'p_device_id', 'p_app_version', 'p_entries'], service: false },
  fieldapp_settings: { returns: 'json', args: ['p_district_code'], service: false },
  fieldapp_sync_monitor: { returns: 'rows', args: ['p_district_code'], service: false },
  fieldapp_device_log: { returns: 'rows', args: ['p_district_code', 'p_device_id', 'p_limit'], service: false },
} as const;

/** Outcome of one outbox item as written to field.sync_log.status. */
export const SYNC_STATUSES = ['received', 'applied', 'duplicate', 'conflict', 'rejected'] as const;
export type SyncStatus = (typeof SYNC_STATUSES)[number];

/** Allowed stale-sync thresholds in hours (MOBILE_ARCHITECTURE §6.4; database check settings_field_sync_stale_hours). */
export const STALE_HOURS = [12, 24, 48, 72, 168] as const;

export const capabilitiesSchema = z.object({
  user_id: uuid,
  district_id: uuid,
  can_use: z.boolean(),
  can_monitor: z.boolean(),
  stale_hours: z.coerce.number().int(),
  functions: z.record(z.string(), z.boolean()),
});
export type FieldCapabilities = z.infer<typeof capabilitiesSchema>;

export const fieldSettingsSchema = z.object({
  stale_hours: z.coerce.number().int(),
  source: z.enum(['platform', 'district']),
  updated_at: opt(isoDateTime),
});
export type FieldSettings = z.infer<typeof fieldSettingsSchema>;

const recentEntry = z.object({
  at: isoDateTime,
  kind: z.string(),
  status: z.enum(SYNC_STATUSES),
  message: text,
  details: z.record(z.string(), z.number()).nullable().optional().transform((v) => v ?? {}),
});

export const monitorRowSchema = z.object({
  user_id: uuid,
  full_name: text,
  roles_en: text,
  roles_te: text,
  place_name_en: text,
  place_name_te: text,
  field_staff: z.boolean(),
  device_id: opt(uuid),
  app_version: text,
  first_sync_at: opt(isoDateTime),
  last_sync_at: opt(isoDateTime),
  last_pushed: optNum,
  last_failed: optNum,
  last_pending: optNum,
  last_attention: optNum,
  conflicts_7d: num,
  rejected_7d: num,
  applied_7d: num,
  stale: z.boolean(),
  recent: z.array(recentEntry),
});
export type MonitorRow = z.infer<typeof monitorRowSchema>;

export const deviceLogRowSchema = z.object({
  received_at: isoDateTime,
  kind: z.string(),
  client_uuid: opt(uuid),
  status: z.enum(SYNC_STATUSES),
  server_message: text,
  result_ref: opt(uuid),
  attempts: optNum,
  details: z.record(z.string(), z.number()).nullable().optional().transform((v) => v ?? {}),
  app_version: text,
});
export type DeviceLogRow = z.infer<typeof deviceLogRowSchema>;

/** Monitor status of one row (MOBILE_ARCHITECTURE §6.3), from what the server knows. */
export type MonitorState = 'never' | 'stale' | 'failed' | 'attention' | 'ok';
export function monitorState(r: Pick<MonitorRow, 'device_id' | 'stale' | 'last_failed' | 'last_attention'>): MonitorState {
  if (!r.device_id) return 'never';
  if (r.stale) return 'stale';
  if ((r.last_failed ?? 0) > 0) return 'failed';
  if ((r.last_attention ?? 0) > 0) return 'attention';
  return 'ok';
}
