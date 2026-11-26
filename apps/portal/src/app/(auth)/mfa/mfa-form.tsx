'use client';

import { useActionState, useState, useTransition } from 'react';
import { useTranslations } from 'next-intl';
import { Field } from '@/components/field';
import { Notice } from '@/components/notice';
import { SubmitButton } from '@/components/submit-button';
import { startEnrolmentAction, verifyTotpAction, type FormState } from '../actions';

interface Enrolment { factorId: string; qrImageUrl: string; secret: string }

export function MfaForm({ mode, next }: { mode: 'enrol' | 'challenge'; next: string | null }) {
  const t = useTranslations('auth');
  const [state, action] = useActionState<FormState, FormData>(verifyTotpAction, {});
  const [enrolment, setEnrolment] = useState<Enrolment | null>(null);
  const [enrolError, setEnrolError] = useState<string | null>(null);
  const [starting, startTransition] = useTransition();

  if (mode === 'enrol' && !enrolment) {
    return (
      <div className="grid gap-3">
        {enrolError ? <Notice tone="error">{t(`errors.${enrolError}`)}</Notice> : null}
        <button type="button" className="btn btn-primary w-full" disabled={starting} aria-busy={starting}
          onClick={() => startTransition(async () => {
            const r = await startEnrolmentAction();
            if ('error' in r) setEnrolError(r.error); else setEnrolment(r);
          })}>
          {t('mfa.enrolTitle')}
        </button>
      </div>
    );
  }

  const codeError = state.error ? t(`errors.${state.error}`) : null;
  return (
    <form action={action} className="grid gap-4" noValidate>
      {enrolment ? (
        <ol className="grid list-decimal gap-4 pl-5 text-sm">
          <li className="grid gap-3">
            <span>{t('mfa.step1')}</span>
            <img src={enrolment.qrImageUrl} alt={t('mfa.qrAlt')} width={192} height={192} className="rounded-lg bg-white p-2" />
            <span className="text-muted">{t('mfa.manual')}</span>
            <code data-testid="totp-secret" className="break-all rounded-[var(--radius-control)] border border-border-subtle bg-canvas px-3 py-2 font-mono text-sm tracking-wider">{enrolment.secret}</code>
          </li>
          <li>{t('mfa.step2')}</li>
        </ol>
      ) : null}
      {enrolment ? <input type="hidden" name="factorId" value={enrolment.factorId} /> : null}
      {next ? <input type="hidden" name="next" value={next} /> : null}
      <Field id="code" name="code" label={t('mfa.code')} inputMode="numeric" autoComplete="one-time-code" pattern="[0-9]{6}" maxLength={6} required error={codeError} />
      <SubmitButton>{t('mfa.verify')}</SubmitButton>
    </form>
  );
}
