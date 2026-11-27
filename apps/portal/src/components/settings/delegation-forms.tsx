'use client';

import { useActionState } from 'react';
import { useTranslations } from 'next-intl';
import { DELEGATION_EFFECTS } from '@serp/db/settings';
import { Notice } from '@/components/notice';
import { submitWithoutReset } from '@/components/website/use-submit';
import { removeDelegationAction, saveDelegationAction, type SettingsFormState } from '@/app/actions/settings';

type Option = { value: string; label: string };

function Result({ state }: { state: SettingsFormState }) {
  const tr = useTranslations();
  if (state.error) return <Notice tone="error">{tr(state.error)}</Notice>;
  if (state.done) return <Notice tone="ok">{tr(state.done)}</Notice>;
  return null;
}

function FieldError({ state, name, id }: { state: SettingsFormState; name: string; id: string }) {
  const tr = useTranslations();
  const key = state.fields?.[name];
  return key ? <p id={id} className="field-error">{tr(key)}</p> : null;
}

/** Super Admin: add a delegation row (a capability for a role template, in every district or as this district's exception). */
export function DelegationAddForm({ district, capabilities, roles }: { district: string; capabilities: Option[]; roles: Option[] }) {
  const t = useTranslations('settings.delegation');
  const [state, action, pending] = useActionState<SettingsFormState, FormData>(saveDelegationAction, {});
  const invalid = (name: string) => (state.fields?.[name] ? true : undefined);
  return (
    <form onSubmit={submitWithoutReset(action)} className="card grid gap-3 p-4" noValidate data-testid="delegation-add" aria-labelledby="set-deleg-add">
      <h2 id="set-deleg-add" className="font-semibold">{t('add.title')}</h2>
      <input type="hidden" name="district" value={district} />
      <div className="set-form-grid">
        <div className="grid gap-1.5">
          <label htmlFor="set-add-capability" className="text-sm font-medium">{t('add.capability')}</label>
          <select id="set-add-capability" name="capability" className="input" defaultValue="" aria-invalid={invalid('capability')}
            aria-describedby={state.fields?.capability ? 'set-add-capability-error' : undefined}>
            <option value="">{t('add.choose')}</option>
            {capabilities.map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}
          </select>
          <FieldError state={state} name="capability" id="set-add-capability-error" />
        </div>
        <div className="grid gap-1.5">
          <label htmlFor="set-add-role" className="text-sm font-medium">{t('add.role')}</label>
          <select id="set-add-role" name="roleId" className="input" defaultValue="" aria-invalid={invalid('roleId')}
            aria-describedby={state.fields?.roleId ? 'set-add-role-error' : undefined}>
            <option value="">{t('add.choose')}</option>
            {roles.map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}
          </select>
          <FieldError state={state} name="roleId" id="set-add-role-error" />
        </div>
        <div className="grid gap-1.5">
          <label htmlFor="set-add-scope" className="text-sm font-medium">{t('add.scope')}</label>
          <select id="set-add-scope" name="scope" className="input" defaultValue="all">
            <option value="all">{t('scope.all')}</option>
            <option value="district">{t('scope.district')}</option>
          </select>
        </div>
        <div className="grid gap-1.5">
          <label htmlFor="set-add-effect" className="text-sm font-medium">{t('add.effect')}</label>
          <select id="set-add-effect" name="effect" className="input" defaultValue="allow">
            {DELEGATION_EFFECTS.map((e) => <option key={e} value={e}>{t(`effect.${e}`)}</option>)}
          </select>
        </div>
      </div>
      <div className="grid gap-1.5">
        <label htmlFor="set-add-reason" className="text-sm font-medium">{t('reason')}</label>
        <input id="set-add-reason" name="reason" className="input" maxLength={500} autoComplete="off" aria-invalid={invalid('reason')}
          aria-describedby={state.fields?.reason ? 'set-add-reason-error' : undefined} />
        <FieldError state={state} name="reason" id="set-add-reason-error" />
      </div>
      <button type="submit" className="btn btn-primary w-fit" disabled={pending} aria-busy={pending}>{t('add.submit')}</button>
      <Result state={state} />
    </form>
  );
}

/** Super Admin: change the effect of one row (with a reason) or remove it. */
export function DelegationRowForms({ district, id, rowVersion, effect, label }: {
  district: string; id: string; rowVersion: number; effect: string; label: string;
}) {
  const t = useTranslations('settings.delegation');
  const [saved, save, saving] = useActionState<SettingsFormState, FormData>(saveDelegationAction, {});
  const [removed, remove, removing] = useActionState<SettingsFormState, FormData>(removeDelegationAction, {});
  const latest = (removed.at ?? 0) > (saved.at ?? 0) ? removed : saved;
  const base = `set-row-${id}`;
  return (
    <div className="grid gap-2" data-testid="delegation-row-forms">
      <form onSubmit={submitWithoutReset(save)} className="set-row-form" noValidate>
        <input type="hidden" name="district" value={district} />
        <input type="hidden" name="id" value={id} />
        <input type="hidden" name="rowVersion" value={String(rowVersion)} />
        <label htmlFor={`${base}-effect`} className="sr-only">{t('effectFor', { label })}</label>
        <select id={`${base}-effect`} name="effect" className="input" defaultValue={effect}>
          {DELEGATION_EFFECTS.map((e) => <option key={e} value={e}>{t(`effect.${e}`)}</option>)}
        </select>
        <label htmlFor={`${base}-reason`} className="sr-only">{t('reasonFor', { label })}</label>
        <input id={`${base}-reason`} name="reason" className="input" placeholder={t('reason')} maxLength={500} autoComplete="off" />
        <button type="submit" className="btn btn-ghost" disabled={saving} aria-busy={saving}>{t('save')}<span className="sr-only">: {label}</span></button>
      </form>
      <form onSubmit={submitWithoutReset(remove)} className="set-row-form" noValidate>
        <input type="hidden" name="district" value={district} />
        <input type="hidden" name="id" value={id} />
        <input type="hidden" name="rowVersion" value={String(rowVersion)} />
        <label htmlFor={`${base}-rreason`} className="sr-only">{t('removeReasonFor', { label })}</label>
        <input id={`${base}-rreason`} name="reason" className="input" placeholder={t('removeReason')} maxLength={500} autoComplete="off" />
        <button type="submit" className="btn btn-danger" disabled={removing} aria-busy={removing}>{t('remove')}<span className="sr-only">: {label}</span></button>
      </form>
      <Result state={latest} />
    </div>
  );
}
