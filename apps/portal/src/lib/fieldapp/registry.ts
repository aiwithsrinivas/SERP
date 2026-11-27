import { z } from 'zod';
import { SUBJECT_TYPES, VISIT_PURPOSES, savedReportSchema, savedVisitSchema } from '@serp/db/field';
import { markedDoneSchema } from '@serp/db/work';

/**
 * THE registry of outbox kinds of the field app (MOBILE_ARCHITECTURE §3, §6; modules/fieldapp/README.md). One entry per
 * kind of action a phone may save offline and send later. Pure and client-safe: the phone uses `payload` to validate
 * before saving, the sync route (POST /f/api/sync) uses the same schema again and maps the payload to the arguments of a
 * security-invoker portal.* function, which runs with the user's own session (RLS and the module's guards decide).
 *
 * Every target function must be idempotent on `p_client_uuid` (a replay returns the existing row, never a second one).
 * A kind is offered only when the server's capability check says so (GET /f/api/capabilities): the entry is `enabled`,
 * its `rpc` is in the portal RPC catalogue, a function of that name exists in schema portal, and the user holds
 * `permission` in the district. Nothing is guessed from names on the phone.
 *
 * Registered kinds (Wave 3 wiring, OPEN_DECISIONS #273): project updates (proj_record_event), field visits
 * (field_save_visit), field reports sent from the phone (field_save_report with p_submit) and Mark done of a task without a
 * form (work_mark_done). A new kind: a security-invoker portal.* function idempotent on p_client_uuid, its entry in the
 * portal RPC catalogue (@serp/db), an entry here; the outbox, sync route, log and monitor need no change.
 */

export const OUTBOX_KINDS = ['proj_event', 'field_visit', 'field_report', 'task_done'] as const;
export type OutboxKind = (typeof OUTBOX_KINDS)[number];

/** What a portal.* function returned, reduced to what the outbox needs. */
export interface Applied {
  /** True when the server already had this client_uuid (nothing new was created). */
  duplicate: boolean;
  /** Id of the row created or matched (for the log and the phone's "Sent" list). */
  ref: string | null;
  /** Optional state shown on the phone (e.g. proj events: auto_accepted / pending review). */
  state: string | null;
}

export interface OutboxKindDef<P> {
  kind: OutboxKind;
  /** Off until the target function exists and is wired (the capability check also requires it to exist). */
  enabled: boolean;
  /** Name of the portal.* function (must be in the portal RPC catalogue to be callable). */
  rpc: string;
  /** Permission the user needs in the district for the phone to offer this kind. */
  permission: string;
  /** Message key under fieldApp.kinds for the phone's lists. */
  labelKey: string;
  payload: z.ZodType<P>;
  /** RPC arguments (all strings or null, as the catalogue expects). */
  toArgs(district: string, payload: P, clientUuid: string): Record<string, string | null>;
  /** Reads the function's result. */
  interpret(result: unknown): Applied;
}

const uuid = z.string().uuid();
const isoDay = z.string().regex(/^\d{4}-\d{2}-\d{2}$/);
const shortText = (max: number) => z.string().trim().max(max);

/** Project / entrepreneur update (portal.proj_record_event, already idempotent on client_uuid; DATABASE_DESIGN §14.1.2). */
export const projEventPayload = z.object({
  projectId: uuid,
  unitId: uuid.nullable(),
  kind: z.enum(['progress_update', 'issue', 'status_change']),
  toStage: z.string().trim().min(1).max(60).nullable(),
  note: shortText(300).nullable(),
  /** Day the work happened on the phone's calendar (IST); the server refuses a future day. */
  occurredOn: isoDay.nullable(),
  /** Shown on the phone only (subject title at the time of saving); never sent to the function. */
  title: shortText(200),
}).superRefine((p, ctx) => {
  if (p.kind === 'status_change' && !p.toStage) ctx.addIssue({ code: 'custom', path: ['toStage'], message: 'required' });
  if (p.kind !== 'status_change' && !p.note) ctx.addIssue({ code: 'custom', path: ['note'], message: 'required' });
});
export type ProjEventPayload = z.infer<typeof projEventPayload>;

const recordedEvent = z.array(z.object({ event_id: uuid, review_state: z.string(), duplicate: z.boolean() })).length(1);

