'use client';

import { useCallback, useEffect, useId, useState } from 'react';
import { useLocale, useTranslations } from 'next-intl';
import { FormRenderer } from '@/components/field/form-renderer';
import { Icon } from '@/components/icon';
import type { MonthOption, PhoneForm, PhoneTask, PlaceOption } from '@/lib/fieldapp/field-options';
import { fieldReportPayload } from '@/lib/fieldapp/registry';
import { useFieldApp } from './fa-provider';

type Answers = Record<string, unknown>;
type Stage = 'choose' | 'questions';

/**
 * Send a report (MOBILE_ARCHITECTURE §6: one question group per step): choose the form (or come from a task's "Send the
 * report", `?task=<id>`, which fixes the form and the month), the month and the place, then the shared FormRenderer with
 * layout="steps" (Step n / N, Next checks only the current step, a last Check and send step with Change). Send puts the
 * report in the outbox (client_uuid) and the sync calls portal.field_save_report with p_submit; with a task id the
 * database closes the task (work.complete_from_report). The page is kept by the service worker, so this works offline.
 */
export function FaReportForm({ forms, places, months, tasks, base }: {
  forms: PhoneForm[]; places: PlaceOption[]; months: MonthOption[]; tasks: PhoneTask[]; base: string;
}) {
  const t = useTranslations('fieldApp.report');
  const locale = useLocale() === 'te' ? 'te' : 'en';
  const app = useFieldApp();
  const uid = useId().replace(/:/g, '');
  const [stage, setStage] = useState<Stage>('choose');
  const [form, setForm] = useState<PhoneForm | null>(forms.length === 1 ? forms[0]! : null);
  const [month, setMonth] = useState<MonthOption | null>(months[0] ?? null);
  const [placeId, setPlaceId] = useState<string | null>(places.length === 1 ? places[0]!.id : null);
  const [task, setTask] = useState<PhoneTask | null>(null);
  const [taskGone, setTaskGone] = useState(false);
  const [answers, setAnswers] = useState<Answers>({});
  const [ready, setReady] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);
  const [done, setDone] = useState<null | 'sent' | 'queued' | 'attention' | 'error'>(null);
  const [round, setRound] = useState(0);
  // Stable callbacks: the renderer reports answers from an effect keyed on them.
  const onAnswers = useCallback((a: Answers) => { setAnswers(a); setReady(false); }, []);
  const onStepsDone = useCallback((a: Answers) => { setAnswers(a); setReady(true); }, []);

  useEffect(() => {
    const q = new URLSearchParams(window.location.search);
    const id = q.get('task');
    if (id) {
      const found = tasks.find((x) => x.id === id && x.formKey) ?? null;
      const f = found ? forms.find((x) => x.formKey === found.formKey) ?? null : null;
      if (found && f) {
        setTask(found);
        setForm(f);
        const m = found.periodKey ? months.find((x) => x.value === found.periodKey) : undefined;
        if (m) setMonth(m);
      } else {
        setTaskGone(true);
      }
      return;
    }
    const key = q.get('form');
    const f = key ? forms.find((x) => x.formKey === key) : undefined;
    if (f) setForm(f);
  }, [tasks, forms, months]);

  function reset() {
    setDone(null); setStage('choose'); setAnswers({}); setReady(false); setError(null); setTask(null); setRound((n) => n + 1);
    if (forms.length !== 1) setForm(null);
  }

  async function send() {
    if (!form || !month) return;
    const place = places.find((p) => p.id === placeId);
    const parsed = fieldReportPayload.safeParse({
      formVersionId: form.versionId, formKey: form.formKey, periodStart: month.start, periodEnd: month.end, geoUnitId: placeId,
      subjectType: null, subjectId: null, answers, taskId: task?.id ?? null,
      title: `${form.title} · ${month.label}${place ? ` · ${place.name}` : ''}`,
    });
    if (!parsed.success) {
      setError(t('pickPlace'));
      return;
    }
    setSaving(true);
    const status = await app.save('field_report', parsed.data as unknown as Record<string, unknown>);
    setSaving(false);
    setDone(status === 'sent' ? 'sent' : status === 'attention' ? 'attention' : status === 'error' ? 'error' : 'queued');
  }

  if (done) {
    const text = done === 'sent' ? t('savedSent') : done === 'queued' ? t('savedQueued') : t('savedAttention');
    return (
      <section className="fa-card" data-tone={done === 'sent' ? 'ok' : done === 'queued' ? 'warn' : 'bad'} data-testid="fa-saved" data-result={done}>
        <p role="status" className="fa-lead">{text}</p>
        <div className="fa-actions">
          <button type="button" className="fa-btn fa-btn-primary" onClick={reset}>{t('another')}</button>
          <a className="fa-btn" href={base}>{t('home')}</a>
        </div>
      </section>
    );
  }

  if (forms.length === 0) return <p className="fa-card" data-tone="warn">{t('noForms')}</p>;

  if (stage === 'questions' && form && month) {
    const place = places.find((p) => p.id === placeId);
    return (
      <div className="grid gap-4" data-testid="fa-report-questions">
        <p className="fa-note" data-testid="fa-report-header">{t('header', { form: form.title, month: month.label, place: place?.name ?? '' })}</p>
        {task ? <p className="fa-card" role="note" data-testid="fa-report-task">{t('forTask', { title: task.title })}</p> : null}
        <FormRenderer key={`${form.versionId}-${round}`} definition={form.definition} locale={locale} layout="steps" idPrefix={`fa${uid}`}
          initialAnswers={answers} onChange={onAnswers} onStepsDone={onStepsDone} />
        <p className="fa-note">{t('draftKept')}</p>
        {ready ? (
          <button type="button" className="fa-btn fa-btn-primary fa-btn-block" disabled={saving} onClick={() => void send()} data-testid="fa-report-send">
            {saving ? t('sending') : t('send')}
          </button>
        ) : null}
        {error ? <p className="fa-error" role="alert">{error}</p> : null}
        {!task ? <button type="button" className="fa-btn" onClick={() => setStage('choose')}>{t('changeForm')}</button> : null}
      </div>
    );
  }

  return (
    <form className="grid gap-5" noValidate data-testid="fa-report-form" onSubmit={(ev) => {
      ev.preventDefault();
      if (!form || !month) return;
      if (!placeId) { setError(t('pickPlace')); return; }
      setError(null);
      setStage('questions');
    }}>
      {taskGone ? <p className="fa-card" data-tone="warn" role="note">{t('taskGone')}</p> : null}
      {task ? <p className="fa-card" role="note" data-testid="fa-report-task">{t('forTask', { title: task.title })}</p> : null}
      <fieldset className="fa-step">
        <legend>{t('chooseForm')}</legend>
        <div className="fa-kinds" role="radiogroup" aria-label={t('chooseForm')}>
          {forms.map((f) => (
            <button key={f.formKey} type="button" role="radio" aria-checked={form?.formKey === f.formKey} className="fa-choice" disabled={task !== null}
              onClick={() => { setForm(f); setAnswers({}); }} data-testid="fa-report-pick-form">
              <span className="fa-choice-title">{form?.formKey === f.formKey ? <Icon name="check" /> : null}{f.title}</span>
              {f.description ? <span className="fa-choice-sub">{f.description}</span> : null}
              {f.isSample ? <span className="fa-choice-sub">{t('sample')}</span> : null}
            </button>
          ))}
        </div>
      </fieldset>
      <fieldset className="fa-step">
        <legend>{t('month')}</legend>
        <label className="fa-label" htmlFor={`${uid}-m`}>{t('month')}</label>
        <select id={`${uid}-m`} className="fa-input" value={month?.value ?? ''} onChange={(e) => setMonth(months.find((m) => m.value === e.target.value) ?? null)}>
          {months.map((m) => <option key={m.value} value={m.value}>{m.label}</option>)}
        </select>
      </fieldset>
      <fieldset className="fa-step">
        <legend>{t('place')}</legend>
        <div className="fa-kinds" role="radiogroup" aria-label={t('place')}>
          {places.map((p) => (
            <button key={p.id} type="button" role="radio" aria-checked={placeId === p.id} className="fa-choice" onClick={() => { setPlaceId(p.id); setError(null); }}
              data-testid="fa-report-place">
              <span className="fa-choice-title">{placeId === p.id ? <Icon name="check" /> : null}{p.name}</span>
            </button>
          ))}
        </div>
      </fieldset>
      {error ? <p className="fa-error" role="alert">{error}</p> : null}
      <button type="submit" className="fa-btn fa-btn-primary fa-btn-block" disabled={!form || !month} data-testid="fa-report-start">{t('start')}</button>
    </form>
  );
}
