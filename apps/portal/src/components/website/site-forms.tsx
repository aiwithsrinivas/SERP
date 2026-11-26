'use client';

import { useActionState } from 'react';
import { useTranslations } from 'next-intl';
import { Notice } from '@/components/notice';
import { saveSettingAction, saveSiteNameAction, type WebsiteFormState } from '@/app/actions/website';
import { TextInput } from './fields';
import { useFieldError } from './form-chrome';
import { submitWithoutReset } from './use-submit';

function Submit({ children, pending }: { children: string; pending: boolean }) {
  return <button type="submit" className="btn btn-primary w-fit" disabled={pending} aria-busy={pending}>{children}</button>;
}

function Result({ state }: { state: WebsiteFormState }) {
  const t = useTranslations();
  if (state.error) return <Notice tone="error">{t(state.error)}</Notice>;
  if (state.done) return <Notice tone="ok">{t(state.done)}</Notice>;
  return null;
}

/** The district's Telugu name (core.districts.name_te; LGD has none). */
export function SiteNameForm({ district, nameTe }: { district: string; nameTe: string | null }) {
  const t = useTranslations('website.site');
  const [state, action, pending] = useActionState<WebsiteFormState, FormData>(saveSiteNameAction, {});
  const err = useFieldError(state);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-3" noValidate>
      <input type="hidden" name="district" value={district} />
      <TextInput name="nameTe" lang="te" label={t('nameTe')} hint={t('nameTeHint')} maxLength={120} defaultValue={nameTe} error={err('nameTe')} />
      <Submit pending={pending}>{t('saveName')}</Submit>
      <Result state={state} />
    </form>
  );
}

/** One district override of a public site setting; empty = the platform default. */
export function SiteSettingForm({ district, settingKey, label, hint, value, type }: {
  district: string; settingKey: 'public_site.helpline' | 'public_site.grievance_url'; label: string; hint: string; value: string | null; type: 'tel' | 'url';
}) {
  const t = useTranslations('website.site');
  const [state, action, pending] = useActionState<WebsiteFormState, FormData>(saveSettingAction, {});
  const err = useFieldError(state);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-3" noValidate>
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="key" value={settingKey} />
      <TextInput name="value" type={type} label={label} hint={hint} maxLength={300} defaultValue={value} error={err('value')} />
      <Submit pending={pending}>{t('save')}</Submit>
      <Result state={state} />
    </form>
  );
}
