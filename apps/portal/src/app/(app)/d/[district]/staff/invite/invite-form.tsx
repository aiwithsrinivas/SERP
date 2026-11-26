'use client';

import { useActionState } from 'react';
import { useFormatter, useTranslations } from 'next-intl';
import { Field } from '@/components/field';
import { Notice } from '@/components/notice';
import { SubmitButton } from '@/components/submit-button';
import { createInviteAction, type InviteState } from '../actions';

export function InviteForm({ district, local, roles, mandals }: {
  district: string;
  local: boolean;
  roles: { id: string; name: string; mfa: boolean }[];
  mandals: { id: string; name: string }[];
}) {
  const t = useTranslations();
  const format = useFormatter();
  const [state, action] = useActionState<InviteState, FormData>(createInviteAction, {});
  const emailError = state.field === 'email' && state.error ? t(state.error) : null;
  const formError = state.error && state.field !== 'email' ? t(state.error) : null;
  return (
    <form action={action} className="grid gap-4" noValidate key={state.sent?.email ?? 'form'}>
      {state.sent ? (
        <Notice tone="ok">
          <p>{t('invite.sent', { email: state.sent.email, date: format.dateTime(new Date(state.sent.expiresAt), { dateStyle: 'medium', timeStyle: 'short' }) })}</p>
          {state.sent.delivered && local ? <p className="mt-1 text-xs">{t('invite.sentLocal')}</p> : null}
          {!state.sent.delivered ? <p className="mt-1 text-xs">{t('invite.notDelivered')}</p> : null}
        </Notice>
      ) : null}
      {formError ? <Notice tone="error">{formError}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      <Field id="email" name="email" type="email" label={t('invite.email')} autoComplete="off" required error={emailError} />
      <Field id="fullName" name="fullName" label={t('invite.fullName')} autoComplete="off" maxLength={200} />
      <div className="grid gap-1.5">
        <label htmlFor="roleId" className="text-sm font-medium">{t('invite.role')}</label>
        <select id="roleId" name="roleId" className="input" required defaultValue="">
          <option value="" disabled>—</option>
          {roles.map((r) => <option key={r.id} value={r.id}>{r.mfa ? `${r.name} (${t('invite.mfaRole')})` : r.name}</option>)}
        </select>
      </div>
      <div className="grid gap-1.5">
        <label htmlFor="scopeGeoUnitId" className="text-sm font-medium">{t('invite.scope')}</label>
        <select id="scopeGeoUnitId" name="scopeGeoUnitId" className="input" defaultValue="district">
          <option value="district">{t('invite.wholeDistrict')}</option>
          {mandals.map((m) => <option key={m.id} value={m.id}>{m.name}</option>)}
        </select>
      </div>
      <SubmitButton className="btn btn-primary w-fit">{t('invite.submit')}</SubmitButton>
    </form>
  );
}
