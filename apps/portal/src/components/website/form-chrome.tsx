'use client';

import type { ReactNode } from 'react';
import { useTranslations } from 'next-intl';
import type { ContentStatus } from '@serp/db/website';
import { Notice } from '@/components/notice';
import type { WebsiteFormState } from '@/app/actions/website';

export interface EditableItem {
  id: string;
  row_version: number;
  status: ContentStatus;
}

/** Translates a field's error key from the action state (null when the field is fine). */
export function useFieldError(state: WebsiteFormState) {
  const t = useTranslations();
  return (name: string) => (state.fields?.[name] ? t(state.fields[name]) : null);
}

function IntentButtons({ status, pending }: { status: ContentStatus | null; pending: boolean }) {
  const t = useTranslations('website.form');
  if (status === 'published') {
    return (
      <button type="submit" name="intent" value="draft" className="btn btn-primary w-fit" disabled={pending} aria-busy={pending}>{t('saveLive')}</button>
    );
  }
  return (
    <div className="flex flex-wrap gap-3">
      <button type="submit" name="intent" value="submit" className="btn btn-primary" disabled={pending} aria-busy={pending}>{t('saveSubmit')}</button>
      <button type="submit" name="intent" value="draft" className="btn btn-ghost" disabled={pending} aria-busy={pending}>{t('saveDraft')}</button>
    </div>
  );
}

/**
 * Common frame of every Website Manager edit form: the database refusal as a plain message, hidden identity fields
 * (district, id, row version for "someone else saved first"), what saving does to this status, the 5-minute note and the
 * save buttons. `readOnly` disables the whole form (the database would refuse the change anyway).
 */
export function FormChrome({ state, pending, district, item, readOnly, children }: {
  state: WebsiteFormState; pending: boolean; district: string; item: EditableItem | null; readOnly: boolean; children: ReactNode;
}) {
  const t = useTranslations();
  const warning = item?.status === 'approved' ? 'website.form.approvedWarning'
    : item?.status === 'published' ? 'website.form.publishedWarning'
      : item?.status === 'withdrawn' ? 'website.form.withdrawnWarning' : null;
  return (
    <>
      {state.error ? <Notice tone="error">{t(state.error)}</Notice> : null}
      {readOnly ? <Notice tone="info">{t('website.form.readOnly')}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      {item ? (
        <>
          <input type="hidden" name="id" value={item.id} />
          <input type="hidden" name="rowVersion" value={String(item.row_version)} />
        </>
      ) : null}
      <fieldset disabled={readOnly} className="grid min-w-0 gap-4">
        {children}
        {!readOnly && warning ? <Notice tone="warn">{t(warning)}</Notice> : null}
        <p className="text-sm text-muted">{t('website.liveNote')}</p>
        {!readOnly ? <IntentButtons status={item?.status ?? null} pending={pending} /> : null}
      </fieldset>
    </>
  );
}
