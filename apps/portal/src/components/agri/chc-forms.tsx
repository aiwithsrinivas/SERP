'use client';

import { useActionState, useState } from 'react';
import { useTranslations } from 'next-intl';
import {
  CENTRE_STATUSES, CHARGE_UNITS, CHC_MANAGER_LINK_ROLE, EQUIPMENT_CONDITIONS, EQUIPMENT_TYPES, HIRE_STATUSES, MAINTENANCE_KINDS, MANAGED_BY_KINDS,
  NOT_WORKING_REASONS, type CentreRow, type EquipmentRow, type HireRow, type MaintenanceRow, type RateRow,
} from '@serp/db/chc';
import {
  saveCentreAction, saveEquipmentAction, saveHireAction, saveMaintenanceAction, saveRateAction, type AgriFormState,
} from '@/app/actions/chc';
import { Bilingual, SelectInput, TextArea, TextInput } from '@/components/website/fields';
import { submitWithoutReset } from '@/components/website/use-submit';
import { FormShell, useAgriFieldError } from './form-shell';
import { InstitutionPicker, type InstitutionOption } from './institution-picker';
import { PlacePicker, type PlaceOption } from './place-picker';

const str = (v: number | null | undefined) => (v === null || v === undefined ? '' : String(v));

/**
 * Register or change a centre: names (en + te), LGD place, who runs it (kind, and the Institution Registry record through the
 * picker), committee (counts only) and status.
 */
export function CentreForm({ district, item, mandals, villages, placeMandalId, placeVillageId, cancelHref, manager }: {
  district: string; item: CentreRow | null; mandals: PlaceOption[]; villages: PlaceOption[]; placeMandalId: string | null;
  placeVillageId: string | null; cancelHref: string; manager: { current: InstitutionOption | null; initial: InstitutionOption[] };
}) {
  const t = useTranslations('chc');
  const tf = useTranslations('website.form');
  const [state, action, pending] = useActionState<AgriFormState, FormData>(saveCentreAction, {});
  const err = useAgriFieldError(state);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="centre-form">
      <FormShell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref}>
        <Bilingual enTitle={tf('english')} teTitle={tf('telugu')}
          en={<TextInput name="nameEn" label={t('centre.fields.name')} langLabel={tf('english')} required maxLength={200} defaultValue={item?.name_en} error={err('nameEn')} />}
          te={<TextInput name="nameTe" label={t('centre.fields.name')} langLabel={tf('telugu')} lang="te" maxLength={200} defaultValue={item?.name_te} error={err('nameTe')} />}
        />
        <PlacePicker district={district} mandals={mandals} villages={villages} mandalId={placeMandalId} villageId={placeVillageId} required
          mandalLabel={t('centre.fields.mandal')} villageLabel={t('centre.fields.village')} mandalError={err('mandalId')} />
        <div className="grid gap-4 sm:grid-cols-3">
          <SelectInput name="status" label={t('centre.fields.status')} required defaultValue={item?.status ?? 'operational'}
            options={CENTRE_STATUSES.map((v) => ({ value: v, label: t(`vocab.status.${v}`) }))} error={err('status')} />
          <SelectInput name="managedByKind" label={t('centre.fields.managedBy')} hint={t('centre.fields.managedByHint')} emptyLabel="—"
            defaultValue={item?.managed_by_kind} options={MANAGED_BY_KINDS.map((v) => ({ value: v, label: t(`vocab.managedBy.${v}`) }))} error={err('managedByKind')} />
          <TextInput name="openedOn" type="date" label={t('centre.fields.openedOn')} defaultValue={item?.opened_on} error={err('openedOn')} />
        </div>
        <InstitutionPicker district={district} role={CHC_MANAGER_LINK_ROLE} name="managedByInstitutionId" label={t('centre.fields.managedByInstitution')}
          hint={t('centre.fields.managedByInstitutionHint')} current={manager.current} initial={manager.initial} error={err('managedByInstitutionId')} />
        <fieldset className="grid gap-4 rounded-[var(--radius-control)] border border-border-subtle p-3">
          <legend className="px-1 text-sm font-semibold">{t('centre.fields.committee')}</legend>
          <p className="text-xs text-muted">{t('centre.fields.committeeHint')}</p>
          <div className="grid gap-4 sm:grid-cols-3">
            <TextInput name="committeeFormedOn" type="date" label={t('centre.fields.committeeFormedOn')} defaultValue={item?.committee_formed_on} error={err('committeeFormedOn')} />
            <TextInput name="committeeSize" inputMode="numeric" label={t('centre.fields.committeeSize')} defaultValue={str(item?.committee_size)} error={err('committeeSize')} />
            <TextInput name="committeeNote" label={t('centre.fields.committeeNote')} maxLength={500} defaultValue={item?.committee_note} error={err('committeeNote')} />
          </div>
        </fieldset>
        <TextArea name="notes" label={t('centre.fields.notes')} rows={3} maxLength={2000} defaultValue={item?.notes} error={err('notes')} />
      </FormShell>
    </form>
  );
}

