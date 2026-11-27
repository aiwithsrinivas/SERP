'use client';

import Link from 'next/link';
import { useActionState, useEffect, useRef, useState } from 'react';
import { useTranslations } from 'next-intl';
import { Field } from '@/components/field';
import { Notice } from '@/components/notice';
import { SubmitButton } from '@/components/submit-button';
import { TemporaryPassword } from '@/components/temporary-password';
import { addUserAction, type AddUserState } from '../user-actions';

interface Props {
  district: string;
  roles: { id: string; name: string; mfa: boolean }[];
  mandals: { id: string; name: string }[];
}

/** Add user: one round per account; "Add another user" starts a fresh round (the previous password is gone). */
export function AddUserForm(props: Props) {
  const [round, setRound] = useState(0);
  return <AddUserRound key={round} {...props} onAnother={() => setRound((r) => r + 1)} />;
}

function AddUserRound({ district, roles, mandals, onAnother }: Props & { onAnother: () => void }) {
  const t = useTranslations();
  // The previous state (which may hold a temporary password) is never sent back to the server.
  const [state, action] = useActionState<AddUserState, FormData>((_prev, formData) => addUserAction({}, formData), {});
  const heading = useRef<HTMLHeadingElement>(null);
  useEffect(() => {
    if (state.created) heading.current?.focus();
  }, [state.created]);

  if (state.created) {
    const c = state.created;
    return (
      <section className="grid gap-4" aria-labelledby="created-title" data-testid="user-created">
        <h2 id="created-title" ref={heading} tabIndex={-1} className="text-lg font-semibold">{t('users.created.title')}</h2>
        <p className="text-sm">{t('users.created.body', { name: c.fullName, email: c.email })}</p>
        <TemporaryPassword value={c.temporaryPassword} />
        <div className="flex flex-wrap gap-2">
          <Link href={`/d/${district}/staff/users/${c.userId}`} className="btn btn-primary">{t('users.created.viewAccount')}</Link>
          <button type="button" className="btn btn-ghost" onClick={onAnother}>{t('users.created.another')}</button>
          <Link href={`/d/${district}/staff`} className="btn btn-ghost">{t('users.created.done')}</Link>
        </div>
      </section>
    );
  }

  const fieldError = (f: AddUserState['field']) => (state.error && state.field === f ? t(state.error) : null);
  const formError = state.error && !['fullName', 'email', 'officePhone'].includes(state.field ?? '') ? t(state.error) : null;
  return (
    <form action={action} className="grid gap-4" noValidate>
      {formError ? <Notice tone="error">{formError}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      <Field id="fullName" name="fullName" label={t('users.new.fullName')} autoComplete="off" required maxLength={200}
        error={fieldError('fullName')} />
      <Field id="email" name="email" type="email" label={t('users.new.email')} hint={t('users.new.emailHint')} autoComplete="off" required
        maxLength={254} error={fieldError('email')} />
      <Field id="officePhone" name="officePhone" type="tel" label={t('users.new.officePhone')} hint={t('users.new.officePhoneHint')}
        autoComplete="off" maxLength={20} error={fieldError('officePhone')} />
      <div className="grid gap-1.5">
        <label htmlFor="roleId" className="text-sm font-medium">{t('users.new.role')}</label>
        <p id="roleId-hint" className="text-xs text-muted">{t('users.new.roleHint')}</p>
        <select id="roleId" name="roleId" className="input" required defaultValue="" aria-describedby="roleId-hint">
          <option value="" disabled>—</option>
          {roles.map((r) => <option key={r.id} value={r.id}>{r.mfa ? `${r.name} (${t('users.new.mfaRole')})` : r.name}</option>)}
        </select>
      </div>
      <div className="grid gap-1.5">
        <label htmlFor="scopeGeoUnitId" className="text-sm font-medium">{t('users.new.scope')}</label>
        <select id="scopeGeoUnitId" name="scopeGeoUnitId" className="input" defaultValue="district">
          <option value="district">{t('users.new.wholeDistrict')}</option>
          {mandals.map((m) => <option key={m.id} value={m.id}>{m.name}</option>)}
        </select>
      </div>
      <SubmitButton className="btn btn-primary w-fit">{t('users.new.submit')}</SubmitButton>
    </form>
  );
}
