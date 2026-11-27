import 'server-only';
import { cookies } from 'next/headers';
import { forbidden } from 'next/navigation';
import { cache } from 'react';
import { ACTIVITY_COOKIE, accessDecision, districtByCode, verifyActivity, type District } from '@serp/auth';
import { RpcError, isPortalRpcName, portalRpc, type PortalUserRpcName } from '@serp/db';
import {
  capabilitiesSchema, deviceLogRowSchema, fieldSettingsSchema, monitorRowSchema, type DeviceLogRow, type FieldCapabilities,
  type FieldSettings, type MonitorRow,
} from '@serp/db/fieldapp';
import { projectRowSchema, stageOptions, stageName, stagesOf, unitRowSchema, vocabSchema, type ProjectRow, type UnitRow } from '@serp/db';
import { permissionOf } from '@/lib/nav';
import { OUTBOX_KINDS, OUTBOX_REGISTRY, OPTIONAL_FUNCTIONS, capabilityFunctionNames, type OutboxKind } from '@/lib/fieldapp/registry';
import type { Applied } from '@/lib/fieldapp/registry';
import type { Outcome } from '@/lib/fieldapp/outbox';
import type { Subject } from '@/lib/fieldapp/subject';
import type { PhoneForm, PhoneTask, PlaceOption, SubjectChoice } from '@/lib/fieldapp/field-options';
import { fieldFormSchema, subjectOptionSchema } from '@serp/db/field';
import { closesBySource, taskRowSchema } from '@serp/db/work';
import { districtGeo } from './data';
import type { Backend } from './backend';
import { sessionSecret } from './config';
import { getPortalSession, requireDistrict, type DistrictSession, type PortalSession } from './session';

/**
 * Field app data access (MOBILE_ARCHITECTURE §6; DATABASE_DESIGN §8): the capability check, the phone's working set, the
 * sync applier used by POST /f/api/sync, and the Sync monitor's reads. Every call runs as the signed-in user through the
 * security-invoker portal.* functions; RLS and the modules' guards decide every row.
 */

export interface AppCapabilities {
  userId: string;
  canUse: boolean;
  canMonitor: boolean;
  staleHours: number;
  /** Kinds the phone may save and send now. */
  kinds: Record<OutboxKind, boolean>;
  /** Optional modules present on the server (cards on Today). */
  modules: Record<keyof typeof OPTIONAL_FUNCTIONS, boolean>;
}

const isUserRpc = (name: string): name is PortalUserRpcName => isPortalRpcName(name) && portalRpc[name].service === false;

export const fieldCapabilities = cache(async (be: Backend, district: string, permissions: ReadonlySet<string>): Promise<AppCapabilities> => {
  const raw: FieldCapabilities = capabilitiesSchema.parse(await be.rpc('fieldapp_capabilities', {
    p_district_code: district, p_functions: JSON.stringify(capabilityFunctionNames()),
  }));
  const kinds = Object.fromEntries(OUTBOX_KINDS.map((k) => {
    const def = OUTBOX_REGISTRY[k];
    return [k, raw.can_use && def.enabled && isUserRpc(def.rpc) && raw.functions[def.rpc] === true && permissions.has(def.permission)];
  })) as Record<OutboxKind, boolean>;
  const modules = Object.fromEntries(Object.entries(OPTIONAL_FUNCTIONS).map(([k, fn]) => [k, raw.functions[fn] === true])) as AppCapabilities['modules'];
  return { userId: raw.user_id, canUse: raw.can_use, canMonitor: raw.can_monitor, staleHours: raw.stale_hours, kinds, modules };
});

export interface FieldAppSession extends DistrictSession {
  caps: AppCapabilities;
}

/** `/f/[district]/…`: the district must be the user's and the user needs fieldapp.use there (else 403). */
export async function requireFieldApp(district: string): Promise<FieldAppSession> {
  const s = await requireDistrict(district);
  if (!s.permissions.has(permissionOf('fieldapp.open'))) forbidden();
  const caps = await fieldCapabilities(s.be, district, s.permissions);
  if (!caps.canUse) forbidden();
  return { ...s, caps };
}

/** `/d/[district]/field-sync`: needs the monitor entry's permission. */
export async function requireSyncMonitor(district: string): Promise<DistrictSession> {
  const s = await requireDistrict(district);
  if (!s.permissions.has(permissionOf('fieldapp.sync'))) forbidden();
  return s;
}