/** Add or change an implement. Not working needs a reason (shown only then). */
export function EquipmentForm({ district, centreId, item, cancelHref }: { district: string; centreId: string; item: EquipmentRow | null; cancelHref: string }) {
  const t = useTranslations('chc');
  const [state, action, pending] = useActionState<AgriFormState, FormData>(saveEquipmentAction, {});
  const err = useAgriFieldError(state);
  const [working, setWorking] = useState(item ? (item.is_working ? 'yes' : 'no') : 'yes');
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="equipment-form">
      <FormShell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref} hidden={{ centreId }}>
        <div className="grid gap-4 sm:grid-cols-2">
          <SelectInput name="equipmentType" label={t('equipment.fields.type')} required defaultValue={item?.equipment_type ?? 'tractor'}
            options={EQUIPMENT_TYPES.map((v) => ({ value: v, label: t(`vocab.equipmentType.${v}`) }))} error={err('equipmentType')} />
          <TextInput name="label" label={t('equipment.fields.label')} hint={t('equipment.fields.labelHint')} required maxLength={120} defaultValue={item?.label} error={err('label')} />
          <TextInput name="make" label={t('equipment.fields.make')} maxLength={120} defaultValue={item?.make} error={err('make')} />
          <TextInput name="model" label={t('equipment.fields.model')} maxLength={120} defaultValue={item?.model} error={err('model')} />
        </div>
        <TextInput name="specification" label={t('equipment.fields.specification')} hint={t('equipment.fields.specificationHint')} maxLength={500} defaultValue={item?.specification} error={err('specification')} />
        <div className="grid gap-4 sm:grid-cols-4">
          <TextInput name="registrationNo" label={t('equipment.fields.registrationNo')} maxLength={30} defaultValue={item?.registration_no} error={err('registrationNo')} />
          <TextInput name="purchaseValue" inputMode="decimal" label={t('equipment.fields.purchaseValue')} hint={t('units.rupees')} defaultValue={str(item?.purchase_value)} error={err('purchaseValue')} />
          <TextInput name="purchasedOn" type="date" label={t('equipment.fields.purchasedOn')} defaultValue={item?.purchased_on} error={err('purchasedOn')} />
          <SelectInput name="condition" label={t('equipment.fields.condition')} emptyLabel="—" defaultValue={item?.condition}
            options={EQUIPMENT_CONDITIONS.map((v) => ({ value: v, label: t(`vocab.condition.${v}`) }))} error={err('condition')} />
        </div>
        <fieldset className="grid gap-3">
          <legend className="text-sm font-medium">{t('equipment.fields.working')}</legend>
          <div className="flex flex-wrap gap-4">
            {(['yes', 'no'] as const).map((v) => (
              <label key={v} className="inline-flex items-center gap-2 text-sm">
                <input type="radio" name="working" value={v} checked={working === v} onChange={() => setWorking(v)} />
                {t(v === 'yes' ? 'vocab.working.yes' : 'vocab.working.no')}
              </label>
            ))}
          </div>
        </fieldset>
        {working === 'no' ? (
          <div className="grid gap-4 sm:grid-cols-2">
            <SelectInput name="notWorkingReason" label={t('equipment.fields.reason')} required emptyLabel="—" defaultValue={item?.not_working_reason}
              options={NOT_WORKING_REASONS.map((v) => ({ value: v, label: t(`vocab.reason.${v}`) }))} error={err('notWorkingReason')} />
            <TextInput name="notWorkingNote" label={t('equipment.fields.reasonNote')} maxLength={500} defaultValue={item?.not_working_note} error={err('notWorkingNote')} />
          </div>
        ) : null}
      </FormShell>
    </form>
  );
}

