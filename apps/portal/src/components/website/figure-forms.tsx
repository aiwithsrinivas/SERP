'use client';

import { useActionState, useId } from 'react';
import { useFormStatus } from 'react-dom';
import { useTranslations } from 'next-intl';
import { FIGURE_UNITS, PUBLIC_FIGURE_INDICATORS } from '@serp/db/website';
import { Notice } from '@/components/notice';
import { publishFigureAction, withdrawFigureAction, type WebsiteFormState } from '@/app/actions/website';
import { indicatorKey } from '@/lib/website-view';
import { Bilingual, SelectInput, TextInput } from './fields';
import { useFieldError } from './form-chrome';
import { submitWithoutReset } from './use-submit';

function Submit({ children, className = 'btn btn-primary w-fit', busy }: { children: string; className?: string; busy?: boolean }) {
  const status = useFormStatus();
  const pending = busy ?? status.pending;
  return <button type="submit" className={className} disabled={pending} aria-busy={pending}>{children}</button>;
}

/** Publish a figure. No value is ever pre-filled (CLAUDE.md principle 7): the DRDA types the checked number. */
export function PublishFigureForm({ district, today }: { district: string; today: string }) {
  const t = useTranslations('website');
  const tr = useTranslations();
  const [state, action, pending] = useActionState<WebsiteFormState, FormData>(publishFigureAction, {});
  const err = useFieldError(state);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate>
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      <div className="grid gap-4 sm:grid-cols-3">
        <SelectInput name="indicatorCode" label={t('figures.indicator')} required emptyLabel="—" error={err('indicatorCode')}
          options={PUBLIC_FIGURE_INDICATORS.map((c) => ({ value: c, label: t(`figures.indicators.${indicatorKey(c)}`) }))} />
        <TextInput name="value" inputMode="decimal" label={t('figures.value')} required error={err('value')} />
        <SelectInput name="unit" label={t('figures.unit')} required defaultValue="count" error={err('unit')}
          options={FIGURE_UNITS.map((u) => ({ value: u, label: t(`figures.units.${u}`) }))} />
        <TextInput name="asOf" type="date" max={today} label={t('figures.asOf')} required error={err('asOf')} />
        <TextInput name="periodLabel" label={t('figures.period')} hint={t('figures.periodHint')} maxLength={80} error={err('periodLabel')} />
      </div>
      <Bilingual enTitle={t('form.english')} teTitle={t('form.telugu')}
        en={<TextInput name="sourceNoteEn" label={t('figures.source')} langLabel={t('form.english')} hint={t('figures.sourceHint')} required maxLength={500} error={err('sourceNoteEn')} />}
        te={<TextInput name="sourceNoteTe" label={t('figures.source')} langLabel={t('form.telugu')} lang="te" maxLength={500} error={err('sourceNoteTe')} />}
      />
      <Notice tone="warn">{t('figures.publishNote')}</Notice>
      <p className="text-sm text-muted">{t('liveNote')}</p>
      <Submit busy={pending}>{t('figures.publish')}</Submit>
    </form>
  );
}

export function WithdrawFigureForm({ district, id, indicator }: { district: string; id: string; indicator: string }) {
  const t = useTranslations('website');
  const tr = useTranslations();
  const [state, action] = useActionState<WebsiteFormState, FormData>(withdrawFigureAction, {});
  const reasonId = useId();
  return (
    <details className="inline-form" open={Boolean(state.error)}>
      <summary className="btn btn-danger btn-sm" aria-label={t('figures.withdrawLabel', { indicator })}>{t('figures.withdraw')}</summary>
      <form action={action} className="mt-2 grid gap-2">
        <input type="hidden" name="district" value={district} />
        <input type="hidden" name="id" value={id} />
        <label htmlFor={reasonId} className="text-sm font-medium">{t('figures.reason')}</label>
        <textarea id={reasonId} name="reason" className="input" rows={2} maxLength={500} required />
        <Submit className="btn btn-danger btn-sm w-fit">{t('workflow.confirmWithdraw')}</Submit>
        {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
      </form>
    </details>
  );
}