const projEvent: OutboxKindDef<ProjEventPayload> = {
  kind: 'proj_event',
  enabled: true,
  rpc: 'proj_record_event',
  permission: 'proj.event.create',
  labelKey: 'kinds.proj_event',
  payload: projEventPayload,
  toArgs: (district, p, clientUuid) => ({
    p_district_code: district, p_project_id: p.projectId, p_unit_id: p.unitId, p_leg_id: null, p_kind: p.kind,
    p_to_stage: p.kind === 'status_change' ? p.toStage : null, p_occurred_on: p.occurredOn, p_note: p.note, p_reason_code: null,
    p_quantities: null, p_to_leg_id: null, p_client_uuid: clientUuid,
  }),
  interpret: (result) => {
    const row = recordedEvent.parse(result)[0]!;
    return { duplicate: row.duplicate, ref: row.event_id, state: row.review_state };
  },
};

// ---------------------------------------------------------------------------------------------
// Field visit (portal.field_save_visit, idempotent on client_uuid; DATABASE_DESIGN §8.2)
// ---------------------------------------------------------------------------------------------
const subjectType = z.enum(SUBJECT_TYPES);
/** Location kept only with the user's consent (SECURITY_DESIGN §6). Coarse points are rounded on the phone already. */
export const visitLocation = z.object({
  precision: z.enum(['coarse', 'exact']),
  latitude: z.number().min(-90).max(90),
  longitude: z.number().min(-180).max(180),
  accuracyM: z.number().min(0).max(100000).nullable(),
});
export type VisitLocation = z.infer<typeof visitLocation>;

/** Rounds a reading for storage: coarse to 0.01 degree (about 1 km, as the database does again), exact to 5 decimals. */
export function roundLocation(precision: VisitLocation['precision'], lat: number, lon: number, accuracy: number | null): VisitLocation {
  const d = precision === 'coarse' ? 100 : 100000;
  return {
    precision, latitude: Math.round(lat * d) / d, longitude: Math.round(lon * d) / d,
    accuracyM: accuracy === null || !Number.isFinite(accuracy) ? null : Math.min(100000, Math.round(Math.max(0, accuracy) * 10) / 10),
  };
}

export const fieldVisitPayload = z.object({
  visitedOn: isoDay,
  purpose: z.enum(VISIT_PURPOSES),
  notes: shortText(300).nullable(),
  /** The place (village, mandal or the district unit); with a subject the server uses the subject's own place. */
  geoUnitId: uuid.nullable(),
  subjectType: subjectType.nullable(),
  subjectId: uuid.nullable(),
  location: visitLocation.nullable(),
  taskId: uuid.nullable(),
  /** Shown on the phone only. */
  title: shortText(200),
}).superRefine((p, ctx) => {
  if ((p.subjectType === null) !== (p.subjectId === null)) ctx.addIssue({ code: 'custom', path: ['subjectId'], message: 'required' });
  if (p.subjectId === null && p.geoUnitId === null) ctx.addIssue({ code: 'custom', path: ['geoUnitId'], message: 'required' });
});
export type FieldVisitPayload = z.infer<typeof fieldVisitPayload>;

const num = (v: number | null | undefined) => (v === null || v === undefined ? null : String(v));

const fieldVisit: OutboxKindDef<FieldVisitPayload> = {
  kind: 'field_visit',
  enabled: true,
  rpc: 'field_save_visit',
  permission: 'field.visit.create',
  labelKey: 'kinds.field_visit',
  payload: fieldVisitPayload,
  toArgs: (district, p, clientUuid) => ({
    p_district_code: district, p_id: null, p_row_version: null, p_geo_unit_id: p.geoUnitId, p_subject_type: p.subjectType,
    p_subject_id: p.subjectId, p_visited_on: p.visitedOn, p_purpose: p.purpose, p_notes: p.notes,
    p_location_consent: p.location ? 'true' : 'false', p_location_precision: p.location?.precision ?? 'none',
    p_latitude: num(p.location?.latitude), p_longitude: num(p.location?.longitude), p_accuracy_m: num(p.location?.accuracyM),
    p_task_id: p.taskId, p_source: 'field_app', p_client_uuid: clientUuid,
  }),
  interpret: (result) => {
    const row = savedVisitSchema.array().length(1).parse(result)[0]!;
    return { duplicate: row.duplicate, ref: row.saved_id, state: null };
  },
};

