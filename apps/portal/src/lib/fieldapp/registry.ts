import { z } from 'zod';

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
 * To register a kind after the merge (visits, reports, task completion): set `rpc`, `permission` and `toArgs` to the real
 * function, add the RPC to the portal catalogue (@serp/db), set `enabled: true`. The phone screens for those kinds come
 * with their slices (the shared form renderer); the outbox, sync route, log and monitor need no change.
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

/** Generic payload of the kinds that arrive with their own slices (validated again by their functions). */
const genericPayload = z.object({ title: shortText(200) }).catchall(z.unknown());
type GenericPayload = z.infer<typeof genericPayload>;
const notWired = (): Applied => {
  throw new Error('fieldapp: this kind is not wired yet');
};

/**
 * Typed stubs, disabled until their functions exist (field visits, reports, task completion). The names below are
 * PLACEHOLDERS for the lead to replace at the merge with the real function and permission names of those slices.
 */
const stub = (kind: OutboxKind, rpc: string, permission: string): OutboxKindDef<GenericPayload> => ({
  kind, enabled: false, rpc, permission, labelKey: `kinds.${kind}`, payload: genericPayload,
  toArgs: () => {
    throw new Error(`fieldapp: ${kind} is not wired yet`);
  },
  interpret: notWired,
});

export const OUTBOX_REGISTRY: { readonly [K in OutboxKind]: OutboxKindDef<K extends 'proj_event' ? ProjEventPayload : GenericPayload> } = {
  proj_event: projEvent,
  field_visit: stub('field_visit', 'field_save_visit', 'field.visit.create'),
  field_report: stub('field_report', 'field_submit_report', 'field.report.create'),
  task_done: stub('task_done', 'work_complete_task', 'work.task.update'),
};

export function isOutboxKind(v: unknown): v is OutboxKind {
  return typeof v === 'string' && (OUTBOX_KINDS as readonly string[]).includes(v);
}

/**
 * Optional modules the phone's Today screen looks for (capability check by function name): the tasks module of the
 * parallel slice. The card is hidden until the function exists.
 */
export const OPTIONAL_FUNCTIONS = { tasks: 'work_my_tasks' } as const;

/** Every function name the capability check asks the database about. */
export function capabilityFunctionNames(): string[] {
  return [...new Set([...OUTBOX_KINDS.map((k) => OUTBOX_REGISTRY[k].rpc), ...Object.values(OPTIONAL_FUNCTIONS)])];
}

/** Field app version reported to the sync log (bump with each field-app release). */
export const FIELD_APP_VERSION = '0.1.0';
