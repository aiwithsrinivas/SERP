'use client';

import { useActionState } from 'react';
import { useTranslations } from 'next-intl';
import { Field } from '@/components/field';
import { Notice } from '@/components/notice';
import { SubmitButton } from '@/components/submit-button';
import { acceptInviteAction, type FormState } from '../../actions';

const PASSWORD_ERRORS = ['password_too_short', 'password_too_long', 'password_needs_mix'];

export function AcceptForm({ token, defaultName }: { token: string; defaultName: string }) {
  const t = useTranslations('auth');
  const [state, action] = useActionState<FormState, FormData>(acceptInviteAction, {});
  const e = state.error;
  const nameError = e === 'name_required' ? t('errors.name_required') : null;
  const pwError = e && PASSWORD_ERRORS.includes(e) ? t(`errors.${e}`) : null;
  const confirmError = e === 'password_mismatch' ? t('errors.password_mismatch') : null;
  const formError = e && !nameError && !pwError && !confirmError ? (e.startsWith('invite.') ? t(e) : t(`errors.${e}`)) : null;
  return (
    <form action={action} className="grid gap-4" noValidate>
      {formError ? <Notice tone="error">{formError}</Notice> : null}
      <input type="hidden" name="token" value={token} />
      <Field id="fullName" name="fullName" label={t('invite.fullName')} autoComplete="name" required maxLength={200}
        defaultValue={defaultName} error={nameError} />
      <Field id="password" name="password" type="password" label={t('invite.password')} hint={t('reset.policy')}
        autoComplete="new-password" required minLength={12} error={pwError} />
      <Field id="confirm" name="confirm" type="password" label={t('invite.confirm')} autoComplete="new-password" required error={confirmError} />
      <SubmitButton>{t('invite.submit')}</SubmitButton>
    </form>
  );
}
