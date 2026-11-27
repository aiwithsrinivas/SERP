import { createHash } from 'node:crypto';
import { sqlLiteral, sqlString } from '@serp/seed-gen';

/**
 * SQL building blocks for the demo pack. Every value goes through the seed generator's literal encoder (standard
 * conforming strings, NUL and malformed Unicode rejected); expressions that must be evaluated in the database (the
 * district id, a mandal of the district, today's date) are passed as `raw(...)` and are written only by this generator,
 * never from input.
 */

export class Raw {
  readonly sql: string;
  constructor(sql: string) {
    this.sql = sql;
  }
}

export const raw = (sql: string): Raw => new Raw(sql);

export type Val = string | number | boolean | null | Raw;

export function lit(value: Val): string {
  return value instanceof Raw ? value.sql : sqlLiteral(value);
}

/** text[] literal. */
export function textArray(values: readonly string[]): Raw {
  return raw(values.length === 0 ? `'{}'::text[]` : `array[${values.map(sqlString).join(', ')}]::text[]`);
}

/** jsonb literal. */
export function jsonb(value: unknown): Raw {
  return raw(`${sqlString(JSON.stringify(value))}::jsonb`);
}

/**
 * Stable UUID of a demo key: a name-based UUID (RFC 4122 version 3, MD5) of 'serp-demo:<key>', so ids are deterministic
 * across runs and databases and still pass strict UUID checks (Zod uuid(): version nibble 1-8, variant 8-b).
 */
export function demoId(key: string): string {
  const b = createHash('md5').update(`serp-demo:${key}`).digest();
  b[6] = (b[6]! & 0x0f) | 0x30;
  b[8] = (b[8]! & 0x3f) | 0x80;
  const hex = b.toString('hex');
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20, 32)}`;
}

export const uuidLit = (id: string): Raw => raw(`'${id}'::uuid`);

/**
 * INSERT of one row unless a row with that id already exists. The existence test comes before the insert (not
 * ON CONFLICT) so that a re-run fires no BEFORE trigger at all: the project spine re-checks stage transitions in its
 * BEFORE INSERT guard, which a second run must not do.
 */
export function insertIfMissing(table: string, id: string, cols: Record<string, Val>, extraGuard?: string): string {
  const names = ['id', ...Object.keys(cols)];
  const values = [`'${id}'::uuid`, ...Object.values(cols).map(lit)];
  const guard = `not exists (select 1 from ${table} x where x.id = '${id}'::uuid)${extraGuard ? ` and ${extraGuard}` : ''}`;
  return `  insert into ${table} (${names.join(', ')})\n  select ${values.join(', ')}\n   where ${guard};`;
}

/** Deterministic pseudo-random numbers (mulberry32) seeded from a string, so the generated files never change by chance. */
export function prng(seed: string): () => number {
  let a = createHash('sha256').update(seed).digest().readUInt32LE(0);
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export function intBetween(rand: () => number, lo: number, hi: number): number {
  return lo + Math.floor(rand() * (hi - lo + 1));
}

export const pad = (n: number, width: number): string => String(n).padStart(width, '0');
