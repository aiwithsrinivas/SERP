'use client';

import { useActionState, useEffect, useRef, useState, useTransition } from 'react';
import { useTranslations } from 'next-intl';
import { INSTITUTION_STATUSES, LEGAL_FORMS, MEETING_FREQUENCIES, type InstRecord, type InstType } from '@serp/db/institutions';
import { Notice } from '@/components/notice';
import { SelectInput, TextInput } from '@/components/website/fields';
import { submitWithoutReset } from '@/components/website/use-submit';
import { parentOptionsAction, saveInstitutionAction, villageOptionsAction, type InstFormState, type Option } from '@/app/actions/institutions';

/**
 * Add or edit an institution of one configured type: profile, place with cascading geography (mandal -> village, or the
 * whole district when the type allows it), the parent (only valid parent types of the same district, those containing the
 * place first) and the type's counts. Counts only: no member or shareholder names (OPEN_DECISIONS #10).
 * The database checks everything again (RLS, place level, parent rules, same district).
 */
export function InstitutionForm({ district, type, record, districtUnitId, mandals, initialVillages, initialParents, allowDistrict,
  typeShorts, typeName }: {
  district: string; type: InstType; record: InstRecord | null; districtUnitId: string | null; mandals: Option[];
  initialVillages: Option[]; initialParents: Option[]; allowDistrict: boolean; typeShorts: Record<string, string>; typeName: string;
}) {
  const t = useTranslations('institutions');
  const tr = useTranslations();
  const [state, action, pending] = useActionState<InstFormState, FormData>(saveInstitutionAction, {});
  const err = (name: string) => (state.fields?.[name] ? tr(state.fields[name]) : null);

  const levels = type.geo_levels;
  const districtAllowed = levels.includes('district') && allowDistrict && districtUnitId !== null;
  const localAllowed = levels.some((l) => l !== 'district');
  const villageAllowed = levels.some((l) => l === 'village' || l === 'habitation');
  const villageRequired = villageAllowed && !levels.some((l) => l === 'mandal' || l === 'cluster');
  const initialLevel: 'district' | 'mandal' = record ? (record.geo.level === 'district' ? 'district' : 'mandal')
    : localAllowed ? 'mandal' : 'district';

  const [placeLevel, setPlaceLevel] = useState<'district' | 'mandal'>(initialLevel);
  const [mandalId, setMandalId] = useState<string>(record?.geo.mandal_id ?? (mandals.length === 1 ? mandals[0]!.id : ''));
  const [villageId, setVillageId] = useState<string>(record && record.geo.level === 'village' ? record.geo.id ?? '' : '');
  const [villages, setVillages] = useState<Option[]>(initialVillages);
  const [parents, setParents] = useState<Option[]>(initialParents);
  const [parentId, setParentId] = useState<string>(record?.parents[0]?.id ?? '');
  const [loading, startLoading] = useTransition();
  const firstRun = useRef(true);

  const unitId = placeLevel === 'district' ? districtUnitId : villageId || mandalId || null;

  useEffect(() => {
    if (firstRun.current) return;
    if (!mandalId || !villageAllowed) { setVillages([]); return; }
    startLoading(async () => setVillages(await villageOptionsAction(district, mandalId)));
  }, [district, mandalId, villageAllowed]);

  useEffect(() => {
    if (firstRun.current) { firstRun.current = false; return; }
    if (type.parent_types.length === 0) return;
    startLoading(async () => setParents(await parentOptionsAction(district, type.code, unitId)));
  }, [district, type.code, type.parent_types.length, unitId]);

  const parentKind = type.parent_types.some((p) => p.link_kind === 'member_of') ? 'member_of' : 'promoted_by';
  const d = record?.details;
  const f = record?.fpo;
  const yesNo = (v: boolean | null | undefined) => (v === true ? 'yes' : v === false ? 'no' : '');

  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-5" noValidate>
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="type" value={type.code} />
      <input type="hidden" name="detailsKind" value={type.details_kind ?? ''} />
      {record ? (
        <>
          <input type="hidden" name="id" value={record.id} />
          <input type="hidden" name="rowVersion" value={String(record.row_version)} />
        </>
      ) : null}

      <section className="card grid gap-4 p-4" aria-labelledby="sec-profile">
        <h2 id="sec-profile" className="font-semibold">{t('form.profile')}</h2>
        <div className="grid gap-4 sm:grid-cols-2">
          <TextInput name="nameEn" label={t('form.nameEn')} required maxLength={200} defaultValue={record?.name_en} error={err('nameEn')} />
          <TextInput name="nameTe" label={t('form.nameTe')} lang="te" maxLength={200} defaultValue={record?.name_te} error={err('nameTe')} />
        </div>
        <div className="grid gap-4 sm:grid-cols-3">
          <TextInput name="officialCode" label={t('form.code')} hint={t('form.codeHint')} maxLength={60} defaultValue={record?.official_code}
            error={err('officialCode')} />
          <TextInput name="formedOn" type="date" label={t('form.formedOn')} defaultValue={record?.formed_on} error={err('formedOn')} />
          <SelectInput name="status" label={t('form.status')} required defaultValue={record?.status ?? 'active'} error={err('status')}
            options={INSTITUTION_STATUSES.map((s) => ({ value: s, label: t(`status.${s}`) }))} />
        </div>
      </section>

      <section className="card grid gap-4 p-4" aria-labelledby="sec-place">
        <div>
          <h2 id="sec-place" className="font-semibold">{t('form.location')}</h2>
          <p className="text-xs text-muted">{t('form.placeHint')}</p>
        </div>
        <input type="hidden" name="districtUnitId" value={districtUnitId ?? ''} />
        {districtAllowed && localAllowed ? (
          <fieldset className="grid gap-2">
            <legend className="text-sm font-medium">{t('form.placeLevel')}</legend>
            <div className="flex flex-wrap gap-4">
              {(['district', 'mandal'] as const).map((lv) => (
                <label key={lv} className="inline-flex items-center gap-2 text-sm">
                  <input type="radio" name="placeLevel" value={lv} checked={placeLevel === lv} onChange={() => setPlaceLevel(lv)} />
                  {lv === 'district' ? t('form.wholeDistrict') : t('form.inMandal')}
                </label>
              ))}
            </div>
          </fieldset>
        ) : <input type="hidden" name="placeLevel" value={placeLevel} />}
        {!districtAllowed && !localAllowed ? <Notice tone="warn">{t('form.noPlace')}</Notice> : null}
        {placeLevel === 'mandal' && localAllowed ? (
          <div className="grid gap-4 sm:grid-cols-2">
            <div className="grid gap-1.5">
              <label htmlFor="f-mandalId" className="text-sm font-medium">{t('form.mandal')} <span aria-hidden="true" className="text-muted">*</span></label>
              <select id="f-mandalId" name="mandalId" className="input" value={mandalId} required
                aria-invalid={err('mandalId') ? true : undefined} aria-describedby={err('mandalId') ? 'f-mandalId-error' : undefined}
                onChange={(e) => { setMandalId(e.target.value); setVillageId(''); }}>
                <option value="">{t('form.chooseMandal')}</option>
                {mandals.map((m) => <option key={m.id} value={m.id}>{m.label}</option>)}
              </select>
              {err('mandalId') ? <p id="f-mandalId-error" className="field-error">{err('mandalId')}</p> : null}
            </div>
            {villageAllowed ? (
              <div className="grid gap-1.5">
                <label htmlFor="f-villageId" className="text-sm font-medium">
                  {t('form.village')}{villageRequired ? <span aria-hidden="true" className="text-muted"> *</span> : null}
                </label>
                <select id="f-villageId" name="villageId" className="input" value={villageId} disabled={!mandalId || loading}
                  aria-busy={loading} onChange={(e) => setVillageId(e.target.value)}>
                  <option value="">{villageRequired ? t('form.chooseVillage') : t('form.noVillage')}</option>
                  {villages.map((v) => <option key={v.id} value={v.id}>{v.hint ? `${v.label} · ${v.hint}` : v.label}</option>)}
                </select>
              </div>
            ) : null}
          </div>
        ) : null}
        {placeLevel === 'district' ? <p className="text-sm">{t('form.districtLevelNote')}</p> : null}
      </section>

      {type.parent_types.length > 0 ? (
        <section className="card grid gap-3 p-4" aria-labelledby="sec-parent">
          <div>
            <h2 id="sec-parent" className="font-semibold">{t(`form.parentTitle.${parentKind}`)}</h2>
            <p className="text-xs text-muted">{t('form.parentHint', { types: type.parent_types.map((p) => typeShorts[p.type] ?? p.type).join(' / ') })}</p>
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="f-parentId" className="text-sm font-medium">{t('form.parent')}</label>
            <select id="f-parentId" name="parentId" className="input" value={parentId} aria-busy={loading}
              onChange={(e) => setParentId(e.target.value)}>
              <option value="">{t('form.parentNone')}</option>
              {parents.map((p) => (
                <option key={p.id} value={p.id}>
                  {[p.type ? typeShorts[p.type] ?? p.type : null, p.label, p.hint].filter(Boolean).join(' · ')}
                </option>
              ))}
            </select>
            {parents.length === 0 ? <p className="text-xs text-muted">{t('form.parentEmpty')}</p> : null}
            {err('parentId') ? <p className="field-error">{err('parentId')}</p> : null}
          </div>
        </section>
      ) : null}

      {type.details_kind ? (
        <section className="card grid gap-4 p-4" aria-labelledby="sec-details">
          <div>
            <h2 id="sec-details" className="font-semibold">{t('form.details')}</h2>
            <p className="text-xs text-muted">{t('form.noPersons')}</p>
          </div>
          {type.details_kind === 'shg' ? (
            <div className="grid gap-4 sm:grid-cols-3">
              <TextInput name="membersCount" inputMode="numeric" label={t('form.membersCount')} defaultValue={d?.members_count?.toString()} error={err('membersCount')} />
              <TextInput name="membersAsOf" type="date" label={t('form.asOf')} defaultValue={d?.members_as_of} error={err('membersAsOf')} />
              <TextInput name="grade" label={t('form.grade')} maxLength={20} defaultValue={d?.grade} error={err('grade')} />
              <SelectInput name="meetingFrequency" label={t('form.meetingFrequency')} defaultValue={d?.meeting_frequency} emptyLabel={t('form.notRecorded')}
                options={MEETING_FREQUENCIES.map((m) => ({ value: m, label: t(`meeting.${m}`) }))} />
              <SelectInput name="bankLinked" label={t('form.bankLinked')} defaultValue={yesNo(d?.bank_linked)} emptyLabel={t('form.notRecorded')}
                options={[{ value: 'yes', label: t('yes') }, { value: 'no', label: t('no') }]} />
            </div>
          ) : (
            <div className="grid gap-4 sm:grid-cols-3">
              <SelectInput name="legalForm" label={t('form.legalForm')} defaultValue={f?.legal_form} emptyLabel={t('form.notRecorded')}
                options={LEGAL_FORMS.map((l) => ({ value: l, label: t(`legalForm.${l}`) }))} />
              <TextInput name="shareholdersCount" inputMode="numeric" label={t('form.shareholdersCount')} defaultValue={f?.shareholders_count?.toString()} error={err('shareholdersCount')} />
              <TextInput name="womenShareholdersCount" inputMode="numeric" label={t('form.womenShareholdersCount')} defaultValue={f?.women_shareholders_count?.toString()} error={err('womenShareholdersCount')} />
              <TextInput name="shareholdersAsOf" type="date" label={t('form.asOf')} defaultValue={f?.shareholders_as_of} error={err('shareholdersAsOf')} />
              <TextInput name="shareCapital" inputMode="decimal" label={t('form.shareCapital')} defaultValue={f?.share_capital_inr?.toString()} error={err('shareCapital')} />
              <SelectInput name="ceoInPlace" label={t('form.ceoInPlace')} defaultValue={yesNo(f?.ceo_in_place)} emptyLabel={t('form.notRecorded')}
                options={[{ value: 'yes', label: t('yes') }, { value: 'no', label: t('no') }]} />
              <TextInput name="commodities" label={t('form.commodities')} hint={t('form.commoditiesHint')} maxLength={600} defaultValue={f?.commodities.join(', ')} error={err('commodities')} />
              <TextInput name="turnover" inputMode="decimal" label={t('form.turnover')} defaultValue={f?.turnover_inr?.toString()} error={err('turnover')} />
              <TextInput name="turnoverFy" label={t('form.turnoverFy')} maxLength={7} defaultValue={f?.turnover_fy} error={err('turnoverFy')} />
            </div>
          )}
        </section>
      ) : null}

      <p className="text-sm text-muted">{t('form.reportedNote')}</p>
      <div className="flex flex-wrap gap-3">
        <button type="submit" className="btn btn-primary" disabled={pending} aria-busy={pending}>
          {record ? t('form.save') : t('form.create', { type: typeName })}
        </button>
      </div>
    </form>
  );
}
