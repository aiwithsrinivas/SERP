'use client';

import Link from 'next/link';
import type { ReactNode } from 'react';
import { useTranslations } from 'next-intl';
import type { TrustLevel } from '@serp/db/chc';
import { Notice } from '@/components/notice';
import type { AgriFormState } from '@/app/actions/chc';

export interface EditableEntry {
  id: string;
  row_version: number;
  trust_level: TrustLevel;
}

/** Translates a field's error key from the action state (null when the field is fine). */
export function useAgriFieldError(state: AgriFormState) {
  const t = useTranslations();
  return (name: string) => (state.fields?.[name] ? t(state.fields[name]) : null);
}

/**
 * Common frame of every CHC / IFC edit form: the refusal as a plain message, hidden identity fields (district, id, row
 * version for "someone else saved first"), the "saving resets verification" note and Save / Cancel.
 */
export function FormShell({ state, pending, district, item, cancelHref, hidden, children }: {
  state: AgriFormState; pending: boolean; district: string; item: EditableEntry | null; cancelHref: string;
  hidden?: Record<string, string>; children: ReactNode;
}) {
  const t = useTranslations();
  return (
    <>
      {state.error ? <Notice tone="error">{t(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      {Object.entries(hidden ?? {}).map(([k, v]) => <input key={k} type="hidden" name={k} value={v} />)}
      {item ? (
        <>
          <input type="hidden" name="id" value={item.id} />
          <input type="hidden" name="rowVersion" value={String(item.row_version)} />
        </>
      ) : null}
      <div className="grid min-w-0 gap-4">
        {children}
        {item?.trust_level === 'verified' ? <Notice tone="warn">{t('chc.shared.editResets')}</Notice> : null}
        <p className="text-sm text-muted">{t('chc.shared.reportedNote')}</p>
        <div className="flex flex-wrap gap-3">
          <button type="submit" className="btn btn-primary" disabled={pending} aria-busy={pending}>{t('chc.shared.save')}</button>
          <Link href={cancelHref} className="btn btn-ghost">{t('chc.shared.cancel')}</Link>
        </div>
      </div>
    </>
  );
}
