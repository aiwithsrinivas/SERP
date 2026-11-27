'use client';

import Link from 'next/link';
import { startTransition, useActionState, useEffect, useId, useRef, useState, type FormEvent } from 'react';
import { useFormStatus } from 'react-dom';
import { useTranslations } from 'next-intl';
import type { FormDefinition } from '@serp/db/forms';
import { Notice } from '@/components/notice';
import { InstitutionPicker, type InstitutionOption } from '@/components/agri/institution-picker';
import { PlacePicker, type PlaceOption } from '@/components/agri/place-picker';
import { FormRenderer } from '@/components/field/form-renderer';
import {
  addEvidenceAction, reviewReportAction, saveReportAction, saveVisitAction, setLinksAction, type FieldFormState,
} from '@/app/actions/field';

function Pending({ children, className, name, value, testId }: { children: string; className: string; name?: string; value?: string; testId?: string }) {
  const { pending } = useFormStatus();
  return <button type="submit" className={className} disabled={pending} aria-busy={pending} name={name} value={value} data-testid={testId}>{children}</button>;
}

/**
 * A server action run from onSubmit instead of <form action>, so React does not reset the form after a refusal (the
 * user keeps every answer and the chosen place). The clicked button's name / value (intent, decision) is kept.
 */
function useKeepAction(action: (prev: FieldFormState, fd: FormData) => Promise<FieldFormState>) {
  const [state, run, pending] = useActionState<FieldFormState, FormData>(action, {});
  const onSubmit = (e: FormEvent<HTMLFormElement>) => {
    e.preventDefault();
    const fd = new FormData(e.currentTarget, (e.nativeEvent as SubmitEvent).submitter as HTMLElement | null);
    startTransition(() => run(fd));
  };
  return [state, onSubmit, pending] as const;
}

function Busy({ children, className, name, value, testId, pending }: { children: string; className: string; name?: string; value?: string; testId?: string; pending: boolean }) {
  return <button type="submit" className={className} disabled={pending} aria-busy={pending} name={name} value={value} data-testid={testId}>{children}</button>;
}

/** A fresh idempotency key per form (client_uuid): a double click or a retry of the same form is one record. */
function useClientUuid(): string {
  const [id] = useState(() => (typeof crypto !== 'undefined' && 'randomUUID' in crypto ? crypto.randomUUID() : ''));
  return id;
}

function useErr(state: FieldFormState) {
  const t = useTranslations();
  return (name: string) => (state.fields?.[name] ? t(state.fields[name]) : null);
}

export interface SubjectChoice {
  type: string | null;
  id: string | null;
  label: string | null;
}

