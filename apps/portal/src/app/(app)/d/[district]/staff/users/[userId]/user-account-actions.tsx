'use client';

import { useActionState } from 'react';
import { useTranslations } from 'next-intl';
import { Notice } from '@/components/notice';
import { SubmitButton } from '@/components/submit-button';
import { TemporaryPassword } from '@/components/temporary-password';
import { resetPasswordAction, setUserStatusAction, type UserActionState } from '../../user-actions';

/** Reset password and Deactivate / Reactivate. Shown only when the database says the viewer may manage the account. */
export function UserAccountActions({ district, userId, email, status }: {
  district: string; userId: string; email: string; status: 'invited' | 'active' | 'suspended';
}) {
  const t = useTranslations('users');
  const tr = useTranslations();
  // The previous state (which may hold a temporary password) is never sent back to the server.
  const [reset, resetAction] = useActionState<UserActionState, FormData>((_prev, formData) => resetPasswordAction({}, formData), {});
  const [change, statusAction] = useActionState<UserActionState, FormData>(setUserStatusAction, {});
  const suspended = status === 'suspended';
  return (
    <div className="grid gap-5">
      {status === 'active' ? (
        <section className="card grid gap-3 p-5" aria-labelledby="reset-title">
          <h2 id="reset-title" className="text-lg font-semibold">{t('reset.title')}</h2>
          <p className="text-sm text-muted">{t('reset.body')}</p>
          {reset.error ? <Notice tone="error">{tr(reset.error)}</Notice> : null}
          {reset.done === 'reset' && reset.temporaryPassword ? (
            <div className="grid gap-3" data-testid="password-reset-done">
              <p className="text-sm">{t('reset.done', { email })}</p>
              <TemporaryPassword value={reset.temporaryPassword} />
            </div>
          ) : (
            <form action={resetAction}>
              <input type="hidden" name="district" value={district} />
              <input type="hidden" name="userId" value={userId} />
              <SubmitButton className="btn btn-primary w-fit">{t('reset.submit')}</SubmitButton>
            </form>
          )}
        </section>
      ) : null}

      {status === 'invited' ? null : <section className="card grid gap-3 p-5" aria-labelledby="status-title">
        <h2 id="status-title" className="text-lg font-semibold">{suspended ? t('status.reactivateTitle') : t('status.deactivateTitle')}</h2>
        <p className="text-sm text-muted">{suspended ? t('status.reactivateBody') : t('status.deactivateBody')}</p>
        {change.error ? <Notice tone="error">{tr(change.error)}</Notice> : null}
        {change.done && change.done !== 'reset' ? <Notice tone="ok">{t(`status.${change.done}`)}</Notice> : null}
        <form action={statusAction}>
          <input type="hidden" name="district" value={district} />
          <input type="hidden" name="userId" value={userId} />
          <input type="hidden" name="status" value={suspended ? 'active' : 'suspended'} />
          <SubmitButton className={suspended ? 'btn btn-primary w-fit' : 'btn btn-danger w-fit'}>
            {suspended ? t('status.reactivate') : t('status.deactivate')}
          </SubmitButton>
        </form>
      </section>}
    </div>
  );
}
