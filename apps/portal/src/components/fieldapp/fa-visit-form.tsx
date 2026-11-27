'use client';

import { useEffect, useId, useMemo, useState } from 'react';
import { useTranslations } from 'next-intl';
import { VISIT_PURPOSES, type VisitPurpose } from '@serp/db/field';
import { Icon } from '@/components/icon';
import type { PhoneTask, PlaceOption, SubjectChoice } from '@/lib/fieldapp/field-options';
import { fieldVisitPayload, roundLocation, type VisitLocation } from '@/lib/fieldapp/registry';
import { istToday } from '@/lib/fieldapp/status';
import { useFieldApp } from './fa-provider';

const MAX = 300;
const PAGE = 8;
type Geo = { state: 'off' } | { state: 'locating' } | { state: 'denied' } | { state: 'unavailable' }
  | { state: 'ok'; lat: number; lon: number; accuracy: number | null };

/**
 * Record a visit (MOBILE_ARCHITECTURE §6: tap, don't type): what was visited (an IFC cluster, CHC centre or project unit, or
 * just a place), why, a short note and the day; the location only after the user ticks the consent box (the browser then
 * asks for permission; Permissions-Policy allows geolocation on /f/ only, OPEN_DECISIONS #244). The reading is taken on the
 * phone and kept with the queued item, so this works without signal. Saved in the outbox (client_uuid) and sent to
 * portal.field_save_visit when there is signal. `?task=<id>` links the visit to one of the user's tasks on this page.
 */
