'use client';

import { useActionState, useId, type ReactNode } from 'react';
import { useTranslations } from 'next-intl';
import { Notice } from '@/components/notice';
import { submitWithoutReset } from '@/components/website/use-submit';
import {
  createVariantAction, discardAction, moveWidgetAction, publishAction, removeWidgetAction, resizeWidgetAction, restoreAction,
  saveWidgetAction, startDraftAction, type DesignFormState,
} from '@/app/actions/dashboard-design';

/**
 * Client forms of the dashboard designer (DATABASE_DESIGN §14.1.5). Every step is a real form with a button (keyboard and
 * screen-reader friendly; no drag-only control): the server action validates, the database decides, and a refusal is
 * shown next to the button as a plain message. Success redirects back to the designer, which is drawn again from the
 * database with its live preview.
 */
const ACTIONS = {
  createVariant: createVariantAction,
  startDraft: startDraftAction,
  move: moveWidgetAction,
  resize: resizeWidgetAction,
  remove: removeWidgetAction,
  publish: publishAction,
  restore: restoreAction,
  discard: discardAction,
} as const;
export type DesignActionName = keyof typeof ACTIONS;

function Result({ state }: { state: DesignFormState }) {
  const tr = useTranslations();
  return state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null;
}

/** One action button with its hidden fields (create a variant, open a draft, move, resize, remove, restore, discard). */
export function DdAction({ action, fields, label, srLabel, tone = 'ghost', testId, pressed, disabled, className, children }: {
  action: DesignActionName; fields: Record<string, string>; label: string; srLabel?: string; tone?: 'primary' | 'ghost' | 'danger';
  testId?: string; pressed?: boolean; disabled?: boolean; className?: string; children?: ReactNode;
}) {
  const [state, run, pending] = useActionState<DesignFormState, FormData>(ACTIONS[action], {});
  return (
    <form onSubmit={submitWithoutReset(run)} className={className ?? 'dd-inline-form'} noValidate>
      {Object.entries(fields).map(([k, v]) => <input key={k} type="hidden" name={k} value={v} />)}
      {children}
      <button type="submit" className={`btn btn-${tone} btn-sm`} disabled={pending || disabled} aria-busy={pending}
        data-testid={testId} aria-pressed={pressed}>
        {label}{srLabel ? <span className="sr-only">: {srLabel}</span> : null}
      </button>
      <Result state={state} />
    </form>
  );
}

/** Publish (after the confirmation step): an optional note of what changed, then the button. */
export function DdPublishForm({ district, layoutId, versionId, rowVersion }: { district: string; layoutId: string; versionId: string; rowVersion: number }) {
  const t = useTranslations('dashboardDesigner');
  const tr = useTranslations();
  const [state, run, pending] = useActionState<DesignFormState, FormData>(publishAction, {});
  return (
    <form onSubmit={submitWithoutReset(run)} className="grid gap-3" noValidate data-testid="publish-form">
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="layoutId" value={layoutId} />
      <input type="hidden" name="versionId" value={versionId} />
      <input type="hidden" name="rowVersion" value={String(rowVersion)} />
      <input type="hidden" name="confirm" value="yes" />
      <div className="grid gap-1.5">
        <label htmlFor="dd-publish-note" className="text-sm font-medium">{t('publish.note')}</label>
        <input id="dd-publish-note" name="note" className="input" maxLength={500} autoComplete="off"
          aria-invalid={state.fields?.note ? true : undefined} aria-describedby={state.fields?.note ? 'dd-publish-note-error' : 'dd-publish-note-help'} />
        <p id="dd-publish-note-help" className="text-xs text-muted">{t('publish.noteHelp')}</p>
        {state.fields?.note ? <p id="dd-publish-note-error" className="field-error">{tr(state.fields.note)}</p> : null}
      </div>
      <button type="submit" className="btn btn-primary w-fit" disabled={pending} aria-busy={pending} data-testid="publish-confirm">
        {t('publish.confirm')}
      </button>
      <Result state={state} />
    </form>
  );
}

export interface Option { value: string; label: string; group?: string; note?: string }

export interface WidgetFormProps {
  district: string;
  layoutId: string;
  versionId: string;
  kind: {
    code: string; name: string; sizes: string[]; defaultSize: string; indicatorMode: 'required' | 'none'; ofAllowed: boolean;
    subMax: number; subMin: number; settingsKeys: string[]; titleMode: 'none' | 'optional' | 'required'; bodyMode: 'none' | 'required';
    programmeNeeded: boolean;
  };
  widget: {
    id: string; rowVersion: number; size: string; indicatorCode: string | null; ofIndicatorCode: string | null; sub: string[];
    programmeCode: string | null; categories: string[]; limit: number | null; sectorIndicator: string | null; titleEn: string | null;
    titleTe: string | null; bodyEn: string | null; bodyTe: string | null;
  } | null;
  options: { main: Option[]; of: Option[]; sub: Option[]; sector: Option[]; programmes: Option[]; categories: Option[] };
  sizeLabels: Record<string, string>;
}