/** The first district where the user may use the field app (for the installed app's start page /f). */
export function firstFieldDistrict(s: PortalSession): District | null {
  const code = permissionOf('fieldapp.open');
  return s.ctx.districts.find((d) => d.permissions.includes(code)) ?? null;
}

export type ApiSession =
  | { ok: true; s: DistrictSession }
  | { ok: false; status: 401 | 403; error: 'signed_out' | 'forbidden' };

/**
 * Route handlers under /f/api: the same checks as a page (signed in, idle cookie of this user, an active assignment, no
 * pending password change or two-step verification, the district is the user's, fieldapp.use), answered as JSON instead of
 * redirects so the phone can keep its outbox and say "sign in to send".
 */
export async function fieldApiSession(district: string | null): Promise<ApiSession> {
  const s = await getPortalSession();
  if (!s) return { ok: false, status: 401, error: 'signed_out' };
  const activity = await verifyActivity((await cookies()).get(ACTIVITY_COOKIE)?.value, sessionSecret());
  if (!activity || activity.uid !== s.session.userId) return { ok: false, status: 401, error: 'signed_out' };
  if (accessDecision(s.ctx, s.assurance).kind !== 'ok') return { ok: false, status: 401, error: 'signed_out' };
  const d = district ? districtByCode(s.ctx, district) : null;
  if (!d) return { ok: false, status: 403, error: 'forbidden' };
  const permissions = new Set(d.permissions);
  if (!permissions.has(permissionOf('fieldapp.open'))) return { ok: false, status: 403, error: 'forbidden' };
  return { ok: true, s: { ...s, district: d, permissions } };
}

// ---------------------------------------------------------------------------------------------
// Sync: apply one outbox item through its registered portal.* function
// ---------------------------------------------------------------------------------------------

/**
 * How a refused call is kept on the phone (MOBILE_ARCHITECTURE §3): the record changed meanwhile or the input no longer
 * fits (conflict), no permission / not found (rejected), or something temporary (retry: the item stays queued).
 * SQLSTATE classes: 22023 invalid parameter (e.g. the stage moved meanwhile), 23xxx integrity (already pending), 40001
 * changed by someone else; 42501 no permission, P0002 not found, 22P02 malformed input.
 */
export function classifyError(code: string): Exclude<Outcome, 'applied' | 'duplicate'> {
  if (code === '42501' || code === 'P0002' || code === '22P02' || code === '28000') return 'rejected';
  if (code === '22023' || code === '40001' || code.startsWith('23') || code === '22007' || code === '22008') return 'conflict';
  return 'retry';
}

export interface ItemResult {
  clientUuid: string;
  outcome: Outcome;
  message: string | null;
  ref: string | null;
  state: string | null;
}

export async function applyItem(s: DistrictSession, caps: AppCapabilities, item: { clientUuid: string; kind: string; payload: unknown }): Promise<ItemResult> {
  const base = { clientUuid: item.clientUuid, ref: null, state: null };
  if (!(OUTBOX_KINDS as readonly string[]).includes(item.kind)) return { ...base, outcome: 'rejected', message: 'fieldapp: unknown kind' };
  const kind = item.kind as OutboxKind;
  const def = OUTBOX_REGISTRY[kind];
  if (!caps.kinds[kind] || !isUserRpc(def.rpc)) return { ...base, outcome: 'rejected', message: 'fieldapp: this kind of update is not available' };
  const parsed = def.payload.safeParse(item.payload);
  if (!parsed.success) return { ...base, outcome: 'rejected', message: 'fieldapp: the saved form is not valid' };
  try {
    const args = (def.toArgs as (d: string, p: unknown, c: string) => Record<string, string | null>)(s.district.code, parsed.data, item.clientUuid);
    const result = await s.be.rpc(def.rpc, args as never);
    const applied: Applied = def.interpret(result);
    return { clientUuid: item.clientUuid, outcome: applied.duplicate ? 'duplicate' : 'applied', message: null, ref: applied.ref, state: applied.state };
  } catch (e) {
    // Duck-typed: the local stand-in and supabase-js paths may raise RpcError from different module instances.
    const err = e as { code?: unknown; message?: unknown } | null;
    if (e instanceof RpcError || (err && typeof err.code === 'string' && typeof err.message === 'string')) {
      const code = String(err?.code);
      const text = String(err?.message);
      const outcome = classifyError(code);
      // A unique-index refusal carries a technical message (index name): say what it means instead.
      const message = outcome === 'retry' ? 'server'
        : code === '23505' && /duplicate key|unique constraint/i.test(text) ? 'fieldapp: already recorded, or another change is waiting for review'
          : text.slice(0, 500);
      return { ...base, outcome, message };
    }
    return { ...base, outcome: 'retry', message: 'server' };
  }
}