/** Subject of a visit / report: none (a place only), an institution (Institution Registry picker) or a cluster, centre or unit. */
function SubjectPicker({ district, types, current, error }: {
  district: string; types: { value: string; label: string }[]; current: SubjectChoice; error: (n: string) => string | null;
}) {
  const t = useTranslations('field');
  const [type, setType] = useState(current.type ?? '');
  const [query, setQuery] = useState('');
  const [options, setOptions] = useState<InstitutionOption[]>(current.id && current.type !== 'institution' && current.label ? [{ id: current.id, label: current.label }] : []);
  const [loading, setLoading] = useState(false);
  const latest = useRef('');
  const typeId = useId();
  const qId = useId();
  const listId = useId();
  useEffect(() => {
    if (!type || type === 'institution') return;
    const key = `${type}|${query}`;
    latest.current = key;
    setLoading(true);
    const timer = setTimeout(() => {
      fetch(`/d/${encodeURIComponent(district)}/field/subject-options?type=${encodeURIComponent(type)}&q=${encodeURIComponent(query.trim())}`, { cache: 'no-store' })
        .then((r) => (r.ok ? (r.json() as Promise<InstitutionOption[]>) : []))
        .catch(() => [] as InstitutionOption[])
        .then((rows) => { if (latest.current === key) { setOptions(rows); setLoading(false); } });
    }, 250);
    return () => clearTimeout(timer);
  }, [district, type, query]);
  return (
    <div className="grid gap-3">
      <div className="grid gap-1.5">
        <label htmlFor={typeId} className="text-sm font-medium">{t('fields.subjectType')} <span className="text-xs text-muted">{t('optional')}</span></label>
        <select id={typeId} name="subjectType" className="input" value={type} onChange={(e) => { setType(e.target.value); setOptions([]); }}>
          <option value="">{t('subject.none')}</option>
          {types.map((x) => <option key={x.value} value={x.value}>{x.label}</option>)}
        </select>
        <p className="text-xs text-muted">{t('subject.hint')}</p>
      </div>
      {type === 'institution' ? (
        <InstitutionPicker district={district} role="field_subject" name="institutionId" label={t('subject.institution')}
          current={current.type === 'institution' && current.id ? { id: current.id, label: current.label ?? '—' } : null} initial={[]}
          error={error('institutionId')} />
      ) : type ? (
        <div className="grid gap-3 sm:grid-cols-2">
          <div className="grid gap-1.5">
            <label htmlFor={qId} className="text-sm font-medium">{t('subject.search')}</label>
            <input id={qId} type="search" className="input" value={query} maxLength={100} autoComplete="off" aria-controls={listId}
              onChange={(e) => setQuery(e.target.value)} />
          </div>
          <div className="grid gap-1.5">
            <label htmlFor={listId} className="text-sm font-medium">{t(`subject.types.${type}`)}</label>
            <select id={listId} name="subjectId" className="input" defaultValue={current.type === type ? current.id ?? '' : ''} aria-busy={loading}
              aria-invalid={error('subjectId') ? true : undefined} aria-describedby={`${listId}-status`}>
              <option value="">—</option>
              {options.map((o) => <option key={o.id} value={o.id}>{o.label}</option>)}
            </select>
            <p id={`${listId}-status`} className="text-xs text-muted" role="status" aria-live="polite">
              {loading ? t('subject.searching') : options.length === 0 ? t('subject.noMatch') : t('subject.found', { n: options.length })}
            </p>
            {error('subjectId') ? <p className="field-error">{error('subjectId')}</p> : null}
          </div>
        </div>
      ) : null}
    </div>
  );
}

export interface PlaceProps {
  districtUnitId: string;
  mandals: PlaceOption[];
  mandalId: string | null;
  villageId: string | null;
  villages: PlaceOption[];
}

export interface VisitValues {
  id: string | null;
  rowVersion: number | null;
  visitedOn: string;
  purpose: string;
  notes: string | null;
  subject: SubjectChoice;
}

