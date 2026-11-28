'use client';

import { useCallback, useMemo, useState } from 'react';
import { useTranslations } from 'next-intl';
import { answerErrors, formFields, formText, type AnswerErrors, type Answers, type FormDefinition } from '@serp/db/forms';
import { FormRenderer } from '@/components/field/form-renderer';

type DbResult = { errors: Record<string, string>; problem: string | null } | 'failed' | 'checking' | null;

const same = (a: Record<string, string>, b: Record<string, string>) =>
  JSON.stringify(Object.entries(a).sort()) === JSON.stringify(Object.entries(b).sort());

/**
 * A live preview with the real FormRenderer (the same component the portal report form and the field app use) and test
 * answers: the errors the browser finds (@serp/db/forms answerErrors) as sent or as a draft and, with `district`, a
 * "Check with the database" that asks config.form_answer_errors through POST /d/{district}/forms/check and says whether
 * both agree. Nothing is saved.
 */
export function VersionPreview({ definition, locale, district, testId = 'form-preview' }: {
  definition: FormDefinition; locale: string; district?: string; testId?: string;
}) {
  const t = useTranslations('formBuilder.preview');
  const tf = useTranslations('forms');
  const [answers, setAnswers] = useState<Answers>({});
  const [complete, setComplete] = useState(true);
  const [layout, setLayout] = useState<'all' | 'steps'>('all');
  const [shown, setShown] = useState(false);
  const [db, setDb] = useState<DbResult>(null);
  const [reset, setReset] = useState(0);
  const defKey = useMemo(() => JSON.stringify(definition), [definition]);
  const local: AnswerErrors = useMemo(() => answerErrors(definition, answers, complete), [definition, answers, complete]);
  const onChange = useCallback((a: Answers) => {
    setAnswers((prev) => (JSON.stringify(prev) === JSON.stringify(a) ? prev : a));
    setDb(null);
  }, []);
  const labels = useMemo(() => new Map(formFields(definition).map((f) => [f.key, formText(locale, f.label_en, f.label_te)])), [definition, locale]);
  const message = (code: string) => (tf.has(`errors.${code}`) ? tf(`errors.${code}`) : code);

  const check = async () => {
    if (!district) return;
    setDb('checking');
    try {
      const res = await fetch(`/d/${encodeURIComponent(district)}/forms/check`, {
        method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ definition, answers, complete }),
      });
      if (!res.ok) { setDb('failed'); return; }
      const body = (await res.json()) as { errors: Record<string, string>; problem: string | null };
      setDb({ errors: body.errors ?? {}, problem: body.problem ?? null });
      setShown(true);
    } catch {
      setDb('failed');
    }
  };
  const dbErrors = db && typeof db === 'object' ? db.errors : null;
  const errors = shown ? (dbErrors ?? local) : undefined;
  const list = Object.entries(errors ?? {});

  return (
    <div className="grid gap-4" data-testid={testId}>
      <div className="fb-toolbar" role="group" aria-label={t('controls')}>
        <label className="fb-choice">
          <span className="text-sm">{t('layout')}</span>
          <select className="input fb-select" value={layout} onChange={(e) => setLayout(e.target.value as 'all' | 'steps')} aria-label={t('layout')}>
            <option value="all">{t('all')}</option>
            <option value="steps">{t('steps')}</option>
          </select>
        </label>
        <label className="fb-choice">
          <input type="checkbox" checked={complete} onChange={(e) => { setComplete(e.target.checked); setDb(null); }} />
          <span className="text-sm">{t('complete')}</span>
        </label>
        <button type="button" className="btn btn-ghost btn-sm" onClick={() => setShown(true)} data-testid="preview-check-local">{t('checkLocal')}</button>
        {district ? (
          <button type="button" className="btn btn-primary btn-sm" onClick={check} disabled={db === 'checking'} aria-busy={db === 'checking'}
            data-testid="preview-check-db">{db === 'checking' ? t('checking') : t('checkDb')}</button>
        ) : null}
        <button type="button" className="btn btn-ghost btn-sm" onClick={() => { setAnswers({}); setDb(null); setShown(false); setReset((n) => n + 1); }}>
          {t('reset')}
        </button>
      </div>
      <div aria-live="polite" className="grid gap-2" data-testid="preview-result">
        {shown ? (
          <p className="text-sm font-medium" data-testid="preview-error-count">
            {dbErrors ? t('dbErrors', { n: list.length }) : t('localErrors', { n: list.length })}
          </p>
        ) : null}
        {dbErrors ? (
          same(dbErrors, local)
            ? <p className="text-sm" data-testid="preview-db-agrees"><span className="pill" data-tone="ok">{t('agreeChip')}</span> {t('dbAgrees')}</p>
            : <p className="text-sm" data-testid="preview-db-differs"><span className="pill" data-tone="bad">{t('differChip')}</span> {t('dbDiffers')}</p>
        ) : null}
        {db && typeof db === 'object' && db.problem ? <p className="field-error">{t('invalid')} ({db.problem})</p> : null}
        {db === 'failed' ? <p className="field-error">{t('failed')}</p> : null}
        {shown && list.length > 0 ? (
          <ul className="fb-error-list" data-testid="preview-errors">
            {list.map(([k, code]) => <li key={k}><strong>{labels.get(k) ?? k}</strong>: {message(code)}</li>)}
          </ul>
        ) : null}
      </div>
      <div className="fb-preview-frame">
        <FormRenderer key={`${defKey}|${layout}|${reset}`} definition={definition} locale={locale} layout={layout} initialAnswers={answers}
          onChange={onChange} errors={errors} name="fb-preview-answers" idPrefix="fbp" />
      </div>
    </div>
  );
}
