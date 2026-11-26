'use client';

import { useActionState } from 'react';
import { useTranslations } from 'next-intl';
import { Field } from '@/components/field';
import { Notice } from '@/components/notice';
import { SubmitButton } from '@/components/submit-button';
import { completeResetAction, requestResetAction, type FormState } from '../actions';

const PASSWORD_ERRORS = ['password_too_short', 'password_too_long', 'password_needs_mix'];

export function ResetForms({ token, code }: { token: string | null; code: string | null }) {
  const t = useTranslations('auth');
  const [reqState, request] = useActionState<FormState, FormData>(requestResetAction, {});
  const [setState, complete] = useActionState<FormState, FormData>(completeResetAction, {});

  if (token || code) {
    const pwError = setState.error && PASSWORD_ERRORS.includes(setState.error) ? t(`errors.${setState.error}`) : null;
    const confirmError = setState.error === 'password_mismatch' ? t('errors.password_mismatch') : null;
    const formError = setState.error && !pwError && !confirmError ? t(`errors.${setState.error}`) : null;
    return (
      <form action={complete} className="grid gap-4" noValidate>
        {formError ? <Notice tone="error">{formError}</Notice> : null}
        {token ? <input type="hidden" name="token" value={token} /> : null}
        {code ? <input type="hidden" name="code" value={code} /> : null}
        <Field id="password" name="password" type="password" label={t('reset.newPassword')} hint={t('reset.policy')}
          autoComplete="new-password" required minLength={12} error={pwError} />
        <Field id="confirm" name="confirm" type="password" label={t('reset.confirm')} autoComplete="new-password" required error={confirmError} />
        <SubmitButton>{t('reset.save')}</SubmitButton>
      </form>
    );
  }

  if (reqState.sent) return <Notice tone="ok">{t('reset.sent')}</Notice>;
  return (
    <form action={request} className="grid gap-4" noValidate>
      <p className="text-sm text-muted">{t('reset.intro')}</p>
      <Field id="email" name="email" type="email" label={t('login.email')} autoComplete="username" required
        error={reqState.error ? t(`errors.${reqState.error}`) : null} />
      <SubmitButton>{t('reset.submit')}</SubmitButton>
    </form>
  );
}
