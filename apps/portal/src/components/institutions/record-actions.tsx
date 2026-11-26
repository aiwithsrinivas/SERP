'use client';

import { useActionState, useId, useState } from 'react';
import { useFormStatus } from 'react-dom';
import { useTranslations } from 'next-intl';
import { COMPLIANCE_STATUSES, type InstRegistration } from '@serp/db/institutions';
import { Notice } from '@/components/notice';
import { SelectInput, TextInput } from '@/components/website/fields';
import { submitWithoutReset } from '@/components/website/use-submit';
import { saveRegistrationAction, verifyAction, type InstFormState } from '@/app/actions/institutions';

function Submit({ children, className }: { children: string; className: string }) {
  const { pending } = useFormStatus();
  return <button type="submit" className={className} disabled={pending} aria-busy={pending}>{children}</button>;
}

/** Verify / take back for a record or a registration. The database checks the permission and separation of duties again. */
export function VerifyButton({ district, item, id, institutionId, action, label, compact = false }: {
  district: string; item: 'institution' | 'registration'; id: string; institutionId: string; action: 'verify' | 'unverify';
  label: string; compact?: boolean;
}) {
  const t = useTranslations();
  const [state, run] = useActionState<InstFormState, FormData>(verifyAction, {});
  return (
    <form action={run} className="grid gap-2">
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="item" value={item} />
      <input type="hidden" name="id" value={id} />
      <input type="hidden" name="institutionId" value={institutionId} />
      <input type="hidden" name="action" value={action} />
      <Submit className={`btn ${action === 'verify' ? 'btn-primary' : 'btn-ghost'}${compact ? ' btn-sm' : ''}`}>{label}</Submit>
      {state.error ? <Notice tone="error">{t(state.error)}</Notice> : null}
    </form>
  );
}

/** Add, edit or remove a registration (types allowed by the institution type only). */
export function RegistrationForm({ district, institutionId, types, typeLabels, item }: {
  district: string; institutionId: string; types: string[]; typeLabels: Record<string, string>; item: InstRegistration | null;
}) {
  const t = useTranslations('institutions');
  const tr = useTranslations();
  const [state, action, pending] = useActionState<InstFormState, FormData>(saveRegistrationAction, {});
  const err = (name: string) => (state.fields?.[name] ? tr(state.fields[name]) : null);
  const [confirm, setConfirm] = useState(false);
  const confirmId = useId();
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="registration-form">
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="institutionId" value={institutionId} />
      {item ? (
        <>
          <input type="hidden" name="id" value={item.id} />
          <input type="hidden" name="rowVersion" value={String(item.row_version)} />
        </>
      ) : null}
      <div className="grid gap-4 sm:grid-cols-3">
        <SelectInput name="registrationType" label={t('registrations.type')} required defaultValue={item?.registration_type ?? types[0]}
          options={types.map((ty) => ({ value: ty, label: typeLabels[ty] ?? ty }))} error={err('registrationType')} />
        <TextInput name="authority" label={t('registrations.authority')} maxLength={200} defaultValue={item?.authority} error={err('authority')} />
        <TextInput name="number" label={t('registrations.number')} hint={t('registrations.numberHint')} maxLength={100} defaultValue={item?.number} error={err('number')} />
        <TextInput name="registeredOn" type="date" label={t('registrations.registeredOn')} defaultValue={item?.registered_on} error={err('registeredOn')} />
        <TextInput name="validUntil" type="date" label={t('registrations.validUntil')} defaultValue={item?.valid_until} error={err('validUntil')} />
        <SelectInput name="complianceStatus" label={t('registrations.compliance')} required defaultValue={item?.compliance_status ?? 'unknown'}
          options={COMPLIANCE_STATUSES.map((c) => ({ value: c, label: t(`compliance.${c}`) }))} error={err('complianceStatus')} />
      </div>
      <TextInput name="note" label={t('registrations.note')} maxLength={500} defaultValue={item?.note} error={err('note')} />
      <div className="flex flex-wrap items-center gap-3">
        <button type="submit" name="remove" value="" className="btn btn-primary" disabled={pending} aria-busy={pending}>{t('registrations.save')}</button>
        {item ? (
          <>
            <label htmlFor={confirmId} className="inline-flex items-center gap-2 text-sm">
              <input id={confirmId} type="checkbox" checked={confirm} onChange={(e) => setConfirm(e.target.checked)} />
              {t('registrations.removeConfirm')}
            </label>
            <button type="submit" name="remove" value="yes" className="btn btn-danger" disabled={pending || !confirm}>{t('registrations.remove')}</button>
          </>
        ) : null}
      </div>
    </form>
  );
}