/** Log status of an outcome (field.sync_log.status): a temporary failure is "received" (the phone retries). */
export const logStatus = (o: Outcome) => (o === 'retry' ? 'received' : o);

export async function logSync(be: Backend, district: string, deviceId: string, appVersion: string, entries: Record<string, unknown>[]): Promise<void> {
  await be.rpc('fieldapp_log_sync', {
    p_district_code: district, p_device_id: deviceId, p_app_version: appVersion, p_entries: JSON.stringify(entries),
  });
}

// ---------------------------------------------------------------------------------------------
// Working set: what the phone may update (the user's own, RLS-filtered; no names of people)
// ---------------------------------------------------------------------------------------------


const local = (locale: string, en: string | null | undefined, te: string | null | undefined) => (locale === 'te' && te ? te : en ?? '');

export async function workingSet(be: Backend, district: string, locale: string): Promise<Subject[]> {
  const [projectsRaw, unitsRaw, vocabRaw] = await Promise.all([
    be.rpc('proj_projects', { p_district_code: district, p_id: null }),
    be.rpc('proj_units', { p_district_code: district, p_project_id: null, p_id: null, p_type_code: null }),
    be.rpc('proj_vocab', {}),
  ]);
  const projects: ProjectRow[] = projectRowSchema.array().parse(projectsRaw);
  const units: UnitRow[] = unitRowSchema.array().parse(unitsRaw);
  const vocab = vocabSchema.parse(vocabRaw);
  const exceptions = new Set(vocab.canonical.filter((c) => c.reason_required).map((c) => c.code));
  const byId = new Map(projects.map((p) => [p.id, p]));
  const out: Subject[] = [];
  for (const p of projects) {
    const next = stageOptions(p.template, 'project', p.stage_code, p.progress_stage_code, exceptions).find((o) => o.kind === 'next');
    out.push({
      key: p.id, projectId: p.id, unitId: null, title: local(locale, p.name_en, p.name_te), subtitle: p.code,
      place: local(locale, p.place_name_en, p.place_name_te), stage: stageName(p.template, 'project', p.stage_code, locale),
      next: next ? { code: next.code, name: stageName(p.template, 'project', next.code, locale) } : null, pending: p.pending_events,
    });
  }
  for (const u of units) {
    const p = byId.get(u.project_id);
    const next = p ? stageOptions(p.template, 'unit', u.stage_code, u.progress_stage_code, exceptions).find((o) => o.kind === 'next') : undefined;
    out.push({
      key: u.id, projectId: u.project_id, unitId: u.id, title: u.label ? `${u.code} · ${u.label}` : u.code,
      subtitle: local(locale, u.project_name_en, u.project_name_te), place: local(locale, u.place_name_en, u.place_name_te),
      stage: p ? stageName(p.template, 'unit', u.stage_code, locale) : local(locale, u.stage_name_en, u.stage_name_te) || u.stage_code,
      next: next && p && stagesOf(p.template, 'unit').length > 0 ? { code: next.code, name: stageName(p.template, 'unit', next.code, locale) } : null,
      pending: u.pending_events,
    });
  }
  return out;
}

// ---------------------------------------------------------------------------------------------
// Sync monitor
// ---------------------------------------------------------------------------------------------
export const syncMonitor = cache(async (be: Backend, district: string): Promise<MonitorRow[]> =>
  monitorRowSchema.array().parse(await be.rpc('fieldapp_sync_monitor', { p_district_code: district })));
export const fieldSettings = cache(async (be: Backend, district: string): Promise<FieldSettings> =>
  fieldSettingsSchema.parse(await be.rpc('fieldapp_settings', { p_district_code: district })));
export async function deviceLog(be: Backend, district: string, deviceId: string, limit = 20): Promise<DeviceLogRow[]> {
  return deviceLogRowSchema.array().parse(await be.rpc('fieldapp_device_log', { p_district_code: district, p_device_id: deviceId, p_limit: String(limit) }));
}

