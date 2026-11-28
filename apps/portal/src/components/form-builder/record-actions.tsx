'use client';

import { useActionState, useState } from 'react';
import { useTranslations } from 'next-intl';
import {
  newVersionAction, retireVersionAction, saveHeaderAction, setActiveAction, type FormBuilderState,
} from '@/app/actions/form-builder';
import { Notice } from '@/components/notice';
import { submitWithoutReset } from '@/components/website/use-submit';

function Result({ state }: { state: FormBuilderState }) {
  const tr = useTranslations();
  if (state.error) return <Notice tone="error">{tr(state.error)}{state.detail ? <> <span className="text-muted">({state.detail})</span></> : null}</Notice>;
  if (state.done) return <Notice tone="ok">{tr(state.done)}</Notice>;
  return null;
}

/** Title and description of the form (te + en). */
export function HeaderForm({ district, formKey, rowVersion, values }: {
  district: string; formKey: string; rowVersion: number;
  values: { titleEn: string; titleTe: string | null; descriptionEn: string | null; descriptionTe: string | null };
}) {
  const t = useTranslations('formBuilder');
  const tr = useTranslations();
  const [state, action, pending] = useActionState<FormBuilderState, FormData>(saveHeaderAction, {});
  const field = (n: 'titleEn' | 'titleTe' | 'descriptionEn' | 'descriptionTe', value: string | null, area = false) => (
    <div className="grid gap-1.5">
      <label htmlFor={`fb-h-${n}`} className="text-sm font-medium">{t(`new.${n}`)}</label>
      {area
        ? <textarea id={`fb-h-${n}`} name={n} className="input" rows={2} maxLength={1000} defaultValue={value ?? ''} lang={n.endsWith('Te') ? 'te' : 'en'}
            aria-invalid={state.fields?.[n] ? true : undefined} aria-describedby={state.fields?.[n] ? `fb-h-${n}-error` : undefined} />
        : <input id={`fb-h-${n}`} name={n} className="input" maxLength={200} defaultValue={value ?? ''} autoComplete="off" lang={n.endsWith('Te') ? 'te' : 'en'}
            aria-invalid={state.fields?.[n] ? true : undefined} aria-describedby={state.fields?.[n] ? `fb-h-${n}-error` : undefined} />}
      {state.fields?.[n] ? <p id={`fb-h-${n}-error`} className="field-error">{tr(state.fields[n])}</p> : null}
    </div>
  );
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-3" noValidate data-testid="form-header-form">
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="key" value={formKey} />
      <input type="hidden" name="rowVersion" value={String(rowVersion)} />
      <div className="fb-grid">
        {field('titleEn', values.titleEn)}
        {field('titleTe', values.titleTe)}
        {field('descriptionEn', values.descriptionEn, true)}
        {field('descriptionTe', values.descriptionTe, true)}
      </div>
      <button type="submit" className="btn btn-ghost w-fit" disabled={pending} aria-busy={pending}>{t('record.saveHeader')}</button>
      <Result state={state} />
    </form>
  );
}

/** Switch the form on (offered for new reports) or off. */
export function ActiveToggle({ district, formKey, rowVersion, active }: { district: string; formKey: string; rowVersion: number; active: boolean }) {
  const t = useTranslations('formBuilder.record');
  const [state, action, pending] = useActionState<FormBuilderState, FormData>(setActiveAction, {});
  return (
    <form onSubmit={submitWithoutReset(action)} className="flex flex-wrap items-center gap-3" data-testid="form-active">
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="key" value={formKey} />
      <input type="hidden" name="rowVersion" value={String(rowVersion)} />
      <input type="hidden" name="active" value={active ? 'false' : 'true'} />
      <span className="text-sm">{active ? t('activeOn') : t('activeOff')}</span>
      <button type="submit" className={active ? 'btn btn-ghost' : 'btn btn-primary'} disabled={pending} aria-busy={pending}>
        {active ? t('switchOff') : t('switchOn')}
      </button>
      <Result state={state} />
    </form>
  );
}

/** Start a new version (a draft copied from the newest version). */
export function NewVersionForm({ district, formKey }: { district: string; formKey: string }) {
  const t = useTranslations('formBuilder.record');
  const [state, action, pending] = useActionState<FormBuilderState, FormData>(newVersionAction, {});
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-2" data-testid="new-version-form">
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="key" value={formKey} />
      <label htmlFor="fb-nv-note" className="text-sm font-medium">{t('changeNote')}</label>
      <input id="fb-nv-note" name="changeNote" className="input fb-input" maxLength={500} autoComplete="off" />
      <p className="text-xs text-muted">{t('newVersionHint')}</p>
      <button type="submit" className="btn btn-primary w-fit" disabled={pending} aria-busy={pending}>{t('newVersion')}</button>
      <Result state={state} />
    </form>
  );
}

/** Retire a published version, after a confirmation. */
export function RetireButton({ district, formKey, versionId, rowVersion, version }: {
  district: string; formKey: string; versionId: string; rowVersion: number; version: number;
}) {
  const t = useTranslations('formBuilder.record');
  const [open, setOpen] = useState(false);
  const [state, action, pending] = useActionState<FormBuilderState, FormData>(retireVersionAction, {});
  if (!open) {
    return (
      <div className="grid gap-2">
        <button type="button" className="btn btn-ghost btn-sm w-fit" onClick={() => setOpen(true)} aria-expanded="false">
          {t('retireOf', { v: version })}
        </button>
        <Result state={state} />
      </div>
    );
  }
  return (
    <form onSubmit={submitWithoutReset(action)} className="fb-confirm" data-testid="retire-confirm" aria-label={t('retireOf', { v: version })}>
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="key" value={formKey} />
      <input type="hidden" name="versionId" value={versionId} />
      <input type="hidden" name="rowVersion" value={String(rowVersion)} />
      <p className="text-sm">{t('retireConfirm', { v: version })}</p>
      <div className="flex flex-wrap gap-2">
        <button type="submit" className="btn btn-danger btn-sm" disabled={pending} aria-busy={pending}>{t('retireYes')}</button>
        <button type="button" className="btn btn-ghost btn-sm" onClick={() => setOpen(false)}>{t('cancel')}</button>
      </div>
      <Result state={state} />
    </form>
  );
}
