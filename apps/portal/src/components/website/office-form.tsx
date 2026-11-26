'use client';

import { useActionState, useState } from 'react';
import { useTranslations } from 'next-intl';
import { OFFICE_KINDS, type OfficeItem } from '@serp/db/website';
import { saveOfficeAction, type WebsiteFormState } from '@/app/actions/website';
import { Bilingual, SelectInput, TextArea, TextInput } from './fields';
import { FormChrome, useFieldError } from './form-chrome';
import { submitWithoutReset } from './use-submit';

export function OfficeForm({ district, item, readOnly, areaOnly, mandals }: {
  district: string; item: OfficeItem | null; readOnly: boolean; areaOnly: boolean; mandals: { id: string; name: string }[];
}) {
  const t = useTranslations('website');
  const [state, action, pending] = useActionState<WebsiteFormState, FormData>(saveOfficeAction, {});
  const err = useFieldError(state);
  const kinds: readonly string[] = areaOnly ? ['mandal'] : OFFICE_KINDS;
  const [kind, setKind] = useState<string>(item?.kind ?? kinds[0] ?? 'drda');
  const en = t('form.english');
  const te = t('form.telugu');
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate>
      <FormChrome state={state} pending={pending} district={district} item={item} readOnly={readOnly}>
        {areaOnly ? <p className="text-sm text-muted">{t('offices.areaOnly')}</p> : null}
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="grid gap-1.5">
            <label htmlFor="f-kind" className="text-sm font-medium">{t('offices.fields.kind')}</label>
            <select id="f-kind" name="kind" className="input" value={kind} onChange={(e) => setKind(e.target.value)}>
              {kinds.map((k) => <option key={k} value={k}>{t(`offices.kind.${k}`)}</option>)}
            </select>
          </div>
          {kind !== 'drda' ? (
            <SelectInput name="geoUnitId" label={t('offices.fields.mandal')} required={kind === 'mandal'} defaultValue={item?.geo_unit_id}
              emptyLabel="—" options={mandals.map((m) => ({ value: m.id, label: m.name }))} error={err('geoUnitId')} />
          ) : null}
        </div>
        <Bilingual enTitle={en} teTitle={te}
          en={<>
            <TextInput name="nameEn" label={t('offices.fields.name')} langLabel={en} required maxLength={200} defaultValue={item?.name_en} error={err('nameEn')} />
            <TextArea name="addressEn" label={t('offices.fields.address')} langLabel={en} rows={3} maxLength={500} defaultValue={item?.address_en} error={err('addressEn')} />
            <TextInput name="hoursEn" label={t('offices.fields.hours')} langLabel={en} maxLength={200} defaultValue={item?.hours_en} error={err('hoursEn')} />
            <TextArea name="servicesEn" label={t('offices.fields.services')} langLabel={en} rows={3} maxLength={1000} defaultValue={item?.services_en} error={err('servicesEn')} />
          </>}
          te={<>
            <TextInput name="nameTe" label={t('offices.fields.name')} langLabel={te} lang="te" maxLength={200} defaultValue={item?.name_te} error={err('nameTe')} />
            <TextArea name="addressTe" label={t('offices.fields.address')} langLabel={te} lang="te" rows={3} maxLength={500} defaultValue={item?.address_te} error={err('addressTe')} />
            <TextInput name="hoursTe" label={t('offices.fields.hours')} langLabel={te} lang="te" maxLength={200} defaultValue={item?.hours_te} error={err('hoursTe')} />
            <TextArea name="servicesTe" label={t('offices.fields.services')} langLabel={te} lang="te" rows={3} maxLength={1000} defaultValue={item?.services_te} error={err('servicesTe')} />
          </>}
        />
        <div className="grid gap-4 sm:grid-cols-3">
          <TextInput name="phone" type="tel" inputMode="tel" label={t('offices.fields.phone')} hint={t('offices.fields.phoneHint')} maxLength={20} defaultValue={item?.phone} error={err('phone')} />
          <TextInput name="email" type="email" inputMode="email" label={t('offices.fields.email')} maxLength={254} defaultValue={item?.email} error={err('email')} />
          <TextInput name="sortOrder" inputMode="numeric" label={t('form.sortOrder')} hint={t('form.sortOrderHint')} defaultValue={String(item?.sort_order ?? 100)} error={err('sortOrder')} />
        </div>
      </FormChrome>
    </form>
  );
}
