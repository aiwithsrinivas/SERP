'use client';

import { useActionState, useId } from 'react';
import { useFormStatus } from 'react-dom';
import { useTranslations } from 'next-intl';
import type { LaterStage, LotStep } from '@serp/db/market';
import { Notice } from '@/components/notice';
import { InstitutionPicker, type InstitutionOption } from '@/components/agri/institution-picker';
import {
  addMatchAction, addProducerAction, checkBuyerAction, introduceAction, lotStepAction, removeLotAction, removeMatchAction,
  removeProducerAction, revealContactAction, stageAction, type MarketFormState,
} from '@/app/actions/market';

function Pending({ children, className, label }: { children: string; className: string; label?: string }) {
  const { pending } = useFormStatus();
  return <button type="submit" className={className} disabled={pending} aria-busy={pending} aria-label={label}>{children}</button>;
}

/**
 * One lot workflow step: check (with an optional note of what was confirmed), uncheck, publish, or withdraw (reason required).
 * Shown only to holders of the step's permission; the database decides again (mkt.tg_lot_guard).
 */
export function LotStepForm({ district, id, step, label, noteLabel, noteRequired = false, tone = 'primary', testId }: {
  district: string; id: string; step: LotStep; label: string; noteLabel?: string; noteRequired?: boolean; tone?: 'primary' | 'ghost' | 'danger';
  testId?: string;
}) {
  const t = useTranslations();
  const [state, run] = useActionState<MarketFormState, FormData>(lotStepAction, {});
  const noteId = useId();
  return (
    <form action={run} className="grid gap-2" data-testid={testId}>
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="id" value={id} />
      <input type="hidden" name="step" value={step} />
      {noteLabel ? (
        <>
          <label htmlFor={noteId} className="text-sm font-medium">{noteLabel}</label>
          <textarea id={noteId} name="note" className="input" rows={2} maxLength={500} required={noteRequired}
            aria-invalid={state.fields?.note ? true : undefined} aria-describedby={state.fields?.note ? `${noteId}-e` : undefined} />
          {state.fields?.note ? <p id={`${noteId}-e`} className="field-error">{t(state.fields.note)}</p> : null}
        </>
      ) : null}
      {state.error && !state.fields ? <Notice tone="error">{t(state.error)}</Notice> : null}
      <Pending className={`btn btn-${tone} w-fit`}>{label}</Pending>
    </form>
  );
}

/** Remove a lot, a producer entry or a match with a reason (soft delete, written to the audit log). */
export function RemoveWithReason({ kind, district, id, back, title }: {
  kind: 'lot' | 'producer' | 'match'; district: string; id: string; back: string; title: string;
}) {
  const t = useTranslations();
  const act = kind === 'lot' ? removeLotAction : kind === 'producer' ? removeProducerAction : removeMatchAction;
  const [state, run] = useActionState<MarketFormState, FormData>(act, {});
  const reasonId = useId();
  return (
    <details className="inline-form" open={Boolean(state.error)}>
      <summary className="btn btn-ghost btn-sm" aria-label={t('market.shared.removeLabel', { title })}>{t('market.shared.remove')}</summary>
      <form action={run} className="mt-2 grid gap-2">
        <input type="hidden" name="district" value={district} />
        <input type="hidden" name="id" value={id} />
        <input type="hidden" name="back" value={back} />
        <label htmlFor={reasonId} className="text-sm font-medium">{t('market.shared.reason')}</label>
        <textarea id={reasonId} name="reason" className="input" rows={2} maxLength={500} required
          aria-invalid={state.fields?.reason ? true : undefined} />
        {state.fields?.reason ? <p className="field-error">{t(state.fields.reason)}</p> : null}
        {state.error && !state.fields ? <Notice tone="error">{t(state.error)}</Notice> : null}
        <Pending className="btn btn-danger btn-sm w-fit">{t('market.shared.confirmRemove')}</Pending>
      </form>
    </details>
  );
}

