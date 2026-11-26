'use client';

import { useActionState, useState } from 'react';
import { useTranslations } from 'next-intl';
import {
  ASSIGNMENT_ROLES, LINK_ROLES, type AssignmentRow, type LinkObjectType, type ProjectRow, type Template, type UnitRow,
} from '@serp/db/projects';
import {
  addLinkAction, recordEventAction, saveAssignmentAction, saveProjectAction, saveUnitAction, type ProjFormState,
} from '@/app/actions/projects';
import { InstitutionPicker, type InstitutionOption } from '@/components/agri/institution-picker';
import { PlacePicker, type PlaceOption } from '@/components/agri/place-picker';
import { Bilingual, SelectInput, TextArea, TextInput } from '@/components/website/fields';
import { submitWithoutReset } from '@/components/website/use-submit';
import { ProjFormShell, useProjFieldError } from './proj-form-shell';

export interface Option {
  value: string;
  label: string;
}

const str = (v: number | null | undefined) => (v === null || v === undefined ? '' : String(v));
const local = (locale: string, en: string, te: string | null | undefined) => (locale === 'te' && te ? te : en);

/**
 * Create a project from a template, or change it: names (en + te), place (district-wide, a mandal or a village), programme,
 * source letter, dates, amount, the template's district fields and (new only) the owner. The stage is not here: it moves
 * through events.
 */
export function ProjectForm({ district, locale, item, typeId, template, programmes, mandals, villages, placeMandalId, placeVillageId,
  districtUnitId, staff, cancelHref }: {
  district: string; locale: string; item: ProjectRow | null; typeId: string | null; template: Template; programmes: Option[];
  mandals: PlaceOption[]; villages: PlaceOption[]; placeMandalId: string | null; placeVillageId: string | null; districtUnitId: string;
  staff: Option[]; cancelHref: string;
}) {
  const t = useTranslations('projects');
  const tf = useTranslations('website.form');
  const [state, action, pending] = useActionState<ProjFormState, FormData>(saveProjectAction, {});
  const err = useProjFieldError(state);
  const value = (key: string) => {
    const v = item?.details?.[key];
    return v === undefined || v === null ? '' : typeof v === 'boolean' ? (v ? 'yes' : 'no') : String(v);
  };
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="project-form">
      <ProjFormShell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref}
        hidden={{ projectTypeId: typeId, districtUnitId }} note={t('form.stageNote')}>
        <Bilingual enTitle={tf('english')} teTitle={tf('telugu')}
          en={<TextInput name="nameEn" label={t('fields.name')} langLabel={tf('english')} required maxLength={200} defaultValue={item?.name_en} error={err('nameEn')} />}
          te={<TextInput name="nameTe" label={t('fields.name')} langLabel={tf('telugu')} lang="te" maxLength={200} defaultValue={item?.name_te} error={err('nameTe')} />}
        />
        <fieldset className="grid gap-3 rounded-[var(--radius-control)] border border-border-subtle p-3">
          <legend className="px-1 text-sm font-semibold">{t('fields.place')}</legend>
          <p className="text-xs text-muted">{t('form.placeHint')}</p>
          <PlacePicker district={district} mandals={mandals} villages={villages} mandalId={placeMandalId} villageId={placeVillageId}
            mandalLabel={t('fields.mandal')} villageLabel={t('fields.village')} mandalError={err('mandalId')} />
        </fieldset>
        <div className="grid gap-4 sm:grid-cols-2">
          <SelectInput name="programmeId" label={t('fields.programme')} hint={t('form.programmeHint')} emptyLabel={t('form.noProgramme')}
            defaultValue={item?.programme_id} options={programmes} error={err('programmeId')} />
          <TextInput name="sourceReference" label={t('fields.sourceReference')} hint={t('form.sourceHint')} maxLength={300}
            defaultValue={item?.source_reference} error={err('sourceReference')} />
        </div>
        <div className="grid gap-4 sm:grid-cols-3">
          <TextInput name="sanctionedOn" type="date" label={t('fields.sanctionedOn')} defaultValue={item?.sanctioned_on} error={err('sanctionedOn')} />
          <TextInput name="startDate" type="date" label={t('fields.startDate')} hint={t('form.startHint')} required
            defaultValue={item?.start_date} error={err('startDate')} />
          <TextInput name="sanctionedAmount" inputMode="decimal" label={t('fields.sanctionedAmount')} hint={t('units.rupees')}
            defaultValue={str(item?.sanctioned_amount)} error={err('sanctionedAmount')} />
        </div>
        <TextArea name="description" label={t('fields.description')} rows={3} maxLength={4000} defaultValue={item?.description} error={err('description')} />
        {template.project_fields.length > 0 ? (
          <fieldset className="grid gap-3 rounded-[var(--radius-control)] border border-border-subtle p-3" data-testid="template-fields">
            <legend className="px-1 text-sm font-semibold">{t('form.templateFields')}</legend>
            <div className="grid gap-4 sm:grid-cols-2">
              {template.project_fields.map((f) => f.kind === 'boolean' ? (
                <SelectInput key={f.key} name={`field_${f.key}`} label={local(locale, f.name_en, f.name_te)} required={f.required} emptyLabel="—"
                  defaultValue={value(f.key)} options={[{ value: 'yes', label: t('shared.yes') }, { value: 'no', label: t('shared.no') }]}
                  error={err(`field_${f.key}`)} />
              ) : (
                <TextInput key={f.key} name={`field_${f.key}`} label={local(locale, f.name_en, f.name_te)} required={f.required}
                  type={f.kind === 'date' ? 'date' : 'text'} inputMode={f.kind === 'number' ? 'decimal' : undefined}
                  defaultValue={value(f.key)} error={err(`field_${f.key}`)} />
              ))}
            </div>
          </fieldset>
        ) : null}
        {!item && staff.length > 0 ? (
          <SelectInput name="ownerUserId" label={t('fields.owner')} hint={t('form.ownerHint')} emptyLabel={t('form.noOwner')}
            options={staff} error={err('ownerUserId')} />
        ) : null}
      </ProjFormShell>
    </form>
  );
}

