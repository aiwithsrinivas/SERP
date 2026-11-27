'use client';

import Link from 'next/link';
import { useActionState, useState, type ReactNode } from 'react';
import { useTranslations } from 'next-intl';
import { RULE_CHANNELS, TASK_PRIORITIES, formatDayList, type TaskRow, type TemplateRow } from '@serp/db/work';
import { saveRuleAction, saveTaskAction, saveTemplateAction, type WorkFormState } from '@/app/actions/work';
import { PlacePicker, type PlaceOption } from '@/components/agri/place-picker';
import { Notice } from '@/components/notice';
import { Bilingual, SelectInput, TextArea, TextInput } from '@/components/website/fields';
import { submitWithoutReset } from '@/components/website/use-submit';

export interface Option {
  value: string;
  label: string;
}

function useFieldError(state: WorkFormState) {
  const t = useTranslations();
  return (name: string) => (state.fields?.[name] ? t(state.fields[name]) : null);
}

function Shell({ state, pending, district, item, cancelHref, hidden, saveLabel, children }: {
  state: WorkFormState; pending: boolean; district: string; item: { id: string; row_version: number } | null; cancelHref: string;
  hidden?: Record<string, string | null | undefined>; saveLabel?: string; children: ReactNode;
}) {
  const t = useTranslations('tasks.form');
  const tAll = useTranslations();
  return (
    <>
      {state.error ? <Notice tone="error">{tAll(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      {Object.entries(hidden ?? {}).map(([k, v]) => (v ? <input key={k} type="hidden" name={k} value={v} /> : null))}
      {item ? (
        <>
          <input type="hidden" name="id" value={item.id} />
          <input type="hidden" name="rowVersion" value={String(item.row_version)} />
        </>
      ) : null}
      <div className="grid min-w-0 gap-4">
        {children}
        <div className="flex flex-wrap gap-3">
          <button type="submit" className="btn btn-primary" disabled={pending} aria-busy={pending}>{saveLabel ?? t('save')}</button>
          <Link href={cancelHref} className="btn btn-ghost">{t('cancel')}</Link>
        </div>
      </div>
    </>
  );
}

/** A manual task (new) or its title, description, due date, priority and place (edit, work.task.update). */
export function TaskForm({ district, item, mandals, villages, placeMandalId, placeVillageId, districtUnitId, people, me, today, cancelHref }: {
  district: string; item: TaskRow | null; mandals: PlaceOption[]; villages: PlaceOption[]; placeMandalId: string | null;
  placeVillageId: string | null; districtUnitId: string; people: Option[]; me: string; today: string; cancelHref: string;
}) {
  const t = useTranslations('tasks');
  const tf = useTranslations('website.form');
  const [state, action, pending] = useActionState<WorkFormState, FormData>(saveTaskAction, {});
  const err = useFieldError(state);
  const priorities = TASK_PRIORITIES.map((p) => ({ value: p, label: t(`vocab.priority.${p}`) }));
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="task-form">
      <Shell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref} hidden={{ districtUnitId }}>
        <Bilingual enTitle={tf('english')} teTitle={tf('telugu')}
          en={<TextInput name="titleEn" label={t('fields.title')} langLabel={tf('english')} required maxLength={200} defaultValue={item?.title_en} error={err('titleEn')} />}
          te={<TextInput name="titleTe" label={t('fields.title')} langLabel={tf('telugu')} lang="te" maxLength={300} defaultValue={item?.title_te} error={err('titleTe')} />}
        />
        <TextArea name="description" label={t('fields.description')} rows={4} maxLength={4000} defaultValue={item?.description} error={err('description')} />
        <div className="grid gap-4 sm:grid-cols-2">
          <TextInput name="dueOn" type="date" label={t('fields.due')} required min={item ? undefined : today} defaultValue={item?.due_on} error={err('dueOn')} />
          <SelectInput name="priority" label={t('fields.priority')} required defaultValue={item?.priority ?? 'normal'} options={priorities} error={err('priority')} />
        </div>
        <fieldset className="grid gap-3 rounded-[var(--radius-control)] border border-border-subtle p-3">
          <legend className="px-1 text-sm font-semibold">{t('fields.place')}</legend>
          <p className="text-xs text-muted">{t('form.placeHint')}</p>
          <PlacePicker district={district} mandals={mandals} villages={villages} mandalId={placeMandalId} villageId={placeVillageId}
            mandalLabel={t('fields.mandal')} villageLabel={t('fields.village')} mandalError={err('mandalId')} />
        </fieldset>
        {item ? null : (
          <SelectInput name="ownerUserId" label={t('fields.owner')} hint={t('form.ownerHint')} defaultValue={me}
            options={people} error={err('ownerUserId')} />
        )}
      </Shell>
    </form>
  );
}

/** A district task template: titles, recurrence, lead days, owner rule, form, reminder days, place, validity. */
export function TemplateForm({ district, item, prefill, permissions, mandals, villages, placeMandalId, placeVillageId, districtUnitId, cancelHref }: {
  district: string; item: TemplateRow | null; prefill: TemplateRow | null; permissions: Option[]; mandals: PlaceOption[];
  villages: PlaceOption[]; placeMandalId: string | null; placeVillageId: string | null; districtUnitId: string; cancelHref: string;
}) {
  const t = useTranslations('tasks');
  const tf = useTranslations('website.form');
  const [state, action, pending] = useActionState<WorkFormState, FormData>(saveTemplateAction, {});
  const err = useFieldError(state);
  const src = item ?? prefill;
  const [freq, setFreq] = useState<string>(src?.freq ?? 'monthly');
  const weekdays = [1, 2, 3, 4, 5, 6, 7].map((d) => ({ value: String(d), label: t(`vocab.weekday.${d}`) }));
  const code = item ? item.code : prefill ? prefill.code.replace(/^example\./, 'district.') : '';
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="template-form">
      <Shell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref}
        hidden={{ districtUnitId, ...(item ? { code: item.code } : {}) }}>
        {item ? (
          <p className="text-sm"><span className="font-medium">{t('fields.code')}:</span> <code>{item.code}</code></p>
        ) : (
          <TextInput name="code" label={t('fields.code')} hint={t('templates.codeHint')} required maxLength={80} defaultValue={code} error={err('code')} />
        )}
        <Bilingual enTitle={tf('english')} teTitle={tf('telugu')}
          en={<>
            <TextInput name="titleEn" label={t('fields.title')} langLabel={tf('english')} required maxLength={200}
              defaultValue={src?.title_en.replace(/ \(example\)$/, '')} error={err('titleEn')} />
            <TextArea name="descriptionEn" label={t('fields.description')} langLabel={tf('english')} rows={3} maxLength={2000}
              defaultValue={item?.description_en ?? null} error={err('descriptionEn')} />
          </>}
          te={<>
            <TextInput name="titleTe" label={t('fields.title')} langLabel={tf('telugu')} lang="te" maxLength={300}
              defaultValue={src?.title_te?.replace(/ \(ఉదాహరణ\)$/, '') ?? null} error={err('titleTe')} />
            <TextArea name="descriptionTe" label={t('fields.description')} langLabel={tf('telugu')} lang="te" rows={3} maxLength={3000}
              defaultValue={item?.description_te ?? null} error={err('descriptionTe')} />
          </>}
        />
        <fieldset className="grid gap-3 rounded-[var(--radius-control)] border border-border-subtle p-3">
          <legend className="px-1 text-sm font-semibold">{t('templates.when')}</legend>
          <div className="grid gap-1.5">
            <label htmlFor="f-freq" className="text-sm font-medium">{t('fields.recurrence')}</label>
            <select id="f-freq" name="freq" className="input" value={freq} onChange={(e) => setFreq(e.target.value)}>
              {(['monthly', 'weekly', 'once'] as const).map((f) => <option key={f} value={f}>{t(`vocab.freq.${f}`)}</option>)}
            </select>
          </div>
          {freq === 'monthly' ? (
            <TextInput name="day" type="number" min="1" max="31" inputMode="numeric" label={t('fields.dayOfMonth')} hint={t('templates.dayHint')}
              required defaultValue={src?.recurrence.day !== undefined ? String(src.recurrence.day) : ''} error={err('day')} />
          ) : null}
          {freq === 'weekly' ? (
            <SelectInput name="weekday" label={t('fields.weekday')} required options={weekdays}
              defaultValue={src?.recurrence.weekday !== undefined ? String(src.recurrence.weekday) : '1'} error={err('weekday')} />
          ) : null}
          {freq === 'once' ? (
            <TextInput name="on" type="date" label={t('fields.onDate')} required defaultValue={src?.recurrence.on ?? ''} error={err('on')} />
          ) : null}
          <TextInput name="leadDays" type="number" min="0" max="60" inputMode="numeric" label={t('fields.leadDays')} hint={t('templates.leadHint')}
            required defaultValue={String(src?.lead_days ?? 5)} error={err('leadDays')} />
          <TextInput name="reminderDays" label={t('fields.reminderDays')} hint={t('templates.reminderHint')} maxLength={40}
            defaultValue={formatDayList(src?.reminder_before_days)} error={err('reminderDays')} />
        </fieldset>
        <fieldset className="grid gap-3 rounded-[var(--radius-control)] border border-border-subtle p-3">
          <legend className="px-1 text-sm font-semibold">{t('templates.who')}</legend>
          <SelectInput name="ownerKind" label={t('fields.ownerRule')} required defaultValue={src?.owner_kind ?? 'each_holder'}
            options={(['each_holder', 'group'] as const).map((k) => ({ value: k, label: t(`vocab.ownerKind.${k}`) }))} error={err('ownerKind')} />
          <SelectInput name="ownerPermission" label={t('fields.ownerPermission')} hint={t('templates.permissionHint')} required
            defaultValue={item?.owner_permission ?? ''} emptyLabel="—" options={permissions} error={err('ownerPermission')} />
          <TextInput name="formKey" label={t('fields.formKey')} hint={t('templates.formHint')} maxLength={120}
            defaultValue={src?.form_key ?? ''} error={err('formKey')} />
          <SelectInput name="priority" label={t('fields.priority')} required defaultValue={src?.priority ?? 'normal'}
            options={TASK_PRIORITIES.map((p) => ({ value: p, label: t(`vocab.priority.${p}`) }))} error={err('priority')} />
        </fieldset>
        <fieldset className="grid gap-3 rounded-[var(--radius-control)] border border-border-subtle p-3">
          <legend className="px-1 text-sm font-semibold">{t('fields.place')}</legend>
          <p className="text-xs text-muted">{t('templates.placeHint')}</p>
          <PlacePicker district={district} mandals={mandals} villages={villages} mandalId={placeMandalId} villageId={placeVillageId}
            mandalLabel={t('fields.mandal')} villageLabel={t('fields.village')} mandalError={err('mandalId')} />
        </fieldset>
        <div className="grid gap-4 sm:grid-cols-2">
          <TextInput name="validFrom" type="date" label={t('fields.validFrom')} defaultValue={item?.valid_from ?? ''} error={err('validFrom')} />
          <TextInput name="validTo" type="date" label={t('fields.validTo')} hint={t('templates.validToHint')} defaultValue={item?.valid_to ?? ''} error={err('validTo')} />
        </div>
        <TextArea name="noteEn" label={t('fields.source')} rows={2} maxLength={1000} defaultValue={item?.note_en ?? prefill?.note_en ?? null} error={err('noteEn')} />
        {item ? null : <p className="text-sm text-muted">{t('templates.startsOff')}</p>}
      </Shell>
    </form>
  );
}

