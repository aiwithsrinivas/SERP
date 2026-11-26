/**
 * SQL literal encoding for generated seed files. Seeds are static files applied by `supabase db reset`,
 * so values are encoded as literals; every value goes through these functions (never concatenated raw).
 *
 * Strings use standard-conforming quoting: single quotes doubled, backslashes literal. The generated file
 * sets `standard_conforming_strings = on` so backslashes can never start an escape. NUL bytes (which
 * PostgreSQL text cannot hold) and lone surrogates are rejected.
 */

export type SqlValue = string | number | boolean | null | undefined;

export function sqlString(value: string): string {
  if (value.includes('\u0000')) throw new Error('SQL literal: NUL byte is not allowed');
  if (!value.isWellFormed()) throw new Error('SQL literal: string is not well-formed Unicode');
  return `'${value.replaceAll("'", "''")}'`;
}

export function sqlLiteral(value: SqlValue): string {
  if (value === null || value === undefined) return 'null';
  if (typeof value === 'boolean') return value ? 'true' : 'false';
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) throw new Error('SQL literal: number must be finite');
    return String(value);
  }
  return sqlString(value);
}

export function sqlTextArray(values: readonly string[]): string {
  return values.length === 0 ? `'{}'::text[]` : `array[${values.map(sqlString).join(', ')}]::text[]`;
}

export function sqlJsonb(value: unknown): string {
  return `${sqlString(JSON.stringify(value))}::jsonb`;
}

/** Quote an identifier only from a fixed allow-list pattern (schema/table/column names we own). */
export function sqlIdent(name: string): string {
  if (!/^[a-z_][a-z0-9_]*$/.test(name)) throw new Error(`SQL identifier not allowed: ${name}`);
  return name;
}

/** One VALUES row. */
export function sqlRow(values: readonly SqlValue[]): string {
  return `(${values.map(sqlLiteral).join(', ')})`;
}

export function chunk<T>(items: readonly T[], size: number): T[][] {
  const out: T[][] = [];
  for (let i = 0; i < items.length; i += size) out.push(items.slice(i, i + size));
  return out;
}