/**
 * Add or change a unit of a project; for an individual enterprise (the entrepreneur pipeline) the SHG is picked from the
 * Institution Registry and there is no name field at all (OPEN_DECISIONS #10).
 */
export function UnitForm({ district, locale, projectId, template, kinds, item, mandals, villages, placeMandalId, placeVillageId, programmes,
  shg, shgRole, returnTo, cancelHref, projects }: {
  district: string; locale: string; projectId: string | null; template: Template; kinds: string[]; item: UnitRow | null;
  mandals: PlaceOption[]; villages: PlaceOption[]; placeMandalId: string | null; placeVillageId: string | null; programmes: Option[];
  shg: { current: InstitutionOption | null; initial: InstitutionOption[] } | null; shgRole: string; returnTo: 'project' | 'entrepreneurs';
  cancelHref: string; projects?: Option[];
}) {
  const t = useTranslations('projects');
  const tf = useTranslations('website.form');
  const [state, action, pending] = useActionState<ProjFormState, FormData>(saveUnitAction, {});
  const err = useProjFieldError(state);
  const [kind, setKind] = useState(item?.unit_kind ?? kinds[0] ?? 'site');
  const enterprise = kind === 'individual_enterprise';
  const labelRule = template.unit?.label ?? 'optional';
  const sectors = template.unit?.sectors ?? [];
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="unit-form">
      <ProjFormShell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref}
        hidden={{ projectId: projects ? null : projectId, returnTo, unitKind: kinds.length === 1 || item ? kind : null }}
        note={enterprise ? t('unit.noPersonalData') : undefined}>
        {projects ? (
          <SelectInput name="projectId" label={t('fields.project')} hint={t('unit.projectHint')} required defaultValue={projectId}
            options={projects} error={err('projectId')} />
        ) : null}
        {!item && kinds.length > 1 ? (
          <div className="grid gap-1.5">
            <label htmlFor="f-unitKind" className="text-sm font-medium">{t('fields.unitKind')}</label>
            <select id="f-unitKind" name="unitKind" className="input" value={kind} onChange={(e) => setKind(e.target.value as typeof kind)}>
              {kinds.map((k) => <option key={k} value={k}>{t(`vocab.unitKind.${k}`)}</option>)}
            </select>
          </div>
        ) : null}
        {!enterprise && labelRule !== 'none' ? (
          <TextInput name="label" label={t('fields.label')} hint={t('unit.labelHint')} required={labelRule === 'required'} maxLength={200}
            defaultValue={item?.label} error={err('label')} />
        ) : null}
        {enterprise && shg ? (
          <InstitutionPicker district={district} role={shgRole} name="shgId" label={t('fields.shg')} hint={t('unit.shgHint')}
            current={shg.current} initial={shg.initial} error={err('shgId')} />
        ) : null}
        <PlacePicker district={district} mandals={mandals} villages={villages} mandalId={placeMandalId} villageId={placeVillageId} required
          mandalLabel={t('fields.mandal')} villageLabel={t('fields.village')} mandalError={err('mandalId')} />
        {sectors.length > 0 ? (
          <SelectInput name="sectorCode" label={t('fields.sector')} required={template.unit?.sector_required} emptyLabel="—"
            defaultValue={item?.sector_code} error={err('sectorCode')}
            options={sectors.map((s) => ({ value: s.code, label: `${local(locale, s.name_en, s.name_te)} · ${t(`vocab.sectorGroup.${s.group}`)}` }))} />
        ) : null}
        <Bilingual enTitle={tf('english')} teTitle={tf('telugu')}
          en={<TextInput name="activityEn" label={t('fields.activity')} langLabel={tf('english')} hint={t('unit.activityHint')} maxLength={300} defaultValue={item?.activity_en} error={err('activityEn')} />}
          te={<TextInput name="activityTe" label={t('fields.activity')} langLabel={tf('telugu')} lang="te" maxLength={300} defaultValue={item?.activity_te} error={err('activityTe')} />}
        />
        <div className="grid gap-4 sm:grid-cols-3">
          {enterprise ? (
            <SelectInput name="enterpriseStatus" label={t('fields.enterpriseStatus')} emptyLabel="—"
              defaultValue={item?.is_new_enterprise === true ? 'new' : item?.is_new_enterprise === false ? 'existing' : ''}
              options={[{ value: 'new', label: t('vocab.enterprise.new') }, { value: 'existing', label: t('vocab.enterprise.existing') }]}
              error={err('enterpriseStatus')} />
          ) : null}
          <TextInput name="investmentAmount" inputMode="decimal" label={t('fields.investmentAmount')} hint={t('units.rupees')}
            defaultValue={str(item?.investment_amount)} error={err('investmentAmount')} />
          <TextInput name="creditAmount" inputMode="decimal" label={t('fields.creditAmount')} hint={t('units.rupees')}
            defaultValue={str(item?.credit_amount)} error={err('creditAmount')} />
        </div>
        <div className="grid gap-4 sm:grid-cols-2">
          <SelectInput name="creditProgrammeId" label={t('fields.creditProgramme')} emptyLabel="—" defaultValue={item?.credit_programme_id}
            options={programmes} error={err('creditProgrammeId')} />
          <TextInput name="startDate" type="date" label={t('fields.unitStart')} hint={t('unit.startHint')} defaultValue={item?.start_date}
            error={err('startDate')} />
        </div>
      </ProjFormShell>
    </form>
  );
}