type Tri = 'inherit' | 'yes' | 'no';
const tri = (v: boolean | null): Tri => (v === null ? 'inherit' : v ? 'yes' : 'no');

/**
 * The district override of the reminder rules. Each field is open only when the caller's delegation allows it
 * (limits.fields); a locked field shows the value read-only ("Set by the Super Admin") and is sent back unchanged.
 */
export function RuleForm({ district, current, platform, fields, channels }: {
  district: string;
  current: { before_days: number[] | null; overdue_daily: boolean | null; holiday_shift: boolean | null; channels: string[] | null; note: string | null; row_version: number } | null;
  platform: { before_days: number[] | null; overdue_daily: boolean | null; holiday_shift: boolean | null; channels: string[] | null };
  fields: string[]; channels: string[];
}) {
  const t = useTranslations('tasks.rules');
  const tv = useTranslations('tasks.vocab');
  const tAll = useTranslations();
  const [state, action, pending] = useActionState<WorkFormState, FormData>(saveRuleAction, {});
  const err = useFieldError(state);
  const open = (f: string) => fields.includes(f);
  const [beforeMode, setBeforeMode] = useState(current?.before_days ? 'set' : 'inherit');
  const [channelsMode, setChannelsMode] = useState(current?.channels ? 'set' : 'inherit');
  const yesNo = (v: boolean | null | undefined) => (v ? tv('yes') : tv('no'));
  const triOptions = (inherited: boolean | null) => [
    { value: 'inherit', label: t('inherit', { value: yesNo(inherited) }) }, { value: 'yes', label: tv('yes') }, { value: 'no', label: tv('no') },
  ];
  const locked = <p className="text-xs text-muted">{t('locked')}</p>;
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="rule-form">
      {state.error ? <Notice tone="error">{tAll(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      {current ? <input type="hidden" name="rowVersion" value={String(current.row_version)} /> : null}

      <fieldset className="grid gap-2 rounded-[var(--radius-control)] border border-border-subtle p-3">
        <legend className="px-1 text-sm font-semibold">{t('beforeDays')}</legend>
        {open('before_days') ? (
          <>
            <div className="flex flex-wrap gap-4">
              <label className="flex items-center gap-2 text-sm"><input type="radio" name="beforeMode" value="inherit" checked={beforeMode === 'inherit'}
                onChange={() => setBeforeMode('inherit')} />{t('inherit', { value: formatDayList(platform.before_days) || '—' })}</label>
              <label className="flex items-center gap-2 text-sm"><input type="radio" name="beforeMode" value="set" checked={beforeMode === 'set'}
                onChange={() => setBeforeMode('set')} />{t('own')}</label>
            </div>
            {beforeMode === 'set' ? (
              <TextInput name="beforeDays" label={t('beforeDaysValue')} hint={t('beforeDaysHint')} maxLength={40}
                defaultValue={formatDayList(current?.before_days ?? platform.before_days)} error={err('beforeDays')} />
            ) : null}
          </>
        ) : (
          <>
            <p className="text-sm">{formatDayList(current?.before_days ?? platform.before_days) || '—'}</p>{locked}
            <input type="hidden" name="beforeMode" value={current?.before_days ? 'set' : 'inherit'} />
            {current?.before_days ? <input type="hidden" name="beforeDays" value={formatDayList(current.before_days)} /> : null}
          </>
        )}
      </fieldset>

      {(['overdue_daily', 'holiday_shift'] as const).map((f) => {
        const name = f === 'overdue_daily' ? 'overdueDaily' : 'holidayShift';
        const cur = current?.[f] ?? null;
        return open(f) ? (
          <SelectInput key={f} name={name} label={t(f)} hint={t(`${f}Hint`)} defaultValue={tri(cur)} options={triOptions(platform[f])} error={err(name)} />
        ) : (
          <div key={f} className="grid gap-1">
            <p className="text-sm font-medium">{t(f)}</p>
            <p className="text-sm">{yesNo(cur ?? platform[f])}</p>{locked}
            <input type="hidden" name={name} value={tri(cur)} />
          </div>
        );
      })}

      <fieldset className="grid gap-2 rounded-[var(--radius-control)] border border-border-subtle p-3">
        <legend className="px-1 text-sm font-semibold">{t('channels')}</legend>
        <p className="text-xs text-muted">{t('channelsHint')}</p>
        {open('channels') ? (
          <>
            <div className="flex flex-wrap gap-4">
              <label className="flex items-center gap-2 text-sm"><input type="radio" name="channelsMode" value="inherit" checked={channelsMode === 'inherit'}
                onChange={() => setChannelsMode('inherit')} />{t('inherit', { value: (platform.channels ?? []).map((c) => tv(`channel.${c}`)).join(', ') })}</label>
              <label className="flex items-center gap-2 text-sm"><input type="radio" name="channelsMode" value="set" checked={channelsMode === 'set'}
                onChange={() => setChannelsMode('set')} />{t('own')}</label>
            </div>
            {channelsMode === 'set' ? (
              <div className="flex flex-wrap gap-4">
                {RULE_CHANNELS.filter((c) => channels.includes(c)).map((c) => (
                  <label key={c} className="flex items-center gap-2 text-sm">
                    <input type="checkbox" name="channels" value={c} defaultChecked={(current?.channels ?? platform.channels ?? []).includes(c)} />
                    {tv(`channel.${c}`)}
                  </label>
                ))}
              </div>
            ) : null}
            {err('channels') ? <p className="field-error">{err('channels')}</p> : null}
          </>
        ) : (
          <>
            <p className="text-sm">{(current?.channels ?? platform.channels ?? []).map((c) => tv(`channel.${c}`)).join(', ')}</p>{locked}
            <input type="hidden" name="channelsMode" value={current?.channels ? 'set' : 'inherit'} />
            {(current?.channels ?? []).map((c) => <input key={c} type="hidden" name="channels" value={c} />)}
          </>
        )}
      </fieldset>

      <TextArea name="note" label={t('note')} rows={2} maxLength={1000} defaultValue={current?.note ?? null} error={err('note')} />
      <div className="flex flex-wrap gap-3">
        <button type="submit" className="btn btn-primary" disabled={pending} aria-busy={pending}>{t('save')}</button>
      </div>
    </form>
  );
}
