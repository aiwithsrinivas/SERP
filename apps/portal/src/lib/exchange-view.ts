import type { BatchStatus, ImportBatch, ImportTemplate } from '@serp/db/exchange';

/** Presentation helpers of the Data Exchange Centre (pure, unit-tested). */

export function formatBytes(bytes: number, locale: string): string {
  const fmt = new Intl.NumberFormat(locale === 'te' ? 'te-IN' : 'en-IN', { maximumFractionDigits: 1 });
  if (bytes < 1024) return `${fmt.format(bytes)} B`;
  if (bytes < 1024 * 1024) return `${fmt.format(bytes / 1024)} KB`;
  return `${fmt.format(bytes / (1024 * 1024))} MB`;
}

export const BATCH_TONE: Record<BatchStatus, 'ok' | 'warn' | 'bad' | 'info' | undefined> = {
  uploaded: 'info', validated: 'warn', committed: 'ok', rolled_back: 'bad', discarded: undefined,
};

/** The wizard steps and where a batch is: upload -> map -> validate -> review -> commit. */
export const STEPS = ['upload', 'map', 'validate', 'review', 'commit'] as const;
export type Step = (typeof STEPS)[number];
export function currentStep(status: BatchStatus): Step {
  if (status === 'uploaded') return 'map';
  if (status === 'validated') return 'review';
  return 'commit';
}

export function templateName(t: Pick<ImportTemplate, 'name_en' | 'name_te'> | Pick<ImportBatch, 'template_name_en' | 'template_name_te'>, locale: string): string {
  if ('name_en' in t) return (locale === 'te' && t.name_te) || t.name_en;
  return (locale === 'te' && t.template_name_te) || t.template_name_en;
}

/** Rows the commit would write: inserts and updates, plus conflicts decided as update or insert. */
export function rowsToWrite(counts: Record<string, unknown>, decided: { update: number; insert: number }): number {
  return Number(counts.insert ?? 0) + Number(counts.update ?? 0) + decided.update + decided.insert;
}
