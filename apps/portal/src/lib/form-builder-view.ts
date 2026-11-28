import type { FormListRow } from '@serp/db/form-builder';

/**
 * Display helpers of the Forms screens (form builder; DATABASE_DESIGN §7.4.1). Pure: unit-tested in
 * test/form-builder-forms.test.ts.
 */
export type FormStatus = 'off' | 'published' | 'draft' | 'retired' | 'none';

/** One status per form for the list: switched off, else published (a version is offered), else a draft, else retired. */
export function statusOf(r: Pick<FormListRow, 'active' | 'published_version' | 'draft_version' | 'latest_status'>): FormStatus {
  if (!r.active) return 'off';
  if (r.published_version !== null) return 'published';
  if (r.draft_version !== null) return 'draft';
  return r.latest_status === 'retired' ? 'retired' : 'none';
}

export const STATUS_TONE: Record<FormStatus, 'ok' | 'warn' | 'muted'> = { off: 'muted', published: 'ok', draft: 'warn', retired: 'muted', none: 'muted' };
export const VERSION_TONE = { draft: 'warn', published: 'ok', retired: 'muted' } as const;
