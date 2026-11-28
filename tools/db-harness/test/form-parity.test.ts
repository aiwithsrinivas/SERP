import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import type { PGlite } from '@electric-sql/pglite';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { freshDatabase } from '../src/database.ts';
import { repoRoot } from '../src/paths.ts';

/**
 * The SQL validators against the shared parity fixture (DATABASE_DESIGN §7.4.1): config.form_definition_problem,
 * config.form_answer_errors and config.form_translation_gaps must give exactly the results packages/db/test/form-parity.test.ts
 * checks for @serp/db/forms. Migrations only (no seeds needed).
 */
interface Fixture {
  named: Record<string, unknown>;
  definitions: { name: string; definition: unknown; valid: boolean }[];
  answers: { name: string; definition: string; answers: Record<string, unknown>; complete: boolean; errors: Record<string, string> }[];
  gaps: { name: string; definition: unknown; gaps: string[] }[];
}
const fixture = JSON.parse(readFileSync(join(repoRoot, 'packages', 'db', 'test', 'fixtures', 'form-parity.json'), 'utf8')) as Fixture;
const resolve = (d: unknown) => (typeof d === 'string' ? fixture.named[d] : d);

let db: PGlite;
beforeAll(async () => {
  db = await freshDatabase({ seed: false, cache: true });
}, 180_000);
afterAll(async () => {
  await db?.close();
});

const one = async <T>(sql: string, params: unknown[]): Promise<T> => (await db.query<{ r: T }>(sql, params)).rows[0]!.r;

describe('definitions (config.form_definition_problem)', () => {
  for (const c of fixture.definitions) {
    it(`${c.valid ? 'accepts' : 'refuses'}: ${c.name}`, async () => {
      const problem = await one<string | null>('select config.form_definition_problem($1::jsonb) as r', [JSON.stringify(c.definition)]);
      expect(problem === null, String(problem)).toBe(c.valid);
    });
  }
});

describe('answers (config.form_answer_errors)', () => {
  for (const c of fixture.answers) {
    it(c.name, async () => {
      const errors = await one<Record<string, string>>('select config.form_answer_errors($1::jsonb, $2::jsonb, $3::boolean) as r',
        [JSON.stringify(resolve(c.definition)), JSON.stringify(c.answers), c.complete]);
      expect(errors).toEqual(c.errors);
    });
  }
});

describe('Telugu gaps (config.form_translation_gaps)', () => {
  for (const c of fixture.gaps) {
    it(c.name, async () => {
      expect(await one<string[]>('select config.form_translation_gaps($1::jsonb) as r', [JSON.stringify(resolve(c.definition))])).toEqual(c.gaps);
    });
  }
});
