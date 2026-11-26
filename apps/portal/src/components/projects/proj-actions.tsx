'use client';

import { useActionState, useId } from 'react';
import { useFormStatus } from 'react-dom';
import { useTranslations } from 'next-intl';
import { Notice } from '@/components/notice';
import { endLinkAction, reviewEventAction, setDelayReasonAction, type ProjFormState } from '@/app/actions/projects';

function Pending({ children, className, label, name, value }: { children: string; className: string; label?: string; name?: string; value?: string }) {
  const { pending } = useFormStatus();
  return <button type="submit" className={className} disabled={pending} aria-busy={pending} aria-label={label} name={name} value={value}>{children}</button>;
}

/** Accept or return a pending event (returning needs a note). Shown only to holders of proj.event.review, never to the author. */
export function ReviewButtons({ district, id, back, title }: { district: string; id: string; back: string; title: string }) {
  const t = useTranslations();
  const [state, run] = useActionState<ProjFormState, FormData>(reviewEventAction, {});
  const noteId = useId();
  return (
    <div className="row-actions" data-testid="review-actions">
      <form action={run}>
        <input type="hidden" name="district" value={district} />
        <input type="hidden" name="id" value={id} />
        <input type="hidden" name="back" value={back} />
        <input type="hidden" name="decision" value="accept" />
        <Pending className="btn btn-primary btn-sm" label={t('projects.review.acceptLabel', { title })}>{t('projects.review.accept')}</Pending>
      </form>
      <details className="inline-form" open={Boolean(state.fields?.note || state.error)}>
        <summary className="btn btn-ghost btn-sm" aria-label={t('projects.review.returnLabel', { title })}>{t('projects.review.return')}</summary>
        <form action={run} className="mt-2 grid gap-2">
          <input type="hidden" name="district" value={district} />
          <input type="hidden" name="id" value={id} />
          <input type="hidden" name="back" value={back} />
          <input type="hidden" name="decision" value="return" />
          <label htmlFor={noteId} className="text-sm font-medium">{t('projects.review.note')}</label>
          <textarea id={noteId} name="note" className="input" rows={2} maxLength={1000} required aria-invalid={state.fields?.note ? true : undefined} />
          {state.fields?.note ? <p className="field-error">{t(state.fields.note)}</p> : null}
          <Pending className="btn btn-danger btn-sm w-fit">{t('projects.review.confirmReturn')}</Pending>
        </form>
      </details>
      {state.error && !state.fields ? <Notice tone="error">{t(state.error)}</Notice> : null}
    </div>
  );
}

/** Delay reason of a late or overdue milestone. Shown only to holders of the update permission of its subject. */
export function DelayReasonForm({ district, milestoneId, back, title, reasons, current, note }: {
  district: string; milestoneId: string; back: string; title: string; reasons: { value: string; label: string }[];
  current: string | null; note: string | null;
}) {
  const t = useTranslations();
  const [state, run] = useActionState<ProjFormState, FormData>(setDelayReasonAction, {});
  const reasonId = useId();
  const noteId = useId();
  return (
    <details className="inline-form" open={Boolean(state.error)}>
      <summary className="btn btn-ghost btn-sm" aria-label={t('projects.milestones.reasonLabel', { title, action: current ? t('projects.milestones.changeReason') : t('projects.milestones.giveReason') })}>
        {current ? t('projects.milestones.changeReason') : t('projects.milestones.giveReason')}
      </summary>
      <form action={run} className="mt-2 grid gap-2">
        <input type="hidden" name="district" value={district} />
        <input type="hidden" name="milestoneId" value={milestoneId} />
        <input type="hidden" name="back" value={back} />
        <label htmlFor={reasonId} className="text-sm font-medium">{t('projects.fields.reason')}</label>
        <select id={reasonId} name="reasonCode" className="input" defaultValue={current ?? ''}>
          <option value="">—</option>
          {reasons.map((r) => <option key={r.value} value={r.value}>{r.label}</option>)}
        </select>
        <label htmlFor={noteId} className="text-sm font-medium">{t('projects.fields.note')}</label>
        <textarea id={noteId} name="note" className="input" rows={2} maxLength={1000} defaultValue={note ?? ''} />
        {state.error ? <Notice tone="error">{t(state.error)}</Notice> : null}
        <Pending className="btn btn-primary btn-sm w-fit">{t('projects.shared.save')}</Pending>
      </form>
    </details>
  );
}

/** End a current link today (it stays as history). */
export function EndLinkButton({ district, id, back, title }: { district: string; id: string; back: string; title: string }) {
  const t = useTranslations();
  const [state, run] = useActionState<ProjFormState, FormData>(endLinkAction, {});
  return (
    <form action={run} className="inline-grid gap-1">
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="id" value={id} />
      <input type="hidden" name="back" value={back} />
      <Pending className="btn btn-ghost btn-sm" label={t('projects.links.endLabel', { title })}>{t('projects.links.end')}</Pending>
      {state.error ? <Notice tone="error">{t(state.error)}</Notice> : null}
    </form>
  );
}