export function FaVisitForm({ places, subjects, tasks, base }: { places: PlaceOption[]; subjects: SubjectChoice[]; tasks: PhoneTask[]; base: string }) {
  const t = useTranslations('fieldApp.visit');
  const tp = useTranslations('field.purpose');
  const app = useFieldApp();
  const uid = useId().replace(/:/g, '');
  const [query, setQuery] = useState('');
  const [shown, setShown] = useState(PAGE);
  const [subject, setSubject] = useState<SubjectChoice | null>(null);
  const [placeMode, setPlaceMode] = useState(false);
  const [placeId, setPlaceId] = useState<string | null>(places.length === 1 ? places[0]!.id : null);
  const [purpose, setPurpose] = useState<VisitPurpose | null>(null);
  const [notes, setNotes] = useState('');
  const [day, setDay] = useState(() => istToday(Date.now()));
  const [consent, setConsent] = useState(false);
  const [precision, setPrecision] = useState<VisitLocation['precision']>('coarse');
  const [geo, setGeo] = useState<Geo>({ state: 'off' });
  const [task, setTask] = useState<PhoneTask | null>(null);
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [saving, setSaving] = useState(false);
  const [done, setDone] = useState<null | 'sent' | 'queued' | 'attention' | 'error'>(null);

  useEffect(() => {
    const id = new URLSearchParams(window.location.search).get('task');
    const found = id ? tasks.find((x) => x.id === id) ?? null : null;
    if (found) setTask(found);
  }, [tasks]);

  const matches = useMemo(() => {
    const q = query.trim().toLowerCase();
    return q ? subjects.filter((s) => [s.name, s.place].some((v) => v.toLowerCase().includes(q))) : subjects;
  }, [subjects, query]);

  function locate() {
    if (typeof navigator === 'undefined' || !('geolocation' in navigator)) {
      setGeo({ state: 'unavailable' });
      return;
    }
    setGeo({ state: 'locating' });
    navigator.geolocation.getCurrentPosition(
      (p) => setGeo({ state: 'ok', lat: p.coords.latitude, lon: p.coords.longitude, accuracy: Number.isFinite(p.coords.accuracy) ? p.coords.accuracy : null }),
      (e) => setGeo({ state: e.code === e.PERMISSION_DENIED ? 'denied' : 'unavailable' }),
      { enableHighAccuracy: false, timeout: 20_000, maximumAge: 120_000 },
    );
  }

  function toggleConsent(on: boolean) {
    setConsent(on);
    if (on) locate();
    else setGeo({ state: 'off' });
  }

  function reset() {
    setDone(null); setSubject(null); setPlaceMode(false); setPurpose(null); setNotes(''); setErrors({}); setConsent(false); setGeo({ state: 'off' });
  }

  async function submit() {
    const e: Record<string, string> = {};
    if (!subject && !placeId) e.subject = t('pickSubject');
    if (!purpose) e.purpose = t('pickPurpose');
    if (notes.trim().length > MAX) e.notes = t('notesHelp');
    if (day > istToday(Date.now())) e.day = t('dateFuture');
    setErrors(e);
    if (Object.keys(e).length > 0 || !purpose) return;
    const location = consent && geo.state === 'ok' ? roundLocation(precision, geo.lat, geo.lon, geo.accuracy) : null;
    const place = places.find((p) => p.id === placeId);
    const parsed = fieldVisitPayload.safeParse({
      visitedOn: day, purpose, notes: notes.trim() === '' ? null : notes.trim(), geoUnitId: subject ? null : placeId,
      subjectType: subject?.type ?? null, subjectId: subject?.id ?? null, location, taskId: task?.id ?? null,
      title: subject ? subject.name : place?.name ?? '',
    });
    if (!parsed.success) {
      setErrors({ subject: t('pickSubject') });
      return;
    }
    setSaving(true);
    const status = await app.save('field_visit', parsed.data as unknown as Record<string, unknown>);
    setSaving(false);
    setDone(status === 'sent' ? 'sent' : status === 'attention' ? 'attention' : status === 'error' ? 'error' : 'queued');
  }

  if (done) {
    const text = done === 'sent' ? t('savedSent') : done === 'attention' ? t('savedAttention') : done === 'error' ? t('savedAttention') : t('savedQueued');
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

  return (
    <form className="grid gap-5" noValidate onSubmit={(ev) => { ev.preventDefault(); void submit(); }} data-testid="fa-visit-form">
      {task ? <p className="fa-card" role="note" data-testid="fa-visit-task">{t('forTask', { title: task.title })}</p> : null}

      <fieldset className="fa-step">
        <legend>{t('step1')}</legend>
        {subject ? (
          <div className="fa-choice" aria-pressed="true" data-testid="fa-visit-subject-chosen">
            <span className="fa-choice-title">{subject.name}</span>
            <span className="fa-choice-sub">{t(`subjectTypes.${subject.type}` as 'subjectTypes.ifc_cluster')}{subject.place ? ` · ${subject.place}` : ''}</span>
            <button type="button" className="fa-btn fa-btn-small" onClick={() => setSubject(null)}>{t('change')}</button>
          </div>
        ) : placeMode || subjects.length === 0 ? (
          <>
            <p className="fa-label" id={`${uid}-pl`}>{t('place')}</p>
            {places.length === 0 ? <p className="fa-note">{t('noPlaces')}</p> : (
              <div className="fa-kinds" role="radiogroup" aria-labelledby={`${uid}-pl`}>
                {places.map((p) => (
                  <button key={p.id} type="button" role="radio" aria-checked={placeId === p.id} className="fa-choice" data-testid="fa-visit-place"
                    onClick={() => setPlaceId(p.id)}>
                    <span className="fa-choice-title">{placeId === p.id ? <Icon name="check" /> : null}{p.name}</span>
                  </button>
                ))}
              </div>
            )}
            {subjects.length > 0 ? <button type="button" className="fa-btn fa-btn-small" onClick={() => setPlaceMode(false)}>{t('chooseSubject')}</button> : null}
          </>
        ) : (
          <>
            <label className="fa-label" htmlFor={`${uid}-q`}>{t('search')}</label>
            <input id={`${uid}-q`} className="fa-input" type="search" value={query} autoComplete="off"
              onChange={(e) => { setQuery(e.target.value); setShown(PAGE); }} />
            <ul className="fa-list">
              {matches.slice(0, shown).map((s) => (
                <li key={`${s.type}:${s.id}`}>
                  <button type="button" className="fa-choice" onClick={() => { setSubject(s); setErrors({}); }} data-testid="fa-visit-subject">
                    <span className="fa-choice-title">{s.name}</span>
                    <span className="fa-choice-sub">{t(`subjectTypes.${s.type}` as 'subjectTypes.ifc_cluster')}{s.place ? ` · ${s.place}` : ''}</span>
                  </button>
                </li>
              ))}
            </ul>
            {matches.length > shown ? (
              <button type="button" className="fa-btn" onClick={() => setShown((n) => n + PAGE)}>{t('showMore', { n: Math.min(PAGE, matches.length - shown) })}</button>
            ) : null}
            <button type="button" className="fa-choice" onClick={() => setPlaceMode(true)} data-testid="fa-visit-no-subject">
              <span className="fa-choice-title">{t('noSubject')}</span>
              <span className="fa-choice-sub">{t('noSubjectHint')}</span>
            </button>
          </>
        )}
        {errors.subject ? <p className="fa-error" role="alert">{errors.subject}</p> : null}
      </fieldset>

      <fieldset className="fa-step">
        <legend>{t('step2')}</legend>
        <div className="fa-kinds" role="radiogroup" aria-label={t('step2')}>
          {VISIT_PURPOSES.map((p) => (
            <button key={p} type="button" role="radio" aria-checked={purpose === p} className="fa-choice" data-testid={`fa-purpose-${p}`}
              onClick={() => setPurpose(p)}>
              <span className="fa-choice-title">{purpose === p ? <Icon name="check" /> : null}{tp(p)}</span>
            </button>
          ))}
        </div>
        {errors.purpose ? <p className="fa-error" role="alert">{errors.purpose}</p> : null}
      </fieldset>

      <fieldset className="fa-step">
        <legend>{t('step3')}</legend>
        <label className="fa-label" htmlFor={`${uid}-notes`}>{t('notes')}</label>
        <textarea id={`${uid}-notes`} className="fa-input" rows={3} maxLength={MAX} value={notes} onChange={(e) => setNotes(e.target.value)}
          aria-describedby={`${uid}-nh`} />
        <p id={`${uid}-nh`} className="fa-note">{t('notesHelp')} ({notes.trim().length}/{MAX})</p>
        <label className="fa-label" htmlFor={`${uid}-day`}>{t('date')}</label>
        <input id={`${uid}-day`} className="fa-input" type="date" value={day} max={istToday(Date.now())} onChange={(e) => setDay(e.target.value)}
          aria-invalid={errors.day ? true : undefined} />
        {errors.day ? <p className="fa-error" role="alert">{errors.day}</p> : null}
      </fieldset>

      <fieldset className="fa-step">
        <legend>{t('step4')}</legend>
        <label className="fa-check" htmlFor={`${uid}-consent`}>
          <input id={`${uid}-consent`} type="checkbox" checked={consent} onChange={(e) => toggleConsent(e.target.checked)}
            aria-describedby={`${uid}-ch`} data-testid="fa-visit-consent" />
          <span>{t('consent')}</span>
        </label>
        <p id={`${uid}-ch`} className="fa-note">{t('consentHelp')}</p>
        {consent ? (
          <>
            <div className="fa-kinds" role="radiogroup" aria-label={t('precision')}>
              {(['coarse', 'exact'] as const).map((p) => (
                <button key={p} type="button" role="radio" aria-checked={precision === p} className="fa-choice" data-testid={`fa-precision-${p}`}
                  onClick={() => setPrecision(p)}>
                  <span className="fa-choice-title">{precision === p ? <Icon name="check" /> : null}{t(p)}</span>
                </button>
              ))}
            </div>
            <p className="fa-note" role="status" data-testid="fa-visit-geo" data-state={geo.state}>
              {geo.state === 'locating' ? t('locating') : geo.state === 'ok' ? t('located', { m: Math.round(geo.accuracy ?? 0) })
                : geo.state === 'denied' ? t('denied') : geo.state === 'unavailable' ? t('unavailable') : null}
            </p>
            {geo.state === 'denied' || geo.state === 'unavailable'
              ? <button type="button" className="fa-btn fa-btn-small" onClick={locate}>{t('retryLocation')}</button> : null}
          </>
        ) : null}
      </fieldset>

      <button type="submit" className="fa-btn fa-btn-primary fa-btn-block" disabled={saving || geo.state === 'locating'} data-testid="fa-visit-save">
        {saving ? t('saving') : t('save')}
      </button>
    </form>
  );
}