/** Add or change a rate: equipment type × unit, ₹ rate, market rate, effective dates and the approval reference. */
export function RateForm({ district, centreId, item, cancelHref }: { district: string; centreId: string; item: RateRow | null; cancelHref: string }) {
  const t = useTranslations('chc');
  const [state, action, pending] = useActionState<AgriFormState, FormData>(saveRateAction, {});
  const err = useAgriFieldError(state);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="rate-form">
      <FormShell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref} hidden={{ centreId }}>
        {!item ? <p className="text-sm text-muted">{t('rates.replaceNote')}</p> : null}
        <div className="grid gap-4 sm:grid-cols-2">
          <SelectInput name="equipmentType" label={t('equipment.fields.type')} required defaultValue={item?.equipment_type ?? 'tractor'}
            options={EQUIPMENT_TYPES.map((v) => ({ value: v, label: t(`vocab.equipmentType.${v}`) }))} error={err('equipmentType')} />
          <SelectInput name="chargeUnit" label={t('rates.fields.unit')} required defaultValue={item?.charge_unit ?? 'hour'}
            options={CHARGE_UNITS.map((v) => ({ value: v, label: t(`vocab.perUnit.${v}`) }))} error={err('chargeUnit')} />
          <TextInput name="rate" inputMode="decimal" label={t('rates.fields.rate')} hint={t('units.rupeesPerUnit')} required defaultValue={str(item?.rate)} error={err('rate')} />
          <TextInput name="marketRate" inputMode="decimal" label={t('rates.fields.marketRate')} hint={t('units.rupeesPerUnit')} defaultValue={str(item?.market_rate)} error={err('marketRate')} />
          <TextInput name="effectiveFrom" type="date" label={t('rates.fields.from')} required defaultValue={item?.effective_from} error={err('effectiveFrom')} />
          <TextInput name="effectiveTo" type="date" label={t('rates.fields.to')} hint={t('rates.fields.toHint')} defaultValue={item?.effective_to} error={err('effectiveTo')} />
        </div>
        <TextInput name="approvedNote" label={t('rates.fields.approvedNote')} hint={t('rates.fields.approvedNoteHint')} maxLength={300} defaultValue={item?.approved_note} error={err('approvedNote')} />
      </FormShell>
    </form>
  );
}

