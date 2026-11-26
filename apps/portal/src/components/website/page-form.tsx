'use client';

import { useActionState, useState } from 'react';
import { useTranslations } from 'next-intl';
import { ABOUT_PAGE_SLUGS, PAGE_KINDS, POLICY_PAGE_SLUGS, SCHEME_CATEGORIES, type PageItem } from '@serp/db/website';
import { savePageAction, type WebsiteFormState } from '@/app/actions/website';
import { Bilingual, SelectInput, TextArea, TextInput } from './fields';
import { FormChrome, useFieldError } from './form-chrome';
import { submitWithoutReset } from './use-submit';

export function PageForm({ district, item, readOnly }: { district: string; item: PageItem | null; readOnly: boolean }) {
  const t = useTranslations('website');
  const [state, action, pending] = useActionState<WebsiteFormState, FormData>(savePageAction, {});
  const err = useFieldError(state);
  const [kind, setKind] = useState<string>(item?.kind ?? 'page');
  const slots: readonly string[] = kind === 'policy' ? POLICY_PAGE_SLUGS : ABOUT_PAGE_SLUGS;
  const en = t('form.english');
  const te = t('form.telugu');
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate>
      <FormChrome state={state} pending={pending} district={district} item={item} readOnly={readOnly}>
        <div className="grid gap-4 sm:grid-cols-3">
          <div className="grid gap-1.5">
            <label htmlFor="f-kind" className="text-sm font-medium">{t('pages.fields.kind')}</label>
            <select id="f-kind" name="kind" className="input" value={kind} onChange={(e) => setKind(e.target.value)}>
              {PAGE_KINDS.map((k) => <option key={k} value={k}>{t(`pages.kind.${k}`)}</option>)}
            </select>
          </div>
          {kind === 'scheme' ? (
            <>
              <TextInput name="slug" label={t('pages.fields.slug')} hint={t('pages.fields.slugHint')} required maxLength={80}
                defaultValue={item?.kind === 'scheme' ? item.slug : ''} error={err('slug')} />
              <SelectInput name="category" label={t('pages.fields.category')} defaultValue={item?.category} emptyLabel={t('pages.fields.noCategory')}
                options={SCHEME_CATEGORIES.map((c) => ({ value: c, label: t(`pages.categories.${c}`) }))} error={err('category')} />
            </>
          ) : (
            <SelectInput key={kind} name="slot" label={t('pages.fields.slot')} required defaultValue={item?.kind === kind ? item.slug : slots[0]}
              options={slots.map((s) => ({ value: s, label: t(`pages.slugs.${s}`) }))} error={err('slot')} />
          )}
        </div>
        <Bilingual enTitle={en} teTitle={te}
          en={<>
            <TextInput name="titleEn" label={t('pages.fields.title')} langLabel={en} maxLength={200} defaultValue={item?.title_en} error={err('titleEn')} />
            <TextInput name="summaryEn" label={t('pages.fields.summary')} langLabel={en} maxLength={500} defaultValue={item?.summary_en} error={err('summaryEn')} />
            <TextArea name="bodyEn" label={t('pages.fields.body')} langLabel={en} hint={t('pages.fields.bodyHint')} rows={12} maxLength={50000} defaultValue={item?.body_en} error={err('bodyEn')} />
          </>}
          te={<>
            <TextInput name="titleTe" label={t('pages.fields.title')} langLabel={te} lang="te" maxLength={200} defaultValue={item?.title_te} error={err('titleTe')} />
            <TextInput name="summaryTe" label={t('pages.fields.summary')} langLabel={te} lang="te" maxLength={500} defaultValue={item?.summary_te} error={err('summaryTe')} />
            <TextArea name="bodyTe" label={t('pages.fields.body')} langLabel={te} lang="te" hint={t('pages.fields.bodyHint')} rows={12} maxLength={50000} defaultValue={item?.body_te} error={err('bodyTe')} />
          </>}
        />
        <TextInput name="sortOrder" inputMode="numeric" label={t('form.sortOrder')} hint={t('form.sortOrderHint')} defaultValue={String(item?.sort_order ?? 100)} error={err('sortOrder')} />
      </FormChrome>
    </form>
  );
}
