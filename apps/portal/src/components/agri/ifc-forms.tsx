'use client';

import { useActionState } from 'react';
import { useTranslations } from 'next-intl';
import {
  IFC_FPO_LINK_ROLE, IFC_PHASES, LSC_SERVICES, LSC_STATUSES, PLAN_CATEGORIES, TARGET_UNITS, type AchievementRow, type ClusterRow, type LscRow,
  type LscServiceRow, type PlanLineRow,
} from '@serp/db/ifc';
import type { AgriFormState } from '@/app/actions/chc';
import {
  addAreaAction, saveAchievementAction, saveClusterAction, saveLscAction, saveLscServiceAction, savePlanLineAction,
} from '@/app/actions/ifc';
import { Bilingual, SelectInput, TextArea, TextInput } from '@/components/website/fields';
import { submitWithoutReset } from '@/components/website/use-submit';
import { Notice } from '@/components/notice';
import { FormShell, useAgriFieldError } from './form-shell';
import { InstitutionPicker, type InstitutionOption } from './institution-picker';
import { PlacePicker, type PlaceOption } from './place-picker';

const str = (v: number | null | undefined) => (v === null || v === undefined ? '' : String(v));

/**
 * Register or change a cluster: code, names, phase, primary mandal, the linked FPO (Institution Registry picker), household
 * target and the covered COUNT with its date and source.
 */
export function ClusterForm({ district, item, mandals, cancelHref, fpo }: {
  district: string; item: ClusterRow | null; mandals: PlaceOption[]; cancelHref: string;
  fpo: { current: InstitutionOption | null; initial: InstitutionOption[] };
}) {
  const t = useTranslations('ifc');
  const tf = useTranslations('website.form');
  const [state, action, pending] = useActionState<AgriFormState, FormData>(saveClusterAction, {});
  const err = useAgriFieldError(state);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="cluster-form">
      <FormShell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref}>
        <div className="grid gap-4 sm:grid-cols-3">
          <TextInput name="clusterCode" label={t('cluster.fields.code')} hint={t('cluster.fields.codeHint')} required maxLength={40} defaultValue={item?.cluster_code} error={err('clusterCode')} />
          <SelectInput name="phase" label={t('cluster.fields.phase')} required defaultValue={item?.phase ?? 'I'}
            options={IFC_PHASES.map((v) => ({ value: v, label: t(`vocab.phase.${v}`) }))} error={err('phase')} />
          <SelectInput name="geoUnitId" label={t('cluster.fields.mandal')} hint={t('cluster.fields.mandalHint')} required emptyLabel="—"
            defaultValue={item?.geo_unit_id} options={mandals.map((m) => ({ value: m.id, label: m.name }))} error={err('geoUnitId')} />
        </div>
        <Bilingual enTitle={tf('english')} teTitle={tf('telugu')}
          en={<TextInput name="nameEn" label={t('cluster.fields.name')} langLabel={tf('english')} required maxLength={200} defaultValue={item?.name_en} error={err('nameEn')} />}
          te={<TextInput name="nameTe" label={t('cluster.fields.name')} langLabel={tf('telugu')} lang="te" maxLength={200} defaultValue={item?.name_te} error={err('nameTe')} />}
        />
        <InstitutionPicker district={district} role={IFC_FPO_LINK_ROLE} name="linkedFpoInstitutionId" label={t('cluster.fields.fpo')}
          hint={t('cluster.fields.fpoHint')} current={fpo.current} initial={fpo.initial} error={err('linkedFpoInstitutionId')} />
        <fieldset className="grid gap-4 rounded-[var(--radius-control)] border border-border-subtle p-3">
          <legend className="px-1 text-sm font-semibold">{t('cluster.fields.households')}</legend>
          <p className="text-xs text-muted">{t('cluster.fields.householdsHint')}</p>
          <div className="grid gap-4 sm:grid-cols-2">
            <TextInput name="targetHouseholds" inputMode="numeric" label={t('cluster.fields.target')} defaultValue={str(item?.target_households)} error={err('targetHouseholds')} />
            <TextInput name="coveredHouseholds" inputMode="numeric" label={t('cluster.fields.covered')} defaultValue={str(item?.covered_households)} error={err('coveredHouseholds')} />
            <TextInput name="coveredAsOf" type="date" label={t('cluster.fields.coveredAsOf')} defaultValue={item?.covered_as_of} error={err('coveredAsOf')} />
            <TextInput name="coveredSource" label={t('cluster.fields.coveredSource')} hint={t('cluster.fields.coveredSourceHint')} maxLength={300} defaultValue={item?.covered_source} error={err('coveredSource')} />
          </div>
        </fieldset>
        <TextArea name="notes" label={t('cluster.fields.notes')} rows={3} maxLength={2000} defaultValue={item?.notes} error={err('notes')} />
      </FormShell>
    </form>
  );
}

