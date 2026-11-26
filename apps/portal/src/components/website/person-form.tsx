'use client';

import { useActionState } from 'react';
import { useTranslations } from 'next-intl';
import { PERSON_KINDS, type PersonItem } from '@serp/db/website';
import { savePersonAction, type WebsiteFormState } from '@/app/actions/website';
import { Bilingual, SelectInput, TextInput } from './fields';
import { FormChrome, useFieldError } from './form-chrome';
import { submitWithoutReset } from './use-submit';

export function PersonForm({ district, item, readOnly }: { district: string; item: PersonItem | null; readOnly: boolean }) {
  const t = useTranslations('website');
  const [state, action, pending] = useActionState<WebsiteFormState, FormData>(savePersonAction, {});
  const err = useFieldError(state);
  const en = t('form.english');
  const te = t('form.telugu');
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate>
      <FormChrome state={state} pending={pending} district={district} item={item} readOnly={readOnly}>
        <SelectInput name="kind" label={t('people.fields.kind')} defaultValue={item?.kind ?? 'leader'} error={err('kind')}
          options={PERSON_KINDS.map((k) => ({ value: k, label: t(`people.kind.${k}`) }))} />
        <Bilingual enTitle={en} teTitle={te}
          en={<>
            <TextInput name="designationEn" label={t('people.fields.designation')} langLabel={en} required maxLength={200} defaultValue={item?.designation_en} error={err('designationEn')} />
            <TextInput name="nameEn" label={t('people.fields.name')} langLabel={en} hint={t('people.fields.nameHint')} maxLength={200} defaultValue={item?.name_en} error={err('nameEn')} />
            <TextInput name="organisationEn" label={t('people.fields.organisation')} langLabel={en} maxLength={200} defaultValue={item?.organisation_en} error={err('organisationEn')} />
          </>}
          te={<>
            <TextInput name="designationTe" label={t('people.fields.designation')} langLabel={te} lang="te" maxLength={200} defaultValue={item?.designation_te} error={err('designationTe')} />
            <TextInput name="nameTe" label={t('people.fields.name')} langLabel={te} lang="te" maxLength={200} defaultValue={item?.name_te} error={err('nameTe')} />
            <TextInput name="organisationTe" label={t('people.fields.organisation')} langLabel={te} lang="te" maxLength={200} defaultValue={item?.organisation_te} error={err('organisationTe')} />
          </>}
        />
        <div className="grid gap-4 sm:grid-cols-2">
          <TextInput name="officePhone" type="tel" inputMode="tel" label={t('people.fields.phone')} hint={t('offices.fields.phoneHint')} maxLength={20} defaultValue={item?.office_phone} error={err('officePhone')} />
          <TextInput name="sortOrder" inputMode="numeric" label={t('form.sortOrder')} hint={t('form.sortOrderHint')} defaultValue={String(item?.sort_order ?? 100)} error={err('sortOrder')} />
        </div>
        <p className="text-sm text-muted">{t('people.noPhoto')}</p>
      </FormChrome>
    </form>
  );
}
