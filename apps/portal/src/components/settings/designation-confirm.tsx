'use client';

import { useActionState } from 'react';
import { useTranslations } from 'next-intl';
import { Notice } from '@/components/notice';
import { submitWithoutReset } from '@/components/website/use-submit';
import { confirmDesignationAction, type SettingsFormState } from '@/app/actions/settings';

/**
 * Confirm the role template suggested for a designation, or pick another (or "no portal role") and confirm it
 * (OPEN_DECISIONS #209). Shown only when the database says the user may confirm (authz.can_confirm_designations).
 */
export function DesignationConfirm({ district, code, name, roleKey, rowVersion, options }: {
  district: string; code: string; name: string; roleKey: string | null; rowVersion: number;
  options: { value: string; label: string }[];
}) {
  const t = useTranslations('settings.designations');
  const tr = useTranslations();
  const [state, action, pending] = useActionState<SettingsFormState, FormData>(confirmDesignationAction, {});
  const id = `set-desig-${code}`;
  return (
    <form onSubmit={submitWithoutReset(action)} className="set-desig-form" data-testid="designation-form">
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="code" value={code} />
      <input type="hidden" name="rowVersion" value={String(rowVersion)} />
      <label htmlFor={id} className="sr-only">{t('roleFor', { name })}</label>
      <select id={id} name="roleKey" className="input" defaultValue={roleKey ?? ''}>
        <option value="">{t('noRole')}</option>
        {options.map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}
      </select>
      <button type="submit" className="btn btn-ghost" disabled={pending} aria-busy={pending}>
        {t('confirm')}<span className="sr-only">: {name}</span>
      </button>
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
      {state.done && !state.error ? <Notice tone="ok">{tr(state.done)}</Notice> : null}
    </form>
  );
}