// ---------------------------------------------------------------------------------------------
// Field report, sent (portal.field_save_report with p_submit; idempotent on client_uuid)
// ---------------------------------------------------------------------------------------------
export const fieldReportPayload = z.object({
  formVersionId: uuid,
  formKey: z.string().trim().min(1).max(120),
  periodStart: isoDay,
  periodEnd: isoDay,
  geoUnitId: uuid.nullable(),
  subjectType: subjectType.nullable(),
  subjectId: uuid.nullable(),
  /** Answers cleaned against the form version on the phone; the database checks them again (config.form_answer_errors). */
  answers: z.record(z.string(), z.unknown()),
  /** A form task the report completes (work.complete_from_report closes it on send). */
  taskId: uuid.nullable(),
  title: shortText(200),
}).superRefine((p, ctx) => {
  if ((p.subjectType === null) !== (p.subjectId === null)) ctx.addIssue({ code: 'custom', path: ['subjectId'], message: 'required' });
  if (p.subjectId === null && p.geoUnitId === null) ctx.addIssue({ code: 'custom', path: ['geoUnitId'], message: 'required' });
  if (p.periodEnd < p.periodStart) ctx.addIssue({ code: 'custom', path: ['periodEnd'], message: 'invalid' });
  if (JSON.stringify(p.answers).length > 200_000) ctx.addIssue({ code: 'custom', path: ['answers'], message: 'tooLong' });
});
export type FieldReportPayload = z.infer<typeof fieldReportPayload>;

const fieldReport: OutboxKindDef<FieldReportPayload> = {
  kind: 'field_report',
  enabled: true,
  rpc: 'field_save_report',
  permission: 'field.report.create',
  labelKey: 'kinds.field_report',
  payload: fieldReportPayload,
  toArgs: (district, p, clientUuid) => ({
    p_district_code: district, p_id: null, p_row_version: null, p_form_version_id: p.formVersionId, p_geo_unit_id: p.geoUnitId,
    p_subject_type: p.subjectType, p_subject_id: p.subjectId, p_period_start: p.periodStart, p_period_end: p.periodEnd,
    p_answers: JSON.stringify(p.answers), p_submit: 'true', p_task_id: p.taskId, p_visit_id: null, p_source: 'field_app',
    p_client_uuid: clientUuid,
  }),
  interpret: (result) => {
    const row = savedReportSchema.array().length(1).parse(result)[0]!;
    return { duplicate: row.duplicate, ref: row.report_id, state: row.status };
  },
};

// ---------------------------------------------------------------------------------------------
// Task done (portal.work_mark_done, idempotent on client_uuid; tasks without a form only)
// ---------------------------------------------------------------------------------------------
export const taskDonePayload = z.object({
  taskId: uuid,
  note: shortText(300).nullable(),
  title: shortText(200),
});
export type TaskDonePayload = z.infer<typeof taskDonePayload>;

const taskDone: OutboxKindDef<TaskDonePayload> = {
  kind: 'task_done',
  enabled: true,
  rpc: 'work_mark_done',
  permission: 'work.task.mine',
  labelKey: 'kinds.task_done',
  payload: taskDonePayload,
  toArgs: (district, p, clientUuid) => ({ p_district_code: district, p_id: p.taskId, p_note: p.note, p_client_uuid: clientUuid }),
  interpret: (result) => {
    const row = markedDoneSchema.array().length(1).parse(result)[0]!;
    return { duplicate: row.duplicate, ref: row.task_id, state: row.status };
  },
};

export const OUTBOX_REGISTRY: {
  readonly proj_event: OutboxKindDef<ProjEventPayload>;
  readonly field_visit: OutboxKindDef<FieldVisitPayload>;
  readonly field_report: OutboxKindDef<FieldReportPayload>;
  readonly task_done: OutboxKindDef<TaskDonePayload>;
} = {
  proj_event: projEvent,
  field_visit: fieldVisit,
  field_report: fieldReport,
  task_done: taskDone,
};

export function isOutboxKind(v: unknown): v is OutboxKind {
  return typeof v === 'string' && (OUTBOX_KINDS as readonly string[]).includes(v);
}

/**
 * Optional modules the phone's Today screen looks for (capability check by function name): the tasks module
 * (portal.work_tasks, scope "mine", is the list behind My tasks). The card is hidden when the function is not installed.
 */
export const OPTIONAL_FUNCTIONS = { tasks: 'work_tasks' } as const;

/** Every function name the capability check asks the database about. */
export function capabilityFunctionNames(): string[] {
  return [...new Set([...OUTBOX_KINDS.map((k) => OUTBOX_REGISTRY[k].rpc), ...Object.values(OPTIONAL_FUNCTIONS)])];
}

/** Field app version reported to the sync log (bump with each field-app release). */
export const FIELD_APP_VERSION = '0.2.0';
