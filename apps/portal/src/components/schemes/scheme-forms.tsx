'use client';

import { useActionState } from 'react';
import { useFormStatus } from 'react-dom';
import { useTranslations } from 'next-intl';
import {
  saveCatalogueAction, saveTargetAction, setDistrictSchemeAction, verifyTargetAction, type SchemeFormState,
} from '@/app/actions/schemes';
import { Notice } from '@/components/notice';
import { Bilingual, SelectInput, TextArea, TextInput } from '@/components/website/fields';
import { submitWithoutReset } from '@/components/website/use-submit';

function Submit({ children, busy }: { children: string; busy?: boolean }) {
  const status = useFormStatus();
  const pending = busy ?? status.pending;
  return <button type="submit" className="btn btn-primary w-fit" disabled={pending} aria-busy={pending}>{children}</button>;
}

function useErrors(state: SchemeFormState) {
  const tr = useTranslations();
  return { tr, err: (name: string) => (state.fields?.[name] ? tr(state.fields[name]) : null) };
}

/**
 * Enable or disable a scheme for the district, with its local labels and the reason (required). Shown only to holders
 * of proj.programme_district.manage with the delegated programme.enable; the database checks both again.
 */
export function DistrictSchemeForm({ district, code, status, rowVersion, localNameEn, localNameTe }: {
  district: string; code: string; status: 'enabled' | 'disabled' | null; rowVersion: number | null;
  localNameEn: string | null; localNameTe: string | null;
}) {
  const t = useTranslations('schemes.district');
  const [state, action, pending] = useActionState<SchemeFormState, FormData>(setDistrictSchemeAction, {});
  const { tr, err } = useErrors(state);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="district-form">
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="code" value={code} />
      <input type="hidden" name="rowVersion" value={rowVersion === null ? '' : String(rowVersion)} />
      <fieldset className="grid gap-2">
        <legend className="text-sm font-medium">{t('statusLabel')}</legend>
        {(['enabled', 'disabled'] as const).map((x) => (
          <label key={x} className="flex items-center gap-2 text-sm">
            <input type="radio" name="status" value={x} defaultChecked={x === status} />
            {t(`statusOption.${x}`)}
          </label>
        ))}
        {err('status') ? <p className="field-error">{err('status')}</p> : null}
      </fieldset>
      <Bilingual enTitle={tr('website.form.english')} teTitle={tr('website.form.telugu')}
        en={<TextInput name="localNameEn" label={t('localName')} langLabel={tr('website.form.english')} hint={t('localNameHint')} maxLength={160} defaultValue={localNameEn} error={err('localNameEn')} />}
        te={<TextInput name="localNameTe" label={t('localName')} langLabel={tr('website.form.telugu')} lang="te" maxLength={200} defaultValue={localNameTe} error={err('localNameTe')} />}
      />
      <TextArea name="noteEn" label={t('note')} hint={t('noteHint')} required maxLength={1000} rows={3} error={err('noteEn')} />
      <Submit busy={pending}>{t('save')}</Submit>
    </form>
  );
}

/**
 * Set a target (step 2 of /targets/new: the period and place come from step 1) or change one (id + row version).
 * Nothing is pre-filled (CLAUDE.md principle 7): the DRDA types the number from its letter or plan, and its source.
 */
export function TargetValueForm({ district, code, unitLabel, integer, period, id, rowVersion }: {
  district: string; code: string; unitLabel: string; integer: boolean;
  period: { financialYear: string; quarter: number | null; place: string } | null; id: string | null; rowVersion: number | null;
}) {
  const t = useTranslations('schemes.targets.form');
  const [state, action, pending] = useActionState<SchemeFormState, FormData>(saveTargetAction, {});
  const { tr, err } = useErrors(state);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="target-form">
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="scheme" value={code} />
      {period ? (
        <>
          <input type="hidden" name="financialYear" value={period.financialYear} />
          <input type="hidden" name="quarter" value={period.quarter === null ? '' : String(period.quarter)} />
          <input type="hidden" name="place" value={period.place} />
        </>
      ) : null}
      {id ? <input type="hidden" name="id" value={id} /> : null}
      {rowVersion !== null ? <input type="hidden" name="rowVersion" value={String(rowVersion)} /> : null}
      <TextInput name="value" label={t('value')} hint={t('valueHint', { unit: unitLabel })} inputMode={integer ? 'numeric' : 'decimal'} required error={err('value')} />
      <Bilingual enTitle={tr('website.form.english')} teTitle={tr('website.form.telugu')}
        en={<TextInput name="sourceNoteEn" label={t('source')} langLabel={tr('website.form.english')} hint={t('sourceHint')} required maxLength={1000} error={err('sourceNoteEn')} />}
        te={<TextInput name="sourceNoteTe" label={t('source')} langLabel={tr('website.form.telugu')} lang="te" maxLength={1500} error={err('sourceNoteTe')} />}
      />
      <Notice tone="info">{t('note')}</Notice>
      <Submit busy={pending}>{id ? t('change') : t('save')}</Submit>
    </form>
  );
}