// ---------------------------------------------------------------------------------------------
// Visits, reports and tasks on the phone (Wave 3 wiring, OPEN_DECISIONS #273): what the screens render into the page
// ---------------------------------------------------------------------------------------------

/**
 * Places the user may record a visit or report at, from their own active assignments in the district: a village scope is
 * that village; a mandal scope is the mandal and its villages; a district-wide scope is the district and its mandals. The
 * database checks the place again (RLS over the row's geo_path).
 */
export async function phonePlaces(s: DistrictSession, locale: string): Promise<PlaceOption[]> {
  const mine = (s.ctx.assignments ?? []).filter((a) => a.state === 'active' && a.district_code === s.district.code);
  const out = new Map<string, PlaceOption>();
  const add = (id: string, name: string, level: string) => { if (!out.has(id)) out.set(id, { id, name, level }); };
  for (const a of mine) {
    if (!a.scope_geo_unit_id) {
      const top = await districtGeo(s.be, s.district.code, null);
      const mandals = top.filter((r) => r.level === 'mandal');
      const districtUnit = mandals[0]?.parent_id ?? top.find((r) => r.level === 'district')?.id ?? null;
      if (districtUnit) add(districtUnit, local(locale, s.district.name_en, s.district.name_te), 'district');
      for (const m of mandals) add(m.id, local(locale, m.name_en, m.name_te), 'mandal');
      continue;
    }
    add(a.scope_geo_unit_id, local(locale, a.scope_name_en, a.scope_name_te), a.scope_level ?? 'unit');
    if (a.scope_level === 'mandal') {
      for (const v of (await districtGeo(s.be, s.district.code, a.scope_geo_unit_id)).filter((r) => r.level === 'village')) {
        add(v.id, local(locale, v.name_en, v.name_te), 'village');
      }
    }
  }
  return [...out.values()];
}

/** Subjects a visit may name on the phone (IFC clusters, CHC centres, project units the user can read; at most 50 each). */
export async function phoneSubjects(be: Backend, district: string, locale: string): Promise<SubjectChoice[]> {
  const types = ['ifc_cluster', 'chc_centre', 'project_unit'] as const;
  const lists = await Promise.all(types.map(async (type) => ({
    type, rows: subjectOptionSchema.array().parse(await be.rpc('field_subject_options', { p_district_code: district, p_subject_type: type, p_search: null })),
  })));
  return lists.flatMap(({ type, rows }) => rows.map((r) => ({
    type, id: r.id, name: local(locale, r.name_en, r.name_te), place: local(locale, r.place_name_en, r.place_name_te),
  })));
}

/** Published field-report forms the user may send (IFC consolidation needs the portal's pull-in of accepted reports). */
export async function phoneForms(be: Backend, district: string, locale: string): Promise<PhoneForm[]> {
  const rows = fieldFormSchema.array().parse(await be.rpc('field_forms', { p_district_code: district }));
  return rows.filter((f) => f.can_submit && f.purpose === 'field_report').map((f) => ({
    formKey: f.form_key, versionId: f.version_id, title: local(locale, f.title_en, f.title_te),
    description: f.description_en ? local(locale, f.description_en, f.description_te) : null, isSample: f.is_sample, definition: f.definition,
  }));
}

/** The user's own open tasks (owner: themselves or their group), soonest first, for the Today card. */
export async function phoneTasks(be: Backend, district: string, locale: string, limit = 12): Promise<PhoneTask[]> {
  const rows = taskRowSchema.array().parse(await be.rpc('work_tasks', { p_district_code: district, p_scope: 'mine', p_id: null }));
  return rows
    .filter((t) => t.my_part === 'owner' && (t.status === 'open' || t.status === 'in_progress' || t.status === 'blocked'))
    .sort((a, b) => a.due_on.localeCompare(b.due_on))
    .slice(0, limit)
    .map((t) => ({
      id: t.id, title: local(locale, t.title_en, t.title_te), dueOn: t.due_on, bucket: t.bucket, status: t.status,
      place: local(locale, t.place_name_en, t.place_name_te), formKey: t.form_key,
      periodKey: t.period_key && /^\d{4}-\d{2}$/.test(t.period_key) ? t.period_key : null,
      milestone: t.source_type === 'milestone', canMarkDone: t.can_status && !closesBySource(t),
    }));
}
