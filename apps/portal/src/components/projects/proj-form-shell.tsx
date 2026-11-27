'use client';

import Link from 'next/link';
import type { ReactNode } from 'react';
import { useTranslations } from 'next-intl';
import { Notice } from '@/components/notice';
import type { ProjFormState } from '@/app/actions/projects';

/** Translates a field's error key from the action state (null when the field is fine). */
export function useProjFieldError(state: ProjFormState) {
  const t = useTranslations();
  return (name: string) => (state.fields?.[name] ? t(state.fields[name]) : null);
}

/**
 * Common frame of the project-spine forms: the refusal as a plain message, hidden identity fields (district, id, row version
 * for "someone else saved first") and Save / Cancel.
 */
export function ProjFormShell({ state, pending, district, item, cancelHref, hidden, note, saveLabel, children }: {
  state: ProjFormState; pending: boolean; district: string; item: { id: string; row_version: number } | null; cancelHref: string;
  hidden?: Record<string, string | null | undefined>; note?: string; saveLabel?: string; children: ReactNode;
}) {
  const t = useTranslations('projects.shared');
  const tAll = useTranslations();
  return (
    <>
      {state.error ? <Notice tone="error">{tAll(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      {Object.entries(hidden ?? {}).map(([k, v]) => (v ? <input key={k} type="hidden" name={k} value={v} /> : null))}
      {item ? (
        <>
          <input type="hidden" name="id" value={item.id} />
          <input type="hidden" name="rowVersion" value={String(item.row_version)} />
        </>
      ) : null}
      <div className="grid min-w-0 gap-4">
        {children}
        {note ? <p className="text-sm text-muted">{note}</p> : null}
        <div className="flex flex-wrap gap-3">
          <button type="submit" className="btn btn-primary" disabled={pending} aria-busy={pending}>{saveLabel ?? t('save')}</button>
          <Link href={cancelHref} className="btn btn-ghost">{t('cancel')}</Link>
        </div>
      </div>
    </>
  );
}