function Select({ id, name, label, options, value, required, error, help, empty }: {
  id: string; name: string; label: string; options: Option[]; value: string | null; required?: boolean; error?: string | undefined;
  help?: string; empty: string;
}) {
  const tr = useTranslations();
  const groups = [...new Set(options.map((o) => o.group ?? ''))];
  const describedBy = [help ? `${id}-help` : null, error ? `${id}-error` : null].filter(Boolean).join(' ') || undefined;
  return (
    <div className="grid gap-1.5">
      <label htmlFor={id} className="text-sm font-medium">{label}{required ? <span aria-hidden="true"> *</span> : null}</label>
      <select id={id} name={name} className="input" defaultValue={value ?? ''} aria-required={required || undefined}
        aria-invalid={error ? true : undefined} aria-describedby={describedBy}>
        <option value="">{empty}</option>
        {groups.length > 1 || groups[0] !== ''
          ? groups.map((g) => (
            <optgroup key={g} label={g}>
              {options.filter((o) => (o.group ?? '') === g).map((o) => <option key={o.value} value={o.value}>{o.label}{o.note ? ` — ${o.note}` : ''}</option>)}
            </optgroup>
          ))
          : options.map((o) => <option key={o.value} value={o.value}>{o.label}{o.note ? ` — ${o.note}` : ''}</option>)}
      </select>
      {help ? <p id={`${id}-help`} className="text-xs text-muted">{help}</p> : null}
      {error ? <p id={`${id}-error`} className="field-error">{tr(error)}</p> : null}
    </div>
  );
}

function Checks({ id, name, legend, options, values, error, help }: {
  id: string; name: string; legend: string; options: Option[]; values: string[]; error?: string | undefined; help?: string;
}) {
  const tr = useTranslations();
  return (
    <fieldset className="dd-checks" aria-describedby={[help ? `${id}-help` : null, error ? `${id}-error` : null].filter(Boolean).join(' ') || undefined}>
      <legend className="text-sm font-medium">{legend}</legend>
      {help ? <p id={`${id}-help`} className="text-xs text-muted">{help}</p> : null}
      <div className="dd-checks-list" tabIndex={0} role="group" aria-label={legend}>
        {options.map((o, i) => (
          <label key={o.value} className="dd-check" htmlFor={`${id}-${i}`}>
            <input id={`${id}-${i}`} type="checkbox" name={name} value={o.value} defaultChecked={values.includes(o.value)} />
            <span>
              {o.label}
              {o.note ? <span className="dd-check-note">{o.note}</span> : null}
            </span>
          </label>
        ))}
      </div>
      {error ? <p id={`${id}-error`} className="field-error">{tr(error)}</p> : null}
    </fieldset>
  );
}

function Text({ id, name, label, value, max, error, required, multiline, lang }: {
  id: string; name: string; label: string; value: string | null; max: number; error?: string | undefined; required?: boolean;
  multiline?: boolean; lang?: string;
}) {
  const tr = useTranslations();
  const common = {
    id, name, className: multiline ? 'input dd-textarea' : 'input', defaultValue: value ?? '', maxLength: max, lang,
    'aria-required': required || undefined, 'aria-invalid': error ? true : undefined, 'aria-describedby': error ? `${id}-error` : undefined,
  } as const;
  return (
    <div className="grid gap-1.5">
      <label htmlFor={id} className="text-sm font-medium">{label}{required ? <span aria-hidden="true"> *</span> : null}</label>
      {multiline ? <textarea rows={4} {...common} /> : <input autoComplete="off" {...common} />}
      {error ? <p id={`${id}-error`} className="field-error">{tr(error)}</p> : null}
    </div>
  );
}