/** Add a mandal or village to the areas a cluster covers. */
export function AreaForm({ district, clusterId, mandals }: { district: string; clusterId: string; mandals: PlaceOption[] }) {
  const t = useTranslations();
  const [state, action, pending] = useActionState<AgriFormState, FormData>(addAreaAction, {});
  const err = useAgriFieldError(state);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-3" noValidate data-testid="area-form">
      {state.error ? <Notice tone="error">{t(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="clusterId" value={clusterId} />
      <PlacePicker district={district} mandals={mandals} villages={[]} mandalId={null} villageId={null} required
        mandalLabel={t('ifc.areas.mandal')} villageLabel={t('ifc.areas.village')} mandalError={err('mandalId')} />
      <button type="submit" className="btn btn-ghost w-fit" disabled={pending} aria-busy={pending}>{t('ifc.areas.add')}</button>
    </form>
  );
}

/** Add or change a plan line: activity × month × funding source with its target. */
export function PlanLineForm({ district, clusterId, item, defaultMonth, cancelHref }: {
  district: string; clusterId: string; item: PlanLineRow | null; defaultMonth: string; cancelHref: string;
}) {
  const t = useTranslations('ifc');
  const tf = useTranslations('website.form');
  const [state, action, pending] = useActionState<AgriFormState, FormData>(savePlanLineAction, {});
  const err = useAgriFieldError(state);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="plan-form">
      <FormShell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref} hidden={{ clusterId }}>
        <Bilingual enTitle={tf('english')} teTitle={tf('telugu')}
          en={<TextInput name="activityEn" label={t('plan.fields.activity')} langLabel={tf('english')} required maxLength={200} defaultValue={item?.activity_en} error={err('activityEn')} />}
          te={<TextInput name="activityTe" label={t('plan.fields.activity')} langLabel={tf('telugu')} lang="te" maxLength={200} defaultValue={item?.activity_te} error={err('activityTe')} />}
        />
        <div className="grid gap-4 sm:grid-cols-3">
          <SelectInput name="category" label={t('plan.fields.category')} required defaultValue={item?.category ?? 'agri'}
            options={PLAN_CATEGORIES.map((v) => ({ value: v, label: t(`vocab.category.${v}`) }))} error={err('category')} />
          <TextInput name="fundingSource" label={t('plan.fields.funding')} hint={t('plan.fields.fundingHint')} maxLength={200} defaultValue={item?.funding_source} error={err('fundingSource')} />
          <TextInput name="periodMonth" type="month" label={t('plan.fields.month')} required defaultValue={(item?.period_month ?? defaultMonth).slice(0, 7)} error={err('periodMonth')} />
          <TextInput name="targetValue" inputMode="decimal" label={t('plan.fields.target')} required defaultValue={str(item?.target_value)} error={err('targetValue')} />
          <SelectInput name="targetUnit" label={t('plan.fields.unit')} required defaultValue={item?.target_unit ?? 'households'}
            options={TARGET_UNITS.map((v) => ({ value: v, label: t(`vocab.unit.${v}`) }))} error={err('targetUnit')} />
        </div>
      </FormShell>
    </form>
  );
}

/** Record or correct an achievement against a plan line, with its source. */
export function AchievementForm({ district, clusterId, item, lines, defaultLine, cancelHref }: {
  district: string; clusterId: string; item: AchievementRow | null; lines: { id: string; label: string }[]; defaultLine: string | null;
  cancelHref: string;
}) {
  const t = useTranslations('ifc');
  const [state, action, pending] = useActionState<AgriFormState, FormData>(saveAchievementAction, {});
  const err = useAgriFieldError(state);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="achievement-form">
      <FormShell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref}
        hidden={item ? { clusterId, planLineId: item.plan_line_id } : { clusterId }}>
        <div className="grid gap-4 sm:grid-cols-3">
          {item ? <p className="text-sm sm:col-span-3"><span className="text-muted">{t('achievements.fields.line')}: </span>{lines.find((l) => l.id === item.plan_line_id)?.label ?? '—'}</p> : (
            <div className="sm:col-span-3">
              <SelectInput name="planLineId" label={t('achievements.fields.line')} required emptyLabel="—" defaultValue={defaultLine}
                options={lines.map((l) => ({ value: l.id, label: l.label }))} error={err('planLineId')} />
            </div>
          )}
          <TextInput name="achievedOn" type="date" label={t('achievements.fields.date')} required defaultValue={item?.achieved_on} error={err('achievedOn')} />
          <TextInput name="value" inputMode="decimal" label={t('achievements.fields.value')} hint={t('achievements.fields.valueHint')} required defaultValue={str(item?.value)} error={err('value')} />
        </div>
        <TextInput name="sourceNote" label={t('achievements.fields.source')} hint={t('achievements.fields.sourceHint')} required maxLength={300} defaultValue={item?.source_note} error={err('sourceNote')} />
        <TextArea name="notes" label={t('cluster.fields.notes')} rows={2} maxLength={1000} defaultValue={item?.notes} error={err('notes')} />
      </FormShell>
    </form>
  );
}

