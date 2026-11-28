import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { answerErrors, formDefinitionSchema, todayIst, translationGaps, type FormDefinition } from '../src/forms';

/**
 * The TypeScript validators against the shared parity fixture (DATABASE_DESIGN §7.4.1). The same file is run against the
 * SQL functions in tools/db-harness/test/form-parity.test.ts, so both implementations give exactly these results.
 */
interface Fixture {
  named: Record<string, unknown>;
  definitions: { name: string; definition: unknown; valid: boolean }[];
  answers: { name: string; definition: string; answers: Record<string, unknown>; complete: boolean; errors: Record<string, string> }[];
  gaps: { name: string; definition: unknown; gaps: string[] }[];
}
const fixture = JSON.parse(readFileSync(join(import.meta.dirname, 'fixtures', 'form-parity.json'), 'utf8')) as Fixture;
const resolve = (d: unknown) => (typeof d === 'string' ? fixture.named[d] : d) as FormDefinition;

describe('definitions (formDefinitionSchema = config.form_definition_problem)', () => {
  for (const c of fixture.definitions) {
    it(`${c.valid ? 'accepts' : 'refuses'}: ${c.name}`, () => {
      expect(formDefinitionSchema.safeParse(c.definition).success).toBe(c.valid);
    });
  }
});

describe('answers (answerErrors = config.form_answer_errors)', () => {
  for (const c of fixture.answers) {
    it(c.name, () => {
      const def = formDefinitionSchema.parse(resolve(c.definition));
      expect(answerErrors(def, c.answers, c.complete, todayIst())).toEqual(c.errors);
    });
  }
});

describe('Telugu gaps (translationGaps = config.form_translation_gaps)', () => {
  for (const c of fixture.gaps) {
    it(c.name, () => {
      const def = formDefinitionSchema.parse(resolve(c.definition));
      expect(translationGaps(def)).toEqual(c.gaps);
    });
  }
});
