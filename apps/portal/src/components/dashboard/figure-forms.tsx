'use client';

import { useActionState } from 'react';
import { useFormStatus } from 'react-dom';
import { useTranslations } from 'next-intl';
import { createFigureAction, verifyFigureAction, type FigureFormState } from '@/app/actions/figures';
import { Notice } from '@/components/notice';
import { Bilingual, SelectInput, TextInput } from '@/components/website/fields';
import { submitWithoutReset } from '@/components/website/use-submit';

/** What the form needs to know about the chosen indicator (from the registry, resolved on the server). */
export interface FormIndicator {
  code: string;
  name: string;
  shape: 'value' | 'pair';
  dimension: 'none' | 'programme' | 'sector';
  unitLabel: string;
  integer: boolean;
  targetLabel: string;
  achievedLabel: string;
}

function Submit({ children, busy, className = 'btn btn-primary w-fit' }: { children: string; busy?: boolean; className?: string }) {
  const status = useFormStatus();
  const pending = busy ?? status.pending;
  return <button type="submit" className={className} disabled={pending} aria-busy={pending}>{children}</button>;
}

/**
 * Record a reported figure. Nothing is pre-filled (CLAUDE.md principle 7): the DRDA types the checked number and its
 * source. The server validates against the registry and the database checks again.
 */
export function CreateFigureForm({ district, indicator, programmes, sectors, today }: {
  district: string; indicator: FormIndicator; programmes: { group: string; options: { value: string; label: string }[] }[];
  sectors: { value: string; label: string }[]; today: string;
}) {
  const t = useTranslations('programmes.figures.new');
  const tr = useTranslations();
  const [state, action, pending] = useActionState<FigureFormState, FormData>(createFigureAction, {});
  const err = (name: string) => (state.fields?.[name] ? tr(state.fields[name]) : null);
  const mode = indicator.integer ? 'numeric' : 'decimal';
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="figure-form">
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="indicatorCode" value={indicator.code} />
      <div className="grid gap-4 sm:grid-cols-2">
        {indicator.dimension === 'programme' ? (
          <div className="grid gap-1.5">
            <label htmlFor="f-programmeCode" className="text-sm font-medium">{t('programme')} <span aria-hidden="true" className="text-muted">*</span></label>
            <select id="f-programmeCode" name="programmeCode" className="input" defaultValue="" required
              aria-invalid={err('programmeCode') ? true : undefined} aria-describedby={err('programmeCode') ? 'f-programmeCode-error' : undefined}>
              <option value="">{t('choose')}</option>
              {programmes.map((g) => (
                <optgroup key={g.group} label={g.group}>
                  {g.options.map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}
                </optgroup>
              ))}
            </select>
            {err('programmeCode') ? <p id="f-programmeCode-error" className="field-error">{err('programmeCode')}</p> : null}
          </div>
        ) : null}
        {indicator.dimension === 'sector' ? (
          <SelectInput name="sectorCode" label={t('sector')} required emptyLabel={t('choose')} options={sectors} error={err('sectorCode')} />
        ) : null}
        {indicator.shape === 'value' ? (
          <TextInput name="value" label={t('value')} hint={t('unitHint', { unit: indicator.unitLabel })} inputMode={mode} required error={err('value')} />
        ) : (
          <>
            <TextInput name="targetValue" label={indicator.targetLabel} hint={t('unitHint', { unit: indicator.unitLabel })} inputMode={mode} required error={err('targetValue')} />
            <TextInput name="achievedValue" label={indicator.achievedLabel} hint={t('unitHint', { unit: indicator.unitLabel })} inputMode={mode} required error={err('achievedValue')} />
          </>
        )}
        <TextInput name="asOf" type="date" max={today} label={t('asOf')} hint={t('asOfHint')} required error={err('asOf')} />
        <TextInput name="periodLabel" label={t('period')} hint={t('periodHint')} maxLength={120} error={err('periodLabel')} />
      </div>
      <Bilingual enTitle={tr('website.form.english')} teTitle={tr('website.form.telugu')}
        en={<TextInput name="sourceNoteEn" label={t('source')} langLabel={tr('website.form.english')} hint={t('sourceHint')} required maxLength={1000} error={err('sourceNoteEn')} />}
        te={<TextInput name="sourceNoteTe" label={t('source')} langLabel={tr('website.form.telugu')} lang="te" maxLength={1500} error={err('sourceNoteTe')} />}
      />
      <Notice tone="info">{t('note')}</Notice>
      <Submit busy={pending}>{t('save')}</Submit>
    </form>
  );
}

/** reported → verified. Shown only to holders of proj.aggregate.verify who did not record the figure. */
export function VerifyFigureForm({ district, id, rowVersion }: { district: string; id: string; rowVersion: number }) {
  const t = useTranslations('programmes.figures.detail');
  const tr = useTranslations();
  const [state, action] = useActionState<FigureFormState, FormData>(verifyFigureAction, {});
  return (
    <form action={action} className="grid gap-3" data-testid="verify-form">
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="id" value={id} />
      <input type="hidden" name="rowVersion" value={String(rowVersion)} />
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
      <Submit>{t('verify')}</Submit>
    </form>
  );
}