/** The full contact of an enquiry or buyer, shown on request (the database writes an audit event each time). */
export function RevealContact({ district, kind, id, masked }: {
  district: string; kind: 'enquiry' | 'buyer'; id: string; masked: { name?: string | null; phone: string | null; email: string | null };
}) {
  const t = useTranslations('market.shared');
  const tt = useTranslations();
  const [state, run] = useActionState<MarketFormState, FormData>(revealContactAction, {});
  const c = state.contact;
  const rows: [string, string | null | undefined][] = [
    ...(kind === 'enquiry' ? [[t('contactName'), c ? c.name : masked.name] as [string, string | null | undefined]] : []),
    [t('phone'), c ? c.phone : masked.phone],
    [t('email'), c ? c.email : masked.email],
  ];
  return (
    <div className="grid gap-3" data-testid="contact">
      <dl className="dl-grid">
        {rows.map(([label, value]) => (
          <div key={label}>
            <dt>{label}</dt>
            <dd>{value ? (c && label === t('phone') ? <a className="link" href={`tel:${value.replace(/[^0-9+]/g, '')}`}>{value}</a>
              : c && label === t('email') ? <a className="link" href={`mailto:${value}`}>{value}</a> : value) : '—'}</dd>
          </div>
        ))}
      </dl>
      {c ? <p className="text-xs text-muted" role="status">{t('revealed')}</p> : (
        <form action={run} className="grid gap-1">
          <input type="hidden" name="district" value={district} />
          <input type="hidden" name="kind" value={kind} />
          <input type="hidden" name="id" value={id} />
          <Pending className="btn btn-ghost btn-sm w-fit">{t('reveal')}</Pending>
          <p className="text-xs text-muted">{t('revealHint')}</p>
        </form>
      )}
      {state.error ? <Notice tone="error">{tt(state.error)}</Notice> : null}
    </div>
  );
}

/** A short form with an optional note: record the buyer check, or introduce (reveal). */
export function NoteStepForm({ district, id, kind, label, noteLabel, testId }: {
  district: string; id: string; kind: 'check_buyer' | 'introduce'; label: string; noteLabel: string; testId?: string;
}) {
  const t = useTranslations();
  const [state, run] = useActionState<MarketFormState, FormData>(kind === 'check_buyer' ? checkBuyerAction : introduceAction, {});
  const noteId = useId();
  return (
    <form action={run} className="grid gap-2" data-testid={testId}>
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="id" value={id} />
      <label htmlFor={noteId} className="text-sm font-medium">{noteLabel}</label>
      <textarea id={noteId} name="note" className="input" rows={2} maxLength={500} />
      {state.error ? <Notice tone="error">{t(state.error)}</Notice> : null}
      <Pending className="btn btn-primary w-fit">{label}</Pending>
    </form>
  );
}

/** Move an introduced enquiry on (sample, order, delivered) or close it with a reason. */
export function StageForm({ district, id, stages }: { district: string; id: string; stages: LaterStage[] }) {
  const t = useTranslations();
  const [state, run] = useActionState<MarketFormState, FormData>(stageAction, {});
  const stageId = useId();
  const noteId = useId();
  if (stages.length === 0) return null;
  return (
    <form action={run} className="grid gap-2 sm:max-w-md" data-testid="stage-form">
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="id" value={id} />
      <label htmlFor={stageId} className="text-sm font-medium">{t('market.enquiry.nextStage')}</label>
      <select id={stageId} name="stage" className="input" defaultValue={stages[0]}>
        {stages.map((s) => <option key={s} value={s}>{t(`market.vocab.stage.${s}`)}</option>)}
      </select>
      <label htmlFor={noteId} className="text-sm font-medium">{t('market.enquiry.stageNote')}</label>
      <textarea id={noteId} name="note" className="input" rows={2} maxLength={500}
        aria-invalid={state.fields?.note ? true : undefined} aria-describedby={`${noteId}-h`} />
      <p id={`${noteId}-h`} className="text-xs text-muted">{t('market.enquiry.stageNoteHint')}</p>
      {state.fields?.note ? <p className="field-error">{t(state.fields.note)}</p> : null}
      {state.error && !state.fields ? <Notice tone="error">{t(state.error)}</Notice> : null}
      <Pending className="btn btn-primary w-fit">{t('market.enquiry.moveStage')}</Pending>
    </form>
  );
}

