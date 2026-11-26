'use client';

import { useActionState, useState } from 'react';
import { useTranslations } from 'next-intl';
import { POST_KINDS, type PostItem } from '@serp/db/website';
import { savePostAction, type WebsiteFormState } from '@/app/actions/website';
import { Bilingual, SelectInput, TextArea, TextInput } from './fields';
import { FormChrome, useFieldError } from './form-chrome';
import { submitWithoutReset } from './use-submit';

/** ISO instant → `datetime-local` value in India time. */
const toLocalInput = (iso: string | null) => (iso ? new Date(Date.parse(iso) + 5.5 * 3_600_000).toISOString().slice(0, 16) : '');
/** ISO instant → calendar date in India. */
const toIstDate = (iso: string | null) => (iso ? new Date(Date.parse(iso) + 5.5 * 3_600_000).toISOString().slice(0, 10) : '');

export function PostForm({ district, item, readOnly, areaOnly, mandals, today }: {
  district: string; item: PostItem | null; readOnly: boolean; areaOnly: boolean; mandals: { id: string; name: string }[]; today: string;
}) {
  const t = useTranslations('website');
  const [state, action, pending] = useActionState<WebsiteFormState, FormData>(savePostAction, {});
  const err = useFieldError(state);
  const [kind, setKind] = useState<string>(item?.kind ?? 'announcement');
  const en = t('form.english');
  const te = t('form.telugu');
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate>
      <FormChrome state={state} pending={pending} district={district} item={item} readOnly={readOnly}>
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="grid gap-1.5">
            <label htmlFor="f-kind" className="text-sm font-medium">{t('updates.fields.kind')}</label>
            <select id="f-kind" name="kind" className="input" value={kind} onChange={(e) => setKind(e.target.value)}>
              {POST_KINDS.map((k) => <option key={k} value={k}>{t(`updates.kind.${k}`)}</option>)}
            </select>
          </div>
          <SelectInput name="geoUnitId" label={t('updates.fields.mandal')} hint={areaOnly ? undefined : t('updates.fields.mandalHint')}
            required={areaOnly} defaultValue={item?.geo_unit_id} emptyLabel={areaOnly ? '—' : t('list.wholeDistrict')}
            options={mandals.map((m) => ({ value: m.id, label: m.name }))} error={err('geoUnitId')} />
        </div>
        <Bilingual enTitle={en} teTitle={te}
          en={<>
            <TextInput name="titleEn" label={t('updates.fields.title')} langLabel={en} required maxLength={300} defaultValue={item?.title_en} error={err('titleEn')} />
            <TextArea name="summaryEn" label={t('updates.fields.summary')} langLabel={en} rows={2} maxLength={600} defaultValue={item?.summary_en} error={err('summaryEn')} />
            <TextArea name="bodyEn" label={t('updates.fields.body')} langLabel={en} hint={t('pages.fields.bodyHint')} rows={8} maxLength={20000} defaultValue={item?.body_en} error={err('bodyEn')} />
            {kind === 'event' ? <TextInput name="placeEn" label={t('updates.fields.place')} langLabel={en} maxLength={200} defaultValue={item?.place_en} error={err('placeEn')} /> : null}
          </>}
          te={<>
            <TextInput name="titleTe" label={t('updates.fields.title')} langLabel={te} lang="te" maxLength={300} defaultValue={item?.title_te} error={err('titleTe')} />
            <TextArea name="summaryTe" label={t('updates.fields.summary')} langLabel={te} lang="te" rows={2} maxLength={600} defaultValue={item?.summary_te} error={err('summaryTe')} />
            <TextArea name="bodyTe" label={t('updates.fields.body')} langLabel={te} lang="te" hint={t('pages.fields.bodyHint')} rows={8} maxLength={20000} defaultValue={item?.body_te} error={err('bodyTe')} />
            {kind === 'event' ? <TextInput name="placeTe" label={t('updates.fields.place')} langLabel={te} lang="te" maxLength={200} defaultValue={item?.place_te} error={err('placeTe')} /> : null}
          </>}
        />
        <div className="grid gap-4 sm:grid-cols-3">
          <TextInput name="issuedOn" type="date" label={t('updates.fields.issuedOn')} defaultValue={item?.issued_on} error={err('issuedOn')} />
          {kind === 'announcement' || kind === 'tender' ? (
            <TextInput name="lastDate" type="date" label={t('updates.fields.lastDate')} hint={t('updates.fields.lastDateHint')} defaultValue={item?.last_date} error={err('lastDate')} />
          ) : null}
          {kind === 'event' ? (
            <>
              <TextInput name="eventStartsAt" type="datetime-local" label={t('updates.fields.eventStarts')} defaultValue={toLocalInput(item?.event_starts_at ?? null)} error={err('eventStartsAt')} />
              <TextInput name="eventEndsAt" type="datetime-local" label={t('updates.fields.eventEnds')} defaultValue={toLocalInput(item?.event_ends_at ?? null)} error={err('eventEndsAt')} />
            </>
          ) : null}
          <TextInput name="referenceNo" label={t('updates.fields.referenceNo')} maxLength={120} defaultValue={item?.reference_no} error={err('referenceNo')} />
        </div>
        {kind === 'story' ? (
          <TextInput name="consentOn" type="date" max={today} label={t('updates.fields.consent')} hint={t('updates.fields.consentHint')}
            defaultValue={toIstDate(item?.consent_recorded_at ?? null)} error={err('consentOn')} />
        ) : null}
      </FormChrome>
    </form>
  );
}
