'use client';

import { useActionState } from 'react';
import { useTranslations } from 'next-intl';
import { Field } from '@/components/field';
import { Notice } from '@/components/notice';
import { SubmitButton } from '@/components/submit-button';
import { changePasswordAction, type FormState } from '../actions';

const PASSWORD_ERRORS = ['password_too_short', 'password_too_long', 'password_needs_mix', 'change.same', 'change.weak'];

export function ChangePasswordForm() {
  const t = useTranslations();
  const [state, action] = useActionState<FormState, FormData>(changePasswordAction, {});
  const message = (key: string) => (key.startsWith('change.') ? t(`users.change.errors.${key.slice('change.'.length)}`) : t(`auth.errors.${key}`));
  const pwError = state.error && PASSWORD_ERRORS.includes(state.error) ? message(state.error) : null;
  const confirmError = state.error === 'password_mismatch' ? t('auth.errors.password_mismatch') : null;
  const formError = state.error && !pwError && !confirmError ? message(state.error) : null;
  return (
    <form action={action} className="grid gap-4" noValidate>
      {formError ? <Notice tone="error">{formError}</Notice> : null}
      <Field id="password" name="password" type="password" label={t('users.change.newPassword')} hint={t('users.change.policy')}
        autoComplete="new-password" required error={pwError} />
      <Field id="confirm" name="confirm" type="password" label={t('users.change.confirm')} autoComplete="new-password" required error={confirmError} />
      <SubmitButton>{t('users.change.save')}</SubmitButton>
    </form>
  );
}