/** Record a visit (or correct your own): date, purpose, place (mandal / village), optional subject, notes. No GPS from the portal. */
export function VisitForm({ district, place, purposes, subjectTypes, values, today, cancelHref }: {
  district: string; place: PlaceProps; purposes: { value: string; label: string }[]; subjectTypes: { value: string; label: string }[];
  values: VisitValues; today: string; cancelHref: string;
}) {
  const t = useTranslations();
  const [state, onSubmit, pending] = useKeepAction(saveVisitAction);
  const err = useErr(state);
  const clientUuid = useClientUuid();
  return (
    <form onSubmit={onSubmit} className="card grid gap-5 p-5" data-testid="visit-form" noValidate>
      {state.error ? <Notice tone="error">{t(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="districtUnitId" value={place.districtUnitId} />
      {values.id ? <input type="hidden" name="id" value={values.id} /> : <input type="hidden" name="clientUuid" value={clientUuid} />}
      {values.rowVersion !== null ? <input type="hidden" name="rowVersion" value={String(values.rowVersion)} /> : null}
      <div className="grid gap-4 sm:grid-cols-2">
        <div className="grid gap-1.5">
          <label htmlFor="f-visitedOn" className="text-sm font-medium">{t('field.fields.visitedOn')} <span aria-hidden="true" className="text-muted">*</span></label>
          <input id="f-visitedOn" name="visitedOn" type="date" className="input" max={today} defaultValue={values.visitedOn} required
            aria-invalid={err('visitedOn') ? true : undefined} aria-describedby={err('visitedOn') ? 'f-visitedOn-error' : undefined} />
          {err('visitedOn') ? <p id="f-visitedOn-error" className="field-error">{err('visitedOn')}</p> : null}
        </div>
        <div className="grid gap-1.5">
          <label htmlFor="f-purpose" className="text-sm font-medium">{t('field.fields.purpose')} <span aria-hidden="true" className="text-muted">*</span></label>
          <select id="f-purpose" name="purpose" className="input" defaultValue={values.purpose} required
            aria-invalid={err('purpose') ? true : undefined} aria-describedby={err('purpose') ? 'f-purpose-error' : undefined}>
            <option value="">—</option>
            {purposes.map((p) => <option key={p.value} value={p.value}>{p.label}</option>)}
          </select>
          {err('purpose') ? <p id="f-purpose-error" className="field-error">{err('purpose')}</p> : null}
        </div>
      </div>
      <PlacePicker district={district} mandals={place.mandals} mandalId={place.mandalId} villageId={place.villageId} villages={place.villages}
        mandalLabel={t('field.fields.mandal')} villageLabel={t('field.fields.village')} />
      <SubjectPicker district={district} types={subjectTypes} current={values.subject} error={err} />
      <div className="grid gap-1.5">
        <label htmlFor="f-notes" className="text-sm font-medium">{t('field.fields.notes')} <span className="text-xs text-muted">{t('field.optional')}</span></label>
        <p id="f-notes-hint" className="text-xs text-muted">{t('field.visits.notesHint')}</p>
        <textarea id="f-notes" name="notes" className="input" rows={4} maxLength={2000} defaultValue={values.notes ?? ''} aria-describedby="f-notes-hint" />
      </div>
      <p className="text-sm text-muted">{t('field.visits.noGps')}</p>
      <div className="flex flex-wrap gap-3">
        <Busy pending={pending} className="btn btn-primary" testId="visit-save">{t('field.visits.save')}</Busy>
        <Link href={cancelHref} className="btn btn-ghost">{t('field.cancel')}</Link>
      </div>
    </form>
  );
}

export interface ReportValues {
  id: string | null;
  rowVersion: number | null;
  formVersionId: string | null;
  month: string;
  subject: SubjectChoice;
  answers: Record<string, unknown>;
  visitId: string | null;
  taskId: string | null;
}

/** Send a report: period (month), place, optional subject, the form's questions (FormRenderer), Save draft / Send. */
export function ReportForm({ district, place, months, subjectTypes, definition, values, locale, cancelHref, ifc }: {
  district: string; place: PlaceProps; months: { value: string; label: string }[]; subjectTypes: { value: string; label: string }[];
  definition: FormDefinition; values: ReportValues; locale: string; cancelHref: string; ifc: boolean;
}) {
  const t = useTranslations();
  const [state, onSubmit, pending] = useKeepAction(saveReportAction);
  const err = useErr(state);
  const clientUuid = useClientUuid();
  return (
    <form onSubmit={onSubmit} className="grid gap-5" data-testid="report-form" noValidate>
      {state.error ? <Notice tone="error">{t(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="districtUnitId" value={place.districtUnitId} />
      <input type="hidden" name="clientUuid" value={clientUuid} />
      {values.id ? <input type="hidden" name="id" value={values.id} /> : null}
      {values.rowVersion !== null ? <input type="hidden" name="rowVersion" value={String(values.rowVersion)} /> : null}
      {values.formVersionId ? <input type="hidden" name="formVersionId" value={values.formVersionId} /> : null}
      {values.visitId ? <input type="hidden" name="visitId" value={values.visitId} /> : null}
      {values.taskId ? <input type="hidden" name="taskId" value={values.taskId} /> : null}
      <fieldset className="card fld-section p-5">
        <legend className="text-base font-semibold">{t('field.reports.about')}</legend>
        <div className="grid gap-1.5 sm:max-w-xs">
          <label htmlFor="f-month" className="text-sm font-medium">{t('field.fields.period')} <span aria-hidden="true" className="text-muted">*</span></label>
          <select id="f-month" name="month" className="input" defaultValue={values.month} required
            aria-invalid={err('month') ? true : undefined} aria-describedby={err('month') ? 'f-month-error' : undefined}>
            {months.map((m) => <option key={m.value} value={m.value}>{m.label}</option>)}
          </select>
          {err('month') ? <p id="f-month-error" className="field-error">{err('month')}</p> : null}
        </div>
        <PlacePicker district={district} mandals={place.mandals} mandalId={place.mandalId} villageId={place.villageId} villages={place.villages}
          mandalLabel={t('field.fields.mandal')} villageLabel={t('field.fields.village')} />
        <SubjectPicker district={district} types={ifc ? subjectTypes.filter((x) => x.value === 'ifc_cluster') : subjectTypes}
          current={values.subject} error={err} />
      </fieldset>
      <div className="card p-5">
        <FormRenderer definition={definition} locale={locale} initialAnswers={values.answers} errors={state.fields} />
      </div>
      {ifc ? <p className="text-sm text-muted">{t('field.ifc.pullAfterSave')}</p> : null}
      <div className="flex flex-wrap gap-3">
        <Busy pending={pending} className="btn btn-ghost" name="intent" value="draft" testId="report-draft">{t('field.reports.saveDraft')}</Busy>
        <Busy pending={pending} className="btn btn-primary" name="intent" value="submit" testId="report-send">{t('field.reports.send')}</Busy>
        <Link href={cancelHref} className="btn btn-ghost">{t('field.cancel')}</Link>
      </div>
    </form>
  );
}

/** Accept (optional note) or return (reason required) a sent report. Only for holders of field.report.verify; never the reporter. */
export function ReviewPanel({ district, id }: { district: string; id: string }) {
  const t = useTranslations();
  const [state, onSubmit, pending] = useKeepAction(reviewReportAction);
  const noteId = useId();
  return (
    <form onSubmit={onSubmit} className="grid gap-3" data-testid="review-panel">
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="id" value={id} />
      <label htmlFor={noteId} className="text-sm font-medium">{t('field.review.note')}</label>
      <p id={`${noteId}-hint`} className="text-xs text-muted">{t('field.review.noteHint')}</p>
      <textarea id={noteId} name="note" className="input" rows={3} maxLength={1000} aria-describedby={`${noteId}-hint`}
        aria-invalid={state.fields?.note ? true : undefined} />
      {state.fields?.note ? <p className="field-error">{t(state.fields.note)}</p> : null}
      {state.error && !state.fields?.note ? <Notice tone="error">{t(state.error)}</Notice> : null}
      <div className="flex flex-wrap gap-3">
        <Busy pending={pending} className="btn btn-primary" name="decision" value="accept" testId="review-accept">{t('field.review.accept')}</Busy>
        <Busy pending={pending} className="btn btn-danger" name="decision" value="return" testId="review-return">{t('field.review.return')}</Busy>
      </div>
    </form>
  );
}

/** Add a photo or PDF to your own visit or report (metadata is removed on the server; no location from the portal). */
export function EvidenceUpload({ district, visitId, reportId, maxBytes, maxLabel }: {
  district: string; visitId: string | null; reportId: string | null; maxBytes: number; maxLabel: string;
}) {
  const t = useTranslations();
  const [state, run] = useActionState<FieldFormState, FormData>(addEvidenceAction, {});
  const clientUuid = useClientUuid();
  const [tooBig, setTooBig] = useState(false);
  const fileId = useId();
  const capId = useId();
  const fileError = tooBig ? t('field.validation.tooLarge') : state.fields?.file ? t(state.fields.file) : null;
  return (
    <form action={run} className="grid gap-3" data-testid="evidence-form">
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="clientUuid" value={clientUuid} />
      {visitId ? <input type="hidden" name="visitId" value={visitId} /> : null}
      {reportId ? <input type="hidden" name="reportId" value={reportId} /> : null}
      <div className="grid gap-1.5">
        <label htmlFor={fileId} className="text-sm font-medium">{t('field.evidence.file')}</label>
        <p id={`${fileId}-hint`} className="text-xs text-muted">{t('field.evidence.fileHint', { max: maxLabel })}</p>
        <input id={fileId} name="file" type="file" className="input" accept="image/jpeg,image/png,image/webp,application/pdf" required
          aria-describedby={`${fileId}-hint${fileError ? ` ${fileId}-error` : ''}`} aria-invalid={fileError ? true : undefined}
          onChange={(e) => setTooBig((e.target.files?.[0]?.size ?? 0) > maxBytes)} />
        {fileError ? <p id={`${fileId}-error`} className="field-error">{fileError}</p> : null}
      </div>
      <div className="grid gap-1.5">
        <label htmlFor={capId} className="text-sm font-medium">{t('field.evidence.caption')} <span className="text-xs text-muted">{t('field.optional')}</span></label>
        <input id={capId} name="caption" className="input" maxLength={200} />
      </div>
      {state.error && !state.fields?.file ? <Notice tone="error">{t(state.error)}</Notice> : null}
      <Pending className="btn btn-primary w-fit" testId="evidence-add">{t('field.evidence.add')}</Pending>
    </form>
  );
}

export interface CandidateView {
  id: string;
  label: string;
  detail: string;
  linked: boolean;
}

/** Pull accepted CRP reports of the period into an IFC report (checkboxes; "Pull in all"). Nothing is typed again. */
export function LinksForm({ district, id, candidates }: { district: string; id: string; candidates: CandidateView[] }) {
  const t = useTranslations();
  const [state, run] = useActionState<FieldFormState, FormData>(setLinksAction, {});
  const [checked, setChecked] = useState<Set<string>>(() => new Set(candidates.filter((c) => c.linked).map((c) => c.id)));
  const form = useRef<HTMLFormElement>(null);
  if (candidates.length === 0) return <p className="text-sm text-muted" data-testid="links-empty">{t('field.ifc.noCandidates')}</p>;
  return (
    <form action={run} ref={form} className="grid gap-3" data-testid="links-form">
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="id" value={id} />
      <fieldset className="grid gap-2">
        <legend className="text-sm font-medium">{t('field.ifc.candidates', { n: candidates.length })}</legend>
        {candidates.map((c) => (
          <label key={c.id} className="fld-choice" data-checked={checked.has(c.id) ? 'true' : undefined}>
            <input type="checkbox" name="linked" value={c.id} checked={checked.has(c.id)}
              onChange={(e) => setChecked((s) => { const n = new Set(s); if (e.target.checked) n.add(c.id); else n.delete(c.id); return n; })} />
            <span className="grid"><span>{c.label}</span><span className="text-xs text-muted">{c.detail}</span></span>
          </label>
        ))}
      </fieldset>
      {state.error ? <Notice tone="error">{t(state.error)}</Notice> : null}
      <div className="flex flex-wrap gap-3">
        <button type="button" className="btn btn-ghost" data-testid="links-all"
          onClick={() => { setChecked(new Set(candidates.map((c) => c.id))); requestAnimationFrame(() => form.current?.requestSubmit()); }}>
          {t('field.ifc.pullAll')}
        </button>
        <Pending className="btn btn-primary" testId="links-save">{t('field.ifc.saveLinks')}</Pending>
      </div>
    </form>
  );
}
