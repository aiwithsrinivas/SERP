'use client';

import { useActionState } from 'react';
import { useTranslations } from 'next-intl';
import { PRODUCER_TYPES, PRODUCT_PRODUCER_LINK_ROLE, type ProductItem } from '@serp/db/products';
import { saveProductAction } from '@/app/actions/products';
import type { WebsiteFormState } from '@/app/actions/website';
import { InstitutionPicker, type InstitutionOption } from '@/components/agri/institution-picker';
import { Bilingual, SelectInput, TextArea, TextInput } from './fields';
import { FormChrome, useFieldError } from './form-chrome';
import { submitWithoutReset } from './use-submit';

/**
 * Add or edit a product (DATABASE_DESIGN §10.3). Price, unit and minimum order are optional and start empty (never
 * pre-filled); the producer group is internal (only the producer type and the district are public, ADR-19); sending for
 * review needs the producer type and the date the group's consent was recorded. No photo upload in this slice.
 */
export function ProductForm({ district, item, readOnly, categories, producer, today }: {
  district: string; item: ProductItem | null; readOnly: boolean;
  categories: { value: string; label: string }[];
  producer: { current: InstitutionOption | null; initial: InstitutionOption[] } | null;
  today: string;
}) {
  const t = useTranslations('website');
  const [state, action, pending] = useActionState<WebsiteFormState, FormData>(saveProductAction, {});
  const err = useFieldError(state);
  const en = t('form.english');
  const te = t('form.telugu');
  const consent = item?.producer_consent_recorded_at
    ? new Date(Date.parse(item.producer_consent_recorded_at) + 5.5 * 3_600_000).toISOString().slice(0, 10) : null;
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="product-form">
      <FormChrome state={state} pending={pending} district={district} item={item} readOnly={readOnly}>
        <div className="grid gap-4 sm:grid-cols-2">
          <SelectInput name="category" label={t('products.fields.category')} required defaultValue={item?.category ?? ''} error={err('category')}
            emptyLabel="—" options={categories} />
          <TextInput name="slug" label={t('products.fields.slug')} hint={t('products.fields.slugHint')} maxLength={80}
            defaultValue={item?.slug} error={err('slug')} />
        </div>
        <Bilingual enTitle={en} teTitle={te}
          en={<>
            <TextInput name="nameEn" label={t('products.fields.name')} langLabel={en} required maxLength={200} defaultValue={item?.name_en} error={err('nameEn')} />
            <TextInput name="descriptionEn" label={t('products.fields.description')} langLabel={en} hint={t('products.fields.descriptionHint')} maxLength={300}
              defaultValue={item?.description_en} error={err('descriptionEn')} />
            <TextInput name="unitEn" label={t('products.fields.unit')} langLabel={en} hint={t('products.fields.unitHint')} maxLength={60}
              defaultValue={item?.unit_en} error={err('unitEn')} />
            <TextInput name="minOrderEn" label={t('products.fields.minOrder')} langLabel={en} maxLength={120} defaultValue={item?.min_order_en} error={err('minOrderEn')} />
            <TextInput name="availabilityEn" label={t('products.fields.availability')} langLabel={en} hint={t('products.fields.availabilityHint')} maxLength={200}
              defaultValue={item?.availability_en} error={err('availabilityEn')} />
            <TextArea name="noteEn" label={t('products.fields.note')} langLabel={en} hint={t('products.fields.noteHint')} maxLength={200} rows={2}
              defaultValue={item?.note_en} error={err('noteEn')} />
          </>}
          te={<>
            <TextInput name="nameTe" label={t('products.fields.name')} langLabel={te} lang="te" maxLength={200} defaultValue={item?.name_te} error={err('nameTe')} />
            <div className="flex items-center gap-2 text-sm">
              <input id="f-teWorking" name="teWorking" type="checkbox" defaultChecked={item?.te_working_translation ?? false} />
              <label htmlFor="f-teWorking">{t('products.fields.teWorking')}</label>
            </div>
            <TextInput name="descriptionTe" label={t('products.fields.description')} langLabel={te} lang="te" maxLength={300} defaultValue={item?.description_te} error={err('descriptionTe')} />
            <TextInput name="unitTe" label={t('products.fields.unit')} langLabel={te} lang="te" maxLength={60} defaultValue={item?.unit_te} error={err('unitTe')} />
            <TextInput name="minOrderTe" label={t('products.fields.minOrder')} langLabel={te} lang="te" maxLength={120} defaultValue={item?.min_order_te} error={err('minOrderTe')} />
            <TextInput name="availabilityTe" label={t('products.fields.availability')} langLabel={te} lang="te" maxLength={200} defaultValue={item?.availability_te} error={err('availabilityTe')} />
            <TextArea name="noteTe" label={t('products.fields.note')} langLabel={te} lang="te" maxLength={200} rows={2} defaultValue={item?.note_te} error={err('noteTe')} />
          </>}
        />
        <div className="grid gap-4 sm:grid-cols-2">
          <TextInput name="price" inputMode="decimal" label={t('products.fields.price')} hint={t('products.fields.priceHint')} maxLength={16}
            defaultValue={item?.price_inr === null || item?.price_inr === undefined ? '' : String(item.price_inr)} error={err('price')} />
          <TextInput name="sortOrder" inputMode="numeric" label={t('form.sortOrder')} hint={t('form.sortOrderHint')} defaultValue={String(item?.sort_order ?? 100)} error={err('sortOrder')} />
        </div>
        <fieldset className="prd-producer grid gap-4 rounded-[var(--radius-control)] border border-border-subtle p-3">
          <legend className="px-1 text-sm font-semibold">{t('products.producerTitle')}</legend>
          <p className="text-xs text-muted">{t('products.producerHint')}</p>
          <div className="grid gap-4 sm:grid-cols-2">
            <SelectInput name="producerType" label={t('products.fields.producerType')} hint={t('products.fields.producerTypeHint')}
              defaultValue={item?.producer_type ?? ''} error={err('producerType')} emptyLabel="—"
              options={PRODUCER_TYPES.map((k) => ({ value: k, label: t(`products.producerType.${k}`) }))} />
            <TextInput name="consentOn" type="date" label={t('products.fields.consent')} hint={t('products.fields.consentHint')} max={today}
              defaultValue={consent} error={err('consentOn')} />
          </div>
          {producer ? (
            <InstitutionPicker district={district} role={PRODUCT_PRODUCER_LINK_ROLE} name="producerInstitutionId" label={t('products.fields.producerGroup')}
              hint={t('products.fields.producerGroupHint')} current={producer.current} initial={producer.initial} error={err('producerInstitutionId')} />
          ) : (
            <input type="hidden" name="producerInstitutionId" value={item?.producer_institution_id ?? ''} />
          )}
        </fieldset>
        <p className="text-sm text-muted">{t('products.noPhoto')}</p>
      </FormChrome>
    </form>
  );
}