/** Add or change a hire log entry (staff-entered). The hirer: name and village only; never a phone number. */
export function HireForm({ district, centreId, item, equipment, mandals, villages, placeMandalId, cancelHref }: {
  district: string; centreId: string; item: HireRow | null; equipment: { id: string; label: string }[]; mandals: PlaceOption[];
  villages: PlaceOption[]; placeMandalId: string | null; cancelHref: string;
}) {
  const t = useTranslations('chc');
  const [state, action, pending] = useActionState<AgriFormState, FormData>(saveHireAction, {});
  const err = useAgriFieldError(state);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="hire-form">
      <FormShell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref} hidden={{ centreId }}>
        <div className="grid gap-4 sm:grid-cols-3">
          <SelectInput name="equipmentId" label={t('hires.fields.equipment')} required emptyLabel="—" defaultValue={item?.equipment_id}
            options={equipment.map((e) => ({ value: e.id, label: e.label }))} error={err('equipmentId')} />
          <TextInput name="hireDate" type="date" label={t('hires.fields.date')} required defaultValue={item?.hire_date} error={err('hireDate')} />
          <SelectInput name="status" label={t('hires.fields.status')} required defaultValue={item?.status ?? 'completed'}
            options={HIRE_STATUSES.map((v) => ({ value: v, label: t(`vocab.hireStatus.${v}`) }))} error={err('status')} />
          <TextInput name="quantity" inputMode="decimal" label={t('hires.fields.quantity')} required defaultValue={str(item?.quantity)} error={err('quantity')} />
          <SelectInput name="chargeUnit" label={t('hires.fields.unit')} required defaultValue={item?.charge_unit ?? 'hour'}
            options={CHARGE_UNITS.map((v) => ({ value: v, label: t(`vocab.unit.${v}`) }))} error={err('chargeUnit')} />
          <TextInput name="rate" inputMode="decimal" label={t('hires.fields.rate')} hint={t('hires.fields.rateHint')} defaultValue={str(item?.rate)} error={err('rate')} />
          <TextInput name="charges" inputMode="decimal" label={t('hires.fields.charges')} hint={t('hires.fields.chargesHint')} defaultValue={str(item?.charges)} error={err('charges')} />
          <TextInput name="amountReceived" inputMode="decimal" label={t('hires.fields.received')} hint={t('units.rupees')} required defaultValue={str(item?.amount_received)} error={err('amountReceived')} />
        </div>
        <fieldset className="grid gap-4 rounded-[var(--radius-control)] border border-border-subtle p-3">
          <legend className="px-1 text-sm font-semibold">{t('hires.fields.hirer')}</legend>
          <p className="text-xs text-muted">{t('hires.fields.hirerHint')}</p>
          <TextInput name="requesterName" label={t('hires.fields.hirerName')} maxLength={120} defaultValue={item?.requester_name} error={err('requesterName')} />
          <PlacePicker district={district} mandals={mandals} villages={villages} mandalId={placeMandalId} villageId={item?.requester_village_id ?? null}
            mandalLabel={t('hires.fields.hirerMandal')} villageLabel={t('hires.fields.hirerVillage')} />
        </fieldset>
        <TextArea name="notes" label={t('centre.fields.notes')} rows={2} maxLength={1000} defaultValue={item?.notes} error={err('notes')} />
      </FormShell>
    </form>
  );
}

/** Add or change a service / repair entry of an implement (cost in ₹, downtime in days). */
export function MaintenanceForm({ district, centreId, item, equipment, cancelHref }: {
  district: string; centreId: string; item: MaintenanceRow | null; equipment: { id: string; label: string }[]; cancelHref: string;
}) {
  const t = useTranslations('chc');
  const [state, action, pending] = useActionState<AgriFormState, FormData>(saveMaintenanceAction, {});
  const err = useAgriFieldError(state);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="maintenance-form">
      <FormShell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref} hidden={{ centreId }}>
        <div className="grid gap-4 sm:grid-cols-3">
          <SelectInput name="equipmentId" label={t('hires.fields.equipment')} required emptyLabel="—" defaultValue={item?.equipment_id}
            options={equipment.map((e) => ({ value: e.id, label: e.label }))} error={err('equipmentId')} />
          <SelectInput name="kind" label={t('maintenance.fields.kind')} required defaultValue={item?.kind ?? 'service'}
            options={MAINTENANCE_KINDS.map((v) => ({ value: v, label: t(`vocab.maintenanceKind.${v}`) }))} error={err('kind')} />
          <TextInput name="cost" inputMode="decimal" label={t('maintenance.fields.cost')} hint={t('units.rupees')} defaultValue={str(item?.cost)} error={err('cost')} />
          <TextInput name="startedOn" type="date" label={t('maintenance.fields.startedOn')} required defaultValue={item?.started_on} error={err('startedOn')} />
          <TextInput name="completedOn" type="date" label={t('maintenance.fields.completedOn')} hint={t('maintenance.fields.completedHint')} defaultValue={item?.completed_on} error={err('completedOn')} />
          <TextInput name="downtimeDays" inputMode="decimal" label={t('maintenance.fields.downtime')} hint={t('maintenance.fields.downtimeHint')} defaultValue={str(item?.downtime_days)} error={err('downtimeDays')} />
        </div>
        <TextArea name="description" label={t('maintenance.fields.description')} required rows={3} maxLength={1000} defaultValue={item?.description} error={err('description')} />
        <TextInput name="doneBy" label={t('maintenance.fields.doneBy')} hint={t('maintenance.fields.doneByHint')} maxLength={200} defaultValue={item?.done_by} error={err('doneBy')} />
      </FormShell>
    </form>
  );
}
