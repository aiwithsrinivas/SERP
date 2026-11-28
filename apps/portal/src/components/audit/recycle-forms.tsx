'use client';

import { useActionState, useId, useState } from 'react';
import { useFormStatus } from 'react-dom';
import { useTranslations } from 'next-intl';
import { Notice } from '@/components/notice';
import { deleteProductAction, purgeAction, restoreAction, type RecycleFormState } from '@/app/actions/recycle';

function Submit({ children, className, disabled = false }: { children: string; className: string; disabled?: boolean }) {
  const { pending } = useFormStatus();
  return <button type="submit" className={className} disabled={pending || disabled} aria-busy={pending}>{children}</button>;
}

/** "Restore" on a recycle bin card: an optional reason, then the database decides (portal.recycle_restore). */
export function RestoreForm({ district, table, id, title }: { district: string; table: string; id: string; title: string }) {
  const t = useTranslations();
  const [state, run] = useActionState<RecycleFormState, FormData>(restoreAction, {});
  const reasonId = useId();
  return (
    <details className="inline-form au-form" open={Boolean(state.error)} data-testid="recycle-restore">
      <summary className="btn btn-primary btn-sm" aria-label={t('recycleBin.restore.label', { title })}>{t('recycleBin.restore.button')}</summary>
      <form action={run} className="mt-2 grid gap-2">
        <input type="hidden" name="district" value={district} />
        <input type="hidden" name="table" value={table} />
        <input type="hidden" name="id" value={id} />
        <label htmlFor={reasonId} className="text-sm font-medium">{t('recycleBin.restore.reason')}</label>
        <textarea id={reasonId} name="reason" className="input" rows={2} maxLength={500} />
        <Submit className="btn btn-primary btn-sm w-fit">{t('recycleBin.restore.confirm')}</Submit>
        {state.error ? <Notice tone="error">{t(state.error)}</Notice> : null}
      </form>
    </details>
  );
}

/**
 * "Delete permanently" (Super Admin): the button stays disabled until the code is typed; the database checks the code,
 * the Super Admin and every foreign key again (portal.recycle_purge).
 */
export function PurgeForm({ district, table, id, title, code }: { district: string; table: string; id: string; title: string; code: string }) {
  const t = useTranslations();
  const [state, run] = useActionState<RecycleFormState, FormData>(purgeAction, {});
  const [typed, setTyped] = useState('');
  const codeId = useId();
  const introId = useId();
  return (
    <details className="inline-form au-form" open={Boolean(state.error)} data-testid="recycle-purge">
      <summary className="btn btn-danger btn-sm" aria-label={t('recycleBin.purge.label', { title })}>{t('recycleBin.purge.button')}</summary>
      <form action={run} className="mt-2 grid gap-2">
        <input type="hidden" name="district" value={district} />
        <input type="hidden" name="table" value={table} />
        <input type="hidden" name="id" value={id} />
        <p id={introId} className="text-sm">{t('recycleBin.purge.intro', { code })}</p>
        <label htmlFor={codeId} className="text-sm font-medium">{t('recycleBin.purge.code')}</label>
        <input id={codeId} name="confirm" className="input au-code" autoComplete="off" spellCheck={false} maxLength={20}
          aria-describedby={introId} value={typed} onChange={(e) => setTyped(e.target.value)} />
        <Submit className="btn btn-danger btn-sm w-fit" disabled={typed.trim() !== code}>{t('recycleBin.purge.confirm')}</Submit>
        {state.error ? <Notice tone="error">{t(state.error)}</Notice> : null}
      </form>
    </details>
  );
}

/** "Delete" on a product page (Website Manager): a draft or withdrawn product goes to the recycle bin with a reason. */
export function ProductDelete({ district, id }: { district: string; id: string }) {
  const t = useTranslations();
  const [state, run] = useActionState<RecycleFormState, FormData>(deleteProductAction, {});
  const reasonId = useId();
  return (
    <details className="inline-form au-form" open={Boolean(state.error)} data-testid="product-delete">
      <summary className="btn btn-danger btn-sm">{t('recycleBin.productDelete.button')}</summary>
      <form action={run} className="mt-2 grid gap-2">
        <input type="hidden" name="district" value={district} />
        <input type="hidden" name="id" value={id} />
        <label htmlFor={reasonId} className="text-sm font-medium">{t('recycleBin.productDelete.reason')}</label>
        <textarea id={reasonId} name="reason" className="input" rows={2} maxLength={500} required />
        <Submit className="btn btn-danger btn-sm w-fit">{t('recycleBin.productDelete.confirm')}</Submit>
        {state.error ? <Notice tone="error">{t(state.error)}</Notice> : null}
      </form>
    </details>
  );
}
