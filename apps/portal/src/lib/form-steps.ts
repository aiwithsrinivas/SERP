import { answerErrors, visibleKeys, type AnswerErrors, type FormDefinition } from '@serp/db/forms';

/**
 * Pure helpers of the form renderer (components/field/form-renderer.tsx), kept apart so the field app can reuse them
 * without React and so they are unit-tested (test/field.test.ts).
 */
type Raw = Record<string, unknown>;

/** Text typed in a number box as the answer: a JSON number when it parses (Indian commas and ₹ allowed), else the text. */
export function numberFromInput(v: string): number | string | undefined {
  const t = v.replace(/[,\s₹]/g, '');
  if (t === '') return undefined;
  const n = Number(t);
  return Number.isFinite(n) ? n : v;
}

/** Indexes of the sections that still have a visible question (steps skip the others). */
export function visibleSections(def: FormDefinition, answers: Raw): number[] {
  const shown = visibleKeys(def, answers);
  return def.sections.map((s, i) => (s.fields.some((f) => shown.has(f.key)) ? i : -1)).filter((i) => i >= 0);
}

/** Errors of one section as if it were sent (Next checks only the current step). */
export function sectionErrors(def: FormDefinition, answers: Raw, index: number): AnswerErrors {
  const keys = new Set(def.sections[index]?.fields.map((f) => f.key) ?? []);
  return Object.fromEntries(Object.entries(answerErrors(def, answers, true)).filter(([k]) => keys.has(k))) as AnswerErrors;
}