/** Set up or change the cluster's Livelihood Service Centre: status, services offered and where it is. */
export function LscForm({ district, clusterId, item, mandals, villages, placeMandalId, placeVillageId, cancelHref }: {
  district: string; clusterId: string; item: LscRow | null; mandals: PlaceOption[]; villages: PlaceOption[]; placeMandalId: string | null;
  placeVillageId: string | null; cancelHref: string;
}) {
  const t = useTranslations('ifc');
  const tf = useTranslations('website.form');
  const [state, action, pending] = useActionState<AgriFormState, FormData>(saveLscAction, {});
  const err = useAgriFieldError(state);
  const chosen = new Set(item?.services ?? []);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="lsc-form">
      <FormShell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref} hidden={{ clusterId }}>
        <Bilingual enTitle={tf('english')} teTitle={tf('telugu')}
          en={<TextInput name="nameEn" label={t('lsc.fields.name')} langLabel={tf('english')} required maxLength={200} defaultValue={item?.name_en} error={err('nameEn')} />}
          te={<TextInput name="nameTe" label={t('lsc.fields.name')} langLabel={tf('telugu')} lang="te" maxLength={200} defaultValue={item?.name_te} error={err('nameTe')} />}
        />
        <div className="grid gap-4 sm:grid-cols-2">
          <SelectInput name="status" label={t('lsc.fields.status')} required defaultValue={item?.status ?? 'not_started'}
            options={LSC_STATUSES.map((v) => ({ value: v, label: t(`vocab.lscStatus.${v}`) }))} error={err('status')} />
          <TextInput name="openedOn" type="date" label={t('lsc.fields.openedOn')} hint={t('lsc.fields.openedOnHint')} defaultValue={item?.opened_on} error={err('openedOn')} />
        </div>
        <fieldset className="grid gap-2">
          <legend className="text-sm font-medium">{t('lsc.fields.services')}</legend>
          <div className="flex flex-wrap gap-x-5 gap-y-2">
            {LSC_SERVICES.map((v) => (
              <label key={v} className="inline-flex items-center gap-2 text-sm">
                <input type="checkbox" name="services" value={v} defaultChecked={chosen.has(v)} />
                {t(`vocab.service.${v}`)}
              </label>
            ))}
          </div>
          {err('services') ? <p className="field-error">{err('services')}</p> : null}
        </fieldset>
        <PlacePicker district={district} mandals={mandals} villages={villages} mandalId={placeMandalId} villageId={placeVillageId}
          mandalLabel={t('lsc.fields.mandal')} villageLabel={t('lsc.fields.village')} />
        <TextInput name="locationNote" label={t('lsc.fields.locationNote')} hint={t('lsc.fields.locationNoteHint')} maxLength={300} defaultValue={item?.location_note} error={err('locationNote')} />
      </FormShell>
    </form>
  );
}

/** Add or change an LSC service-log entry (households as a count). */
export function LscServiceForm({ district, clusterId, lscId, item, cancelHref }: {
  district: string; clusterId: string; lscId: string; item: LscServiceRow | null; cancelHref: string;
}) {
  const t = useTranslations('ifc');
  const tc = useTranslations('chc');
  const [state, action, pending] = useActionState<AgriFormState, FormData>(saveLscServiceAction, {});
  const err = useAgriFieldError(state);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="lsc-service-form">
      <FormShell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref} hidden={{ clusterId, lscId }}>
        <div className="grid gap-4 sm:grid-cols-2">
          <SelectInput name="service" label={t('lsc.log.service')} required defaultValue={item?.service ?? 'advisory'}
            options={LSC_SERVICES.map((v) => ({ value: v, label: t(`vocab.service.${v}`) }))} error={err('service')} />
          <TextInput name="servedOn" type="date" label={t('lsc.log.date')} required defaultValue={item?.served_on} error={err('servedOn')} />
          <TextInput name="householdsServed" inputMode="numeric" label={t('lsc.log.households')} hint={t('lsc.log.householdsHint')} defaultValue={str(item?.households_served)} error={err('householdsServed')} />
          <TextInput name="valueInr" inputMode="decimal" label={t('lsc.log.value')} hint={tc('units.rupees')} defaultValue={str(item?.value_inr)} error={err('valueInr')} />
        </div>
        <TextArea name="description" label={t('lsc.log.description')} rows={2} maxLength={1000} defaultValue={item?.description} error={err('description')} />
      </FormShell>
    </form>
  );
}
