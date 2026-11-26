'use client';

import Link from 'next/link';
import { useActionState } from 'react';
import { useTranslations } from 'next-intl';
import { Field } from '@/components/field';
import { Notice } from '@/components/notice';
import { SubmitButton } from '@/components/submit-button';
import { signInAction, type FormState } from '../actions';

export function LoginForm({ next }: { next: string | null }) {
  const t = useTranslations('auth');
  const [state, action] = useActionState<FormState, FormData>(signInAction, {});
  const fieldError = state.error && ['email_invalid'].includes(state.error) ? t(`errors.${state.error}`) : null;
  const pwError = state.error === 'password_required' ? t('errors.password_required') : null;
  const formError = state.error && !fieldError && !pwError ? t(`errors.${state.error}`, { seconds: state.seconds ?? 0 }) : null;
  return (
    <form action={action} className="grid gap-4" noValidate>
      {formError ? <Notice tone="error">{formError}</Notice> : null}
      {next ? <input type="hidden" name="next" value={next} /> : null}
      <Field id="email" name="email" type="email" label={t('login.email')} autoComplete="username" required defaultValue={state.email ?? ''} error={fieldError} />
      <Field id="password" name="password" type="password" label={t('login.password')} autoComplete="current-password" required error={pwError} />
      <SubmitButton>{t('login.submit')}</SubmitButton>
      <Link href="/reset" className="link text-sm">{t('login.forgot')}</Link>
    </form>
  );
}
