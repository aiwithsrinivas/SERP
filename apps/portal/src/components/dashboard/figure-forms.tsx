'use client';

import { useActionState } from 'react';
import { useFormStatus } from 'react-dom';
import { useTranslations } from 'next-intl';
import {
  correctFigureAction, createFigureAction, verifyFigureAction, withdrawFigureAction, type FigureFormState,
} from '@/app/actions/figures';
import { Notice } from '@/components/notice';
import { Bilingual, SelectInput, TextArea, TextInput } from '@/components/website/fields';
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

/** Values a form starts with (plain strings in the form's own format; the server parses them again). */
export interface FigureInitial {
  value?: string;
  targetValue?: string;
  achievedValue?: string;
  asOf?: string;
  periodLabel?: string;
  sourceNoteEn?: string;
  sourceNoteTe?: string;
}

function Submit({ children, busy, className = 'btn btn-primary w-fit' }: { children: string; busy?: boolean; className?: string }) {
  const status = useFormStatus();
  const pending = busy ?? status.pending;
  return <button type="submit" className={className} disabled={pending} aria-busy={pending}>{children}</button>;
}

/** The value fields of an indicator: one value, or target + achieved for a pair. */
function ValueFields({ indicator, initial, err }: { indicator: FormIndicator; initial: FigureInitial; err: (name: string) => string | null }) {
  const t = useTranslations('programmes.figures.new');
  const mode = indicator.integer ? 'numeric' : 'decimal';
  const hint = t('unitHint', { unit: indicator.unitLabel });
  return indicator.shape === 'value' ? (
    <TextInput name="value" label={t('value')} hint={hint} inputMode={mode} required error={err('value')} defaultValue={initial.value ?? null} />
  ) : (
    <>
      <TextInput name="targetValue" label={indicator.targetLabel} hint={hint} inputMode={mode} required error={err('targetValue')} defaultValue={initial.targetValue ?? null} />
      <TextInput name="achievedValue" label={indicator.achievedLabel} hint={hint} inputMode={mode} required error={err('achievedValue')} defaultValue={initial.achievedValue ?? null} />
    </>
  );
}

/**
 * Record a reported figure. Opened from a tile, a board card or the figures list (*Update*), it is already pointed at the
 * indicator and programme or sector, and the value fields start with the value shown now so the user only corrects it
 * (owner request; OPEN_DECISIONS #162 supersedes "never pre-filled"). The as-of date starts today (IST), so the new row
 * is the one the tiles show. The source is always typed. The server validates against the registry; the database again.
 */
export function CreateFigureForm({ district, indicator, programmes, sectors, today, initial = {}, programme = null, sector = null, from = null }: {
  district: string; indicator: FormIndicator; programmes: { group: string; options: { value: string; label: string }[] }[];
  sectors: { value: string; label: string }[]; today: string; initial?: FigureInitial; programme?: string | null; sector?: string | null;
  from?: string | null;
}) {
  const t = useTranslations('programmes.figures.new');
  const tr = useTranslations();
  const [state, action, pending] = useActionState<FigureFormState, FormData>(createFigureAction, {});
  const err = (name: string) => (state.fields?.[name] ? tr(state.fields[name]) : null);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="figure-form">
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="indicatorCode" value={indicator.code} />
      {from ? <input type="hidden" name="from" value={from} /> : null}
      <div className="grid gap-4 sm:grid-cols-2">
        {indicator.dimension === 'programme' ? (
          <div className="grid gap-1.5">
            <label htmlFor="f-programmeCode" className="text-sm font-medium">{t('programme')} <span aria-hidden="true" className="text-muted">*</span></label>
            <select id="f-programmeCode" name="programmeCode" className="input" defaultValue={programme ?? ''} required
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
          <SelectInput name="sectorCode" label={t('sector')} required emptyLabel={t('choose')} options={sectors} error={err('sectorCode')} defaultValue={sector} />
        ) : null}
        <ValueFields indicator={indicator} initial={initial} err={err} />
        <TextInput name="asOf" type="date" max={today} label={t('asOf')} hint={t('asOfHint')} required error={err('asOf')} defaultValue={initial.asOf ?? today} />
        <TextInput name="periodLabel" label={t('period')} hint={t('periodHint')} maxLength={120} error={err('periodLabel')} defaultValue={initial.periodLabel ?? null} />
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

/**
 * Correct a REPORTED figure in place (value, as-of date, period, source), pre-filled with what it says now. Shown only to
 * holders of proj.aggregate.create while the row is reported; the database decides (proj.tg_aggregate_guard).
 */
export function CorrectFigureForm({ district, id, rowVersion, indicator, initial, today }: {
  district: string; id: string; rowVersion: number; indicator: FormIndicator; initial: FigureInitial; today: string;
}) {
  const t = useTranslations('programmes.figures.new');
  const td = useTranslations('programmes.figures.detail');
  const tr = useTranslations();
  const [state, action, pending] = useActionState<FigureFormState, FormData>(correctFigureAction, {});
  const err = (name: string) => (state.fields?.[name] ? tr(state.fields[name]) : null);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="correct-form">
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="id" value={id} />
      <input type="hidden" name="rowVersion" value={String(rowVersion)} />
      <div className="grid gap-4 sm:grid-cols-2">
        <ValueFields indicator={indicator} initial={initial} err={err} />
        <TextInput name="asOf" type="date" max={today} label={t('asOf')} hint={t('asOfHint')} required error={err('asOf')} defaultValue={initial.asOf ?? today} />
        <TextInput name="periodLabel" label={t('period')} hint={t('periodHint')} maxLength={120} error={err('periodLabel')} defaultValue={initial.periodLabel ?? null} />
      </div>
      <Bilingual enTitle={tr('website.form.english')} teTitle={tr('website.form.telugu')}
        en={<TextInput name="sourceNoteEn" label={t('source')} langLabel={tr('website.form.english')} hint={t('sourceHint')} required maxLength={1000} error={err('sourceNoteEn')} defaultValue={initial.sourceNoteEn ?? null} />}
        te={<TextInput name="sourceNoteTe" label={t('source')} langLabel={tr('website.form.telugu')} lang="te" maxLength={1500} error={err('sourceNoteTe')} defaultValue={initial.sourceNoteTe ?? null} />}
      />
      <Submit busy={pending}>{td('correctSave')}</Submit>
    </form>
  );
}

/** Withdraw a figure with a reason (no tile shows it afterwards; it stays in the history). */
export function WithdrawFigureForm({ district, id, rowVersion }: { district: string; id: string; rowVersion: number }) {
  const td = useTranslations('programmes.figures.detail');
  const tr = useTranslations();
  const [state, action, pending] = useActionState<FigureFormState, FormData>(withdrawFigureAction, {});
  const err = (name: string) => (state.fields?.[name] ? tr(state.fields[name]) : null);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-3" noValidate data-testid="withdraw-form">
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="id" value={id} />
      <input type="hidden" name="rowVersion" value={String(rowVersion)} />
      <TextArea name="reason" label={td('withdrawReason')} hint={td('withdrawHint')} required maxLength={500} rows={3} error={err('reason')} />
      <Submit busy={pending} className="btn btn-danger w-fit">{td('withdraw')}</Submit>
    </form>
  );
}

/** reported → verified. Shown only to holders of proj.aggregate.verify who did not record or correct the figure. */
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
