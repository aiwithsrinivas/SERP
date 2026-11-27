'use client';

import { useActionState, useId, useState, type ReactNode } from 'react';
import { useFormStatus } from 'react-dom';
import { useTranslations } from 'next-intl';
import { Notice } from '@/components/notice';
import { submitWithoutReset } from '@/components/website/use-submit';
import { FIXED_CHOICE } from '@serp/db/exchange';
import {
  commitAction, decideAction, discardAction, mapAction, rollbackAction, uploadAction, type ExchangeFormState,
} from '@/app/actions/exchange';

function Submit({ children, className, disabled }: { children: ReactNode; className: string; disabled?: boolean }) {
  const { pending } = useFormStatus();
  return <button type="submit" className={className} disabled={pending || disabled} aria-busy={pending}>{children}</button>;
}

/** Step 1: template, source and file. The file is parsed on the server; nothing reaches the registry yet. */
export function UploadForm({ district, templates, sources, defaultTemplate, fileHint }: {
  district: string; templates: { code: string; label: string }[]; sources: { code: string; label: string; description: string | null }[];
  defaultTemplate: string | null; fileHint: string;
}) {
  const t = useTranslations('exchange');
  const tr = useTranslations();
  const [state, action, pending] = useActionState<ExchangeFormState, FormData>(uploadAction, {});
  const fileErr = state.fields?.file ? tr(state.fields.file, { name: state.detail ?? '' }) : null;
  return (
    <form action={action} className="grid gap-4" data-testid="upload-form">
      {state.error ? <Notice tone="error">{tr(state.error, { name: state.detail ?? '' })}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      <div className="grid gap-1.5">
        <label htmlFor="f-template" className="text-sm font-medium">{t('new.template')}</label>
        <select id="f-template" name="template" className="input" defaultValue={defaultTemplate ?? ''} required>
          <option value="" disabled>{t('new.chooseTemplate')}</option>
          {templates.map((x) => <option key={x.code} value={x.code}>{x.label}</option>)}
        </select>
      </div>
      <fieldset className="grid gap-2">
        <legend className="text-sm font-medium">{t('new.source')}</legend>
        {sources.map((x, i) => (
          <label key={x.code} className="flex items-start gap-2 text-sm">
            <input type="radio" name="source" value={x.code} defaultChecked={i === 0} className="mt-1" />
            <span><span className="font-medium">{x.label}</span>{x.description ? <span className="block text-xs text-muted">{x.description}</span> : null}</span>
          </label>
        ))}
      </fieldset>
      <div className="grid gap-1.5">
        <label htmlFor="f-file" className="text-sm font-medium">{t('new.file')}</label>
        <p id="f-file-hint" className="text-xs text-muted">{fileHint}</p>
        <input id="f-file" name="file" type="file" required className="input"
          accept=".xlsx,.csv,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet,text/csv"
          aria-describedby={fileErr ? 'f-file-hint f-file-error' : 'f-file-hint'} aria-invalid={fileErr ? true : undefined} />
        {fileErr ? <p id="f-file-error" className="field-error">{fileErr}</p> : null}
      </div>
      <button type="submit" className="btn btn-primary w-fit" disabled={pending} aria-busy={pending}>{t('new.upload')}</button>
    </form>
  );
}

export interface MapColumn {
  key: string;
  label: string;
  help: string | null;
  required: boolean;
  suggested: string | null;
  /** A value given once for every row (fixed value) instead of a file column. */
  fixed: string | null;
}

/** Step 2: pair each template column with a file column (suggestions pre-selected), then validate and match. */
export function MapForm({ district, batch, columns, headers, samples }: {
  district: string; batch: string; columns: MapColumn[]; headers: string[]; samples: Record<string, string[]>;
}) {
  const t = useTranslations('exchange');
  const tr = useTranslations();
  const [state, action, pending] = useActionState<ExchangeFormState, FormData>(mapAction, {});
  const [choice, setChoice] = useState<Record<string, string>>(() =>
    Object.fromEntries(columns.map((c) => [c.key, c.fixed !== null ? FIXED_CHOICE : c.suggested ?? ''])));
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" data-testid="map-form" noValidate>
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="batch" value={batch} />
      <div className="table-wrap">
        <table className="data-table">
          <thead>
            <tr>
              <th scope="col">{t('map.templateColumn')}</th>
              <th scope="col">{t('map.fileColumn')}</th>
              <th scope="col">{t('map.sample')}</th>
            </tr>
          </thead>
          <tbody>
            {columns.map((c) => {
              const id = `map-${c.key}`;
              const err = state.fields?.[c.key] ? tr(state.fields[c.key]!) : null;
              const chosen = choice[c.key] ?? '';
              return (
                <tr key={c.key}>
                  <td>
                    <label htmlFor={id} className="font-medium">{c.label}</label>
                    {c.required ? <span className="pill ml-1" data-tone="warn">{t('map.required')}</span> : null}
                    {c.help ? <span className="block text-xs text-muted">{c.help}</span> : null}
                  </td>
                  <td className="min-w-48">
                    <select id={id} name={`map.${c.key}`} className="input" value={chosen} aria-invalid={err ? true : undefined}
                      aria-describedby={err ? `${id}-error` : undefined} onChange={(e) => setChoice({ ...choice, [c.key]: e.target.value })}>
                      <option value="">{t('map.notInFile')}</option>
                      {headers.map((h) => <option key={h} value={h}>{h}</option>)}
                      <option value={FIXED_CHOICE}>{t('importKit.map.fixedChoice')}</option>
                    </select>
                    {chosen === FIXED_CHOICE ? (
                      <div className="mt-2 grid gap-1">
                        <label htmlFor={`${id}-fixed`} className="text-xs font-medium">{t('importKit.map.fixedLabel', { column: c.label })}</label>
                        <input id={`${id}-fixed`} name={`fixed.${c.key}`} className="input" defaultValue={c.fixed ?? ''} maxLength={1000}
                          aria-invalid={err ? true : undefined} aria-describedby={err ? `${id}-error` : undefined} />
                      </div>
                    ) : null}
                    {err ? <p id={`${id}-error`} className="field-error">{err}</p> : null}
                  </td>
                  <td className="text-xs text-muted">{chosen === FIXED_CHOICE ? t('importKit.map.fixedSample')
                    : chosen ? (samples[chosen] ?? []).join(' · ') || '—' : '—'}</td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
      <button type="submit" className="btn btn-primary w-fit" disabled={pending} aria-busy={pending}>{t('map.submit')}</button>
    </form>
  );
}

/** One decision on a conflict row (or "keep the records" for every remaining conflict when `row` is empty). */
export function DecideButton({ district, batch, row, decision, label, primary = false, ariaLabel }: {
  district: string; batch: string; row: string | null; decision: 'update' | 'skip' | 'insert' | 'clear'; label: string; primary?: boolean; ariaLabel?: string;
}) {
  const tr = useTranslations();
  const [state, action] = useActionState<ExchangeFormState, FormData>(decideAction, {});
  return (
    <form action={action}>
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="batch" value={batch} />
      <input type="hidden" name="row" value={row ?? ''} />
      <input type="hidden" name="decision" value={decision} />
      <Submit className={`btn btn-sm ${primary ? 'btn-primary' : 'btn-ghost'}`}><span aria-hidden={ariaLabel ? true : undefined}>{label}</span>
        {ariaLabel ? <span className="sr-only">{ariaLabel}</span> : null}</Submit>
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
    </form>
  );
}

/** Commit or discard a batch. */
export function BatchStepButton({ district, batch, step, label, disabled = false, danger = false }: {
  district: string; batch: string; step: 'commit' | 'discard'; label: string; disabled?: boolean; danger?: boolean;
}) {
  const tr = useTranslations();
  const [state, action] = useActionState<ExchangeFormState, FormData>(step === 'commit' ? commitAction : discardAction, {});
  return (
    <form action={action} className="grid gap-2">
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="batch" value={batch} />
      <Submit className={`btn ${danger ? 'btn-danger' : step === 'commit' ? 'btn-primary' : 'btn-ghost'}`} disabled={disabled}>{label}</Submit>
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
    </form>
  );
}

/** Roll back a committed batch, with a required reason. */
export function RollbackForm({ district, batch }: { district: string; batch: string }) {
  const t = useTranslations('exchange');
  const tr = useTranslations();
  const [state, action] = useActionState<ExchangeFormState, FormData>(rollbackAction, {});
  const id = useId();
  return (
    <form action={action} className="grid gap-2" data-testid="rollback-form">
      {state.error ? <Notice tone="error">{tr(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="batch" value={batch} />
      <label htmlFor={id} className="text-sm font-medium">{t('rollback.reason')}</label>
      <textarea id={id} name="reason" className="input" rows={2} maxLength={500} required aria-invalid={state.fields?.reason ? true : undefined} />
      {state.fields?.reason ? <p className="field-error">{tr(state.fields.reason)}</p> : null}
      <Submit className="btn btn-danger w-fit">{t('rollback.submit')}</Submit>
    </form>
  );
}
