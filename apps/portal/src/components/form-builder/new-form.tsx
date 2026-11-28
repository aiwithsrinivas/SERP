'use client';

import Link from 'next/link';
import { useActionState, useState } from 'react';
import { useTranslations } from 'next-intl';
import { createFormAction, type FormBuilderState } from '@/app/actions/form-builder';
import { Notice } from '@/components/notice';
import { submitWithoutReset } from '@/components/website/use-submit';

type Option = { value: string; label: string };

function FieldError({ state, name, id }: { state: FormBuilderState; name: string; id: string }) {
  const tr = useTranslations();
  const key = state.fields?.[name];
  return key ? <p id={id} className="field-error">{tr(key)}</p> : null;
}

/** The New form dialog (a page section): creates the form with a first draft, then the builder opens. */
export function NewFormForm({ district, scopes, segment, purposes, submitOptions, readOptions, defaults }: {
  district: string; scopes: ('district' | 'state')[]; segment: string; purposes: string[]; submitOptions: Option[]; readOptions: Option[];
  defaults: Record<string, { read_permission: string; submit_permission: string }>;
}) {
  const t = useTranslations('formBuilder');
  const tr = useTranslations();
  const [state, action, pending] = useActionState<FormBuilderState, FormData>(createFormAction, {});
  const [purpose, setPurpose] = useState(purposes[0] ?? '');
  const [scope, setScope] = useState(scopes[0] ?? 'district');
  const [name, setName] = useState('');
  const d = defaults[purpose];
  const [submit, setSubmit] = useState(d?.submit_permission ?? submitOptions[0]?.value ?? '');
  const [read, setRead] = useState(d?.read_permission ?? readOptions[0]?.value ?? '');
  const invalid = (n: string) => (state.fields?.[n] ? true : undefined);
  const described = (n: string, hint?: string) => [hint, state.fields?.[n] ? `fb-new-${n}-error` : null].filter(Boolean).join(' ') || undefined;
  const mod = submit.split('.')[0] ?? '';
  const example = `${mod}.${scope === 'district' && segment ? `${segment}.` : ''}${name || t('new.nameExample')}`;
  const choosePurpose = (p: string) => {
    setPurpose(p);
    if (defaults[p]) { setSubmit(defaults[p].submit_permission); setRead(defaults[p].read_permission); }
  };
  const text = (n: 'titleEn' | 'titleTe' | 'descriptionEn' | 'descriptionTe', max: number, area = false) => (
    <div className="grid gap-1.5">
      <label htmlFor={`fb-new-${n}`} className="text-sm font-medium">{t(`new.${n}`)}</label>
      {area
        ? <textarea id={`fb-new-${n}`} name={n} className="input" rows={2} maxLength={max} lang={n.endsWith('Te') ? 'te' : 'en'}
            aria-invalid={invalid(n)} aria-describedby={described(n)} />
        : <input id={`fb-new-${n}`} name={n} className="input" maxLength={max} autoComplete="off" lang={n.endsWith('Te') ? 'te' : 'en'}
            aria-invalid={invalid(n)} aria-describedby={described(n)} aria-required="true" />}
      <FieldError state={state} name={n} id={`fb-new-${n}-error`} />
    </div>
  );
  return (
    <form onSubmit={submitWithoutReset(action)} className="card grid gap-4 p-4" noValidate data-testid="new-form-form" aria-labelledby="fb-new-heading">
      <h2 id="fb-new-heading" className="font-semibold">{t('new.formHeading')}</h2>
      <input type="hidden" name="district" value={district} />
      {scopes.length > 1 ? (
        <fieldset className="grid gap-2">
          <legend className="text-sm font-medium">{t('new.scope')}</legend>
          {scopes.map((x) => (
            <label key={x} className="fb-choice">
              <input type="radio" name="scope" value={x} checked={scope === x} onChange={() => setScope(x)} />
              <span>{t(`new.scope_${x}`)}</span>
            </label>
          ))}
        </fieldset>
      ) : <input type="hidden" name="scope" value={scope} />}
      {scopes.length === 1 ? <p className="text-sm text-muted">{t(`new.scope_${scope}`)}</p> : null}
      <div className="fb-grid">
        <div className="grid gap-1.5">
          <label htmlFor="fb-new-name" className="text-sm font-medium">{t('new.name')}</label>
          <input id="fb-new-name" name="name" className="input" maxLength={30} autoComplete="off" spellCheck={false} value={name}
            onChange={(e) => setName(e.target.value.toLowerCase())} aria-invalid={invalid('name')} aria-describedby={described('name', 'fb-new-name-hint')}
            aria-required="true" />
          <p id="fb-new-name-hint" className="text-xs text-muted">{t('new.nameHint', { example })}</p>
          <FieldError state={state} name="name" id="fb-new-name-error" />
        </div>
        <div className="grid gap-1.5">
          <label htmlFor="fb-new-purpose" className="text-sm font-medium">{t('new.purpose')}</label>
          <select id="fb-new-purpose" name="purpose" className="input" value={purpose} onChange={(e) => choosePurpose(e.target.value)}>
            {purposes.map((p) => <option key={p} value={p}>{t(`purpose.${p}`)}</option>)}
          </select>
        </div>
      </div>
      <div className="fb-grid">
        {text('titleEn', 200)}
        {text('titleTe', 200)}
        {text('descriptionEn', 1000, true)}
        {text('descriptionTe', 1000, true)}
      </div>
      <div className="fb-grid">
        <div className="grid gap-1.5">
          <label htmlFor="fb-new-submit" className="text-sm font-medium">{t('new.submit')}</label>
          <select id="fb-new-submit" name="submitPermission" className="input" value={submit} onChange={(e) => setSubmit(e.target.value)}
            aria-invalid={invalid('submitPermission')} aria-describedby="fb-new-submit-hint">
            {submitOptions.map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}
          </select>
          <p id="fb-new-submit-hint" className="text-xs text-muted">{t('new.submitHint')}</p>
        </div>
        <div className="grid gap-1.5">
          <label htmlFor="fb-new-read" className="text-sm font-medium">{t('new.read')}</label>
          <select id="fb-new-read" name="readPermission" className="input" value={read} onChange={(e) => setRead(e.target.value)}
            aria-invalid={invalid('readPermission')} aria-describedby="fb-new-read-hint">
            {readOptions.map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}
          </select>
          <p id="fb-new-read-hint" className="text-xs text-muted">{t('new.readHint')}</p>
        </div>
      </div>
      <div className="flex flex-wrap gap-3">
        <button type="submit" className="btn btn-primary" disabled={pending} aria-busy={pending}>{t('new.create')}</button>
        <Link href={`/d/${district}/forms`} className="btn btn-ghost">{t('new.cancel')}</Link>
      </div>
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
    </form>
  );
}