/** Add a hidden producer to a lot: an Institution Registry record whose type has the link role (configuration). */
export function ProducerAddForm({ district, lotId, role, picker }: {
  district: string; lotId: string; role: string; picker: { current: InstitutionOption | null; initial: InstitutionOption[] };
}) {
  const t = useTranslations();
  const [state, run] = useActionState<MarketFormState, FormData>(addProducerAction, {});
  const shareId = useId();
  const noteId = useId();
  return (
    <form action={run} className="card grid gap-3 p-4" data-testid="producer-form">
      <h3 className="font-semibold">{t('market.producers.add')}</h3>
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="lotId" value={lotId} />
      <InstitutionPicker district={district} role={role} name="institutionId" label={t('market.producers.institution')}
        hint={t('market.producers.institutionHint')} current={picker.current} initial={picker.initial}
        error={state.fields?.institutionId ? t(state.fields.institutionId) : null} />
      <div className="grid gap-4 sm:grid-cols-2">
        <div className="grid gap-1.5">
          <label htmlFor={shareId} className="text-sm font-medium">{t('market.producers.share')}</label>
          <input id={shareId} name="shareT" className="input" inputMode="decimal" aria-invalid={state.fields?.shareT ? true : undefined} />
          {state.fields?.shareT ? <p className="field-error">{t(state.fields.shareT)}</p> : null}
        </div>
        <div className="grid gap-1.5">
          <label htmlFor={noteId} className="text-sm font-medium">{t('market.producers.note')}</label>
          <input id={noteId} name="note" className="input" maxLength={500} />
        </div>
      </div>
      {state.error && !state.fields ? <Notice tone="error">{t(state.error)}</Notice> : null}
      <Pending className="btn btn-primary w-fit">{t('market.producers.save')}</Pending>
    </form>
  );
}

/** Match a producer to an enquiry (several matches = a combined order). */
export function MatchAddForm({ district, enquiryId, role, picker, lots }: {
  district: string; enquiryId: string; role: string; picker: { current: InstitutionOption | null; initial: InstitutionOption[] };
  lots: { id: string; label: string }[];
}) {
  const t = useTranslations();
  const [state, run] = useActionState<MarketFormState, FormData>(addMatchAction, {});
  const qtyId = useId();
  const lotId = useId();
  const noteId = useId();
  return (
    <form action={run} className="grid gap-3 rounded-[var(--radius-control)] border border-border-subtle p-3" data-testid="match-form">
      <h3 className="font-semibold">{t('market.matches.add')}</h3>
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="enquiryId" value={enquiryId} />
      <InstitutionPicker district={district} role={role} name="institutionId" label={t('market.matches.producer')}
        hint={t('market.matches.producerHint')} current={picker.current} initial={picker.initial}
        error={state.fields?.institutionId ? t(state.fields.institutionId) : null} />
      <div className="grid gap-4 sm:grid-cols-3">
        <div className="grid gap-1.5">
          <label htmlFor={lotId} className="text-sm font-medium">{t('market.matches.lot')}</label>
          <select id={lotId} name="lotId" className="input" defaultValue="">
            <option value="">{t('market.matches.enquiryLot')}</option>
            {lots.map((l) => <option key={l.id} value={l.id}>{l.label}</option>)}
          </select>
        </div>
        <div className="grid gap-1.5">
          <label htmlFor={qtyId} className="text-sm font-medium">{t('market.matches.qty')}</label>
          <input id={qtyId} name="qtyT" className="input" inputMode="decimal" aria-invalid={state.fields?.qtyT ? true : undefined} />
          {state.fields?.qtyT ? <p className="field-error">{t(state.fields.qtyT)}</p> : null}
        </div>
        <div className="grid gap-1.5">
          <label htmlFor={noteId} className="text-sm font-medium">{t('market.matches.note')}</label>
          <input id={noteId} name="note" className="input" maxLength={500} />
        </div>
      </div>
      {state.error && !state.fields ? <Notice tone="error">{t(state.error)}</Notice> : null}
      <Pending className="btn btn-primary w-fit">{t('market.matches.save')}</Pending>
    </form>
  );
}
