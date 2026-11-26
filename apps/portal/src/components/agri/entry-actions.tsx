'use client';

import { useActionState, useId } from 'react';
import { useFormStatus } from 'react-dom';
import { useTranslations } from 'next-intl';
import { Notice } from '@/components/notice';
import { removeChcAction, verifyChcAction, type AgriFormState } from '@/app/actions/chc';
import { removeIfcAction, verifyIfcAction } from '@/app/actions/ifc';

type Module = 'chc' | 'ifc';

function Pending({ children, className, label }: { children: string; className: string; label?: string }) {
  const { pending } = useFormStatus();
  return <button type="submit" className={className} disabled={pending} aria-busy={pending} aria-label={label}>{children}</button>;
}

function Hidden({ district, itemType, id, back }: { district: string; itemType: string; id: string; back: string }) {
  return (
    <>
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="itemType" value={itemType} />
      <input type="hidden" name="id" value={id} />
      <input type="hidden" name="back" value={back} />
    </>
  );
}

/** Verify one reported entry (trust ladder reported → verified). Shown only to holders of the verify permission. */
export function VerifyButton({ module, district, itemType, id, back, title, compact = true }: {
  module: Module; district: string; itemType: string; id: string; back: string; title: string; compact?: boolean;
}) {
  const t = useTranslations('chc.shared');
  const [state, run] = useActionState<AgriFormState, FormData>(module === 'chc' ? verifyChcAction : verifyIfcAction, {});
  return (
    <form action={run} className="inline-grid gap-1">
      <Hidden district={district} itemType={itemType} id={id} back={back} />
      <Pending className={`btn btn-primary${compact ? ' btn-sm' : ''}`} label={compact ? t('verifyLabel', { title }) : undefined}>{t('verify')}</Pending>
      {state.error ? <Notice tone="error">{t('verifyFailed')}</Notice> : null}
    </form>
  );
}

/** Remove a wrong entry with a reason (soft delete, written to the audit log). Shown only to holders of the update permission. */
export function RemoveButton({ module, district, itemType, id, back, title }: {
  module: Module; district: string; itemType: string; id: string; back: string; title: string;
}) {
  const t = useTranslations();
  const [state, run] = useActionState<AgriFormState, FormData>(module === 'chc' ? removeChcAction : removeIfcAction, {});
  const reasonId = useId();
  return (
    <details className="inline-form" open={Boolean(state.error)}>
      <summary className="btn btn-ghost btn-sm" aria-label={t('chc.shared.removeLabel', { title })}>{t('chc.shared.remove')}</summary>
      <form action={run} className="mt-2 grid gap-2">
        <Hidden district={district} itemType={itemType} id={id} back={back} />
        <label htmlFor={reasonId} className="text-sm font-medium">{t('chc.shared.reason')}</label>
        <textarea id={reasonId} name="reason" className="input" rows={2} maxLength={500} required
          aria-invalid={state.fields?.reason ? true : undefined} />
        {state.fields?.reason ? <p className="field-error">{t(state.fields.reason)}</p> : null}
        {state.error && !state.fields ? <Notice tone="error">{t(state.error)}</Notice> : null}
        <Pending className="btn btn-danger btn-sm w-fit">{t('chc.shared.confirmRemove')}</Pending>
      </form>
    </details>
  );
}
