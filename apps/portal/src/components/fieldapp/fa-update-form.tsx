'use client';

import { useId, useMemo, useState } from 'react';
import { useTranslations } from 'next-intl';
import { Icon } from '@/components/icon';
import { projEventPayload } from '@/lib/fieldapp/registry';
import { istToday } from '@/lib/fieldapp/status';
import type { Subject } from '@/lib/fieldapp/subject';
import { useFieldApp } from './fa-provider';

type Kind = 'progress_update' | 'issue' | 'status_change';
const MAX = 300;
const PAGE = 8;

/**
 * Record an update (MOBILE_ARCHITECTURE §6: tap, don't type): pick the project or entrepreneur (big buttons, search), pick
 * what happened, a short note, Save and send. Saved on the phone first (outbox, client_uuid), sent at once when there is
 * signal, otherwise when signal returns. The list is the user's own working set as of the page's last load.
 */
export function FaUpdateForm({ subjects, base }: { subjects: Subject[]; base: string }) {
  const t = useTranslations('fieldApp.update');
  const app = useFieldApp();
  const uid = useId().replace(/:/g, '');
  const [query, setQuery] = useState('');
  const [shown, setShown] = useState(PAGE);
  const [subject, setSubject] = useState<Subject | null>(null);
  const [kind, setKind] = useState<Kind | null>(null);
  const [note, setNote] = useState('');
  const [day, setDay] = useState(() => istToday(Date.now()));
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [saving, setSaving] = useState(false);
  const [done, setDone] = useState<null | 'sent' | 'queued' | 'attention' | 'error'>(null);

  const matches = useMemo(() => {
    const q = query.trim().toLowerCase();
    return q ? subjects.filter((s) => [s.title, s.subtitle, s.place].some((v) => v.toLowerCase().includes(q))) : subjects;
  }, [subjects, query]);

  async function submit() {
    const e: Record<string, string> = {};
    if (!subject) e.subject = t('pickSubject');
    if (!kind) e.kind = t('pickKind');
    if (kind && kind !== 'status_change' && note.trim() === '') e.note = t('noteRequired');
    if (note.trim().length > MAX) e.note = t('tooLong');
    if (day > istToday(Date.now())) e.day = t('dateFuture');
    setErrors(e);
    if (Object.keys(e).length > 0 || !subject || !kind) return;
    const payload = {
      projectId: subject.projectId, unitId: subject.unitId, kind, toStage: kind === 'status_change' ? subject.next?.code ?? null : null,
      note: note.trim() === '' ? null : note.trim(), occurredOn: day, title: subject.title,
    };
    const parsed = projEventPayload.safeParse(payload);
    if (!parsed.success) {
      setErrors({ note: t('noteRequired') });
      return;
    }
    setSaving(true);
    const status = await app.save('proj_event', parsed.data as Record<string, unknown>);
    setSaving(false);
    setDone(status === 'sent' ? 'sent' : status === 'attention' ? 'attention' : status === 'error' ? 'error' : 'queued');
  }

  if (done) {
    const text = done === 'sent' ? t('savedSent') : done === 'attention' ? t('savedAttention') : done === 'error' ? t('storageError') : t('savedQueued');
    return (
      <section className="fa-card" data-tone={done === 'sent' ? 'ok' : done === 'queued' ? 'warn' : 'bad'} data-testid="fa-saved" data-result={done}>
        <p role="status" className="fa-lead">{text}</p>
        <div className="fa-actions">
          <button type="button" className="fa-btn fa-btn-primary" onClick={() => {
            setDone(null); setSubject(null); setKind(null); setNote(''); setErrors({});
          }}>{t('another')}</button>
          <a className="fa-btn" href={`${base}/sync`}>{t('viewSent')}</a>
        </div>
      </section>
    );
  }

  return (
    <form className="grid gap-5" noValidate onSubmit={(ev) => { ev.preventDefault(); void submit(); }} data-testid="fa-update-form">
      {!app.online ? <p className="fa-card" data-tone="warn" role="note">{t('offlineNote')}</p> : null}

      <fieldset className="fa-step">
        <legend>{t('step1')}</legend>
        {subject ? (
          <div className="fa-choice" aria-pressed="true" data-testid="fa-subject-chosen">
            <span className="fa-choice-title">{subject.title}</span>
            <span className="fa-choice-sub">{subject.subtitle} · {subject.place} · {t('subjectStage', { stage: subject.stage })}</span>
            <button type="button" className="fa-btn fa-btn-small" onClick={() => { setSubject(null); setKind(null); }}>{t('change')}</button>
          </div>
        ) : subjects.length === 0 ? (
          <p className="fa-note">{t('noSubjects')}</p>
        ) : (
          <>
            <label className="fa-label" htmlFor={`${uid}-q`}>{t('search')}</label>
            <input id={`${uid}-q`} className="fa-input" type="search" value={query} autoComplete="off"
              onChange={(e) => { setQuery(e.target.value); setShown(PAGE); }} />
            <ul className="fa-list" aria-describedby={errors.subject ? `${uid}-es` : undefined}>
              {matches.slice(0, shown).map((s) => (
                <li key={s.key}>
                  <button type="button" className="fa-choice" onClick={() => { setSubject(s); setKind(null); setErrors({}); }} data-testid="fa-subject">
                    <span className="fa-choice-title">{s.title}</span>
                    <span className="fa-choice-sub">{s.unitId ? s.subtitle : t('projectLevel')} · {s.place}</span>
                    <span className="fa-choice-sub">{t('subjectStage', { stage: s.stage })}{s.pending > 0 ? ` · ${t('subjectPending', { n: s.pending })}` : ''}</span>
                  </button>
                </li>
              ))}
            </ul>
            {matches.length === 0 ? <p className="fa-note">{t('noMatch')}</p> : null}
            {matches.length > shown ? (
              <button type="button" className="fa-btn" onClick={() => setShown((n) => n + PAGE)}>{t('showMore', { n: Math.min(PAGE, matches.length - shown) })}</button>
            ) : null}
          </>
        )}
        {errors.subject ? <p id={`${uid}-es`} className="fa-error">{errors.subject}</p> : null}
      </fieldset>

      {subject ? (
        <fieldset className="fa-step">
          <legend>{t('step2')}</legend>
          <div className="fa-kinds" role="radiogroup" aria-describedby={errors.kind ? `${uid}-ek` : undefined}>
            {([
              ['progress_update', t('kindProgress'), t('kindProgressHint')],
              ['issue', t('kindIssue'), t('kindIssueHint')],
              ...(subject.next ? [['status_change', t('kindNext'), t('kindNextHint', { stage: subject.next.name })]] : []),
            ] as [Kind, string, string][]).map(([k, label, hint]) => (
              <button key={k} type="button" role="radio" aria-checked={kind === k} className="fa-choice" data-testid={`fa-kind-${k}`}
                onClick={() => setKind(k)}>
                <span className="fa-choice-title">{kind === k ? <Icon name="check" /> : null}{label}</span>
                <span className="fa-choice-sub">{hint}</span>
              </button>
            ))}
          </div>
          {errors.kind ? <p id={`${uid}-ek`} className="fa-error">{errors.kind}</p> : null}
        </fieldset>
      ) : null}

      {subject && kind ? (
        <fieldset className="fa-step">
          <legend>{t('step3')}</legend>
          <label className="fa-label" htmlFor={`${uid}-note`}>{kind === 'status_change' ? t('noteOptional') : t('note')}</label>
          <textarea id={`${uid}-note`} className="fa-input" rows={3} maxLength={MAX} value={note} onChange={(e) => setNote(e.target.value)}
            aria-invalid={errors.note ? true : undefined} aria-describedby={`${uid}-nh${errors.note ? ` ${uid}-en` : ''}`} />
          <p id={`${uid}-nh`} className="fa-note">{t('noteHelp')} ({note.trim().length}/{MAX})</p>
          {errors.note ? <p id={`${uid}-en`} className="fa-error">{errors.note}</p> : null}
          <label className="fa-label" htmlFor={`${uid}-day`}>{t('date')}</label>
          <input id={`${uid}-day`} className="fa-input" type="date" value={day} max={istToday(Date.now())} onChange={(e) => setDay(e.target.value)}
            aria-invalid={errors.day ? true : undefined} aria-describedby={`${uid}-dh${errors.day ? ` ${uid}-ed` : ''}`} />
          <p id={`${uid}-dh`} className="fa-note">{t('dateHelp')}</p>
          {errors.day ? <p id={`${uid}-ed`} className="fa-error">{errors.day}</p> : null}
        </fieldset>
      ) : null}

      <button type="submit" className="fa-btn fa-btn-primary fa-btn-block" disabled={saving} data-testid="fa-save">
        {saving ? t('saving') : t('save')}
      </button>
    </form>
  );
}