/** reported → verified. Shown only to holders of proj.target.verify who did not set or last change the target. */
export function VerifyTargetForm({ district, code, id, rowVersion }: { district: string; code: string; id: string; rowVersion: number }) {
  const t = useTranslations('schemes.targets.detail');
  const tr = useTranslations();
  const [state, action] = useActionState<SchemeFormState, FormData>(verifyTargetAction, {});
  return (
    <form action={action} className="grid gap-3" data-testid="verify-target-form">
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="code" value={code} />
      <input type="hidden" name="id" value={id} />
      <input type="hidden" name="rowVersion" value={String(rowVersion)} />
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
      <Submit>{t('verify')}</Submit>
    </form>
  );
}

export interface CatalogueValues {
  code: string;
  rowVersion: number;
  nameEn: string;
  nameTe: string | null;
  fullNameEn: string | null;
  nameConfirmed: boolean;
  sectorCode: string | null;
  beneficiaryType: string | null;
  fundingSourceEn: string | null;
  eligibilityEn: string | null;
  eligibilityTe: string | null;
  factsSourceEn: string | null;
  measureIndicatorCode: string | null;
}

type Option = { value: string; label: string };

/**
 * State master (CORE_FOUNDATION §12): add a scheme (no `values`) or change one. Shown only when the caller may manage the
 * catalogue (Super Admin, or a State Admin the Super Admin delegated); the database checks again.
 */
export function CatalogueForm({ district, values, categories, sectors, beneficiaries, measures }: {
  district: string; values: CatalogueValues | null; categories: Option[]; sectors: Option[]; beneficiaries: Option[]; measures: Option[];
}) {
  const t = useTranslations('schemes.catalogue.form');
  const [state, action, pending] = useActionState<SchemeFormState, FormData>(saveCatalogueAction, {});
  const { tr, err } = useErrors(state);
  const v = values;
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="catalogue-form">
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      {v ? (
        <>
          <input type="hidden" name="code" value={v.code} />
          <input type="hidden" name="rowVersion" value={String(v.rowVersion)} />
        </>
      ) : (
        <div className="grid gap-4 sm:grid-cols-2">
          <TextInput name="code" label={t('code')} hint={t('codeHint')} required maxLength={80} error={err('code')} />
          <SelectInput name="categoryCode" label={t('category')} required emptyLabel={t('choose')} options={categories} error={err('categoryCode')} />
        </div>
      )}
      <Bilingual enTitle={tr('website.form.english')} teTitle={tr('website.form.telugu')}
        en={<TextInput name="nameEn" label={t('name')} langLabel={tr('website.form.english')} required maxLength={160} defaultValue={v?.nameEn} error={err('nameEn')} />}
        te={<TextInput name="nameTe" label={t('name')} langLabel={tr('website.form.telugu')} lang="te" hint={t('nameTeHint')} maxLength={200} defaultValue={v?.nameTe} error={err('nameTe')} />}
      />
      <div className="grid gap-4 sm:grid-cols-2">
        <TextInput name="fullNameEn" label={t('fullName')} maxLength={300} defaultValue={v?.fullNameEn} error={err('fullNameEn')} />
        <SelectInput name="nameConfirmed" label={t('nameConfirmed')} defaultValue={v?.nameConfirmed ? 'true' : 'false'}
          options={[{ value: 'false', label: t('nameConfirmedNo') }, { value: 'true', label: t('nameConfirmedYes') }]} />
        <SelectInput name="sectorCode" label={t('sector')} emptyLabel={t('notSupplied')} defaultValue={v?.sectorCode} options={sectors} error={err('sectorCode')} />
        <SelectInput name="beneficiaryType" label={t('beneficiary')} emptyLabel={t('notSupplied')} defaultValue={v?.beneficiaryType} options={beneficiaries} error={err('beneficiaryType')} />
        <TextInput name="fundingSourceEn" label={t('funding')} maxLength={300} defaultValue={v?.fundingSourceEn} error={err('fundingSourceEn')} />
        <SelectInput name="measureIndicatorCode" label={t('measure')} hint={t('measureHint')} emptyLabel={t('noMeasure')} defaultValue={v?.measureIndicatorCode} options={measures} error={err('measureIndicatorCode')} />
      </div>
      <Bilingual enTitle={tr('website.form.english')} teTitle={tr('website.form.telugu')}
        en={<TextArea name="eligibilityEn" label={t('eligibility')} langLabel={tr('website.form.english')} maxLength={2000} rows={4} defaultValue={v?.eligibilityEn} error={err('eligibilityEn')} />}
        te={<TextArea name="eligibilityTe" label={t('eligibility')} langLabel={tr('website.form.telugu')} lang="te" maxLength={3000} rows={4} defaultValue={v?.eligibilityTe} error={err('eligibilityTe')} />}
      />
      <TextInput name="factsSourceEn" label={t('factsSource')} hint={t('factsSourceHint')} maxLength={1000} defaultValue={v?.factsSourceEn} error={err('factsSourceEn')} />
      <Notice tone="info">{t('note')}</Notice>
      <Submit busy={pending}>{v ? t('save') : t('add')}</Submit>
    </form>
  );
}