export interface StageChoice {
  code: string;
  label: string;
  needsReason: boolean;
}

/**
 * Record a tracking event: a stage move (only the moves the template allows: the next stage, on hold / dropped, back with a
 * reason), a progress update with an optional figure, an issue, or a handover between legs. A client id makes a retry of
 * the same form idempotent. Whether it waits for review is decided by the database from the author's permissions.
 */
export function EventForm({ district, projectId, unitId, kinds, stages, reasons, legs, clientUuid, returnTo, cancelHref, compact = false }: {
  district: string; projectId: string; unitId: string | null; kinds: string[]; stages: StageChoice[]; reasons: Option[]; legs: Option[];
  clientUuid: string; returnTo: 'project' | 'unit' | 'entrepreneur'; cancelHref: string; compact?: boolean;
}) {
  const t = useTranslations('projects');
  const [state, action, pending] = useActionState<ProjFormState, FormData>(recordEventAction, {});
  const err = useProjFieldError(state);
  const [kind, setKind] = useState(kinds[0] ?? 'status_change');
  const [stage, setStage] = useState(stages[0]?.code ?? '');
  const needsReason = kind === 'status_change' && (stages.find((s) => s.code === stage)?.needsReason ?? false);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="event-form">
      <ProjFormShell state={state} pending={pending} district={district} item={null} cancelHref={cancelHref}
        hidden={{ projectId, unitId, clientUuid, returnTo }} note={t('event.reviewNote')} saveLabel={t('event.save')}>
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="grid gap-1.5">
            <label htmlFor="f-kind" className="text-sm font-medium">{t('fields.eventKind')}</label>
            <select id="f-kind" name="kind" className="input" value={kind} onChange={(e) => setKind(e.target.value)}>
              {kinds.map((k) => <option key={k} value={k}>{t(`vocab.eventKind.${k}`)}</option>)}
            </select>
          </div>
          <TextInput name="occurredOn" type="date" label={t('fields.occurredOn')} hint={t('event.dateHint')} error={err('occurredOn')} />
        </div>
        {kind === 'status_change' ? (
          stages.length === 0 ? <p className="text-sm text-muted">{t('event.noMoves')}</p> : (
            <div className="grid gap-1.5">
              <label htmlFor="f-toStage" className="text-sm font-medium">{t('fields.toStage')}</label>
              <select id="f-toStage" name="toStage" className="input" value={stage} onChange={(e) => setStage(e.target.value)}
                aria-invalid={err('toStage') ? true : undefined} aria-describedby="f-toStage-hint">
                {stages.map((s) => <option key={s.code} value={s.code}>{s.label}</option>)}
              </select>
              <p id="f-toStage-hint" className="text-xs text-muted">{t('event.stageHint')}</p>
              {err('toStage') ? <p className="field-error">{err('toStage')}</p> : null}
            </div>
          )
        ) : null}
        {kind === 'handover' ? (
          <div className="grid gap-4 sm:grid-cols-2">
            <SelectInput name="legId" label={t('fields.fromLeg')} required emptyLabel="—" options={legs} error={err('legId')} />
            <SelectInput name="toLegId" label={t('fields.toLeg')} required emptyLabel="—" options={legs} error={err('toLegId')} />
          </div>
        ) : null}
        {kind === 'status_change' || kind === 'issue' ? (
          <SelectInput name="reasonCode" label={t('fields.reason')} hint={needsReason ? t('event.reasonNeeded') : t('event.reasonHint')}
            required={needsReason} emptyLabel="—" options={reasons} error={err('reasonCode')} />
        ) : null}
        {kind === 'progress_update' ? (
          <div className="grid gap-4 sm:grid-cols-2">
            <TextInput name="figureName" label={t('fields.figureName')} hint={t('event.figureHint')} maxLength={60} error={err('figureName')} />
            <TextInput name="figureValue" inputMode="decimal" label={t('fields.figureValue')} error={err('figureValue')} />
          </div>
        ) : null}
        <TextArea name="note" label={t('fields.note')} rows={compact ? 2 : 3} maxLength={2000} required={kind === 'issue'} error={err('note')} />
      </ProjFormShell>
    </form>
  );
}

