import { z } from 'zod';

/**
 * Shared pieces of the CHC and IFC result schemas (DATABASE_DESIGN §14.4.1, §14.5.1). Client-safe: zod only.
 * Dates arrive as strings (PostgREST) or Date objects (PGlite); numerics and bigints as numbers, strings or bigints.
 */
export const isoDateTime = z.union([z.string(), z.date()]).transform((v) => (typeof v === 'string' ? new Date(v).toISOString() : v.toISOString()));
export const isoDate = z.union([z.string(), z.date()]).transform((v) => (typeof v === 'string' ? v.slice(0, 10) : v.toISOString().slice(0, 10)));
export const opt = <T extends z.ZodType>(t: T) => t.nullable().optional().transform((v) => v ?? null);
export const text = opt(z.string());
export const uuid = z.string().uuid();
/** A number from a numeric / bigint column (never coerces null to 0). */
export const num = z.union([z.number(), z.string(), z.bigint()]).transform((v, ctx) => {
  const n = Number(v);
  if (!Number.isFinite(n)) {
    ctx.addIssue({ code: 'custom', message: 'not a number' });
    return z.NEVER;
  }
  return n;
});
export const optNum = opt(num);

/** Trust ladder (ADR-08). Slice 1 reaches reported and verified only; the other levels exist in the enum. */
export const TRUST_LEVELS = ['reference', 'reported', 'verified', 'approved', 'published'] as const;
export type TrustLevel = (typeof TRUST_LEVELS)[number];

/** Columns every CHC / IFC register row returns: trust, verifier, optimistic lock, last editor. */
export const registerColumns = {
  trust_level: z.enum(TRUST_LEVELS),
  verified_at: opt(isoDateTime),
  verified_by_name: text,
  last_changed_by_me: z.boolean().nullable().transform((v) => v === true),
  row_version: z.coerce.number().int(),
  updated_at: isoDateTime,
  updated_by_name: text,
};

export const savedRowSchema = z.object({ saved_id: uuid });
export type SavedRow = z.infer<typeof savedRowSchema>;

export const historyEventSchema = z.object({
  item_type: z.string(),
  item_id: uuid,
  at: isoDateTime,
  event: z.enum(['created', 'edited', 'verified', 'removed']),
  fields: z.array(z.string()).nullable().transform((v) => v ?? []),
  note: text,
  actor_name: text,
});
export type HistoryEvent = z.infer<typeof historyEventSchema>;

export const districtHeadSchema = z.object({ id: uuid, code: z.string(), name_en: z.string(), name_te: text, status: z.string() });

/** Districts-wide can flags of the overview functions. */
export const canSchema = z.object({ create_district: z.boolean(), update_district: z.boolean(), verify_district: z.boolean() });