/** The settings panel of one widget (new or existing): only the fields its kind takes (config.dashboard_widget_kinds). */
export function DdWidgetForm({ district, layoutId, versionId, kind, widget, options, sizeLabels }: WidgetFormProps) {
  const t = useTranslations('dashboardDesigner.form');
  const td = useTranslations('dashboardDesigner');
  const tr = useTranslations();
  const [state, run, pending] = useActionState<DesignFormState, FormData>(saveWidgetAction, {});
  const uid = useId().replace(/:/g, '');
  const f = (name: string) => state.fields?.[name];
  const id = (name: string) => `dd-${uid}-${name}`;
  const keys = new Set(kind.settingsKeys);
  return (
    <form onSubmit={submitWithoutReset(run)} className="grid gap-4" noValidate data-testid="widget-form" data-kind={kind.code}>
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="layoutId" value={layoutId} />
      <input type="hidden" name="versionId" value={versionId} />
      <input type="hidden" name="kind" value={kind.code} />
      {widget ? <input type="hidden" name="widgetId" value={widget.id} /> : null}
      {widget ? <input type="hidden" name="rowVersion" value={String(widget.rowVersion)} /> : null}

      <fieldset className="grid gap-1.5" aria-describedby={f('size') ? id('size-error') : undefined}>
        <legend className="text-sm font-medium">{t('size')}</legend>
        <div className="dd-seg">
          {kind.sizes.map((s) => (
            <label key={s} className="dd-seg-item" htmlFor={id(`size-${s}`)}>
              <input id={id(`size-${s}`)} type="radio" name="size" value={s} defaultChecked={(widget?.size ?? kind.defaultSize) === s} />
              <span>{sizeLabels[s] ?? s}</span>
            </label>
          ))}
        </div>
        {f('size') ? <p id={id('size-error')} className="field-error">{tr(f('size')!)}</p> : null}
      </fieldset>

      {kind.indicatorMode === 'required' ? (
        <Select id={id('ind')} name="indicatorCode" label={t('indicator')} options={options.main} value={widget?.indicatorCode ?? null} required
          error={f('indicatorCode')} help={t('indicatorHelp')} empty={t('choose')} />
      ) : null}
      {kind.programmeNeeded ? (
        <Select id={id('prog')} name="programmeCode" label={t('programme')} options={options.programmes} value={widget?.programmeCode ?? null}
          error={f('programmeCode')} help={t('programmeHelp')} empty={t('none')} />
      ) : null}
      {kind.ofAllowed ? (
        <Select id={id('of')} name="ofIndicatorCode" label={t('of')} options={options.of} value={widget?.ofIndicatorCode ?? null}
          error={f('ofIndicatorCode')} help={t('ofHelp')} empty={t('none')} />
      ) : null}
      {kind.subMax > 0 ? (
        <Checks id={id('sub')} name="sub" legend={kind.indicatorMode === 'none' ? t('rows', { max: kind.subMax }) : t('sub', { max: kind.subMax })}
          options={options.sub} values={widget?.sub ?? []} error={f('sub')} help={t('subHelp')} />
      ) : null}
      {keys.has('programme_categories') || keys.has('programme_category') ? (
        <Checks id={id('cat')} name="categories" legend={t('categories')} options={options.categories} values={widget?.categories ?? []}
          error={f('settings')} />
      ) : null}
      {keys.has('limit') ? (
        <div className="grid gap-1.5">
          <label htmlFor={id('limit')} className="text-sm font-medium">{t('limit')}</label>
          <input id={id('limit')} name="limit" className="input w-28" inputMode="numeric" pattern="[0-9]*" defaultValue={widget?.limit ?? ''}
            aria-describedby={id('limit-help')} />
          <p id={id('limit-help')} className="text-xs text-muted">{t('limitHelp')}</p>
        </div>
      ) : null}
      {keys.has('sector_indicator') ? (
        <Select id={id('sector')} name="sectorIndicator" label={t('sectorIndicator')} options={options.sector} value={widget?.sectorIndicator ?? null}
          empty={t('none')} />
      ) : null}
      {kind.titleMode !== 'none' ? (
        <div className="dd-two">
          <Text id={id('title-en')} name="titleEn" label={t('titleEn')} value={widget?.titleEn ?? null} max={120} error={f('titleEn')}
            required={kind.titleMode === 'required'} lang="en" />
          <Text id={id('title-te')} name="titleTe" label={t('titleTe')} value={widget?.titleTe ?? null} max={240} lang="te" />
        </div>
      ) : null}
      {kind.bodyMode === 'required' ? (
        <div className="dd-two">
          <Text id={id('body-en')} name="bodyEn" label={t('bodyEn')} value={widget?.bodyEn ?? null} max={2000} error={f('bodyEn')} required multiline lang="en" />
          <Text id={id('body-te')} name="bodyTe" label={t('bodyTe')} value={widget?.bodyTe ?? null} max={4000} multiline lang="te" />
        </div>
      ) : null}

      <div className="flex flex-wrap items-center gap-3">
        <button type="submit" className="btn btn-primary" disabled={pending} aria-busy={pending} data-testid="widget-save">
          {widget ? t('save') : t('add', { kind: kind.name })}
        </button>
      </div>
      {state.error ? <Notice tone="error">{tr(state.error)}{f('form') ? ` ${tr(f('form')!)}` : ''}</Notice> : null}
      <p className="text-xs text-muted">{td('form.dataNote')}</p>
    </form>
  );
}