/** Add an owner, updater, reviewer or watcher (time-bound), or end one by setting the end date. */
export function AssignmentForm({ district, projectId, legs, staff, item, cancelHref }: {
  district: string; projectId: string; legs: Option[]; staff: Option[]; item: AssignmentRow | null; cancelHref: string;
}) {
  const t = useTranslations('projects');
  const [state, action, pending] = useActionState<ProjFormState, FormData>(saveAssignmentAction, {});
  const err = useProjFieldError(state);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="assignment-form">
      <ProjFormShell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref} hidden={{ projectId }}
        note={t('team.accessNote')}>
        <div className="grid gap-4 sm:grid-cols-2">
          {!item ? (
            <SelectInput name="assigneeUserId" label={t('fields.person')} required emptyLabel="—" options={staff} error={err('assigneeUserId')} />
          ) : null}
          <SelectInput name="role" label={t('fields.role')} required defaultValue={item?.role ?? 'updater'}
            options={ASSIGNMENT_ROLES.map((r) => ({ value: r, label: t(`vocab.role.${r}`) }))} error={err('role')} />
          {!item && legs.length > 1 ? (
            <SelectInput name="legId" label={t('fields.leg')} emptyLabel={t('team.wholeProject')} options={legs} error={err('legId')} />
          ) : null}
          <TextInput name="validFrom" type="date" label={t('fields.validFrom')} defaultValue={item?.valid_from} error={err('validFrom')} />
          <TextInput name="validTo" type="date" label={t('fields.validTo')} hint={t('team.validToHint')} defaultValue={item?.valid_to} error={err('validTo')} />
        </div>
        <TextInput name="note" label={t('fields.note')} maxLength={500} defaultValue={item?.note} error={err('note')} />
      </ProjFormShell>
    </form>
  );
}

/** Link a project (or unit) to one object of the chosen type, in the chosen role (both picked on the page before). */
export function LinkForm({ district, projectId, unitId, objectType, role, options, mandals, institution, cancelHref }: {
  district: string; projectId: string; unitId: string | null; objectType: LinkObjectType; role: string; options: Option[];
  mandals: PlaceOption[]; institution: { initial: InstitutionOption[]; linkRole: string } | null; cancelHref: string;
}) {
  const t = useTranslations('projects');
  const [state, action, pending] = useActionState<ProjFormState, FormData>(addLinkAction, {});
  const err = useProjFieldError(state);
  const objectError = err('objectId');
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="link-form">
      <ProjFormShell state={state} pending={pending} district={district} item={null} cancelHref={cancelHref}
        hidden={{ projectId, unitId, objectType, role }}>
        <p className="text-sm">
          <span className="font-medium">{t(`vocab.linkType.${objectType}`)}</span> · {t(`vocab.linkRole.${role}`)}
        </p>
        {objectType === 'institution' && institution ? (
          <InstitutionPicker district={district} role={institution.linkRole} name="institutionId" label={t('links.institution')}
            hint={t('links.institutionHint')} current={null} initial={institution.initial} error={objectError} />
        ) : objectType === 'geo_unit' ? (
          <PlacePicker district={district} mandals={mandals} villages={[]} mandalId={null} villageId={null} required
            mandalLabel={t('fields.mandal')} villageLabel={t('fields.village')} mandalError={objectError} />
        ) : (
          <SelectInput name={objectType === 'ifc_cluster' ? 'clusterId' : objectType === 'chc_centre' ? 'centreId' : 'programmeId'}
            label={t(`vocab.linkType.${objectType}`)} required emptyLabel="—" options={options} error={objectError} />
        )}
        {objectType === 'institution' ? (
          <TextInput name="membersCovered" inputMode="numeric" label={t('fields.membersCovered')} hint={t('links.membersHint')} error={err('membersCovered')} />
        ) : null}
        <TextInput name="note" label={t('fields.note')} maxLength={500} error={err('note')} />
      </ProjFormShell>
    </form>
  );
}

/** Roles offered for a link type (the database checks the same vocabulary). */
export const linkRolesOf = (type: LinkObjectType) => LINK_ROLES[type] as readonly string[];
